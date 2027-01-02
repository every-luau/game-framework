--!strict
--- What every-plugin asks to the project. Each answer is a table, and an error is the
--- sentence the plugin shows.

local fs = require("@lune/fs")
local process = require("@lune/process")

local files = require("./files")
local layout = require("./layout")
local manifest = require("./manifest")
local tree = require("./tree")

local function get_name(): string
	return string.match(string.gsub(process.cwd, "[/\\]+$", ""), "[^/\\]+$") or "game"
end

local function get_features(wanted: manifest.Manifest): { string }
	local found = {}
	for _, source in layout.sources(files.sorted_keys(wanted.places)) do
		for _, name in if fs.isDir(source) then fs.readDir(source) else {} do
			if fs.isDir(`{source}/{name}`) and not table.find(found, name) then
				table.insert(found, name)
			end
		end
	end

	table.sort(found)
	return found
end

local function project(_asked: any): any
	local wanted = manifest.load()
	local universes = {}

	for _, name in files.sorted_keys(wanted.universes) do
		if wanted.universes[name] ~= 0 then
			table.insert(universes, wanted.universes[name])
		end
	end

	return {
		name = get_name(),
		universes = universes,
		places = files.sorted_keys(wanted.places),
		features = get_features(wanted),
	}
end

--- A place with nothing in it is often one that was just built, so it only replaces
--- something when the user asks for it with `force`.
local function save_tree(asked: any): any
	local place = tree.place(manifest.load(), tonumber(asked.place) or 0)
	local nodes = tree.parse(asked.services)
	local lock = tree.load()

	if #nodes == 0 and #(lock[place] or {}) > 0 and asked.force ~= true then
		return { kept = true, guis = tree.guis(lock) }
	end

	if tree.save(place, nodes) then
		print(`wrote {tree.LOCK} from Studio`)
	end

	return { guis = tree.guis(tree.load()) }
end

local function new(asked: any): any
	local name, gui, place = asked.name, asked.gui, asked.place
	if type(name) ~= "string" or not string.match(name, "^%u%w*$") then
		error("the name must be in PascalCase, like Shop or DailyReward", 0)
	elseif gui ~= nil and not table.find(tree.guis(tree.load()), gui) then
		error("this ScreenGui has no type yet", 0)
	end

	local places = files.sorted_keys(manifest.load().places)
	local folder = ""

	if #places > 0 then
		folder = `{if table.find(places, place) then place else layout.COMMON}/`
	end

	local params = { "run", "src/automations/feature", `{folder}{name}` }
	if asked.only_interface == true then
		table.insert(params, "Interface")
	end

	if gui then
		table.insert(params, "--ui")
		table.insert(params, gui)
	end

	local result = process.exec("lune", params)
	if not result.ok then
		error(if result.stderr ~= "" then result.stderr else "the feature could not be made", 0)
	end

	print(result.stdout)

	local first = string.match(result.stdout, "wrote ([^\r\n]+Interface%.luau)") or string.match(result.stdout, "wrote ([^\r\n]+)")
	if not first then
		error(`{name} is there already`, 0)
	end

	return { file = first }
end

return { ["/project"] = project, ["/tree"] = save_tree, ["/new"] = new } :: { [string]: (asked: any) -> any }
