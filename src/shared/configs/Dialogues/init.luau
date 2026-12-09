const Dialogues = {}

local function initDialogues(container: Instance, group: { any })
	for _, module in container:GetChildren() do
		if module:IsA("ModuleScript") then group[module.Name] = require(module) end
	end
end

initDialogues(script, Dialogues)

return Dialogues
