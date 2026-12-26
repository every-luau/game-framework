--!strict
--- Brings what an experience already has into cloud.toml and the lock, for a
--- game that existed before this. Only adds, and changes nothing on Roblox.

local badges = require("../roblox/badges")
local codegen = require("../core/codegen")
local commerce = require("../roblox/commerce")
local configs = require("../roblox/configs")
local files = require("../core/files")
local project = require("../core/project")

local import = {}

local function key_of(name: string, used: { [string]: any }, id: number): string
	local key = string.gsub(string.lower(name), "[^%w]+", "_")
	key = string.gsub(string.gsub(key, "^_+", ""), "_+$", "")

	if key == "" or string.match(key, "^%d") then
		key = `item_{key}`
	end

	return if used[key] then `{key}_{id}` else key
end

--- Returns the text to add to cloud.toml, and fills the lock.
function import.collect(self: project.Project): string
	local send = self.send or error("an import needs Roblox", 0)
	local universe = self.manifest.universe
	local lines: { string } = {}

	for _, kind in { "passes", "products" } :: { commerce.Kind } do
		local known, wanted = (self.env :: any)[kind], (self.manifest :: any)[kind]
		local seen: { [any]: boolean } = {}

		for _, entry in known do
			seen[entry.id] = true
		end
		for _, item in wanted do
			seen[item.name] = true
		end

		local used: { [string]: any } = table.clone(wanted)
		for _, remote in commerce.list(send, universe, kind) do
			-- An item off sale is most often an old one: nothing to bring back.
			if seen[remote.id] or seen[remote.name] or not remote.price then
				continue
			end

			local key = key_of(remote.name, used, remote.id)
			used[key] = true
			seen[remote.name] = true

			table.insert(lines, `\n[{kind}.{key}]`)
			table.insert(lines, `name = {codegen.toml(remote.name)}`)
			table.insert(lines, `description = {codegen.toml(remote.description)}`)
			table.insert(lines, `price = {remote.price}`)

			if remote.managed_pricing then
				table.insert(lines, "managed_pricing = true")
			end

			known[key] = { id = remote.id, hash = "imported" }
		end
	end

	local used: { [string]: any } = table.clone(self.manifest.badges) :: any
	local seen: { [any]: boolean } = {}
	for _, entry in self.env.badges do
		seen[entry.id] = true
	end
	for _, badge in self.manifest.badges do
		seen[badge.name] = true
	end

	for _, remote in badges.list(send, universe) do
		if seen[remote.id] or seen[remote.name] or not remote.enabled then
			continue
		end

		local key = key_of(remote.name, used, remote.id)
		used[key] = true
		seen[remote.name] = true

		table.insert(lines, `\n[badges.{key}]`)
		table.insert(lines, `name = {codegen.toml(remote.name)}`)
		table.insert(lines, `description = {codegen.toml(remote.description)}`)

		self.env.badges[key] = { id = remote.id, hash = "imported" }
	end

	local published = configs.read(send, universe).published
	for _, key in files.sorted_keys(published) do
		if self.manifest.configs[key] == nil then
			table.insert(lines, `\n[configs.{key}]`)
			table.insert(lines, `value = {codegen.toml(published[key])}`)
		end
	end

	return if #lines > 0 then `{table.concat(lines, "\n")}\n` else ""
end

return import
