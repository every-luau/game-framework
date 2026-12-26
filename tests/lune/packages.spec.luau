--!strict

local Lest = require("@lest")
local packages = require("../../src/automations/core/packages")

local describe, it, expect = Lest.describe, Lest.it, Lest.expect

local HERE = [[
# mine

[ember]
atom = "acme/atom@^0.0.1" # state
signal = "acme/signal@^0.0.2"

[wally]
lync = "axp3cter/lync"

[tools]
rojo = "rojo-rbx/rojo@7.8.1"
]]

local THERE = [[
[indices]
wally = "https://github.com/UpliftGames/wally-index"

[tools]
rojo = "rojo-rbx/rojo@7.8.1"

[dependencies]
atom = { name = "acme/atom", version = "^0.0.1", index = "ember" }
lync = { name = "axp3cter/lync", version = "^", index = "wally" }
signal = { name = "acme/signal", version = "^0.0.2", index = "ember" }

[scripts]
fmt = "larvae fmt"
]]

local function sync(before: string, here: string, there: string): (string, string)
	local old = packages.read("before", before)
	local changes = packages.compare(old, packages.read("here", here), (packages.read_manifest("there", there)))
	local to_here, to_there = {}, {}
	for _, change in changes do
		table.insert(if change.side == "ember" then to_there else to_here, change)
	end

	local new_here = packages.write("here", here, to_here)
	local new_there = packages.write_manifest("there", there, to_there)
	expect(#packages.compare({}, packages.read("here", new_here), (packages.read_manifest("there", new_there)))).toBe(0)

	return new_here, new_there
end

local function swap(text: string, old: string, new: string): string
	local first, last = string.find(text, old, 1, true)
	assert(first and last, `{old} isn't in the text`)

	return string.sub(text, 1, first - 1) .. new .. string.sub(text, last + 1)
end

describe("packages", function()
	it("changes nothing when both files agree", function()
		local here, there = sync(HERE, HERE, THERE)
		expect(here).toBe(HERE)
		expect(there).toBe(THERE)
	end)

	it("takes an addition, a new version and a removal from packages.toml", function()
		local edited = swap(HERE, 'signal = "acme/signal@^0.0.2"', 'badge = "acme/badge"\nsignal = "acme/signal@^0.0.3"')
		edited = swap(edited, 'lync = "axp3cter/lync"\n', "")

		local here, there = sync(HERE, edited, THERE)
		expect(here).toBe(edited)
		expect(string.find(there, 'badge = { name = "acme/badge", version = "^", index = "ember" }', 1, true) ~= nil).toBe(true)
		expect(string.find(there, 'version = "^0.0.3"', 1, true) ~= nil).toBe(true)
		expect(string.find(there, "lync", 1, true)).toBe(nil)
		expect(string.find(there, 'fmt = "larvae fmt"', 1, true) ~= nil).toBe(true)
	end)

	it("takes them from ember.toml too, and keeps the comments", function()
		local edited = swap(THERE, '"^0.0.1"', '"^0.0.9"')
		edited = swap(edited, 'signal = { name = "acme/signal", version = "^0.0.2", index = "ember" }\n', "")
		edited = swap(edited, "7.8.1", "7.9.0")

		local here, there = sync(HERE, HERE, edited)
		expect(there).toBe(edited)
		expect(string.find(here, 'atom = "acme/atom@^0.0.9" # state', 1, true) ~= nil).toBe(true)
		expect(string.find(here, "signal", 1, true)).toBe(nil)
		expect(string.find(here, 'rojo = "rojo-rbx/rojo@7.9.0"', 1, true) ~= nil).toBe(true)
	end)

	it("moves a package to another index, and packages.toml wins when both changed", function()
		local edited = swap(HERE, 'atom = "acme/atom@^0.0.1" # state\n', "") .. '\n[local]\natom = "acme/atom@^0.0.2"\n'
		local _, there = sync(HERE, edited, swap(THERE, '"^0.0.1"', '"^0.0.9"'))
		expect(string.find(there, 'atom = { name = "acme/atom", version = "^0.0.2", index = "local" }', 1, true) ~= nil).toBe(true)

		local back = sync(edited, edited, THERE .. "")
		expect(string.find(back, 'atom = "acme/atom@^0.0.1"', 1, true) ~= nil).toBe(true)
	end)

	it("never deletes when it doesn't know what the files held before", function()
		local here, there = sync("", swap(HERE, 'signal = "acme/signal@^0.0.2"\n', ""), swap(THERE, 'lync = { name = "axp3cter/lync", version = "^", index = "wally" }\n', ""))
		expect(string.find(here, "signal", 1, true) ~= nil).toBe(true)
		expect(string.find(there, "lync", 1, true) ~= nil).toBe(true)
	end)

	it("leaves the every-luau libraries out of packages.toml, and never removes them", function()
		local there = swap(THERE, "[dependencies]\n", '[dependencies]\nvoid = { name = "every/void", version = "^0.0.1", index = "ember" }\n')
		local here, same_there = sync(HERE, HERE, there)
		expect(here).toBe(HERE)
		expect(same_there).toBe(there)

		local pinned = swap(HERE, "[ember]\n", '[ember]\nvoid = "every/void@0.0.2"\n')
		local _, moved = sync(HERE, pinned, there)
		expect(string.find(moved, 'name = "every/void", version = "0.0.2"', 1, true) ~= nil).toBe(true)

		local after, kept = sync(pinned, HERE, moved)
		expect(after).toBe(HERE)
		expect(kept).toBe(moved)
	end)

	it("keeps Windows line ends", function()
		local windows = string.gsub(THERE, "\n", "\r\n")
		local _, there = sync(HERE, swap(HERE, "^0.0.2", "^0.0.3"), windows)
		expect(string.find(there, "[^\r]\n")).toBe(nil)
	end)

	it("says what is wrong", function()
		expect(pcall(packages.read, "p", "[ember]\nsignal = 3")).toBe(false)
		expect(pcall(packages.read, "p", '[ember]\nsignal = "signal"')).toBe(false)
		expect(pcall(packages.read, "p", '[tools]\nrojo = "rojo-rbx/rojo"')).toBe(false)
		expect(pcall(packages.read, "p", '[ember]\na = "x/y"\n[wally]\na = "x/y"')).toBe(false)
		expect(packages.unknown_indices("m", THERE, packages.read("p", '[pesde]\na = "x/y"'))[1]).toBe("pesde")
	end)

	it("reads back what it remembers, and leaves special dependencies alone", function()
		local entries = packages.read("p", HERE)
		expect(packages.decode(packages.encode(entries))).toEqual(entries)

		local _, own = packages.read_manifest("m", '[dependencies]\na = { path = "../a" }')
		expect(own[1]).toBe("package a")
	end)
end)
