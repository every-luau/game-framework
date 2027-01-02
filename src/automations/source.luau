--!strict
--- What the plugins of Studio ask to this project while `embr dev` runs:
---
---   /find, /open   the file of a script, in your editor, for Explora and Loggy
---   /project       what this project is, so every-plugin knows the place is its own
---   /tree          what is in the game, as types for the code, see core/tree
---   /new           a new feature, the same as `embr run new`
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
local studio = require("./core/studio")
local tree = require("./core/tree")

local FIRST_PORT = 34893
local PORTS = 4
local SOURCEMAP = tree.SOURCEMAP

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

local function answer_source(question: string, asked: any): Answer
	if type(asked.path) ~= "string" then
		return { status = 400, body = "path is missing" }
	end

	local file = find(asked.path)
	if not file then
		-- a file made since the last sourcemap
		pcall(tree.write_sourcemap)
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

local function answer_studio(question: string, asked: any): Answer
	local ok, result = pcall(studio[question], asked)
	if not ok then
		return { status = 400, body = tostring(result) }
	end

	if question == "/new" and result.file then
		open(result.file, 1)
	end

	return { status = 200, body = serde.encode("json", result) }
end

local function answer(request: net.ServeRequest): Answer
	-- a web page cannot send this header without asking first, and nothing here says yes
	local question = request.path
	local is_source = question == "/find" or question == "/open"

	if
		request.method ~= "POST"
		or not (is_source or studio[question])
		or request.headers["x-every-source"] ~= "1"
	then
		return { status = 404, body = "" }
	end

	local ok, asked = pcall(serde.decode, "json", request.body)
	if not ok or type(asked) ~= "table" then
		return { status = 400, body = "the body is not JSON" }
	end

	return if is_source then answer_source(question, asked) else answer_studio(question, asked)
end

local function listen(): number?
	for port = FIRST_PORT, FIRST_PORT + PORTS - 1 do
		if pcall(net.serve, port, answer) then
			return port
		end
	end

	return nil
end

-- cleaning deleted it, and the editor needs it
local is_written, problem = pcall(tree.write_sourcemap)
if not is_written then
	print(problem)
end

local port = listen()
if port then
	print(`the plugins of Studio can talk to this project (port {port})`)
else
	print(`{PORTS} projects are already served, so the plugins of Studio will not find this one`)
end
