<h1 align="center">🛡️ Ward</h1>

<p align="center">
  <b>Anti-cheat côté serveur pour Roblox. Verrouille tes remotes, attrape le speedhack, le fly, le noclip et la téléportation, et laisse tranquilles les joueurs qui ont juste du lag.</b>
</p>

<p align="center">
  <a href="README.md">English</a> · <b>Français</b>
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

## Pourquoi côté serveur

Ward ne cherche pas à détecter les exécuteurs côté client. Tout ce qui tourne sur le client peut être supprimé ou falsifié par l'exploiteur. Toutes les vérifications tournent donc sur le serveur et ne regardent que ce que le serveur voit vraiment : les positions répliquées des personnages et les arguments envoyés par les remotes.

## Fonctionnalités

- **Protection des remotes** : vérification du type et des limites de chaque argument, limite d'appels, et remotes leurres que seuls les outils d'exploit déclenchent.
- **Mouvements** : speed, téléportation, fly (vol stationnaire et sauts en l'air compris) et noclip, avec retour à la dernière position valide.
- **Validation des actions** : vérification de distance et cooldowns par joueur pour contrôler ce que les joueurs demandent au serveur.
- **Sanctions** : un score de suspicion qui baisse avec le temps, avec des seuils configurables pour kick, bannir (`Players:BanAsync`) ou appeler ta propre fonction.
- **Tolérance au lag** : les vérifications tiennent compte du ping et des coupures de réplication, et un seul signalement ne suffit jamais à kick quelqu'un.

## Installation

Avec Rojo, copie `src` dans ton projet (ou ajoute ce dépôt en sous-module git) et place-le côté serveur :

```json
"ServerScriptService": {
  "Ward": { "$path": "chemin/vers/ward/src" }
}
```

Sans Rojo, construis un fichier modèle et insère-le dans ServerScriptService :

```
rojo build -o Ward.rbxm
```

## Utilisation

```lua
local Ward = require(game:GetService("ServerScriptService").Ward)

Ward.start({
	dryRun = true, -- logs uniquement, le temps de régler Ward pour ton jeu
})
```

Ça suffit pour lancer les vérifications de mouvement. Les remotes doivent être enregistrés auprès de Ward pour être protégés :

```lua
Ward.event(remotes.Hit, {
	args = { { type = "Instance", className = "Model", within = workspace } },
	rate = 5,
}, function(player, target)
	if not Ward.near(player, target, 10) then
		return
	end
	-- infliger les dégâts
end)

Ward.invoke(remotes.Buy, {
	args = { { type = "string", oneOf = { "Sword", "Shield" } } },
	rate = 2,
}, function(player, item)
	-- lire le prix sur le serveur, vérifier le solde du joueur
end)
```

Les appels trop fréquents ou avec de mauvais arguments n'atteignent jamais ta fonction. Voir `example/Server.server.luau` pour une configuration complète.

### Types d'arguments

| Type | Options |
| --- | --- |
| `number` | `min`, `max`, `integer` (NaN et inf sont toujours refusés) |
| `string` | `maxLength` (200 par défaut), `oneOf` (l'UTF-8 invalide est refusé) |
| `boolean` | |
| `Vector3` | `maxMagnitude` |
| `CFrame` | |
| `Instance` | `className` (utilise `IsA`), `within` (doit être un descendant) |
| `array` | `of` (spec de chaque élément), `maxLength` (50 par défaut) |
| `table` | `fields` (les clés inconnues sont refusées) |

Chaque spec peut être un nom de type (`"number"`) ou une table, et chaque table accepte `optional = true`. Les arguments en trop sont refusés.

### API

| Fonction | |
| --- | --- |
| `Ward.start(config?)` | Lance les vérifications. À appeler une fois. |
| `Ward.event(remote, options, handler)` | Protège un RemoteEvent ou UnreliableRemoteEvent. Renvoie la connexion. |
| `Ward.invoke(remote, options, handler)` | Protège une RemoteFunction. Les appels refusés renvoient `nil`. |
| `Ward.flag(player, kind, detail?, points?)` | Signale une infraction depuis ton propre code. |
| `Ward.exempt(player, seconds)` | Met en pause les vérifications de mouvement (tremplins, recul, dash). |
| `Ward.teleport(player, cframe)` | Déplace un joueur sans qu'il soit signalé. |
| `Ward.near(player, target, distance)` | Vérifie la distance avec un Vector3, une BasePart ou un Model, avec une marge pour le ping. |
| `Ward.cooldown(seconds)` | Cooldown par joueur avec `:ready(player)`. |
| `Ward.onFlag(callback)` | Appelée avec `(player, kind, detail, score)`. Renvoie une fonction pour la retirer. |
| `Ward.score(player)` | Score de suspicion actuel. |

## Configuration

Tout est optionnel. Une option inconnue ou du mauvais type déclenche une erreur, pour qu'une faute de frappe ne passe pas inaperçue. Les valeurs par défaut sont dans `src/Config.luau`.

```lua
Ward.start({
	trustedUserIds = { 12345 }, -- signalés et loggés, jamais sanctionnés

	movement = {
		speedTolerance = 1.2, -- multiplicateur du WalkSpeed
		noclip = false,       -- si ton jeu a des portes gérées côté client
		getWalkSpeed = function(player, humanoid)
			return humanoid.WalkSpeed
		end,
	},

	remotes = {
		rate = 10,  -- appels par seconde et par remote, par défaut
		burst = 20,
		decoys = { "GiveCoins", "AdminCommand" },
	},

	violations = {
		decayPerSecond = 0.5,
		actions = {
			{ at = 40, action = "kick" },
			{ at = 100, action = "ban" },
			{ at = 20, action = function(player, kind)
				-- tes logs, un webhook, une file de modération...
			end },
		},
	},

	ban = {
		duration = 7 * 24 * 60 * 60, -- en secondes, -1 pour permanent
		excludeAltAccounts = false,
	},
})
```

Poids par défaut : speed 2, téléportation 8, fly 4, noclip 6, mauvais arguments 10, limite d'appels 2, leurre 100. Avec la baisse par défaut de 0,5 par seconde, un joueur doit être signalé plusieurs fois en peu de temps pour atteindre le seuil de kick. Le bannissement est désactivé tant que tu n'ajoutes pas d'action `ban`.

## Comment marchent les vérifications de mouvement

Le serveur relève la position de chaque personnage 10 fois par seconde.

- **Speed et téléportation** : la distance horizontale depuis un point d'ancrage est comparée à `WalkSpeed × tolérance × temps + marge de ping`. Quand la réplication se coupe, le temps continue de compter (jusqu'à 3 s) : le rattrapage après un pic de lag reste autorisé, mais la vitesse moyenne reste limitée.
- **Fly** : tant qu'un joueur n'est ni au sol, ni en train de grimper, ni dans l'eau, il doit rester sous la courbe d'un saut normal depuis le dernier endroit où il se tenait. Le vol stationnaire, les sauts en l'air et la lévitation lente la dépassent en une seconde environ. Si le client arrête d'envoyer des positions en l'air, la courbe se met en pause jusqu'à 3 s.
- **Noclip** : un raycast entre deux positions successives, contre les parts ancrées et solides (en respectant les groupes de collision). Il ne signale que si la ligne traverse quelque chose de plus épais que `minWallThickness`, ou si le joueur finit à l'intérieur de la part.

En cas de signalement, le joueur est renvoyé à sa dernière position valide. Rien ne lit la vélocité ou l'état du Humanoid envoyés par le client, puisque le client contrôle les deux.

## À savoir

- **Règle le WalkSpeed côté serveur.** Les scripts de sprint côté client ne sont pas répliqués : le serveur verrait des joueurs aller plus vite que leur WalkSpeed. Change le WalkSpeed sur le serveur ou renvoie la bonne valeur avec `getWalkSpeed`.
- **Utilise `Ward.teleport` ou `Ward.exempt`** dès que ton code déplace ou pousse des joueurs (tremplins, recul, dash, planeur). Les joueurs assis, en `PlatformStand` ou avec un root ancré sont ignorés automatiquement.
- **Plateformes mobiles** : sur une plateforme non ancrée, sa vitesse s'ajoute à la marge. Les plateformes ancrées déplacées par tween n'ont pas de vélocité, leurs passagers peuvent donc être signalés : exempte-les ou déplace la plateforme avec la physique.
- **Voler le long d'un mur n'est pas détecté.** Toute part à quelques studs compte comme un appui pour grimper. C'est voulu : sinon les échelles, les TrussParts et les sauts contre les murs seraient signalés.
- **Noclip et collisions côté client** : si ton jeu ouvre des portes ou change les collisions uniquement côté client, désactive `noclip` ou fais ces changements sur le serveur.
- **Le serveur ne voit pas tout.** Aimbot, ESP, autoclickers sous tes limites d'appels et exploits d'interface ressemblent à des actions normales pour le serveur. La meilleure défense reste une logique de jeu qui ne fait pas confiance au client : prix, dégâts, cooldowns et distances décidés sur le serveur.

Commence avec `dryRun = true`, joue normalement (y compris avec un ping élevé, simulable dans les réglages réseau de Studio) et regarde ce qui est loggé avant d'activer les sanctions.

## Tests

La logique de détection (mouvements, validation des arguments, limites d'appels, score) ne dépend pas de Roblox et se teste avec la CLI [Luau](https://github.com/luau-lang/luau/releases) :

```
luau tests/run.luau
```

Les parties qui utilisent le moteur (raycasts, remotes, bans) se vérifient dans Studio. Lance la place de dev, appuie sur Play, passe la barre de commande côté client et essaie :

```
rojo serve dev.project.json
```

```lua
-- téléportation
game.Players.LocalPlayer.Character:PivotTo(CFrame.new(300, 5, 0))

-- speed (puis marche)
game.Players.LocalPlayer.Character.Humanoid.WalkSpeed = 60

-- fly : la gravité côté client n'est pas répliquée, puis saute
workspace.Gravity = 0

-- noclip (puis traverse le mur)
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

Chaque essai doit apparaître dans la sortie comme un signalement. L'exemple tourne en mode dry-run, tu ne seras donc pas kick.

## Développement

Les outils sont fixés dans `rokit.toml` (Rojo, Selene, StyLua) :

```
rokit install
stylua src tests example
selene src example
```

## Contribuer

Les rapports de bugs et les pull requests sont les bienvenus, surtout les faux positifs avec un moyen de les reproduire. Voir [CONTRIBUTING.md](CONTRIBUTING.md).

## Licence

[MIT](LICENSE)
