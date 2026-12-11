--!strict

const ReplicatedStorage = game:GetService("ReplicatedStorage")
const TweenService = game:GetService("TweenService")
const UserInputService = game:GetService("UserInputService")
const Fusion = require(ReplicatedStorage.shared.packages.Fusion)
const Tree = require(ReplicatedStorage.shared.dialogue.Tree)
const Text = require(script.Text)
const Portrait = require(script.Portrait)
const Children = Fusion.Children
const OnEvent = Fusion.OnEvent
const OnChange = Fusion.OnChange
const peek = Fusion.peek
const FontFace = Font.new("rbxasset://fonts/families/RobotoCondensed.json")

type State = {
	IsShown: boolean,
	Model: Model?,
	DisplayName: string,
	Replies: { Tree.Reply },
	ReplyIndex: number,
	Answers: { number },
	Busy: boolean,
	AnimationId: number,
}

return function(
	scope: Fusion.Scope,
	props: {
		State: Fusion.UsedAs<State>,
		OnContinue: () -> (),
		OnSkip: () -> (),
		OnSelectAnswer: (number) -> (),
		OnClose: () -> (),
	}
)
	const viewScope = scope:innerScope()
	const drawable = viewScope:Value(peek(props.State))
	const canvasScale = viewScope:Value(1)
	const visible = viewScope:Value(false)
	const enabled = viewScope:Computed(function(use)
		const state = use(props.State)
		return state.IsShown and not state.Busy
	end)
	const model = viewScope:Computed(function(use)
		return if use(visible) then use(drawable).Model else nil
	end)
	const displayName = viewScope:Computed(function(use)
		return use(drawable).DisplayName
	end)
	const animationId = viewScope:Computed(function(use)
		return use(drawable).AnimationId
	end)
	const isShown = viewScope:Computed(function(use)
		return use(props.State).IsShown
	end)
	const text = viewScope:Computed(function(use)
		const state = use(drawable)
		const reply = state.Replies[state.ReplyIndex]
		return if reply then reply.Text else ""
	end)
	const answers = viewScope:Computed(function(use)
		return use(drawable).Answers
	end)
	const hasChoices = viewScope:Computed(function(use)
		const state = use(drawable)
		const reply = state.Replies[state.ReplyIndex]
		return reply ~= nil and reply.Answers ~= nil and #reply.Answers > 0
	end)
	const noChoices = viewScope:Computed(function(use)
		return not use(hasChoices)
	end)

	local function button(
		buttonScope: Fusion.Scope,
		name: string,
		image: string,
		label: Fusion.UsedAs<string>,
		size: UDim2,
		position: UDim2,
		onActivate: () -> (),
		shown: Fusion.UsedAs<boolean>?
	)
		const instance = buttonScope:Button(buttonScope:New("ImageButton")({
			Name = name,
			Active = enabled,
			Selectable = enabled,
			AutoButtonColor = false,
			BackgroundTransparency = 1,
			Image = image,
			Position = position,
			ScaleType = Enum.ScaleType.Crop,
			Size = size,
			Visible = if shown == nil then true else shown,
			ZIndex = 6,
			[OnEvent("Activated")] = function()
				if peek(enabled) then onActivate() end
			end,
			[Children] = {
				buttonScope:New("TextLabel")({
					Name = "Label",
					AnchorPoint = Vector2.new(0.5, 0.5),
					BackgroundTransparency = 1,
					FontFace = FontFace,
					Position = UDim2.fromScale(0.5, 0.5),
					Size = UDim2.fromScale(0.95, 0.824),
					Text = label,
					TextColor3 = Color3.new(1, 1, 1),
					TextScaled = true,
					ZIndex = 7,
					[Children] = {
						buttonScope:New("UITextSizeConstraint")({
							MaxTextSize = 32,
							MinTextSize = 10,
						}),
						buttonScope:New("UIStroke")({ Thickness = 1.5 }),
					},
				}),
				buttonScope:New("UIShadow")({
					Offset = UDim2.fromScale(0.03, 0.3),
					Transparency = 0.1,
				}),
			},
		}))
		local focusTween: Tween? = nil
		local function focus(focused: boolean)
			if focusTween then focusTween:Cancel() end
			focusTween = TweenService:Create(instance, TweenInfo.new(0.1), {
				Size = if focused and instance.Active
					then UDim2.fromScale(size.X.Scale * 1.1, size.Y.Scale * 1.1)
					else size,
			})
			focusTween:Play()
		end
		table.insert(
			buttonScope,
			instance.SelectionGained:Connect(function()
				focus(true)
			end)
		)
		table.insert(
			buttonScope,
			instance.SelectionLost:Connect(function()
				focus(false)
			end)
		)
		table.insert(
			buttonScope,
			UserInputService.WindowFocusReleased:Connect(function()
				focus(false)
			end)
		)
		table.insert(buttonScope, function()
			if focusTween then focusTween:Cancel() end
		end)
		return instance
	end

	const choiceButtons = viewScope:ForPairs(
		answers,
		function(use, answerScope, displayIndex, answerIndex)
			const state = use(drawable)
			const reply = state.Replies[state.ReplyIndex]
			const label = reply.Answers[answerIndex].Text
			return displayIndex,
				answerScope:New("Frame")({
					Name = `Answer{answerIndex}`,
					BackgroundTransparency = 1,
					LayoutOrder = displayIndex,
					Size = UDim2.fromScale(1, 0.263),
					[Children] = button(
						answerScope,
						"Button",
						"rbxassetid://109038442382383",
						label,
						UDim2.fromScale(0.722134, 0.823752),
						UDim2.fromScale(0, 0),
						function()
							const state = peek(props.State)
							const reply = state.Replies[state.ReplyIndex]
							if
								table.find(state.Answers, answerIndex)
								and reply.Answers[answerIndex]
							then
								props.OnSelectAnswer(answerIndex)
							end
						end
					),
				})
		end
	)
	const stars = {}
	for _, decoration in
		{
			{ "StarSmallLeft", 0.037285, 0.273114, 0.027386, 0.076565, 27 },
			{ "StarLargeLeft", 0.00593, 0.27287, 0.04742, 0.13162, 0 },
			{ "StarSmallRight", 0.68109, 0.60995, 0.02905, 0.07865, 26.7 },
			{ "StarMediumRight", 0.61115, 0.68539, 0.03616, 0.10112, 0 },
			{ "StarLargeRight", 0.63426, 0.61637, 0.07825, 0.21027, 22.9 },
		}
	do
		table.insert(
			stars,
			viewScope:New("ImageLabel")({
				Name = decoration[1],
				BackgroundTransparency = 1,
				Image = "rbxassetid://100783737346401",
				Position = UDim2.fromScale(decoration[2], decoration[3]),
				Size = UDim2.fromScale(decoration[4], decoration[5]),
				Rotation = decoration[6],
				ZIndex = 5,
				[Children] = viewScope:New("UIAspectRatioConstraint")({ AspectRatio = 1 }),
			})
		)
	end

	const overlay = viewScope:New("CanvasGroup")({
		Name = "DialogueOverlay",
		BackgroundTransparency = 1,
		GroupTransparency = 1,
		Position = UDim2.fromScale(0, 0.03),
		Size = UDim2.fromScale(1, 1),
		Visible = visible,
		ZIndex = 10,
		[Children] = viewScope:New("Frame")({
			Name = "Root",
			AnchorPoint = Vector2.new(0.5, 0.5),
			BackgroundTransparency = 1,
			Position = UDim2.fromScale(0.5, 0.725),
			Size = UDim2.fromScale(0.769889, 0.447391),
			[OnChange("AbsoluteSize")] = function(size: Vector2)
				canvasScale:set(size.X / 1478)
			end,
			[Children] = {
				viewScope:New("UIAspectRatioConstraint")({ AspectRatio = 2.70787 }),
				viewScope:New("Frame")({
					Name = "Canvas",
					BackgroundTransparency = 1,
					Size = UDim2.fromOffset(1478, 546),
					[Children] = {
						viewScope:New("UIScale")({ Scale = canvasScale }),
						viewScope:New("Frame")({
							Name = "Panel",
							BackgroundTransparency = 1,
							Position = UDim2.fromScale(0.0249, 0.31782),
							Size = UDim2.fromScale(0.66509, 0.68218),
							[Children] = {
								viewScope:New("ImageLabel")({
									Name = "Base",
									BackgroundTransparency = 1,
									Image = "rbxassetid://84996665326627",
									Size = UDim2.fromScale(1, 1),
									ZIndex = 2,
								}),
								viewScope:New("ImageLabel")({
									Name = "Fill",
									BackgroundTransparency = 1,
									Image = "rbxassetid://139916593314704",
									Size = UDim2.fromScale(0.973249, 0.897607),
								}),
							},
						}),
						stars,
						Portrait(viewScope, { Model = model, DisplayName = displayName }),
						Text(
							viewScope,
							{ Text = text, AnimationId = animationId, IsShown = isShown }
						),
						viewScope:New("Frame")({
							Name = "Answers",
							BackgroundTransparency = 1,
							Position = UDim2.fromScale(0.75, 0.334),
							Size = UDim2.fromScale(0.270895, 0.415731),
							[Children] = {
								viewScope:New("UIListLayout")({
									Padding = UDim.new(0.045, 0),
									SortOrder = Enum.SortOrder.LayoutOrder,
								}),
								choiceButtons,
								viewScope:New("Frame")({
									Name = "End",
									BackgroundTransparency = 1,
									LayoutOrder = 999,
									Size = UDim2.fromScale(1, 0.263),
									[Children] = button(
										viewScope,
										"Close",
										"rbxassetid://129430743230827",
										"End",
										UDim2.fromScale(0.722, 0.824),
										UDim2.fromScale(0, 0),
										props.OnClose
									),
								}),
							},
						}),
						button(
							viewScope,
							"Continue",
							"rbxassetid://99286911847323",
							"Continue",
							UDim2.fromScale(0.12789, 0.1035),
							UDim2.fromScale(0.523589, 0.860401),
							props.OnContinue,
							noChoices
						),
						button(
							viewScope,
							"Skip",
							"rbxassetid://133951000903174",
							"Skip",
							UDim2.fromScale(0.12954, 0.17504),
							UDim2.fromScale(0.6513, 0.831169),
							props.OnSkip,
							noChoices
						),
					},
				}),
			},
		}),
	})
	local tween: Tween? = nil
	local completion: RBXScriptConnection? = nil
	local lastShown: boolean? = nil
	local function cancel()
		if completion then
			completion:Disconnect()
			completion = nil
		end
		if tween then
			tween:Cancel()
			tween:Destroy()
			tween = nil
		end
	end
	table.insert(viewScope, cancel)
	viewScope:Observer(props.State):onBind(function()
		const state = peek(props.State)
		if state.IsShown then drawable:set(state) end
		if lastShown == state.IsShown then return end
		lastShown = state.IsShown
		cancel()
		if state.IsShown then visible:set(true) end
		if not peek(visible) then return end
		tween = TweenService:Create(
			overlay,
			TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{
				GroupTransparency = if state.IsShown then 0 else 1,
				Position = UDim2.fromScale(0, if state.IsShown then 0 else 0.03),
			}
		)
		completion = tween.Completed:Connect(function(playbackState: Enum.PlaybackState)
			if playbackState == Enum.PlaybackState.Completed and not peek(props.State).IsShown then
				visible:set(false)
			end
			cancel()
		end)
		tween:Play()
	end)
	return overlay
end
