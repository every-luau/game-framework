--!strict
--- Reads and checks cloud.toml. Everything wrong is reported here, before
--- anything is sent to Roblox.

local fs = require("@lune/fs")
local serde = require("@lune/serde")

local files = require("./files")

export type Item = {
	name: string,
	description: string,
	price: number?,
	managed_pricing: boolean,
	icon: string?,
	gives: { [string]: number }?,
	after_publish: { string }?,
}

export type Config = {
	description: string?,
	value: any,
}

export type Creator = { user: number?, group: number? }

export type Manifest = {
	env: string,
	universe: number,
	universes: { [string]: number },
	places: { [string]: number },
	repository: string?,
	creator: Creator?,
	passes: { [string]: Item },
	products: { [string]: Item },
	configs: { [string]: Config },
	asset_paths: { string },
	outputs: { products: string, configs: string, assets: string },
}

local FILE = "cloud.toml"
local MAIN = "main"
local ROOT = "root"

local SECTIONS = { "experience", "env", "passes", "products", "configs", "assets", "outputs" }
local ITEM_FIELDS = { "name", "description", "price", "managed_pricing", "icon", "after_publish" }
local PRODUCT_FIELDS = { "name", "description", "price", "managed_pricing", "icon", "after_publish", "gives" }

local manifest = { FILE = FILE, MAIN = MAIN, ROOT = ROOT }

local function fail(message: string): never
	error(`{FILE}: {message}`, 0)
end

local function check_fields(where: string, value: { [string]: any }, known: { string })
	for _, field in files.sorted_keys(value) do
		if not table.find(known, field) then
			fail(`{where} has an unknown field "{field}", it takes {table.concat(known, ", ")}`)
		end
	end
end

local function check_key(where: string, key: string)
	if not string.match(key, "^[%a_][%w_]*$") then
		fail(`{where}.{key} is not a valid name, use letters, digits and _ only`)
	end
end

local function is_id(value: any): boolean
	return type(value) == "number" and value >= 0 and value % 1 == 0
end

local function read_places(where: string, raw: any): { [string]: number }
	if raw == nil then
		return {}
	elseif type(raw) ~= "table" then
		fail(`{where} must look like \{ arena = 123 }`)
	end

	for _, name in files.sorted_keys(raw) do
		check_key(where, name)

		if name == ROOT then
			fail(`{where}.{ROOT} is already the root place of the experience, use another name`)
		elseif not is_id(raw[name]) or raw[name] == 0 then
			fail(`{where}.{name} must be a Place ID`)
		end
	end

	return raw
end

local function read_after_publish(where: string, raw: any, places: { [string]: number }): { string }?
	if raw == nil or raw == false then
		return nil
	elseif raw == true then
		return { ROOT }
	end

	local names = if type(raw) == "string" then { raw } else raw
	if type(names) ~= "table" or #names == 0 or not files.is_array(names) then
		fail(`{where}.after_publish must be true, the name of a place or a list of names`)
	end

	for _, name in names do
		if type(name) ~= "string" or (name ~= ROOT and not places[name]) then
			local known = table.concat({ ROOT, table.unpack(files.sorted_keys(places)) }, ", ")
			fail(`{where}.after_publish: this environment has no place "{tostring(name)}" in its places, only {known}`)
		end
	end

	return names
end

local function read_item(where: string, raw: any, known: { string }, places: { [string]: number }): Item
	if type(raw) ~= "table" then
		fail(`{where} must be a table`)
	end

	check_fields(where, raw, known)

	if type(raw.name) ~= "string" or raw.name == "" then
		fail(`{where} needs a name`)
	elseif raw.description ~= nil and type(raw.description) ~= "string" then
		fail(`{where}.description must be a string`)
	elseif raw.price ~= nil and not (is_id(raw.price) and raw.price > 0) then
		fail(`{where}.price must be a whole number of Robux above 0. Leave it out to take it off sale`)
	elseif raw.managed_pricing ~= nil and type(raw.managed_pricing) ~= "boolean" then
		fail(`{where}.managed_pricing must be true or false`)
	elseif raw.icon ~= nil and not (type(raw.icon) == "string" and fs.isFile(raw.icon)) then
		fail(`{where}.icon: there is no file {tostring(raw.icon)}`)
	end

	if raw.gives ~= nil then
		if type(raw.gives) ~= "table" or next(raw.gives) == nil then
			fail(`{where}.gives must look like \{ coins = 1000 }`)
		end

		for path, amount in raw.gives do
			if type(amount) ~= "number" or not (amount > 0) then
				fail(`{where}.gives.{path} must be a number above 0`)
			end
		end
	end

	return {
		name = raw.name,
		description = raw.description or "",
		price = raw.price,
		managed_pricing = raw.managed_pricing == true,
		icon = raw.icon,
		gives = raw.gives,
		after_publish = read_after_publish(where, raw.after_publish, places),
	}
