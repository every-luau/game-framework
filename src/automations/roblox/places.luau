--!strict

local net = require("@lune/net")
local serde = require("@lune/serde")

local client = require("./client")
local files = require("../core/files")
local manifest = require("../core/manifest")
local operations = require("./operations")

local HISTORY = "/place-version-history-api/v1/%d/history"

export type Version = { number: number, created: string }
export type Target = { name: string, id: number, root: boolean }

local places = {}

function places.root(send: client.Client, universe: number): number
	local answer = send({ method = "GET", path = `/cloud/v2/universes/{universe}` })
	local id = tonumber(string.match(answer.rootPlace or "", "/places/(%d+)$"))

	return id or error(`Roblox answered without the root place of {universe}`, 0)
end

--[=[
	@within places
	@function targets
	@param send Client
	@param wanted Manifest
	@return { Target }

	Every place that gets the code: the ones of `places`, or only the root place when
	there are none.
]=]
function places.targets(send: client.Client, wanted: manifest.Manifest): { Target }
	local root = places.root(send, wanted.universe)
	if next(wanted.places) == nil then
		if wanted.env ~= manifest.MAIN and next(manifest.load().places) ~= nil then
			error(`{manifest.FILE}: env.{wanted.env} needs places too, with the same names as the game`, 0)
		end

		return { { name = manifest.ROOT, id = root, root = true } }
	end

	local found, has_root = {}, false
	for _, name in files.sorted_keys(wanted.places) do
		local id = wanted.places[name]
		has_root = has_root or id == root
		table.insert(found, { name = name, id = id, root = id == root })
	end

	if not has_root then
		error(`{manifest.FILE}: the places of {wanted.env} need the one where players start, {root}, with a name such as lobby`, 0)
	end

	return found
end

--[=[
	@within places
	@function pick
	@param targets { Target }
	@param names { string }
	@return { Target }
]=]
function places.pick(targets: { Target }, names: { string }): { Target }
	local picked = {}
	for _, name in names do
		local found: Target? = nil
		local known = {}

		for _, target in targets do
			table.insert(known, target.name)
			if target.name == name or (target.root and name == manifest.ROOT) then
				found = target
			end
		end

		table.insert(picked, found or error(`there is no place called {name}, only {table.concat(known, ", ")}`, 0))
	end

	return picked
end

function places.name(send: client.Client, universe: number): string
	return send({ method = "GET", path = `/cloud/v2/universes/{universe}` }).displayName or ""
end

local function newest_version(send: client.Client, place: number, published: boolean): number
	local path = string.format(HISTORY, place)
	local newest = 0
	local cursor: string? = nil

	repeat
		local query: { [string]: string } = { pageSize = "50" }

		if published then
			query.isPublished = "true"
		end

		if cursor then
			query.cursor = cursor
		end

		local page = send({ method = "GET", path = path, query = query })
		local first: number?, last: number? = nil, nil

		for _, raw in page.placeVersions or {} do
			local version = tonumber(raw.version)
			if not version then
				error(`Roblox answered without the number of a version of the place {place}`, 0)
			end

			first = first or version
			last = version

			if not published or raw.isPublished ~= false then
				newest = math.max(newest, version)
			end
		end

		local newest_first = first ~= nil and last ~= nil and first > last
		cursor = if page.hasMore and not newest_first then page.nextCursor else nil
	until not cursor or cursor == ""

	return newest
end

function places.published_version(send: client.Client, place: number): number
	return newest_version(send, place, true)
end

--[=[
	@within places
	@function location
	@param send Client
	@param place number
	@param wanted number? -- a version, or the last save
	@return string

	Where to download the place. Without `wanted`, it is the last save of the place, published or not: what the Publish
	button of Studio would send. The last published version would put unpublished work
	out of sight.
]=]
function places.location(send: client.Client, place: number, wanted: number?): string
	local version = wanted or newest_version(send, place, false)
	local answer = send({ method = "GET", path = `/asset-delivery-api/v1/assetId/{place}/version/{version}` })

	return answer.location or error(`Roblox gave no file for version {version} of the place {place}`, 0)
end

--[=[
	@within places
	@function published
	@param send Client
	@param place number
	@return { Version } -- the last 50 at most, newest first
]=]
function places.published(send: client.Client, place: number): { Version }
	local versions: { Version } = {}
	local page = send({
		method = "GET",
		path = `/assets/v1/assets/{place}/versions`,
		query = { maxPageSize = "50", filter = "published == true" },
	})

	for _, raw in page.assetVersions or {} do
		local number = tonumber(string.match(raw.path or "", "/versions/(%d+)$"))
		if number then
			table.insert(versions, { number = number, created = raw.createTime or "" })
		end
	end

	table.sort(versions, function(left: Version, right: Version)
		return left.number > right.number
	end)

	return versions
end

function places.download(send: client.Client, place: number, wanted: number?): string
	local response = net.request(places.location(send, place, wanted))
	if not response.ok then
		error(`the download of the place {place} failed with {response.statusCode}`, 0)
	end

	return response.body
end

--[=[
	@within places
	@function publish
	@param send Client
	@param place number
	@param content string -- a .rbxl
	@return number -- the version it became
]=]
function places.publish(send: client.Client, place: number, content: string): number
	local request = { assetType = "Place", assetId = place, published = true }
	local operation = send({
		method = "PATCH",
		path = `/assets/v1/assets/{place}`,
		form = {
			{ name = "request", value = serde.encode("json", request), mime = "application/json" },
			{ name = "fileContent", value = content, file = "game.rbxl", mime = "application/octet-stream" },
		},
	})

	local response = operations.finish(send, `the place {place}`, operation)
	return tonumber(response.revisionId) or error(`Roblox published the place {place} without saying its version`, 0)
end

return places
