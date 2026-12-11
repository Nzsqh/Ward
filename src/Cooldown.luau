local Cooldown = {}
Cooldown.__index = Cooldown

function Cooldown.new(seconds, clock)
	return setmetatable({
		seconds = seconds,
		clock = clock or os.clock,
		last = {},
	}, Cooldown)
end

-- Returns true and starts the cooldown if the key is ready.
function Cooldown:ready(key)
	local now = self.clock()
	local last = self.last[key]
	if last and now - last < self.seconds then
		return false
	end
	self.last[key] = now
	return true
end

function Cooldown:forget(key)
	self.last[key] = nil
end

return Cooldown
