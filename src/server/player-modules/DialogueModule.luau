--!strict

const ReplicatedStorage = game:GetService("ReplicatedStorage")
const ServerScriptService = game:GetService("ServerScriptService")
const Crane = require(ReplicatedStorage.shared.packages.Crane)
const types = require(ServerScriptService.server.types)
const Tree = require(ReplicatedStorage.shared.dialogue.Tree)
const Dialogue = require(ServerScriptService.server["dialogue-classes"].Dialogue)

type State = types.PlayerModule & {
	ActiveDialogueId: string?,
	Source: Instance?,
	AnswerInProgress: boolean,
	Clear: (self: State) -> (),
	Start: (self: State, requestedDialogueId: string, source: Instance) -> (boolean, string),
	GetAnswers: (self: State, dialogueId: string, path: { number }) -> { number },
	SelectAnswer: (
		self: State,
		dialogueId: string,
		path: { number },
		answerIndex: number
	) -> boolean,
	Close: (self: State, dialogueId: string) -> (),
}

const DialogueModule = {} :: State

function DialogueModule:onInit()
	self:Clear()
end

function DialogueModule:onStart()
	self.player.Janitor:Add(function()
		self:Clear()
	end, true)
end

function DialogueModule:Clear()
	self.ActiveDialogueId = nil
	self.Source = nil
	self.AnswerInProgress = false
end

function DialogueModule:Start(requestedDialogueId: string, source: Instance): (boolean, string)
	self:Clear()
	self.ActiveDialogueId = requestedDialogueId
	self.Source = source
	return true, requestedDialogueId
end

function DialogueModule:GetAnswers(dialogueId: string, path: { number }): { number }
	if self.ActiveDialogueId ~= dialogueId then return {} end

	const service = Crane:GetService("DialogueService")
	const config = service:GetConfig(dialogueId)
	if config == nil then return {} end

	const reply = Tree.GetReply(config, path)
	const answers = reply and reply.Answers
	if answers == nil then return {} end

	const class = service:GetClass(dialogueId)
	const allowed: { number } = {}
	for index, answer in answers do
		const context: Dialogue.AnswerContext = {
			PlayerComponent = self.player,
			DialogueId = dialogueId,
			Path = path,
			AnswerIndex = index,
			Source = self.Source,
		}
		if class:CanAnswer(answer, self.player.instance, context) then
			table.insert(allowed, index)
		end
	end

	return allowed
end

function DialogueModule:SelectAnswer(
	dialogueId: string,
	path: { number },
	answerIndex: number
): boolean
	if self.ActiveDialogueId ~= dialogueId or self.AnswerInProgress then return false end

	const service = Crane:GetService("DialogueService")
	const answer = service:GetAnswer(dialogueId, path, answerIndex)
	if answer == nil then return false end

	self.AnswerInProgress = true
	const context: Dialogue.AnswerContext = {
		PlayerComponent = self.player,
		DialogueId = dialogueId,
		Path = path,
		AnswerIndex = answerIndex,
		Source = self.Source,
	}
	const class = service:GetClass(dialogueId)
	const success = class:PerformAnswer(answer, self.player.instance, context)
	self.AnswerInProgress = false
	return success
end

function DialogueModule:Close(dialogueId: string)
	if dialogueId ~= self.ActiveDialogueId then return end
	self:Clear()
end

return DialogueModule
