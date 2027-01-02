--!strict
--- Makes the files of a new feature, ready to run.
---
---   embr run new                           asks for the rest
---   embr run new Shop                      every file, in every place
---   embr run new arena/Race                only in the place arena
---   embr run new Shop Service              this one, and the ones it requires
---   embr run new Loading Provider          what runs first, from ReplicatedFirst. Only when asked
---   embr run new Shop --ui ShopUI          its interface shows a ScreenGui of StarterGui
---
--- The files come from templates/feature. Change them there, and every feature
--- made after that has the change. A file that exists is never written over.

local fs = require("@lune/fs")

local ask = require("./core/ask")
local codegen = require("./core/codegen")
local files = require("./core/files")
local layout = require("./core/layout")
local manifest = require("./core/manifest")
local shell = require("./core/shell")
local tree = require("./core/tree")

local TEMPLATES = "src/automations/templates/feature"
local ONLY_ASKED = { Provider = true }
local UI_TEMPLATE = "src/automations/templates/ui/Interface.luau"

local function parts(): { string }
	local names = {}
	for _, file in fs.readDir(TEMPLATES) do
		table.insert(names, (string.gsub(file, "%.luau$", "")))
	end

	table.sort(names)
	return names
end

local function choose_folder(names: { string }): string
	if #names == 0 then
		return ""
	end

	local options = { "every place" }
	for _, name in names do
		table.insert(options, `only {name}`)
	end

	local index = ask.choose("Where is it?", options)
	return if index and index > 1 then `{names[index - 1]}/` else `{layout.COMMON}/`
end

local function take_gui(arguments: { string }): string?
	local index = table.find(arguments, "--ui")
	if not index then
		return nil
	end

	table.remove(arguments, index)

	local gui = table.remove(arguments, index)
	if not gui then
		error("--ui needs the name of a ScreenGui", 0)
	end

	local known = tree.guis(tree.load())
	if not table.find(known, gui) then
		local list = if #known > 0 then `, only {table.concat(known, ", ")}` else ""
		error(`there is no ScreenGui called {gui}{list}. every-plugin sends them from Studio while embr dev runs`, 0)
	end

	return gui
end

local function read_template(part: string, gui: string?): string
	if not gui or part ~= "Interface" then
		return fs.readFile(`{TEMPLATES}/{part}.luau`)
	end

	return (string.gsub(fs.readFile(UI_TEMPLATE), '"__UI__"', function()
		return codegen.quote(gui)
	end))
end

local function run()
	local arguments = shell.arguments()
	local gui = take_gui(arguments)
	local known = parts()
	local names = files.sorted_keys(manifest.load().places)

	local asked = table.remove(arguments, 1) or ask.text("Name of the feature, like Shop")
	if not asked then
		error(`usage: embr run new [place/]<Name> [{table.concat(known, "] [")}]`, 0)
	end

	local place, name = string.match(asked, "^([^/]+)/([^/]+)$")
	name = name or asked

	if place and not table.find(names, place) and (place ~= layout.COMMON or #names == 0) then
		error(`there is no place called {place}. Add it with embr run place {place}`, 0)
	elseif not string.match(name, "^%u%w*$") then
		error(`{name} must be in PascalCase, like Shop or DailyReward`, 0)
	end

	for _, part in arguments do
		if not table.find(known, part) then
			error(`there is no template {part}, only {table.concat(known, ", ")}`, 0)
		end
	end

	local chosen = if place then `{place}/` else choose_folder(names)
	local wanted = arguments
	if #wanted == 0 then
		for _, part in known do
			if not ONLY_ASKED[part] then
				table.insert(wanted, part)
			end
		end
	end

	for _, part in wanted do
		for needed in string.gmatch(read_template(part, gui), "@features/__PLACE__/__NAME__/__NAME__(%a+)") do
			if not table.find(wanted, needed) then
				table.insert(wanted, needed)
			end
		end
	end

	local folder = `{layout.FEATURES}/{chosen}{name}`
	if not fs.isDir(folder) then
		fs.writeDir(folder)
	end

	for _, part in wanted do
		local path = `{folder}/{name}{part}.luau`
		if fs.isFile(path) then
			print(`kept  {path}`)
		else
			local text = string.gsub(read_template(part, gui), "__NAME__", name)
			fs.writeFile(path, (string.gsub(text, "__PLACE__/", chosen)))
			print(`wrote {path}`)
		end
	end
end

shell.main(run)
