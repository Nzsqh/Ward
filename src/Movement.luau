--[[
	Pure movement checks. Watcher feeds this a sample every few frames:

	position       where the server currently sees the root part
	time           os.clock() of the sample
	walkSpeed      server-side WalkSpeed
	jumpHeight     how high a normal jump goes
	gravity        workspace.Gravity
	ping           Player:GetNetworkPing()
	platformSpeed  horizontal speed of an unanchored part the player stands on
	grounded       standing on something
	supported      touching geometry (climbing, wall sliding)
	inWater        inside terrain water
	blocked        name of a wall the player moved through, if any
	exempt         skip all checks and trust the current position

	Nothing here reads the client's velocity or humanoid state, since the
	client controls both.
]]

local Movement = {}

local function flatDistance(a, b)
	local dx, dz = a.X - b.X, a.Z - b.Z
	return math.sqrt(dx * dx + dz * dz)
end

local function distance(a, b)
	local dx, dy, dz = a.X - b.X, a.Y - b.Y, a.Z - b.Z
	return math.sqrt(dx * dx + dy * dy + dz * dz)
end

function Movement.reset(state, position, now)
	state.anchor = position
	state.anchorTime = now
	state.safe = position
	state.ground = position
	state.groundTime = now
	state.paused = 0
	state.last = position
	state.lastTime = now
end

function Movement.newState(position, now)
	local state = { graceUntil = 0 }
	Movement.reset(state, position, now)
	return state
end

local function fail(state, sample, config, kind, detail, target)
	local now = sample.time
	state.anchor = target
	state.anchorTime = now
	state.safe = target
	if kind == "fly" then
		state.groundTime = now
		state.paused = 0
	end
	state.graceUntil = now + config.setbackGrace + math.min(sample.ping or 0, config.maxPing)

	return { kind = kind, detail = detail, setback = target }
end

-- Highest the root could be after `elapsed` seconds in the air, allowing
-- `slack` seconds for the jump having started later than we noticed.
local function jumpCeiling(sample, elapsed, slack)
	local g = sample.gravity
	local v0 = math.sqrt(2 * g * sample.jumpHeight)
	local t = math.clamp(v0 / g, math.max(0, elapsed - slack), elapsed)
	return v0 * t - 0.5 * g * t * t
end

function Movement.step(state, sample, config)
	local position, now = sample.position, sample.time
	local last, lastTime = state.last, state.lastTime
	state.last = position
	state.lastTime = now

	if sample.exempt then
		Movement.reset(state, position, now)
		return nil
	end
	if now < state.graceUntil then
		return nil
	end

	if sample.blocked then
		return fail(state, sample, config, "noclip", `moved through {sample.blocked}`, state.safe)
	end

	-- Horizontal speed, measured from an anchor that only moves forward while
	-- the client is actually sending movement. If replication stalls, time
	-- keeps counting (up to maxTimeCredit), so the catch-up burst after a lag
	-- spike still fits. The cap keeps "stand still, then blink" bounded.
	local ping = math.min(sample.ping or 0, config.maxPing)
	local elapsed = math.min(now - state.anchorTime, config.maxTimeCredit)
	local speed = sample.walkSpeed * config.speedTolerance + (sample.platformSpeed or 0)
	local allowed = speed * (elapsed + ping) + config.speedBuffer
	local moved = flatDistance(state.anchor, position)

	if moved > allowed then
		local kind = if moved - allowed > config.teleportDistance then "teleport" else "speed"
		local detail = string.format("moved %.1f studs, allowed %.1f", moved, allowed)
		return fail(state, sample, config, kind, detail, state.safe)
	end

	-- Vertical: while airborne the root has to stay under a normal jump arc
	-- that started at the last place the player stood. Hovering, flying and
	-- air jumps all end up above that arc within a second or so.
	if sample.grounded or sample.supported or sample.inWater then
		state.ground = position
		state.groundTime = now
		state.paused = 0
	elseif sample.gravity > 0 then
		local frozen = distance(last, position) < 0.01
		if frozen and state.paused < config.maxTimeCredit then
			-- Nothing new from the client, probably lag. Pause the arc.
			local dt = now - lastTime
			state.paused += dt
			state.groundTime += dt
		end

		local slack = config.interval + ping
		local ceiling = state.ground.Y + jumpCeiling(sample, now - state.groundTime, slack) + config.airBuffer
		if position.Y > ceiling then
			local detail = string.format("%.1f studs above a normal jump", position.Y - ceiling + config.airBuffer)
			return fail(state, sample, config, "fly", detail, state.ground)
		end
	end

	state.safe = position
	if now - state.anchorTime >= config.window and distance(last, position) > 0.01 then
		state.anchor = position
		state.anchorTime = now
	end
	return nil
end

return Movement
