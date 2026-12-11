--!strict

const CollectionService = game:GetService("CollectionService")
const ReplicatedStorage = game:GetService("ReplicatedStorage")
const Crane = require(ReplicatedStorage.shared.packages.Crane)

const Dialogue = Crane:CreateComponent({ Name = "Dialogue", Tag = "Dialogue" })

function Dialogue:onStart()
	self.Janitor = Crane.Janitor.new()
	const source = self.instance
	if not (source:IsA("BasePart") or source:IsA("Model") or source:IsA("Attachment")) then
		return
	end
	self.DialogueService = Crane:GetService("DialogueService")
	const prompt = Instance.new("ProximityPrompt")
	prompt.MaxActivationDistance = 10
	prompt.ActionText = "Talk"
	const displayName = source:GetAttribute("DisplayName")
	if type(displayName) == "string" then prompt.ObjectText = displayName end
	prompt.Parent = source
	self.Janitor:Add(prompt, "Destroy")
	self.Janitor:Add(prompt.Triggered:Connect(function()
		const dialogueId = source:GetAttribute("Dialogue")
		const name = source:GetAttribute("DisplayName")
		const character = source:FindFirstChild("Character")
		if type(dialogueId) ~= "string" or dialogueId == "" or type(name) ~= "string" then
			return
		end
		if character == nil or not character:IsA("ObjectValue") then return end
		const model = character.Value
		if model == nil or not model:IsA("Model") then return end
		self.DialogueService:Open(dialogueId, source, model, name)
	end))
	self.Janitor:Add(
		CollectionService:GetInstanceRemovedSignal("Dialogue"):Connect(function(instance: Instance)
			if instance == source and Crane:GetComponent("Dialogue", source) == self then
				Crane:RemoveComponent(source, "Dialogue")
			end
		end)
	)
end

function Dialogue:Destroy()
	if self.Janitor == nil then return end
	self.Janitor:Destroy()
	self.Janitor = nil
end

return Dialogue
