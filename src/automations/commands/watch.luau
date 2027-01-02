--!strict
--- Looks at cloud.toml and the assets while `every dev` runs. Each save writes the modules
--- of the game. With `auto_sync`, it is also sent to Roblox.

local fs = require("@lune/fs")
local process = require("@lune/process")
local task = require("@lune/task")

local auto = require("../core/auto")
local client = require("../roblox/client")
local codegen = require("../core/codegen")
local files = require("../core/files")
local key = require("../core/key")
local lock = require("../core/lock")
local manifest = require("../core/manifest")
local project = require("../core/project")
local report = require("../core/report")
local sync = require("./sync")

--- A save is taken once nothing moved for this long, so a price is not sent half written.
local QUIET_SECONDS = 3
local SECONDS_BETWEEN_LOOKS = 30
local OPTIONS: sync.Options = { message = "saved cloud.toml", save = lock.save }

local function load(): manifest.Manifest
	local env = manifest.load(process.env.EVERY_ENV).auto_sync
	return manifest.load(env)
end

local function stamp(): string
	local seen = { fs.readFile(manifest.FILE) }
	local read, wanted = pcall(manifest.load)

	for _, root in if read then wanted.asset_paths else {} do
		for _, path in files.walk(root) do
			table.insert(seen, `{path} {tostring(fs.metadata(path).modifiedAt)}`)
		end
	end

	return table.concat(seen, "\n")
end

local function connect(wanted: manifest.Manifest): project.Project?
	local secret = key.read()
	if not wanted.auto_sync or wanted.universe == 0 or not secret then
		return nil
	end

	return project.new(wanted, lock.load(), client.new(secret))
end

local function say_late(self: project.Project)
	local count = project.changes(project.plan(self))
	if count > 0 then
		print(`cloud: {count} changes were made before, \`every sync\` sends them`)
	end
end

local function send(self: project.Project, before: manifest.Manifest)
	local edited = auto.edited(before, self.manifest)
	local planned, left = auto.narrow(project.plan(self), edited, project.published_configs(self))

	if project.changes(planned) > 0 then
		print(`cloud: sending to {self.manifest.env} ({self.manifest.universe})`)
		report.plan(planned)
		sync.apply(self, planned, OPTIONS)
		codegen.write(self.manifest, self.lock)
	end

	for _, why in left do
		print(`{report.paint("yellow", "cloud:")} {why}. \`every sync\` does it`)
	end
end

local function is_waiting(wanted: manifest.Manifest): boolean
	local env = lock.env(lock.load(), wanted.env)
	for _, entries in { env.passes, env.products } do
		for _, entry in entries do
			if entry.waiting then
				return true
			end
		end
	end

	return false
end

local function try(body: () -> ()): boolean
	local ok, problem = pcall(body)
	if not ok then
		local said = string.match(tostring(problem), "^(.-)\n+stack traceback") or tostring(problem)
		print(`{report.paint("red", "cloud:")} {said}`)
	end

	return ok
end

--- Never returns.
local function watch()
	local seen = stamp()
	local _, last = pcall(load)
	local sent: manifest.Manifest? = if type(last) == "table" then last :: any else nil
	local looked = os.clock()

	try(function()
		local self = if sent then connect(sent) else nil
		if self then
			print(`cloud: each save of {manifest.FILE} goes to {self.manifest.env} ({self.manifest.universe})`)
			say_late(self)
		end
	end)

	while true do
		task.wait(1)

		local read, now = pcall(stamp)
		if not read then
			continue
		end

		if now ~= seen then
			repeat
				seen = now
				task.wait(QUIET_SECONDS)
				read, now = pcall(stamp)
			until read and now == seen

			try(function()
				local wanted = load()
				codegen.write(wanted, lock.load())

				local self = connect(wanted)
				if self and sent and sent.env == wanted.env and sent.universe == wanted.universe then
					send(self, sent)
				end

				sent = wanted
			end)
		elseif os.clock() - looked > SECONDS_BETWEEN_LOOKS then
			looked = os.clock()

			try(function()
				local wanted = load()
				if not wanted.auto_sync or not is_waiting(wanted) then
					return
				end

				local self = connect(wanted)
				if self then
					sync.look(self, OPTIONS)
				end
			end)
		end
	end
end

return watch
