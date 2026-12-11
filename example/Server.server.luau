-- Example setup. Rojo puts this next to Ward in ServerScriptService when
-- you serve dev.project.json.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Ward = require(ServerScriptService.Ward)

Ward.start({
	dryRun = true,
	remotes = {
		decoys = { "GiveCoins" },
	},
	violations = {
		actions = {
			{ at = 40, action = "kick" },
			{ at = 100, action = "ban" },
		},
	},
})

Ward.onFlag(function(player, kind, detail, score)
	-- Send to your own analytics or moderation tools here.
	print(player.Name, kind, detail, score)
end)

local function makeRemote(className, name)
	local remote = Instance.new(className)
	remote.Name = name
	remote.Parent = ReplicatedStorage
	return remote
end

-- Melee hit: the client says what it hit, the server decides if that's
-- plausible.
local hit = makeRemote("RemoteEvent", "Hit")
local swing = Ward.cooldown(0.4)

Ward.event(hit, {
	args = { { type = "Instance", className = "Model", within = workspace } },
	rate = 5,
}, function(player, target)
	if not swing:ready(player) then
		return
	end
	if not Ward.near(player, target, 10) then
		Ward.flag(player, "reach", target.Name, 3)
		return
	end

	local humanoid = target:FindFirstChildOfClass("Humanoid")
	if humanoid and target ~= player.Character then
		humanoid:TakeDamage(10)
	end
end)

-- Shop: prices live on the server, the client only names the item.
local prices = { Sword = 100, Shield = 150 }
local buy = makeRemote("RemoteFunction", "Buy")

Ward.invoke(buy, {
	args = { { type = "string", oneOf = { "Sword", "Shield" } } },
	rate = 2,
	burst = 4,
}, function(player, item)
	local coins = player:GetAttribute("Coins") or 0
	if coins < prices[item] then
		return false
	end
	player:SetAttribute("Coins", coins - prices[item])
	return true
end)

-- Moving players from the server should go through Ward.teleport, or the
-- teleport check will flag them.
Players.PlayerAdded:Connect(function(player)
	player:SetAttribute("Coins", 500)
	player.CharacterAdded:Connect(function()
		task.wait(3)
		Ward.teleport(player, CFrame.new(0, 10, 0))
	end)
end)
