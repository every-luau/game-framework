--!strict

local fs = require("@lune/fs")

local Lest = require("@lest")
local templates = require("../../src/automations/core/templates")

local describe, it, expect = Lest.describe, Lest.it, Lest.expect

local function starts(path: string, guis: { string }): string
	return templates.of_file(path, guis) or ""
end

local function has(text: string, part: string): boolean
	return string.find(text, part, 1, true) ~= nil
end

describe("the ScreenGui of an interface", function()
	it("is the one with its name", function()
		expect((templates.gui("Shop", { "HomeGui", "ShopUI" }) :: any).name).toBe("ShopUI")
		expect((templates.gui("Shop", { "HomeUI", "ShopGui" }) :: any).is_known).toBe(true)
		expect((templates.gui("Shop", { "Shop" }) :: any).name).toBe("Shop")
	end)

	it("is named like the others when Studio does not have it", function()
		expect((templates.gui("Shop", { "HomeGui", "BagGui", "TopUI" }) :: any).name).toBe("ShopGui")
		expect((templates.gui("Shop", { "HomeUI" }) :: any).name).toBe("ShopUI")
		expect((templates.gui("Shop", { "HomeUI" }) :: any).is_known).toBe(false)
	end)

	it("is made in code when the game draws nothing in Studio", function()
		expect(templates.gui("Shop", {})).toBe(nil)
	end)
end)

describe("a file made by hand", function()
	it("gets what its name says", function()
		for _, part in templates.parts() do
			local text = starts(`src/features/Shop/Shop{part}.luau`, {})

			expect(has(text, "--!strict")).toBe(true)
			expect(has(text, "__")).toBe(has(text, "__index"))
			expect(has(text, "__NAME__") or has(text, "__FOLDER__") or has(text, "__PLACE__")).toBe(false)
		end
	end)

	it("requires nothing that may not be there", function()
		for _, part in templates.parts() do
			expect(has(starts(`src/features/lobby/Shop/Shop{part}.luau`, { "ShopUI" }), "@features")).toBe(false)
		end
	end)

	it("shows the ScreenGui of Studio", function()
		expect(has(starts("src/features/Shop/ShopInterface.luau", { "ShopGui" }), 'stream.ui("ShopGui")')).toBe(true)
		expect(has(starts("src/features/Shop/ShopInterface.luau", {}), "Design.create")).toBe(true)
	end)

	it("opens the interface that is next to it", function()
		local folder = "src/features/SpecOnly"
		fs.writeDir(folder)
		fs.writeFile(`{folder}/BagInterface.luau`, "return nil\n")

		local ok, text = pcall(starts, `{folder}/BagController.luau`, {})
		fs.removeDir(folder)

		expect(ok).toBe(true)
		expect(has(text, 'require("@features/SpecOnly/BagInterface")')).toBe(true)
		expect(has(text, "BagInterface:open()")).toBe(true)
	end)

	it("stays as it is when its name says nothing", function()
		expect(templates.of_file("src/features/Shop/Prices.luau", {})).toBe(nil)
		expect(templates.of_file("src/features/Shop/Service.luau", {})).toBe(nil)
		expect(templates.of_file("src/addons/server/ShopService.luau", {})).toBe(nil)
	end)
end)

describe("the empty files", function()
	local function make(): ({ [string]: string }, () -> { string })
		local disk: { [string]: string } = {}
		local seen: templates.Seen = { done = {}, empty = {} }

		return disk, function()
			local paths = {}
			for path in disk do
				table.insert(paths, path)
			end

			return templates.find_empty(seen, paths, function(path)
				return disk[path]
			end)
		end
	end

	it("gives a file that stays empty, once", function()
		local disk, turn = make()
		disk.a = "\n"

		expect(#turn()).toBe(0)
		expect(turn()[1]).toBe("a")
		expect(#turn()).toBe(0)
	end)

	it("leaves a file that something is writing", function()
		local disk, turn = make()
		disk.a = ""
		turn()
		disk.a = "return 1"

		expect(#turn()).toBe(0)
		disk.a = ""
		turn()
		expect(#turn()).toBe(0)
	end)

	it("knows a file that was deleted and made again", function()
		local disk, turn = make()
		disk.a = "return 1"
		turn()
		disk.a = nil :: any
		turn()
		disk.a = ""
		turn()

		expect(turn()[1]).toBe("a")
	end)
end)
