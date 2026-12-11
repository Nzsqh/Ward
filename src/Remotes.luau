local Cooldown = require(script.Parent.Cooldown)
local RateLimiter = require(script.Parent.RateLimiter)
local Validate = require(script.Parent.Validate)

local Remotes = {}
Remotes.__index = Remotes

function Remotes.new(config, report)
	return setmetatable({
		config = config,
		report = report,
		trackers = {},
	}, Remotes)
end

function Remotes:guard(remote, options)
	local limiter = RateLimiter.new(options.rate or self.config.rate, options.burst or self.config.burst)
	-- Dropping spam is enough most of the time; only count it against the
	-- player once per second so fast clickers don't get kicked.
	local rateFlag = Cooldown.new(1)
	table.insert(self.trackers, limiter)
	table.insert(self.trackers, rateFlag)

	local schema = options.args or {}

	return function(player, ...)
		if not limiter:take(player) then
			if rateFlag:ready(player) then
				self.report(player, "rate", remote.Name)
			end
			return false
		end

		local ok, reason = Validate.args(schema, table.pack(...))
		if not ok then
			self.report(player, "remote", `{remote.Name}: {reason}`)
			return false
		end
		return true
	end
end

function Remotes:event(remote, options, handler)
	local isEvent = remote:IsA("RemoteEvent") or remote:IsA("UnreliableRemoteEvent")
	assert(isEvent, `{remote:GetFullName()} is not a RemoteEvent`)
	local allowed = self:guard(remote, options)

	return remote.OnServerEvent:Connect(function(player, ...)
		if allowed(player, ...) then
			handler(player, ...)
		end
	end)
end

function Remotes:invoke(remote, options, handler)
	assert(remote:IsA("RemoteFunction"), `{remote:GetFullName()} is not a RemoteFunction`)
	local allowed = self:guard(remote, options)

	remote.OnServerInvoke = function(player, ...)
		if allowed(player, ...) then
			return handler(player, ...)
		end
		return nil
	end
end

-- A remote the game never fires. Exploit tools that dump or fuzz remotes
-- tend to fire it; a normal client never will.
function Remotes:decoy(name, parent)
	local remote = Instance.new("RemoteEvent")
	remote.Name = name
	remote.Parent = parent
	remote.OnServerEvent:Connect(function(player)
		self.report(player, "decoy", name)
	end)
	return remote
end

function Remotes:forget(player)
	for _, tracker in self.trackers do
		tracker:forget(player)
	end
end

return Remotes
