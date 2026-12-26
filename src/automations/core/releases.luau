--!strict

export type Release = { tag: string, body: string, draft: boolean }

local FIRST = "v0.1.0"
local MARK = "Place version: "

local releases = {}

--[=[
	@within releases
	@function mark
	@param version number
	@return string

	The line of a release that says which version of the place it is. It is what stops
	a publish from making a release that publishes again.
]=]
function releases.mark(version: number): string
	return `{MARK}{version}`
end

--[=[
	@within releases
	@function version_of
	@param body string
	@return number?
]=]
function releases.version_of(body: string): number?
	local version = string.match(`\n{body}`, `\n{MARK}(%d+)`)
	return if version then tonumber(version) else nil
end

--[=[
	@within releases
	@function newest_version
	@param known { Release }
	@return number

	The newest version of the place that has a release, or 0.
]=]
function releases.newest_version(known: { Release }): number
	local newest = 0
	for _, release in known do
		if not release.draft then
			newest = math.max(newest, releases.version_of(release.body) or 0)
		end
	end

	return newest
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
