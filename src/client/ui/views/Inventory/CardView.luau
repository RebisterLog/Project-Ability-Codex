const ReplicatedStorage = game:GetService("ReplicatedStorage")

const Fusion = require(ReplicatedStorage.shared.packages.Fusion)

const Children = Fusion.Children
const OnEvent = Fusion.OnEvent
type UsedAs<T> = Fusion.UsedAs<T>

const CardView = function(
	scope: Fusion.Scope,
	props: {
		Name: UsedAs<string>,
		Icon: UsedAs<string>,
		RarityColor: Color3 | ColorSequence,
		OnClick: () -> (),
	}
)
	const iconVisible = scope:Computed(function(use)
		return use(props.Icon) ~= ""
	end)

	const rarityGradient = if typeof(props.RarityColor) == "ColorSequence"
		then props.RarityColor :: ColorSequence
		else ColorSequence.new(props.RarityColor :: Color3)

	const function darken(gradient: ColorSequence): ColorSequence
		const function dark(keypoint: ColorSequenceKeypoint): Color3
			return Color3.new(
				keypoint.Value.R / 1.5,
				keypoint.Value.G / 1.5,
				keypoint.Value.B / 1.5
			)
		end

		const stops = {}
		for _, keypoint in gradient.Keypoints do
			table.insert(stops, ColorSequenceKeypoint.new(keypoint.Time, dark(keypoint)))
		end
		return ColorSequence.new(stops)
	end

	const fillGradient = darken(rarityGradient)

	return scope:Button(scope:New("ImageButton")({
		Name = "Card",
		AnchorPoint = Vector2.new(0.5, 0.5),
		AutoButtonColor = false,
		BackgroundTransparency = 1,
		Image = "",
		Position = UDim2.fromScale(0.5, 0.5),
		ScaleType = Enum.ScaleType.Fit,
		Size = UDim2.fromScale(0.161, 0.146),

		[OnEvent("MouseButton1Click")] = function()
			props.OnClick()
		end,

		[Children] = {
			scope:New("Frame")({
				Name = "RarityBorder",
				BackgroundColor3 = Color3.new(1, 1, 1),
				BorderSizePixel = 0,
				Size = UDim2.fromScale(1, 1),
				ZIndex = 1,

				[Children] = {
					scope:New("UIGradient")({
						Name = "RarityGradient",
						Color = rarityGradient,
					}),
					scope:New("UICorner")({
						Name = "Corner",
						CornerRadius = UDim.new(0.01, 2),
					}),
				},
			}),

			scope:New("Frame")({
				Name = "Fill",
				BackgroundColor3 = Color3.fromRGB(42, 36, 29),
				BackgroundTransparency = 0.1,
				BorderSizePixel = 0,
				Position = UDim2.fromOffset(2, 2),
				Size = UDim2.new(1, -4, 1, -4),
				ZIndex = 1,

				[Children] = {
					scope:New("UIGradient")({
						Name = "RarityGradient",
						Color = fillGradient,
					}),
					scope:New("UICorner")({
						Name = "Corner",
						CornerRadius = UDim.new(0.01, 2),
					}),
				},
			}),

			scope:New("ImageLabel")({
				Name = "Icon",
				BackgroundTransparency = 1,
				Image = props.Icon,
				Position = UDim2.fromOffset(2, 2),
				ScaleType = Enum.ScaleType.Fit,
				Size = UDim2.new(1, -4, 1, -4),
				Visible = iconVisible,
				ZIndex = 2,
			}),

			scope:New("TextLabel")({
				Name = "Placeholder",
				AnchorPoint = Vector2.new(0.5, 0.5),
				BackgroundTransparency = 1,
				FontFace = Font.new("rbxasset://fonts/families/RobotoCondensed.json"),
				Position = UDim2.fromScale(0.5, 0.41),
				Size = UDim2.fromScale(0.8, 0.1),
				Text = "TEMPLATE",
				TextColor3 = Color3.fromRGB(150, 160, 170),
				TextScaled = true,
				Visible = scope:Computed(function(use)
					return not use(iconVisible)
				end),
				ZIndex = 3,

				[Children] = {
					scope:New("UITextSizeConstraint")({
						Name = "TextSizeCap",
						MaxTextSize = 18,
					}),
				},
			}),

			scope:New("TextLabel")({
				Name = "Name",
				BackgroundColor3 = Color3.fromRGB(42, 36, 29),
				BackgroundTransparency = 0.15,
				FontFace = Font.new("rbxasset://fonts/families/RobotoCondensed.json"),
				Position = UDim2.fromScale(0.06, 0.82),
				Size = UDim2.fromScale(0.88, 0.16),
				Text = props.Name,
				TextColor3 = Color3.fromRGB(232, 232, 232),
				TextScaled = true,
				ZIndex = 3,

				[Children] = {
					scope:New("UITextSizeConstraint")({
						Name = "TextSizeCap",
						MaxTextSize = 22,
					}),
				},
			}),
		},
	}))
end

return CardView
