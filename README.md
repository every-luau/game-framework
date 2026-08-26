# framework

A Roblox game framework built on [lpm](https://luaupm.com), [larvae](https://larvae-luau.github.io),
[rogen](https://github.com/LDGerrits/rogen), [Rojo](https://rojo.space),
[Lest](https://github.com/lest-luau/lest) and [Lune](https://lune-org.github.io).

## Setup

```console
cargo install luaupm
lpm self install
lpm install
```

`lpm self install` puts shims in `~/.lpm/bin` and adds it to your PATH, so the pinned
tools resolve from anywhere. On Windows that folder goes to the front of PATH, so from
then on update with `lpm self update` rather than cargo.

`lpm install` fetches every tool pinned in `lpm.toml` and runs `rogen build`, which
writes `default.project.json`. That file is generated, so it is not in the repo.

## Commands

Five of these are lpm subcommands and skip `run`: `build`, `test`, `serve`, `fmt` and
`check`. The rest need `lpm run <name>`.

- `lpm serve`: builds once, then runs rogen, larvae and Rojo watchers at once. This is the day to day command.
- `lpm start studio`: opens the start place in Roblox Studio.
- `lpm start game`: launches the experience in the Roblox client.
- `lpm start dashboard`: opens the experience on create.roblox.com.
- `lpm start studio live`: any of the three, on another environment. The default comes from `default` in `.hive.toml`.
- `lpm test`: runs every Lest suite.
- `lpm fmt`: formats `framework`, `src`, `lune` and `tests` with larvae.
- `lpm run lint`: larvae lint over the same folders.
- `lpm run typecheck`: luau-lsp over the whole project, the same errors the editor shows.
- `lpm run check`: validates every require resolves, without writing output.
- `lpm run sourcemap`: regenerates `sourcemap.json`. `lpm serve` and `lpm install` both do it for you.
- `lpm run game status <env>`: prints what a universe and place sync would change, offline.
- `lpm run game sync <env>`: makes Roblox match `.game.toml`.
- `lpm run hive status <env>`: prints what a product sync would change, offline.
- `lpm run hive sync <env>`: makes Roblox match `.hive.toml`.
- `lpm run hive pull <env>`: adopts what the universe already holds.
- `lpm run hive generate`: writes `framework/shared/Products.luau`.
- `lpm run place`: builds `game.rbxl`. Only needed if you want a place file by hand; the release workflow does it for you.
- `lpm add <scope/name>`: adds a dependency, then `lpm install`.
- `lpm tool add <owner/repo>`: pins another tool.

## Layout

```
framework/          the framework itself, not routed by rogen
  shared/           replicated core, @framework and @shared
    Common/         extensions, lifecycles and table utilities, @common
    packages/       shared dependencies, @pkg
    luau/           pure Luau dependencies, @luau
  server/           server only, @server
    packages/       server dependencies, @serverpkg
  client/           client only, @client
  lune/             Lune dependencies, @lunepkg
src/                features, routed by rogen
lune/               out of game tooling, run with Lune
tests/              Lest specs
```

A feature is one folder under `src/`, and rogen sends each file to a service based on
its name:

- `InventoryController.luau`: goes to `StarterPlayerScripts`.
- `InventoryService.luau`: goes to `ServerScriptService`.
- `InventoryConstants.luau`: no routing keyword, so it falls back to `ReplicatedStorage`.
- `InventoryRemotes.luau`: same, `ReplicatedStorage`.

Registered keywords live under `aliases` in `.rogen.json`.

## Requires

Aliases are declared once in `larvae.toml` and mirrored into `.luaurc` by
`larvae self sync-luaurc`, so both larvae and the editor agree.

- `@framework`, `@shared`: the replicated core, `framework/shared`.
- `@common`: extensions, lifecycles and table utilities, `framework/shared/Common`.
- `@server`: `framework/server`, never replicated.
- `@client`: `framework/client`.
- `@pkg`, `@serverpkg`, `@luau`: installed dependencies, per realm.
- `@lunepkg`: Lune dependencies. `@lune` is Lune's own stdlib namespace and cannot be reused.
- `@lest`: the test framework, inside specs only.

One rule to remember. A feature's files land in three different services, so a relative
require between two of them crosses a service boundary. larvae resolves that, but
luau-lsp cannot, and you silently lose every type from that module. Across realms, use
the full path:

```luau
local Constants = require("@game/ReplicatedStorage/Shared/Inventory/InventoryConstants")
```

`lpm run typecheck` catches it if you forget.

## The experience

Two files, on purpose, because the two halves carry different risk.

- `.game.toml`: where the experience lives. Universes, places, and the settings pushed to them. It also owns `[environments]`, which everything else reads, so one file holds every universe and place id.
- `.hive.toml`: what the experience sells and awards. Game passes and badges.

`lpm run game sync` only writes text fields, under an Open Cloud update mask, so a key
you leave out of `.game.toml` is left alone on Roblox. It is safe to rerun and it
creates nothing. Roblox has no endpoint for *creating* a place, only for updating one:
make new places in the dashboard, then record the id under
`[environments.<env>.places]`.

`lpm run hive sync` is the one to be careful with. It can spend Robux and it can retire
a product for good. Keeping them apart means you can push a place rename without going
anywhere near that.

`.hive.lock` holds the ids Roblox assigned, per environment. The split from `.hive.toml`
is what lets a sync run without rewriting the config, so its comments survive, and it is
what makes a deletion detectable: drop a declaration and its lock entry is orphaned.

Put your Open Cloud key in a `.env` file at the repo root, which is gitignored:

```
ROBLOX_API_KEY=your-key
```

The key needs `game-pass:read`, `game-pass:write`, `legacy-badge:manage`,
`legacy-universe.badge:write` and `legacy-universe.badge:manage-and-spend-robux`.

Roblox never deletes a game pass or a badge, so removing a declaration does not delete
anything. Instead:

- Removing a declaration retires its product: renamed to `Deprecated01`, `Deprecated02` and so on, taken off sale or disabled, and parked in a pool.
- Adding a declaration takes the oldest parked id back out before it ever creates a new one.
- Numbers keep two digits and widen on their own, so the pool reads `Deprecated01` through `Deprecated153`.

That matters most for badges: you get five free per game per 24 hours, then each one
costs 100 Robux. Reusing a retired badge costs nothing.

Set `badges = false` under `[options]` to switch badges off entirely. The generated
module then omits the `Badges` table.

Run `lpm run hive status <env>` before a sync. It is offline and shows every create,
revive, update and retire the sync would perform.

Game code reads the result as a normal module:

```luau
local Products = require("@framework/Products")

MarketplaceService:PromptGamePassPurchase(player, Products.GamePasses.VIP)
BadgeService:AwardBadge(player.UserId, Products.Badges.FirstWin)
```

`Products.environment` tells you which environment the running place resolved to.

## Tests

Lest suites are declared in `lest.toml`, and each one names the backend it runs on.

- `lpm test`: every default suite.
- `lest run unit`: the `native` suite, a plain Luau VM with no Roblox globals.
- `lest run tools`: the `lune` suite, for code that requires `@lune/*`.
- `lest run engine`: the `studio` suite, off by default. Fill in `[place]` in `lest.toml` first.
- `lest --watch`: reruns only the specs whose requires changed.
- `lest -t 'Signal'`: runs tests whose full name contains the filter.

A spec requires `@lest`, pulls `describe`, `it` and `expect` into locals, and returns
`nil`. Negations are spelled `toNot*`, and only some matchers have one: `toContain`,
`toMatch` and `toHaveLength` do not.

The `native` backend has no Roblox globals, and the framework reaches for `game` while
its modules load, so anything built on it belongs in the `engine` suite. Only code that
never touches the engine can live in `unit`.

## The larvae language server

Point the extension's `larvae.path` at `~/.larvae-lsp/larvae.exe`, not at the lpm shim.

The extension keeps its server running for as long as the window is open, and Windows
will not let anything replace a running executable. With `larvae.path` on the shim, two
files are held (the shim and the tool binary behind it) and `lpm install` dies at the
tools step with `os error 32`, every time, until you close the editor.

`lpm run lsp` copies the pinned larvae into `~/.larvae-lsp`, which lpm does not manage.
Run it after bumping the larvae pin, then reload the window.

## Rojo is pinned to 7.6.1, not 7.7.0

Deliberate, and not out of date. 7.7.0 mishandles Windows `$path` values that point
outside the project folder, which is every path in the derived
`.larvae/build.project.json`, and it panics when a directory it is watching disappears.
`lpm install` deletes and rebuilds `framework/packages/` on every run, so that panic
took out the sourcemap watcher mid-session.

Both are fixed in rojo's master branch but unreleased. Move the pin to 7.7.1 when it
ships. Optional `$path`, which rogen emits, has existed since 7.1.0, so 7.6.1
understands the whole project file.

## Editor

Open the folder and accept the recommended extensions, or install them by hand:

- `JohnnyMorganz.luau-lsp`: types, go to definition, sourcemap. Required.
- `AndrewBordis.larvae`: formatting and lint diagnostics from larvae.
- `tamasfe.even-better-toml`: completion for `larvae.toml`, wired up by `larvae self code`.
- `jgclark.vscode-todo-highlight`: highlights `TODO:`, `FIX:`, `DEBUG:`, `CHECK:` and `INFO:`, including the ticket form `TODO-42:`. The v1 by `wayou` does not support these patterns.
- `littensy.charmed-icons`: folder icons. Cosmetic.

`@lune/*` types come from `lune setup`, which writes them under `~/.lune/.typedefs/`.
The version is in the path in `.vscode/settings.json`, so bump it when Lune is upgraded.

## CI

Two workflows, both installing the pinned tools and caching them on `lpm.toml`.

- `ci.yml`: on push and pull request. Format check, lint, typecheck, tests. It builds nothing.
- `release.yml`: when a release is published. Builds the place and attaches `<repo>-<tag>.rbxl` to the release.

That is the only thing that produces a place file. There is no `.rbxl` in the repo and
none in a normal working tree; `lpm serve` syncs straight into Studio instead.

## License

Proprietary. See [LICENSE](LICENSE). Dependencies installed by lpm are not covered and
keep their own licenses.
