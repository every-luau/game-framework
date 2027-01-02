--!strict

local fs = require("@lune/fs")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")

local Lest = require("@lest")
local discord = require("../../src/automations/core/discord")
local follow = require("../../src/automations/commands/follow")
local manifest = require("../../src/automations/core/manifest")
local merge = require("../../src/automations/core/merge")
local libraries = require("../../src/automations/core/packages")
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
		expect(releases.version_of(`Notes\r\n\r\n{releases.mark(12, "main")}\r\nmore`, "main")).toBe(12)
		expect(releases.version_of("no Place version: 12", "main")).toBe(nil)
		expect(releases.newest_version({
			{ tag = "a", body = releases.mark(3, "main"), draft = false, prerelease = false },
			{ tag = "b", body = releases.mark(9, "main"), draft = true, prerelease = false },
			{ tag = "c", body = "", draft = false, prerelease = false },
		}, "main")).toBe(3)
	end)

	it("keeps the test game apart, and reads the newest line", function()
		local body = `{releases.mark(40, "test")}\n{releases.mark(3, "main")}\nRolled back\n{releases.mark(5, "main")}`
		expect(releases.version_of(body, "main")).toBe(5)
		expect(releases.version_of(body, "test")).toBe(40)
		expect(releases.version_of(releases.mark(40, "test"), "main")).toBe(nil)
	end)

	it("finds the release before", function()
		local known = {
			{ tag = "v3", body = "", draft = false, prerelease = false },
			{ tag = "v3-beta", body = "", draft = false, prerelease = true },
			{ tag = "v2", body = "", draft = false, prerelease = false },
		}

		expect((releases.previous(known, known[1]) :: any).tag).toBe("v2")
		expect((releases.previous(known, known[2]) :: any).tag).toBe("v2")
		expect(releases.previous(known, known[3])).toBe(nil)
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
		local state = { version = 5, known = {} :: { any }, tags = {} :: { string }, made = {} :: { any }, on = true, cloud = "[experience]\nuniverse = 7" }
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
				table.insert(state.known, { tag = new.tag, body = new.notes, draft = false, prerelease = false })
			end,
		}

		return state, follow(function()
			return if state.on then { send = send, wanted = manifest.parse(state.cloud), hub = hub } else nil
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
		expect(releases.version_of(state.made[2].notes, "main")).toBe(6)
	end)

	it("makes none for a version that a release published", function()
		local state, look = start()
		look()
		table.insert(state.known, { tag = "v1.0.0", body = releases.mark(5, "main"), draft = false, prerelease = false })
		look()
		look()
		expect(#state.made).toBe(0)
	end)

	it("writes the version of every place, so that no other place is published", function()
		local state, look = start()
		state.cloud ..= "\nplaces = { lobby = 70, arena = 80 }"
		look()
		look()

		local notes = state.made[1].notes
		expect(releases.version_of(notes, "main")).toBe(5)
		expect(releases.version_of(notes, "main", "arena")).toBe(5)
		expect(releases.version_of(notes, "main", "lobby")).toBe(nil)
		expect(releases.notes(notes)).toBe("")
	end)

	it("does nothing while the game is not set up", function()
		local state, look = start()
		state.on = false
		look()
		look()
		expect(#state.made).toBe(0)
	end)
end)

describe("discord", function()
	local function channel(text: string): any
		return manifest.parse(`[discord.players]\n{text}`).discord.players
	end

	it("fills the text, and only pings with the message", function()
		local made = channel('message = "<@&1> {tag}"\ntext = "{notes}"\ncolor = "#0000ff"')
		local payload = discord.payload(made, { game = "Tag", tag = "v1", notes = "100% {new}", play = "https://x" })

		expect(payload.content).toBe("<@&1> v1")
		expect(payload.embeds[1].title).toBe("Tag v1")
		expect(payload.embeds[1].description).toBe("100% {new}")
		expect(payload.embeds[1].color).toBe(255)
	end)

	it("cuts what Discord would refuse", function()
		local payload = discord.payload(channel(""), { game = "", tag = "", notes = string.rep("é", 5000) })
		expect(utf8.len(payload.embeds[1].description)).toBe(4096)
	end)

	it("reads one webhook, or one for each channel", function()
		expect((discord.webhooks("https://a"))).toBe("https://a")
		local _, named = discord.webhooks("players=https://a?b=c staff=https://d")
		expect(named.players).toBe("https://a?b=c")
		expect(named.staff).toBe("https://d")
		expect((pcall(discord.webhooks, "hello"))).toBe(false)
	end)

	it("refuses mistakes, and a webhook in the file", function()
		for _, wrong in {
			'title = "{name}"',
			'events = ["publish"]',
			'color = "blue"',
			'text = "https://discord.com/api/webhooks/1/x"',
		} do
			expect((pcall(channel, wrong))).toBe(false)
		end
	end)

	it("writes the notes from what players care about", function()
		local text = discord.changes({ "feat(shop): add swords\n\nbody", "chore: x", "fix!: lag", "Better map", "Merge branch" })
		expect(text).toBe("- add swords\n- lag\n- Better map")
		expect(releases.notes(`{releases.mark(3, "test")}\r\n\r\nHello\r\n\r\n**Full Changelog**: https://x`)).toBe("Hello")
	end)
end)

-- a game has its own settings for the editor
local it_in_framework = if fs.isDir("every") then it else function() end

describe("editor", function()
	it_in_framework("hides every every-luau library of src/packages", function()
		local hidden: { [string]: boolean } = {}
		local excluded = (serde.decode("json", fs.readFile(".vscode/settings.json")) :: any)["files.exclude"]

		for pattern in excluded do
			for name in string.gmatch(string.match(pattern, "^src/packages/%*/{(.+)}%.luau$") or "", "[%w_]+") do
				hidden[name] = true
			end
		end

		for key, entry in (libraries.read_manifest("ember.toml", fs.readFile("ember.toml"))) do
			if string.match(entry.value, "^every/") then
				expect(`{key} {hidden[string.gsub(key, "^package ", "")]}`).toBe(`{key} true`)
			end
		end
	end)
end)
