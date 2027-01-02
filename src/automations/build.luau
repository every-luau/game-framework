--!strict

local fs = require("@lune/fs")
local serde = require("@lune/serde")

local files = require("./core/files")
local layout = require("./core/layout")
local manifest = require("./core/manifest")
local shell = require("./core/shell")

local USAGE = "usage: every build [place]"

local function write(path: string, text: string)
	if not fs.isFile(path) or fs.readFile(path) ~= text then
		fs.writeFile(path, text)
	end
end

local function write_configs(wanted: manifest.Manifest)
	local sources = layout.sources(files.sorted_keys(wanted.places))
	for _, source in sources do
		if not fs.isDir(source) then
			fs.writeDir(source)
			fs.writeFile(`{source}/.gitkeep`, "")
		end
	end

	local text = layout.set_sources(fs.readFile(layout.CONFIG), sources)
	write(layout.CONFIG, text)

	if next(wanted.places) == nil then
		return
	elseif not fs.isDir(layout.FOLDER) then
		fs.writeDir(layout.FOLDER)
	end

	for name in wanted.places do
		local config = layout.config(serde.decode("json", text), name, layout.ids(wanted, name))
		write(`{layout.FOLDER}/{name}.rogen.json`, serde.encode("json", config, true))
	end
end

local function check(wanted: manifest.Manifest, places: { layout.Place })
	local code = layout.read_code()
	local problems = layout.problems(files.sorted_keys(wanted.places), layout.folders(), code)
	for _, problem in layout.provider_problems(code) do
		table.insert(problems, problem)
	end

	for env in wanted.universes do
		for name in manifest.load(env).places do
			if not wanted.places[name] then
				table.insert(problems, `{manifest.FILE}: env.{env} has a place {name} that experience.places does not have`)
			end
		end
	end

	if #problems > 0 then
		error(table.concat(problems, "\n"), 0)
	end

	print(`{#places} {if #places == 1 then "place is" else "places are"} fine`)
end

shell.main(function()
	local wanted = manifest.load()
	local places = layout.places(wanted)
	local arguments = shell.arguments()

	if arguments[1] == "--check" then
		write_configs(wanted)
		check(wanted, places)

		return
	elseif arguments[1] == "--configs" then
		write_configs(wanted)
		return
	end

	local only_code, keep = arguments[1] == "--code", arguments[1] == "--keep"
	if not only_code and not keep then
		for _, argument in arguments do
			if string.sub(argument, 1, 1) == "-" then
				error(USAGE, 0)
			end
		end

		places = if #arguments > 0 then layout.pick(places, arguments) else places
	end

	if not keep then
		shell.lune("lune/clean")
	end

	write_configs(wanted)
	shell.run("rogen", { "write" })
	shell.run("larvae", { "process" })

	for name in wanted.places do
		shell.run("rogen", { "write", `{layout.FOLDER}/{name}.rogen.json` })
	end

	if only_code then
		return
	end

	for _, place in places do
		local project = if next(wanted.places) then place.project else ".larvae/build.project.json"
		shell.run("rojo", { "build", project, "-o", place.build })
	end
end)
