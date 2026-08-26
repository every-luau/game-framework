--!strict
--- Runs on the `lune` backend: these modules require @lune/fs.

local Lest = require("@lest")
local describe, it, expect = Lest.describe, Lest.it, Lest.expect

local Codegen = require("../../lune/hive/codegen")
local Game = require("../../lune/common/game")
local GamePasses = require("../../lune/hive/gamepasses")
local Manifest = require("../../lune/hive/manifest")
local Sync = require("../../lune/hive/sync")
local Types = require("../../lune/hive/types")

local function manifest(): Types.Manifest
	return {
		gamePasses = { VIP = { name = "VIP", price = 99 } },
		badges = {},
	}
end

--- Environments live in .game.toml, so codegen takes them separately.
local function game(): Game.Config
	return {
		default = "test",
		startPlace = "start",
		environments = {
			test = { universeId = 111, places = { start = 222 } },
			live = { universeId = 0 },
		},
	}
end

local function lock(): Types.Lock
	return { version = 1 }
end

describe(
	"retired pool",
	function()
		it(
			"numbers the first slot Deprecated01",
			function()
				local state = Manifest.state(lock(), "test")
				expect(Manifest.nextRetiredName(state, "gamePasses")).toBe("Deprecated01")
			end
		)

		it(
			"keeps two digits and widens past 99",
			function()
				local state = Manifest.state(lock(), "test")
				Manifest.park(state, "gamePasses", { id = 1, name = "Deprecated35" })
				expect(Manifest.nextRetiredName(state, "gamePasses")).toBe("Deprecated36")

				Manifest.park(state, "gamePasses", { id = 2, name = "Deprecated152" })
				expect(Manifest.nextRetiredName(state, "gamePasses")).toBe("Deprecated153")
			end
		)

		it(
			"hands back the oldest slot first",
			function()
				local state = Manifest.state(lock(), "test")
				Manifest.park(state, "gamePasses", { id = 7, name = "Deprecated07" })
				Manifest.park(state, "gamePasses", { id = 3, name = "Deprecated03" })

				local taken = Manifest.takeRetired(state, "gamePasses")
				expect(taken).toNotBeNil()
				expect((taken :: Types.Retired).name).toBe("Deprecated03")
			end
		)

		it(
			"keeps game pass and badge pools apart",
			function()
				local state = Manifest.state(lock(), "test")
				Manifest.park(state, "gamePasses", { id = 1, name = "Deprecated01" })
				expect(Manifest.nextRetiredName(state, "badges")).toBe("Deprecated01")
			end
		)
	end
)

describe(
	"sync plan",
	function()
		it(
			"creates a declared pass with no id",
			function()
				local plans = Sync.plan(manifest(), lock(), "test", GamePasses :: any)
				expect(plans).toHaveLength(1)
				expect(plans[1].action).toBe("create")
			end
		)

		it(
			"updates a declared pass that has an id",
			function()
				local state = lock()
				Manifest.state(state, "test").gamePasses.VIP = 500

				local plans = Sync.plan(manifest(), state, "test", GamePasses :: any)
				expect(plans[1].action).toBe("update")
				expect(plans[1].id).toBe(500)
			end
		)

		it(
			"retires an id whose declaration is gone",
			function()
				local subject = manifest()
				subject.gamePasses = {}
				local state = lock()
				Manifest.state(state, "test").gamePasses.VIP = 500

				local plans = Sync.plan(subject, state, "test", GamePasses :: any)
				expect(plans).toHaveLength(1)
				expect(plans[1].action).toBe("retire")
				expect(plans[1].id).toBe(500)
			end
		)

		it(
			"reuses an id retired in the same run instead of creating",
			function()
				local subject = manifest()
				subject.gamePasses = { Deluxe = { name = "Deluxe", price = 199 } }
				local state = lock()
				Manifest.state(state, "test").gamePasses.VIP = 500

				local plans = Sync.plan(subject, state, "test", GamePasses :: any)
				expect(plans[1].action).toBe("retire")
				expect(plans[2].action).toBe("revive")
			end
		)

		it(
			"reuses an already parked id",
			function()
				local state = lock()
				Manifest.park(Manifest.state(state, "test"), "gamePasses", { id = 9, name = "Deprecated01" })

				local plans = Sync.plan(manifest(), state, "test", GamePasses :: any)
				expect(plans[1].action).toBe("revive")
			end
		)
	end
)

describe(
	"codegen",
	function()
		it(
			"omits an environment with no universe",
			function()
				local found = string.find(Codegen.render(manifest(), lock(), game()), '= "live"', 1, true)
				expect(found).toBeNil()
			end
		)

		it(
			"falls back to the declared default, never to live",
			function()
				expect(Codegen.render(manifest(), lock(), game())).toContain('or "test"')
			end
		)

		it(
			"leaves out the badge table when badges are off",
			function()
				local subject = manifest()
				subject.options = { badges = false }
				local found = string.find(Codegen.render(subject, lock(), game()), "Badges", 1, true)
				expect(found).toBeNil()
			end
		)

		it(
			"carries the ids recorded in the lock",
			function()
				local state = lock()
				Manifest.state(state, "test").gamePasses.VIP = 4242
				expect(Codegen.render(manifest(), state, game())).toContain("test = 4242")
			end
		)
	end
)

return nil
