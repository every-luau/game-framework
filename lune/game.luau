--!strict
--- Pushes the universe and place settings declared in .game.toml.
---
---   lpm run game status <env>    print what sync would change, offline
---   lpm run game sync <env>      make Roblox match .game.toml
---
--- Safe to rerun: every field goes out under an update mask, so a key you leave
--- out of .game.toml is left alone. Nothing here spends Robux or deletes
--- anything; that is `lpm run hive`.

local process = require("@lune/process")
local stdio = require("@lune/stdio")

local Env = require("./common/env")
local Game = require("./common/game")
local Http = require("./common/http")
local Places = require("./game/places")

local USAGE = "usage: game <status|sync> [environment]"

local function each(config: Game.Config, name: string, visit: (string, number, Game.Place) -> ())
	local ids = Game.placeIds(config, name)

	local keys: { string } = {}
	for key in config.places or {} do
		table.insert(keys, key)
	end
	table.sort(keys)

	for _, key in keys do
		visit(key, ids[key] or 0, (config.places :: { [string]: Game.Place })[key])
	end
end

local function status(name: string)
	local config = Game.read()
	local universeId = Game.universeId(config, name)

	print(`{name} (universe {universeId})`)

	if config.universe then
		print("  update universe settings")
	end

	each(
		config,
		name,
		function(key, placeId)
			if placeId == 0 then
				print(`  skip place {key}: no id under [environments.{name}.places]`)
			else
				print(`  update place {key} ({placeId})`)
			end
		end
	)
end

local function sync(name: string)
	local config = Game.read()
	local universeId = Game.universeId(config, name)
	local http = Http.new(Env.apiKey())

	if config.universe and Places.updateUniverse(http, universeId, config.universe) then
		print("updated universe settings")
	end

	each(
		config,
		name,
		function(key, placeId, place)
			if placeId == 0 then
				print(`skipped place {key}: no id under [environments.{name}.places]`)
			elseif Places.updatePlace(http, universeId, placeId, place) then
				print(`updated place {key} ({placeId})`)
			end
		end
	)
end

local function dispatch()
	local command = process.args[1]

	if command ~= "status" and command ~= "sync" then
		error(USAGE, 0)
	end

	local config = Game.read()
	local name = Game.resolveName(config, process.args[2])

	if command == "status" then
		status(name)
	else
		sync(name)
	end
end

local ok, failure = pcall(dispatch)

if not ok then
	stdio.ewrite(tostring(failure) .. "\n")
	process.exit(1)
end
