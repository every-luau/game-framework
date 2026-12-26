--!strict
--- Brings packages.toml and ember.toml to the same packages and tools, as text,
--- so the comments of both files stay.

local serde = require("@lune/serde")

local files = require("./files")

export type Entry = { section: string, value: string }
--- By key, `tool rojo` or `package signal`: an alias is one package, whatever its index.
export type Entries = { [string]: Entry }
export type Side = "packages" | "ember"
export type Change = { key: string, before: Entry?, after: Entry?, side: Side }

local TOOLS = "tools"
local LATEST = "^"
local PREINSTALLED = "^every/"

local packages = {}

local function key_of(section: string, alias: string): string
	return if section == TOOLS then `tool {alias}` else `package {alias}`
end

local function alias_of(key: string): string
	return (string.gsub(key, "^%a+ ", ""))
end

local function same(left: Entry?, right: Entry?): boolean
	return files.equals(left, right)
end

local function decode(path: string, text: string): any
	local read, result = pcall(serde.decode, "toml" :: any, text)
	if not read then
		local reason = string.gsub(tostring(result), "%s*stack traceback:.*$", "")
		error(`{path} can't be read: {reason}`, 0)
	end

	return result
end

local function put(entries: Entries, path: string, section: string, alias: string, value: string)
	if not string.match(alias, "^[%w_%-]+$") then
		error(`{path}: "{alias}" can only have letters, digits, _ and -`, 0)
	end

	local key = key_of(section, alias)
	if entries[key] then
		error(`{path}: {alias} is there twice, under [{entries[key].section}] and [{section}]`, 0)
	end

	entries[key] = { section = section, value = value }
end

--- `signal = "every/signal@^0.0.2"` under the name of its index, or under [tools].
function packages.read(path: string, text: string): Entries
	local entries: Entries = {}

	for section, list in decode(path, text) do
		if type(list) ~= "table" then
			error(`{path}: {section} has to be under a section, like [ember]`, 0)
		end

		for alias, value in list do
			if type(value) ~= "string" or not string.match(value, "^[^/%s@]+/[^/%s@]+@?[^@]*$") then
				error(`{path}: {alias} has to be written {alias} = "scope/name@version"`, 0)
			end

			local versioned = string.find(value, "@.") ~= nil
			local name = string.match(value, "^[^@]+") :: string
			if section == TOOLS and not versioned then
				error(`{path}: the tool {alias} needs a version, like "{name}@1.0.0"`, 0)
			end

			put(entries, path, section, alias, if versioned then value else `{name}@{LATEST}`)
		end
	end

	return entries
end

--- A dependency with more than a name, a version and an index stays in ember.toml alone.
function packages.read_manifest(path: string, text: string): (Entries, { string })
	local manifest = decode(path, text)
	local entries: Entries = {}
	local own: { string } = {}

	for alias, value in manifest.dependencies or {} do
		local simple = type(value) == "table" and type(value.name) == "string"

		if simple then
			for field in value do
				simple = simple and (field == "name" or field == "version" or field == "index")
			end
		end

		if simple then
			put(entries, path, value.index or "ember", alias, `{value.name}@{value.version or LATEST}`)
		else
			table.insert(own, key_of("ember", alias))
		end
	end

	for alias, value in manifest.tools or {} do
		if type(value) == "string" then
			put(entries, path, TOOLS, alias, value)
		else
			table.insert(own, key_of(TOOLS, alias))
		end
	end

	return entries, own
end

--- The every-luau libraries come with the framework, so only ember.toml holds them. A
--- line for one in packages.toml still counts, to pin another version.
local function is_preinstalled(here: Entry?, there: Entry?): boolean
	return here == nil and there ~= nil and string.match(there.value, PREINSTALLED) ~= nil
end

--- What to change, and on which side, so both hold the same. `before` is what both
--- held at the last sync: the side that no longer matches it is the one that was
--- edited. When both were, packages.toml wins.
function packages.compare(before: Entries, here: Entries, there: Entries): { Change }
	local keys: { [string]: boolean } = {}
	for _, entries in { here, there } do
		for key in entries do
			keys[key] = true
		end
	end

	local changes: { Change } = {}
	for _, key in files.sorted_keys(keys) do
		if same(here[key], there[key]) or is_preinstalled(here[key], there[key]) then
			continue
		elseif same(here[key], before[key]) then
			table.insert(changes, { key = key, before = here[key], after = there[key], side = "packages" :: Side })
		else
			table.insert(changes, { key = key, before = there[key], after = here[key], side = "ember" :: Side })
		end
	end

	return changes
