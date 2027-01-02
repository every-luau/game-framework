--!strict

local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")

export type Lock = { version: string?, commit: string }

local LOCK = "every.lock.json"

local project = { LOCK = LOCK }

local function is_game(folder: string): boolean
	return fs.isFile(`{folder}/default.rogen.json`)
		and fs.isFile(`{folder}/ember.toml`)
		and fs.isDir(`{folder}/src/bootstrap`)
end

function project.here(): string
	return (string.gsub(string.gsub(process.cwd, "\\", "/"), "/+$", ""))
end

--- The folder of the game around `from`, or nil.
function project.find(from: string?): string?
	local folder: string? = from or project.here()
	while folder and folder ~= "" do
		if is_game(folder) then
			return folder
		end

		folder = string.match(folder, "^(.+)/[^/]+$")
	end

	return nil
end

function project.need(): string
	return project.find() or error("this is not the folder of a game made with game-framework", 0)
end

function project.read_lock(root: string): Lock?
	local path = `{root}/{LOCK}`
	if not fs.isFile(path) then
		return nil
	end

	local ok, lock = pcall(function(): any
		return serde.decode("json", fs.readFile(path))
	end)
	if not ok or type(lock) ~= "table" or type(lock.commit) ~= "string" or not string.match(lock.commit, "^%x+$") then
		error(`{LOCK} is broken: take it back from git`, 0)
	end

	return lock
end

function project.write_lock(root: string, lock: Lock)
	fs.writeFile(`{root}/{LOCK}`, serde.encode("json", lock, true) .. "\n")
end

return project
