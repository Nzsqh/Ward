local Config = {}

Config.defaults = {
	-- Log what would happen instead of kicking or banning. Useful while tuning.
	dryRun = false,
	logFlags = true,
	trustedUserIds = {},
	kickMessage = "You were removed for suspicious activity. If this was a mistake, please rejoin.",

	movement = {
		enabled = true,
		interval = 0.1,
		setback = true,
		setbackGrace = 0.4,

		speedTolerance = 1.2,
		speedBuffer = 3,
		window = 1,
		maxTimeCredit = 3,
		maxPing = 1,
		teleportDistance = 40,
		getWalkSpeed = false,

		airBuffer = 3,
		groundedMargin = 1.5,
		supportRadius = 3.5,

		noclip = true,
		minWallThickness = 0.5,
	},

	remotes = {
		rate = 10,
		burst = 20,
		decoys = {},
	},

	violations = {
		decayPerSecond = 0.5,
		weights = {
			speed = 2,
			teleport = 8,
			fly = 4,
			noclip = 6,
			remote = 10,
			rate = 2,
			decoy = 100,
		},
		actions = {
			{ at = 40, action = "kick" },
		},
	},

	ban = {
		duration = 7 * 24 * 60 * 60,
		displayReason = "Cheating",
		privateReason = "Flagged by Ward",
		excludeAltAccounts = false,
		applyToUniverse = true,
	},
}

local function isList(value)
	return next(value) == nil or #value > 0
end

local function merge(defaults, overrides, path)
	local result = table.clone(defaults)

	for key, value in overrides do
		local name = if path then `{path}.{key}` else tostring(key)
		local default = defaults[key]

		if default == nil then
			error(`unknown config option "{name}"`, 0)
		elseif default ~= false and type(value) ~= type(default) then
			error(`config option "{name}" should be a {type(default)}, got {type(value)}`, 0)
		end

		if type(default) == "table" and not isList(default) then
			result[key] = merge(default, value, name)
		else
			result[key] = value
		end
	end

	return result
end

function Config.merge(overrides)
	return merge(Config.defaults, overrides or {})
end

return Config
