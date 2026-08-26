--!strict
--- Keeps the Rojo tree honest when generated code lands inside rogen's source.
---
--- rogen maps src/ into default.project.json, so a module written there is
--- invisible to Rojo until the tree is rebuilt. A module written anywhere else
--- (the default, framework/shared) is mounted by base.project.json and needs
--- nothing.

local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")

local CONFIG = ".rogen.json"

local Rogen = {}

local function sources(): { string }
	if not fs.isFile(CONFIG) then
		return {}
	end

	local config = serde.decode("json", fs.readFile(CONFIG)) :: { source: (string | { string })? }
	local source = config.source

	if type(source) == "string" then
		return { source }
	elseif type(source) == "table" then
		return source
	end

	return {}
end

local function normalize(path: string): string
	return (string.gsub(path, "\\", "/"))
end

function Rogen.covers(path: string): boolean
	local target = normalize(path)

	for _, source in sources() do
		local prefix = normalize(source)

		if string.sub(prefix, -1) ~= "/" then
			prefix ..= "/"
		end

		if string.sub(target, 1, #prefix) == prefix then
			return true
		end
	end

	return false
end

--- No-op unless the path is routed by rogen, so the common case costs nothing.
function Rogen.rebuild(path: string)
	if not Rogen.covers(path) then
		return
	end

	print(`{path} is under a rogen source; rebuilding the project tree`)
	local result = process.exec("rogen", { "build" }, { stdio = "forward" })

	if not result.ok then
		error("rogen build failed", 0)
	end
end

return Rogen
