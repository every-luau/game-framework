--!strict
--- Makes the files of a new feature, ready to run.
---
---   embr run new Shop                      every file
---   embr run new Shop Service              this one, and the ones it requires
---
--- The files come from templates/feature. Change them there, and every feature
--- made after that has the change. A file that exists is never written over.

local fs = require("@lune/fs")
local process = require("@lune/process")
local stdio = require("@lune/stdio")

local TEMPLATES = "src/automations/templates/feature"
local FEATURES = "src/features"

local function parts(): { string }
	local names = {}
	for _, file in fs.readDir(TEMPLATES) do
		table.insert(names, (string.gsub(file, "%.luau$", "")))
	end

	table.sort(names)
	return names
end

local function run()
	local arguments = {}
	for _, argument in process.args do
		if argument ~= "--" then
			table.insert(arguments, argument)
		end
	end

	local known = parts()
	local name = table.remove(arguments, 1)

	if not name then
		error(`usage: embr run new <Name> [{table.concat(known, "] [")}]`, 0)
	elseif not string.match(name, "^%u%w*$") then
		error(`{name} must be in PascalCase, like Shop or DailyReward`, 0)
	end

	for _, part in arguments do
		if not table.find(known, part) then
			error(`there is no template {part}, only {table.concat(known, ", ")}`, 0)
		end
	end

	local wanted = if #arguments > 0 then arguments else known

	for _, part in wanted do
		for needed in string.gmatch(fs.readFile(`{TEMPLATES}/{part}.luau`), "@features/__NAME__/__NAME__(%a+)") do
			if not table.find(wanted, needed) then
				table.insert(wanted, needed)
			end
		end
	end

	local folder = `{FEATURES}/{name}`
	if not fs.isDir(folder) then
		fs.writeDir(folder)
	end

	for _, part in wanted do
		local path = `{folder}/{name}{part}.luau`

		if fs.isFile(path) then
			print(`kept  {path}`)
		else
			fs.writeFile(path, (string.gsub(fs.readFile(`{TEMPLATES}/{part}.luau`), "__NAME__", name)))
			print(`wrote {path}`)
		end
	end
end

local ok, why = pcall(run)
if not ok then
	stdio.ewrite(`{why}\n`)
	process.exit(1)
end
