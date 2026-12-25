# Automations

`embr run cloud` takes what is in `cloud.toml` to Roblox: game passes, developer products,
experience configs and assets. Then it writes the modules the game reads.

## Start

1. Put the Universe ID in `cloud.toml`.
2. Copy `.env.example` to `.env` and put an API key in it. `.env` is never committed.
3. `embr run doctor` says what is missing.
4. For a game that already sells things, `embr run import` adds them to `cloud.toml`.

## Every day

Edit `cloud.toml`, then:

| Command | What it does |
| --- | --- |
| `embr run plan` | shows what would change, and changes nothing |
| `embr run sync` | shows the plan, asks, does it, then writes the modules |
| `embr run cloud generate` | only writes the modules, without Roblox |
| `embr run cloud check` | fails when `cloud.toml` is wrong or a module is not up to date. CI runs it |

Commit `cloud.toml`, `cloud.lock.json` and the modules together.

In CI, `sync` needs `--yes` and the `ROBLOX_API_KEY` environment variable.

## Good to know

- **Same name, no copy.** An item that Roblox already has under this name is taken over.
- **Nothing is deleted.** Roblox cannot delete a pass or a product. One that leaves `cloud.toml`
  is taken off sale.
- **`cloud.toml` wins.** A price or a config changed on the Creator Hub is put back by the next
  sync, and the plan shows it first. A config draft that nobody published stops the sync.
- **Configs go live at once.** `--gradual` rolls them out bit by bit, `--draft` only stages them.
- **An image or a sound that changes gets a new id**, since Roblox cannot update it. A model
  keeps its id. A renamed file keeps its id too, and two equal files are uploaded once.
- **An asset that leaves the project stays on Roblox**, because servers that run now may still
  use it. `--archive` archives it.

## Change a price when the update is out

`after_publish` holds a change of a pass or a product until the place is published:

```toml
[experience]
universe = 123
places = { arena = 456 }

[passes.vip]
name = "VIP"
price = 149
after_publish = true
```

| Value | Waits for |
| --- | --- |
| `true` or `"root"` | the root place, which needs no Place ID |
| `"arena"` | this place of `places` |
| `["root", "arena"]` | all of them |

1. Edit `cloud.toml`, then `embr run sync`. It notes the published version of the places,
   and leaves the item as it is.
2. Publish the places, from Studio or anywhere else. A save that is not published does not count.
3. `embr run sync` again: the change goes out. `embr run wait` does this step by itself, it
   looks every 30 seconds until the places are published.

- **Sync before you publish.** Only a publish that comes after the first sync counts.
- **A new item is created at once, off sale**, because the game needs its id. It goes on sale
  after the publish.
- **Another edit while one waits starts the wait again.**
- **An item deleted from `cloud.toml` goes off sale at once.** To retire it with an update, remove
  its `price` first, and the item itself later.
- `sync --now` does not wait.

## Environments

```toml
[env.test]
universe = 456
places = { arena = 789 }
```

`embr run sync --env test` gives the test experience its own passes and products. The
module has the ids of both, and picks by `game.GameId`, so one build works in both.

## Files

```
cloud.luau       the commands and their options
feature.luau     embr run new
commands/        one file per command
core/            cloud.toml, the lock, the plan, the modules. Never talks to Roblox
roblox/          one file per Open Cloud API
templates/       what the generated files start from
```

Everything here is run by Lune, never by larvae and never in the game, so it is plain Luau
without `const`. The tests are in `tests/lune`: `lest run tools`.
