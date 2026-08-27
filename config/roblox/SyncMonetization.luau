--!strict

local FileSystem = require("@lune/fs")
local Net = require("@lune/net")
local Process = require("@lune/process")
local Serde = require("@lune/serde")
local Stdio = require("@lune/stdio")
local Task = require("@lune/task")

local Products = require("./Products")

local API_BASE = "https://apis.roblox.com"
local CONFIG_FOLDER = "./config/roblox"
local ENV_FILE = "./.env"
local IDS_FILE = `{CONFIG_FOLDER}/ProductIds.json`
local PLACES_FILE = `{CONFIG_FOLDER}/Places.toml`
local OUTPUT_FILE = "./addons/shared/Products.luau"
local USAGE = "usage: monetization <status|sync|generate> [dev|prod]"

type ProductDefinition = {
	Name: string,
	Description: string?,
	Price: number?,
	IsForSale: boolean?,
	IsManagedPricingEnabled: boolean?,
}
type ProductKind = "GamePasses" | "DeveloperProducts"
type ProductId = { Id: number }
type EnvironmentState = {
	GamePasses: { [string]: ProductId },
	DeveloperProducts: { [string]: ProductId },
}
type State = {
	Version: number,
	Environments: { [string]: EnvironmentState },
}
type PlaceEnvironment = { UniverseIdEnv: string, Places: { [string]: string } }
type Places = {
	GroupIdEnv: string,
	Default: string,
	StartPlace: string,
	Environments: { [string]: PlaceEnvironment },
}
type RawPlaces = {
	groupIdEnv: string?,
	default: string?,
	startPlace: string?,
	environments: {
		[string]: { universeIdEnv: string?, places: { [string]: string }? },
	}?,
}
type ResolvedEnvironment = {
	Name: string,
	UniverseId: number,
	Places: { [string]: number },
}
type Context = {
	GroupId: number,
	Default: string,
	Environments: { [string]: ResolvedEnvironment },
}
type Resource = {
	Kind: ProductKind,
	Label: string,
	Path: (number) -> string,
}
type RemoteResource = {
	name: string,
	description: string?,
	isForSale: boolean?,
	price: number?,
	priceInformation: { defaultPriceInRobux: number? }?,
	isManagedPricingEnabled: boolean?,
	gamePassId: number?,
	productId: number?,
}
type ResourcePage = {
	gamePasses: { RemoteResource }?,
	developerProducts: { RemoteResource }?,
	nextPageToken: string?,
}
type DesiredFields = {
	name: string?,
	description: string?,
	isForSale: boolean?,
	price: number?,
	isManagedPricingEnabled: boolean?,
}

local RESOURCES: { Resource } = {
	{
		Kind = "GamePasses",
		Label = "game pass",
		Path = function(universeId: number): string
			return `/game-passes/v1/universes/{universeId}/game-passes`
		end,
	},
	{
		Kind = "DeveloperProducts",
		Label = "developer product",
		Path = function(universeId: number): string
			return `/developer-products/v2/universes/{universeId}/developer-products`
		end,
	},
}

local MULTIPART_FIELDS = {
	"name",
	"description",
	"isForSale",
	"price",
	"isManagedPricingEnabled",
}

local function sortedKeys<T>(dictionary: { [string]: T }): { string }
	local keys = {}

	for key in dictionary do
		table.insert(keys, key)
	end

	table.sort(keys)

	return keys
end

local function readEnvironmentFile(): { [string]: string }
	local environment = {}

	if FileSystem.isFile(ENV_FILE) then
		for line in string.gmatch(FileSystem.readFile(ENV_FILE), "[^\r\n]+") do
			line = string.match(line, "^%s*(.-)%s*$") or ""

			if line == "" or string.sub(line, 1, 1) == "#" then
				continue
			end

			local key, value = string.match(line, "^([%w_]+)%s*=%s*(.*)$")

			if key and value then
				local unquoted = string.match(value, '^"(.*)"$') or string.match(value, "^'(.*)'$")
				environment[key] = unquoted or value
			end
		end
	end

	for key, value in Process.env do
		environment[key] = value
	end

	return environment
end

local Environment = readEnvironmentFile()

local function environmentNumber(variableName: string, label: string): number
	local value = Environment[variableName]
	local numberValue = if value then tonumber(value) else nil

	if not numberValue or numberValue <= 0 or numberValue % 1 ~= 0 then
		error(`{label} requires a positive integer in {variableName}`, 0)
	end

	return numberValue
end

