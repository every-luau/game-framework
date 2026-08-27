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
- `lpm start studio prod`: any of the three, on another environment. The default comes from `default` in `config/roblox/Places.toml`.
- `lpm test`: runs every Lest suite.
- `lpm fmt`: formats `addons`, `features` and `config/roblox` with larvae.
- `lpm run lint`: larvae lint over the same folders.
- `lpm run typecheck`: luau-lsp over the whole project, the same errors the editor shows.
- `lpm run check`: validates every require resolves, without writing output.
- `lpm run sourcemap`: regenerates `sourcemap.json`. `lpm serve` and `lpm install` both do it for you.
- `lpm run monetization status <dev|prod>`: validates the grouped place routing and shows known product IDs offline.
- `lpm run monetization sync <dev|prod>`: creates, adopts, or updates the configured game passes and developer products.
- `lpm run monetization generate`: writes the environment-aware `addons/shared/Products.luau` module.
- `lpm run place`: builds `game.rbxl`. Only needed if you want a place file by hand; the release workflow does it for you.
- `lpm add <scope/name>`: adds a dependency, then `lpm install`.
- `lpm tool add <owner/repo>`: pins another tool.

## Layout

```
addons/             the framework itself, not routed by rogen
  shared/           replicated core, @framework and @shared
    Common/         extensions, lifecycles and table utilities, @common
  server/           server only, @server
  client/           client only, @client
features/           features, routed by rogen
packages/           installed dependencies, written by lpm
  shared/           replicated, @pkg
  server/           server only, @serverpkg
  luau/             pure Luau, @luau
  lune/             Lune only, @lunepkg
config/roblox/      out of game tooling and commerce config, run with Lune
tests/              Lest specs
```

`addons/`, `features/` and `packages/` are the three roots larvae processes; everything
else is either generated or out of game. `addons/server` and `addons/client` are dropped
from the Rojo tree until they hold a module, so `larvae.toml` names them under
`[requires.mounts]`, which tells larvae where they will land before they exist.

A feature is one folder under `features/`, and rogen sends each file to a service based
on its name:

- `InventoryController.luau`: goes to `StarterPlayerScripts`.
- `InventoryService.luau`: goes to `ServerScriptService`.
- `InventoryConstants.luau`: no routing keyword, so it falls back to `ReplicatedStorage`.
- `InventoryRemotes.luau`: same, `ReplicatedStorage`.

Registered keywords live under `aliases` in `.rogen.json`.

## Requires

Aliases are declared once in `larvae.toml` and mirrored into `.luaurc` by
`larvae self sync-luaurc`, so both larvae and the editor agree. They are written as
filesystem paths rather than DataModel paths: both resolve the same at build time, but
only a path survives the sync verbatim, which is what gives luau-lsp go to definition
on `require("@framework/Signal")`.

- `@addons`, `@features`, `@packages`: the three roots, for naming one without counting `../` back out of a folder.
- `@framework`, `@shared`: the replicated core, `addons/shared`.
- `@common`: extensions, lifecycles and table utilities, `addons/shared/Common`.
- `@server`: `addons/server`, never replicated.
- `@client`: `addons/client`.
- `@pkg`, `@serverpkg`, `@luau`: installed dependencies, per realm.
- `@lunepkg`: Lune dependencies. `@lune` is Lune's own stdlib namespace and cannot be reused.
- `@lest`: the test framework, inside specs only.

Inside one feature, a relative require is shortest and larvae resolves it even though
the two files land in different services:

```luau
local Constants = require("./InventoryConstants")
```

Across features, reach for `@features`. It names the folder on disk, so luau-lsp follows
it straight to the source and you keep every type, while larvae rewrites it to whichever
service rogen routed that file to:

```luau
local Types = require("@features/Inventory/InventoryTypes")
```

At build time that becomes `require("@game/ReplicatedStorage/Shared/Inventory/InventoryTypes")`.

That is checked, not hoped for. Requiring a module that rogen routed somewhere the
caller cannot reach is a `larvae check` error, not a runtime surprise:

```
error: client code cannot require @features/Transaction/TransactionService
       - ServerScriptService does not replicate to clients
```

## Roblox configuration

All hand-edited Roblox routing and commerce files live together in `config/roblox`:

- `Places.toml` declares the shared group and the separate `dev` and `prod` universes/start places. It references environment-variable names rather than duplicating IDs.
- `Products.luau` declares game passes and developer products in separate typed tables.
- `ProductIds.json` records the IDs assigned in each environment.
- `SyncMonetization.luau` validates, synchronizes, and generates the runtime module.

Copy `.env.example` to the gitignored `.env` and fill in the API key, group ID, and both
universe/place pairs. The dev environment is the default so an unknown universe never
falls through to production.

Run `lpm run monetization status dev` before synchronizing. A sync adopts an exact-name
match when possible, otherwise creates the resource, then records the resulting ID in
`ProductIds.json`. Removing a declaration does not delete or retire its Roblox resource.

Game code reads the result as a normal module:

```luau
local Products = require("@framework/Products")

MarketplaceService:PromptGamePassPurchase(player, Products.GamePasses.VIP)
MarketplaceService:PromptProductPurchase(player, Products.Products.Coins1000)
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
`lpm install` deletes and rebuilds `packages/` on every run, so that panic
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
