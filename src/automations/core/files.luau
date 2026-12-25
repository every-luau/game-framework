--!strict
--- Small helpers every other module uses.

local fs = require("@lune/fs")

local files = {}

function files.sorted_keys<T>(dictionary: { [string]: T }): { string }
	local keys = {}
	for key in dictionary do
		table.insert(keys, key)
	end

	table.sort(keys)
	return keys
end

function files.is_array(value: { [any]: any }): boolean
	local count = 0
	for _ in value do
		count += 1
	end

	return count == #value
end

function files.equals(left: any, right: any): boolean
	if type(left) ~= "table" or type(right) ~= "table" then
		return left == right
	end

	for key, value in left do
		if not files.equals(value, right[key]) then
			return false
		end
	end

	for key in right do
		if left[key] == nil then
			return false
		end
	end

	return true
end

--- Every file under `directory`, as paths with `/`, sorted.
function files.walk(directory: string): { string }
	local found = {}

	local function visit(path: string)
		for _, name in fs.readDir(path) do
			local child = `{path}/{name}`

			if fs.isDir(child) then
				visit(child)
			else
				table.insert(found, child)
			end
		end
	end

	if fs.isDir(directory) then
		visit(directory)
	end

	table.sort(found)
	return found
end

function files.extension(path: string): string
	return string.lower(string.match(path, "%.([^./]+)$") or "")
end

return files
