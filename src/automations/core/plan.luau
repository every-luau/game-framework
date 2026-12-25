--!strict
--- The steps that take what is on Roblox to what the project wants. Nothing in
--- here talks to Roblox.

local commerce = require("../roblox/commerce")
local files = require("./files")
local lock = require("./lock")
local manifest = require("./manifest")

export type Wanted = { key: string, hash: string, kind: string }
export type WantedItem = { key: string, hash: string, icon: string?, item: manifest.Item }

--- The Place ID and the published version of a place of cloud.toml.
export type Published = (name: string) -> (number, number)

export type Action = "keep" | "hold" | "wait" | "create" | "update" | "replace" | "move" | "share" | "link" | "remove"

export type Step = {
	key: string,
	hash: string,
	kind: string?,
	action: Action,
	id: number?,
	from: string?,
	icon: string?,
	places: { string }?,
	waiting: lock.Waiting?,
}

local plan = {}

local function hold(hash: string, names: { string }, published: Published?): lock.Waiting?
	if not published then
		return nil
	end

	local versions: { [string]: number } = {}
	for _, name in names do
		local id, version = published(name)
		versions[tostring(id)] = version
	end

	return { hash = hash, places = versions }
end

local function same_places(before: lock.Waiting, now: lock.Waiting): boolean
	for id in now.places do
		if not before.places[id] then
			return false
		end
	end

	return true
end

local function all_published(before: lock.Waiting, now: lock.Waiting): boolean
	for id, version in now.places do
		if version <= before.places[id] then
			return false
		end
	end

	return true
end

local function hold_update(step: Step, entry: lock.Entry, names: { string }, published: Published?)
	local before = entry.waiting
	local now = hold(step.hash, names, published)

	if not before or before.hash ~= step.hash or (now and not same_places(before, now)) then
		step.action = "hold"
		step.places = names
		step.waiting = now
	elseif not now or not all_published(before, now) then
		step.action = "wait"
		step.places = names
	end
end

--- The steps for files. Removals come last. `can_update` says whether new content can go to the same
--- id: Roblox only takes that for some kinds.
function plan.assets(wanted: { Wanted }, known: lock.Entries, can_update: (kind: string?) -> boolean): { Step }
	local asked: { [string]: boolean } = {}
	for _, item in wanted do
		asked[item.key] = true
	end

	local gone: { string } = {}
	local kept: { string } = {}
	for _, key in files.sorted_keys(known) do
		table.insert(if asked[key] then kept else gone, key)
	end

	local function take(keys: { string }, item: Wanted): string?
		for _, key in keys do
			if known[key].hash == item.hash and known[key].kind == item.kind then
				return key
			end
		end

		return nil
	end

	local steps: { Step } = {}
	local users: { [number]: number } = {}
	local created: { [string]: string } = {}

	for _, item in wanted do
		local step: Step = { key = item.key, hash = item.hash, kind = item.kind, action = "create" }
		local entry = known[item.key]

		if entry then
			step.id = entry.id

			if entry.hash == item.hash and entry.kind == item.kind then
				step.action = "keep"
			elseif entry.kind == item.kind and can_update(item.kind) then
				step.action = "update"
			else
				step.action = "replace"
			end
		else
			local moved = take(gone, item)
			local twin = moved or take(kept, item)
			local first = created[item.hash]

			if twin then
				local reuse: Action = if moved then "move" else "share"
				step.action = reuse
				step.from = twin
				step.id = known[twin].id

				if moved then
					table.remove(gone, table.find(gone, moved) :: number)
				end
			elseif first then
				step.action = "share"
				step.from = first
			else
				created[item.hash] = item.key
			end
		end

		if step.id and step.action ~= "replace" then
			users[step.id] = (users[step.id] or 0) + 1
		end

		table.insert(steps, step)
	end

	-- Two files can share an id: new content for one must not change the other.
	for _, step in steps do
		if step.action == "update" and users[step.id :: number] > 1 then
			step.action = "replace"
		end
	end

	for _, key in gone do
		table.insert(steps, {
			key = key,
			hash = known[key].hash,
			kind = known[key].kind,
			action = "remove" :: Action,
			id = known[key].id,
		})
	end

	return steps
end

--- The steps for passes or products. `remotes` is what Roblox has, or nil to go
--- by the lock alone. An item with `after_publish` is held until `published` shows
--- a newer version of its places. `now` skips that.
function plan.items(
	wanted: { WantedItem },
	known: lock.Entries,
	remotes: { commerce.Remote }?,
	published: Published?,
	now: boolean?
): { Step }
	local by_id: { [number]: commerce.Remote } = {}
	local by_name: { [string]: commerce.Remote } = {}
	for _, remote in remotes or {} do
		by_id[remote.id] = remote
		by_name[remote.name] = remote
	end

	local taken: { [number]: boolean } = {}
	for _, entry in known do
		taken[entry.id] = true
	end

	local steps: { Step } = {}
	local asked: { [string]: boolean } = {}

	for _, want in wanted do
		asked[want.key] = true

		local step: Step = { key = want.key, hash = want.hash, icon = want.icon, action = "create" }
		local entry = known[want.key]
		local names = if now then nil else want.item.after_publish

		if entry then
			local remote = by_id[entry.id]
			if remotes and not remote then
				error(`{want.key} has the id {entry.id} in {lock.FILE}, but this experience has no such item`, 0)
			end

			local same = entry.hash == want.hash
			if remote then
				same = commerce.matches(remote, want.item) and entry.icon == want.icon
			end

			step.id = entry.id
			local action: Action = if same then "keep" else "update"
			step.action = action

			if names and not same and entry.hash ~= want.hash then
				hold_update(step, entry, names, published)
			end
		else
			-- Same name and no owner: it was made by hand, so take it over
			-- rather than sell the thing twice.
			local remote = by_name[want.item.name]
			if remote and not taken[remote.id] then
				taken[remote.id] = true
				step.id = remote.id
				step.action = "link"

				if commerce.matches(remote, want.item) and not want.icon then
					names = nil
				end
			elseif not want.item.price then
				names = nil
			end

			if names then
				step.places = names
				step.waiting = hold(want.hash, names, published)
			end
		end

		table.insert(steps, step)
	end

	for _, key in files.sorted_keys(known) do
		if not asked[key] then
			table.insert(steps, { key = key, hash = known[key].hash, action = "remove" :: Action, id = known[key].id })
		end
	end

	return steps
end

function plan.changes(steps: { Step }): number
	local count = 0
	for _, step in steps do
		if step.action ~= "keep" and step.action ~= "wait" then
			count += 1
		end
	end

	return count
end

return plan
