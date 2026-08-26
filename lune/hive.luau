--!strict
--- What this experience sells and awards: game passes and badges.
---
---   lpm run hive status <env>     print what sync would change, offline
---   lpm run hive sync <env>       make Roblox match .hive.toml
---   lpm run hive pull <env>       adopt what the universe already holds
---   lpm run hive generate         write the Luau constants module
---
--- sync and pull need an Open Cloud key; see lune/common/env.luau for the
--- scopes. Unlike `lpm run game`, a sync here can spend Robux and retire a
--- product for good, so `status` exists to be read first.

local process = require("@lune/process")
local stdio = require("@lune/stdio")

local Codegen = require("./hive/codegen")
local Env = require("./common/env")
local Game = require("./common/game")
local Http = require("./common/http")
local Manifest = require("./hive/manifest")
local Rogen = require("./hive/rogen")
local Sync = require("./hive/sync")
local Types = require("./hive/types")

local USAGE = "usage: hive <status|sync|pull|generate> [environment]"

--- Write, format, then let rogen refresh the tree if the file landed under its
--- source. Formatting here keeps `larvae fmt --check` green in CI right after a
--- sync, instead of failing on a file nobody edited by hand.
local function writeModule(manifest: Types.Manifest, lock: Types.Lock, game: Game.Config)
	local output = Manifest.output(manifest)

	Codegen.write(manifest, lock, game)

	local formatted = process.exec("larvae", { "fmt", output }, { stdio = "none" })
	if not formatted.ok then
		print(`warning: could not format {output}; run \`lpm fmt\` yourself`)
	end

	print(`wrote {output}`)
	Rogen.rebuild(output)
end

local function generate()
	writeModule(Manifest.read(), Manifest.readLock(), Game.read())
end

--- Offline on purpose: the plan comes from the manifest and the lock, so
--- reviewing a run that retires something never needs a key.
local function status(name: string)
	local manifest = Manifest.read()
	local lock = Manifest.readLock()
	local universeId = Game.universeId(Game.read(), name)
	local total = 0

	print(`{name} (universe {universeId})`)

	for _, resource in Sync.resources(manifest) do
		for _, plan in Sync.plan(manifest, lock, name, resource) do
			local id = if plan.id then ` ({plan.id})` else ""
			print(`  {plan.action} {resource.label} {plan.slug}{id}`)
			total += 1
		end
	end

	if total == 0 then
		print("  nothing to do")
	end

	if not Manifest.badgesEnabled(manifest) then
		print("  badges are off; enable them under [options] in .hive.toml")
	end
end

local function sync(name: string)
	local manifest = Manifest.read()
	local lock = Manifest.readLock()
	local game = Game.read()
	local http = Http.new(Env.apiKey())

	for _, resource in Sync.resources(manifest) do
		Sync.apply(http, manifest, lock, name, resource, Sync.plan(manifest, lock, name, resource))
	end

	-- Written before codegen so a failure there still leaves the ids recorded.
	Manifest.writeLock(lock)
	writeModule(manifest, lock, game)
end

local function pull(name: string)
	local manifest = Manifest.read()
	local lock = Manifest.readLock()
	local http = Http.new(Env.apiKey())
	local adopted = 0

	for _, resource in Sync.resources(manifest) do
		adopted += Sync.pull(http, manifest, lock, name, resource)
	end

	Manifest.writeLock(lock)
	print(`adopted {adopted} product(s) into {Manifest.lock}`)
end

local function dispatch()
	local command = process.args[1]

	if command == "generate" then
		generate()
		return
	end

	if command ~= "status" and command ~= "sync" and command ~= "pull" then
		error(USAGE, 0)
	end

	local name = Game.resolveName(Game.read(), process.args[2])

	if command == "status" then
		status(name)
	elseif command == "sync" then
		sync(name)
	else
		pull(name)
	end
end

local ok, failure = pcall(dispatch)

if not ok then
	stdio.ewrite(tostring(failure) .. "\n")
	process.exit(1)
end
