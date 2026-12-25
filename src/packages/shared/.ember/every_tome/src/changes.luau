--!strict

const paths = require("./paths")

export type Kind = "set" | "update" | "increment" | "decrement" | "insert" | "remove" | "reset"

export type Change = {
	kind: Kind,
	path: { any },
	value: any,
	index: number?,
}

const changes = {}

function changes.apply(data: any, change: Change): (boolean, string?, number?)
	const path = change.path
	const kind = change.kind

	if kind == "set" or kind == "update" or kind == "reset" then
		const parent, missing = paths.parent(data, path)
		if parent == nil then
			return false, `there is no table at "{missing}"`, nil
		end

		parent[path[#path]] = paths.deep_copy(change.value)
		return true, nil, nil
	elseif kind == "increment" or kind == "decrement" then
		const parent, missing = paths.parent(data, path)
		if parent == nil then
			return false, `there is no table at "{missing}"`, nil
		end

		const current = parent[path[#path]]
		if type(current) ~= "number" then
			return false, `{kind} needs a number at "{paths.to_string(path)}", there is a {typeof(current)}`, nil
		end

		parent[path[#path]] = if kind == "increment" then current + change.value else current - change.value
		return true, nil, nil
	end

	const array = paths.get(data, path)
	if type(array) ~= "table" then
		return false, `there is no array at "{paths.to_string(path)}"`, nil
	end

	if kind == "insert" then
		const index = change.index or #array + 1
		if index < 1 or index > #array + 1 or index % 1 ~= 0 then
			return false, `insert takes an index from 1 to {#array + 1}, got {index}`, nil
		end

		table.insert(array, index, paths.deep_copy(change.value))
		return true, nil, index
	end

	const index = change.index :: number
	if index < 1 or index > #array or index % 1 ~= 0 then
		return false, `remove takes an index from 1 to {#array}, got {index}`, nil
	end

	table.remove(array, index)
	return true, nil, nil
end

function changes.apply_all(data: any, list: { Change }): (any, string?)
	const copy = paths.deep_copy(data)
	for _, change in list do
		const ok, reason = changes.apply(copy, change)
		if not ok then
			return nil, reason
		end
	end

	return copy, nil
end

const function overlaps(a: { any }, b: { any }): boolean
	for index = 1, math.min(#a, #b) do
		if a[index] ~= b[index] then
			return false
		end
	end

	return true
end

const function is_count(change: Change): boolean
	return change.kind == "increment" or change.kind == "decrement"
end

const function is_free_of(change: Change, taken: { Change }): boolean
	for _, other in taken do
		if not overlaps(change.path, other.path) then
			continue
		end

		const same = #change.path == #other.path
		const counts = is_count(change) and is_count(other)
		const inserts = change.kind == "insert" and (other.kind == "insert" or other.kind == "remove")

		if not same or not (counts or inserts) then
			return false
		end
	end

	return true
end

function changes.replay(data: any, list: { Change }, taken: { Change }): (any, { Change })
	const copy = paths.deep_copy(data)
	const replayed = {}

	for _, change in list do
		if not is_free_of(change, taken) then
			return nil, replayed
		end

		const again = table.clone(change)
		if again.kind == "insert" then
			const array = paths.get(copy, again.path)
			again.index = if type(array) == "table" then math.min(again.index or math.huge, #array + 1) else nil
		end

		if not changes.apply(copy, again) then
			return nil, replayed
		end

		table.insert(replayed, again)
	end

	return copy, replayed
end

function changes.schema_at(schema: any, path: { any }): (any, boolean)
	local node = schema
	for _, key in path do
		const fields = node._fields
		if fields == nil then
			return nil, true
		end

		node = fields[key]

		if node == nil then
			return nil, false
		end
	end

	return node, true
end

return changes
