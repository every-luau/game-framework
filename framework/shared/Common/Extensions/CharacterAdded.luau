const Extension = require("@framework/Extension")

const Players = game:GetService("Players")

--- CharacterAdded(self, player, character) - Fires for characters already spawned at wire-up, and for players who join later.
return Extension.new(
	"CharacterAdded",
	function(fire)
		local function onPlayerAdded(player: Player)
			player.CharacterAdded:Connect(function(character: Model)
				fire(player, character)
			end)

			if player.Character then
				fire(player, player.Character)
			end
		end

		Players.PlayerAdded:Connect(onPlayerAdded)

		for _, player in Players:GetPlayers() do
			onPlayerAdded(player)
		end
	end
)
