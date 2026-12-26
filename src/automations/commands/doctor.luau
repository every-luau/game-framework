--!strict
--- Checks the setup one point at a time, and says how to fix what is wrong.

local badges = require("../roblox/badges")
local commerce = require("../roblox/commerce")
local configs = require("../roblox/configs")
local manifest = require("../core/manifest")
local places = require("../roblox/places")
local project = require("../core/project")
local report = require("../core/report")

return function(self: project.Project, has_key: boolean): boolean
	local healthy = true

	local function line(ok: boolean, text: string)
		healthy = healthy and ok
		print(`{if ok then report.paint("green", "ok  ") else report.paint("red", "fix ")} {text}`)
	end

	local universe = self.manifest.universe
	line(universe ~= 0, if universe ~= 0 then `the universe of {self.manifest.env} is {universe}` else "set experience.universe in cloud.toml")
	line(has_key, if has_key then "ROBLOX_API_KEY is set" else "put ROBLOX_API_KEY in .env, see .env.example")

	local send = self.send
	if send then
		local reads: { [string]: () -> () } = {
			["game passes"] = function()
				commerce.list(send, universe, "passes")
			end,
			["developer products"] = function()
				commerce.list(send, universe, "products")
			end,
			["experience configs"] = function()
				configs.read(send, universe)
			end,
		}

		local published = project.published(self, send)
		for _, items in { self.manifest.passes, self.manifest.products } :: { { [string]: manifest.Item } } do
			for _, item in items do
				for _, name in item.after_publish or {} do
					reads[`the versions of the place {name}`] = function()
						published(name)
					end
				end
			end
		end

		if next(self.manifest.badges) then
			reads["badges"] = function()
				badges.list(send, universe)
				badges.free(send, universe)
			end
		end

		if self.manifest.repository then
			reads["the file of the root place, for the releases"] = function()
				places.location(send, places.root(send, universe))
			end
		end

		for name, read in reads do
			local ok, why = pcall(read)
			line(ok, if ok then `the key reads {name}` else `{name}: {why}`)
		end
	end

	if #self.manifest.asset_paths > 0 then
		local creator = self.manifest.creator
		line(creator ~= nil, if creator then "assets have a creator" else "set experience.creator, only needed to upload assets")
	end

	return healthy
end
