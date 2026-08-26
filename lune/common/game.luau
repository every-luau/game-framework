--!strict
--- Reads .game.toml. Everything that needs a universe or a place id goes
--- through here: `lpm run game`, `lpm run hive` and `lpm start` all resolve
--- environments from one file.

local fs = require("@lune/fs")
local serde = require("@lune/serde")

local PATH = ".game.toml"

export type Environment = { universeId: number, places: { [string]: number }? }

export type Universe = { displayName: string?, description: string? }

export type Place = {
	displayName: string?,
	description: string?,
	serverSize: number?,
}

export type Config = {
	default: string?,
	startPlace: string?,
	environments: { [string]: Environment },
	universe: Universe?,
	places: { [string]: Place }?,
}

local Game = {}

Game.path = PATH

function Game.read(): Config
	if not fs.isFile(PATH) then
		error(`{PATH} not found; run this from the project root`, 0)
	end

	return serde.decode("toml", fs.readFile(PATH)) :: Config
end

function Game.names(config: Config): { string }
	local names: { string } = {}
	for name in config.environments do
		table.insert(names, name)
	end
	table.sort(names)
	return names
end

--- Falls back to `default` so `lpm start studio` needs no argument.
function Game.resolveName(config: Config, requested: string?): string
	return requested or config.default or "test"
end

function Game.environment(config: Config, name: string): Environment
	local environment = config.environments[name]

	if not environment then
		error(`unknown environment "{name}"; {PATH} declares {table.concat(Game.names(config), ", ")}`, 0)
	end

	if environment.universeId == 0 then
		error(`environment "{name}" has no universeId yet; set it in {PATH}`, 0)
	end

	return environment
end

function Game.universeId(config: Config, name: string): number
	return Game.environment(config, name).universeId
end

function Game.placeIds(config: Config, name: string): { [string]: number }
	return Game.environment(config, name).places or {}
end

function Game.startPlaceId(config: Config, name: string): number
	local key = config.startPlace or "start"
	local placeId = Game.placeIds(config, name)[key] or 0

	if placeId == 0 then
		error(`environment "{name}" has no id for place "{key}"; set it under [environments.{name}.places]`, 0)
	end

	return placeId
end

return Game
