-- Runs the pure-logic tests with the standalone Luau CLI:
--   luau tests/run.luau

local specs = {
	{ "Config", require("./Config.spec") },
	{ "RateLimiter", require("./RateLimiter.spec") },
	{ "Cooldown", require("./Cooldown.spec") },
	{ "Violations", require("./Violations.spec") },
	{ "Validate", require("./Validate.spec") },
	{ "Movement", require("./Movement.spec") },
}

local passed, failed = 0, 0

local function eq(actual, expected, label)
	if actual ~= expected then
		error(`{label or "value"}: expected {tostring(expected)}, got {tostring(actual)}`, 2)
	end
end

for _, spec in specs do
	local name, define = spec[1], spec[2]
	define(function(title, fn)
		local ok, err = pcall(fn)
		if ok then
			passed += 1
		else
			failed += 1
			print(`FAIL  {name}: {title}\n      {err}`)
		end
	end, eq)
end

print(`{passed} passed, {failed} failed`)
if failed > 0 then
	error("tests failed", 0)
end
