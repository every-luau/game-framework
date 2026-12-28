--!strict

local fs = require("@lune/fs")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")

local client = require("../roblox/client")
local layout = require("./layout")
local manifest = require("./manifest")
local merge = require("./merge")
local places = require("../roblox/places")
local releases = require("./releases")

local ship = {}

--[=[
	@within ship
	@function publish
	@param send Client
	@param target Target
	@param built { Place } -- the places of the last build
	@return number -- the version it became

	Puts the code of the build in the last save of the place, and publishes it.
]=]
function ship.publish(send: client.Client, target: places.Target, built: { layout.Place }): number
	local place = layout.pick(built, { target.name })[1]
	local tree = (serde.decode("json", fs.readFile(place.project)) :: any).tree
	local game = roblox.deserializePlace(places.download(send, target.id))

	merge.code(tree, roblox.deserializePlace(fs.readFile(place.build)), game)
	return places.publish(send, target.id, roblox.serializePlace(game))
end

--[=[
	@within ship
	@function marks
	@param send Client
	@param targets { Target }
	@param env string
	@return string

	The lines of a release for what is online now, so that it publishes nothing again.
]=]
function ship.marks(send: client.Client, targets: { places.Target }, env: string): string
	local lines = {}
	for _, target in targets do
		table.insert(lines, releases.mark(places.published_version(send, target.id), env, ship.label(target)))
	end

	return table.concat(lines, "\n")
end

function ship.label(target: places.Target): string?
	return if target.root then nil else target.name
end

function ship.root_last(targets: { places.Target }): { places.Target }
	local sorted = table.clone(targets)
	table.sort(sorted, function(left: places.Target, right: places.Target)
		if left.root ~= right.root then
			return right.root
		end

		return left.name < right.name
	end)

	return sorted
end

--[=[
	@within ship
	@function names
	@param targets { Target }
	@return string -- what `after_publish` may call them, for `--released`
]=]
function ship.names(targets: { places.Target }): string
	local names = {}
	for _, target in targets do
		table.insert(names, target.name)

		if target.root and target.name ~= manifest.ROOT then
			table.insert(names, manifest.ROOT)
		end
	end

	return table.concat(names, ",")
end

return ship