local function readPlaces(): Places
	assert(FileSystem.isFile(PLACES_FILE), `Missing place manifest: {PLACES_FILE}`)

	local decoded = Serde.decode("toml", FileSystem.readFile(PLACES_FILE)) :: RawPlaces
	local environments = {}

	for name, environment in decoded.environments or {} do
		environments[name] = {
			UniverseIdEnv = assert(environment.universeIdEnv, `Missing universeIdEnv for {name}`),
			Places = environment.places or {},
		}
	end

	return {
		GroupIdEnv = assert(decoded.groupIdEnv, "Missing groupIdEnv in Places.toml"),
		Default = decoded.default or "dev",
		StartPlace = decoded.startPlace or "start",
		Environments = environments,
	}
end

local function resolveContext(): Context
	local places = readPlaces()
	local environments = {}

	for name, environment in places.Environments do
		local resolvedPlaces = {}

		for placeName, variableName in environment.Places do
			resolvedPlaces[placeName] = environmentNumber(variableName, `{name}.{placeName}`)
		end

		if not resolvedPlaces[places.StartPlace] then
			error(`Environment {name} has no {places.StartPlace} place`, 0)
		end

		environments[name] = {
			Name = name,
			UniverseId = environmentNumber(environment.UniverseIdEnv, `{name} universe`),
			Places = resolvedPlaces,
		}
	end

	if not environments[places.Default] then
		error(`Default environment {places.Default} is not declared`, 0)
	end

	return {
		GroupId = environmentNumber(places.GroupIdEnv, "Roblox group"),
		Default = places.Default,
		Environments = environments,
	}
end

local function emptyEnvironmentState(): EnvironmentState
	return {
		GamePasses = {},
		DeveloperProducts = {},
	}
end

local function readState(context: Context): State
	local state: State

	if FileSystem.isFile(IDS_FILE) then
		state = Serde.decode("json", FileSystem.readFile(IDS_FILE)) :: State
	else
		state = {
			Version = 1,
			Environments = {},
		}
	end

	state.Version = 1
	state.Environments = state.Environments or {}

	for environmentName in context.Environments do
		local environmentState = state.Environments[environmentName]

		if not environmentState then
			environmentState = emptyEnvironmentState()
			state.Environments[environmentName] = environmentState
		end

		environmentState.GamePasses = environmentState.GamePasses or {}
		environmentState.DeveloperProducts = environmentState.DeveloperProducts or {}
	end

	return state
end

local function writeState(state: State)
	FileSystem.writeFile(IDS_FILE, Serde.encode("json", state, true))
end

local function decodeJson(body: string): unknown
	if body == "" then
		return {}
	end

	local success, result = pcall(function()
		return Serde.decode("json", body)
	end)

	if not success then
		error(`Failed to decode Roblox response:\n{body}`, 0)
	end

	return result
end

local function request(options)
	for attempt = 1, 5 do
		local response = Net.request(options)

		if response.ok then
			return response
		end

		local shouldRetry = response.statusCode == 429 or response.statusCode >= 500

		if shouldRetry and attempt < 5 then
			local delay = 2 ^ (attempt - 1)
			warn(`Request failed with {response.statusCode}; retrying in {delay}s`)
			Task.wait(delay)
			continue
		end

		error(
			`Roblox API request failed\n`
				.. `Status: {response.statusCode} {response.statusMessage}\n`
				.. `URL: {options.url}\n`
				.. `Response: {response.body}`,
			0
		)
	end

	error("Request failed after maximum retry count", 0)
end

local function buildMultipart(fields): (string, string)
	local boundary = `----TntClicker{math.floor(os.clock() * 1000000)}{math.random(100000, 999999)}`
	local chunks = {}

	for _, fieldName in MULTIPART_FIELDS do
		local value = fields[fieldName]

		if value ~= nil then
			table.insert(chunks, `--{boundary}\r\n`)
			table.insert(chunks, `Content-Disposition: form-data; name="{fieldName}"\r\n\r\n`)
			table.insert(chunks, tostring(value))
			table.insert(chunks, "\r\n")
		end
	end

	table.insert(chunks, `--{boundary}--\r\n`)

	return table.concat(chunks), boundary
end

local function multipartRequest(apiKey: string, method: string, path: string, fields)
	local body, boundary = buildMultipart(fields)

	return request({
		url = API_BASE .. path,
		method = method,
		headers = {
			["x-api-key"] = apiKey,
			["Content-Type"] = `multipart/form-data; boundary={boundary}`,
		},
		body = body,
	})
end

local function validateDefinition(kind: ProductKind, key: string, definition: ProductDefinition)
	assert(type(definition.Name) == "string" and definition.Name ~= "", `{kind}.{key} requires a Name`)

	if definition.Price ~= nil then
		assert(
			type(definition.Price) == "number" and definition.Price > 0 and definition.Price % 1 == 0,
			`{kind}.{key} has an invalid Price`
		)
	end

	if definition.IsForSale ~= nil then
		assert(type(definition.IsForSale) == "boolean", `{kind}.{key} has an invalid IsForSale value`)
	end

	if definition.IsManagedPricingEnabled ~= nil then
		assert(
			type(definition.IsManagedPricingEnabled) == "boolean",
			`{kind}.{key} has an invalid IsManagedPricingEnabled value`
		)
	end
