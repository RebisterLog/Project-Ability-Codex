--[[
QuestService
============

Server-side runtime for configured quests. Quest definitions are loaded from
ConfigService's "Quests" config and use this hierarchy:

	Quest -> SubQuests -> Objectives
	Quest.Rewards -> reward values keyed by reward type

Each player's progress lives in PlayerSaveData.Quests and is changed through
the Player component Proxy, so updates are replicated through the existing
proxy system. Definitions stay shared; progress stays per-player.

Public API
----------
GiveQuest(player, questId, temporaryOverride?)
	Gives a parent quest by its config ID (for example, "Test") and initializes
	all configured SubQuests/Objectives at zero. Returns true on success.
	temporaryOverride, when provided, overrides the definition's Temporary flag.

Progress(player, objectiveId, amount?)
	Adds a positive integer amount (default 1) to every matching active Objective
	for that player, capped at each Objective's configured requirement. Returns
	the number of Objectives changed and the IDs of parent Quests completed by
	this update. Completion marks SubQuests and Quests; it does not grant rewards.

ClaimQuest(player, questId)
	Claims a completed parent quest. Runs the configured reward handlers from
	QuestService.RewardCallbacks, then marks it ClaimedAt. The quest stays in
	player data so the client can read which rewards were granted. Returns true
	only when all configured rewards succeed. A missing, incomplete or already
	claimed quest, a failed/missing reward handler, or a duplicate claim returns
	false. Successful reward types are recorded so a retry after a partial
	failure skips rewards already granted.

RemoveQuest(player, questId)
	Removes an existing quest without granting rewards. Returns whether a quest
	was removed.

Repeatable quests
-----------------
A claimed quest cannot be given again by default. Repeatable = true in the quest
config lets GiveQuest reset that quest under the same ID.

Reward handlers
---------------
Add handlers in the RewardCallbacks child ModuleScript. Each handler is keyed
by a Rewards entry's type and receives:
	(player, rewardValue, questId, playerComponent)
A handler that errors or returns false is considered unsuccessful; no claim
marker is written for it, so a later ClaimQuest call can retry it.

Temporary quests
----------------
Temporary = true (or a true temporaryOverride) keeps the quest session-only:
PlayersService removes it from data loaded from and written to persistent
storage. A false override makes that issued quest persistent.
]]
--
const ReplicatedStorage = game:GetService("ReplicatedStorage")
const Crane = require(ReplicatedStorage.shared.packages.Crane)

const QuestService = Crane:CreateService({
	Name = "QuestService",
})

-- `% 1 == 0` is false for NaN and infinity, so no separate guards are needed.
local function isInteger(value: any): boolean
	return type(value) == "number" and value % 1 == 0
end

local function isSubQuestComplete(
	subQuestDefinition: any,
	subQuestState: any,
	changedObjectives: { [string]: number }?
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
	questDefinition: any,
	questState: any,
	changedSubQuests: { [string]: { [string]: number } }
): boolean
	if type(questDefinition.SubQuests) ~= "table" or type(questState.SubQuests) ~= "table" then
		return false
	end

	local subQuestCount = 0
	for subQuestId, subQuestDefinition in questDefinition.SubQuests do
		subQuestCount += 1
		local subQuestState = questState.SubQuests[subQuestId]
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
	self.Config = self.ConfigService:Get("Quests")
	self.RewardCallbacks = require(script.RewardCallbacks)
	self.ClaimsInProgress = {}
end

