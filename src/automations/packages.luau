--!strict
--- The packages and tools of the project, from packages.toml.
---
---   embr run packages                    syncs both files, then installs
---   embr run packages add scope/name     adds one, `wally:scope/name` for another index
---   embr run packages remove badge       removes one
---   embr run packages check              fails when the two files differ
---
--- embr only reads ember.toml, so this writes it. It works the other way too: what
--- `embr add`, `embr remove` or `embr update` change comes back to packages.toml.
---
--- The every-luau libraries are installed already, and only ember.toml lists them.
---
--- `embr serve` runs `watch`, which does it at each save. `embr install` runs `hook`.

local fs = require("@lune/fs")
local process = require("@lune/process")
local stdio = require("@lune/stdio")
local task = require("@lune/task")

local packages = require("./core/packages")

local PACKAGES = "packages.toml"
local MANIFEST = "ember.toml"
local STATE = ".packages.sync"

local function show(change: packages.Change)
	local file = if change.side == "ember" then MANIFEST else PACKAGES
	local name = string.gsub(change.key, "^%a+ ", "")

	if not change.after then
		print(`{stdio.color("red")}-{stdio.color("reset")} {file}: {name}`)
	else
		local mark = if change.before then `{stdio.color("yellow")}~` else `{stdio.color("green")}+`
		print(`{mark}{stdio.color("reset")} {file}: {name} {change.after.value}`)
	end
end

local function compare(): ({ packages.Change }, string, string)
	local here, there = fs.readFile(PACKAGES), fs.readFile(MANIFEST)
	local wanted = packages.read(PACKAGES, here)
	local installed, own = packages.read_manifest(MANIFEST, there)

	for _, index in packages.unknown_indices(MANIFEST, there, wanted) do
		error(`{PACKAGES}: no index is called [{index}]. Add it under [indices] in {MANIFEST}`, 0)
	end

	for _, key in own do
		if wanted[key] then
			error(`{key} has options only {MANIFEST} can hold: remove it from {PACKAGES}`, 0)
		end
	end

	local before = if fs.isFile(STATE) then packages.decode(fs.readFile(STATE)) else {}
	return packages.compare(before, wanted, installed), here, there
end

local function write(path: string, old: string, new: string)
	if old ~= new then
		fs.writeFile(path, new)
	end
end

--- Whether ember.toml changed, so whether there is something to install.
local function sync(): boolean
	local changes, here, there = compare()
	local to_packages, to_manifest = {}, {}

	for _, change in changes do
		table.insert(if change.side == "ember" then to_manifest else to_packages, change)
	end

	local new_here = packages.write(PACKAGES, here, to_packages)
	local new_there = packages.write_manifest(MANIFEST, there, to_manifest)
	local settled = packages.read(PACKAGES, new_here)

	write(PACKAGES, here, new_here)
	write(MANIFEST, there, new_there)
	write(STATE, if fs.isFile(STATE) then fs.readFile(STATE) else "", packages.encode(settled))

	for _, change in changes do
		show(change)
	end

	return #to_manifest > 0
end

local function embr(...: string)
	if not process.exec("embr", { ... }, { stdio = "forward" }).ok then
		error(`embr {table.concat({ ... }, " ")} failed`, 0)
	end
end

--- The lock says it all when nothing changed. Without it embr asks the registry about
--- every package again, which takes a minute.
local function install(changed: boolean)
	if not changed then
		local locked = process.exec("embr", { "install", "--locked" })

		if locked.ok then
			print(locked.stdout)
			return
		end
	end

	print("installing, a minute or two when packages changed")
	embr("install")
end

local function read_both(): string
	return `{fs.readFile(PACKAGES)}\0{fs.readFile(MANIFEST)}`
end

local function watch()
	local seen = ""

	while true do
		local read, now = pcall(read_both)

		if read and now ~= seen then
			seen = now
			local done, problem = pcall(function()
				if sync() then
					install(true)
				end
			end)

			if done then
				seen = read_both()
			else
				print(`packages: {problem}`)
			end
		end

		task.wait(1)
	end
end

local function run()
	local arguments = {}
	for _, argument in process.args do
		if argument ~= "--" then
			table.insert(arguments, argument)
		end
	end

	local command, name = arguments[1], arguments[2]

	if not command then
		install(sync())
	elseif command == "hook" then
		if sync() then
			install(true)
		end
	elseif command == "watch" then
		watch()
	elseif command == "check" then
		local changes = compare()
		for _, change in changes do
			show(change)
		end

		if #changes > 0 then
			error("packages.toml and ember.toml differ: run `embr run packages`", 0)
		end
		print("packages.toml and ember.toml hold the same")
	elseif command == "add" and name then
		sync()

		local index, package = string.match(name, "^([%w_%-]+):(.+)$")
		local full = package or name
		local short = string.match(full, "/([^@]+)") or error(`{name} has to be written scope/name`, 0)
		local alias = arguments[3] or string.gsub(string.lower(short), "%-", "_")

		embr("add", full, "--index", index or "ember", "--alias", alias)
		sync()
		install(true)
	elseif command == "remove" and name then
		sync()
		embr("remove", name)
		sync()
		install(true)
	else
		error("usage: embr run packages [add <scope/name> [alias] | remove <alias> | check]", 0)
	end
end

local done, problem = pcall(run)
if not done then
	stdio.ewrite(`{problem}\n`)
	process.exit(1)
end
