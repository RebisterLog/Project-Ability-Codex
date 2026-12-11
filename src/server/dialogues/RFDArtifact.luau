--!strict

const ReplicatedStorage = game:GetService("ReplicatedStorage")
const ServerScriptService = game:GetService("ServerScriptService")
const Crane = require(ReplicatedStorage.shared.packages.Crane)
const types = require(ServerScriptService.server.types)
const Dialogue = require(ServerScriptService.server["dialogue-classes"].Dialogue)

type AnswerContext = Dialogue.AnswerContext

const answers: { [string]: Dialogue.AnswerHandler } = {
	Accept = {
		Condition = function(
			player: Player,
			params: { [string]: any }?,
			context: AnswerContext
		): boolean
			const questId = params and params.QuestId
			if type(questId) ~= "string" or questId == "" then return false end

			return context.PlayerComponent.Proxy().Quests[questId] == nil
		end,

		Action = function(
			player: Player,
			params: { [string]: any }?,
			context: AnswerContext
		): boolean
			const questId = params and params.QuestId
			if type(questId) ~= "string" or questId == "" then return false end

			return Crane:GetService("QuestService"):GiveQuest(player, questId)
		end,
	},
}

const RFDArtifact = Dialogue:Extend({ Answers = answers })

function RFDArtifact:Start(
	player: Player,
	requestedDialogueId: string,
	source: Instance,
	playerComponent: types.PlayerComponent
): (boolean, string)
	if playerComponent.Proxy().Quests.Test ~= nil then return true, "RFDArtifactRepeat" end

	return Dialogue.Start(Dialogue, player, requestedDialogueId, source, playerComponent)
end

return RFDArtifact
