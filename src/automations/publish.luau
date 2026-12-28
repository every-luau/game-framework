--!strict

local client = require("./roblox/client")
local ask = require("./core/ask")
local github = require("./github")
local key = require("./core/key")
local layout = require("./core/layout")
local manifest = require("./core/manifest")
local places = require("./roblox/places")
local releases = require("./core/releases")
local shell = require("./core/shell")
local ship = require("./core/ship")

local USAGE = "usage: embr run publish [place] [--env name] [--yes]"
local UNPUSHED = "Published with changes that were not on GitHub yet."

local function read_arguments(): ({ string }, string?, boolean)
	local names: { string } = {}
	local env: string? = nil
	local yes = false
	local arguments = shell.arguments()
	local index = 1

	while index <= #arguments do
		local argument = arguments[index]
		if argument == "--yes" then
			yes = true
		elseif argument == "--env" then
			index += 1
			env = arguments[index] or error(USAGE, 0)
		elseif string.sub(argument, 1, 1) == "-" then
			error(USAGE, 0)
		else
			table.insert(names, argument)
		end

		index += 1
	end

	return names, env, yes
end

local function release(wanted: manifest.Manifest, send: client.Client, targets: { places.Target })
	local hub = github.new(wanted.repository :: string)
	local target, unpushed = github.commit()
	local tags = hub.tags()

	for _, known in hub.releases() do
		table.insert(tags, known.tag)
	end

	local tag = releases.next_tag(tags)
	local marks = ship.marks(send, targets, wanted.env)

	hub.create({
		tag = tag,
		notes = if unpushed then `{marks}\n\n{UNPUSHED}` else marks,
		target = target,
	})

	print(`made the release {tag}`)
end

shell.main(function()
	local names, env, yes = read_arguments()
	local wanted = manifest.load(env)

	if wanted.universe == 0 then
		error(`set the universe of {wanted.env} in {manifest.FILE} first`, 0)
	end

	local send = client.new(key.read() or error(`put {key.NAME} in .env first, see .env.example`, 0))
	local all = places.targets(send, wanted)
	local targets = if #names > 0 then places.pick(all, names) else all

	shell.run("embr", { "run", "check" })
	shell.lune("src/automations/cloud", "plan", "--env", wanted.env)

	local listed = {}
	for _, target in targets do
		table.insert(listed, target.name)
	end

	print(`\nThis puts the code of this folder in {table.concat(listed, ", ")} of {places.name(send, wanted.universe)}, for the players.`)
	print("The map is the last save of each place, published or not. Save and close Studio first.")

	if not yes and not ask.confirm(`Publish on {wanted.env}?`) then
		print("nothing was changed")
		return
	end

	shell.lune("src/automations/cloud", "sync", "--yes", "--env", wanted.env)
	shell.lune("src/automations/build", "--keep")

	local done = {}
	for _, target in ship.root_last(targets) do
		local version = ship.publish(send, target, layout.places(manifest.load()))
		table.insert(done, target)
		print(`published {target.name}, version {version}`)
	end

	if wanted.env == manifest.MAIN and wanted.repository and #targets == #all then
		local made, why = pcall(release, wanted, send, all)
		if not made then
			print(`the game is published, but there is no release on GitHub: {why}`)
		end
	end

	shell.lune("src/automations/cloud", "sync", "--yes", "--env", wanted.env, "--released", ship.names(done))
	print("\nOnly new servers have the update. Restart the others from the Creator Hub.")
end)
