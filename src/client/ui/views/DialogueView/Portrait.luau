--!strict

const ReplicatedStorage = game:GetService("ReplicatedStorage")
const Fusion = require(ReplicatedStorage.shared.packages.Fusion)
const Children = Fusion.Children
const peek = Fusion.peek

return function(
	scope: Fusion.Scope,
	props: {
		Model: Fusion.UsedAs<Model?>,
		DisplayName: Fusion.UsedAs<string>,
	}
)
	const portraitScope = scope:innerScope()
	const camera = portraitScope:New("Camera")({ FieldOfView = 35 })
	const world = portraitScope:New("WorldModel")({ Name = "PortraitWorld" })
	const viewport = portraitScope:New("ViewportFrame")({
		Name = "CharacterViewport",
		BackgroundTransparency = 1,
		CurrentCamera = camera,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 3,
		[Children] = { camera, world },
	})
	local clone: Model? = nil
	local function clear()
		if clone then
			clone:Destroy()
			clone = nil
		end
	end
	local function frame()
		const size = viewport.AbsoluteSize
		if clone == nil or size.X <= 0 or size.Y <= 0 then return end
		const bounds, dimensions = clone:GetBoundingBox()
		const vertical = math.tan(math.rad(camera.FieldOfView / 2))
		const distance = math.max(
			dimensions.Y / 2 / vertical,
			dimensions.X / 2 / (vertical * size.X / size.Y)
		) + dimensions.Z / 2
		const center = bounds.Position
		camera.CFrame = CFrame.lookAt(center + Vector3.new(0, 0, -distance * 1.1), center)
		camera.Focus = CFrame.new(center)
	end
	table.insert(portraitScope, clear)
	table.insert(portraitScope, viewport:GetPropertyChangedSignal("AbsoluteSize"):Connect(frame))
	portraitScope:Observer(props.Model):onBind(function()
		clear()
		const model = peek(props.Model)
		if model == nil then return end
		const archivable = model.Archivable
		model.Archivable = true
		clone = model:Clone()
		model.Archivable = archivable
		if clone == nil then return end
		for _, descendant in clone:GetDescendants() do
			if descendant:IsA("BasePart") then
				descendant.Anchored = true
			elseif descendant:IsA("LuaSourceContainer") then
				descendant:Destroy()
			end
		end
		clone:PivotTo(CFrame.new())
		clone.Parent = world
		frame()
	end)

	return portraitScope:New("Frame")({
		Name = "Portrait",
		BackgroundTransparency = 1,
		Position = UDim2.fromScale(0.014226, 0),
		Size = UDim2.fromScale(0.320095, 0.924559),
		ZIndex = 3,
		[Children] = {
			viewport,
			portraitScope:New("TextLabel")({
				Name = "Name",
				BackgroundTransparency = 1,
				FontFace = Font.new("rbxasset://fonts/families/RobotoCondensed.json"),
				Position = UDim2.fromScale(0.159259, 0.829861),
				Size = UDim2.fromScale(0.7, 0.071181),
				Text = props.DisplayName,
				TextColor3 = Color3.new(1, 1, 1),
				TextScaled = true,
				TextXAlignment = Enum.TextXAlignment.Left,
				ZIndex = 4,
				[Children] = {
					portraitScope:New("UITextSizeConstraint")({
						MaxTextSize = 38,
						MinTextSize = 10,
					}),
					portraitScope:New("UIStroke")({ Thickness = 1.25 }),
				},
			}),
		},
	})
end
