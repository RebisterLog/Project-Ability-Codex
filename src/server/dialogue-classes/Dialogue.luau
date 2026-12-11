--!strict

const ReplicatedStorage = game:GetService("ReplicatedStorage")
const ServerScriptService = game:GetService("ServerScriptService")
const types = require(ServerScriptService.server.types)
const Tree = require(ReplicatedStorage.shared.dialogue.Tree)

export type AnswerContext = {
	PlayerComponent: types.PlayerComponent,
	DialogueId: string,
	Path: { number },
	AnswerIndex: number,
	Source: Instance?,
}

export type AnswerHandler = {
	Condition: ((player: Player, params: { [string]: any }?, context: AnswerContext) -> boolean)?,
	Action: ((player: Player, params: { [string]: any }?, context: AnswerContext) -> boolean)?,
}

export type DialogueClass = {
	Answers: { [string]: AnswerHandler },
	Extend: (self: DialogueClass, properties: { [string]: any }) -> DialogueClass,
	Start: (
		self: DialogueClass,
		player: Player,
		requestedDialogueId: string,
		source: Instance,
		playerComponent: types.PlayerComponent
	) -> (boolean, string),
	CanAnswer: (
		self: DialogueClass,
		answer: Tree.Answer,
		player: Player,
		context: AnswerContext
	) -> boolean,
	PerformAnswer: (
		self: DialogueClass,
		answer: Tree.Answer,
		player: Player,
		context: AnswerContext
	) -> boolean,
}

const Dialogue = {} :: DialogueClass

Dialogue.Answers = {}

function Dialogue:Extend(properties: { [string]: any }): DialogueClass
	const subclass: any = setmetatable(properties, { __index = self })
	return subclass
end

function Dialogue:Start(
	player: Player,
	requestedDialogueId: string,
	source: Instance,
	playerComponent: types.PlayerComponent
): (boolean, string)
	return true, requestedDialogueId
end

function Dialogue:CanAnswer(answer: Tree.Answer, player: Player, context: AnswerContext): boolean
	const handlerName = answer.Handler
	if handlerName == nil then return true end

	const handler = self.Answers[handlerName]
	if handler == nil then return false end

	const condition = handler.Condition
	return condition == nil or condition(player, answer.Params, context) ~= false
end

function Dialogue:PerformAnswer(
	answer: Tree.Answer,
	player: Player,
	context: AnswerContext
): boolean
	const handlerName = answer.Handler
	if handlerName == nil then return true end

	const handler = self.Answers[handlerName]
	if handler == nil then return false end

	-- SelectAnswer can arrive without GetAnswers, so Condition runs immediately before Action.
	const condition = handler.Condition
	if condition ~= nil and condition(player, answer.Params, context) == false then return false end

	const action = handler.Action
	if action == nil then return true end

	return action(player, answer.Params, context) ~= false
end

return Dialogue
