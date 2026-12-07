const GHOST_COLOR = Color3.fromRGB(175, 221, 255)
const GHOST_TEXTURE = Content.fromUri("rbxassetid://106496001794163")

type GhostFormData = {
	Character: Model?,
}

type SavedProperty = {
	Object: any,
	Property: string,
	Value: any,
}

type ActiveState = {
	Saved: { SavedProperty },
	Connection: RBXScriptConnection,
}

const Active: { [Model]: ActiveState } = {}

const function saveProperty(saved: { SavedProperty }, object: Instance, property: string)
	table.insert(saved, {
		Object = object,
		Property = property,
		Value = (object :: any)[property],
	})
end

local function restoreProperties(saved: { SavedProperty })
	for i = #saved, 1, -1 do
		const entry = saved[i]
		const object = entry.Object :: any
		object[entry.Property] = entry.Value
	end
	table.clear(saved)
end

local function release(character: Model, restore: boolean)
	const state = Active[character]
	if not state then return end

	Active[character] = nil
	state.Connection:Disconnect()
	if restore then
		restoreProperties(state.Saved)
	else
		table.clear(state.Saved)
	end
end

return {
	Validate = function(self, data: GhostFormData)
		return data ~= nil
			and typeof(data.Character) == "Instance"
			and (data.Character :: Instance):IsA("Model")
	end,

	onStart = function(self, data: GhostFormData)
		const character = data.Character
		if not character then return end

		release(character, true)

		const saved: { SavedProperty } = {}

		for _, part in character:QueryDescendants("BasePart") :: { BasePart } do
			saveProperty(saved, part, "Color")
			part.Color = GHOST_COLOR
			-- Parts already at Transparency 1 (e.g. HumanoidRootPart) must stay invisible.
			if part.Transparency < 1 then
				saveProperty(saved, part, "Transparency")
				part.Transparency = 0
			end

			if part:IsA("MeshPart") then
				saveProperty(saved, part, "TextureContent")
				part.TextureContent = GHOST_TEXTURE
			end
		end

		for _, mesh in character:QueryDescendants("SpecialMesh") :: { SpecialMesh } do
			saveProperty(saved, mesh, "TextureContent")
			mesh.TextureContent = GHOST_TEXTURE
		end

		for _, texture in character:QueryDescendants("Decal,Texture") :: { Decal | Texture } do
			saveProperty(saved, texture, "Color3")
			texture.Color3 = GHOST_COLOR
			if texture.Transparency < 1 then
				saveProperty(saved, texture, "Transparency")
				texture.Transparency = 0
			end
			saveProperty(saved, texture, "TextureContent")
			texture.TextureContent = GHOST_TEXTURE
		end

		const connection = character.Destroying:Connect(function()
			Active[character] = nil
			table.clear(saved)
		end)
		Active[character] = { Saved = saved, Connection = connection }
	end,

	onStop = function(self, data: GhostFormData)
		const character = data.Character
		if not character then return end

		release(character, true)
	end,
}
