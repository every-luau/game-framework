--!strict
--- Makes the files of a new feature, ready to run.
---
---   every new                           asks for the rest
---   every new Shop                      every file, in every place
---   every new arena/Race                only in the place arena
---   every new Shop Service              this one, and the ones it requires
---   every new Loading Provider          what runs first, from ReplicatedFirst. Only when asked
---   every new Shop --ui ShopUI          its interface shows a ScreenGui of StarterGui
---
--- Without --ui, the interface shows the ScreenGui of its name, ShopUI or ShopGui, when the
--- game draws its screens in Studio.
---
--- The files come from templates/feature. Change them there, and every feature
--- made after that has the change. A file that exists is never written over.

local fs = require("@lune/fs")

local ask = require("./core/ask")
local files = require("./core/files")
local layout = require("./core/layout")
local manifest = require("./core/manifest")
local shell = require("./core/shell")
local templates = require("./core/templates")
local tree = require("./core/tree")

local ONLY_ASKED = { Provider = true }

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

local function take_gui(arguments: { string }, known: { string }): string?
	local index = table.find(arguments, "--ui")
	if not index then
		return nil
	end

	table.remove(arguments, index)

	local gui = table.remove(arguments, index)
	if not gui then
		error("--ui needs the name of a ScreenGui", 0)
	end

	if not table.find(known, gui) then
		local list = if #known > 0 then `, only {table.concat(known, ", ")}` else ""
		error(`there is no ScreenGui called {gui}{list}. every-plugin sends them from Studio while \`every dev\` runs`, 0)
	end

	return gui
end

local function run()
	local arguments = shell.arguments()
	local guis = tree.guis(tree.load())
	local asked_gui = take_gui(arguments, guis)
	local known = templates.parts()
	local names = files.sorted_keys(manifest.load().places)

	local asked = table.remove(arguments, 1) or ask.text("Name of the feature, like Shop")
	if not asked then
		error(`usage: every new [place/]<Name> [{table.concat(known, "] [")}]`, 0)
	end

	local place, name = string.match(asked, "^([^/]+)/([^/]+)$")
	name = name or asked

	if place and not table.find(names, place) and (place ~= layout.COMMON or #names == 0) then
		error(`there is no place called {place}. Add it with \`every place {place}\``, 0)
	elseif not string.match(name, "^%u%w*$") then
		error(`{name} must be in PascalCase, like Shop or DailyReward`, 0)
	end

	for _, part in arguments do
		if not table.find(known, part) then
			error(`there is no template {part}, only {table.concat(known, ", ")}`, 0)
		end
	end

	local gui: templates.Gui? = if asked_gui
		then { name = asked_gui, is_known = true }
		else templates.gui(name, guis)
	local gui_name = if gui then gui.name else nil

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
		for needed in string.gmatch(templates.of_feature(part, gui_name), "@features/__PLACE__/__NAME__/__NAME__(%a+)") do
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
			local text = string.gsub(templates.of_feature(part, gui_name), "__NAME__", name)
			fs.writeFile(path, (string.gsub(text, "__PLACE__/", chosen)))
			print(`wrote {path}`)

			local advice = if part == "Interface" then templates.explain(gui) else nil
			if advice then
				print(advice)
			end
		end
	end
end

shell.main(run)
