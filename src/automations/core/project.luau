--!strict
--- The project next to Roblox: what cloud.toml wants, what cloud.lock.json knows,
--- and the steps between the two.

local fs = require("@lune/fs")

local assets = require("../roblox/assets")
local client = require("../roblox/client")
local commerce = require("../roblox/commerce")
local configs = require("../roblox/configs")
local files = require("./files")
local lock = require("./lock")
local manifest = require("./manifest")
local places = require("../roblox/places")
local plan = require("./plan")

export type Project = {
	manifest: manifest.Manifest,
	lock: lock.Lock,
	env: lock.Env,
	send: client.Client?,
}

export type Plan = {
	passes: { plan.Step },
	products: { plan.Step },
	assets: { plan.Step },
	configs: { configs.Change }?,
	draft: { configs.Change }?,
}

local project = {}

--- Without `send`, nothing is asked to Roblox.
function project.new(wanted: manifest.Manifest, known: lock.Lock, send: client.Client?): Project
	return { manifest = wanted, lock = known, env = lock.env(known, wanted.env), send = send }
end

local function hash_file(path: string): string
	return lock.hash(fs.readFile(path))
end

local function wanted_items(items: { [string]: manifest.Item }): { plan.WantedItem }
	local wanted = {}

	for _, key in files.sorted_keys(items) do
		local item = items[key]
		local icon = if item.icon then hash_file(item.icon) else nil

		table.insert(wanted, {
			key = key,
			item = item,
			icon = icon,
			hash = lock.hash({
				name = item.name,
				description = item.description,
				price = item.price or 0,
				managed_pricing = item.managed_pricing,
				icon = icon or "",
			}),
		})
	end

	return wanted
end

local function wanted_assets(paths: { string }): { plan.Wanted }
	local wanted = {}

	for _, root in paths do
		for _, path in files.walk(root) do
			local kind = assets.kind_of(path)
			if kind then
				table.insert(wanted, { key = path, kind = kind, hash = hash_file(path) })
			end
		end
	end

	return wanted
end

function project.values(self: Project): configs.Values
	local values: configs.Values = {}
	for key, config in self.manifest.configs do
		values[key] = config.value
	end

	return values
end

function project.published(self: Project, send: client.Client): plan.Published
	local ids: { [string]: number } = table.clone(self.manifest.places)
	local versions: { [string]: number } = {}

	return function(name: string): (number, number)
		local id = ids[name] or places.root(send, self.manifest.universe)
		ids[name] = id

		local version = versions[name] or places.published_version(send, id)
		versions[name] = version

		return id, version
	end
end

function project.plan(self: Project, now: boolean?): Plan
	local send, universe = self.send, self.manifest.universe
	local published = if send then project.published(self, send) else nil

	local function items(kind: commerce.Kind): { plan.Step }
		local wanted = wanted_items((self.manifest :: any)[kind])
		local known = (self.env :: any)[kind] :: lock.Entries
		local quiet = #wanted == 0 and next(known) == nil

		local remotes = if send and not quiet then commerce.list(send, universe, kind) else nil

		return plan.items(wanted, known, remotes, published, now)
	end

	local result: Plan = {
		passes = items("passes"),
		products = items("products"),
		assets = plan.assets(wanted_assets(self.manifest.asset_paths), self.lock.assets, assets.can_update),
	}

	if send then
		local state = configs.read(send, universe)
		result.configs = configs.diff(state.published, project.values(self))
		result.draft = if state.draft then configs.diff(state.published, state.draft) else nil
	end

	return result
end

function project.waits(planned: Plan): boolean
	for _, steps in { planned.passes, planned.products } do
		for _, step in steps do
			if step.places then
				return true
			end
		end
	end

	return false
end

function project.changes(planned: Plan): number
	return plan.changes(planned.passes)
		+ plan.changes(planned.products)
		+ plan.changes(planned.assets)
		+ #(planned.configs or {})
end

return project
