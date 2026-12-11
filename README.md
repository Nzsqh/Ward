<h1 align="center">🛡️ Ward</h1>

<p align="center">
  <b>Server-side anti-cheat for Roblox. Locks down your remotes, catches speed, fly, noclip and teleport exploits, and stays quiet when players are just lagging.</b>
</p>

<p align="center">
  <b>English</b> · <a href="README.fr.md">Français</a>
</p>

<p align="center">
  <a href="https://github.com/Nzsqh/Ward/actions/workflows/ci.yml"><img alt="CI" src="https://github.com/Nzsqh/Ward/actions/workflows/ci.yml/badge.svg"></a>
  <img alt="language: Luau" src="https://img.shields.io/badge/language-Luau-00a2ff?logo=lua&logoColor=white">
  <img alt="Roblox" src="https://img.shields.io/badge/Roblox-server--side-e2231a?logo=roblox&logoColor=white">
  <img alt="sync: Rojo 7" src="https://img.shields.io/badge/sync-Rojo%207-c0392b">
  <a href="LICENSE"><img alt="license: MIT" src="https://img.shields.io/badge/license-MIT-c2185b"></a>
  <img alt="status: alpha" src="https://img.shields.io/badge/status-alpha-e3a33b">
</p>

```text
[Ward] Player1 (123456) flagged for teleport: moved 152.3 studs, allowed 25.0 (score 8)
[Ward] Player1 (123456) flagged for remote: Buy: argument 1: unexpected value "Admin" (score 18)
[Ward] Player2 (654321) flagged for fly: 14.2 studs above a normal jump (score 4)
```

## Why server-side

Ward doesn't try to detect executors on the client. Anything running on the client can be removed or faked by the exploiter, so every check runs on the server and only looks at what the server can actually see: replicated character positions and the arguments sent through remotes.

## Features

- **Remote protection**: type and range checks on every argument, rate limits, and decoy remotes that only exploit tools ever fire.
- **Movement checks**: speed, teleport, fly (including hover and air jumps) and noclip, with a setback to the last valid position.
- **Action helpers**: distance checks and per-player cooldowns for validating what players ask the server to do.
- **Sanctions**: a suspicion score that decays over time, with configurable thresholds for kick, ban (`Players:BanAsync`) or your own callback.
- **Lag tolerance**: movement checks account for ping and replication stalls, and a single flag is never enough to kick anyone.

## Installation

With Rojo, copy `src` into your project (or add this repo as a git submodule) and map it somewhere on the server:

```json
"ServerScriptService": {
  "Ward": { "$path": "path/to/ward/src" }
}
```

Without Rojo, build a model file and insert it into ServerScriptService:

```
rojo build -o Ward.rbxm
```

## Usage

```lua
local Ward = require(game:GetService("ServerScriptService").Ward)

Ward.start({
	dryRun = true, -- log only while you tune it for your game
})
```

That's enough to get the movement checks running. Remotes have to be registered with Ward to be protected:

```lua
Ward.event(remotes.Hit, {
	args = { { type = "Instance", className = "Model", within = workspace } },
	rate = 5,
}, function(player, target)
	if not Ward.near(player, target, 10) then
		return
	end
	-- deal damage
end)

Ward.invoke(remotes.Buy, {
	args = { { type = "string", oneOf = { "Sword", "Shield" } } },
	rate = 2,
}, function(player, item)
	-- look up the price on the server, check the player's balance
end)
```

Calls that are too frequent or have bad arguments never reach your handler. See `example/Server.server.luau` for a complete setup.

### Argument types

| Type | Options |
| --- | --- |
| `number` | `min`, `max`, `integer` (NaN and inf are always rejected) |
| `string` | `maxLength` (default 200), `oneOf` (invalid UTF-8 is rejected) |
| `boolean` | |
| `Vector3` | `maxMagnitude` |
| `CFrame` | |
| `Instance` | `className` (uses `IsA`), `within` (must be a descendant) |
| `array` | `of` (spec for each item), `maxLength` (default 50) |
| `table` | `fields` (unknown keys are rejected) |

Every spec can be a type name (`"number"`) or a table, and every table spec accepts `optional = true`. Extra arguments are rejected.

### API

| Function | |
| --- | --- |
| `Ward.start(config?)` | Starts the checks. Call once. |
| `Ward.event(remote, options, handler)` | Protects a RemoteEvent or UnreliableRemoteEvent. Returns the connection. |
| `Ward.invoke(remote, options, handler)` | Protects a RemoteFunction. Rejected calls return `nil`. |
| `Ward.flag(player, kind, detail?, points?)` | Reports a violation from your own code. |
| `Ward.exempt(player, seconds)` | Pauses movement checks (launch pads, knockback, dashes). |
| `Ward.teleport(player, cframe)` | Moves a player without getting them flagged. |
| `Ward.near(player, target, distance)` | Distance check against a Vector3, BasePart or Model, with ping slack. |
| `Ward.cooldown(seconds)` | Per-player cooldown with `:ready(player)`. |
| `Ward.onFlag(callback)` | Called with `(player, kind, detail, score)`. Returns a function that removes it. |
| `Ward.score(player)` | Current suspicion score. |

