--!strict

local fs = require("@lune/fs")

local files = require("./files")
local manifest = require("./manifest")

export type Place = { name: string, project: string, build: string }

local FEATURES = "src/features"
local COMMON = "common"
local FOLDER = ".places"
local CONFIG = "default.rogen.json"

local layout = { FEATURES = FEATURES, COMMON = COMMON, FOLDER = FOLDER, CONFIG = CONFIG }

--[=[
	@within layout
	@function places
	@param wanted Manifest
	@return { Place } -- only `root` when cloud.toml names no place

	What to build. A game of one place is the default project, and each named place has
	a project of its own in `.places`.
]=]
function layout.places(wanted: manifest.Manifest): { Place }
	local names = files.sorted_keys(wanted.places)
	if #names == 0 then
		return { { name = manifest.ROOT, project = "default.project.json", build = "game.rbxl" } }
	end

	local found = {}
	for _, name in names do
		table.insert(found, { name = name, project = `{FOLDER}/{name}.project.json`, build = `{FOLDER}/{name}.rbxl` })
	end

	return found
end

--[=[
	@within layout
	@function ids
	@param wanted Manifest
	@param name string
	@return { number } -- what the place called `name` is in each environment
]=]
function layout.ids(wanted: manifest.Manifest, name: string): { number }
	local found = {}
	for _, env in files.sorted_keys(wanted.env_places) do
		local id = wanted.env_places[env][name]
		if id and not table.find(found, id) then
			table.insert(found, id)
		end
	end

	return found
end

--[=[
	@within layout
	@function pick
	@param all { Place }
	@param names { string }
	@return { Place } -- in the order of `names`

	Fails when a name is not a place.
]=]
function layout.pick(all: { Place }, names: { string }): { Place }
	local picked: { Place } = {}
	local known: { string } = {}

	for _, place in all do
		table.insert(known, place.name)
	end

	for _, name in names do
		local index = table.find(known, name)
		if not index then
			error(`there is no place called {name}, only {table.concat(known, ", ")}. Add one with \`every place {name}\``, 0)
		end

		table.insert(picked, all[index])
	end

	return picked
end

function layout.folders(): { string }
	local found = {}
	for _, name in if fs.isDir(FEATURES) then fs.readDir(FEATURES) else {} do
		if fs.isDir(`{FEATURES}/{name}`) then
			table.insert(found, name)
		end
	end

	table.sort(found)
	return found
end

--[=[
	@within layout
	@function sources
	@param names { string } -- none for a game of one place
	@return { string }

	Where the features are: right in `src/features` for a game of one place, or in `common`
	and in a folder for each place.
]=]
function layout.sources(names: { string }): { string }
	if #names == 0 then
		return { FEATURES }
	end

	local sources = { `{FEATURES}/{COMMON}` }
	for _, name in names do
		table.insert(sources, `{FEATURES}/{name}`)
	end

	return sources
end

function layout.set_sources(text: string, sources: { string }): string
	local lines = {}
	for _, source in sources do
		table.insert(lines, `\t\t"{source}"`)
	end

	local list = `"sourcePaths": [\n{table.concat(lines, ",\n")}\n\t]`
	local edited, count = string.gsub(text, '"sourcePaths"%s*:%s*%b[]', function()
		return list
	end, 1)

	return if count == 1 then edited else error(`{CONFIG} has no sourcePaths`, 0)
end

local function to_built(tree: any): any
	local built = {}
	for key, value in tree do
		if key == "$path" then
			built[key] = if type(value) == "table"
				then { optional = `../dist/{value.optional}` }
				else `../dist/{value}`
		else
			built[key] = if type(value) == "table" then to_built(value) else value
		end
	end

	return built
end

