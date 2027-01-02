--!strict
--- Does what the plan says. The lock is saved after each step, so a sync that
--- stops halfway goes on from there the next time.

local assets = require("../roblox/assets")
local badges = require("../roblox/badges")
local client = require("../roblox/client")
local commerce = require("../roblox/commerce")
local configs = require("../roblox/configs")
local lock = require("../core/lock")
local manifest = require("../core/manifest")
local plan = require("../core/plan")
local project = require("../core/project")

export type Options = {
	message: string?,
	draft: boolean?,
	gradual: boolean?,
	archive: boolean?,
	save: (lock.Lock) -> (),
}

local sync = {}

local function sync_items(self: project.Project, send: client.Client, kind: commerce.Kind, steps: { plan.Step }, options: Options)
	local universe, known = self.manifest.universe, (self.env :: any)[kind] :: lock.Entries

	for _, step in steps do
		local entry = known[step.key]

		if step.action == "wait" then
			continue
		elseif step.action == "keep" then
			if entry.waiting then
				entry.waiting = nil
				options.save(self.lock)
			end

			continue
		end

		local item = (self.manifest :: any)[kind][step.key] :: manifest.Item
		local id = step.id

		if step.action == "remove" then
			commerce.take_off_sale(send, universe, kind, id :: number)
			known[step.key] = nil
		elseif step.action == "hold" then
			entry.waiting = step.waiting
		elseif step.waiting then
			if not id then
				local off_sale = table.clone(item)
				off_sale.price = nil
				id = commerce.create(send, universe, kind, off_sale)
			end

			known[step.key] = {
				id = id :: number,
				hash = "",
				icon = if step.action == "create" then step.icon else nil,
				waiting = step.waiting,
			}
		else
			if id then
				local new_icon = step.icon ~= nil and (entry == nil or entry.icon ~= step.icon)
				commerce.update(send, universe, kind, id, item, new_icon)
			else
				id = commerce.create(send, universe, kind, item)
			end

			known[step.key] = { id = id :: number, hash = step.hash, icon = step.icon }
		end

		options.save(self.lock)
		print(`{step.action} {kind}.{step.key} ({id})`)
	end
end

local function sync_badges(self: project.Project, send: client.Client, steps: { plan.Step }, options: Options)
	local known = self.env.badges

	for _, step in steps do
		local entry, badge = known[step.key], self.manifest.badges[step.key]
		local id = step.id

		if step.action == "limit" or (step.action == "keep" and entry.icon == step.icon) then
			continue
		elseif step.action == "remove" then
			badges.disable(send, id :: number)
			known[step.key] = nil
		else
			if step.action == "create" then
				id = badges.create(send, self.manifest.universe, badge, step.cost or 0, self.manifest.creator)
			elseif step.action ~= "keep" then
				badges.update(send, id :: number, badge)
			end

			known[step.key] = { id = id :: number, hash = step.hash, icon = step.icon }
		end

		options.save(self.lock)
		print(`{step.action} badges.{step.key} ({id})`)
	end
end

local function is_used(entries: lock.Entries, id: number): boolean
	for _, entry in entries do
		if entry.id == id then
			return true
		end
	end

	return false
end

local function sync_assets(self: project.Project, send: client.Client, steps: { plan.Step }, options: Options)
	local known = self.lock.assets
	local creator = self.manifest.creator

	for _, step in steps do
		if step.action == "keep" then
			continue
		end

		local id = step.id

		if step.action == "remove" then
			known[step.key] = nil
			if options.archive and not is_used(known, id :: number) then
				assets.archive(send, id :: number)
			end
		else
			if step.action == "create" or step.action == "replace" then
				if not creator then
					error("cloud.toml needs experience.creator to upload assets", 0)
				end

				id = assets.create(send, step.key, creator)
			elseif step.action == "update" then
				assets.update(send, step.key, id :: number)
			elseif not id then
				id = known[step.from :: string].id
			end

			known[step.key] = { id = id :: number, hash = step.hash, kind = step.kind }

			if step.action == "move" then
				known[step.from :: string] = nil
			end
		end

		options.save(self.lock)
		print(`{step.action} {step.key} ({id})`)
	end
end

local function only_held(steps: { plan.Step }, known: lock.Entries): { plan.Step }
	local held = {}
	for _, step in steps do
		local entry = known[step.key]
		if entry and entry.waiting then
			table.insert(held, step)
		end
	end

	return held
end

--- Does what was held for places that are published now, and nothing else. Says whether
--- nothing waits any more.
function sync.look(self: project.Project, options: Options): boolean
	local send = self.send or error("a sync needs Roblox", 0)
	local planned = project.plan(self)

	local passes = only_held(planned.passes, self.env.passes)
	local products = only_held(planned.products, self.env.products)
	sync_items(self, send, "passes", passes, options)
	sync_items(self, send, "products", products, options)

	return #only_held(passes, self.env.passes) + #only_held(products, self.env.products) == 0
end

--- Waits for the places to be published, then does what was held for them, and
--- nothing else. `load` reads the project again before each look at Roblox, so
--- an edit or another sync in the meantime counts.
function sync.wait(load: () -> project.Project, options: Options, pause: () -> ())
	while true do
		if sync.look(load(), options) then
			return
		end

		pause()
	end
end

function sync.apply(self: project.Project, planned: project.Plan, options: Options)
	local send = self.send or error("a sync needs Roblox", 0)

	sync_assets(self, send, planned.assets, options)
	sync_items(self, send, "passes", planned.passes, options)
	sync_items(self, send, "products", planned.products, options)
	sync_badges(self, send, planned.badges, options)

	if #(planned.configs or {}) > 0 then
		local universe = self.manifest.universe
		local published = configs.read(send, universe).published
		local hash = configs.stage(send, universe, planned.values or project.values(self, published))

		if options.draft then
			print("staged the configs, publish them on the Creator Hub")
		else
			configs.publish(send, universe, hash, options.message or "embr run cloud sync", options.gradual == true)
			print("published the configs")
		end
	end
end

return sync
