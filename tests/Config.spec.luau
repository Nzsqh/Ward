local Config = require("../src/Config")

return function(test, eq)
	test("returns defaults when nothing is overridden", function()
		local config = Config.merge()
		eq(config.movement.speedTolerance, Config.defaults.movement.speedTolerance)
		eq(config.violations.weights.decoy, 100)
	end)

	test("merges nested options without dropping siblings", function()
		local config = Config.merge({ movement = { speedTolerance = 1.5 } })
		eq(config.movement.speedTolerance, 1.5)
		eq(config.movement.airBuffer, Config.defaults.movement.airBuffer)
	end)

	test("replaces lists instead of merging them", function()
		local config = Config.merge({
			violations = { actions = { { at = 100, action = "ban" } } },
		})
		eq(#config.violations.actions, 1)
		eq(config.violations.actions[1].action, "ban")
	end)

	test("does not modify the defaults", function()
		Config.merge({ movement = { speedBuffer = 99 } })
		eq(Config.defaults.movement.speedBuffer, 3)
	end)

	test("rejects unknown options", function()
		local ok, err = pcall(Config.merge, { movement = { speedTolerence = 2 } })
		eq(ok, false)
		assert(string.find(err, "movement.speedTolerence", 1, true), err)
	end)

	test("rejects options of the wrong type", function()
		local ok = pcall(Config.merge, { dryRun = "yes" })
		eq(ok, false)
	end)

	test("accepts a function for getWalkSpeed", function()
		local fn = function()
			return 20
		end
		eq(Config.merge({ movement = { getWalkSpeed = fn } }).movement.getWalkSpeed, fn)
	end)
end
