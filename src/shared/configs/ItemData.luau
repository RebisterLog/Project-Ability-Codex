--!strict

export type ItemDefinition = {
	DisplayName: string,
	Description: string,
	Icon: string,
	Rarity: string,
	Stackable: boolean?,
}

local ItemData: { [string]: ItemDefinition } = {
	Rock = {
		DisplayName = "Rock",
		Description = "A common stone.",
		Icon = "rbxassetid://177815370",
		Rarity = "Common",
	};
	
	Stick = {
		DisplayName = "Stick",
		Description = "A wooden stick.",
		Icon = "rbxassetid://7248264425",
		Rarity = "Common",
	};
	
	IronIngot = {
		DisplayName = "Iron Ingot",
		Stackable = true,
		Description = "A refined iron ingot.",
		Icon = "rbxassetid://388003731",
		Rarity = "Common",
	};
}

return table.freeze(ItemData)
