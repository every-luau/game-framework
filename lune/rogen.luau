--!strict
--- Runs `rogen build`, then renames rogen's realm wrapper folders to a single
--- `Features` folder.
---
---   lune run lune/rogen              build once, then merge
---   lune run lune/rogen --watch      keep merging whatever rogen writes
---
--- rogen groups routed feature code under a folder named after the realm -
--- `Server` in ServerScriptService, `Client` in StarterPlayerScripts, `Shared`
--- in ReplicatedStorage - and 1.4.4 has no option to rename it. We want one
--- `Features` folder per realm instead, so this merges each wrapper into a
--- sibling `Features` node (base.project.json declares the empty ones so the
--- folder shows even before a realm has any features).
---
--- The --watch mode runs beside `rogen watch` in `lpm serve`: rogen rewrites
--- default.project.json on every source change, and this folds the wrapper back
--- out again each time.
---
--- Like every other script under lune/, this is run straight by lune and is
--- never processed by larvae, so it is plain Luau: no `const`, no dialect.

local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")
local task = require("@lune/task")

local PROJECT = "default.project.json"

-- realm container path in the tree -> the wrapper folder rogen puts there
local WRAPPERS: { { container: { string }, wrapper: string } } = {
	{ container = { "ReplicatedStorage" }, wrapper = "Shared" },
	{ container = { "ServerScriptService" }, wrapper = "Server" },
	{ container = { "StarterPlayer", "StarterPlayerScripts" }, wrapper = "Client" },
}

local function run(program: string, args: { string })
	local result = process.exec(program, args, { stdio = "forward" })

	if not result.ok then
		process.exit(result.code)
	end
end

--- Follow a list of keys into `tree`, returning the node or nil.
local function descend(tree: { [string]: any }, path: { string }): { [string]: any }?
	local node = tree

	for _, key in path do
		node = node[key]

		if type(node) ~= "table" then
			return nil
		end
	end

	return node
end

--- Fold `wrapper` into `container.Features`, then drop `wrapper`.
local function merge(container: { [string]: any }, wrapperName: string)
	local wrapper = container[wrapperName]

	if type(wrapper) ~= "table" then
		return
	end

	local features = container.Features

	if type(features) ~= "table" then
		features = {}
		container.Features = features
	end

	if wrapper["$path"] ~= nil then
		-- rogen collapsed the whole realm to a single directory mount.
		features["$path"] = wrapper["$path"]
		features["$ignoreUnknownInstances"] = wrapper["$ignoreUnknownInstances"]
		features["$className"] = nil
	else
		for key, value in wrapper do
			if string.sub(key, 1, 1) ~= "$" then
				features[key] = value
			end
		end
	end

	container[wrapperName] = nil
end

--- Rewrite PROJECT with every realm wrapper folded into Features. Returns true
--- when it actually changed the file.
local function foldWrappers(): boolean
	local meta = fs.metadata(PROJECT)

	if not meta.exists then
		return false
	end

	local project = serde.decode("json", fs.readFile(PROJECT))
	local tree = project.tree
	local touched = false

	for _, entry in WRAPPERS do
		local container = descend(tree, entry.container)

		if container and type(container[entry.wrapper]) == "table" then
			merge(container, entry.wrapper)
			touched = true
		end
	end

	if touched then
		fs.writeFile(PROJECT, serde.encode("json", project, true))
	end

	return touched
end

local function modifiedMillis(): number?
	local meta = fs.metadata(PROJECT)
	local stamp = if meta.exists then meta.modifiedAt else nil

	return if stamp then stamp.unixTimestampMillis else nil
end

if table.find(process.args, "--watch") then
	print(`rogen: watching {PROJECT}, folding realm wrappers into Features`)

	local lastSeen: number? = nil

	while true do
		local stamp = modifiedMillis()

		if stamp and stamp ~= lastSeen then
			local ok, rewrote = pcall(foldWrappers)

			-- our own write bumps the mtime; record it so we do not re-trigger
			lastSeen = modifiedMillis() or stamp

			if ok and rewrote then
				print("rogen: merged realm wrappers into Features")
			end
		end

		task.wait(0.3)
	end
else
	run("rogen", { "build", table.unpack(process.args) })

	if foldWrappers() then
		print("rogen: merged realm wrappers into Features")
	end
end
