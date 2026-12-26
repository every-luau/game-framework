--!strict
--- Opens this experience wherever you need it.
---
---   embr run studio      edit the start place in Roblox Studio
---   embr run game        launch the experience in the Roblox client
---   embr run dashboard   open the experience on create.roblox.com
---
---   embr run studio arena        another place, from `places` in cloud.toml
---   embr run studio --env test   the test game
---
--- The Universe ID comes from cloud.toml.
---
--- Like every other script under lune/, this one is run straight by lune and is
--- never processed by larvae, so it is plain Luau: no `const`, no dialect.

local process = require("@lune/process")
local stdio = require("@lune/stdio")

local manifest = require("../src/automations/core/manifest")
local public = require("../src/automations/roblox/public")

local USAGE = "usage: embr run <studio|game|dashboard> [place] [--env name]"

--- Hands the URL to the OS so the registered handler takes it: Studio for
--- roblox-studio:, the Roblox client for roblox:, the browser for https:.
local function open(url: string)
	local program, params = "xdg-open", { url }

	if process.os == "windows" then
		program, params = "rundll32", { "url.dll,FileProtocolHandler", url }
	elseif process.os == "macos" then
		program = "open"
	end

	if not process.exec(program, params, { stdio = "none" }).ok then
		error(`could not open {url}`, 0)
	end
end

local function dispatch()
	local target = process.args[1]
	if target ~= "studio" and target ~= "game" and target ~= "dashboard" then
		error(USAGE, 0)
	end

	local env: string? = nil
	local place: string? = nil
	local index = 2

	while index <= #process.args do
		local argument = process.args[index]
		if argument == "--env" then
			index += 1
			env = process.args[index] or error(USAGE, 0)
		elseif argument ~= "--" then
			place = argument
		end

		index += 1
	end

	local wanted = manifest.load(env)
	local universeId = wanted.universe

	if universeId == 0 then
		error(`set the universe of {wanted.env} in cloud.toml first, or run embr run setup`, 0)
	end

	local placeId = if place then wanted.places[place] else nil
	if place and not placeId then
		error(`cloud.toml has no place called {place}`, 0)
	elseif not placeId and target ~= "dashboard" then
		local found = public.game(universeId)
		placeId = if found then found.root else error(`Roblox has no game with the Universe ID {universeId}`, 0)
	end

	if target == "studio" then
		open(`roblox-studio:1+launchmode:edit+task:EditPlace+placeId:{placeId}+universeId:{universeId}`)
	elseif target == "game" then
		open(`roblox://placeId={placeId}`)
	else
		open(`https://create.roblox.com/dashboard/creations/experiences/{universeId}/overview`)
	end

	print(`opening {target}`)
end

local ok, failure = pcall(dispatch)

if not ok then
	stdio.ewrite(tostring(failure) .. "\n")
	process.exit(1)
end
