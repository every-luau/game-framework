# every

The `every` command, run by Lune and built in one file with `lune build`. Code and docs are in English, and the user writes in French.

| Path | Holds |
| --- | --- |
| `src/main.luau` | the commands and their options |
| `src/commands/` | one file for each command. `scripts.luau` lists the ones given to `embr run` |
| `src/core/framework.luau` | the versions of game-framework, and the merge |
| `src/kona.luau` | the only file that requires `vendor/kona` |
| `scripts/build.luau` | joins the modules, then makes the program |

- Lune cannot read `const`: use `local`.
- Require with a relative path and double quotes, or the build leaves it out.
- `process.exec` of Lune 0.11.2 ignores `stdin` given as a string. Use arguments.
- An update must never lose the work of a game: test each change of `framework.luau` in `tests/update.spec.luau`.
- A version of game-framework is its tag `v0.1.0`. `EVERY_FRAMEWORK` takes another repository, for tests.
- `embr run publish` puts it on ember, which everybody sees and nobody can change: only when the user asks. First raise the version in `tool.toml` and `src/commands/version.luau`, then in the `[tools]` of game-framework.
- This folder is only in game-framework: `every create` takes it out, and an update never adds it.
- What belongs to the game is in `OWNED`, in `framework.luau`. A new generated file with ids of the game goes there.
