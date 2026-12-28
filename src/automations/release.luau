--!strict

local fs = require("@lune/fs")
local process = require("@lune/process")
local stdio = require("@lune/stdio")
local task = require("@lune/task")

local client = require("./roblox/client")
local discord = require("./core/discord")
local follow = require("./commands/follow")
local github = require("./github")
local key = require("./core/key")
local lock = require("./core/lock")
local manifest = require("./core/manifest")
local layout = require("./core/layout")
local places = require("./roblox/places")
local releases = require("./core/releases")
local ship = require("./core/ship")

type Target = {
	manifest: manifest.Manifest,
	hub: github.GitHub,
	release: releases.Release,
	known: { releases.Release },
}

local FILES = ".places/release"
local TEST = "test"
local SECONDS_BETWEEN_LOOKS = 60

local USAGE = [[
embr run release <command>

  watch            makes a GitHub release each time the place where players start
                   is published.
                   embr dev runs it

The release workflow runs the others, in this order:

  prepare <tag>    syncs cloud.toml before the build, so new items have their ids
  files <tag>      copies each built place to .places/release, named after the tag
  publish <tag>    publishes the code of the build to each place, keeps its map,
                   then syncs what waited for the publish
  announce <tag>   tells Discord
  save             commits the ids of the sync to the main branch

A pre-release goes to [env.test], a release to the game.
]]

local function find(tag: string): Target?
	local game = manifest.load()
	local repository = game.repository

	if not repository then
		print(`{manifest.FILE} has no repository: nothing to do`)
		return nil
	elseif process.env.GITHUB_REPOSITORY and string.lower(process.env.GITHUB_REPOSITORY) ~= string.lower(repository) then
		print(`this is not {repository}: nothing to do`)
		return nil
	end

	local hub = github.new(repository)
	local known = hub.releases()

	for _, release in known do
		if release.tag ~= tag then
			continue
		end

		local env = if release.prerelease then TEST else manifest.MAIN
		if (game.universes[env] or 0) == 0 then
			print(`{manifest.FILE} has no universe for {env}: nothing to do`)
			return nil
		end

		return { manifest = manifest.load(env), hub = hub, release = release, known = known }
	end

	return error(`{repository} has no release {tag}`, 0)
end

local function connect(): client.Client
	return client.new(key.read() or error(`{key.NAME} is missing`, 0))
end

local function version_of(target: Target): number?
	return releases.version_of(target.release.body, target.manifest.env)
end

local function sync(target: Target, ...: string)
	local arguments = { "run", "src/automations/cloud", "sync", "--yes", "--env", target.manifest.env, ... }
	arguments[#arguments + 1] = "--message"
	arguments[#arguments + 1] = target.release.tag

	if not process.exec("lune", arguments, { stdio = "forward" }).ok then
		error("the sync failed", 0)
	end
end

local function prepare(tag: string)
	local target = find(tag)
	if target and not version_of(target) then
		sync(target)
	end
end

local function publish(tag: string)
	local target = find(tag)
	if not target then
		return
	end

	local env = target.manifest.env
	local body = target.release.body
	local built = layout.places(manifest.load())
	local send = connect()
	local released = {}

	for _, place in ship.root_last(places.targets(send, target.manifest)) do
		local label = ship.label(place)
		local done = releases.version_of(body, env, label)

		if done then
			print(`{tag} is already version {done} of {place.name}`)
		else
			local version = ship.publish(send, place, built)
			body = `{body}\n\n{releases.mark(version, env, label)}`
			target.hub.edit(tag, body)
			print(`published {tag} as version {version} of {place.name}`)
		end

		if place.root or not done then
			table.insert(released, place)
		end
	end

	sync(target, "--released", ship.names(released))
end

local function copy_files(tag: string)
	if fs.isDir(FILES) then
		fs.removeDir(FILES)
	elseif not fs.isDir(layout.FOLDER) then
		fs.writeDir(layout.FOLDER)
	end

	fs.writeDir(FILES)

	local places_built = layout.places(manifest.load())
	local name = string.match(process.env.GITHUB_REPOSITORY or "", "/(.+)$") or "game"

	for _, place in places_built do
		local suffix = if #places_built > 1 then `-{place.name}` else ""
		local path = `{FILES}/{name}-{string.gsub(tag, "/", "-")}{suffix}.rbxl`
		fs.copy(place.build, path)
		print(path)
	end
end

local function announce(tag: string)
	local target = find(tag)
	if not target then
		return
	end

	local event = if target.release.prerelease then "prerelease" else "release"

	discord.announce(target.manifest.discord, event, function()
		local send = connect()
		local universe = target.manifest.universe
		local notes = releases.notes(target.release.body)

		if notes == "" then
			local before = releases.previous(target.known, target.release)
			notes = if before then discord.changes(target.hub.commits(before.tag, tag)) else ""
		end

		return {
			game = places.name(send, universe),
			tag = tag,
			notes = notes,
			version = tostring(version_of(target) or ""),
			play = `https://www.roblox.com/games/{places.root(send, universe)}`,
			github = `https://github.com/{target.manifest.repository}/releases/tag/{tag}`,
		}
	end)
end

local function save()
	local outputs = manifest.load().outputs
	local branch = process.env.DEFAULT_BRANCH or "main"

	for _, path in { lock.FILE, outputs.products, outputs.configs, outputs.assets } do
		if fs.isFile(path) then
			github.git("add", path)
		end
	end

	if github.git("diff", "--cached", "--name-only") == "" then
		print("the sync changed no file")
		return
	end

	github.git("commit", "--message", "chore: save the ids of the release")

	local commit = string.match(github.git("rev-parse", "HEAD"), "%x+") :: string
	github.git("fetch", "--depth=1", "origin", branch)
	github.git("checkout", "--force", "--detach", "FETCH_HEAD")

	local picked, why = pcall(github.git, "cherry-pick", commit)
	if not picked then
		error(`{branch} has other ids than this release. Run embr run sync there, it finds the items by name\n{why}`, 0)
	end

	github.git("push", "origin", `HEAD:refs/heads/{branch}`)
	print(`saved the ids on {branch}`)
end

local function watch()
	local look = follow(function()
		local wanted = manifest.load()
		local api_key = key.read()

		if not wanted.repository or wanted.universe == 0 or not api_key then
			return nil
		end

		return { send = client.new(api_key), wanted = wanted, hub = github.new(wanted.repository) }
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

local BY_TAG: { [string]: (tag: string) -> () } = { prepare = prepare, files = copy_files, publish = publish, announce = announce }

local function run()
	local command, tag = process.args[1], process.args[2]
	if command == "watch" then
		watch()
	elseif command == "save" then
		save()
	elseif command and BY_TAG[command] and tag then
		BY_TAG[command](tag)
	else
		error(USAGE, 0)
	end
end

local done, problem = pcall(run)
if not done then
	stdio.ewrite(`{problem}\n`)
	process.exit(1)
end
