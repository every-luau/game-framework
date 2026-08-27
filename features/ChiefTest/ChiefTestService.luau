--!strict

local ChiefTestService = {
	Status = "Created",
}

function ChiefTestService.OnInit(self: Self)
	assert(self.Status == "Created", "ChiefTestService initialized more than once")
	self.Status = "Initialized"
	print("[ChiefTestService] OnInit passed")
end

function ChiefTestService.OnStart(self: Self)
	assert(self.Status == "Initialized", "Chief started the service before OnInit completed")
	self.Status = "Started"
	print("[ChiefTestService] OnStart passed")
end

function ChiefTestService.PlayerAdded(_self: Self, player: Player)
	print(`[ChiefTestService] PlayerAdded passed for {player.Name}`)
end

type Self = typeof(ChiefTestService)

return ChiefTestService
