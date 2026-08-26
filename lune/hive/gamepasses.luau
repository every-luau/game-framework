--!strict
--- Game passes, through the Open Cloud game-passes v1 API.
--- https://create.roblox.com/docs/cloud/api/game-passes

local Http = require("../common/http")
local Types = require("./types")

type GamePass = Types.GamePass

local BASE = "https://apis.roblox.com/game-passes/v1"
local PAGE_SIZE = 100

export type Listed = { id: number, name: string }

local GamePasses = {}

GamePasses.kind = "gamePasses" :: Types.Kind
GamePasses.label = "game pass"

function GamePasses.list(http: Http.Http, universeId: number): { Listed }
	local listed: { Listed } = {}
	local pageToken: string? = nil

	repeat
		local url = `{BASE}/universes/{universeId}/game-passes/creator?pageSize={PAGE_SIZE}`
		if pageToken then
			url ..= `&pageToken={pageToken}`
		end

		local page = http:request("GET", url) :: {
			gamePasses: { { gamePassId: number, name: string } }?,
			nextPageToken: string?,
		}

		local batch = page.gamePasses

		if batch then
			for _, pass in batch do
				table.insert(listed, { id = pass.gamePassId, name = pass.name })
			end
		end

		pageToken = page.nextPageToken
	until pageToken == nil or pageToken == ""

	return listed
end

local function parts(pass: GamePass): { Http.Part }
	local encoded: { Http.Part } = {
		{ name = "name", value = pass.name },
		{ name = "description", value = pass.description },
		{ name = "price", value = pass.price },
		{ name = "isForSale", value = pass.isForSale },
	}

	if pass.icon then
		table.insert(encoded, { name = "imageFile", file = pass.icon, contentType = "image/png" })
	end

	return encoded
end

function GamePasses.create(http: Http.Http, universeId: number, pass: GamePass): number
	local created = http:request(
		"POST",
		`{BASE}/universes/{universeId}/game-passes`,
		{
			multipart = parts(pass),
		}
	) :: { gamePassId: number }

	return created.gamePassId
end

function GamePasses.update(http: Http.Http, universeId: number, id: number, pass: GamePass)
	http:request("PATCH", `{BASE}/universes/{universeId}/game-passes/{id}`, { multipart = parts(pass) })
end

--- Roblox never deletes a game pass, so retiring means taking it off sale and
--- renaming it to a slot this tool can hand out again later.
function GamePasses.retire(http: Http.Http, universeId: number, id: number, name: string)
	http:request(
		"PATCH",
		`{BASE}/universes/{universeId}/game-passes/{id}`,
		{
			multipart = {
				{ name = "name", value = name },
				{ name = "description", value = "Retired. Reused automatically by `lpm run products sync`." },
				{ name = "isForSale", value = false },
			},
		}
	)
end

return GamePasses
