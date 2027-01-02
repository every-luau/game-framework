--!strict

local ask = require("./ask")
local files = require("./files")
local manifest = require("./manifest")

--[=[
	@class environment

	The games of `cloud.toml`: the real one, `prod`, and each `[env.name]`.
]=]
local environment = {}

--[=[
	@within environment
	@function names
	@param wanted Manifest
	@return { string } -- `prod` first, without the games that have no universe

	What a person can choose.
]=]
function environment.names(wanted: manifest.Manifest): { string }
	local found = {}
	for _, name in files.sorted_keys(wanted.universes) do
		if name ~= manifest.MAIN and wanted.universes[name] ~= 0 then
			table.insert(found, name)
		end
	end

	if wanted.universes[manifest.MAIN] ~= 0 then
		table.insert(found, 1, manifest.PROD)
	end

	return found
end

--[=[
	@within environment
	@function choose
	@param env string? -- what was asked with `--env`
	@return Manifest

	Asks which game when there are several and nobody said it. Without a terminal it is
	the real one.
]=]
function environment.choose(env: string?): manifest.Manifest
	local wanted = manifest.load(env)
	local names = environment.names(wanted)
	if env or #names < 2 then
		return wanted
	end

	local index = ask.choose("Which environment?", names)
	return if index then manifest.load(names[index]) else wanted
end

--[=[
	@within environment
	@function split
	@param arguments { string }
	@return ({ string }, string?) -- the arguments without `--env name`, and the name
]=]
function environment.split(arguments: { string }): ({ string }, string?)
	local rest = table.clone(arguments)
	local index = table.find(rest, "--env")
	if not index then
		return rest, nil
	end

	table.remove(rest, index)

	local env = table.remove(rest, index)
	return rest, env or error("--env needs the name of an environment, like --env test", 0)
end

return environment
