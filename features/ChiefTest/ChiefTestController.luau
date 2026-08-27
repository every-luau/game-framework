--!strict

const ChiefTestController = {
	Status = "Created",
}

function ChiefTestController.OnInit (self: Self)
	assert (self.Status == "Created", "ChiefTestController initialized more than once")
	self.Status = "Initialized"
	print ("[ChiefTestController] OnInit passed")
end

function ChiefTestController.OnStart (self: Self)
	assert (self.Status == "Initialized", "Chief started the controller before OnInit completed")
	self.Status = "Started"
	print ("[ChiefTestController] OnStart passed")
end

function ChiefTestController.PlayerAdded (_self: Self, player: Player)
	print (`[ChiefTestController] PlayerAdded passed for {player.Name}`)
end

type Self = typeof(ChiefTestController)

return ChiefTestController
