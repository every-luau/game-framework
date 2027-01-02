# Automations

`every cloud` takes what is in `cloud.toml` to Roblox: game passes, developer products,
badges, experience configs and assets. Then it writes the modules the game reads.

## Start

1. `every setup` asks for your game and fills `cloud.toml`.
2. It opens the page of Roblox that makes an API key, with everything ticked already, and makes
   `.env`, where you paste the key. `.env` is never committed.
3. `every doctor` says what is missing.
4. For a game that already sells things, `every import` adds them to `cloud.toml`.

## Every day

Edit `cloud.toml`, then:

| Command | What it does |
| --- | --- |
| `every plan` | shows what would change, and changes nothing |
| `every sync` | shows the plan, asks, does it, then writes the modules |
| `every cloud generate` | only writes the modules, without Roblox |
| `every cloud check` | fails when `cloud.toml` is wrong or a module is not up to date. CI runs it |

Commit `cloud.toml`, `cloud.lock.json` and the modules together.

In CI, `sync` needs `--yes` and the `ROBLOX_API_KEY` environment variable.

### By itself

```toml
[settings]
auto_sync = true
```

While `every dev` runs, each save of `cloud.toml` or of an asset writes the modules, then goes to
Roblox after 3 quiet seconds, in the game you chose in `every dev`. `"prod"` or `"test"` always sends it to
this one instead. Without a game
or a key, only the modules are written.

- **Only what you just edited goes out.** A price or a config changed on the Creator Hub stays.
- **Nothing is taken away and nothing is paid by itself.** An item deleted from `cloud.toml` and a
  badge that costs Robux wait for `every sync`, and so does a config when the Creator Hub has a draft.
- What was edited while `every dev` was closed waits for `every sync` too. It says so at the start.
- What has `after_publish` goes out by itself once the place is published.

## Good to know

- **Same name, no copy.** An item that Roblox already has under this name is taken over.
- **Nothing is deleted.** Roblox cannot delete a pass or a product. One that leaves `cloud.toml`
  is taken off sale.
- **`cloud.toml` wins.** A price or a config changed on the Creator Hub is put back by the next
  sync, and the plan shows it first. A config draft that nobody published stops the sync.
- **A config with `live = true` belongs to the Creator Hub.** A sync only creates it, and never
  puts its value back. `Maintenance` is one.
- **Configs go live at once.** `--gradual` rolls them out bit by bit, `--draft` only stages them.
- **An image or a sound that changes gets a new id**, since Roblox cannot update it. A model
  keeps its id. A renamed file keeps its id too, and two equal files are uploaded once.
- **An asset that leaves the project stays on Roblox**, because servers that run now may still
  use it. `--archive` archives it.

## Change a price when the update is out

`after_publish` holds a change of a pass or a product until the place is published. `places` lists
every place of the game, with the one where players start:

```toml
[experience]
universe = 123
places = { lobby = 456, arena = 789 }

[passes.vip]
name = "VIP"
price = 149
after_publish = true
```

| Value | Waits for |
| --- | --- |
| `true` or `"root"` | the place where players start |
| `"arena"` | this place of `places` |
| `["root", "arena"]` | all of them |

1. Edit `cloud.toml`, then `every sync`. It notes the published version of the places,
   and leaves the item as it is.
2. Publish the places, from Studio or anywhere else. A save that is not published does not count.
3. `every sync` again: the change goes out. `every wait` does this step by itself, it
   looks every 30 seconds until the places are published.

- **Sync before you publish.** Only a publish that comes after the first sync counts.
- **A new item is created at once, off sale**, because the game needs its id. It goes on sale
  after the publish.
- **Another edit while one waits starts the wait again.**
- **An item deleted from `cloud.toml` goes off sale at once.** To retire it with an update, remove
  its `price` first, and the item itself later.
- `sync --now` does not wait.

## Badges

```toml
[settings]
use_robux = false

[badges.first_win]
name = "First win"
description = "Win a round."
icon = "assets/icons/first_win.png"
```

The game reads the id: `Badge.new(Products.badges.first_win.id):give(player)`.

- **Roblox makes 5 badges a day for free in each game**, then asks for Robux. With
  `use_robux = false`, the ones past that wait: sync again another day. With `true`, they are
  bought, by the releases too, and `plan` shows the price first.
- A badge that leaves `cloud.toml`, or has `enabled = false`, is disabled. Roblox cannot delete one.
- The icon is only sent with a new badge. To change it, use the Creator Hub: the sync reminds you once.

