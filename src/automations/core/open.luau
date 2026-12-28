--!strict

local process = require("@lune/process")

--[=[
	@class open

	Hands a URL to the computer, which picks the app: Studio for `roblox-studio:`, the Roblox
	client for `roblox:`, the browser for `https:`.
]=]
return function(url: string)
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
