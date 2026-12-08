--!strict

return {
	Name = "giveItem",
	Aliases = { "gi" },
	Description = "Gives inventory materials to selected players",
	Group = "Admin",
	Args = {
		{
			Type = "players",
			Name = "targets",
			Description = "Players to receive the items",
		},
		{
			Type = "item",
			Name = "itemId",
			Description = "Item ID: Rock, Stick or IronIngot",
		},
		{
			Type = "positiveInteger",
			Name = "amount",
			Description = "Quantity per player (defaults to 1)",
			Default = 1,
		},
	},
}
