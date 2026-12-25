--!strict
--- Game passes and developer products. Both APIs take the same fields, and
--- neither can delete: the nearest thing is to take an item off sale.

local fs = require("@lune/fs")

local client = require("./client")
local files = require("../core/files")
local manifest = require("../core/manifest")

export type Kind = "passes" | "products"
export type Remote = { id: number, name: string, description: string, price: number?, managed_pricing: boolean }

type Api = { path: string, list: string, id: string }

local APIS: { [Kind]: Api } = {
	passes = { path = "/game-passes/v1/universes/%d/game-passes", list = "gamePasses", id = "gamePassId" },
	products = {
		path = "/developer-products/v2/universes/%d/developer-products",
		list = "developerProducts",
		id = "productId",
	},
}

local MIMES: { [string]: string } = { png = "image/png", jpg = "image/jpeg", jpeg = "image/jpeg", bmp = "image/bmp", tga = "image/tga" }

local commerce = {}

local function read(kind: Kind, raw: any): Remote
	local id = tonumber(raw[APIS[kind].id])
	if not id then
		error(`Roblox answered without an id for one of the {kind}`, 0)
	end

	local info = raw.priceInformation
	return {
		id = id,
		name = raw.name or "",
		description = raw.description or "",
		price = if raw.isForSale and info then tonumber(info.defaultPriceInRobux) else nil,
		managed_pricing = raw.isManagedPricingEnabled == true,
	}
end

function commerce.list(send: client.Client, universe: number, kind: Kind): { Remote }
	local api = APIS[kind]
	local items = {}
	local token: string? = nil

	repeat
		local query: { [string]: string } = { pageSize = "50" }
		if token then
			query.pageToken = token
		end

		local page = send({ method = "GET", path = `{string.format(api.path, universe)}/creator`, query = query })
		for _, raw in page[api.list] or {} do
			table.insert(items, read(kind, raw))
		end

		token = page.nextPageToken
	until not token or token == ""

	return items
end

--- Whether Roblox already shows the item the way cloud.toml has it.
function commerce.matches(remote: Remote, item: manifest.Item): boolean
	return remote.name == item.name
		and remote.description == item.description
		and remote.price == item.price
		and remote.managed_pricing == item.managed_pricing
end

local function form(item: manifest.Item, send_icon: boolean): { client.Part }
	local parts: { client.Part } = {
		{ name = "name", value = item.name },
		{ name = "description", value = item.description },
		{ name = "isForSale", value = tostring(item.price ~= nil) },
		{ name = "isManagedPricingEnabled", value = tostring(item.managed_pricing) },
	}

	if item.price then
		table.insert(parts, { name = "price", value = tostring(item.price) })
	end

	if item.icon and send_icon then
		local extension = files.extension(item.icon)
		local mime = MIMES[extension]
		if not mime then
			error(`{item.icon} is not a png, jpg, bmp or tga image`, 0)
		end

		table.insert(parts, {
			name = "imageFile",
			value = fs.readFile(item.icon),
			file = `icon.{extension}`,
			mime = mime,
		})
	end

	return parts
end

function commerce.create(send: client.Client, universe: number, kind: Kind, item: manifest.Item): number
	local path = string.format(APIS[kind].path, universe)
	return read(kind, send({ method = "POST", path = path, form = form(item, true) })).id
end

function commerce.update(
	send: client.Client,
	universe: number,
	kind: Kind,
	id: number,
	item: manifest.Item,
	send_icon: boolean
)
	local path = `{string.format(APIS[kind].path, universe)}/{id}`
	send({ method = "PATCH", path = path, form = form(item, send_icon) })
end

function commerce.take_off_sale(send: client.Client, universe: number, kind: Kind, id: number)
	local path = `{string.format(APIS[kind].path, universe)}/{id}`
	send({ method = "PATCH", path = path, form = { { name = "isForSale", value = "false" } } })
end

return commerce
