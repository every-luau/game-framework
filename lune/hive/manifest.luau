--!strict
--- Reads .hive.toml, reads and writes .hive.lock, and owns the retired-id pool.

local fs = require("@lune/fs")
local serde = require("@lune/serde")

local Types = require("./types")

type Manifest = Types.Manifest
type Lock = Types.Lock
type EnvironmentLock = Types.EnvironmentLock
type Retired = Types.Retired

local CONFIG = ".hive.toml"
local LOCK = ".hive.lock"
local PREFIX = "Deprecated"
local HEADER = table.concat(
	{
		"# Written by `lpm run hive sync`; do not edit it by hand.",
		"# Maps each declaration to the id Roblox gave it, per environment, and parks",
		"# retired ids so they can be handed out again instead of creating new ones.",
		"",
	},
	"\n"
)

local Manifest = {}

Manifest.config = CONFIG
Manifest.lock = LOCK

function Manifest.read(): Manifest
	if not fs.isFile(CONFIG) then
		error(`{CONFIG} not found; run this from the project root`, 0)
	end

	return serde.decode("toml", fs.readFile(CONFIG)) :: Manifest
end

function Manifest.readLock(): Lock
	if not fs.isFile(LOCK) then
		return { version = 1 }
	end

	return serde.decode("toml", fs.readFile(LOCK)) :: Lock
end

function Manifest.writeLock(lock: Lock)
	lock.version = 1
	fs.writeFile(LOCK, HEADER .. serde.encode("toml", lock, true))
end

function Manifest.declarations(manifest: Manifest, kind: Types.Kind): { [string]: any }
	local declared = if kind == "badges" then manifest.badges else manifest.gamePasses
	return declared or {}
end

--- Sorted everywhere, so generated output and rewritten locks never churn.
function Manifest.slugs(manifest: Manifest, kind: Types.Kind): { string }
	local slugs: { string } = {}
	for slug in Manifest.declarations(manifest, kind) do
		table.insert(slugs, slug)
	end
	table.sort(slugs)
	return slugs
end

function Manifest.badgesEnabled(manifest: Manifest): boolean
	local options = manifest.options
	return options == nil or options.badges ~= false
end

function Manifest.output(manifest: Manifest): string
	local options = manifest.options
	return (options and options.output) or "framework/shared/Products.luau"
end

--- Created lazily, so a fresh clone never needs a lock committed.
function Manifest.state(lock: Lock, environment: string): EnvironmentLock
	local existing = lock[environment] :: EnvironmentLock?

	if not existing then
		existing = { gamePasses = {}, badges = {}, retiredGamePasses = {}, retiredBadges = {} }
		lock[environment] = existing
	end

	local state = existing :: EnvironmentLock
	state.gamePasses = state.gamePasses or {}
	state.badges = state.badges or {}
	state.retiredGamePasses = state.retiredGamePasses or {}
	state.retiredBadges = state.retiredBadges or {}

	return state
end

function Manifest.ids(state: EnvironmentLock, kind: Types.Kind): { [string]: number }
	return if kind == "badges" then state.badges else state.gamePasses
end

function Manifest.retired(state: EnvironmentLock, kind: Types.Kind): { Retired }
	return if kind == "badges" then state.retiredBadges else state.retiredGamePasses
end

--- Names run Deprecated01, Deprecated02 ... Deprecated153: two digits minimum,
--- widening on its own, so the pool always sorts and reads in creation order.
function Manifest.nextRetiredName(state: EnvironmentLock, kind: Types.Kind): string
	local highest = 0

	for _, entry in Manifest.retired(state, kind) do
		local digits = string.match(entry.name, `^{PREFIX}(%d+)$`)
		local number = if digits then tonumber(digits) else nil

		if number and number > highest then
			highest = number
		end
	end

	return string.format(`{PREFIX}%02d`, highest + 1)
end

--- Hands back the oldest parked id, so ids are recycled in the order they were
--- retired rather than leaving a growing tail of dead products.
function Manifest.takeRetired(state: EnvironmentLock, kind: Types.Kind): Retired?
	local pool = Manifest.retired(state, kind)

	if #pool == 0 then
		return nil
	end

	local oldest, index = pool[1], 1

	for position, entry in pool do
		if entry.name < oldest.name then
			oldest, index = entry, position
		end
	end

	table.remove(pool, index)
	return oldest
end

function Manifest.park(state: EnvironmentLock, kind: Types.Kind, entry: Retired)
	table.insert(Manifest.retired(state, kind), entry)
end

return Manifest
