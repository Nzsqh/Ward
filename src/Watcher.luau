-- Samples every character on the server and runs Movement checks on it.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Movement = require(script.Parent.Movement)

local GROUND_BOX = Vector3.new(3, 1, 3)
local WATER_PROBE = Vector3.new(2, 2, 2)

local Watcher = {}
Watcher.__index = Watcher

function Watcher.new(config, report)
	return setmetatable({
		config = config,
		report = report,
		states = {},
		exemptUntil = {},
	}, Watcher)
end

function Watcher:start()
	local elapsed = 0
	self.connection = RunService.Heartbeat:Connect(function(dt)
		elapsed += dt
		if elapsed < self.config.interval then
			return
		end
		elapsed = 0

		local now = os.clock()
		for _, player in Players:GetPlayers() do
			local ok, err = pcall(self.check, self, player, now)
			if not ok then
				warn(`[Ward] movement check failed for {player.Name}: {err}`)
			end
		end
	end)
end

function Watcher:stop()
	if self.connection then
		self.connection:Disconnect()
		self.connection = nil
	end
end

function Watcher:exempt(player, seconds)
	local untilTime = os.clock() + seconds
	self.exemptUntil[player] = math.max(self.exemptUntil[player] or 0, untilTime)
end

function Watcher:forget(player)
	self.states[player] = nil
	self.exemptUntil[player] = nil
end

local function newState(character, humanoid, root, now)
	local state = Movement.newState(root.Position, now)
	state.root = root

	local raycast = RaycastParams.new()
	raycast.FilterType = Enum.RaycastFilterType.Exclude
	raycast.FilterDescendantsInstances = { character }
	raycast.RespectCanCollide = true
	raycast.CollisionGroup = root.CollisionGroup
	state.raycast = raycast

	local overlap = OverlapParams.new()
	overlap.FilterType = Enum.RaycastFilterType.Exclude
	overlap.FilterDescendantsInstances = { character }
	overlap.RespectCanCollide = true
	overlap.CollisionGroup = root.CollisionGroup
	overlap.MaxParts = 8
	state.overlap = overlap

	-- Distance from the root's center down to the floor when standing.
	local legs = if humanoid.RigType == Enum.HumanoidRigType.R6 then 2 else 0
	state.floorOffset = humanoid.HipHeight + root.Size.Y / 2 + legs

	return state
end

local function inWater(position)
	local region = Region3.new(position - WATER_PROBE, position + WATER_PROBE):ExpandToGrid(4)
	local materials = workspace.Terrain:ReadVoxels(region, 4)
	local size = materials.Size
	for x = 1, size.X do
		for y = 1, size.Y do
			for z = 1, size.Z do
				if materials[x][y][z] == Enum.Material.Water then
					return true
				end
			end
		end
	end
	return false
end

-- Checks the straight line between the last two samples for an anchored,
-- collidable part. To avoid flagging corner grazes the line must either go
-- all the way through something thicker than minWallThickness, or end up
-- with the root inside the part it hit.
function Watcher:passedThrough(state, root, position)
	local from = state.last
	local direction = position - from
	if direction.Magnitude < 0.5 then
		return nil
	end

	local hit = workspace:Raycast(from, direction, state.raycast)
	if not hit or not hit.Instance.Anchored then
		return nil
	end

	local back = workspace:Raycast(position, -direction, state.raycast)
	if back then
		local thickness = (back.Position - hit.Position).Magnitude
		if back.Instance == hit.Instance and thickness >= self.config.minWallThickness then
			return hit.Instance.Name
		end
		return nil
	end

	for _, part in workspace:GetPartsInPart(root, state.overlap) do
		if part == hit.Instance then
			return part.Name
		end
	end
	return nil
end

function Watcher:sense(state, sample, root)
	local config = self.config
	local position = sample.position

	local reach = state.floorOffset - GROUND_BOX.Y / 2 + config.groundedMargin
	local ground = workspace:Blockcast(CFrame.new(position), GROUND_BOX, Vector3.new(0, -reach, 0), state.raycast)
	sample.grounded = ground ~= nil

	if ground and not ground.Instance.Anchored then
		local velocity = ground.Instance.AssemblyLinearVelocity
		sample.platformSpeed = Vector3.new(velocity.X, 0, velocity.Z).Magnitude
	end

	if not sample.grounded then
		sample.supported = #workspace:GetPartBoundsInRadius(position, config.supportRadius, state.overlap) > 0
		if not sample.supported then
			sample.inWater = inWater(position)
		end
	end

	if config.noclip then
		sample.blocked = self:passedThrough(state, root, position)
	end
end

function Watcher:check(player, now)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = humanoid and humanoid.RootPart
	if not root or humanoid.Health <= 0 then
		self.states[player] = nil
		return
	end

	local state = self.states[player]
	if not state or state.root ~= root then
		self.states[player] = newState(character, humanoid, root, now)
		return
	end

	local config = self.config
	local exempt = (self.exemptUntil[player] or 0) > now
	if root.Anchored or humanoid.SeatPart or humanoid.PlatformStand then
		exempt = true
	end

	local walkSpeed = humanoid.WalkSpeed
	if config.getWalkSpeed then
		walkSpeed = config.getWalkSpeed(player, humanoid)
	end

	local jumpHeight = humanoid.JumpHeight
	if humanoid.UseJumpPower then
		jumpHeight = humanoid.JumpPower ^ 2 / (2 * workspace.Gravity)
	end

	local sample = {
		position = root.Position,
		time = now,
		exempt = exempt,
		ping = player:GetNetworkPing(),
		gravity = workspace.Gravity,
		walkSpeed = walkSpeed,
		jumpHeight = jumpHeight,
	}
	if not exempt then
		self:sense(state, sample, root)
	end

	local result = Movement.step(state, sample, config)
	if not result then
		return
	end

	self.report(player, result.kind, result.detail)
	if config.setback and character.Parent then
		character:PivotTo(CFrame.new(result.setback) * root.CFrame.Rotation)
		root.AssemblyLinearVelocity = Vector3.zero
	end
end

return Watcher
