--!strict
--- Images, sounds, videos and models, with the Assets API. Only a model takes new
--- content at the same id. Nothing can be deleted, only archived.

local fs = require("@lune/fs")
local serde = require("@lune/serde")

local client = require("./client")
local files = require("../core/files")
local manifest = require("../core/manifest")
local operations = require("./operations")

type Format = { kind: string, mime: string }

local FORMATS: { [string]: Format } = {
	png = { kind = "Image", mime = "image/png" },
	jpg = { kind = "Image", mime = "image/jpeg" },
	jpeg = { kind = "Image", mime = "image/jpeg" },
	bmp = { kind = "Image", mime = "image/bmp" },
	tga = { kind = "Image", mime = "image/tga" },
	mp3 = { kind = "Audio", mime = "audio/mpeg" },
	ogg = { kind = "Audio", mime = "audio/ogg" },
	wav = { kind = "Audio", mime = "audio/wav" },
	flac = { kind = "Audio", mime = "audio/flac" },
	mp4 = { kind = "Video", mime = "video/mp4" },
	mov = { kind = "Video", mime = "video/mov" },
	fbx = { kind = "Model", mime = "model/fbx" },
	rbxm = { kind = "Model", mime = "model/x-rbxm" },
	rbxmx = { kind = "Model", mime = "model/x-rbxm" },
}

local LONGEST_NAME = 50

local assets = {}

function assets.kind_of(path: string): string?
	local format = FORMATS[files.extension(path)]
	return if format then format.kind else nil
end

function assets.can_update(kind: string?): boolean
	return kind == "Model"
end

local function upload(send: client.Client, path: string, method: "POST" | "PATCH", url: string, request: any): number?
	local format = FORMATS[files.extension(path)]
	local operation = send({
		method = method,
		path = url,
		form = {
			{ name = "request", value = serde.encode("json", request), mime = "application/json" },
			{ name = "fileContent", value = fs.readFile(path), file = `file.{files.extension(path)}`, mime = format.mime },
		},
	})

	return tonumber(operations.finish(send, path, operation).assetId)
end

function assets.create(send: client.Client, path: string, creator: manifest.Creator): number
	local id = upload(send, path, "POST", "/assets/v1/assets", {
		assetType = assets.kind_of(path),
		displayName = string.sub(string.match(path, "([^/]+)%.[^./]+$") or path, 1, LONGEST_NAME),
		description = "",
		creationContext = {
			creator = if creator.group then { groupId = tostring(creator.group) } else { userId = tostring(creator.user) },
		},
	})

	return id or error(`{path}: Roblox answered without an id`, 0)
end

function assets.update(send: client.Client, path: string, id: number)
	upload(send, path, "PATCH", `/assets/v1/assets/{id}`, { assetType = assets.kind_of(path), assetId = tostring(id) })
end

function assets.archive(send: client.Client, id: number)
	send({ method = "POST", path = `/assets/v1/assets/{id}:archive`, json = {} })
end

return assets