end

local function find_section(lines: { string }, section: string): (number?, number)
	local first: number? = nil

	for index, line in lines do
		local heading = string.match(line, "^%s*%[([^%[%]]+)%]")

		if heading and first then
			return first, index - 1
		elseif heading == section then
			first = index
		end
	end

	return first, #lines
end

local function alias_at(line: string): string?
	return string.match(line, "^%s*\"?([%w_%-]+)\"?%s*=")
end

local function set_line(path: string, lines: { string }, section: string, alias: string, line: string?)
	local first, last = find_section(lines, section)

	if not first then
		if not line then
			error(`{path}: {alias} isn't on a line of its own under [{section}], change it by hand`, 0)
		end

		if lines[#lines] == "" then
			table.remove(lines)
		end

		table.insert(lines, "")
		table.insert(lines, `[{section}]`)
		table.insert(lines, line)
		table.insert(lines, "")
		return
	end

	local place = first + 1
	for index = first + 1, last do
		local other = alias_at(lines[index])

		if other == alias then
			if line then
				lines[index] = line .. (string.match(lines[index], "%s+#[^\"]*$") or "")
			else
				table.remove(lines, index)
			end
			return
		elseif other and other < alias then
			place = index + 1
		end
	end

	if not line then
		error(`{path}: {alias} isn't on a line of its own under [{section}], change it by hand`, 0)
	end

	table.insert(lines, place, line)
end

local function edit(text: string, apply: (lines: { string }) -> ()): string
	local newline = if string.find(text, "\r\n", 1, true) then "\r\n" else "\n"
	local lines = string.split((string.gsub(text, "\r\n", "\n")), "\n")
	apply(lines)

	return table.concat(lines, newline)
end

function packages.write(path: string, text: string, changes: { Change }): string
	return edit(text, function(lines)
		for _, change in changes do
			local alias, before, after = alias_of(change.key), change.before, change.after

			if before and (not after or after.section ~= before.section) then
				set_line(path, lines, before.section, alias, nil)
			end

			if after then
				set_line(path, lines, after.section, alias, `{alias} = "{after.value}"`)
			end
		end
	end)
end

function packages.write_manifest(path: string, text: string, changes: { Change }): string
	return edit(text, function(lines)
		for _, change in changes do
			local alias, after = alias_of(change.key), change.after
			local section = if string.match(change.key, "^tool ") then TOOLS else "dependencies"
			local line: string? = nil

			if after and section == TOOLS then
				line = `{alias} = "{after.value}"`
			elseif after then
				local name, version = string.match(after.value, "^([^@]+)@(.+)$")
				line = `{alias} = \{ name = "{name}", version = "{version}", index = "{after.section}" \}`
			end

			set_line(path, lines, section, alias, line)
		end
	end)
end

--- The sections of packages.toml that ember.toml has no index for.
function packages.unknown_indices(path: string, manifest: string, entries: Entries): { string }
	local indices = decode(path, manifest).indices or {}
	local unknown: { [string]: boolean } = {}

	for _, entry in entries do
		local section = entry.section
		if section ~= TOOLS and section ~= "ember" and section ~= "local" and not indices[section] then
			unknown[section] = true
		end
	end

	return files.sorted_keys(unknown)
end

function packages.encode(entries: Entries): string
	local lines = { "# What packages.toml and ember.toml held at the last sync. Written by", "# `embr run packages`; commit it.", "" }
	for _, key in files.sorted_keys(entries) do
		table.insert(lines, `{key} = {entries[key].section} {entries[key].value}`)
	end

	return table.concat(lines, "\n") .. "\n"
end

function packages.decode(text: string): Entries
	local entries: Entries = {}
	for _, line in string.split((string.gsub(text, "\r", "")), "\n") do
		local key, section, value = string.match(line, "^(%a+ [%w_%-]+) = (%S+) (.+)$")
		if key and section and value then
			entries[key] = { section = section, value = value }
		end
	end

	return entries
end

return packages
