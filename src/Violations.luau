-- Per-player suspicion score that decays over time. Crossing a threshold
-- returns the action configured for it.

local Violations = {}
Violations.__index = Violations

function Violations.new(config, clock)
	local actions = table.clone(config.actions)
	table.sort(actions, function(a, b)
		return a.at < b.at
	end)

	return setmetatable({
		config = config,
		actions = actions,
		clock = clock or os.clock,
		entries = {},
	}, Violations)
end

function Violations:score(key)
	local entry = self.entries[key]
	if not entry then
		return 0
	end
	local decayed = (self.clock() - entry.time) * self.config.decayPerSecond
	return math.max(0, entry.score - decayed)
end

function Violations:add(key, kind, points)
	points = points or self.config.weights[kind] or 1

	local before = self:score(key)
	local after = before + points
	self.entries[key] = { score = after, time = self.clock() }

	local action
	for _, rule in self.actions do
		if before < rule.at and after >= rule.at then
			action = rule.action
		end
	end
	return after, action
end

function Violations:forget(key)
	self.entries[key] = nil
end

return Violations
