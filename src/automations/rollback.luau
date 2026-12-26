--!strict

local process = require("@lune/process")
local stdio = require("@lune/stdio")

local client = require("./roblox/client")
local discord = require("./core/discord")
local github = require("./github")
local key = require("./core/key")
local manifest = require("./core/manifest")
local places = require("./roblox/places")
local releases = require("./core/releases")

local USAGE = "usage: embr run rollback [version] [--env name] [--yes]"

local function read_arguments(): (number?, string?, boolean)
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
		elseif argument ~= "--" then
			error(USAGE, 0)
		end

		index += 1
	end

	return version, env, yes
end

local function describe(version: places.Version, known: { releases.Release }, env: string): string
	local date = string.gsub(string.sub(version.created, 1, 16), "T", " ")
	for _, release in known do
		if releases.version_of(release.body, env) == version.number then
			return `version {version.number}, {date}, {release.tag}`
		end
	end

	return `version {version.number}, {date}`
end

local function choose(old: { places.Version }, known: { releases.Release }, env: string): number
	local options = {}
	for _, version in old do
		table.insert(options, describe(version, known, env))
	end

	local picked = stdio.prompt("select", "Which version do you want back?", options)
	return if picked then old[picked].number else error("nothing was changed", 0)
end

local function run()
	local wanted_version, env_name, yes = read_arguments()
	local wanted = manifest.load(env_name)

	if wanted.universe == 0 then
		error(`set the universe of {wanted.env} in {manifest.FILE} first`, 0)
	end

	local send = client.new(key.read() or error(`put {key.NAME} in .env first, see .env.example`, 0))
	local root = places.root(send, wanted.universe)
	local versions = places.published(send, root)
	local current = table.remove(versions, 1)

	if not current or #versions == 0 then
		error("the place has no older published version", 0)
	end

	local hub = if wanted.repository then github.new(wanted.repository) else nil
	local known = if hub then hub.releases() else {}
	local version = wanted_version or choose(versions, known, wanted.env)

	if version == current.number then
		error(`version {version} is already the one online`, 0)
	end

	print("The map and the code go back to that version. What was saved in Studio since stays in the")
	print("version history, but Studio opens the old one. Prices, badges and saved data do not change.")

	if not yes and not stdio.prompt("confirm", `Put version {version} online on {wanted.env} ({wanted.universe})?`) then
		print("nothing was changed")
		return
	end

	local made = places.publish(send, root, places.download(send, root, version))
	print(`version {version} is online again, as version {made}`)

	local last: releases.Release? = nil
	for _, release in known do
		if not release.draft and (not last or releases.version_of(release.body, wanted.env) == current.number) then
			last = release
		end
	end

	if hub and last then
		local note = `Rolled back to version {version} of the place.`
		hub.edit(last.tag, `{last.body}\n\n{note}\n{releases.mark(made, wanted.env)}`)
	end

	discord.announce(wanted.discord, "rollback", function()
		return {
			game = places.name(send, wanted.universe),
			tag = `version {version}`,
			notes = `Back to version {version} of the game.`,
			version = tostring(made),
			play = `https://www.roblox.com/games/{root}`,
			github = if wanted.repository then `https://github.com/{wanted.repository}/releases` else "",
		}
	end)
end

local done, problem = pcall(run)
if not done then
	stdio.ewrite(`{problem}\n`)
	process.exit(1)
end
