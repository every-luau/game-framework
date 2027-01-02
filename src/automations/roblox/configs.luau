--!strict
--- Experience configs. Roblox keeps a draft, shared with the Creator Hub, next to
--- the published values.

local client = require("./client")
local files = require("../core/files")

export type Values = { [string]: any }
export type State = { published: Values, draft: Values?, hash: string? }
export type Change = { key: string, before: any, after: any }

local PATH = "/creator-configs-public-api/v1/configs/universes/%d/repositories/InExperienceConfig"

local configs = {}

function configs.diff(before: Values, after: Values): { Change }
	local keys: { [string]: boolean } = {}
	for key in before do
		keys[key] = true
	end
	for key in after do
		keys[key] = true
	end

	local changes = {}
	for _, key in files.sorted_keys(keys) do
		if not files.equals(before[key], after[key]) then
			table.insert(changes, { key = key, before = before[key], after = after[key] })
		end
	end

	return changes
end

function configs.read(send: client.Client, universe: number): State
	local path = string.format(PATH, universe)
	local published = send({ method = "GET", path = path, missing_ok = true })
	local draft = send({ method = "GET", path = `{path}/draft`, missing_ok = true })
	local state: State = { published = (published and published.entries) or {} }

	-- A draft equal to what is published is only a leftover.
	if draft and #configs.diff(state.published, draft.entries or {}) > 0 then
		state.draft = draft.entries or {}
		state.hash = draft.draftHash
	end

	return state
end

--- Replaces the draft, and returns its hash.
function configs.stage(send: client.Client, universe: number, values: Values): string
	local path = `{string.format(PATH, universe)}/draft:overwrite`
	local draft = send({ method = "PUT", path = path, json = { entries = values } })
	return draft.draftHash or error("Roblox answered without the hash of the draft, publish it on the Creator Hub", 0)
end

function configs.publish(send: client.Client, universe: number, hash: string, message: string, gradual: boolean)
	send({
		method = "POST",
		path = `{string.format(PATH, universe)}/publish`,
		json = {
			draftHash = hash,
			message = message,
			deploymentStrategy = if gradual then "GradualRollout" else "Immediate",
		},
	})
end

return configs