end

local function definitionsFor(kind: ProductKind): { [string]: ProductDefinition }
	return if kind == "GamePasses" then Products.GamePasses else Products.DeveloperProducts
end

local function idsFor(environmentState: EnvironmentState, kind: ProductKind): { [string]: ProductId }
	return if kind == "GamePasses" then environmentState.GamePasses else environmentState.DeveloperProducts
end

local function remoteId(resource: Resource, remote: RemoteResource): number
	local id = if resource.Kind == "GamePasses" then remote.gamePassId else remote.productId

	assert(type(id) == "number", `Roblox did not return an id for {resource.Kind}`)

	return id
end

local function desiredFields(definition: ProductDefinition): DesiredFields
	return {
		name = definition.Name,
		description = definition.Description,
		price = definition.Price,
		isForSale = definition.IsForSale,
		isManagedPricingEnabled = definition.IsManagedPricingEnabled,
	}
end

local function changes(remote: RemoteResource, desired: DesiredFields): DesiredFields
	local changed: DesiredFields = {}

	if remote.name ~= desired.name then
		changed.name = desired.name
	end

	if desired.description ~= nil and remote.description ~= desired.description then
		changed.description = desired.description
	end

	if desired.isForSale ~= nil and remote.isForSale ~= desired.isForSale then
		changed.isForSale = desired.isForSale
	end

	if desired.price ~= nil then
		local currentPrice = if remote.priceInformation then remote.priceInformation.defaultPriceInRobux
			else remote.price

		if currentPrice ~= desired.price then
			changed.price = desired.price
		end
	end

	if desired.isManagedPricingEnabled ~= nil and remote.isManagedPricingEnabled ~= desired.isManagedPricingEnabled then
		changed.isManagedPricingEnabled = desired.isManagedPricingEnabled
	end

	return changed
end

local function listResources(apiKey: string, resource: Resource, universeId: number): { RemoteResource }
	local listed: { RemoteResource } = {}
	local pageToken: string? = nil

	repeat
		local query = { pageSize = "50" }

		if pageToken then
			query.pageToken = pageToken
		end

		local response = request({
			url = API_BASE .. resource.Path(universeId) .. "/creator",
			headers = { ["x-api-key"] = apiKey },
			query = query,
		})
		local result = decodeJson(response.body) :: ResourcePage
		local batch = if resource.Kind == "GamePasses" then result.gamePasses else result.developerProducts

		for _, item in batch or {} do
			table.insert(listed, item)
		end

		pageToken = result.nextPageToken
	until pageToken == nil or pageToken == ""

	return listed
end

local function indexResources(resource: Resource, listed: { RemoteResource })
	local byId: { [string]: RemoteResource } = {}
	local byName: { [string]: { RemoteResource } } = {}

	for _, item in listed do
		byId[tostring(remoteId(resource, item))] = item
		byName[item.name] = byName[item.name] or {}
		table.insert(byName[item.name], item)
	end

	return byId, byName
end

local function syncResource(
	apiKey: string,
	resource: Resource,
	universeId: number,
	definitions: { [string]: ProductDefinition },
	ids: { [string]: ProductId },
	state: State
)
	local byId, byName = indexResources(resource, listResources(apiKey, resource, universeId))

	for _, key in sortedKeys(definitions) do
		local definition = definitions[key]
		validateDefinition(resource.Kind, key, definition)

		local stateEntry = ids[key]
		local remote = if stateEntry then byId[tostring(stateEntry.Id)] else nil

		if stateEntry and not remote then
			error(`{resource.Kind}.{key} points to missing id {stateEntry.Id} in universe {universeId}`, 0)
		end

		if not remote then
			local matches = byName[definition.Name] or {}

			if #matches > 1 then
				error(`Multiple {resource.Label}s named {definition.Name}; record the intended id in {IDS_FILE}`, 0)
			end

			remote = matches[1]
		end

		local desired = desiredFields(definition)

		if not remote then
			local response = multipartRequest(apiKey, "POST", resource.Path(universeId), desired)
			remote = decodeJson(response.body) :: RemoteResource
			print(`created {resource.Label} {key} ({remoteId(resource, remote)})`)
		else
			local changed = changes(remote, desired)

			if next(changed) ~= nil then
				multipartRequest(apiKey, "PATCH", `{resource.Path(universeId)}/{remoteId(resource, remote)}`, changed)
				print(`updated {resource.Label} {key} ({remoteId(resource, remote)})`)
			else
				print(`unchanged {resource.Label} {key} ({remoteId(resource, remote)})`)
			end
		end

		ids[key] = { Id = remoteId(resource, remote) }
		writeState(state)
	end
