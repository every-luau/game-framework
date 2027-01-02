# Matchmaking

Matchmaking puts players of every server in a queue, makes fair teams by rating, and sends each match to a server of its own

a player or a party joins a queue from any server, and one server makes the matches for all of them. the ones who waited the longest go first, with the closest ratings, in a range that widens as they wait. a party is never split, and teams are evened out by rating

**[Documentation](https://every-luau.github.io/libraries/matchmaking)**

## Installation

```toml
[dependencies]
Matchmaking = { name = "every/matchmaking", version = "^0.0.1" }
```

```sh
embr install
```

installs [Future](https://every-luau.github.io/libraries/future), [Global](https://every-luau.github.io/libraries/global), [Person](https://every-luau.github.io/libraries/person), [Retryer](https://every-luau.github.io/libraries/retryer) and [Signal](https://every-luau.github.io/libraries/signal) with it

it runs on the server. [Portal](https://every-luau.github.io/libraries/portal) is not installed with it, add it to send the players

## Usage

```lua
local Matchmaking = require(ReplicatedStorage.Packages.Matchmaking)
local Portal = require(ReplicatedStorage.Packages.Portal)

-- on every server, as it starts
local ranked = Matchmaking.new("Ranked")
	:set_teams(2, 4) -- 4 against 4. (12, 1) is 12 players on their own
	:set_range(100, 5, 600) -- 100 points apart at first, 5 more per second, 600 at most
	:set_minimum(4, 45) -- after 45 seconds, 2 against 2 is enough
	:set_portal(Portal.new(ARENA_PLACE):build())
	:build()

local ticket = ranked:join(player, 1250)
-- a party stays in the same team. with a rating for each, it searches closer to the best one
local party = ranked:join({ leader, friend }, { 1300, 900 })

ticket.changed:connect(function(status, why)
	show_status(player, status, why) -- MATCHED, SENT, CANCELLED or FAILED, in Matchmaking.Status
end)

-- false when a match is taking the ticket
local in_time = ticket:cancel():await()

-- to show next to the button
local info = ranked:get_info():await()
print(info.players, info.wait) --> 34 12.5
```

## Regions and maps

```lua
Matchmaking.new("Ranked")
	:set_teams(2, 4)
	:set_region_wait(30) -- after 30 seconds, regions can play together
	:set_setup(function(match) -- once for each match
		return { map = MAPS[math.random(#MAPS)] }
	end)
	:build()
	:join(player, 1250, "EU")
```

what `set_setup` returns is `match.data` everywhere, so the whole match agrees on the map

## In the arena

the match comes from MemoryStore rather than from the players, so they cannot change their team

```lua
local match = Matchmaking.get_match():await() -- nil in any other server
print(match.queue, match.teams) --> Ranked { { 1, 2, 3, 4 }, { 5, 6, 7, 8 } }

Players.PlayerAdded:Connect(function(player)
	local team = Matchmaking.get_team(player):await()
end)
```

a match that lost players can take new ones from the queue, with the same rules

```lua
Matchmaking.set_open(true)
task.delay(120, Matchmaking.set_open, false) -- too late to join
```

someone may never arrive, so do not wait for everyone forever. give the ratings back with [Elo](https://every-luau.github.io/libraries/elo) once it is over

in Studio without access to MemoryStore, the queue is kept in memory. `set_teams(1, 1)` makes a match alone

## License

MIT
