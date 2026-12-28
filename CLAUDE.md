# game-framework

The base of the user's Roblox games. A game is a copy of this repository with its own code in `src/features`. Everything else is shared.
The user writes to you in French, while code, docs and commit messages are in English.

## How it works

Nobody edits scripts in Studio. The code lives in `src/`, and four tools take it to the game:

1. **embr** installs the packages and the tools, and runs the scripts of `ember.toml`.
2. **rogen** reads `default.rogen.json`, looks at the name of each file of `src/features`, and writes `default.project.json`, which says where each one goes in the game.
3. **larvae** turns `src/` into plain Luau in `dist/`: `const` becomes something Roblox reads, and `@pkg/signal` becomes a path of the game.
4. **Rojo** sends `dist/` to Studio, or builds `game.rbxl`. With several places, each has a project of its own in `.places`, see [Places](#places).

`embr dev` keeps all four running. **Lune** runs the scripts of the project (`lune/`, `src/automations`), and **Lest** the tests.

When the game starts, the Loader of each side (`src/bootstrap`) does this, in order:

1. It requires every module of its `Features` folder, plus a few addons.
2. It calls each `init`, one at a time, the highest `priority` first.
3. `remotes` runs last, with `priority = -math.huge`, and opens the network.
4. It calls every `start`, all at once.
5. `Lifecycles.connect` connects the other methods, such as `player_added`.
6. On the client, `Interfaces.connect` shows the interfaces.

A module that fails is warned with its trace, and does not stop the others.

## Layout

| Path | Holds | In the game |
| --- | --- | --- |
| `src/features/` | the game, one folder per feature. With several places, a folder for each one and `common`, see [Places](#places) | `Features` of each side |
| `src/addons/shared/` | modules for both sides | `ReplicatedStorage/Addons` |
| `src/addons/server/` | server modules | `ServerScriptService/Addons` |
| `src/addons/client/` | client modules | `StarterPlayerScripts/Addons` |
| `src/bootstrap/` | the two Loaders | `Loader` of each side |
| `src/packages/` | what embr installs: `shared`, `server`, `luau` | `Packages`, `LuauPackages` |
| `src/automations/` | the commands for Roblox, the packages and the lint rules | never |
| `lune/` | small scripts of the project | never |
| `tests/` | Lest specs | never |
| `packages.toml` | the packages you add and the tools | never |
| `patches/` | our changes to packages that are not ours, applied by `embr install` | never |
| `cloud.toml` | passes, products, configs and assets | through generated modules |

### Never edit by hand

| File | Written by |
| --- | --- |
| `src/addons/shared/products.luau`, `configs.luau`, `assets.luau` | `embr run cloud generate`, from `cloud.toml` |
| `cloud.lock.json` | `embr run sync` |
| packages and tools of `ember.toml`, `.packages.sync`, `ember.lock` | `embr run packages`, from `packages.toml` |
| `src/packages/` | `embr install` |
| `default.project.json`, `sourcemap.json`, `dist/`, `.larvae/`, `.places/`, `game.rbxl` | the build |
| `sourcePaths` of `default.rogen.json` | the build, from the places of `cloud.toml` |

The scripts and the indices of `ember.toml` are written by hand.

## Commands

`dev`, `build`, `test`, `fmt`, `serve` and `start` work without `run`. The others need it.

| Command | What it does |
| --- | --- |
| `embr run setup` | for a new computer: installs the packages and tools, the Rojo plugin of Studio and the editor's copies of larvae and Rojo. Then it asks for what `cloud.toml` and `.env` miss, so only a person can answer it |
| `embr start` | a menu of the commands below, for a person |
| `embr dev` | with several places, takes the names of the ones to work on, and asks a person who gives none. It asks to open Studio, then cleans, builds, and watches the files, the packages and Studio. It never ends: run it in the background |
| `embr build` | cleans, then makes `game.rbxl`, or `.places/<place>.rbxl` for each place |
| `embr run place arena [id]` | adds a place to `cloud.toml` and makes its folder. The first time, it also names the place where players start |
| `embr run publish [place]` | syncs `cloud.toml`, builds this folder and publishes it in every place, then makes the release |
| `embr run new Shop` | makes the five files of a feature. `embr run new Shop Service` makes only this one and the ones it requires. `embr run new arena/Race` makes a feature only the arena has |
| `embr run studio`, `game`, `dashboard` | opens the game there, with the `universe` of `cloud.toml`. Takes the name of another place, and `--env test` |
| `embr fmt` | larvae fmt |
| `embr run verify` | the format, `check`, `lint`, `typecheck` and `specs`, in a few seconds. Run it before you say you are done |
| `embr run check` | places, routes, requires, `packages.toml` and `cloud.toml` |
| `embr run lint` | larvae lint, with the [rules](#rules) of this project |
| `embr run typecheck` | luau-lsp, the same errors the editor shows |
| `embr run specs` | `tests/lune` |
| `embr test` | builds the place and runs `tests/engine` in a Studio of its own |
| `embr run add scope/name` | adds a package. `wally:scope/name` takes it from another index. A new every-luau library goes to `ember.toml` only |
| `embr run remove badge` | removes one, by its alias |
| `embr run packages` | brings `packages.toml` and `ember.toml` together, then installs |
| `embr run plan`, `sync`, `wait`, `import`, `doctor` | short forms of `embr run cloud <command>`, see [below](#passes-products-and-configs) |
| `embr run release watch` | makes a GitHub release when the place is published. `embr dev` runs it |
| `embr run rollback` | puts an older published version online again. Takes the name of a place |
| `embr run clean` | deletes what the build writes |
| `embr run sourcemap` | writes `sourcemap.json` again |
| `embr run lsp` | updates the editor's copies of larvae and Rojo |

## Features

A feature is one folder of `src/features`, or with several places, of `src/features/common` or `src/features/<place>`. The name of a file says where it goes:

| File | Goes to |
| --- | --- |
| `ShopService.luau`, or anything in `server/` | the server |
| `ShopController.luau`, `ShopInterface.luau`, or anything in `client/` | the client |
| `ShopNetwork.luau`, `ShopConstants.luau`, anything else, or in `shared/` | both |

`Shop@server.luau` routes a single file. `rogen where <file>` says where it lands.

Server code that is not named `*Service` and is not in `server/` goes to every client, who can read it.

### The five files

| File | Its job | Never |
| --- | --- | --- |
| `ShopService` | the rules of the game on the server, and the saved data | trusts a price or a reward sent by a client |
| `ShopController` | the link on the client between the network and the interface | makes instances of the screen |
| `ShopInterface` | what is on the screen, see [Interfaces](#interfaces) | uses the network, or requires its controller |
| `ShopNetwork` | the remotes, see [Network](#network) | |
| `ShopConstants` | the fixed values of both sides | holds a secret: every client can read it |

The files come from `src/automations/templates/feature`. Delete the ones a feature does not need.

### A module

```luau
--!strict

const Profile = require("@addons/server/profile")
const ShopNetwork = require("@features/Shop/ShopNetwork")

const ShopService = {
	priority = 5,
}

function ShopService.init()
	ShopNetwork.Buy:on_invoke(function(player, item)
		return ShopService.buy(player, item)
	end)
end

function ShopService:player_added(player: Player)
	print(`{player.Name} can shop`)
end

return ShopService
```

Every field is optional:

| Field | When |
| --- | --- |
| `dependencies = { Other }` | these modules init first |
| `priority = 5` | then the highest goes first. 0 by default |
| `init(self)` | one module at a time, before the network opens. Connect remotes and set up products here. It can yield, which holds up the whole boot |
| `start(self)` | all at once, when every `init` is done. Use the other modules here |
| `player_added(self, player)`, `player_removing(self, player)` | for the players already there too |
| `character_added(self, player, character)`, `character_removing(self, player, character)` | on every spawn |
| `pre_simulation`, `post_simulation`, `heartbeat` `(self, delta_time)` | every frame |
| `pre_render`, `pre_animation` `(self, delta_time)` | every frame, client only |
| `closing(self)` | the server closes, and waits for it. Server only |

Use these methods instead of connecting `Players.PlayerAdded` or `RunService` yourself. They are in `src/addons/shared/lifecycles.luau`.

### Requires

| Alias | Folder |
| --- | --- |
| `@pkg/signal` | Roblox packages |
| `@luau/png` | pure Luau packages |
| `@serverpkg/...` | server only packages |
| `@addons/shared/volume` | addons |
| `@features/Shop/ShopConstants` | features |
| `@lest` | Lest, in specs only |

Always use an alias, never `script.Parent`. `embr run check` fails when a client module requires a server one. The aliases are in `larvae.toml` and `.luaurc`: change both.

## Places

```toml
[experience]
universe = 123
places = { lobby = 456, arena = 789 }
```

- A game of one place has no `places`, and its features are right in `src/features`: `@features/Shop/ShopConstants`.
- With several, `places` has every one, with the one where players start. The features are in `src/features/common` and `src/features/<place>`: `@features/common/Shop/ShopConstants`.
- `embr run place` does the change from one to several: it moves the features to `common` and rewrites their requires.
- Each place gets the addons, the packages, the Loaders, `src/features/common` and the folder with its name. The code of the arena is not in the lobby at all, so never test `game.PlaceId`.
- `common` cannot require a place, and a place cannot require another one: move what both need to `common`. Two folders cannot have the same file either. `embr run check` says so.
- Passes, products, configs and saved data belong to the game, so every place shares them.
- larvae runs once for all the places: `default.project.json` has the features of all of them, for the editor, the typecheck and the tests. `src/automations/core/layout.luau` writes the config of each place.
- To send players to another place, use `portal`.

## Interfaces

An interface is a plain table too, in a `*Interface` file. `render` returns what to show, made with [Design](https://every-luau.github.io/libraries/design), and the framework puts it in its own ScreenGui.

```luau
const Interfaces = require("@addons/client/interfaces")
const Design = require("@pkg/design")
const Signal = require("@pkg/signal")

const ShopInterface = {
	open = Design.atom(false),
	window = true,

	coins = Design.atom(0),
	buy = Signal.new(),
}

function ShopInterface:render(_void: Design.Void)
	return Design.create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(400, 240),

		[Design.children] = {
			Interfaces.fit(),

			Design.create("TextButton", {
				Size = UDim2.fromScale(1, 1),
				Text = Design.computed(self.coins, function(coins)
					return `{coins} coins`
				end),
				Activated = function()
					self.buy:fire("sword")
				end,
			}),
		},
	})
end

return ShopInterface
```

State goes in through atoms, and what the player does comes out through signals. The controller does both, and opens it:

```luau
function ShopController.init()
	ShopInterface.buy:connect(function(item)
		ShopNetwork.Buy:call(item)
	end)
end

function ShopController:start()
	ShopInterface.open:set(true)
end
```

| Field | What it does |
| --- | --- |
| `render(self, void)` | returns a Design stream, an instance, or a list of them. It runs once, when every feature has started. What is added to `void` goes with the interface |
| `open` | an atom that shows and hides it. Without it, the interface is always there, like a HUD |
| `window = true` | opening it closes the other windows |
| `close_time = 0.3` | it stays that long once closed, to animate with `Design.spring` on `self.open` |
| `gui = { DisplayOrder = 5 }` | the properties of its ScreenGui |

`Interfaces.fit()` in the children of a frame scales it with the screen, from a design made for 1280x720. It takes another resolution.

For an interface made in Studio, return a clone of it, and use `Design(clone, { Design.find "Title" { Text = self.title } })` to fill it.

## Network

A feature defines its remotes in `ShopNetwork`, when it loads:

```luau
const Network = require("@pkg/network")
const Schema = require("@pkg/schema")

return Network.define("Shop", {
	Buy = Network.query(Schema.string(1, 30), Schema.boolean()):client(),
	Restocked = Network.reliable(Schema.string(1, 30)):server(),
})
```

`:client()` or `:server()` is the side that sends. `reliable` is for what matters, `unreliable` for effects, `newest` for a value that keeps changing, and `query` for a question with an answer.

| | Send | Receive |
| --- | --- | --- |
| `:client()` event | `:fire(...)` | `:connect(function(player, ...) end)` |
| `:server()` event | `:fire_client(player, ...)`, `:fire_clients(...)` | `:connect(function(...) end)` |
| `:client()` query | `:call(...)`, a Future | `:on_invoke(function(player, ...) end)` |

The Schema checks the type and the range of each value, on both sides. It does not check that the player may do it: the server still decides the price, the reward and whether the player can pay.

Never call `Network.start` or `Lync.start`. `src/addons/shared/remotes.luau` does it.

## Saved data

`@addons/server/profile` is a [Tome](https://every-luau.github.io/libraries/tome) with a page for each player. It opens when they join, and saves and closes when they leave. To save something new, add a field with a default to its schema. An old save gets the default.

```luau
Profile:observe(function(page)
	page:increment("coins", 10):commit("welcome")

	return nil
end)
```

- What the callback of `observe` returns is cleaned when the page closes, such as a Void. Return nil when there is nothing to clean, or the typecheck fails.
- A change counts once it is committed. `commit` returns nil and a reason when the schema refuses it, such as coins under 0, so check it before you give what was paid for.
- A client only reads: `Tome.client("PlayerData"):await()`, then `data:observe("coins", callback)`.
- The whole page goes to its player. Hide a field with `:set_private_keys({ "field" })`, and show one to everybody with `:set_shared_keys({ "field" })`.
- Never use DataStoreService for player data.

## Passes, products and configs

They are written in `cloud.toml`. `embr run sync` puts them on Roblox, saves their ids in `cloud.lock.json` and writes the modules the game reads. The details are in `src/automations/README.md`.

```toml
[products.coins_1000]
name = "1,000 Coins"
price = 99
gives = { coins = 1000 }
after_publish = true
```

- `gives` adds to numbers of the profile, once per receipt. `src/addons/server/purchases.luau` does it, with no code to write.
- For anything else, leave `gives` out and call `Transaction.product(Products.products.revive.id):set_handler(callback)` in the `init` of the feature. The callback returns true once it is given.
- For a pass: `Transaction.pass(Products.passes.vip.id):observe(callback)`. It runs for who owns it already, and for who buys it now.
- To sell, on a client: `Transaction.product(id):prompt()`.
- For a badge: `Badge.new(Products.badges.first_win.id):give(player)`. Past 5 new badges a day, Roblox asks for Robux: `use_robux` under `[settings]` says whether a sync may pay.
- To read a config: `Configs.get("Example")`, or `Configs.changed("Example", callback)`.
- `after_publish` holds a change until the place is published: `true` for the root place, `"arena"` or `["root", "arena"]` for places named in `places`. Sync first, publish, then sync again, or use `embr run wait`.

`plan` and `check` change nothing on Roblox. **`sync` and `wait` change the real game that players see: never run them unless the user asks.** The key is `ROBLOX_API_KEY` in `.env`. Never print it or commit it.

## Analytics

`src/addons/server/funnels.luau` counts where players stop. Joining, staying 1, 5 and 15 minutes and buying with Robux need no code. Roblox records nothing in Studio.

- Tutorial: put its steps in `TUTORIAL`, at the top of the file, then call `Funnels.tutorial:step(player, "First win")` on the server.
- Shop: the client calls `ShopVisit.open()`, `.view()` and `.close()`. After a purchase with the money of the game, the server calls `Funnels.bought(player)`.

## Admins and debug

`src/addons/server/admin.luau` says who is an admin, in `ROLES` at the top of the file, and starts the console of [Kernel](https://every-luau.github.io/libraries/kernel). The owner of the game, or of its group, needs no line there. A new command is a `Kernel.command` in the `init` of a service.

The debug screen opens with Ctrl+Shift+D, or with `debug` in the console. Everybody has it in Studio and in the test game (`[env.test]` in `cloud.toml`). In the real game, only the role `helper` and above. It shows the fps, the ping, the memory, the character, the server, and the errors and warnings of both sides.

Add what a feature needs. `@addons/client/debug` and `@addons/server/debug` have the same functions:

```luau
Debug.watch("shop", { stock = function() return #items end })
Debug.buttons("shop.actions", { restock = ShopService.restock })
const latency = Debug.graph("save", { unit = "ms", warnAt = 200 })
latency:push(120)
Debug.trace("shop", "sold", { item = "sword" })
```

- Nothing is read or sent while no admin has the screen open. The values of the server only go to them.
- A button of the server gives the player who pressed to its callback. The server checks who presses, but everybody in the test game may.
- `Debug.lori`, on the client, is the [Lori](https://github.com/KYRORBLX/Lori) under it, for its timers and raycasts.
- The buttons of Lori are ours, in `patches/`. To change them: `embr patch kyrorblx/lori` gives the original in `.ember-patch/`, without our patch, so run `git apply` with it there first. Then `embr patch commit kyrorblx/lori` and `embr install`.

## Maintenance

The config `Maintenance`, set to true on the Creator Hub, closes the game to everybody but the admins, in every server and without an update. The players read `MaintenanceMessage`. Both are in `cloud.toml` with `live = true`: a sync creates them, then never changes their value. `src/addons/server/maintenance.luau` does the rest, so keep the two configs. In Studio nobody is sent away.

## Addons

| Module | What it is |
| --- | --- |
| `@addons/server/profile` | the saved data of the players |
| `@addons/server/purchases` | gives what `gives` says |
| `@addons/server/funnels` | the analytics above |
| `@addons/server/admin` | who is an admin, and their console |
| `@addons/server/debug`, `@addons/client/debug` | the debug screen above |
| `@addons/server/maintenance` | closes the game to the players |
| `@addons/client/interfaces` | shows the interfaces of the features |
| `@addons/shared/shop_visit` | what the client says about the shop |
| `@addons/shared/lifecycles` | connects `player_added` and the others |
| `@addons/shared/remotes` | opens the network |
| `@addons/shared/products`, `configs`, `assets` | generated from `cloud.toml`. `assets` exists once something is uploaded |
| `@addons/shared/destroyable` | a base class that owns a Void |
| `@addons/shared/volume` | a box that tells if it contains a point |
| `@addons/shared/cryptography` | daily3014/cryptography |
| `@addons/shared/rig` | the type of a character |
| `@addons/shared/type_util` | type functions |

An addon runs its `init` only if a Loader adds it. For a new one, edit `src/bootstrap`.

## Libraries

Look in every-luau before you write a helper or add a package. The ones for most needs:

| Need | Library |
| --- | --- |
| events, one value to follow, values over time | `signal`, `atom`, `stream` |
| clean up connections and instances | `void` |
| something that arrives later, retries, limits per player | `future`, `retryer`, `ratelimit` |
| follow players, characters, tags and children | `observe` |
| UI, tweens, numbers as text | `design`, `alpha_tween`, `format` |
| keys and gamepad, touch buttons, sounds, camera shakes | `input`, `thumb`, `audio`, `shake` |
| replicate server state | `sync` |
| zones, placement, NPC paths | `region`, `placement`, `path` |
| teleports, messages between servers, queues | `portal`, `broadcast`, `matchmaking` |
| leaderboards, badges, friends, admin commands | `leaderboard`, `badge`, `friend`, `kernel` |

All the every-luau libraries are installed already. They are only in `ember.toml`, not in `packages.toml`. Read the README of one before you use it, in `src/packages/shared/.ember/every_<name>/README.md`: their names and methods are not the ones of the popular Roblox libraries.

A package is one line of `packages.toml`, `alias = "scope/name@version"`, with the alias in snake_case. The section is its index. An every-luau library needs a line there only to pin another version, and taking the line away keeps that version. `embr dev` installs at each save. What `embr add` or `embr update` changes in `ember.toml` comes back to `packages.toml`, which wins when both changed. The `every/*` packages are unlisted: installing them needs `embr auth login`.

## Code

- Start each script with `--!strict`.
- Use `const`, and `local` only for what is assigned again. `src/automations` and `lune/` are run by Lune, which cannot read `const`: use `local` there.
- Write functions, methods, variables and fields in snake_case, classes, types, modules and remotes in PascalCase, and constants in UPPER_CASE.
- Freeze what a module returns when nothing writes to it: `table.freeze`.
- Leave early with a guard on three lines instead of nesting.
- Comments: only Moonwave blocks and section banners (skill `moonwave-only`). Blank lines: skill `luau-spacing`.

### Rules

`embr run lint` refuses code that breaks a game. A comment cannot turn a rule off. Fix the code, and do not turn a rule off in `larvae.toml` unless the user asks.

| Rule | Refuses |
| --- | --- |
| `unchecked_remote` | what a client sends is used without a check of its type |
| `remote_nan` | a number sent by a client can be nan, which passes every comparison |
| `unlimited_remote` | a client can fire the remote as often as it wants |
| `client_decides` | the client sends a price, a damage or a reward that only the server may decide |
| `invoke_client` | InvokeClient blocks the server when the client never answers |
| `secret_in_code` | a webhook, a token or an API key is written in the code |
| `own_data_store` | player data is saved without a session lock |
| `save_by_name` | a save is found by the player's name, which can change |
| `unguarded_call` | a call to Roblox's servers has no pcall around it |
| `receipt_always_granted` | ProcessReceipt never says that the reward failed |
| `receipt_not_remembered` | ProcessReceipt can give the same purchase twice |
| `unproven_purchase` | PromptProductPurchaseFinished is used, which proves nothing |
| `endless_connection` | a connection is made again and again and never ends |
| `missed_players` | PlayerAdded alone misses the players who are already there |
| `kept_players` | a table keeps players after they left |
| `loop_without_rest` | an endless loop has no wait |
| `search_each_frame` | the whole place is searched at every frame |
| `old_scheduler` | wait, spawn and delay, replaced by task |
| `old_api` | a method or a class that Roblox replaced |
| `parent_first` | Instance.new is given a parent before the properties are set |
| `service_by_name` | a service is read as a child of game |
| `shared_table` | the global table shared is used |
| `runs_text` | loadstring, getfenv or setfenv |
| `remote_module` | a module is required by its asset id |
| `not_strict` | the script has no --!strict |
| `silenced_rule` | a comment tries to turn a rule off |
| `long_script` | a script of more than 600 lines (warning only) |
| `long_function` | a function of more than 100 lines (warning only) |
| `unread_script` | a script too big, or too broken, to be checked |

To add a rule, write it in `src/automations/guard/init.luau`, declare it in `worm.toml` next to it, and give it a bad and a good example in `tests/lune/guard.spec.luau`: the tests fail without them. Beyond has a copy in `crates/app/assets/guard`, and its tests fail when the two differ.

## Tests

| Folder | Runs with | For |
| --- | --- | --- |
| `tests/unit` | `lest run unit` | plain Luau, with no Roblox globals. There are none yet |
| `tests/lune` | `embr run specs` | `src/automations` |
| `tests/engine` | `embr test` | anything that needs the engine. It opens Studio |

After a change in `src/automations`, run `embr run specs`. After a change of an addon or a Loader, run `embr test` too.

## Traps

- Roblox copies `StarterPlayerScripts` to each player piece by piece. The Loader waits for `Addons` and `Features` before it requires a client module: keep that order. The tests of `embr test` do not see this, only a real playtest does.
- `client_relative_requires` in `larvae.toml` lets a client module require another one. Leave it on.
- `lune run` cannot read `const`. Run game code through a spec.
- Do not run `larvae fmt` on `src/automations` or `lune/`: it writes `const`.
- larvae stops a lint rule after a million steps, which counts the patterns of `string.find`. Keep the rules of `guard` cheap.
- `os error 32` during `embr install` means the editor holds larvae open. In VS Code, `larvae.path` must be `~/.larvae/bin/larvae.exe`, not the shim of embr. After a new version of larvae or Rojo, close the editor and run `embr run lsp`.
- `embr install` takes a minute or two when packages changed. Without a change, `embr install --locked` takes seconds.
- An id of 0 in `products.luau` is an item that was never synced.

## CI

- `ci.yml`: the same checks as `embr run verify`, on `main` and on pull requests.
- `release.yml`: builds the places, attaches them to a published release, and when `cloud.toml` has a `repository`, syncs `cloud.toml`, publishes the code to every place, tells Discord and commits the new ids. A pre-release goes to `[env.test]`. In return, `embr dev` makes a release when the place is published. See `src/automations/README.md`.

Both only install the tools, with `.github/actions/setup`: the packages are committed in `src/packages`, so commit them after `embr run packages`. `release.yml` needs the secret `ROBLOX_API_KEY`, and `DISCORD_WEBHOOK` for Discord.

**Publishing a release, or running `embr run publish`, `embr run release` or `embr run rollback`, changes the real game: never do it unless the user asks.**
