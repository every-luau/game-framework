--!strict

local Constants = require("@game/ReplicatedStorage/Shared/Inventory/InventoryConstants")
local Remotes = require("@game/ReplicatedStorage/Shared/Inventory/InventoryRemotes")

local InventoryController = {}

local items: { [string]: Remotes.Item } = {}

function InventoryController.get(id: string): Remotes.Item?
	return items[id]
end

function InventoryController.start()
	for _, id in Constants.STARTING_ITEMS do
		items[id] = { id = id, count = 0 }
	end
end

return InventoryController
