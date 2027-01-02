--!strict
--- Makes the program `every` in `dist/`. `lune build` takes one file, so the modules
--- are joined first. Only relative requires are joined, `@lune/...` stays.
---
---   embr run build            for this computer
---   embr run build all        for Windows, macOS and Linux

local fs = require("@lune/fs")
local process = require("@lune/process")

local ENTRY = "src/main"
local BUNDLE = "dist/every.luau"
local TARGETS = { "windows-x86_64", "macos-aarch64", "macos-x86_64", "linux-x86_64", "linux-aarch64" }

local modules: { string } = {}
local seen: { [string]: boolean } = {}

local function resolve(from: string, target: string): string
	local parts = string.split(from, "/")
	table.remove(parts)

	for _, part in string.split(target, "/") do
		if part == ".." then
			table.remove(parts)
		elseif part ~= "." then
			table.insert(parts, part)
		end
	end

	return table.concat(parts, "/")
end

local function add(path: string)
	if seen[path] then
		return
	end

	seen[path] = true

	local source = fs.readFile(`{path}.luau`)
	for target in string.gmatch(source, 'require%("(%.[^"]+)"%)') do
		add(resolve(path, target))
	end

	source = string.gsub(source, 'require%("(%.[^"]+)"%)', function(target)
		return `load_module("{resolve(path, target)}")`
	end)

	source = string.gsub(source, "%f[%w_]export type ", "type ")
	table.insert(modules, `modules["{path}"] = function()\n{source}\nend\n`)
end

local function exec(program: string, arguments: { string })
	if not process.exec(program, arguments, { stdio = "forward" }).ok then
		process.exit(1)
	end
end

if not fs.isDir("dist") then
	fs.writeDir("dist")
end

add(ENTRY)
fs.writeFile(
	BUNDLE,
	table.concat({
		"local modules: { [string]: () -> any } = {}",
		"local loaded: { [string]: any } = {}",
		"local function load_module(name: string): any",
		"\tif loaded[name] == nil then",
		"\t\tloaded[name] = modules[name]()",
		"\tend",
		"",
		"\treturn loaded[name]",
		"end",
		"",
		table.concat(modules, "\n"),
		`load_module("{ENTRY}")`,
		"",
	}, "\n")
)

if process.args[1] == "all" then
	for _, target in TARGETS do
		local name = if string.find(target, "windows") then `dist/every-{target}.exe` else `dist/every-{target}`
		exec("lune", { "build", BUNDLE, "-t", target, "-o", name })
	end
else
	exec("lune", { "build", BUNDLE, "-o", if process.os == "windows" then "dist/every.exe" else "dist/every" })
end
