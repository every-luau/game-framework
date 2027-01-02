--!strict

local Lest = require("@lest")
local version = require("../src/core/version")

local describe, it, expect = Lest.describe, Lest.it, Lest.expect

describe("version", function()
	it("finds the newest one, by number", function()
		expect(version.newest({ "v0.2.0", "v0.10.0", "v0.9.9", "v1.0.0-beta", "old" })).toBe("0.10.0")
		expect(version.newest({})).toBe(nil)
		expect(version.is_before("0.9.9", "v0.10.0")).toBe(true)
		expect(version.is_before("1.0.0", "1.0.0")).toBe(false)
	end)
end)
