--!strict

local fs = require("@lune/fs")

local ask = require("./core/ask")
local files = require("./core/files")
local fill = require("./core/fill")
local layout = require("./core/layout")
local manifest = require("./core/manifest")
local public = require("./roblox/public")
local shell = require("./core/shell")

local USAGE = "usage: every place [name] [Place ID]"
local FIRST = "lobby"

local function check_name(name: string, places: { [string]: number })
	if not string.match(name, "^%l[%w_]*$") then
		error(`{name} must start with a lowercase letter, like arena: a capital is for features`, 0)
	elseif name == layout.COMMON or name == manifest.ROOT then
		error(`{name} is taken by the framework, use another name`, 0)
	elseif places[name] then
		error(`{name} is already a place, {places[name]}`, 0)
	end
end

local function pick_id(universe: number, places: { [string]: number }): number
	local free, options = {}, {}
	local taken: { [number]: boolean } = {}

	for _, id in places do
		taken[id] = true
	end

	for _, place in public.places(universe) do
		if not taken[place.id] then
			table.insert(free, place)
			table.insert(options, `{place.name} ({place.id})`)
		end
	end

	if #free == 0 then
		error("every place of the game has a name already. Make a new one on the Creator Hub, then run this again", 0)
	end

	local index = ask.choose("Which place is it?", options)
	return if index then free[index].id else error(USAGE, 0)
end

--[=[
	@within place
	@function move_features

	A game of one place has its features right in `src/features`. Its second place needs
	them in `common`, and every script that requires one follows.
]=]
local function move_features()
	local folders = {}
	for _, name in layout.folders() do
		if name ~= layout.COMMON then
			table.insert(folders, name)
		end
	end

	local common = `{layout.FEATURES}/{layout.COMMON}`

	if #folders == 0 then
		return
	elseif fs.isDir(common) then
		error(`{common} exists already: move its features to {layout.FEATURES}, then run this again`, 0)
	end

	fs.writeDir(common)
	for _, name in folders do
		fs.move(`{layout.FEATURES}/{name}`, `{common}/{name}`)
	end

	for _, root in { layout.FEATURES, "src/addons", "src/bootstrap", "tests/engine", "tests/unit" } do
		for _, path in files.walk(root) do
			if files.extension(path) == "luau" then
				local text = fs.readFile(path)
				local moved = layout.to_common(text)

				if moved ~= text then
					fs.writeFile(path, moved)
				end
			end
		end
	end

	print(`moved {table.concat(folders, ", ")} to {common}, which every place has`)
end

shell.main(function()
	local wanted = manifest.load()
	if wanted.universe == 0 then
		error("link your game first, with `every setup`", 0)
	end

	local arguments = shell.arguments()
	local places = table.clone(wanted.places)
	local game = public.game(wanted.universe) or error(`Roblox has no game with the Universe ID {wanted.universe}`, 0)

	if next(places) == nil then
		print(`Players start in "{game.name}". This place needs a name too.`)

		local first = ask.text("Name of the place where players start", FIRST) or FIRST
		check_name(first, places)
		places[first] = game.root
	end

	local name = arguments[1] or ask.text("Name of the new place, like arena") or error(USAGE, 0)
	check_name(name, places)

	local id = if arguments[2]
		then tonumber(arguments[2]) or error(USAGE, 0)
		else pick_id(wanted.universe, places)

	if public.universe_of(id) ~= wanted.universe then
		error(`{id} is not a place of {game.name}`, 0)
	end

	for other, taken in places do
		if taken == id then
			error(`{id} is already the place {other}`, 0)
		end
	end

	if next(wanted.places) == nil then
		move_features()
	end

	places[name] = id
	fs.writeFile(manifest.FILE, fill.places(fs.readFile(manifest.FILE), places))
	shell.lune("src/automations/build", "--configs")

	print(`\n{name} is ready: its features go in {layout.FEATURES}/{name}, and what every place has in {layout.FEATURES}/{layout.COMMON}`)
	print(`Next: \`every new {name}/Round\`, then \`every dev {name}\``)
end)