## Configuration

Everything is optional. Unknown or mistyped options raise an error, so typos don't fail silently. Defaults are in `src/Config.luau`.

```lua
Ward.start({
	trustedUserIds = { 12345 }, -- flagged and logged, never punished

	movement = {
		speedTolerance = 1.2, -- multiplier on WalkSpeed
		noclip = false,       -- if your game has client-side doors
		getWalkSpeed = function(player, humanoid)
			return humanoid.WalkSpeed
		end,
	},

	remotes = {
		rate = 10,  -- default calls per second per remote
		burst = 20,
		decoys = { "GiveCoins", "AdminCommand" },
	},

	violations = {
		decayPerSecond = 0.5,
		actions = {
			{ at = 40, action = "kick" },
			{ at = 100, action = "ban" },
			{ at = 20, action = function(player, kind)
				-- your own logging, webhook, moderation queue...
			end },
		},
	},

	ban = {
		duration = 7 * 24 * 60 * 60, -- seconds, -1 for permanent
		excludeAltAccounts = false,
	},
})
```

Default weights: speed 2, teleport 8, fly 4, noclip 6, bad remote arguments 10, rate limit 2, decoy 100. With the default decay of 0.5 per second, a player needs to be flagged repeatedly in a short time to reach the kick threshold. Bans are off unless you add a `ban` action.

## How the movement checks work

The server samples every character 10 times a second.

- **Speed and teleport**: horizontal distance from an anchor point is compared with `WalkSpeed × tolerance × time + ping slack`. When replication stalls the clock keeps running (up to 3 s), so the burst of movement after a lag spike is still allowed, while the average speed stays bounded.
- **Fly**: while a player isn't standing, climbing or swimming, they have to stay under the arc of a normal jump from where they last stood. Hovering, air jumps and slow floating all go over it within about a second. If the client stops sending positions mid-air, the arc pauses for up to 3 s.
- **Noclip**: a raycast between consecutive positions against anchored, collidable parts (respecting collision groups). It only flags when the line goes through something thicker than `minWallThickness`, or when the player ends up inside the part.

On a flag the player is moved back to their last valid position. Nothing reads the client's velocity or humanoid state, since the client controls both.

## Things to know

- **Set WalkSpeed on the server.** Client-side sprint scripts don't replicate, so the server would see players moving faster than their WalkSpeed. Either change WalkSpeed on the server or return the right value from `getWalkSpeed`.
- **Use `Ward.teleport` or `Ward.exempt`** whenever your own code moves players or pushes them around (launch pads, knockback, dashes, gliding). Players in seats, with `PlatformStand`, or with an anchored root are skipped automatically.
- **Moving platforms**: standing on an unanchored platform adds its speed to the allowance. Anchored platforms moved by tweening have no velocity, so riders may get flagged; exempt them or move the platform with physics.
- **Flying along walls isn't detected.** Any part within a few studs counts as something to climb on. This is deliberate: catching it would flag ladders, trusses and wall jumps.
- **Noclip and client-side collision**: if your game opens doors or changes collision on the client only, turn `noclip` off or make those changes on the server.
- **Server-side checks can't see everything.** Aimbots, ESP, auto-clickers within your rate limits and UI exploits look like normal input to the server. The best defense there is game logic that doesn't trust the client: prices, damage, cooldowns and distances decided on the server.

Start with `dryRun = true`, play your game normally (including with high ping, which you can simulate in Studio under Network settings), and look at what gets logged before turning punishments on.

## Tests

The detection logic (movement checks, argument validation, rate limits, scoring) has no Roblox dependencies and is tested with the standalone [Luau](https://github.com/luau-lang/luau/releases) CLI:

```
luau tests/run.luau
```

The parts that use the engine (raycasts, remotes, bans) need to be checked in Studio. Serve the dev place, press Play, switch the command bar to the client, and try:

```
rojo serve dev.project.json
```

```lua
-- teleport
game.Players.LocalPlayer.Character:PivotTo(CFrame.new(300, 5, 0))

-- speed (then walk around)
game.Players.LocalPlayer.Character.Humanoid.WalkSpeed = 60

-- fly: client-side gravity doesn't replicate, then jump
workspace.Gravity = 0

-- noclip (then walk through the wall)
game:GetService("RunService").Stepped:Connect(function()
	for _, part in game.Players.LocalPlayer.Character:GetDescendants() do
		if part:IsA("BasePart") then
			part.CanCollide = false
		end
	end
end)

-- remotes
game.ReplicatedStorage.Buy:InvokeServer("Admin")
game.ReplicatedStorage.Buy:InvokeServer(0 / 0)
game.ReplicatedStorage.GiveCoins:FireServer()
```

Each should show up in the output as a flag. The example runs in dry-run mode, so you won't be kicked.

## Development

Tools are pinned in `rokit.toml` (Rojo, Selene, StyLua):

```
rokit install
stylua src tests example
selene src example
```

## Contributing

Bug reports and pull requests are welcome, especially false positives with a way to reproduce them. See [CONTRIBUTING.md](CONTRIBUTING.md).

## License

[MIT](LICENSE)
