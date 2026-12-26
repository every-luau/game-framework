--!strict

local fs = require("@lune/fs")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")
local stdio = require("@lune/stdio")
local task = require("@lune/task")

local client = require("./roblox/client")
local follow = require("./commands/follow")
local github = require("./github")
local key = require("./core/key")
local manifest = require("./core/manifest")
local merge = require("./core/merge")
local places = require("./roblox/places")
local releases = require("./core/releases")

local BUILD = "game.rbxl"
local PROJECT = "default.project.json"
local SECONDS_BETWEEN_LOOKS = 60

local USAGE = [[
embr run release <command>

  watch           makes a GitHub release each time the root place is published.
                  embr dev runs it
  publish <tag>   publishes the code of game.rbxl to the root place, and keeps its map.
                  The release workflow runs it
]]

local function merged(place: string): string
	local tree = (serde.decode("json", fs.readFile(PROJECT)) :: any).tree
	local game = roblox.deserializePlace(place)
	merge.code(tree, roblox.deserializePlace(fs.readFile(BUILD)), game)

	return roblox.serializePlace(game)
end

local function publish(tag: string)
	local wanted = manifest.load()
	local repository = wanted.repository

	if not repository or wanted.universe == 0 then
		print(`{manifest.FILE} has no repository or no universe: nothing to publish`)
		return
	elseif process.env.GITHUB_REPOSITORY and string.lower(process.env.GITHUB_REPOSITORY) ~= string.lower(repository) then
		print(`this is not {repository}: nothing to publish`)
		return
	end

	local hub = github.new(repository)
	local body: string? = nil

	for _, release in hub.releases() do
		if release.tag == tag then
			body = release.body
		end
	end

	if not body then
		error(`{repository} has no release {tag}`, 0)
	elseif releases.version_of(body) then
		print(`{tag} is already version {releases.version_of(body)} of the place`)
		return
	end

	local send = client.new(key.read() or error(`{key.NAME} is missing`, 0))
	local root = places.root(send, wanted.universe)
	local version = places.publish(send, root, merged(places.download(send, root)))

	hub.edit(tag, `{body}\n\n{releases.mark(version)}`)
	print(`published {tag} as version {version} of {root}`)
end

local function watch()
	local look = follow(function()
		local wanted = manifest.load()
		local api_key = key.read()

		if not wanted.repository or wanted.universe == 0 or not api_key then
			return nil
		end

		return { send = client.new(api_key), universe = wanted.universe, hub = github.new(wanted.repository) }
	end, github.commit)

	local last_problem = ""
	while true do
		local ok, result = pcall(look)
		local problem = if ok then "" else tostring(result)

		if ok and result then
			print(`release: {result}`)
		elseif problem ~= "" and problem ~= last_problem then
			print(`release: {problem}`)
		end

		last_problem = problem
		task.wait(SECONDS_BETWEEN_LOOKS)
	end
end

local function run()
	local command, tag = process.args[1], process.args[2]
	if command == "watch" then
		watch()
	elseif command == "publish" and tag then
		publish(tag)
	else
		error(USAGE, 0)
	end
end

local done, problem = pcall(run)
if not done then
	stdio.ewrite(`{problem}\n`)
	process.exit(1)
end
