-- Movement is fed plain tables instead of Vector3s here; it only reads
-- X, Y and Z, so the logic is the same as in game.

local Config = require("../src/Config")
local Movement = require("../src/Movement")

local config = Config.merge().movement

local GRAVITY = 196.2
local JUMP_HEIGHT = 7.2
local JUMP_SPEED = math.sqrt(2 * GRAVITY * JUMP_HEIGHT)
local AIR_TIME = 2 * JUMP_SPEED / GRAVITY
local FLOOR = 3 -- root height when standing on y = 0
local STEP = 0.1

local function point(x, y)
	return { X = x, Y = y, Z = 0 }
end

local function arc(t)
	return JUMP_SPEED * t - 0.5 * GRAVITY * t * t
end

-- `path(t)` returns the position the server sees at time t and, optionally,
-- extra sample fields. Players count as grounded near the floor unless the
-- path says otherwise.
local function simulate(path, duration, options)
	options = options or {}
	local state = Movement.newState(path(0), 0)
	local flags = {}

	for i = 1, math.round(duration / STEP) do
		local t = i * STEP
		local position, extra = path(t)
		extra = extra or {}

		local sample = {
			position = position,
			time = t,
			walkSpeed = 16,
			jumpHeight = JUMP_HEIGHT,
			gravity = GRAVITY,
			ping = options.ping or 0.1,
			grounded = position.Y < FLOOR + 1,
		}
		for key, value in extra do
			sample[key] = value
		end

		local result = Movement.step(state, sample, config)
		if result then
			result.time = t
			table.insert(flags, result)
		end
	end

	return flags
end

