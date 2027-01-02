--!strict
--- Makes the feature Demo, with an example of everything a feature can do. Delete its folder
--- when you have seen it.
---
---   every demo
---
--- The window drawn in Studio needs a ScreenGui called DemoUI, so its two files are written
--- once every-plugin has sent it.

local fs = require("@lune/fs")

local files = require("./core/files")
local layout = require("./core/layout")
local manifest = require("./core/manifest")
local shell = require("./core/shell")
local tree = require("./core/tree")

local TEMPLATES = "src/automations/templates/demo"
local GUI = "DemoUI"
local DRAWN = { Title = "TextLabel", Button = "TextButton" }

--- For the command bar of Studio.
local MAKE_GUI = `local g = Instance.new("ScreenGui", game.StarterGui) g.Name = "{GUI}" `
	.. `local t = Instance.new("TextLabel", g) t.Name = "Title" t.Size = UDim2.fromOffset(300, 50) t.Position = UDim2.fromScale(0.4, 0.3) `
	.. `local b = Instance.new("TextButton", g) b.Name = "Button" b.Text = "Click" b.Size = UDim2.fromOffset(300, 50) b.Position = UDim2.fromScale(0.4, 0.45)`

shell.main(function()
	local is_drawn = tree.has_gui(tree.load(), GUI, DRAWN)
	local place = if #files.sorted_keys(manifest.load().places) > 0 then `{layout.COMMON}/` else ""
	local folder = `{layout.FEATURES}/{place}Demo`

	if not fs.isDir(folder) then
		fs.writeDir(folder)
	end

	for _, file in fs.readDir(TEMPLATES) do
		local path = `{folder}/{file}`
		if string.match(file, "^DemoScreen") and not is_drawn then
			continue
		elseif fs.isFile(path) then
			print(`kept  {path}`)
		else
			fs.writeFile(path, (string.gsub(fs.readFile(`{TEMPLATES}/{file}`), "__PLACE__/", place)))
			print(`wrote {path}`)
		end
	end

	if not is_drawn then
		print(`\nFor the window drawn in Studio, run this in the command bar of Studio while \`every dev\` runs,`)
		print(`then \`every demo\` again:\n\n{MAKE_GUI}`)
	end
end)
