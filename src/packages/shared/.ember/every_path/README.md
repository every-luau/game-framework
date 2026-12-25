# Path

Path walks an NPC to a place or behind a target, around walls, over gaps and up ladders

**[Documentation](https://every-luau.github.io/path)**

## Installation

```toml
[dependencies]
Path = { name = "every/path", version = "^0.0.1" }
```

```sh
embr install
```

installs [Future](https://every-luau.github.io/future), [Signal](https://every-luau.github.io/signal) and [Void](https://every-luau.github.io/void) with it

## Usage

```lua
local Path = require(ReplicatedStorage.Packages.Path)

local path = Path.new(zombie)

-- behind a player, even after they respawn
path:follow(player)
path.arrived:connect(function()
	bite(player)
end)

-- to a place, once
local reached, reason = path:move_to(door.Position):await()
if not reached and reason == Path.Reason.NoPath then
	print("the door is closed off")
end

path:stop()
```

```lua
Path.new(boss)
	:set_climb(true) -- ladders, off by default. jumps are on
	:set_cost(Enum.Material.Water, 20) -- goes through water only when the way around is 20 times longer
	:set_cost("SafeZone", math.huge) -- never, for the Label of a PathfindingModifier
	:set_distance(10) -- stops 10 studs away
	:set_debug(true) -- shows the way

-- straight ahead without looking for a way, for a pet or a crowd
Path.new(pet):set_direct(true):follow(player)

-- a PathfindingLink, to cross in your own way
path:set_link("Boat", function(rig, from, to)
	ride_boat(rig, to)
end)
```

```lua
-- a line with round corners, at the same speed all along
local rail = Path.curve({ start.Position, corner.Position, finish.Position }, 10)
train:PivotTo(rail:get_cframe(0.5))
```

## Good to know

- the size of the NPC is measured on its parts, so a boss does not try the doors made for players. `set_size` changes it
- the way is found again when the target moves, or when something blocks it ahead of the NPC
- a stuck NPC jumps and looks for another way, and fails with `Stuck` after 3 tries
- an NPC on the server is simulated by the server from its first walk, so it does not stutter
- Roblox is testing a new pathfinding, [Improved Navigation](https://devforum.roblox.com/t/early-access-improved-navigation-better-pathfinding-for-npcs-of-every-size/5035446), which cannot be published yet. Path uses `PathfindingService` until it can

## License

MIT
