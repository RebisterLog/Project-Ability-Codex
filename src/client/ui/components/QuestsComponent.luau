const ReplicatedStorage = game:GetService("ReplicatedStorage")
const Fusion = require(ReplicatedStorage.shared.packages.Fusion)
const PlayerData = require(ReplicatedStorage.shared.schemas.PlayerData)
const Proxy = require(ReplicatedStorage.shared.packages.Proxy)
const QuestConfigs = require(ReplicatedStorage.shared.configs.Quests)
const QuestsView = require(script.Parent.Parent.views.QuestsView)

type UIProxies = {
	PlayerProxy: Proxy.ProxyTab<PlayerData.PlayerData>,
}

local function snapshotQuests(source: any): { [string]: any }
	local snapshot = {}

	if type(source) ~= "table" then return snapshot end

	for questId, quest in source do
		if type(quest) ~= "table" then continue end

		local subQuests = {}
		for subQuestId, subQuest in quest.SubQuests or {} do
			if type(subQuest) ~= "table" then continue end

			local objectives = {}
			for objectiveId, progress in subQuest.Objectives or {} do
				if type(progress) ~= "number" then continue end
				objectives[objectiveId] = progress
			end

			subQuests[subQuestId] = {
				Objectives = objectives,
				CompletedAt = subQuest.CompletedAt,
			}
		end

		snapshot[questId] = {
			Temporary = quest.Temporary == true,
			StartedAt = quest.StartedAt,
			CompletedAt = quest.CompletedAt,
			SubQuests = subQuests,
		}
	end

	return snapshot
end

return function(scope: Fusion.Scope, proxies: UIProxies)
	const questScope = scope:innerScope()
	const playerProxy = proxies.PlayerProxy
	const quests = questScope:Value(snapshotQuests(playerProxy().Quests))

	table.insert(
		questScope,
		playerProxy:Subscribe("AnyChange", { "Quests" }, function()
			quests:set(snapshotQuests(playerProxy().Quests))
		end)
	)

	return QuestsView(questScope, {
		Quests = quests,
		Configs = QuestConfigs,
	})
end