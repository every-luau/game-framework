--!strict
--- What the files of a feature start from: every file of `every new`, and the one a person
--- makes in the editor.

local fs = require("@lune/fs")

local codegen = require("./codegen")
local files = require("./files")
local layout = require("./layout")

export type Gui = { name: string, is_known: boolean }
export type Seen = { done: { [string]: boolean }, empty: { [string]: boolean } }

local FOLDER = "src/automations/templates"
local FEATURE = `{FOLDER}/feature`
local FILE = `{FOLDER}/file`
local UI = `{FOLDER}/ui/Interface.luau`
local SUFFIXES = { "UI", "Gui", "GUI", "" }

local templates = {}

--[=[
	@within templates
	@function parts
	@return { string } -- `Constants`, `Controller`, `Interface` and the others
]=]
function templates.parts(): { string }
	local names = {}
	for _, file in fs.readDir(FEATURE) do
		table.insert(names, (string.gsub(file, "%.luau$", "")))
	end

	table.sort(names)
	return names
end

local function count_suffix(guis: { string }, suffix: string): number
	local count = 0
	for _, gui in guis do
		if #gui > #suffix and string.sub(gui, -#suffix) == suffix then
			count += 1
		end
	end

	return count
end

--[=[
	@within templates
	@function gui
	@param name string -- of the interface, like Shop
	@param guis { string } -- the ScreenGuis of StarterGui
	@return Gui?

	The ScreenGui an interface shows. A game that draws its screens in Studio and does not
	have this one yet gets the name it should have, written like the others. Nil for a game
	with no ScreenGui at all, which draws in code.
]=]
function templates.gui(name: string, guis: { string }): Gui?
	for _, suffix in SUFFIXES do
		if table.find(guis, name .. suffix) then
			return { name = name .. suffix, is_known = true }
		end
	end

	if #guis == 0 then
		return nil
	end

	local suffix = if count_suffix(guis, "Gui") > count_suffix(guis, "UI") then "Gui" else "UI"
	return { name = name .. suffix, is_known = false }
end

local function with_gui(gui: string): string
	return (string.gsub(fs.readFile(UI), '"__UI__"', function()
		return codegen.quote(gui)
	end))
end

--- The template of a file of `every new`, whose names are still to fill.
function templates.of_feature(part: string, gui: string?): string
	return if gui and part == "Interface" then with_gui(gui) else fs.readFile(`{FEATURE}/{part}.luau`)
end

--[=[
	@within templates
	@function of_file
	@param path string -- like src/features/Shop/ShopInterface.luau
	@param guis { string } -- the ScreenGuis of StarterGui
	@return string? -- nil when the name says nothing
	@return Gui?

	What a file made by hand starts with. It requires nothing that is not there.
]=]
function templates.of_file(path: string, guis: { string }): (string?, Gui?)
	local folder, file = string.match(path, `^{layout.FEATURES}/(.+)/([^/]+)%.luau$`)
	if not folder or not file then
		return nil, nil
	end

	for _, part in templates.parts() do
		local name = string.match(file, `^(%u%w*){part}$`)
		if not name then
			continue
		end

		local gui = if part == "Interface" then templates.gui(name, guis) else nil
		local own = part
		if part == "Controller" and fs.isFile(`{layout.FEATURES}/{folder}/{name}Interface.luau`) then
			own = "ControllerOfInterface"
		end

		local text = if fs.isFile(`{FILE}/{own}.luau`)
			then fs.readFile(`{FILE}/{own}.luau`)
			else templates.of_feature(part, if gui then gui.name else nil)

		return string.gsub(string.gsub(text, "__FOLDER__", folder), "__NAME__", name), gui
	end

	return nil, nil
end

--[=[
	@within templates
	@function find_empty
	@param seen Seen -- what the last call knew, changed in place
	@param paths { string }
	@param read (path: string) -> string
	@return { string } -- the empty files to fill

	A file counts as empty the second time it is: git and the editors make a file first, and
	write in it just after. One that had something in it is never given back, even when a
	person empties it.
]=]
function templates.find_empty(seen: Seen, paths: { string }, read: (path: string) -> string): { string }
	local found = {}
	local here: { [string]: boolean } = {}

	for _, path in paths do
		here[path] = true

		if seen.done[path] then
			continue
		elseif string.find(read(path), "%S") then
			seen.done[path] = true
		elseif seen.empty[path] then
			seen.done[path] = true
			table.insert(found, path)
		else
			seen.empty[path] = true
		end
	end

	for _, known in { seen.done, seen.empty } do
		for path in table.clone(known) do
			if not here[path] then
				known[path] = nil
			end
		end
	end

	return found
end

--- The scripts of the features, the only files a template goes in.
function templates.scripts(): { string }
	local found = {}
	for _, path in files.walk(layout.FEATURES) do
		if files.extension(path) == "luau" then
			table.insert(found, path)
		end
	end

	return found
end

--- What to do in Studio before an interface can show its ScreenGui.
function templates.explain(gui: Gui?): string?
	return if gui and not gui.is_known
		then `  it shows {gui.name}, which is not in Studio yet: make a ScreenGui with this name in StarterGui`
		else nil
end

return templates
