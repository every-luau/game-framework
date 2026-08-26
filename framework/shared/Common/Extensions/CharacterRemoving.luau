const Extension = require("@framework/Extension")

const Players = game:GetService("Players")

--- CharacterRemoving(self, player, character)
return Extension.new(
	"CharacterRemoving",
	function(fire)
		local function onPlayerAdded(player: Player)
			player.CharacterRemoving:Connect(function(character: Model)
				fire(player, character)
			end)
		end

		Players.PlayerAdded:Connect(onPlayerAdded)

		for _, player in Players:GetPlayers() do
			onPlayerAdded(player)
		end
	end
)
