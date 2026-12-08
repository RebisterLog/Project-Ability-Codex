--!strict
-- Runs the quests in src/shared/configs/Quests; progress lives in
-- PlayerSaveData.Quests behind the Player component's Proxy.
-- Contract: obsidian/04-How-to/Add a quest.md

const ReplicatedStorage = game:GetService("ReplicatedStorage")
const ServerScriptService = game:GetService("ServerScriptService")
const Crane = require(ReplicatedStorage.shared.packages.Crane)
const PlayerSaveData = require(ReplicatedStorage.shared.schemas.PlayerSaveData)
const types = require(ServerScriptService.server.types)

type QuestConfig = types.QuestConfig
type QuestState = PlayerSaveData.QuestState
type QuestSubQuestState = PlayerSaveData.QuestSubQuestState
type ObjectiveProgress = { [string]: number }

const QuestService = Crane:CreateService({
	Name = "QuestService",
})

-- `% 1 == 0` is false for NaN and infinity, so no separate guards are needed.
local function isInteger(value: any): boolean
	return math.floor(value) == value and value % 1 == 0
end

local function isSubQuestComplete(
	subQuestDefinition: types.QuestSubQuestConfig,
	subQuestState: QuestSubQuestState,
	changedObjectives: ObjectiveProgress?
): boolean
	if type(subQuestDefinition) ~= "table" or type(subQuestDefinition.Objectives) ~= "table" then
		return false
	end
	if type(subQuestState) ~= "table" or type(subQuestState.Objectives) ~= "table" then
		return false
	end

	local objectiveCount = 0
	for objectiveId, maxProgress in subQuestDefinition.Objectives do
		objectiveCount += 1
		if type(objectiveId) ~= "string" or not isInteger(maxProgress) or maxProgress <= 0 then
			return false
		end

		local progress = if changedObjectives then changedObjectives[objectiveId] else nil
		if progress == nil then progress = subQuestState.Objectives[objectiveId] or 0 end
		if not isInteger(progress) or progress < maxProgress then return false end
	end

	return objectiveCount > 0
end

local function isQuestComplete(
	questDefinition: QuestConfig,
	questState: QuestState,
	changedSubQuests: { [string]: ObjectiveProgress }
): boolean
	if type(questDefinition.SubQuests) ~= "table" or type(questState.SubQuests) ~= "table" then
		return false
	end

	local subQuestCount = 0
	for subQuestId, subQuestDefinition in questDefinition.SubQuests do
		subQuestCount += 1
		const subQuestState = questState.SubQuests[subQuestId]
		if type(subQuestState) ~= "table" then return false end

		if
			subQuestState.CompletedAt == nil
			and not isSubQuestComplete(
				subQuestDefinition,
				subQuestState,
				changedSubQuests[subQuestId]
			)
		then
			return false
		end
	end

	return subQuestCount > 0
end

function QuestService:onStart()
	self.ConfigService = Crane:GetService("ConfigService")
	self.PlayersService = Crane:GetService("PlayersService")
	self.Config = self.ConfigService:Get("Quests") :: { [string]: QuestConfig }
	self.RewardCallbacks = require(script.RewardCallbacks) :: { [string]: types.QuestRewardHandler }
	self.ClaimsInProgress = {}
end

-- Saved data is untrusted, so the state shape is checked before it is used.
function QuestService:GetClaimableQuest(player: Player, questId: string): QuestState?
	const playerComponent = self.PlayersService:GetPlayer(player)
	if not playerComponent or not playerComponent.Proxy then return nil end

	const quests = playerComponent.Proxy().Quests
	if type(quests) ~= "table" then return nil end

	const questState = quests[questId]
	if
		type(questState) ~= "table"
		or questState.CompletedAt == nil
		or questState.ClaimedAt ~= nil
	then
		return nil
	end

	return questState
end

