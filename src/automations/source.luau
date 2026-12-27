--!strict
--- Opens the file of a script in your editor, when Explora or Loggy asks for it.
--- `embr dev` runs it.
---
--- It listens on this computer only, and opens nothing but the files of
--- `sourcemap.json`. The editor is VS Code. Set EVERY_EDITOR to the command
--- of another one: `cursor`, `windsurf`, `zed`.
---
--- Run by lune, never by larvae and never in the game, so this is plain Luau.

local fs = require("@lune/fs")
local net = require("@lune/net")
local process = require("@lune/process")
local serde = require("@lune/serde")

local map = require("./core/map")

local FIRST_PORT = 34893
local PORTS = 4
local SOURCEMAP = "sourcemap.json"

type Answer = { status: number, body: string }

local function find(path: string): string?
	if not fs.isFile(SOURCEMAP) then
		return nil
	end

	return map.find(serde.decode("json", fs.readFile(SOURCEMAP)), path)
end

local function get_editor(): string
	local editor = process.env.EVERY_EDITOR
	if editor then
		return editor
	end

	-- the installer of VS Code can leave it out of the PATH
	for _, folder in { process.env.LOCALAPPDATA and `{process.env.LOCALAPPDATA}/Programs`, process.env.ProgramFiles } do
		local command = `{folder}/Microsoft VS Code/bin/code.cmd`
		if fs.isFile(command) then
			return command
		end
	end

	return "code"
end

local function open(file: string, line: number): boolean
	local editor = get_editor()
	local place = `{file}:{line}`
	local params = if string.find(editor, "zed") then { place } else { "--goto", place }

	local ok, result = pcall(process.exec, editor, params)
	return ok and result.ok
end

local function answer(request: net.ServeRequest): Answer
	-- a web page cannot send this header without asking first, and nothing here says yes
	local question = request.path
	local is_known = question == "/find" or question == "/open"

	if request.method ~= "POST" or not is_known or request.headers["x-every-source"] ~= "1" then
		return { status = 404, body = "" }
	end

	local ok, asked = pcall(serde.decode, "json", request.body)
	if not ok or type(asked) ~= "table" or type(asked.path) ~= "string" then
		return { status = 400, body = "path is missing" }
	end

	local file = find(asked.path)
	if not file then
		-- a file made since the last sourcemap
		process.exec("rogen", { "sourcemap", "-o", SOURCEMAP })
		file = find(asked.path)
	end

	if not file then
		return { status = 404, body = "not a script of this project" }
	end

	if question == "/find" then
		return { status = 200, body = file }
	end

	local line = math.max(1, math.floor(tonumber(asked.line) or 1))
	if not open(file, line) then
		print(`could not run {get_editor()}: set EVERY_EDITOR to the command of your editor`)
		return { status = 500, body = "the editor did not start" }
	end

	print(`opened {file}:{line}`)

	return { status = 200, body = file }
end

local function listen(): number?
	for port = FIRST_PORT, FIRST_PORT + PORTS - 1 do
		if pcall(net.serve, port, answer) then
			return port
		end
	end

	return nil
end

local port = listen()
if port then
	print(`Explora and Loggy open the files of this project (port {port})`)
else
	print(`{PORTS} projects are already served, so Explora and Loggy will not open the files of this one`)
end
