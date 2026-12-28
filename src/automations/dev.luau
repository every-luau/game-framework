--!strict

local net = require("@lune/net")
local process = require("@lune/process")
local task = require("@lune/task")

local ask = require("./core/ask")
local layout = require("./core/layout")
local manifest = require("./core/manifest")
local shell = require("./core/shell")

local FIRST_PORT = 34872
local LAST_PORT = 34891
local ENV = "EVERY_PLACES"
local SERVE = "--serve"

local function free_ports(count: number): { number }
	local found = {}
	for port = FIRST_PORT, LAST_PORT do
		if #found == count then
			break
		end

		local ok, server = pcall(net.serve, port, function()
			return { status = 503, body = "" }
		end)

		if ok then
			server.stop()
			table.insert(found, port)
		end
	end

	return if #found == count then found else error(`no free port from {FIRST_PORT} to {LAST_PORT}`, 0)
end

local function serve(wanted: manifest.Manifest)
	local places = layout.places(wanted)
	local chosen = process.env[ENV]

	if not chosen then
		local names = {}
		local ports = free_ports(#places)

		for index, place in places do
			table.insert(names, `{place.name}:{ports[index]}`)
		end

		chosen = table.concat(names, ",")
	end

	local configs = { "write", "--watch" }
	for _, entry in string.split(chosen, ",") do
		local name, port = string.match(entry, "^(.+):(%d+)$")
		local place = layout.pick(places, { name :: string })[1]

		if next(wanted.places) == nil then
			shell.run("rojo", { "serve", ".larvae/build.project.json", "--port", port :: string })
			return
		end

		table.insert(configs, `{layout.FOLDER}/{place.name}.rogen.json`)
		task.spawn(shell.run, "rojo", { "serve", place.project, "--port", port })
	end

	shell.run("rogen", configs)
end

local function pick(wanted: manifest.Manifest, names: { string }): { layout.Place }
	local places = layout.places(wanted)

	if #names > 0 then
		return layout.pick(places, names)
	elseif #places == 1 then
		return places
	end

	local options = {}
	for _, place in places do
		table.insert(options, place.name)
	end

	table.insert(options, "all of them")

	local index = ask.choose("Which place do you work on?", options)
	return if index and places[index] then { places[index] } else places
end

shell.main(function()
	local wanted = manifest.load()
	local arguments = shell.arguments()

	if arguments[1] == SERVE then
		serve(wanted)
		return
	end

	local places = pick(wanted, arguments)
	local names, entries = {}, {}
	local ports = free_ports(#places)

	for index, place in places do
		table.insert(names, place.name)
		table.insert(entries, `{place.name}:{ports[index]}`)

		if next(wanted.places) or ports[index] ~= FIRST_PORT then
			print(`{place.name}: in the Rojo plugin, connect to the port {ports[index]}`)
		end
	end

	local question = if next(wanted.places) then `Open {table.concat(names, " and ")} in Studio?` else "Open the game in Studio?"
	if wanted.universe ~= 0 and ask.confirm(question) then
		for _, name in names do
			if wanted.places[name] then
				shell.lune("lune/start", "studio", name)
			else
				shell.lune("lune/start", "studio")
			end
		end
	end

	shell.run("embr", { "serve" }, { [ENV] = table.concat(entries, ",") })
end)
