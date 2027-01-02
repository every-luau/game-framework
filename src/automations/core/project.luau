--!strict
--- The project next to Roblox: what cloud.toml wants, what cloud.lock.json knows,
--- and the steps between the two.

local fs = require("@lune/fs")

local assets = require("../roblox/assets")
local badges = require("../roblox/badges")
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
	badges: { plan.Step },
	assets: { plan.Step },
	configs: { configs.Change }?,
	draft: { configs.Change }?,
	values: configs.Values?,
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

local function wanted_badges(wanted: { [string]: manifest.Badge }): { plan.WantedBadge }
	local found = {}

	for _, key in files.sorted_keys(wanted) do
		local badge = wanted[key]
		table.insert(found, {
			key = key,
			badge = badge,
			icon = if badge.icon then hash_file(badge.icon) else nil,
			hash = lock.hash({ name = badge.name, description = badge.description, enabled = badge.enabled }),
		})
	end

	return found
end

local function plan_badges(self: Project): { plan.Step }
	local send, universe = self.send, self.manifest.universe
	local wanted, known = wanted_badges(self.manifest.badges), self.env.badges

	if not send or (#wanted == 0 and next(known) == nil) then
		return plan.badges(wanted, known, nil, self.manifest.use_robux)
	end

	local online = { remotes = badges.list(send, universe), free = badges.free(send, universe), price = 0 }
	if self.manifest.use_robux and online.free < #wanted then
		online.price = badges.price(send)
	end

	return plan.badges(wanted, known, online, self.manifest.use_robux)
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

--- A `live` config keeps the value it has on Roblox.
function project.values(self: Project, published: configs.Values): configs.Values
	local values: configs.Values = {}
	for key, config in self.manifest.configs do
		local current = if config.live then published[key] else nil
		values[key] = if current ~= nil then current else config.value
	end

	return values
end

--- The configs that Roblox has now.
function project.published_configs(self: Project): configs.Values
	return if self.send then configs.read(self.send, self.manifest.universe).published else {}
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

--[=[
	@within project
	@function release
	@param self Project
	@param released { string } -- names of places

	Goes on as if these places were just published: what waited for them does not wait
	any more, and what waits for other places still does.
]=]
function project.release(self: Project, released: { string })
	for _, items in { self.manifest.passes, self.manifest.products } do
		for _, item in items do
			local rest = {}
			for _, name in item.after_publish or {} do
				if not table.find(released, name) then
					table.insert(rest, name)
				end
			end

			item.after_publish = if #rest > 0 then rest else nil
		end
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
		badges = plan_badges(self),
		assets = plan.assets(wanted_assets(self.manifest.asset_paths), self.lock.assets, assets.can_update),
	}

	if send then
		local state = configs.read(send, universe)
		result.configs = configs.diff(state.published, project.values(self, state.published))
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
		+ plan.changes(planned.badges)
		+ plan.changes(planned.assets)
		+ #(planned.configs or {})
end

return project
