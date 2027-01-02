# every

The command that makes, checks and updates the games built on
[game-framework](https://github.com/every-luau/game-framework).

```console
every create MyGame     makes a new game in a folder
every doctor            finds what is wrong on this computer and in the game
every login             logs in to ember, which has the libraries
every install           installs the packages and the tools
every version           the version of the game, and the newest one
every ci                puts back the checks of GitHub, when the game does not have them
every update            shows what changes, asks, then updates
every diff              what this game changed in the framework
every dev               and the other commands of the game: new, build, publish, verify...
```

Each game has its own version, in the `[tools]` of its `ember.toml`. Where it is not installed yet,
[embr](https://github.com/ember-luau/ember/releases/latest) runs it:

```console
embx ember:every/every create MyGame
```

`every` alone lists them all, and `every update --help` explains one. They work from any folder of the game.

## Updating a game

A game is a copy of the framework with its own changes, so an update is a merge: what you changed
in the framework stays, and what is new comes in.

1. Commit your work. `every update` refuses to start otherwise.
2. `every update` shows what is new and which files change, then asks. `--dry-run` only shows.
3. It installs the packages and runs `embr run verify`. `--no-verify` skips the checks.
4. Test the game, then commit. Nothing is committed for you.

`src/features`, `cloud.toml`, `README.md` and the files with the ids of your game are never changed.
When you and the framework changed the same line, the file keeps both between `<<<<<<<` and `>>>>>>>`,
and you choose.

| Option | What it does |
| --- | --- |
| `--dry-run` | shows what would change, and changes nothing |
| `--to 0.2.0` | takes this version |
| `--main` | takes the last commit, even unpublished |
| `-y`, `--yes` | does not ask |

`every.lock.json` holds the version of the game. Commit it.

## Working on this command

Its code is in the `every` folder of game-framework, and a game never gets it. In this folder:

```console
embr install
embr run build     makes dist/every
embr test
embr run typecheck
embr run publish   puts the version of tool.toml on ember
```
