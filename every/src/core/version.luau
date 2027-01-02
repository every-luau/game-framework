--!strict

local version = {}

local function parse(text: string): (number?, number?, number?)
	local major, minor, patch = string.match(text, "^v?(%d+)%.(%d+)%.(%d+)$")
	return tonumber(major), tonumber(minor), tonumber(patch)
end

--- Whether `text` is a version such as `1.2.0` or `v1.2.0`. A pre-release is not one.
function version.is(text: string): boolean
	return parse(text) ~= nil
end

function version.is_before(left: string, right: string): boolean
	local a, b = { parse(left) }, { parse(right) }
	for index = 1, 3 do
		if a[index] ~= b[index] then
			return (a[index] :: number) < (b[index] :: number)
		end
	end

	return false
end

--- The newest of `names`, without its `v`, or nil.
function version.newest(names: { string }): string?
	local best: string? = nil
	for _, name in names do
		if version.is(name) and (best == nil or version.is_before(best, name)) then
			best = name
		end
	end

	return if best then (string.gsub(best, "^v", "")) else nil
end

return version
