--!strict

local roblox = require("@lune/roblox")

local Lest = require("@lest")
local follow = require("../../src/automations/commands/follow")
local manifest = require("../../src/automations/core/manifest")
local merge = require("../../src/automations/core/merge")
local places = require("../../src/automations/roblox/places")
local releases = require("../../src/automations/core/releases")

local describe, it, expect = Lest.describe, Lest.it, Lest.expect

local new_instance = roblox.Instance.new :: any

local TREE = {
	["$className"] = "DataModel",
	ReplicatedStorage = { Addons = { ["$path"] = "src/addons/shared" } },
	ServerScriptService = { Packages = { ["$path"] = { optional = "src/packages/server" } } },
	StarterPlayer = { StarterPlayerScripts = { Features = { ["$className"] = "Folder" } } },
}

local function add(class: string, name: string, parent: any): any
	local instance = new_instance(class)
	instance.Name = name
	instance.Parent = parent
	return instance
end

describe("releases", function()
	it("counts from the highest version", function()
		expect(releases.next_tag({})).toBe("v0.1.0")
		expect(releases.next_tag({ "nightly", "v2.0.0-beta" })).toBe("v0.1.0")
		expect(releases.next_tag({ "v1.9.9", "1.10.2", "v1.10.0" })).toBe("v1.10.3")
	end)

	it("reads the version it wrote, and leaves drafts out", function()
		expect(releases.version_of(`Notes\r\n\r\n{releases.mark(12)}\r\nmore`)).toBe(12)
		expect(releases.version_of("no Place version: 12")).toBe(nil)
		expect(releases.newest_version({
			{ tag = "a", body = releases.mark(3), draft = false },
			{ tag = "b", body = releases.mark(9), draft = true },
			{ tag = "c", body = "", draft = false },
		})).toBe(3)
	end)

	it("takes owner/name as the repository", function()
		expect(manifest.parse('[experience]\nrepository = "every-luau/my.game"').repository).toBe("every-luau/my.game")
		expect((pcall(manifest.parse, '[experience]\nrepository = "game"', nil))).toBe(false)
	end)
end)

describe("merge", function()
	it("replaces the code and keeps the rest, once written and read back", function()
		local place = new_instance("DataModel")
		add("Part", "Map", place:GetService("Workspace"))
		add("Folder", "Sounds", place:GetService("ReplicatedStorage"))
		add("ModuleScript", "old", add("Folder", "Addons", place:GetService("ReplicatedStorage")))
		add("Folder", "Packages", place:GetService("ServerScriptService"))

		local build = new_instance("DataModel")
		local module = add("ModuleScript", "new", add("Folder", "Addons", build:GetService("ReplicatedStorage")))
		module.Source = "return 1"
		local scripts = add("StarterPlayerScripts", "StarterPlayerScripts", build:GetService("StarterPlayer"))
		add("ModuleScript", "Shop", add("Folder", "Features", scripts))

		merge.code(TREE, build, place)
		local read = roblox.deserializePlace(roblox.serializePlace(place)) :: any
		local storage = read:GetService("ReplicatedStorage")

		expect(read:GetService("Workspace"):FindFirstChild("Map") ~= nil).toBe(true)
		expect(storage:FindFirstChild("Sounds") ~= nil).toBe(true)
		expect(storage.Addons:FindFirstChild("old")).toBe(nil)
		expect(storage.Addons.new.Source).toBe("return 1")
		expect(read:GetService("ServerScriptService"):FindFirstChild("Packages")).toBe(nil)
		expect(read:GetService("StarterPlayer").StarterPlayerScripts.Features:FindFirstChild("Shop") ~= nil).toBe(true)
	end)

	it("refuses to replace a whole service", function()
		local place = new_instance("DataModel")
		expect((pcall(merge.code, { Workspace = { ["$path"] = "map" } }, place, place))).toBe(false)
	end)
end)

describe("publish", function()
	it("downloads the last save, and says the version it made", function()
		local sent: any = nil
		local function send(request: any): any
			if string.find(request.path, "/place-version-history-api", 1, true) then
				expect(request.query.isPublished).toBe(nil)
				return { placeVersions = { { version = "8", isPublished = false }, { version = "7", isPublished = true } } }
			elseif request.method == "PATCH" then
				sent = request
				return { path = "operations/1", done = true, response = { revisionId = "9" } }
			end

			return { location = request.path }
		end

		expect(places.location(send, 70)).toBe("/asset-delivery-api/v1/assetId/70/version/8")
		expect(places.publish(send, 70, "file")).toBe(9)
		expect(sent.path).toBe("/assets/v1/assets/70")
		expect(sent.form[2].value).toBe("file")
	end)
end)

describe("follow", function()
	local function start(): (any, () -> string?)
		local state = { version = 5, known = {} :: { any }, tags = {} :: { string }, made = {} :: { any }, on = true }
		local function send(request: any): any
			if string.find(request.path, "/cloud/v2", 1, true) then
				return { rootPlace = "universes/7/places/70" }
			end

			return { placeVersions = { { version = tostring(state.version), isPublished = true } } }
		end

		local hub: any = {
			releases = function()
				return table.clone(state.known)
			end,
			tags = function()
				return table.clone(state.tags)
			end,
			create = function(new: any)
				table.insert(state.made, new)
				table.insert(state.known, { tag = new.tag, body = new.notes, draft = false })
			end,
		}

		return state, follow(function()
			return if state.on then { send = send, universe = 7, hub = hub } else nil
		end, function()
			return "abc", false
		end)
	end

	it("makes one release for each publish", function()
		local state, look = start()
		look()
		expect(#state.made).toBe(0)
		look()
		look()
		expect(#state.made).toBe(1)
		expect(state.made[1].target).toBe("abc")

		state.version = 6
		look()
		look()
		expect(state.made[2].tag).toBe("v0.1.1")
		expect(releases.version_of(state.made[2].notes)).toBe(6)
	end)

	it("makes none for a version that a release published", function()
		local state, look = start()
		look()
		table.insert(state.known, { tag = "v1.0.0", body = releases.mark(5), draft = false })
		look()
		look()
		expect(#state.made).toBe(0)
	end)

	it("does nothing while the game is not set up", function()
		local state, look = start()
		state.on = false
		look()
		look()
		expect(#state.made).toBe(0)
	end)
end)
