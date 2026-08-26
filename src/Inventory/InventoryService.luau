--!strict

local Signal = require("@framework/Signal")
local Constants = require("@game/ReplicatedStorage/Shared/Inventory/InventoryConstants")
local Remotes = require("@game/ReplicatedStorage/Shared/Inventory/InventoryRemotes")

type Item = Remotes.Item
type Inventory = { [string]: Item }

local InventoryService = {}

InventoryService.changed = Signal.new()

local inventories: { [Player]: Inventory } = {}

function InventoryService.give(player: Player, id: string, count: number)
	local inventory = inventories[player]

	if not inventory then
		inventory = {}
		inventories[player] = inventory
	end

	local item: Item = inventory[id] or { id = id, count = 0 }
	item.count = math.min(item.count + count, Constants.MAX_STACK)
	inventory[id] = item

	InventoryService.changed:Fire(player, item)
end

function InventoryService.start()
	game:GetService("Players").PlayerRemoving:Connect(function(player)
		inventories[player] = nil
	end)
end

return InventoryService
