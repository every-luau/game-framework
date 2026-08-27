--!strict

export type ProductDefinition = {
	Name: string,
	Description: string?,
	Price: number?,
	IsForSale: boolean?,
	IsManagedPricingEnabled: boolean?,
}

export type Configuration = {
	GamePasses: { [string]: ProductDefinition },
	DeveloperProducts: { [string]: ProductDefinition },
}

const configuration: Configuration = {
	GamePasses = {
		VIP = {
			Name = "VIP",
			Description = "Unlocks VIP benefits.",
			Price = 99,
			IsForSale = true,
			IsManagedPricingEnabled = false,
		},
	},
	DeveloperProducts = {
		Coins1000 = {
			Name = "1,000 Coins",
			Description = "Gives you 1,000 Coins.",
			Price = 99,
			IsForSale = true,
			IsManagedPricingEnabled = false,
		},
	},
}

return table.freeze ({
	GamePasses = table.freeze (configuration.GamePasses),
	DeveloperProducts = table.freeze (configuration.DeveloperProducts),
})
