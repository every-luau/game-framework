--!strict

local files = require("./files")

local fill = {}

local function edit_line(text: string, pattern: string, line: string): string?
	local lines = string.split(text, "\n")
	for index, old in lines do
		if string.match(old, pattern) then
			lines[index] = line .. (string.match(old, "\r$") or "")
			return table.concat(lines, "\n")
		end
	end

	return nil
end

--[=[
	@within fill
	@function universe
	@param text string -- cloud.toml
	@param id number
	@return string

	Sets the first `universe`, which is the one of the real game.
]=]
function fill.universe(text: string, id: number): string
	return edit_line(text, "^universe%s*=", `universe = {id}`)
		or error("cloud.toml has no line `universe = 0` under [experience], add it", 0)
end

function fill.repository(text: string, repository: string): string
	local line = `repository = "{repository}"`
	local edited = edit_line(text, "^#?%s*repository%s*=", line)

	if edited then
		return edited
	end

	return (string.gsub(text, "%[experience%]\r?\n", function(heading)
		return `{heading}{line}\n`
	end, 1))
end

--[=[
	@within fill
	@function places
	@param text string -- cloud.toml
	@param places { [string]: number }
	@return string

	Sets the first `places`, which is the one of the real game.
]=]
function fill.places(text: string, places: { [string]: number }): string
	local pairs_of = {}
	for _, name in files.sorted_keys(places) do
		table.insert(pairs_of, `{name} = {places[name]}`)
	end

	local line = `places = \{ {table.concat(pairs_of, ", ")} }`
	local experience, rest = string.match(text, "^(.-%[experience%].-\n)(%s*%[.*)$")
	experience = experience or text

	local edited = edit_line(experience, "^places%s*=", line) or edit_line(experience, "^#%s*places%s*=", line)
	if edited then
		return edited .. (rest or "")
	end

	local added = string.gsub(experience, "%[experience%]\r?\n", function(heading)
		return `{heading}{line}\n`
	end, 1)

	return added .. (rest or "")
end

function fill.name(text: string, name: string): string
	local quoted = string.gsub(name, '[\\"]', "\\%0")
	return edit_line(text, '^%s*"name"%s*:', `\t"name": "{quoted}",`) or error("default.rogen.json has no name", 0)
end

--[=[
	@within fill
	@function repository_of
	@param url string -- of a git remote, or a link of GitHub
	@return string?
]=]
function fill.repository_of(url: string): string?
	local owner, name = string.match(url, "github%.com[/:]([%w%-]+)/([%w%-_%.]+)")
	if not owner then
		owner, name = string.match(url, "^%s*([%w%-]+)/([%w%-_%.]+)%s*$")
	end

	return if owner and name then `{owner}/{string.gsub(name, "%.git$", "")}` else nil
end

return fill
