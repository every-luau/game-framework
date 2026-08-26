--!strict
--- Opens this experience wherever you need it.
---
---   lpm start studio [env]      edit the start place in Roblox Studio
---   lpm start game [env]        launch the experience in the Roblox client
---   lpm start dashboard [env]   open the experience on create.roblox.com
---
--- Ids come from .game.toml, and the environment defaults to `default` there,
--- so `lpm start studio` opens test and you have to be explicit to touch live.

local process = require("@lune/process")
local stdio = require("@lune/stdio")

local Game = require("./common/game")

local USAGE = "usage: start <studio|game|dashboard> [environment]"

--- Hands the URL to the OS so the registered handler takes it: Studio for
--- roblox-studio:, the Roblox client for roblox:, the browser for https:.
local function open(url: string)
	local platform = process.os
	local program: string
	local params: { string }

	if platform == "windows" then
		-- The empty string is `start`'s title argument; without it a quoted URL
		-- is read as the window title and nothing opens.
		program, params = "cmd", { "/c", "start", "", url }
	elseif platform == "macos" then
		program, params = "open", { url }
	else
		program, params = "xdg-open", { url }
	end

	local result = process.exec(program, params, { stdio = "none" })

	if not result.ok then
		error(`could not open {url}`, 0)
	end
end

local function dispatch()
	local target = process.args[1]

	if target ~= "studio" and target ~= "game" and target ~= "dashboard" then
		error(USAGE, 0)
	end

	local config = Game.read()
	local name = Game.resolveName(config, process.args[2])
	local universeId = Game.universeId(config, name)

	if target == "studio" then
		local placeId = Game.startPlaceId(config, name)
		open(`roblox-studio:1+launchmode:edit+task:EditPlace+placeId:{placeId}+universeId:{universeId}`)
		print(`opening {name} in Studio (place {placeId})`)
	elseif target == "game" then
		local placeId = Game.startPlaceId(config, name)
		open(`roblox://placeId={placeId}`)
		print(`launching {name} (place {placeId})`)
	else
		open(`https://create.roblox.com/dashboard/creations/experiences/{universeId}/overview`)
		print(`opening the {name} dashboard (universe {universeId})`)
	end
end

local ok, failure = pcall(dispatch)

if not ok then
	stdio.ewrite(tostring(failure) .. "\n")
	process.exit(1)
end
