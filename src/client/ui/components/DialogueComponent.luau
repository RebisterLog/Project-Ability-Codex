--!strict

const ReplicatedStorage = game:GetService("ReplicatedStorage")
const Crane = require(ReplicatedStorage.shared.packages.Crane)
const Fusion = require(ReplicatedStorage.shared.packages.Fusion)
const DialogueView = require(script.Parent.Parent.views.DialogueView)

return function(scope: Fusion.Scope)
	const dialogueScope = scope:innerScope()
	const service = Crane:GetService("DialogueService")
	const state = dialogueScope:Value(service:GetState())
	table.insert(
		dialogueScope,
		service.Changed:Connect(function(snapshot)
			state:set(snapshot)
		end)
	)

	return DialogueView(dialogueScope, {
		State = state,
		OnContinue = function()
			service:Continue()
		end,
		OnSkip = function()
			service:Skip()
		end,
		OnSelectAnswer = function(answerIndex: number)
			service:SelectAnswer(answerIndex)
		end,
		OnClose = function()
			service:Close()
		end,
	})
end
