--!strict
--- The modules the game reads: products, configs and assets.

local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")

local files = require("./files")
local lock = require("./lock")
local manifest = require("./manifest")

local TEMPLATE = "src/automations/templates/configs.luau"

local KEYWORDS = {
	"and", "break", "do", "else", "elseif", "end", "false", "for", "function", "if", "in", "local",
	"nil", "not", "or", "repeat", "return", "then", "true", "until", "while",
}

local codegen = {}

local function header(source: string): string
	return `--!strict\n-- Written by \`every cloud\` from {source}. Do not edit it.\n`
end

function codegen.quote(text: string): string
	return `"{string.gsub(string.gsub(text, "[\\\"]", "\\%0"), "\n", "\\n")}"`
end

function codegen.is_name(text: string): boolean
	return string.match(text, "^[%a_][%w_]*$") ~= nil and not table.find(KEYWORDS, text)
end

function codegen.field(key: string): string
	return if codegen.is_name(key) then key else `[{codegen.quote(key)}]`
end

local function literal(value: any, indent: string): string
	if type(value) == "string" then
		return codegen.quote(value)
	elseif type(value) ~= "table" then
		return tostring(value)
	end

	local inner = `{indent}\t`
	local lines = {}

	if files.is_array(value) then
		for _, item in value do
			table.insert(lines, `{inner}{literal(item, inner)},`)
		end
	else
		for _, key in files.sorted_keys(value) do
			table.insert(lines, `{inner}{codegen.field(key)} = {literal(value[key], inner)},`)
		end
	end

	return if #lines == 0 then "\{}" else `\{\n{table.concat(lines, "\n")}\n{indent}}`
end

--- Every environment is in the module, so the same build works in all of them.
function codegen.products(wanted: manifest.Manifest, known: lock.Lock): string
	local lines = { header("cloud.toml and cloud.lock.json") }
	local has_items = next(wanted.passes) ~= nil or next(wanted.products) ~= nil or next(wanted.badges) ~= nil

	if has_items then
		table.insert(lines, "-- The ids of each experience, by its universe id. 0 is one that never synced.")
		table.insert(lines, "const IDS: { [number]: { [string]: number } } = {")

		for _, name in files.sorted_keys(wanted.universes) do
			local env = lock.env(known, name)
			table.insert(lines, `\t[{wanted.universes[name]}] = \{ -- {name}`)

			for _, section in { "passes", "products", "badges" } do
				for _, key in files.sorted_keys((wanted :: any)[section]) do
					local entry = (env :: any)[section][key]
					table.insert(lines, `\t\t["{section}.{key}"] = {if entry then entry.id else 0},`)
				end
			end

			table.insert(lines, "\t},")
		end

		table.insert(lines, "}")
		table.insert(lines, "")
	end

	table.insert(lines, "-- The [env] of cloud.toml each experience is. The main one is not here.")
	table.insert(lines, "const ENVIRONMENTS: { [number]: string } = {")

	for _, name in files.sorted_keys(wanted.universes) do
		if name ~= manifest.MAIN and wanted.universes[name] ~= 0 then
			table.insert(lines, `\t[{wanted.universes[name]}] = {codegen.quote(name)},`)
		end
	end

	table.insert(lines, "}")
	table.insert(lines, "")

	local places = files.sorted_keys(wanted.env_places[manifest.MAIN])
	if #places > 0 then
		table.insert(lines, "-- The places of each experience, by their name in cloud.toml.")
		table.insert(lines, "const PLACES: { [number]: { [string]: number } } = {")

		for _, name in files.sorted_keys(wanted.universes) do
			if next(wanted.env_places[name]) then
				table.insert(lines, `\t[{wanted.universes[name]}] = {literal(wanted.env_places[name], "\t")}, -- {name}`)
			end
		end

		table.insert(lines, "}")
		table.insert(lines, "")
	end

	if has_items then
		table.insert(lines, `const ids = IDS[game.GameId] or IDS[{wanted.universes[manifest.MAIN]}]`)
	end

	if #places > 0 then
		table.insert(lines, `const places = PLACES[game.GameId] or PLACES[{wanted.universes[manifest.MAIN]}]`)
	end

	if has_items or #places > 0 then
		table.insert(lines, "")
	end

	table.insert(lines, "return table.freeze({")
	table.insert(lines, `\tenvironment = ENVIRONMENTS[game.GameId] or {codegen.quote(manifest.MAIN)},`)

	table.insert(lines, "\tplaces = {")

	for _, name in places do
		table.insert(lines, `\t\t{codegen.field(name)} = places[{codegen.quote(name)}],`)
	end

	table.insert(lines, "\t},")

	for _, section in { "passes", "products", "badges" } do
		table.insert(lines, `\t{section} = \{`)

		local items = (wanted :: any)[section]
		for _, key in files.sorted_keys(items) do
			local item: any = items[key]
			table.insert(lines, `\t\t{codegen.field(key)} = \{`)
			table.insert(lines, `\t\t\tid = ids["{section}.{key}"],`)
			table.insert(lines, `\t\t\tname = {codegen.quote(item.name)},`)

			if section ~= "badges" then
				table.insert(lines, `\t\t\tprice = {item.price or 0},`)
			end

			if section == "products" then
				table.insert(lines, `\t\t\tgives = {literal(item.gives or {}, "\t\t\t")} :: \{ [string]: number },`)
			end

			table.insert(lines, "\t\t},")
		end

		table.insert(lines, "\t},")
	end

	table.insert(lines, "})")
	return `{table.concat(lines, "\n")}\n`
