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

const Active: { [Model]: { SavedProperty } } = {}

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

return {
	Validate = function(self, data: GhostFormData)
		return data ~= nil
			and typeof(data.Character) == "Instance"
			and (data.Character :: Instance):IsA("Model")
	end,

	onStart = function(self, data: GhostFormData)
		const character = data.Character
		if not character then return end

		const previous = Active[character]
		if previous then
			Active[character] = nil
			restoreProperties(previous)
		end

		const saved: { SavedProperty } = {}

		for _, part in character:QueryDescendants("BasePart") :: { BasePart } do
			saveProperty(saved, part, "Color")
			part.Color = GHOST_COLOR
			saveProperty(saved, part, "Transparency")
			part.Transparency = 0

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
			saveProperty(saved, texture, "Transparency")
			texture.Transparency = 0
			saveProperty(saved, texture, "TextureContent")
			texture.TextureContent = GHOST_TEXTURE
		end

		Active[character] = saved
	end,

	onStop = function(self, data: GhostFormData)
		const character = data.Character
		if not character then return end

		const saved = Active[character]
		if not saved then return end

		Active[character] = nil
		restoreProperties(saved)
	end,
}
