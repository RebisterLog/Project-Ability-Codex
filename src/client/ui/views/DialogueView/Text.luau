--!strict

const ReplicatedStorage = game:GetService("ReplicatedStorage")
const RunService = game:GetService("RunService")
const Fusion = require(ReplicatedStorage.shared.packages.Fusion)
const Markup = require(ReplicatedStorage.shared.dialogue.Markup)
const Children = Fusion.Children
const peek = Fusion.peek

return function(
	scope: Fusion.Scope,
	props: {
		Text: Fusion.UsedAs<string>,
		AnimationId: Fusion.UsedAs<number>,
		IsShown: Fusion.UsedAs<boolean>,
	}
)
	const textScope = scope:innerScope()
	const elapsed = textScope:Value(0)
	const rows = textScope:Computed(function(use)
		use(props.AnimationId)
		const tokens = Markup.Parse(use(props.Text), 0.04)
		const result: { { [number]: Markup.Token } } = { {} }
		for index, token in tokens do
			if token.Kind == "LineBreak" then
				table.insert(result, {})
			elseif token.Kind == "Grapheme" then
				result[#result][index] = token
			end
		end
		return result
	end)
	const schedule = textScope:Computed(function(use)
		const currentRows = use(rows)
		local endTime = 0
		for _, row in currentRows do
			for _, token in row do
				endTime = math.max(endTime, token.At + 0.06)
			end
		end
		return { IsShown = use(props.IsShown), Rows = currentRows, EndTime = endTime }
	end)
	local heartbeat: RBXScriptConnection? = nil
	local function stop()
		if heartbeat then
			heartbeat:Disconnect()
			heartbeat = nil
		end
	end
	table.insert(textScope, stop)
	textScope:Observer(schedule):onBind(function()
		stop()
		const current = peek(schedule)
		if not current.IsShown then return end
		elapsed:set(0)
		if current.EndTime == 0 then return end
		local time = 0
		heartbeat = RunService.Heartbeat:Connect(function(deltaTime: number)
			time += deltaTime
			elapsed:set(time)
			if time >= current.EndTime then stop() end
		end)
	end)

	return textScope:New("Frame")({
		Name = "Dialogue",
		BackgroundTransparency = 1,
		Position = UDim2.fromScale(0.243405, 0.337079),
		Size = UDim2.fromScale(0.431515, 0.370514),
		ZIndex = 4,
		[Children] = {
			textScope:New("UIListLayout")({ SortOrder = Enum.SortOrder.LayoutOrder }),
			textScope:ForPairs(rows, function(use, rowScope, rowIndex, row)
				return rowIndex,
					rowScope:New("Frame")({
						Name = `Row{rowIndex}`,
						AutomaticSize = Enum.AutomaticSize.Y,
						BackgroundTransparency = 1,
						LayoutOrder = rowIndex,
						Size = UDim2.new(1, 0, 0, 48),
						ZIndex = 4,
						[Children] = {
							rowScope:New("UIListLayout")({
								FillDirection = Enum.FillDirection.Horizontal,
								SortOrder = Enum.SortOrder.LayoutOrder,
								VerticalAlignment = Enum.VerticalAlignment.Top,
								Wraps = true,
							}),
							rowScope:ForPairs(row, function(use, glyphScope, index, token)
								const transparency = glyphScope:Computed(function(use)
									return 1 - math.clamp((use(elapsed) - token.At) / 0.06, 0, 1)
								end)
								return index,
									glyphScope:New("TextLabel")({
										Name = `Glyph{index}`,
										AutomaticSize = Enum.AutomaticSize.X,
										BackgroundTransparency = 1,
										FontFace = Font.new(
											"rbxasset://fonts/families/RobotoCondensed.json",
											if token.Bold
												then Enum.FontWeight.Bold
												else Enum.FontWeight.Regular,
											if token.Italic
												then Enum.FontStyle.Italic
												else Enum.FontStyle.Normal
										),
										LayoutOrder = index,
										Size = UDim2.fromOffset(0, 48),
										Text = token.Text,
										TextColor3 = if token.Color
											then Color3.fromHex(token.Color)
											else Color3.new(1, 1, 1),
										TextSize = 42,
										TextTransparency = transparency,
										TextXAlignment = Enum.TextXAlignment.Left,
										ZIndex = 4,
										[Children] = glyphScope:New("UIStroke")({
											Thickness = 1.25,
											Transparency = transparency,
										}),
									})
							end),
						},
					})
			end),
		},
	})
end
