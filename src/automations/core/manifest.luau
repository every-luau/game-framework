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

export type Badge = { name: string, description: string, icon: string?, enabled: boolean }

export type Channel = {
	events: { string },
	title: string,
	text: string,
	message: string?,
	color: number?,
	username: string?,
	avatar: string?,
	image: string?,
}

export type Config = {
	description: string?,
	value: any,
	live: boolean?,
}

export type Creator = { user: number?, group: number? }

export type Manifest = {
	env: string,
	universe: number,
	universes: { [string]: number },
	places: { [string]: number },
	env_places: { [string]: { [string]: number } },
	repository: string?,
	creator: Creator?,
	passes: { [string]: Item },
	products: { [string]: Item },
	badges: { [string]: Badge },
	use_robux: boolean,
	auto_sync: string?,
	discord: { [string]: Channel },
	configs: { [string]: Config },
	asset_paths: { string },
	outputs: { products: string, configs: string, assets: string },
}

local FILE = "cloud.toml"
local MAIN = "main"

--- What people call the game of `[experience]`.
local PROD = "prod"
local ROOT = "root"

local SECTIONS = {
	"experience", "settings", "env", "passes", "products", "badges", "configs", "assets", "outputs", "discord",
}
local ITEM_FIELDS = { "name", "description", "price", "managed_pricing", "icon", "after_publish" }
local PRODUCT_FIELDS = { "name", "description", "price", "managed_pricing", "icon", "after_publish", "gives" }

local BADGE_FIELDS = { "name", "description", "icon", "enabled" }
local CHANNEL_FIELDS = { "events", "title", "text", "message", "color", "username", "avatar", "image" }
local EVENTS = { "release", "prerelease", "rollback" }
local PLACEHOLDERS = { "game", "tag", "notes", "version", "play", "github" }

local manifest = { FILE = FILE, MAIN = MAIN, PROD = PROD, ROOT = ROOT }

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

local function read_badges(raw: { [string]: any }): { [string]: Badge }
	local badges: { [string]: Badge } = {}
	local names: { [string]: string } = {}

	for _, key in files.sorted_keys(raw) do
		check_key("badges", key)

		local where, badge = `badges.{key}`, raw[key]
		if type(badge) ~= "table" then
			fail(`{where} must be a table`)
		end

		check_fields(where, badge, BADGE_FIELDS)

		if type(badge.name) ~= "string" or badge.name == "" then
			fail(`{where} needs a name`)
		elseif names[badge.name] then
			fail(`{where} has the same name as badges.{names[badge.name]}: "{badge.name}"`)
		elseif badge.description ~= nil and type(badge.description) ~= "string" then
			fail(`{where}.description must be a string`)
		elseif badge.enabled ~= nil and type(badge.enabled) ~= "boolean" then
			fail(`{where}.enabled must be true or false`)
		elseif badge.icon ~= nil and not (type(badge.icon) == "string" and fs.isFile(badge.icon)) then
			fail(`{where}.icon: there is no file {tostring(badge.icon)}`)
		end

		names[badge.name] = key
		badges[key] = {
			name = badge.name,
			description = badge.description or "",
			icon = badge.icon,
			enabled = badge.enabled ~= false,
		}
	end

	return badges
end

local function read_channel(where: string, raw: any): Channel
	if type(raw) ~= "table" then
		fail(`{where} must be a table: [discord.players]`)
	end

	check_fields(where, raw, CHANNEL_FIELDS)

	for _, field in { "title", "text", "message", "color", "username", "avatar", "image" } do
		local value = raw[field]
		if value ~= nil and type(value) ~= "string" then
			fail(`{where}.{field} must be a string`)
		elseif value and string.find(value, "/api/webhooks/", 1, true) then
			fail(`{where}.{field} has the URL of a webhook, which is a secret: put it in DISCORD_WEBHOOK`)
		end

		for name in string.gmatch(value or "", "{(%w+)}") do
			if not table.find(PLACEHOLDERS, name) then
				fail(`{where}.{field} has no value for \{{name}}, only for {table.concat(PLACEHOLDERS, ", ")}`)
			end
		end
	end

	local events = if raw.events == nil then { "release" } else raw.events
	if type(events) ~= "table" or not files.is_array(events) then
		fail(`{where}.events must be a list, of {table.concat(EVENTS, ", ")}`)
	end

	for _, event in events do
		if not table.find(EVENTS, event) then
			fail(`{where}.events has "{tostring(event)}", it takes {table.concat(EVENTS, ", ")}`)
		end
	end

	local color = if raw.color then string.match(raw.color, "^#(%x%x%x%x%x%x)$") else nil
	if raw.color and not color then
		fail(`{where}.color must look like "#5865F2"`)
	end

	return {
		events = events,
		title = raw.title or "{game} {tag}",
		text = raw.text or "{notes}",
		message = raw.message,
		color = if color then tonumber(color, 16) else nil,
		username = raw.username,
		avatar = raw.avatar,
		image = raw.image,
	}
end

local function read_channels(raw: { [string]: any }): { [string]: Channel }
	local channels: { [string]: Channel } = {}

	for _, name in files.sorted_keys(raw) do
		check_key("discord", name)
		channels[name] = read_channel(`discord.{name}`, raw[name])
	end

	return channels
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

		check_fields(`configs.{key}`, config, { "value", "description", "live" })
		check_value(`configs.{key}.value`, config.value)

		if config.live ~= nil and type(config.live) ~= "boolean" then
			fail(`configs.{key}.live must be true or false`)
		end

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

	local settings = raw.settings or {}
	check_fields("settings", settings, { "use_robux", "auto_sync" })

	if settings.use_robux ~= nil and type(settings.use_robux) ~= "boolean" then
		fail("settings.use_robux must be true or false")
	end

	local universes: { [string]: number } = { [MAIN] = experience.universe or 0 }
	local places = { [MAIN] = read_places("experience.places", experience.places) }

	for name, options in raw.env or {} do
		check_key("env", name)
		check_fields(`env.{name}`, options, { "universe", "places" })
		universes[name] = options.universe or 0
		places[name] = read_places(`env.{name}.places`, options.places)
	end

	for name, universe in universes do
		if not is_id(universe) then
			fail(`the universe of {name} must be a whole number`)
		end
	end

	local chosen = if env == PROD and not universes[PROD] then MAIN else env or MAIN
	if not universes[chosen] then
		local known = files.sorted_keys(universes)
		known[table.find(known, MAIN) :: number] = PROD
		fail(`there is no [env.{chosen}], only {table.concat(known, ", ")}`)
	end

	local auto_sync = if settings.auto_sync == true then chosen else settings.auto_sync
	if auto_sync == PROD and not universes[PROD] then
		auto_sync = MAIN
	end

	if auto_sync == false then
		auto_sync = nil
	elseif auto_sync ~= nil and (type(auto_sync) ~= "string" or not universes[auto_sync]) then
		fail('settings.auto_sync must be true, false or the name of an environment, like "test"')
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
		env_places = places,
		repository = repository,
		creator = read_creator(experience.creator),
		passes = read_items("passes", raw.passes or {}, ITEM_FIELDS, places[chosen]),
		products = read_items("products", raw.products or {}, PRODUCT_FIELDS, places[chosen]),
		badges = read_badges(raw.badges or {}),
		use_robux = settings.use_robux == true,
		auto_sync = auto_sync,
		discord = read_channels(raw.discord or {}),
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
