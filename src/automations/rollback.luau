--!strict

local process = require("@lune/process")
local stdio = require("@lune/stdio")

local ask = require("./core/ask")
local client = require("./roblox/client")
local discord = require("./core/discord")
local github = require("./github")
local key = require("./core/key")
local manifest = require("./core/manifest")
local places = require("./roblox/places")
local releases = require("./core/releases")
local ship = require("./core/ship")

local USAGE = "usage: embr run rollback [place] [version] [--env name] [--yes]"

local function read_arguments(): (string?, number?, string?, boolean)
	local place: string? = nil
	local version: number? = nil
	local env: string? = nil
	local yes = false
	local index = 1

	while index <= #process.args do
		local argument = process.args[index]
		if argument == "--yes" then
			yes = true
		elseif argument == "--env" then
			index += 1
			env = process.args[index] or error(USAGE, 0)
		elseif tonumber(argument) then
			version = tonumber(argument)
		elseif argument ~= "--" and (place or string.sub(argument, 1, 1) == "-") then
			error(USAGE, 0)
		elseif argument ~= "--" then
			place = argument
		end

		index += 1
	end

	return place, version, env, yes
end

local function describe(version: places.Version, known: { releases.Release }, env: string, label: string?): string
	local date = string.gsub(string.sub(version.created, 1, 16), "T", " ")
	for _, release in known do
		if releases.version_of(release.body, env, label) == version.number then
			return `version {version.number}, {date}, {release.tag}`
		end
	end

	return `version {version.number}, {date}`
end

local function choose(old: { places.Version }, known: { releases.Release }, env: string, label: string?): number
	local options = {}
	for _, version in old do
		table.insert(options, describe(version, known, env, label))
	end

	local picked = stdio.prompt("select", "Which version do you want back?", options)
	return if picked then old[picked].number else error("nothing was changed", 0)
end

local function choose_place(targets: { places.Target }): places.Target
	if #targets == 1 then
		return targets[1]
	end

	local options = {}
	for _, target in targets do
		table.insert(options, target.name)
	end

	local index = ask.choose("Which place?", options)
	return if index then targets[index] else error(USAGE, 0)
end

local function run()
	local place_name, wanted_version, env_name, yes = read_arguments()
	local wanted = manifest.load(env_name)

	if wanted.universe == 0 then
		error(`set the universe of {wanted.env} in {manifest.FILE} first`, 0)
	end

	local send = client.new(key.read() or error(`put {key.NAME} in .env first, see .env.example`, 0))
	local targets = places.targets(send, wanted)
	local target = if place_name then places.pick(targets, { place_name })[1] else choose_place(targets)
	local label = ship.label(target)
	local versions = places.published(send, target.id)
	local current = table.remove(versions, 1)

	if not current or #versions == 0 then
		error("the place has no older published version", 0)
	end

	local hub = if wanted.repository then github.new(wanted.repository) else nil
	local known = if hub then hub.releases() else {}
	local version = wanted_version or choose(versions, known, wanted.env, label)

	if version == current.number then
		error(`version {version} is already the one online`, 0)
	end

	print("The map and the code go back to that version. What was saved in Studio since stays in the")
	print("version history, but Studio opens the old one. Prices, badges and saved data do not change.")

	if not yes and not stdio.prompt("confirm", `Put version {version} of {target.name} online on {wanted.env} ({wanted.universe})?`) then
		print("nothing was changed")
		return
	end

	local made = places.publish(send, target.id, places.download(send, target.id, version))
	print(`version {version} of {target.name} is online again, as version {made}`)

	local last: releases.Release? = nil
	for _, release in known do
		if not release.draft and (not last or releases.version_of(release.body, wanted.env, label) == current.number) then
			last = release
		end
	end

	if hub and last then
		local note = `Rolled back {target.name} to version {version}.`
		hub.edit(last.tag, `{last.body}\n\n{note}\n{releases.mark(made, wanted.env, label)}`)
	end

	discord.announce(wanted.discord, "rollback", function()
		return {
			game = places.name(send, wanted.universe),
			tag = `version {version}`,
			notes = `Back to version {version} of the game.`,
			version = tostring(made),
			play = `https://www.roblox.com/games/{target.id}`,
			github = if wanted.repository then `https://github.com/{wanted.repository}/releases` else "",
		}
	end)
end

local done, problem = pcall(run)
if not done then
	stdio.ewrite(`{problem}\n`)
	process.exit(1)
end
