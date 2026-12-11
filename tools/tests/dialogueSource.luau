const fs = require("@lune/fs")
const luau = require("@lune/luau")
const roblox = require("@lune/roblox")

const game = roblox.Instance.new("DataModel")
const workspace = game:GetService("Workspace")

local function addModule(root: Instance, path: string): Instance
	const names = string.split(path, ".")
	local parent = root
	for index, name in names do
		local child = parent:FindFirstChild(name)
		if child == nil then
			child = roblox.Instance.new(if index == #names then "ModuleScript" else "Folder")
			child.Name = name
			child.Parent = parent
		end
		parent = child
	end
	return parent
end

const replicatedStorage = game:GetService("ReplicatedStorage")
const serverScriptService = game:GetService("ServerScriptService")
const craneModule = addModule(replicatedStorage, "shared.packages.Crane")
for _, path in { "shared.dialogue.Tree", "shared.dialogue.Markup", "shared.configs.Dialogues" } do
	addModule(replicatedStorage, path)
end
for _, path in { "server.dialogue-classes.Dialogue", "server.player-modules.DialogueModule" } do
	addModule(serverScriptService, path)
end

-- Lune exposes tag lookup on Instance rather than CollectionService.
const collectionService = {
	HasTag = function(self: any, source: Instance, tag: string): boolean
		return source:HasTag(tag)
	end,
}
const service = luau.load(fs.readFile("src/server/services/DialogueService.luau"), {
	debugName = "DialogueService",
	environment = {
		game = {
			GetService = function(self: any, name: string): any
				return if name == "CollectionService"
					then collectionService
					else game:GetService(name)
			end,
		},
		workspace = workspace,
		require = function(module: Instance): any
			if module == craneModule then
				return {
					CreateService = function(self: any, definition: any): any
						return definition
					end,
				}
			end
			return {}
		end,
	},
})()

const player = roblox.Instance.new("Player")
const character = roblox.Instance.new("Model")
const root = roblox.Instance.new("Part")
root.Name = "HumanoidRootPart"
root.Position = roblox.Vector3.new(0, 0, 0)
root.Parent = character
character.Parent = workspace
player.Character = character

const source = roblox.Instance.new("Part")
source.Position = roblox.Vector3.new(0, 0, 3)
source:SetAttribute("Dialogue", "RFDArtifact")
source:AddTag("Dialogue")
source.Parent = workspace
assert(
	service:IsValidSource(source, player, "RFDArtifact"),
	"near Workspace source must be allowed"
)

source.Parent = replicatedStorage
const allowedOutside = service:IsValidSource(source, player, "RFDArtifact")
player:Destroy()
game:Destroy()
assert(
	allowedOutside == false,
	`tagged near source in ReplicatedStorage must be rejected; got {tostring(allowedOutside)}`
)
print("PASS testRejectsTaggedNearSourceOutsideWorkspace")
print("PASS 1/1 tests")
