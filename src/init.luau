local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(script.Config)
local Cooldown = require(script.Cooldown)
local Remotes = require(script.Remotes)
local Violations = require(script.Violations)
local Watcher = require(script.Watcher)

local Ward = {}

local config
local violations
local watcher
local remotes
local listeners = {}
local cooldowns = {}

local function describe(player)
	return `{player.Name} ({player.UserId})`
end

local function requireStarted()
	assert(config, "Ward.start() has not been called")
end

local function ban(player, reason)
	local settings = config.ban
	local ok, err = pcall(function()
		Players:BanAsync({
			UserIds = { player.UserId },
			Duration = settings.duration,
			DisplayReason = settings.displayReason,
			PrivateReason = `{settings.privateReason}: {reason}`,
			ExcludeAltAccounts = settings.excludeAltAccounts,
			ApplyToUniverse = settings.applyToUniverse,
		})
	end)
	if not ok then
		warn(`[Ward] BanAsync failed for {describe(player)}, kicking instead: {err}`)
		player:Kick(config.kickMessage)
	end
end

local function punish(player, action, kind)
	if config.dryRun or table.find(config.trustedUserIds, player.UserId) then
		print(`[Ward] would {tostring(action)} {describe(player)} for {kind}`)
		return
	end

	if action == "kick" then
		player:Kick(config.kickMessage)
	elseif action == "ban" then
		task.spawn(ban, player, kind)
	elseif type(action) == "function" then
		task.spawn(action, player, kind)
	end
end

function Ward.start(overrides)
	assert(not config, "Ward.start() was already called")
	config = Config.merge(overrides)

	violations = Violations.new(config.violations)
	remotes = Remotes.new(config.remotes, Ward.flag)
	watcher = Watcher.new(config.movement, Ward.flag)

	if config.movement.enabled then
		watcher:start()
	end
	for _, name in config.remotes.decoys do
		remotes:decoy(name, ReplicatedStorage)
	end

	Players.PlayerRemoving:Connect(function(player)
		violations:forget(player)
		watcher:forget(player)
		remotes:forget(player)
		for _, cooldown in cooldowns do
			cooldown:forget(player)
		end
	end)
end

-- Records a violation. Built-in kinds use the weights from the config;
-- custom kinds can pass their own points (default 1).
function Ward.flag(player, kind, detail, points)
	requireStarted()
	if not player.Parent then
		return
	end

	local score, action = violations:add(player, kind, points)
	if config.logFlags then
		warn(string.format("[Ward] %s flagged for %s: %s (score %.0f)", describe(player), kind, detail or "-", score))
	end
	for _, listener in listeners do
		task.spawn(listener, player, kind, detail, score)
	end
	if action then
		punish(player, action, kind)
	end
end

function Ward.score(player)
	requireStarted()
	return violations:score(player)
end

function Ward.onFlag(listener)
	table.insert(listeners, listener)
	return function()
		local index = table.find(listeners, listener)
		if index then
			table.remove(listeners, index)
		end
	end
end

function Ward.event(remote, options, handler)
	requireStarted()
	return remotes:event(remote, options, handler)
end

function Ward.invoke(remote, options, handler)
	requireStarted()
	remotes:invoke(remote, options, handler)
end

-- Turns off movement checks for a player for a while. Call this before
-- anything that moves players in ways a normal character can't: launch pads,
-- knockback, dashes, cutscenes.
function Ward.exempt(player, seconds)
	requireStarted()
	watcher:exempt(player, seconds)
end

-- Server-side teleport that won't be flagged.
function Ward.teleport(player, cframe)
	requireStarted()
	local character = player.Character
	if not character then
		return
	end
	local ping = math.min(player:GetNetworkPing(), config.movement.maxPing)
	watcher:exempt(player, 0.5 + ping * 2)
	character:PivotTo(cframe)
end

-- True if the player's character is within `maxDistance` of a position,
-- BasePart or Model, with a little slack for latency.
function Ward.near(player, target, maxDistance)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = humanoid and humanoid.RootPart
	if not root then
		return false
	end

	local position = if typeof(target) == "Vector3" then target else target:GetPivot().Position
	local slack = humanoid.WalkSpeed * math.min(player:GetNetworkPing(), 1)
	return (root.Position - position).Magnitude <= maxDistance + slack
end

-- Per-player cooldown, cleaned up automatically when players leave.
function Ward.cooldown(seconds)
	local cooldown = Cooldown.new(seconds)
	table.insert(cooldowns, cooldown)
	return cooldown
end

return Ward
