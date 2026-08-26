--!strict
--- The Open Cloud calls both resources share: a key on every request, and
--- multipart bodies, which Lune has no helper for.

local fs = require("@lune/fs")
local net = require("@lune/net")
local serde = require("@lune/serde")

export type Part = {
	name: string,
	value: (string | number | boolean)?,
	--- Set to send this part as a file; `value` is then ignored.
	file: string?,
	filename: string?,
	contentType: string?,
}

local Http = {}
Http.__index = Http

export type Http = typeof(setmetatable({}::{ key: string }, Http))

function Http.new(key: string): Http
	return setmetatable({ key = key }, Http)
end

local function encodeMultipart(parts: { Part }): (string, string)
	local boundary = `----lune{os.time()}{math.random(100000, 999999)}`
	local chunks: { string } = {}

	for _, part in parts do
		if part.file then
			if not fs.isFile(part.file) then
				error(`icon not found: {part.file}`, 0)
			end

			local filename = part.filename or string.match(part.file, "[^/\\]+$") or "icon.png"

			table.insert(chunks, `--{boundary}\r\n`)
			table.insert(chunks, `content-disposition: form-data; name="{part.name}"; filename="{filename}"\r\n`)
			table.insert(chunks, `content-type: {part.contentType or "application/octet-stream"}\r\n\r\n`)
			table.insert(chunks, fs.readFile(part.file))
			table.insert(chunks, "\r\n")
		elseif part.value ~= nil then
			table.insert(chunks, `--{boundary}\r\n`)
			table.insert(chunks, `content-disposition: form-data; name="{part.name}"\r\n\r\n`)
			table.insert(chunks, tostring(part.value))
			table.insert(chunks, "\r\n")
		end
	end

	table.insert(chunks, `--{boundary}--\r\n`)

	return table.concat(chunks), boundary
end

type Options = { multipart: { Part }?, json: { [string]: unknown }? }

function Http.request(self: Http, method: "GET" | "POST" | "PATCH", url: string, options: Options?): unknown
	local headers: net.HttpHeaderMap = { ["x-api-key"] = self.key }
	local body: string? = nil

	if options and options.multipart then
		local encoded, boundary = encodeMultipart(options.multipart)
		body = encoded
		headers["content-type"] = `multipart/form-data; boundary={boundary}`
	elseif options and options.json then
		body = serde.encode("json", options.json)
		headers["content-type"] = "application/json"
	end

	local response = net.request({ url = url, method = method, headers = headers, body = body })

	if not response.ok then
		error(`{method} {url} failed: {response.statusCode} {response.statusMessage}\n{response.body}`, 0)
	end

	if #response.body == 0 then
		return nil
	end

	return serde.decode("json", response.body)
end

return Http
