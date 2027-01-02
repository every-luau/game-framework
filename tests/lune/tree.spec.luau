--!strict

local Lest = require("@lest")
local tree = require("../../src/automations/core/tree")

local describe, it, expect = Lest.describe, Lest.it, Lest.expect

local function node(name: string, class: string, ...: any): any
	return { name = name, class = class, children = { ... } }
end

local function gui(name: string, ...: any): any
	return node("StarterGui", "StarterGui", node(name, "ScreenGui", ...))
end

--- `Shop:ScreenGui(Buy:TextButton)`, which is easier to compare than tables.
local function write(mapped: any): string
	local parts = {}
	for _, child in mapped.children or {} do
		if child.name ~= "*" then
			table.insert(parts, write(child))
		end
	end

	table.sort(parts)
	return `{mapped.name}:{mapped.className}{if #parts > 0 then `({table.concat(parts, " ")})` else ""}`
end

local function merge(lock: any, project: any?): string
	return write((tree.merge(project or { name = "game", className = "DataModel" }, lock)))
end

describe("the instances of the game", function()
	it("adds what is in Studio to what the project has", function()
		local project: any = {
			name = "game",
			className = "DataModel",
			children = {
				{
					name = "ReplicatedStorage",
					className = "ReplicatedStorage",
					children = { { name = "Addons", className = "Folder", filePaths = { "src/addons/shared" } } },
				},
			},
		}

		local lock = {
			root = tree.parse({
				node("ReplicatedStorage", "ReplicatedStorage", node("Addons", "Model"), node("Sword", "Tool", node("Handle", "Part"))),
				node("Workspace", "Workspace", node("Map", "Folder")),
			}),
		}

		expect(merge(lock, project)).toBe(
			"game:DataModel(ReplicatedStorage:ReplicatedStorage(Addons:Folder Sword:Tool(Handle:Part)) Workspace:Workspace(Map:Folder))"
		)
		expect(project.children[1].children[1].filePaths).toEqual({ "src/addons/shared" })
	end)

	it("shows what differs between the instances of the same name", function()
		local lock = {
			root = tree.parse({
				gui("Shop", node("Main", "Frame", node("Title", "TextLabel"), node("Row", "Frame", node("Icon", "ImageLabel")))),
				gui("Shop", node("Main", "Frame", node("Title", "TextLabel"), node("Row", "TextLabel"), node("Buy Now", "TextButton"))),
			}),
		}

		local mapped, definitions = tree.merge({ name = "game", className = "DataModel" }, lock)

		expect((string.gsub(write(mapped), "Frame_%d+", "Frame"))).toBe(
			"game:DataModel(StarterGui:StarterGui(Shop:ScreenGui(Main:Main_Frame(Title:TextLabel))))"
		)
		expect(definitions).toContain("\tIcon: ImageLabel\n")
		expect(definitions).toContain('\t["Buy Now"]: TextButton?\n\tRow: Row_Frame')
	end)

	it("knows every name below an instance, with all that it can be", function()
		local lock = {
			root = tree.parse({
				node("Workspace", "Workspace", node("Map", "Folder", node("Door", "Part"), node("House", "Model", node("Door", "Model")))),
				gui("Hud", node("Door", "ImageLabel")),
			}),
		}
		local mapped: any, definitions = tree.merge({ name = "game", className = "DataModel" }, lock)
		local last = mapped.children[#mapped.children]

		expect(last).toEqual({ name = "*", className = "Game_Descendants" })
		expect(definitions).toContain("declare extern type Game_Descendants with\n\tDoor: ImageLabel | Model | Part\n")
		expect(definitions).toContain("declare extern type Hud_Descendants with\n\tDoor: ImageLabel\nend")
		expect(definitions).toContain("declare extern type House_Descendants with\n\tDoor: Model\nend")
	end)

	it("stays small for a big game", function()
		local function grow(depth: number): any
			local children = {}
			for index = 1, if depth == 0 then 0 else 6 do
				children[index] = grow(depth - 1)
				children[index].name = `N{depth}_{index}`
			end

			return { name = "N", class = "Model", children = children }
		end

		local lock = { root = tree.parse({ node("Workspace", "Workspace", grow(5)) }) }
		local _, definitions = tree.merge({ name = "game", className = "DataModel" }, lock)

		expect(#definitions < 5e6).toBe(true)
	end)

	it("gives each class a name of its own, and never one luau-lsp does not know", function()
		local slot = node("Slot", "Frame", node("2D", "Frame", node("A", "NewThing")))
		local lock = { root = tree.parse({ node("Workspace", "Workspace", node("A", "Model", slot, node("Slot", "Frame")), node("B", "Model", slot, node("Slot", "Part"))) }) }
		local _, definitions = tree.merge({ name = "game", className = "DataModel" }, lock, { Model = true, Frame = true, Part = true })

		expect(definitions).toContain("extends Frame with\n\tA: Instance\n")
		expect(string.find(definitions, "NewThing", 1, true)).toBe(nil)

		local names = {}
		for name in string.gmatch(definitions, "declare extern type (%S+)") do
			expect(names[name]).toBe(nil)
			names[name] = true
		end
	end)

	it("puts every place together, and nothing is optional when only one has it", function()
		local lock = {
			arena = tree.parse({ gui("Hud", node("Time", "TextLabel"), node("Coins", "TextLabel")) }),
			lobby = tree.parse({
				node("StarterGui", "StarterGui", node("Hud", "ScreenGui", node("Name", "TextLabel")), node("Shop", "ScreenGui")),
			}),
		}

		expect(merge(lock)).toBe(
			"game:DataModel(StarterGui:StarterGui(Hud:ScreenGui(Coins:TextLabel Name:TextLabel Time:TextLabel) Shop:ScreenGui))"
		)
	end)

	it("lists the ScreenGuis of every place", function()
		local lock = { arena = tree.parse({ gui("Hud") }), lobby = tree.parse({ gui("Shop"), node("Workspace", "Workspace") }) }

		expect(tree.guis(lock)).toEqual({ "Hud", "Shop" })
	end)

	it("says if a ScreenGui has what the code needs", function()
		local gui = { name = "DemoUI", class = "ScreenGui", children = { { name = "Title", class = "TextLabel" } } }
		local known = { root = { { name = "StarterGui", class = "StarterGui", children = { gui } } } }

		expect(tree.has_gui(known, "DemoUI", { Title = "TextLabel" })).toBe(true)
		expect(tree.has_gui(known, "DemoUI", { Title = "TextButton" })).toBe(false)
		expect(tree.has_gui(known, "ShopUI", {})).toBe(false)
	end)

	it("writes the same text whatever the order, and reads it back", function()
		local one = tree.parse({ gui('a "b"', node("B", "Frame"), node("A", "Frame")), node("Lighting", "Lighting") })
		local other = tree.parse({ node("Lighting", "Lighting"), gui('a "b"', node("A", "Frame"), node("B", "Frame")) })
		local text = tree.encode({ root = one })

		expect(tree.encode({ root = other })).toBe(text)
		expect(tree.parse(require("@lune/serde").decode("json", text).root)).toEqual(one)
	end)

	it("refuses what is not a tree of instances", function()
		for _, raw in { "x", { { name = "A" } }, { node("A", "Screen Gui") }, { gui("A", { name = 1 }) }, { { name = "A", class = "Part", children = "x" } } } :: { any } do
			expect(function()
				tree.parse(raw)
			end).toThrow()
		end
	end)

	it("knows the place by its id, and refuses one it does not know", function()
		local one: any = { places = {}, env_places = { main = {} } }
		local lobby: any = { lobby = 1, arena = 2 }
		local many: any = { places = lobby, env_places = { main = lobby, ana = { lobby = 3, arena = 4 } } }

		expect(tree.place(one, 0)).toBe("root")
		expect(tree.place(many, 2)).toBe("arena")
		expect(tree.place(many, 3)).toBe("lobby")
		expect(function()
			tree.place(many, 0)
		end).toThrow()
	end)
end)
