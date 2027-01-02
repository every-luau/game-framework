--!strict
--- Writes the template of a file as soon as a person makes it, while `every dev` runs: an
--- empty `ShopInterface.luau` becomes an interface, a `ShopService.luau` a service.
---
--- A file with something in it is never changed.

local fs = require("@lune/fs")
local task = require("@lune/task")

local templates = require("./core/templates")
local tree = require("./core/tree")

local PAUSE = 0.3

local seen: templates.Seen = { done = {}, empty = {} }

local function fill(path: string)
	local text, gui = templates.of_file(path, tree.guis(tree.load()))
	if not text then
		return
	end

	fs.writeFile(path, text)
	print(`wrote {path}`)

	local advice = templates.explain(gui)
	if advice then
		print(advice)
	end
end

while true do
	-- a file can go away between the list and the read, and the next turn sees it
	local is_read, empty = pcall(function(): { string }
		return templates.find_empty(seen, templates.scripts(), fs.readFile)
	end)

	for _, path in if is_read then empty else {} do
		local is_filled, problem = pcall(fill, path)
		if not is_filled then
			print(`{path} is still empty: {problem}`)
		end
	end

	task.wait(PAUSE)
end
