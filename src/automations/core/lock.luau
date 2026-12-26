--!strict
--- cloud.lock.json: what the last syncs put on Roblox. Commit it: it holds the
--- ids, and it is how an unchanged file is not uploaded twice.
---
--- Passes and products belong to a universe, so each environment has its own.
--- Assets belong to their creator, so every environment shares them.

local fs = require("@lune/fs")
local serde = require("@lune/serde")

local files = require("./files")

--- `waiting` is a change held until its places are published: `places` has the
--- version each of them had, by Place ID.
export type Waiting = { hash: string, places: { [string]: number } }

--- `kind` is the type of an asset, and `icon` the hash of the icon of an item.
export type Entry = { id: number, hash: string, kind: string?, icon: string?, waiting: Waiting? }
export type Entries = { [string]: Entry }

export type Env = { passes: Entries, products: Entries, badges: Entries }
export type Lock = { assets: Entries, envs: { [string]: Env } }

local FILE = "cloud.lock.json"

local lock = { FILE = FILE }

function lock.parse(text: string): Lock
	local ok, raw = pcall(serde.decode, "json" :: any, text)
	if not ok or type(raw) ~= "table" then
		error(`{FILE} is not valid JSON, take it back from git`, 0)
	end

	return { assets = raw.assets or {}, envs = raw.envs or {} }
end

function lock.load(): Lock
	return if fs.isFile(FILE) then lock.parse(fs.readFile(FILE)) else { assets = {}, envs = {} }
end

function lock.env(self: Lock, name: string): Env
	local env = self.envs[name] or ({} :: any)
	env.passes = env.passes or {}
	env.products = env.products or {}
	env.badges = env.badges or {}

	self.envs[name] = env
	return env
end

--- JSON with its keys sorted, so a sync only changes the lines it has to.
local function render(value: any, indent: string): string
	if type(value) ~= "table" then
		return serde.encode("json", value)
	elseif next(value) == nil then
		return "{}"
	end

	local inner = `{indent}  `
	local lines = {}

	for _, key in files.sorted_keys(value) do
		table.insert(lines, `{inner}{serde.encode("json", key)}: {render(value[key], inner)}`)
	end

	return `\{\n{table.concat(lines, ",\n")}\n{indent}}`
end

function lock.render(self: Lock): string
	return `{render(self, "")}\n`
end

function lock.save(self: Lock)
	fs.writeFile(FILE, lock.render(self))
end

function lock.hash(content: any): string
	return serde.hash("sha256", if type(content) == "string" then content else render(content, ""))
end

return lock