end

local function read_items(
	section: string,
	raw: { [string]: any },
	known: { string },
	places: { [string]: number }
): { [string]: Item }
	local items: { [string]: Item } = {}
	local names: { [string]: string } = {}

	for _, key in files.sorted_keys(raw) do
		check_key(section, key)

		local item = read_item(`{section}.{key}`, raw[key], known, places)
		if names[item.name] then
			fail(`{section}.{key} has the same name as {section}.{names[item.name]}: "{item.name}"`)
		end

		names[item.name] = key
		items[key] = item
	end

	return items
end

local function check_value(where: string, value: any)
	if type(value) == "number" then
		if value ~= value or math.abs(value) == math.huge then
			fail(`{where} must be a finite number`)
		end
	elseif type(value) == "table" then
		if next(value) == nil then
			fail(`{where} is empty, and Roblox cannot tell an empty list from an empty table`)
		end

		for key, item in value do
			check_value(`{where}.{key}`, item)
		end
	elseif type(value) ~= "string" and type(value) ~= "boolean" then
		fail(`{where} must be a boolean, number, string, list or table`)
	end
end

local function read_configs(raw: { [string]: any }): { [string]: Config }
	local configs: { [string]: Config } = {}

	for _, key in files.sorted_keys(raw) do
		check_key("configs", key)

		local config = raw[key]
		if type(config) ~= "table" or config.value == nil then
			fail(`configs.{key} needs a value: [configs.{key}] then value = 100`)
		end

		check_fields(`configs.{key}`, config, { "value", "description" })
		check_value(`configs.{key}.value`, config.value)

		configs[key] = config
	end

	return configs
end

local function read_creator(raw: any): Creator?
	if raw == nil then
		return nil
	end

	local user, group = raw.user, raw.group
	if (user == nil) == (group == nil) or not is_id(user or group) or (user or group) == 0 then
		fail("experience.creator must be { user = 123 } or { group = 123 }")
	end

	return { user = user, group = group }
end

--- Parses the text of a cloud.toml for one environment, `main` by default.
function manifest.parse(text: string, env: string?): Manifest
	local ok, raw = pcall(serde.decode, "toml" :: any, text)
	if not ok then
		fail(tostring(raw))
	end

	check_fields("the file", raw, SECTIONS)

	local experience = raw.experience or {}
	check_fields("experience", experience, { "universe", "creator", "places", "repository" })

	local repository = experience.repository
	if repository ~= nil and not (type(repository) == "string" and string.match(repository, "^[%w%-]+/[%w%-_%.]+$")) then
		fail('experience.repository must look like "owner/name"')
	end

	local universes: { [string]: number } = { [MAIN] = experience.universe or 0 }
	local places = { [MAIN] = read_places("experience.places", experience.places) }

	for name, settings in raw.env or {} do
		check_key("env", name)
		check_fields(`env.{name}`, settings, { "universe", "places" })
		universes[name] = settings.universe or 0
		places[name] = read_places(`env.{name}.places`, settings.places)
	end

	for name, universe in universes do
		if not is_id(universe) then
			fail(`the universe of {name} must be a whole number`)
		end
	end

	local chosen = env or MAIN
	if not universes[chosen] then
		fail(`there is no [env.{chosen}], only {table.concat(files.sorted_keys(universes), ", ")}`)
	end

	local assets = raw.assets or {}
	check_fields("assets", assets, { "paths" })

	local outputs = raw.outputs or {}
	check_fields("outputs", outputs, { "products", "configs", "assets" })

	return {
		env = chosen,
		universe = universes[chosen],
		universes = universes,
		places = places[chosen],
		repository = repository,
		creator = read_creator(experience.creator),
		passes = read_items("passes", raw.passes or {}, ITEM_FIELDS, places[chosen]),
		products = read_items("products", raw.products or {}, PRODUCT_FIELDS, places[chosen]),
		configs = read_configs(raw.configs or {}),
		asset_paths = assets.paths or {},
		outputs = {
			products = outputs.products or "src/addons/shared/products.luau",
			configs = outputs.configs or "src/addons/shared/configs.luau",
			assets = outputs.assets or "src/addons/shared/assets.luau",
		},
	}
end

function manifest.load(env: string?): Manifest
	if not fs.isFile(FILE) then
		error(`{FILE} is missing, run this from the project root`, 0)
	end

	return manifest.parse(fs.readFile(FILE), env)
end

return manifest