## Releases

With `repository = "owner/name"` under `[experience]`, GitHub and Roblox follow each other:

| You | Then |
| --- | --- |
| run `every publish` | it shows the changes, asks, publishes this folder in every place, and makes the release |
| publish the place where players start, from Studio | `every dev` makes the next patch release, one or two minutes later |
| publish a release on GitHub | the `release` workflow syncs `cloud.toml` and publishes the code to every place |
| publish a pre-release | the same, for the game of `[env.test]` |
| make a release of a pre-release | the players get it |

The line `Place version: 12` in a release says which version of the place it is, and
`Place version [arena]: 7` is for another place. They stop one from starting the other again, so
leave them there.

Setup:

1. Log in with `gh auth login`, and put the API key in `.env`. `every doctor` checks the key.
2. Add the secret `ROBLOX_API_KEY` to the repository on GitHub.

Good to know:

- **A release keeps the map.** It downloads the last save of the place, replaces the code that
  `default.project.json` owns, and publishes the result. Work saved in Studio but not published
  goes out too, as with the Publish button.
- **Close Studio first.** A session still open can save its older code over the release.
- **`every dev` has to run** for a publish to make a release. If it was closed, it catches up at the
  next start, with one release for the newest version.
- **The code of a release is the last commit on GitHub.** Push before you publish: the notes say
  when something was missing.
- **The release syncs `cloud.toml` as it is in its commit**, before the build, so a new item has its
  id. What has `after_publish` goes out right after the publish. The ids are then committed to the
  main branch: pull before you go on.
- A publish from Studio is for one place only. The release it makes updates no other place.
- A draft is not published.
- A pre-release needs a `universe` under `[env.test]`, and does nothing without it.

### Go back

`every rollback` shows the last published versions and puts the one you pick online again, map
included. `every rollback 12` takes version 12, `every rollback arena` is for another place, and `--env test` is for the test game. Prices,
badges, configs and saved data stay as they are. Only new servers get the old version: restart
the others from the Creator Hub.

### Discord

```toml
[discord.players]
events = ["release"]
message = "<@&123456789> a new update is out!"
color = "#5865F2"

[discord.staff]
events = ["release", "prerelease", "rollback"]
title = "{tag} is version {version}"
text = "{github}"
```

The webhooks go in the secret `DISCORD_WEBHOOK` on GitHub: one URL for every channel, or
`players=URL staff=URL`. `every rollback` reads it from `.env`. Never put one in `cloud.toml`: who
has the URL can write in the channel.

| Field | What it is | Default |
| --- | --- | --- |
| `events` | `release`, `prerelease`, `rollback` | `["release"]` |
| `title`, `text` | the embed. Its title opens the game | `{game} {tag}`, `{notes}` |
| `message` | above the embed. Only this one can ping | none |
| `color`, `image` | of the embed | none |
| `username`, `avatar` | instead of the ones of the webhook | the webhook |

They take `{game}`, `{tag}`, `{notes}`, `{version}`, `{play}` and `{github}`. `{notes}` is what you wrote in
the release. When you wrote nothing, it is the commits since the last one, without `chore`, `docs`,
`refactor` and the like.

## Environments

```toml
[env.test]
universe = 456
places = { lobby = 321, arena = 654 }
```

The names are the same as in the game. There can be as many as you want, such as one for each person, and
`prod` is the real one. `every dev`, `studio`, `game` and `dashboard` ask which one, or take `--env test`.

`every sync --env test` gives the test experience its own passes and products. The
module has the ids of both, and picks by `game.GameId`, so one build works in both.

## Files

```
cloud.luau       the commands and their options
setup.luau       the questions of `every setup`
feature.luau     every new
demo.luau        every demo
new_files.luau   the template of an empty file, while `every dev` runs
place.luau       every place
build.luau       every build, for one place or several
dev.luau         every dev
publish.luau     every publish
menu.luau        every start
release.luau     every release
rollback.luau    every rollback
github.luau      releases, with gh
commands/        one file per command. watch.luau is the one of `every dev`
core/            cloud.toml, the lock, the plan, the modules. Never talks to Roblox
roblox/          one file per Open Cloud API
templates/       what the generated files start from
```

Everything here is run by Lune, never by larvae and never in the game, so it is plain Luau
without `const`. The tests are in `tests/lune`: `lest run tools`.
