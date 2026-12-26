--!strict
--- Requests to Open Cloud, with retries.

local net = require("@lune/net")
local serde = require("@lune/serde")
local task = require("@lune/task")

export type Request = {
	method: "GET" | "PUT" | "POST" | "PATCH",
	path: string,
	host: string?,
	query: { [string]: string }?,
	json: any?,
	form: { Part }?,
	missing_ok: boolean?,
}

export type Part = { name: string, value: string, file: string?, mime: string? }

--- Sends a request and returns the decoded answer, or nil for a 404 with
--- `missing_ok`. The tests pass one that never leaves the computer.
export type Client = (request: Request) -> any

local BASE = "https://apis.roblox.com"
local ATTEMPTS = 5

local client = {}

local function multipart(parts: { Part }): (string, string)
	local boundary = `----cloud{math.random(1e9, 9e9)}{math.random(1e9, 9e9)}`
	local chunks = {}

	for _, part in parts do
		local file = if part.file then `; filename="{part.file}"` else ""
		local mime = if part.mime then `\r\nContent-Type: {part.mime}` else ""

		table.insert(chunks, `--{boundary}\r\nContent-Disposition: form-data; name="{part.name}"{file}{mime}\r\n\r\n`)
		table.insert(chunks, part.value)
		table.insert(chunks, "\r\n")
	end

	table.insert(chunks, `--{boundary}--\r\n`)
	return table.concat(chunks), `multipart/form-data; boundary={boundary}`
end

local function explain(status: number, body: string): string
	if status == 401 then
		return "the API key is wrong or expired"
	elseif status == 403 then
		return `the API key lacks a permission for this, or does not cover this experience: {body}`
	end

	return body
end

function client.new(api_key: string): Client
	return function(request: Request): any
		local headers = { ["x-api-key"] = api_key }
		local body: string? = nil

		if request.form then
			local text, mime = multipart(request.form)
			body = text
			headers["Content-Type"] = mime
		elseif request.json ~= nil then
			body = serde.encode("json" :: any, request.json)
			headers["Content-Type"] = "application/json"
		end

		-- A POST that timed out may have worked, and sending it again would make
		-- the item twice. Only a 429, which did nothing, is safe for it.
		local repeatable = request.method ~= "POST"

		for attempt = 1, ATTEMPTS do
			local response = net.request({
				url = (request.host or BASE) .. request.path,
				method = request.method,
				headers = headers,
				query = request.query :: any,
				body = body,
			})

			if response.ok then
				return if response.body == "" then {} else serde.decode("json", response.body)
			elseif response.statusCode == 404 and request.missing_ok then
				return nil
			end

			local busy = response.statusCode == 429 or (response.statusCode >= 500 and repeatable)
			if not busy or attempt == ATTEMPTS then
				local why = explain(response.statusCode, response.body)
				error(`{request.method} {request.path} failed with {response.statusCode}: {why}`, 0)
			end

			task.wait(2 ^ (attempt - 1))
		end

		return nil
	end
end

return client
