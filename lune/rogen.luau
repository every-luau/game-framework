--!strict
--- Builds the Rojo project with rogen, but with a single `Features` folder per
--- realm instead of rogen's hardcoded Server/Client/Shared wrappers.
---
---   lune run lune/rogen              build once
---   lune run lune/rogen --watch      rebuild on any change under features/
---   lune run lune/rogen --clean      delete the build artifacts, then build once
---
--- rogen 1.4.4 groups routed feature code under a folder named after the realm
--- (`getWrapperFolder` in its dist/route.js) and offers no way to rename it. So
--- rogen writes to a scratch file, this folds each wrapper into a sibling
--- `Features` node, and only the folded tree is ever written to
--- default.project.json - the Server/Client name never lands on disk, so
--- `larvae process` / `rojo serve` never see it either.
---
--- base.project.json declares an empty Features folder in ServerScriptService
--- and StarterPlayerScripts so it shows before a realm has any features.
---
--- Like every other script under lune/, this is run straight by lune and is
--- never processed by larvae, so it is plain Luau: no `const`, no dialect.

local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")
local task = require("@lune/task")

local PROJECT = "default.project.json"
local SCRATCH = ".rogen-build.json"

-- What rogen reads: its own config, the base tree, and the feature source.
local WATCHED_FILES = { ".rogen.json", "base.project.json" }
local WATCHED_DIRS = { "features" }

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

--- Run rogen into the scratch file, fold the wrappers, write default.project.json.
local function buildAndFold()
	run("rogen", { "build", "-o", SCRATCH })

	local project = serde.decode("json", fs.readFile(SCRATCH))
	fs.removeFile(SCRATCH)

	local tree = project.tree

	for _, entry in WRAPPERS do
		local container = descend(tree, entry.container)

		if container then
			merge(container, entry.wrapper)
		end
	end

	fs.writeFile(PROJECT, serde.encode("json", project, true))
end

--- A cheap string that changes whenever a watched file or feature source does.
local function fingerprint(): string
	local parts = {}

	local function stamp(path: string)
		local meta = fs.metadata(path)

		if meta.exists then
			local modified = meta.modifiedAt
			local millis = if modified then modified.unixTimestampMillis else 0
			table.insert(parts, `{path}:{millis}`)
		end
	end

	local function walk(dir: string)
		if not fs.metadata(dir).exists then
			return
		end

		for _, name in fs.readDir(dir) do
			local child = `{dir}/{name}`

			if fs.metadata(child).kind == "dir" then
				walk(child)
			else
				stamp(child)
			end
		end
	end

	for _, file in WATCHED_FILES do
		stamp(file)
	end

	for _, dir in WATCHED_DIRS do
		walk(dir)
	end

	return table.concat(parts, "\n")
end

--- larvae never prunes its output dir, so a feature deleted from features/
--- lingers in dist/features/ (and thus in the served tree). Drop the mirror
--- after a rebuild; `larvae process --watch` repopulates it from features/.
local function pruneDistFeatures()
	if fs.metadata("dist/features").exists then
		fs.removeDir("dist/features")
	end
end

if table.find(process.args, "--clean") then
	for _, path in { "dist", ".larvae", SCRATCH, "sourcemap.json", "game.rbxl", PROJECT } do
		local meta = fs.metadata(path)

		if meta.exists then
			if meta.kind == "dir" then
				fs.removeDir(path)
			else
				fs.removeFile(path)
			end
		end
	end

	print("rogen: cleaned build artifacts")
end

if table.find(process.args, "--watch") then
	print("rogen: watching features/ (Server/Client folded into Features)")

	local last = ""

	while true do
		local current = fingerprint()

		if current ~= last then
			last = current

			local ok, err = pcall(buildAndFold)

			if ok then
				pcall(pruneDistFeatures)
			else
				print(`rogen: build failed: {err}`)
			end
		end

		task.wait(0.4)
	end
else
	buildAndFold()
end