end

local function renderProductKind(
	kind: ProductKind,
	fieldName: string,
	context: Context,
	state: State,
	lines: { string }
)
	local definitions = definitionsFor(kind)
	local idsName = if kind == "GamePasses" then "gamePassIds" else "productIds"

	table.insert(lines, `local {idsName} = \{`)

	for _, key in sortedKeys(definitions) do
		table.insert(lines, `\t[{string.format("%q", key)}] = \{`)

		for _, environmentName in sortedKeys(context.Environments) do
			local id = idsFor(state.Environments[environmentName], kind)[key]
			table.insert(lines, `\t\t{environmentName} = {if id then id.Id else 0},`)
		end

		table.insert(lines, "\t},")
	end

	table.insert(lines, "}")
	table.insert(lines, "")
	table.insert(lines, `local {fieldName} = \{`)

	for _, key in sortedKeys(definitions) do
		table.insert(lines, `\t[{string.format("%q", key)}] = {idsName}[{string.format("%q", key)}][environment] or 0,`)
	end

	table.insert(lines, "}")
	table.insert(lines, "")
end

local function generateModule(context: Context, state: State)
	local lines = {
		"--!strict",
		"-- Generated by config/roblox/SyncMonetization.luau. Do not edit by hand;",
		"-- edit config/roblox/Products.luau or ProductIds.json and regenerate.",
		"",
		"local UNIVERSES: { [number]: string } = {",
	}

	for _, environmentName in sortedKeys(context.Environments) do
		local universeId = context.Environments[environmentName].UniverseId
		table.insert(lines, `\t[{universeId}] = "{environmentName}",`)
	end

	table.insert(lines, "}")
	table.insert(lines, "")
	table.insert(lines, `local environment = UNIVERSES[game.GameId] or "{context.Default}"`)
	table.insert(lines, "")

	renderProductKind("GamePasses", "GamePasses", context, state, lines)
	renderProductKind("DeveloperProducts", "Products", context, state, lines)

	table.insert(lines, "return table.freeze({")
	table.insert(lines, "\tenvironment = environment,")
	table.insert(lines, "\tGamePasses = table.freeze(GamePasses),")
	table.insert(lines, "\tProducts = table.freeze(Products),")
	table.insert(lines, "})")
	table.insert(lines, "")

	FileSystem.writeFile(OUTPUT_FILE, table.concat(lines, "\n"))
	print(`wrote {OUTPUT_FILE}`)
end

local function resolveEnvironment(context: Context, requested: string?): ResolvedEnvironment
	local name = requested or context.Default
	local environment = context.Environments[name]

	if not environment then
		error(`Unknown environment {name}; expected {table.concat(sortedKeys(context.Environments), ", ")}`, 0)
	end

	return environment
end

local function status(context: Context, state: State, requested: string?)
	local environment = resolveEnvironment(context, requested)
	local startPlace = environment.Places.start

	print(`{environment.Name}: group {context.GroupId}, universe {environment.UniverseId}, place {startPlace}`)

	for _, resource in RESOURCES do
		for _, key in sortedKeys(definitionsFor(resource.Kind)) do
			local entry = idsFor(state.Environments[environment.Name], resource.Kind)[key]
			local action = if entry then `known id {entry.Id}` else "create or adopt by name"
			print(`  {resource.Label} {key}: {action}`)
		end
	end
end

local function sync(context: Context, state: State, requested: string?)
	local environment = resolveEnvironment(context, requested)
	local apiKey = Environment.ROBLOX_API_KEY

	if not apiKey or apiKey == "" then
		error("ROBLOX_API_KEY is missing from the process environment or .env", 0)
	end

	print(`syncing {environment.Name} universe {environment.UniverseId} in group {context.GroupId}`)

	for _, resource in RESOURCES do
		syncResource(
			apiKey,
			resource,
			environment.UniverseId,
			definitionsFor(resource.Kind),
			idsFor(state.Environments[environment.Name], resource.Kind),
			state
		)
	end

	generateModule(context, state)
end

local function dispatch()
	local command = Process.args[1]
	local context = resolveContext()
	local state = readState(context)

	if command == "status" then
		status(context, state, Process.args[2])
	elseif command == "sync" then
		sync(context, state, Process.args[2])
	elseif command == "generate" then
		generateModule(context, state)
	else
		error(USAGE, 0)
	end
end

local success, failure = pcall(dispatch)

if not success then
	Stdio.ewrite(tostring(failure) .. "\n")
	Process.exit(1)
end