--[=[
	@within layout
	@function config
	@param default any -- what default.rogen.json holds
	@param name string
	@param ids { number } -- this place, in each environment
	@return any

	The rogen config of one place: the framework, `common` and its own folder. Rojo
	refuses to sync it into another place.
]=]
function layout.config(default: any, name: string, ids: { number }): any
	local config = table.clone(default)
	config.name = name
	config.servePlaceIds = ids
	config.tree = to_built(default.tree)
	config.compiledPath = `../dist/{FEATURES}`
	config.sourcePaths = {}

	for _, source in layout.sources({ name }) do
		table.insert(config.sourcePaths, `../{source}`)
	end

	return config
end

--[=[
	@within layout
	@function problems
	@param names { string } -- the places of cloud.toml
	@param folders { string } -- the folders of src/features
	@param code { [string]: string } -- each script, by its path from src/features
	@return { string }

	What would work in the editor and break in the game.
]=]
function layout.problems(names: { string }, folders: { string }, code: { [string]: string }): { string }
	local problems: { string } = {}
	local owners: { [string]: string } = {}

	if #names == 0 then
		if table.find(folders, COMMON) then
			table.insert(problems, `{FEATURES}/{COMMON} is for a game with several places: move its features to {FEATURES}`)
		end

		return problems
	end

	for _, folder in folders do
		if folder == COMMON or table.find(names, folder) then
			continue
		elseif string.match(folder, "^%u") then
			table.insert(problems, `{FEATURES}/{folder}: move it to {FEATURES}/{COMMON}/{folder}, for every place`)
		else
			table.insert(problems, `{FEATURES}/{folder}: no place has this name. Add it with \`every place {folder}\``)
		end
	end

	for _, path in files.sorted_keys(code) do
		local folder, rest = string.match(path, "^([^/]+)/(.+)$")
		if not folder or not rest then
			table.insert(problems, `{FEATURES}/{path}: put it in {FEATURES}/{COMMON}`)
			continue
		elseif folder ~= COMMON and not table.find(names, folder) then
			continue
		end

		if owners[rest] then
			table.insert(problems, `{FEATURES}/{path}: {owners[rest]} has the same file, give it another name`)
		end

		owners[rest] = owners[rest] or folder

		for other in string.gmatch(code[path], `require%(?%s*["']@features/([^/"']+)`) do
			if other == COMMON or other == folder then
				continue
			end

			local why = if not table.find(names, other)
				then `there is no such place. For every place, it is @features/{COMMON}/{other}`
				elseif folder == COMMON then `{COMMON} is in every place, and {other} is not`
				else `{folder} does not have the code of {other}. Move it to {COMMON}`

			table.insert(problems, `{FEATURES}/{path} requires @features/{other}: {why}`)
		end
	end

	return problems
end

--[=[
	@within layout
	@function provider_problems
	@param code { [string]: string } -- each script, by its path from src/features
	@return { string }

	What a provider requires and does not have yet: it runs from ReplicatedFirst, before
	the scripts of the player are there.
]=]
function layout.provider_problems(code: { [string]: string }): { string }
	local problems: { string } = {}

	for _, path in files.sorted_keys(code) do
		if not string.match(path, "Provider%.luau$") then
			continue
		end

		for target in string.gmatch(code[path], `require%(?%s*["']([^"']+)`) do
			local is_late = string.match(target, "^@addons/client/")
				or string.match(target, "^@features/.+/client/")
				or string.match(target, "^@features/.+Controller$")
				or string.match(target, "^@features/.+Interface$")

			if is_late then
				table.insert(problems, `{FEATURES}/{path} requires {target}, which comes after the providers`)
			end
		end
	end

	return problems
end

--[=[
	@within layout
	@function to_common
	@param text string -- a script
	@return string

	The script, once the features of a game of one place are in `common`.
]=]
function layout.to_common(text: string): string
	return (string.gsub(text, `(["']@features/)`, `%1{COMMON}/`))
end

function layout.read_code(): { [string]: string }
	local code = {}
	for _, path in files.walk(FEATURES) do
		if files.extension(path) == "luau" then
			code[string.sub(path, #FEATURES + 2)] = fs.readFile(path)
		end
	end

	return code
end

return layout