-- Give a parent Quest and initialize every configured SubQuest and Objective.
function QuestService:GiveQuest(
	player: Player,
	questId: string,
	temporaryOverride: boolean?
): boolean
	if type(questId) ~= "string" or questId == "" then return false end

	const playerComponent = self.PlayersService:GetPlayer(player)
	if not playerComponent or not playerComponent.Proxy then return false end

	const definition = self.Config[questId]
	if type(definition) ~= "table" or type(definition.SubQuests) ~= "table" then return false end

	const playerData = playerComponent.Proxy()
	if type(playerData.Quests) ~= "table" then return false end

	const existing = playerData.Quests[questId]
	if existing ~= nil then
		if
			type(existing) ~= "table"
			or existing.ClaimedAt == nil
			or definition.Repeatable ~= true
		then
			return false
		end
	end

	const subQuests = {}
	local subQuestCount = 0

	for subQuestId, subQuestDefinition in definition.SubQuests do
		if type(subQuestId) ~= "string" or subQuestId == "" then return false end
		if
			type(subQuestDefinition) ~= "table"
			or type(subQuestDefinition.Objectives) ~= "table"
		then
			return false
		end

		const objectives = {}
		local objectiveCount = 0
		for objectiveId, maxProgress in subQuestDefinition.Objectives do
			if type(objectiveId) ~= "string" or objectiveId == "" then return false end
			if not isInteger(maxProgress) or maxProgress <= 0 then return false end
			objectives[objectiveId] = 0
			objectiveCount += 1
		end
		if objectiveCount == 0 then return false end

		subQuests[subQuestId] = {
			Objectives = objectives,
		}
		subQuestCount += 1
	end

	if subQuestCount == 0 then return false end

	const temporary = if temporaryOverride ~= nil
		then temporaryOverride
		else definition.Temporary == true
	const questData = {
		Temporary = temporary,
		StartedAt = DateTime.now().UnixTimestamp,
		SubQuests = subQuests,
		RewardsGranted = {},
	}

	-- The cast keeps Args as { any }; Luau narrows it to the first element otherwise.
	playerComponent.Proxy:Patch({
		{
			Name = "SetDictionary",
			Path = { "Quests" },
			Args = ({ questId, questData }) :: { any },
		},
	})

	return true
end

-- An objective event advances the same Objective in every active matching Quest.
function QuestService:Progress(
	player: Player,
	objectiveId: string,
	amount: number?
): (number, { string })
	if type(objectiveId) ~= "string" or objectiveId == "" then return 0, {} end

	const increment = amount or 1
	if not isInteger(increment) or increment <= 0 then return 0, {} end

	const playerComponent = self.PlayersService:GetPlayer(player)
	if not playerComponent or not playerComponent.Proxy then return 0, {} end

	const quests = playerComponent.Proxy().Quests
	if type(quests) ~= "table" then return 0, {} end

	const instructions = {}
	const completedQuestIds = {}
	local updatedObjectiveCount = 0
	const now = DateTime.now().UnixTimestamp

	for questId, questState in quests do
		if type(questState) ~= "table" then continue end
		if questState.CompletedAt ~= nil then continue end

		const questDefinition = self.Config[questId]
		if type(questDefinition) ~= "table" or type(questDefinition.SubQuests) ~= "table" then
			continue
		end
		if type(questState.SubQuests) ~= "table" then continue end

		const changedSubQuests = {}

		for subQuestId, subQuestDefinition in questDefinition.SubQuests do
			const subQuestState = questState.SubQuests[subQuestId]
			if type(subQuestState) ~= "table" or subQuestState.CompletedAt ~= nil then continue end
			if type(subQuestState.Objectives) ~= "table" then continue end
			if type(subQuestDefinition.Objectives) ~= "table" then continue end

			const maxProgress = subQuestDefinition.Objectives[objectiveId]
			if maxProgress == nil then continue end
			if not isInteger(maxProgress) or maxProgress <= 0 then continue end

			local currentProgress = subQuestState.Objectives[objectiveId] or 0
			if not isInteger(currentProgress) or currentProgress < 0 then currentProgress = 0 end
			const nextProgress = math.min(maxProgress, currentProgress + increment)
			if nextProgress <= currentProgress then continue end

			local changedObjectives = changedSubQuests[subQuestId]
			if not changedObjectives then
				changedObjectives = {}
				changedSubQuests[subQuestId] = changedObjectives
			end
			changedObjectives[objectiveId] = nextProgress

			table.insert(instructions, {
				Name = "ChangeValue",
				Path = { "Quests", questId, "SubQuests", subQuestId, "Objectives", objectiveId },
				Args = { nextProgress },
			})
			updatedObjectiveCount += 1

			if isSubQuestComplete(subQuestDefinition, subQuestState, changedObjectives) then
				table.insert(instructions, {
					Name = "ChangeValue",
					Path = { "Quests", questId, "SubQuests", subQuestId, "CompletedAt" },
					Args = { now },
				})
			end
		end

		if next(changedSubQuests) == nil then continue end

		if isQuestComplete(questDefinition, questState, changedSubQuests) then
			table.insert(instructions, {
				Name = "ChangeValue",
				Path = { "Quests", questId, "CompletedAt" },
				Args = { now },
			})
			table.insert(completedQuestIds, questId)
		end
	end

	if #instructions > 0 then playerComponent.Proxy:Patch(instructions) end

	return updatedObjectiveCount, completedQuestIds
