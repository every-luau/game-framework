--!strict

local manifest = require("./manifest")

export type Release = { tag: string, body: string, draft: boolean, prerelease: boolean }

local FIRST = "v0.1.0"
local MARK = "Place version"

local releases = {}

local function label(env: string, place: string?): string
	local where = if place then `{MARK} [{place}]` else MARK
	return if env == manifest.MAIN then `{where}: ` else `{where} ({env}): `
end

--[=[
	@within releases
	@function mark
	@param version number
	@param env string
	@param place string? -- nil for the place where players start
	@return string

	The line of a release that says which version of the place it is. It is what stops
	a publish from making a release that publishes again.
]=]
function releases.mark(version: number, env: string, place: string?): string
	return `{label(env, place)}{version}`
end

--[=[
	@within releases
	@function version_of
	@param body string
	@param env string
	@param place string?
	@return number? -- the newest one, since a rollback adds a second line
]=]
function releases.version_of(body: string, env: string, place: string?): number?
	local newest: number? = nil
	local wanted = label(env, place)

	for line in string.gmatch(body, "[^\r\n]+") do
		if string.sub(line, 1, #wanted) == wanted then
			local version = tonumber(string.sub(line, #wanted + 1)) or 0
			newest = math.max(newest or 0, version)
		end
	end

	return newest
end

--[=[
	@within releases
	@function newest_version
	@param known { Release }
	@param env string
	@return number

	The newest version of the place that has a release, or 0.
]=]
function releases.newest_version(known: { Release }, env: string): number
	local newest = 0
	for _, release in known do
		if not release.draft then
			newest = math.max(newest, releases.version_of(release.body, env) or 0)
		end
	end

	return newest
end

--[=[
	@within releases
	@function notes
	@param body string
	@return string

	What a person wrote in the release, without the lines that are for the commands or
	made by GitHub.
]=]
function releases.notes(body: string): string
	local lines = {}
	for _, line in string.split((string.gsub(body, "\r", "")), "\n") do
		local made = string.sub(line, 1, #MARK) == MARK or string.match(line, "^%*%*Full Changelog%*%*")
		if not made and not string.match(line, "^<!%-%-.*%-%->$") then
			table.insert(lines, line)
		end
	end

	local text = string.gsub(table.concat(lines, "\n"), "\n\n\n+", "\n\n")
	return string.match(text, "^%s*(.-)%s*$") or ""
end

--[=[
	@within releases
	@function previous
	@param known { Release } -- newest first, as GitHub gives them
	@param release Release
	@return Release?
]=]
function releases.previous(known: { Release }, release: Release): Release?
	local passed = false
	for _, other in known do
		if other.tag == release.tag then
			passed = true
		elseif passed and not other.draft and (release.prerelease or not other.prerelease) then
			return other
		end
	end

	return nil
end

--[=[
	@within releases
	@function next_tag
	@param tags { string }
	@return string

	The highest `v1.2.3` of `tags` with one more patch. Other names are left out.
]=]
function releases.next_tag(tags: { string }): string
	local best: { number }? = nil
	for _, tag in tags do
		local major, minor, patch = string.match(tag, "^v?(%d+)%.(%d+)%.(%d+)$")
		if not major then
			continue
		end

		local read = { tonumber(major) :: number, tonumber(minor) :: number, tonumber(patch) :: number }

		if not best then
			best = read
			continue
		end

		for index = 1, 3 do
			if read[index] ~= best[index] then
				best = if read[index] > best[index] then read else best
				break
			end
		end
	end

	return if best then `v{best[1]}.{best[2]}.{best[3] + 1}` else FIRST
end

return releases
