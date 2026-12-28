--!strict

local client = require("../roblox/client")
local github = require("../github")
local manifest = require("../core/manifest")
local places = require("../roblox/places")
local releases = require("../core/releases")
local ship = require("../core/ship")

export type Link = { send: client.Client, wanted: manifest.Manifest, hub: github.GitHub }

local UNPUSHED = "Published with changes that were not on GitHub yet."

--[=[
	@within follow
	@function follow
	@param connect () -> Link? -- nil while the game is not set up
	@param commit () -> (string?, boolean)
	@return () -> string?

	Returns a function that looks at the root place once, and makes a release when a
	version was published without one. It waits for a second look before it does, since
	the workflow that publishes a release writes the version a moment later. The release has
	the version of every place, so the workflow publishes none of them again.
]=]
return function(connect: () -> Link?, commit: () -> (string?, boolean)): () -> string?
	local seen, settled = 0, 0
	return function(): string?
		local link = connect()
		if not link then
			return nil
		end

		local root = places.root(link.send, link.wanted.universe)
		local version = places.published_version(link.send, root)

		if version == settled then
			return nil
		elseif version ~= seen then
			seen = version
			return nil
		end

		local known = link.hub.releases()
		if releases.newest_version(known, manifest.MAIN) >= version then
			settled = version
			return nil
		end

		local tags = link.hub.tags()
		for _, release in known do
			table.insert(tags, release.tag)
		end

		local tag = releases.next_tag(tags)
		local target, unpushed = commit()
		local mark = ship.marks(link.send, places.targets(link.send, link.wanted), manifest.MAIN)

		link.hub.create({
			tag = tag,
			notes = if unpushed then `{mark}\n\n{UNPUSHED}` else mark,
			target = target,
		})

		settled = version

		return `made {tag} for version {version} of the place`
	end
end