-- Give a parent Quest and initialize every configured SubQuest and Objective.
function QuestService:GiveQuest(
	player: Player,
	questId: string,
	temporaryOverride: boolean?
): boolean
	if type(questId) ~= "string" or questId == "" then return false end

	local playerComponent = self.PlayersService:GetPlayer(player)
	if not playerComponent or not playerComponent.Proxy then return false end

	local definition = self.Config[questId]
	if type(definition) ~= "table" or type(definition.SubQuests) ~= "table" then return false end

	local playerData = playerComponent.Proxy()
	if type(playerData.Quests) ~= "table" then return false end

	local existing = playerData.Quests[questId]
	if existing ~= nil then
		if
			type(existing) ~= "table"
			or existing.ClaimedAt == nil
			or definition.Repeatable ~= true
		then
			return false
		end
	end

	local subQuests = {}
	local subQuestCount = 0

	for subQuestId, subQuestDefinition in definition.SubQuests do
		if type(subQuestId) ~= "string" or subQuestId == "" then return false end
		if
			type(subQuestDefinition) ~= "table"
			or type(subQuestDefinition.Objectives) ~= "table"
		then
			return false
		end

		local objectives = {}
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

	local temporary = if temporaryOverride ~= nil
		then temporaryOverride
		else definition.Temporary == true
	local questData = {
		Temporary = temporary,
		StartedAt = DateTime.now().UnixTimestamp,
		SubQuests = subQuests,
		RewardsGranted = {},
	}

	playerComponent.Proxy:Patch({
		{
			Name = "SetDictionary",
			Path = { "Quests" },
			Args = { questId, questData },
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

	local increment = amount or 1
	if not isInteger(increment) or increment <= 0 then return 0, {} end

	local playerComponent = self.PlayersService:GetPlayer(player)
	if not playerComponent or not playerComponent.Proxy then return 0, {} end

	local quests = playerComponent.Proxy().Quests
	if type(quests) ~= "table" then return 0, {} end

	local instructions = {}
	local completedQuestIds = {}
	local updatedObjectiveCount = 0
	const now = DateTime.now().UnixTimestamp

	for questId, questState in quests do
		if type(questState) ~= "table" then continue end
		if questState.CompletedAt ~= nil then continue end

		local questDefinition = self.Config[questId]
		if type(questDefinition) ~= "table" or type(questDefinition.SubQuests) ~= "table" then
			continue
		end
		if type(questState.SubQuests) ~= "table" then continue end

		local changedSubQuests = {}

		for subQuestId, subQuestDefinition in questDefinition.SubQuests do
			local subQuestState = questState.SubQuests[subQuestId]
			if type(subQuestState) ~= "table" or subQuestState.CompletedAt ~= nil then continue end
			if type(subQuestState.Objectives) ~= "table" then continue end
			if type(subQuestDefinition.Objectives) ~= "table" then continue end

			local maxProgress = subQuestDefinition.Objectives[objectiveId]
			if not isInteger(maxProgress) or maxProgress <= 0 then continue end

			local currentProgress = subQuestState.Objectives[objectiveId] or 0
			if not isInteger(currentProgress) or currentProgress < 0 then currentProgress = 0 end
			local nextProgress = math.min(maxProgress, currentProgress + increment)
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
	self: any,
	player: Player,
	playerComponent: any,
	questId: string
): boolean
	local playerProxy = playerComponent.Proxy
	local playerData = playerProxy()
	local quests = if type(playerData.Quests) == "table" then playerData.Quests else nil
	local questState = if quests then quests[questId] else nil
	local questDefinition = self.Config[questId]

	if
		type(questState) ~= "table"
		or questState.CompletedAt == nil
		or questState.ClaimedAt ~= nil
	then
		return false
	end
	if type(questDefinition) ~= "table" then return false end

	local rewards = questDefinition.Rewards
	if rewards == nil then return true end
	if type(rewards) ~= "table" then return false end

	if type(questState.RewardsGranted) ~= "table" then
		playerProxy:Patch({
			{
				Name = "SetDictionary",
				Path = { "Quests", questId },
				Args = { "RewardsGranted", {} },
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

		local callback = self.RewardCallbacks[rewardType]
		if type(callback) ~= "function" then
			warn("[QuestService] No reward handler for " .. rewardType .. " on quest " .. questId)
			allGranted = false
			continue
		end

		local success, result = pcall(callback, player, rewardValue, questId, playerComponent)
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
				Args = { rewardType, DateTime.now().UnixTimestamp },
			},
		})
	end

	return allGranted
end

-- Claims a completed parent Quest and marks it claimed after every reward succeeds.
function QuestService:ClaimQuest(player: Player, questId: string): boolean
	if type(questId) ~= "string" or questId == "" then return false end

	local playerComponent = self.PlayersService:GetPlayer(player)
	if not playerComponent or not playerComponent.Proxy then return false end

	local playerData = playerComponent.Proxy()
	local questState = if type(playerData.Quests) == "table"
		then playerData.Quests[questId]
		else nil
	if
		type(questState) ~= "table"
		or questState.CompletedAt == nil
		or questState.ClaimedAt ~= nil
	then
		return false
	end

	local playerClaims = self.ClaimsInProgress[player]
	if not playerClaims then
		playerClaims = {}
		self.ClaimsInProgress[player] = playerClaims
	end
	if playerClaims[questId] then return false end
	playerClaims[questId] = true

	local callSucceeded, claimed = pcall(function()
		if not grantQuestRewards(self, player, playerComponent, questId) then return false end

		local latestData = playerComponent.Proxy()
		local latestQuestState = if type(latestData.Quests) == "table"
			then latestData.Quests[questId]
			else nil
		if
			type(latestQuestState) ~= "table"
			or latestQuestState.CompletedAt == nil
			or latestQuestState.ClaimedAt ~= nil
		then
			return false
		end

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
	local playerComponent = self.PlayersService:GetPlayer(player)
	if not playerComponent or not playerComponent.Proxy then return false end

	local playerData = playerComponent.Proxy()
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
