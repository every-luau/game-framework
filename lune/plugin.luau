--!strict
--- Puts every-plugin in Studio, from ember.
---
---   every plugin
---
--- embr installs command line tools only, so this takes the file itself. A new version
--- needs its number and its SHA-256 here, both are on its page of ember.
---
--- Like every other script under lune/, this one is run straight by lune and is
--- never processed by larvae, so it is plain Luau: no `const`, no dialect.

local fs = require("@lune/fs")
local net = require("@lune/net")
local process = require("@lune/process")
local serde = require("@lune/serde")

local VERSION = "0.1.1"
local SHA256 = "7070e1e3ed0fb25b79924ab5c7aef6313fda9f5ba3baa5998e8ce8d4706453ed"
local FILE = "every-plugin.rbxm"
local URL = `https://api.emberpm.dev/v1/tools/every/every-plugin/versions/{VERSION}/assets/{FILE}`

local function plugins_folder(): string?
	local env = process.env
	if process.os == "windows" and env.LOCALAPPDATA then
		return `{env.LOCALAPPDATA}/Roblox/Plugins`
	elseif process.os == "macos" and env.HOME then
		return `{env.HOME}/Documents/Roblox/Plugins`
	end

	return nil
end

local function is_right(content: string): boolean
	return serde.hash("sha256", content) == SHA256
end

local function run()
	local folder = plugins_folder()
	if process.env.CI or not folder then
		return
	end

	local path = `{folder}/{FILE}`
	if fs.isFile(path) and is_right(fs.readFile(path)) then
		print(`every-plugin {VERSION} is in Studio`)
		return
	end

	local response = net.request(URL)
	if not response.ok then
		error(`every-plugin could not be downloaded: {response.statusCode} {response.statusMessage}`, 0)
	elseif not is_right(response.body) then
		error("every-plugin is not the file this project expects, so it was not installed", 0)
	end

	if not fs.isDir(folder) then
		fs.writeDir(folder)
	end

	fs.writeFile(path, response.body)
	print(`every-plugin {VERSION} is in Studio now. Restart Studio if it was open`)
end

run()
