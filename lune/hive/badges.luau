--!strict
--- Badges, through the legacy badge endpoints. There is no v2 Open Cloud badge
--- API; these accept an Open Cloud key and are what production tooling uses.
---
--- Creating a badge is not free: five per game per 24 hours, then 100 Robux
--- each. That is why retire-and-reuse matters more here than for game passes.

local Http = require("../common/http")
local Types = require("./types")

type Badge = Types.Badge

local LEGACY = "https://apis.roblox.com/legacy-badges/v1"
local PUBLISH = "https://apis.roblox.com/legacy-publish/v1"
local PUBLIC = "https://badges.roblox.com/v1"
local PAGE_SIZE = 100

export type Listed = { id: number, name: string }

local Badges = {}

Badges.kind = "badges" :: Types.Kind
Badges.label = "badge"

function Badges.list(http: Http.Http, universeId: number): { Listed }
	local listed: { Listed } = {}
	local cursor: string? = nil

	repeat
		local url = `{PUBLIC}/universes/{universeId}/badges?limit={PAGE_SIZE}&sortOrder=Asc`
		if cursor then
			url ..= `&cursor={cursor}`
		end

		local page = http:request("GET", url) :: {
			data: { { id: number, name: string } }?,
			nextPageCursor: string?,
		}

		local batch = page.data

		if batch then
			for _, badge in batch do
				table.insert(listed, { id = badge.id, name = badge.name })
			end
		end

		cursor = page.nextPageCursor
	until cursor == nil or cursor == ""

	return listed
end

function Badges.create(http: Http.Http, universeId: number, badge: Badge): number
	if not badge.icon then
		error(`badge "{badge.name}" needs an icon; set "icon" in the manifest`, 0)
	end

	local created = http:request(
		"POST",
		`{LEGACY}/universes/{universeId}/badges`,
		{
			multipart = {
				{ name = "Files", file = badge.icon, filename = "icon.png", contentType = "image/png" },
				{ name = "name", value = badge.name },
				{ name = "description", value = badge.description },
				-- Spend from the group or user balance, and refuse to spend Robux:
				-- past the free daily allowance this fails loudly instead of billing.
				{ name = "paymentSourceType", value = 2 },
				{ name = "expectedCost", value = 0 },
				{ name = "isActive", value = badge.isActive ~= false },
			},
		}
	) :: { id: number }

	return created.id
end

function Badges.update(http: Http.Http, universeId: number, id: number, badge: Badge)
	http:request(
		"PATCH",
		`{LEGACY}/badges/{id}`,
		{
			json = {
				name = badge.name,
				description = badge.description,
				enabled = badge.isActive ~= false,
			},
		}
	)

	if badge.icon then
		http:request(
			"POST",
			`{PUBLISH}/badges/{id}/icon`,
			{
				multipart = { { name = "Files", file = badge.icon, filename = "icon.png", contentType = "image/png" } },
			}
		)
	end
end

--- Badges cannot be deleted either, and they cost Robux to make, so a retired
--- badge is disabled and parked under a reusable name.
function Badges.retire(http: Http.Http, universeId: number, id: number, name: string)
	http:request(
		"PATCH",
		`{LEGACY}/badges/{id}`,
		{
			json = {
				name = name,
				description = "Retired. Reused automatically by `lpm run products sync`.",
				enabled = false,
			},
		}
	)
end

return Badges
