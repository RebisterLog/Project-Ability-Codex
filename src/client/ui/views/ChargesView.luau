const ReplicatedStorage = game:GetService("ReplicatedStorage")

const Fusion = require(ReplicatedStorage.shared.packages.Fusion)

const Children = Fusion.Children
type UsedAs<T> = Fusion.UsedAs<T>

export type ChargePalette = {
	Background: Color3,
	Progress: Color3,
	Warning: Color3,
	Requirement: Color3,
}

export type ChargeCell = {
	Palette: ChargePalette,
	Order: number,
	Ratio: UsedAs<number>,
	Warning: UsedAs<number>,
	Idle: UsedAs<number>,
	Requirements: UsedAs<{ number }>,
}

return function(
	scope: Fusion.Scope,
	props: {
		Adornee: UsedAs<Instance?>,
		Charges: UsedAs<{ [string]: ChargeCell }>,
	}
)
	const bars = scope:ForPairs(props.Charges, function(use, cellScope, id, cell)
		const fade = cellScope:Computed(function(use)
			return 0.5 * math.clamp(use(cell.Idle), 0, 1)
		end)

		const progressSize = cellScope:Computed(function(use)
			return UDim2.fromScale(1, math.clamp(use(cell.Ratio), 0, 1))
		end)

		const warningTransparency = cellScope:Computed(function(use)
			return 1 - (1 - math.clamp(use(fade), 0, 1)) * math.clamp(use(cell.Warning), 0, 1)
		end)

		return id,
			cellScope:New("Frame")({
				Name = `{id}Bar`,
				BackgroundColor3 = cell.Palette.Background,
				BackgroundTransparency = fade,
				BorderSizePixel = 0,
				ClipsDescendants = true,
				LayoutOrder = cell.Order,
				Size = UDim2.fromScale(0.05, 0.75),

				[Children] = {
					cellScope:New("UICorner")({
						BottomLeftRadius = UDim.new(0.5, 0),
						BottomRightRadius = UDim.new(0.5, 0),
						CornerRadius = UDim.new(0.5, 0),
						TopLeftRadius = UDim.new(0.5, 0),
						TopRightRadius = UDim.new(0.5, 0),
					}),

					cellScope:New("Frame")({
						Name = "Progress",
						AnchorPoint = Vector2.new(0, 1),
						BackgroundColor3 = cell.Palette.Progress,
						BackgroundTransparency = fade,
						BorderSizePixel = 0,
						Position = UDim2.fromScale(0, 1),
						Size = progressSize,
						ZIndex = 2,

						[Children] = {
							cellScope:New("UICorner")({
								BottomLeftRadius = UDim.new(0.5, 0),
								BottomRightRadius = UDim.new(0.5, 0),
								CornerRadius = UDim.new(0.5, 0),
								TopLeftRadius = UDim.new(0.5, 0),
								TopRightRadius = UDim.new(0.5, 0),
							}),
						},
					}),

					cellScope:ForPairs(cell.Requirements, function(use, markScope, index, ratio)
						return index,
							markScope:New("Frame")({
								Name = `SkillRequirement{index}`,
								AnchorPoint = Vector2.new(1, 0),
								BackgroundColor3 = cell.Palette.Requirement,
								BackgroundTransparency = fade,
								BorderColor3 = Color3.new(),
								BorderSizePixel = 0,
								Position = UDim2.fromScale(1, 1 - math.clamp(ratio, 0, 1)),
								Size = UDim2.fromScale(1, 0.01),
								ZIndex = 5,
							})
					end),

					cellScope:New("Frame")({
						Name = "Warning",
						AnchorPoint = Vector2.new(0, 1),
						BackgroundColor3 = cell.Palette.Warning,
						BackgroundTransparency = warningTransparency,
						BorderSizePixel = 0,
						Position = UDim2.fromScale(0, 1),
						Size = UDim2.fromScale(1, 0.5),

						[Children] = {
							cellScope:New("UICorner")({
								BottomLeftRadius = UDim.new(0.5, 0),
								BottomRightRadius = UDim.new(0.5, 0),
								CornerRadius = UDim.new(),
								TopLeftRadius = UDim.new(),
								TopRightRadius = UDim.new(),
							}),
						},
					}),
				},
			})
	end)

	return scope:New("BillboardGui")({
		Name = "Charges",
		Active = true,
		Adornee = props.Adornee,
		AlwaysOnTop = true,
		ClipsDescendants = true,
		LightInfluence = 1,
		Parent = props.Adornee,
		Size = UDim2.fromScale(2, 5),
		StudsOffsetWorldSpace = Vector3.new(-3, -0.25, 0),
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,

		[Children] = {
			scope:New("Frame")({
				Name = "Charges",
				BackgroundTransparency = 1,
				BorderSizePixel = 0,
				Size = UDim2.fromScale(1, 1),

				[Children] = {
					scope:New("UIListLayout")({
						FillDirection = Enum.FillDirection.Horizontal,
						HorizontalAlignment = Enum.HorizontalAlignment.Right,
						Padding = UDim.new(0.1, 0),
						SortOrder = Enum.SortOrder.LayoutOrder,
					}),
					bars,
				},
			}),
		},
	})
end