end

-- Grants each configured reward once. Successful reward types are marked only
-- after their handler succeeds, so a failed handler can be retried on a later claim.
local function grantQuestRewards(
	self: typeof(QuestService),
	player: Player,
	playerComponent: types.PlayerComponent,
	questId: string
): boolean
	const playerProxy = playerComponent.Proxy
	const questState = self:GetClaimableQuest(player, questId)
	if not questState then return false end

	const questDefinition = self.Config[questId]
	if type(questDefinition) ~= "table" then return false end

	const rewards = questDefinition.Rewards
	if rewards == nil then return true end
	if type(rewards) ~= "table" then return false end

	if type(questState.RewardsGranted) ~= "table" then
		playerProxy:Patch({
			{
				Name = "SetDictionary",
				Path = { "Quests", questId },
				Args = ({ "RewardsGranted", {} }) :: { any },
			},
		})
	end

	local allGranted = true
	for rewardType, rewardValue in rewards do
		if type(rewardType) ~= "string" then
			allGranted = false
			continue
		end
		if questState.RewardsGranted[rewardType] ~= nil then continue end

		const callback = self.RewardCallbacks[rewardType]
		if type(callback) ~= "function" then
			warn("[QuestService] No reward handler for " .. rewardType .. " on quest " .. questId)
			allGranted = false
			continue
		end

		const success, result = pcall(callback, player, rewardValue, questId, playerComponent)
		if not success then
			warn(
				"[QuestService] Reward "
					.. rewardType
					.. " failed for "
					.. questId
					.. ": "
					.. tostring(result)
			)
			allGranted = false
			continue
		end
		if result == false then
			warn("[QuestService] Reward " .. rewardType .. " declined for " .. questId)
			allGranted = false
			continue
		end

		playerProxy:Patch({
			{
				Name = "SetDictionary",
				Path = { "Quests", questId, "RewardsGranted" },
				Args = ({ rewardType, DateTime.now().UnixTimestamp }) :: { any },
			},
		})
	end

	return allGranted
end

-- Claims a completed parent Quest and marks it claimed after every reward succeeds.
function QuestService:ClaimQuest(player: Player, questId: string): boolean
	if type(questId) ~= "string" or questId == "" then return false end

	const playerComponent = self.PlayersService:GetPlayer(player)
	if not playerComponent or not playerComponent.Proxy then return false end

	if not self:GetClaimableQuest(player, questId) then return false end

	local playerClaims = self.ClaimsInProgress[player]
	if not playerClaims then
		playerClaims = {}
		self.ClaimsInProgress[player] = playerClaims
	end
	if playerClaims[questId] then return false end
	playerClaims[questId] = true

	const callSucceeded, claimed = pcall(function()
		if not grantQuestRewards(self, player, playerComponent, questId) then return false end
		if not self:GetClaimableQuest(player, questId) then return false end

		playerComponent.Proxy:Patch({
			{
				Name = "ChangeValue",
				Path = { "Quests", questId, "ClaimedAt" },
				Args = { DateTime.now().UnixTimestamp },
			},
		})

		return true
	end)

	playerClaims[questId] = nil
	if next(playerClaims) == nil then self.ClaimsInProgress[player] = nil end

	if not callSucceeded then
		warn("[QuestService] Claim failed for " .. questId .. ": " .. tostring(claimed))
		return false
	end

	return claimed == true
end

function QuestService:RemoveQuest(player: Player, questId: string): boolean
	const playerComponent = self.PlayersService:GetPlayer(player)
	if not playerComponent or not playerComponent.Proxy then return false end

	const playerData = playerComponent.Proxy()
	if type(playerData.Quests) ~= "table" or playerData.Quests[questId] == nil then return false end

	playerComponent.Proxy:Patch({
		{
			Name = "RemoveDictionary",
			Path = { "Quests" },
			Args = { questId },
		},
	})

	return true
end

return QuestService
