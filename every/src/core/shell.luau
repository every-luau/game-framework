--!strict

local process = require("@lune/process")
local stdio = require("@lune/stdio")

export type Options = { cwd: string?, env: { [string]: string }? }
export type Result = { ok: boolean, out: string, err: string }

local shell = {}

--- Runs a program and gives back what it said. One that is not installed is not `ok`.
function shell.try(program: string, arguments: { string }, options: Options?): Result
	local started, result = pcall(process.exec, program, arguments, options :: any)
	if not started then
		return { ok = false, out = "", err = `{program} is not installed, or not in the PATH` }
	end

	return { ok = result.ok, out = (string.gsub(result.stdout, "\r\n", "\n")), err = result.stderr }
end

--- The same, and fails with what the program said.
function shell.run(program: string, arguments: { string }, options: Options?): string
	local result = shell.try(program, arguments, options)
	if not result.ok then
		local said = string.match(result.err, "^%s*(.-)%s*$") :: string
		error(if said ~= "" then said else `{program} {table.concat(arguments, " ")} failed`, 0)
	end

	return result.out
end

--- Runs a program in the terminal of the user, and says if it worked.
function shell.show(program: string, arguments: { string }, cwd: string?): boolean
	local started, result = pcall(process.exec, program, arguments, { stdio = "forward", cwd = cwd } :: any)
	if not started then
		error(`{program} is not installed, or not in the PATH`, 0)
	end

	return result.ok
end

function shell.confirm(question: string): boolean
	local ok, answer = pcall(stdio.prompt :: any, "confirm", question)
	if ok then
		return answer == true
	elseif string.find(tostring(answer), "not a terminal", 1, true) then
		error("nobody can answer here: nothing was changed. Add --yes to say yes", 0)
	end

	return false
end

function shell.lines(text: string): { string }
	local found = {}
	for line in string.gmatch(text, "[^\n]+") do
		table.insert(found, line)
	end

	return found
end

return shell
