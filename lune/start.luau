--!strict
--- Opens this experience wherever you need it.
---
---   embr run studio      edit the start place in Roblox Studio
---   embr run game        launch the experience in the Roblox client
---   embr run dashboard   open the experience on create.roblox.com
---
--- The ids come from [place] in lest.toml.
---
--- Like every other script under lune/, this one is run straight by lune and is
--- never processed by larvae, so it is plain Luau: no `const`, no dialect.

local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")
local stdio = require("@lune/stdio")

local USAGE = "usage: start <studio|game|dashboard>"

type Place = { universe_id: number?, place_id: number? }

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

	local place = ((serde.decode("toml", fs.readFile("lest.toml")) :: any).place or {}) :: Place
	local universeId, placeId = place.universe_id, place.place_id

	if not universeId or not placeId then
		error("set universe_id and place_id under [place] in lest.toml first", 0)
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
