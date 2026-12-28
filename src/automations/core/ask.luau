--!strict

local stdio = require("@lune/stdio")

local ask = {}

local function prompt(...: any): (boolean, any)
	local ok, answer = pcall(stdio.prompt :: any, ...)
	if ok then
		return true, answer
	elseif string.find(tostring(answer), "not a terminal", 1, true) then
		return false, nil
	end

	return error("nothing was changed", 0)
end

--[=[
	@within ask
	@function choose
	@param question string
	@param options { string }
	@return number? -- nil when nobody can answer, like in the CI
]=]
function ask.choose(question: string, options: { string }): number?
	local answered, index = prompt("select", question, options)
	if answered and not index then
		error("nothing was changed", 0)
	end

	return index
end

function ask.text(question: string, default: string?): string?
	local _, answer = prompt("text", question, default)
	local text = string.match(answer or "", "^%s*(.-)%s*$")

	return if text ~= "" then text else nil
end

function ask.confirm(question: string): boolean
	local _, answer = prompt("confirm", question)
	return answer == true
end

return ask