end

local function fill(template: string, from: string, to: string, content: string): string
	local start = string.find(template, from, 1, true)
	local _, finish = string.find(template, to, start or 1, true)
	if not start or not finish then
		error(`{TEMPLATE} lost its {from} marker`, 0)
	end

	return string.sub(template, 1, start - 1) .. content .. string.sub(template, finish + 1)
end

function codegen.configs(wanted: manifest.Manifest, template: string): string
	local keys = files.sorted_keys(wanted.configs)
	local defaults, get, changed, player = {}, {}, {}, {}

	for _, key in keys do
		local config = wanted.configs[key]
		if config.description then
			table.insert(defaults, `-- {string.gsub(config.description, "\n", " ")}`)
		end

		table.insert(defaults, `{codegen.field(key)} = {literal(config.value, "\t")},`)

		local value = `typeof(Defaults[{codegen.quote(key)}])`
		table.insert(get, `((key: "{key}") -> {value})`)
		table.insert(changed, `((key: "{key}", callback: ({value}) -> ()) -> () -> ())`)
		table.insert(player, `((self: PlayerAccessor, key: "{key}") -> {value})`)
	end

	local text = fill(template, "--@defaults", "--@defaults", table.concat(defaults, "\n\t"))
	if #keys == 0 then
		return text
	end

	return fill(
		text,
		"--@overloads-begin",
		"--@overloads-end",
		table.concat({
			`type GetOverloads = {table.concat(get, "\n\t& ")}`,
			`type ChangedOverloads = {table.concat(changed, "\n\t& ")}`,
			`type PlayerGetOverloads = {table.concat(player, "\n\t& ")}`,
		}, "\n")
	)
end

--- assets/icons/coin-2.png is `Assets.icons.coin_2`. The first folder is left
--- out, and two files that would share a name are an error.
function codegen.assets(wanted: manifest.Manifest, known: lock.Lock): string?
	local tree: { [string]: any } = {}
	local any = false

	for _, path in files.sorted_keys(known.assets) do
		local root: string? = nil
		for _, candidate in wanted.asset_paths do
			if string.sub(path, 1, #candidate + 1) == `{candidate}/` then
				root = candidate
			end
		end

		if not root then
			continue
		end

		any = true

		local parts = string.split(string.gsub(string.sub(path, #root + 2), "%.[^./]+$", ""), "/")
		local node = tree

		for index, part in parts do
			local name = string.gsub(part, "[^%w_]+", "_")

			if index < #parts then
				node[name] = node[name] or {}
				node = node[name]
			end

			if type(node) ~= "table" or (index == #parts and node[name] ~= nil) then
				error(`{path} would have the same name as another asset, rename one`, 0)
			elseif index == #parts then
				node[name] = `rbxassetid://{known.assets[path].id}`
			end
		end
	end

	if not any then
		return nil
	end

	return `{header("cloud.lock.json")}\nreturn {literal(tree, "")}\n`
end

local function format(path: string, text: string): string
	-- Not `process.exec`: Lune 0.10.5 sends an empty stdin with it.
	local larvae = process.create("larvae", { "fmt", "--stdin", "--stdin-filepath", path })
	larvae.stdin:write(text)
	larvae.stdin:close()

	local formatted, why = larvae.stdout:readToEnd(), larvae.stderr:readToEnd()
	if larvae:status().code ~= 0 or formatted == "" then
		error(`larvae could not format {path}: {why}`, 0)
	end

	return (string.gsub(formatted, "\r\n", "\n"))
end

--- Every module, by the path it goes to.
function codegen.render(wanted: manifest.Manifest, known: lock.Lock): { [string]: string }
	local modules: { [string]: string } = {
		[wanted.outputs.products] = codegen.products(wanted, known),
		[wanted.outputs.configs] = codegen.configs(wanted, fs.readFile(TEMPLATE)),
	}

	modules[wanted.outputs.assets] = codegen.assets(wanted, known) :: any

	for path, text in modules do
		modules[path] = format(path, text)
	end

	return modules
end

local function is_current(path: string, text: string): boolean
	return fs.isFile(path) and string.gsub(fs.readFile(path), "\r\n", "\n") == text
end

--- The paths of the modules that are not what they would be now.
function codegen.stale(wanted: manifest.Manifest, known: lock.Lock): { string }
	local stale = {}
	for path, text in codegen.render(wanted, known) do
		if not is_current(path, text) then
			table.insert(stale, path)
		end
	end

	table.sort(stale)
	return stale
end

function codegen.write(wanted: manifest.Manifest, known: lock.Lock)
	for path, text in codegen.render(wanted, known) do
		if not is_current(path, text) then
			fs.writeFile(path, text)
			print(`wrote {path}`)
		end
	end
end

--- `value` as TOML on one line, for the import.
function codegen.toml(value: any): string
	if type(value) ~= "table" then
		return serde.encode("json", value)
	end

	local parts = {}
	if files.is_array(value) then
		for _, item in value do
			table.insert(parts, codegen.toml(item))
		end

		return `[{table.concat(parts, ", ")}]`
	end

	for _, key in files.sorted_keys(value) do
		table.insert(parts, `{serde.encode("json", key)} = {codegen.toml(value[key])}`)
	end

	return `\{ {table.concat(parts, ", ")} }`
end

return codegen
