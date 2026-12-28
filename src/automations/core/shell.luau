--!strict

local process = require("@lune/process")
local stdio = require("@lune/stdio")

local shell = {}

--[=[
	@within shell
	@function run
	@param program string
	@param arguments { string }
	@param env { [string]: string }?

	Shows what the program says, and fails when it does.
]=]
function shell.run(program: string, arguments: { string }, env: { [string]: string }?)
	if not process.exec(program, arguments, { stdio = "forward", env = env }).ok then
		error(`{program} {table.concat(arguments, " ")} failed`, 0)
	end
end

function shell.lune(script: string, ...: string)
	shell.run("lune", { "run", script, ... })
end

function shell.arguments(): { string }
	local found = {}
	for _, argument in process.args do
		if argument ~= "--" then
			table.insert(found, argument)
		end
	end

	return found
end

--[=[
	@within shell
	@function main
	@param body () -> ()

	Runs a command, and prints only the message when it fails.
]=]
function shell.main(body: () -> ())
	local ok, why = pcall(body)
	if not ok then
		stdio.ewrite(`{why}\n`)
		process.exit(1)
	end
end

return shell
