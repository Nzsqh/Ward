local Clock = require("./Clock")
local Violations = require("../src/Violations")

local function setup()
	local clock = Clock()
	local violations = Violations.new({
		decayPerSecond = 1,
		weights = { speed = 5, decoy = 100 },
		actions = {
			{ at = 50, action = "ban" },
			{ at = 20, action = "kick" },
		},
	}, clock.read)
	return violations, clock
end

return function(test, eq)
	test("adds weighted points", function()
		local violations = setup()
		eq(violations:add("p", "speed"), 5)
		eq(violations:add("p", "speed"), 10)
	end)

	test("uses explicit points, then 1 for unknown kinds", function()
		local violations = setup()
		eq(violations:add("p", "reach", 3), 3)
		eq(violations:add("p", "whatever"), 4)
	end)

	test("decays over time and never goes negative", function()
		local violations, clock = setup()
		violations:add("p", "speed")
		clock.advance(2)
		eq(violations:score("p"), 3)
		clock.advance(100)
		eq(violations:score("p"), 0)
	end)

	test("returns an action only when a threshold is crossed", function()
		local violations = setup()
		for _ = 1, 3 do
			local _, action = violations:add("p", "speed")
			eq(action, nil)
		end
		local _, action = violations:add("p", "speed")
		eq(action, "kick")
		_, action = violations:add("p", "speed")
		eq(action, nil)
	end)

	test("returns the highest threshold crossed at once", function()
		local violations = setup()
		local _, action = violations:add("p", "decoy")
		eq(action, "ban")
	end)

	test("a slow trickle of flags never reaches a threshold", function()
		local violations, clock = setup()
		for _ = 1, 100 do
			local _, action = violations:add("p", "speed")
			eq(action, nil)
			clock.advance(5)
		end
	end)

	test("players are tracked separately", function()
		local violations = setup()
		violations:add("a", "speed")
		eq(violations:score("b"), 0)
	end)
end