return function(test, eq)
	test("walking at normal speed is fine", function()
		local flags = simulate(function(t)
			return point(16 * t, FLOOR)
		end, 10)
		eq(#flags, 0)
	end)

	test("walking with 300ms ping is fine", function()
		local flags = simulate(function(t)
			return point(16 * t, FLOOR)
		end, 10, { ping = 0.3 })
		eq(#flags, 0)
	end)

	test("running too fast is flagged as speed", function()
		local flags = simulate(function(t)
			return point(28 * t, FLOOR)
		end, 3)
		assert(#flags > 0, "no flags")
		eq(flags[1].kind, "speed")
	end)

	test("a sudden jump in position is flagged as teleport and set back", function()
		local flags = simulate(function(t)
			local x = 16 * t
			return point(if t >= 2 then x + 150 else x, FLOOR)
		end, 2.5)
		assert(#flags > 0, "no flags")
		eq(flags[1].kind, "teleport")
		assert(flags[1].setback.X < 33, "setback should be before the teleport")
	end)

	test("catching up after a two second lag spike is fine", function()
		local flags = simulate(function(t)
			if t > 1 and t < 3 then
				return point(16, FLOOR)
			end
			return point(16 * t, FLOOR)
		end, 6)
		eq(#flags, 0)
	end)

	test("time credit is capped, so a long freeze can't be cashed in", function()
		local flags = simulate(function(t)
			if t > 1 and t < 11 then
				return point(16, FLOOR)
			end
			return point(16 * t, FLOOR)
		end, 12)
		assert(#flags > 0, "no flags")
	end)

	test("one flag per setback while the client catches up", function()
		local flags = simulate(function(t)
			if t >= 1 and t < 1.3 then
				return point(16 * t + 100, FLOOR)
			elseif t >= 1.3 then
				return point(16 + 16 * (t - 1.3), FLOOR)
			end
			return point(16 * t, FLOOR)
		end, 4)
		eq(#flags, 1)
	end)

	test("standing on a moving platform is fine", function()
		local flags = simulate(function(t)
			return point(36 * t, FLOOR), { platformSpeed = 20 }
		end, 5)
		eq(#flags, 0)
	end)

	test("exempt players can be moved anywhere", function()
		local flags = simulate(function(t)
			if t < 1 then
				return point(16 * t, FLOOR)
			elseif t < 2 then
				return point(500, FLOOR), { exempt = true }
			end
			return point(500 + 16 * (t - 2), FLOOR)
		end, 4)
		eq(#flags, 0)
	end)

	test("jumping while walking is fine", function()
		local flags = simulate(function(t)
			local phase = (t - 0.05) % (AIR_TIME + 0.2)
			local y = if phase < AIR_TIME then FLOOR + arc(phase) else FLOOR
			return point(16 * t, y)
		end, 10)
		eq(#flags, 0)
	end)

	test("walking off a cliff and falling is fine", function()
		local flags = simulate(function(t)
			local x = 16 * t
			local top = 100 + FLOOR
			if t < 1.23 then
				return point(x, top), { grounded = true }
			end
			local y = top - 0.5 * GRAVITY * (t - 1.23) ^ 2
			if y <= FLOOR then
				return point(x, FLOOR), { grounded = true }
			end
			return point(x, y), { grounded = false }
		end, 4)
		eq(#flags, 0)
	end)

	test("lag while falling is fine", function()
		local function fall(t)
			return 200 - 0.5 * GRAVITY * t * t
		end
		local flags = simulate(function(t)
			local y = if t > 0.3 and t < 1.3 then fall(0.3) else fall(t)
			return point(0, math.max(y, FLOOR)), { grounded = y <= FLOOR }
		end, 2.5)
		eq(#flags, 0)
	end)

	test("hovering after a jump is flagged as fly", function()
		local flags = simulate(function(t)
			local y = FLOOR + arc(math.min(t, 0.2))
			return point(4 * t, y)
		end, 3)
		assert(#flags > 0, "no flags")
		eq(flags[1].kind, "fly")
		assert(flags[1].time < 1.2, `flagged too late ({flags[1].time})`)
		eq(flags[1].setback.Y, FLOOR)
	end)

	test("hovering perfectly still is flagged once the lag allowance runs out", function()
		local flags = simulate(function(t)
			return point(0, FLOOR + arc(math.min(t, 0.2)))
		end, 6)
		assert(#flags > 0, "no flags")
		eq(flags[1].kind, "fly")
		assert(flags[1].time > 3, "lag allowance not respected")
	end)

	test("slowly floating upwards is flagged", function()
		local flags = simulate(function(t)
			return point(t, FLOOR + 1 + 0.5 * t)
		end, 5)
		assert(#flags > 0, "no flags")
		eq(flags[1].kind, "fly")
	end)

	test("bobbing up and down in the air is flagged", function()
		local flags = simulate(function(t)
			return point(8 * t, FLOOR + 6 + 3 * math.sin(t * math.pi * 2))
		end, 4)
		assert(#flags > 0, "no flags")
		eq(flags[1].kind, "fly")
	end)

	test("flying straight up is flagged quickly", function()
		local flags = simulate(function(t)
			return point(0, FLOOR + 40 * t)
		end, 2)
		assert(#flags > 0, "no flags")
		assert(flags[1].time <= 0.4, `flagged too late ({flags[1].time})`)
	end)

	test("climbing and swimming are not treated as flying", function()
		local climb = simulate(function(t)
			return point(0, FLOOR + 6 * t), { supported = true }
		end, 5)
		local swim = simulate(function(t)
			return point(8 * t, FLOOR + 20), { inWater = true }
		end, 5)
		eq(#climb, 0)
		eq(#swim, 0)
	end)

	test("moving through a wall is flagged as noclip and set back", function()
		local flags = simulate(function(t)
			return point(16 * t, FLOOR), { blocked = if math.abs(t - 1) < 0.01 then "Wall" else nil }
		end, 1.5)
		eq(#flags, 1)
		eq(flags[1].kind, "noclip")
		assert(math.abs(flags[1].setback.X - 14.4) < 0.01, `bad setback {flags[1].setback.X}`)
	end)

	test("zero gravity skips the air check", function()
		local state = Movement.newState(point(0, 50), 0)
		local result = Movement.step(state, {
			position = point(0, 80),
			time = 0.1,
			walkSpeed = 16,
			jumpHeight = 0,
			gravity = 0,
		}, config)
		eq(result, nil)
	end)
end
