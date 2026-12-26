--!strict

local process = require("@lune/process")
local serde = require("@lune/serde")

local releases = require("./core/releases")

export type New = { tag: string, notes: string, target: string? }

export type GitHub = {
	releases: () -> { releases.Release },
	tags: () -> { string },
	create: (New) -> (),
	edit: (tag: string, body: string) -> (),
	commits: (from: string, to: string) -> { string },
}

local function run(program: string, arguments: { string }): string
	local ran, result = pcall(function()
		return process.exec(program, arguments)
	end)

	if not ran then
		error(`{program} is not installed, or not in the PATH`, 0)
	elseif not result.ok then
		error(`{program} {arguments[1]} {arguments[2]}: {result.stderr}`, 0)
	end

	return result.stdout
end

local github = {}

--[=[
	@within github
	@function new
	@param repository string -- `owner/name`
	@return GitHub

	Talks to GitHub with `gh`, so with its login, or with `GH_TOKEN` in the CI.
]=]
function github.new(repository: string): GitHub
	local function read(what: string): any
		return serde.decode("json", run("gh", { "api", `repos/{repository}/{what}?per_page=100` }))
	end

	return {
		releases = function()
			local found = {}
			for _, raw in read("releases") do
				local body = if type(raw.body) == "string" then raw.body else ""
				table.insert(found, { tag = raw.tag_name, body = body, draft = raw.draft == true, prerelease = raw.prerelease == true })
			end

			return found
		end,

		tags = function()
			local names = {}
			for _, raw in read("tags") do
				table.insert(names, raw.name)
			end

			return names
		end,

		create = function(new)
			local arguments = { "release", "create", new.tag, "--repo", repository, "--title", new.tag }
			for _, argument in { "--generate-notes", "--notes", new.notes } do
				table.insert(arguments, argument)
			end

			if new.target then
				table.insert(arguments, "--target")
				table.insert(arguments, new.target)
			end

			run("gh", arguments)
		end,

		edit = function(tag, body)
			run("gh", { "release", "edit", tag, "--repo", repository, "--notes", body })
		end,

		commits = function(from, to)
			local messages = {}
			for _, raw in read(`compare/{from}...{to}`).commits do
				table.insert(messages, raw.commit.message)
			end

			return messages
		end,
	}
end

function github.git(...: string): string
	return run("git", { ... })
end

--[=[
	@within github
	@function commit
	@return (string?, boolean)

	The commit of this folder when GitHub has it, and whether the folder holds work
	that GitHub does not have.
]=]
function github.commit(): (string?, boolean)
	local head = string.match(run("git", { "rev-parse", "HEAD" }), "%x+")
	local pushed = head and run("git", { "branch", "--remotes", "--contains", head }) ~= ""
	local changed = run("git", { "status", "--porcelain" }) ~= ""

	return if pushed then head else nil, changed or not pushed
end

return github
