# game-framework

A framework to make Roblox games: saved data, remotes, purchases, analytics and 50 libraries are
already set up. You only write the game, in `src/features`.

## Requirements

Install these yourself:

| | What for |
| --- | --- |
| [Roblox Studio](https://create.roblox.com/docs/studio/setup) | to run the game |
| [embr](https://github.com/ember-luau/ember/releases/latest) 1.1.0 or later | installs `every`, which does everything else |
| [Git](https://git-scm.com/downloads) | to get and save the code |
| [VS Code](https://code.visualstudio.com) | to write the code. Accept the extensions it recommends when you open the folder |

embr installs these for you, at the right version:

| Tool | What it does |
| --- | --- |
| [Rojo](https://rojo.space) | sends the code to Studio |
| [rogen](https://rogen-roblox.vercel.app) | puts each file in the right place of the game |
| [larvae](https://larvae-luau.github.io) | builds, formats and checks the code |
| [Lune](https://github.com/lune-org/lune) | runs the scripts of the project |
| [Lest](https://github.com/lest-luau/lest) | runs the tests |
| [luau-lsp](https://github.com/JohnnyMorganz/luau-lsp) | checks the types |
| [every](https://github.com/every-luau/game-framework/blob/main/every/README.md) | makes a game, updates its framework and finds what is wrong |

## Install

**1. Install embr.** Download it for your system from its
[releases](https://github.com/ember-luau/ember/releases/latest), then run this in the folder of the
download. On Windows:

```powershell
.\embr-windows-x86_64.exe self install
```

Open a new terminal. `embr --version` has to answer.

**2. Make your game.** In the folder where you keep your projects:

```console
embx ember:every/every create MyGame
cd MyGame
```

`embx` comes with embr, and runs a tool that is not installed yet. In the folder of the game, you only need
`every`. To work on a game somebody made, clone it, then run `embx ember:every/every login` and
`embx ember:every/every setup`.

Later, `every update` brings in a new version of the framework and keeps your changes.

**3. Install the rest.** The login opens your browser, and is needed for the `every/*` packages.

```console
every login
every setup
```

`setup` installs the packages, the tools and the plugins of Studio, Rojo and `every-plugin`. Restart Studio if it was open.
Then it asks for the link of your game, its name, its GitHub repository and your Roblox key. Skip what
you do not have yet: run it again later, it takes seconds and only asks for what is missing.

**4. Start.**

```console
every new Shop
every dev
```

Open a place in Studio, then click **Connect** in the Rojo plugin. Your code is in
`src/features/Shop`, and each save goes to Studio:

| File | What it is for |
| --- | --- |
| `ShopService` | the server: what players can do, what they own |
| `ShopController` | the client: listens to the server and to the interface |
| `ShopInterface` | what is on the screen |
| `ShopNetwork` | what the client and the server send each other |
| `ShopConstants` | the fixed values |

You can also make the files yourself: while `every dev` runs, an empty `ShopInterface.luau` or
`ShopService.luau` gets its template by itself.

`every demo` makes a feature with an example of everything: saved data, remotes, a purchase with the
money of the game, interfaces. Delete its folder when you have seen it.

`every new Loading Provider` makes a file that runs first, before the game has loaded, for a loading
screen.

## Commands

Everything goes through `every`, from any folder of the game. Type it alone to see every command.

**Every day**

| Command | What it does |
| --- | --- |
| `every start` | a menu of what you can do, when you do not remember a command |
| `every dev` | builds at each save and syncs with Studio |
| `every new Shop` | makes a feature. `every new` asks for the rest |
| `every demo` | makes a feature with an example of everything |
| `every publish` | shows what changes, asks, then puts the game online |
| `every build` | makes `game.rbxl` |
| `every studio` | opens the game in Studio |
| `every game` | plays the game |
| `every dashboard` | opens the game on the Creator Hub |

**Before you push**

| Command | What it does |
| --- | --- |
| `every fmt` | formats the code |
| `every verify` | runs every check of the CI |
| `every test` | tests the game in Studio |

**Packages.** The every-luau libraries are all installed already.

| Command | What it does |
| --- | --- |
| `every add wally:scope/name` | adds a package |
| `every remove name` | removes it |
| `every packages` | installs what `packages.toml` holds |

**Game passes, products, badges and configs**, written in `cloud.toml`

| Command | What it does |
| --- | --- |
| `every doctor` | says what is wrong, on this computer, in the game or with the key |
| `every import` | brings in what the game already sells |
| `every plan` | shows what would change on Roblox |
| `every sync` | changes it |
| `every rollback` | puts an older version of the game online again |
| `every wait` | syncs, then waits for the place to be published for what has `after_publish` |

`dev`, `studio`, `game` and `dashboard` ask which game when `cloud.toml` has several. `--env test` says it
at once, for the test
game, or the name of another place: `every studio arena`.

## Several places

A game of one place has its features right in `src/features`. With several, there is a folder for each
place, and `common` for what they all have. `every place` moves your features there the first time.
The framework is in every place.

```
src/features/
  common/Shop/     every place
  lobby/Hub/       only the lobby
  arena/Race/      only the arena
```

| Command | What it does |
| --- | --- |
| `every place arena` | adds a place: its line in `cloud.toml` and its folder |
| `every new arena/Race` | makes a feature only the arena has |
| `every dev arena` | works on the arena. `every dev lobby arena` does both at once |
| `every rollback arena` | puts an older version of the arena online again |

`every publish` and the releases update every place, and keep the map of each one.

## On GitHub

The CI comes with your game: push it, and GitHub runs the checks at each push and on each pull request.
`every ci` puts its files back if they are missing. To publish with a
[release](https://every-luau.github.io/game-framework/releases), add your key once:

```console
gh secret set ROBLOX_API_KEY
```

## Learn more

- [every-luau.github.io/game-framework](https://every-luau.github.io/game-framework) has the docs of the framework.
- [CLAUDE.md](CLAUDE.md) explains how everything works, for people and for Claude.
- [src/automations](src/automations/README.md) explains `cloud.toml`.
- [every-luau.github.io/libraries](https://every-luau.github.io/libraries) has the docs of the libraries.

## License

MIT. See [LICENSE](LICENSE). Installed packages keep their own licenses.
