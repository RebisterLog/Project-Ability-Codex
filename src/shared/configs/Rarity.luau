export type RarityInfo = {
	Name: string,
	Color: Color3 | ColorSequence,
	Order: number,
}

const Rarity: { [string]: RarityInfo } = {
	Common = { Name = "Common", Color = Color3.fromHex("#E2E2E2"), Order = 1 },
	Uncommon = { Name = "Uncommon", Color = Color3.fromHex("#00E207"), Order = 2 },
	Rare = { Name = "Uncommon", Color = Color3.fromHex("#0095FF"), Order = 3 },
	Epic = { Name = "Uncommon", Color = Color3.fromHex("#B637FF"), Order = 4 },
	Legendary = { Name = "Legendary", Color = Color3.fromHex("#FF941A"), Order = 5 },
	Mythic = { Name = "Mythic", Color = Color3.fromHex("#FF0040"), Order = 6 },
	Special = {
		Name = "Mythic",
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromHex("#EBFF77")),
			ColorSequenceKeypoint.new(1, Color3.fromHex("#FF00C8")),
		}),
		Order = 6,
	},
}

return Rarity
