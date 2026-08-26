--!strict
--- Works out what a universe needs to match the manifest, and applies it.
---
--- Roblox deletes neither game passes nor badges. Removing a declaration
--- therefore retires its product instead: renamed to DeprecatedNN, taken off
--- sale or disabled, and parked in a pool. Adding a declaration takes the
--- oldest parked id back out before it ever creates a new one, which matters
--- most for badges, where creating costs Robux past the free daily allowance.

local Badges = require("./badges")
local GamePasses = require("./gamepasses")
local Game = require("../common/game")
local Http = require("../common/http")
local Manifest = require("./manifest")
local Types = require("./types")

type Manifest = Types.Manifest
type Lock = Types.Lock
type Plan = Types.Plan

export type Resource = {
	kind: Types.Kind,
	label: string,
	list: (Http.Http, number) -> { { id: number, name: string } },
	create: (Http.Http, number, any) -> number,
	update: (Http.Http, number, number, any) -> (),
	retire: (Http.Http, number, number, string) -> (),
}

local Sync = {}

function Sync.resources(manifest: Manifest): { Resource }
	local resources: { Resource } = { GamePasses :: any }

	if Manifest.badgesEnabled(manifest) then
		table.insert(resources, Badges :: any)
	end

	return resources
end

local function declaration(manifest: Manifest, kind: Types.Kind, slug: string): any
	return Manifest.declarations(manifest, kind)[slug]
end

--- Retirements come first so an id freed in this run can be reused in it.
function Sync.plan(manifest: Manifest, lock: Lock, environment: string, resource: Resource): { Plan }
	local state = Manifest.state(lock, environment)
	local ids = Manifest.ids(state, resource.kind)
	local plans: { Plan } = {}

	local recorded: { string } = {}
	for slug in ids do
		table.insert(recorded, slug)
	end
	table.sort(recorded)

	for _, slug in recorded do
		if not declaration(manifest, resource.kind, slug) then
			local retire: Plan = { action = "retire", kind = resource.kind, slug = slug, id = ids[slug] }
			table.insert(plans, retire)
		end
	end

	local parked = #Manifest.retired(state, resource.kind)
	for _, plan in plans do
		if plan.action == "retire" then
			parked += 1
		end
	end

	for _, slug in Manifest.slugs(manifest, resource.kind) do
		local id = ids[slug]

		if id then
			local update: Plan = { action = "update", kind = resource.kind, slug = slug, id = id }
			table.insert(plans, update)
		elseif parked > 0 then
			parked -= 1
			local revive: Plan = { action = "revive", kind = resource.kind, slug = slug }
			table.insert(plans, revive)
		else
			local create: Plan = { action = "create", kind = resource.kind, slug = slug }
			table.insert(plans, create)
		end
	end

	return plans
end

function Sync.apply(
	http: Http.Http,
	manifest: Manifest,
	lock: Lock,
	environment: string,
	resource: Resource,
	plans: { Plan }
)
	local universeId = Game.universeId(Game.read(), environment)
	local state = Manifest.state(lock, environment)
	local ids = Manifest.ids(state, resource.kind)

	for _, plan in plans do
		local slug = plan.slug

		if plan.action == "retire" then
			local name = Manifest.nextRetiredName(state, resource.kind)
			resource.retire(http, universeId, plan.id :: number, name)
			Manifest.park(state, resource.kind, { id = plan.id :: number, name = name })
			ids[slug] = nil
			print(`retired {resource.label} {slug} ({plan.id}) as {name}`)
		elseif plan.action == "update" then
			resource.update(http, universeId, plan.id :: number, declaration(manifest, resource.kind, slug))
			print(`updated {resource.label} {slug} ({plan.id})`)
		elseif plan.action == "revive" then
			local entry = Manifest.takeRetired(state, resource.kind)

			if entry then
				resource.update(http, universeId, entry.id, declaration(manifest, resource.kind, slug))
				ids[slug] = entry.id
				print(`reused {entry.name} as {resource.label} {slug} ({entry.id})`)
			else
				ids[slug] = resource.create(http, universeId, declaration(manifest, resource.kind, slug))
				print(`created {resource.label} {slug} ({ids[slug]})`)
			end
		else
			ids[slug] = resource.create(http, universeId, declaration(manifest, resource.kind, slug))
			print(`created {resource.label} {slug} ({ids[slug]})`)
		end
	end
end

--- Adopt what the universe already holds, matching on name, so an existing game
--- can start using the manifest without anyone retyping ids.
function Sync.pull(http: Http.Http, manifest: Manifest, lock: Lock, environment: string, resource: Resource): number
	local universeId = Game.universeId(Game.read(), environment)
	local state = Manifest.state(lock, environment)
	local ids = Manifest.ids(state, resource.kind)

	local byName: { [string]: string } = {}
	for _, slug in Manifest.slugs(manifest, resource.kind) do
		byName[declaration(manifest, resource.kind, slug).name] = slug
	end

	local adopted = 0

	for _, listed in resource.list(http, universeId) do
		local slug = byName[listed.name]

		if slug then
			ids[slug] = listed.id
			adopted += 1
		elseif string.match(listed.name, "^Deprecated%d+$") then
			local known = false

			for _, entry in Manifest.retired(state, resource.kind) do
				known = known or entry.id == listed.id
			end

			if not known then
				Manifest.park(state, resource.kind, { id = listed.id, name = listed.name })
			end
		end
	end

	return adopted
end

return Sync
