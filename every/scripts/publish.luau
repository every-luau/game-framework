--!strict
--- Publishes the programs of `dist/` on ember, with the version of `tool.toml`.
---
---   embr run publish

local fs = require("@lune/fs")
local process = require("@lune/process")

local VERSION = '\nversion = "([^"]+)"'

local published = string.match(fs.readFile("tool.toml"), VERSION)
local built = string.match(fs.readFile("src/commands/version.luau"), 'local CLI = "([^"]+)"')
if not published or published ~= built then
	error(`tool.toml says {published} and src/commands/version.luau says {built}`, 0)
end

local files = {}
for _, name in fs.readDir("dist") do
	if string.match(name, "^every%-") then
		table.insert(files, `dist/{name}`)
	end
end

local result = process.exec("embr", { "tool", "publish", table.unpack(files) }, { stdio = "forward" })
process.exit(result.code)
