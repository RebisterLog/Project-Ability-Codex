--!strict

export type QuestObjectiveProgress = number

export type QuestSubQuestState = {
	Objectives: { [string]: QuestObjectiveProgress },
	CompletedAt: number?,
}

export type QuestState = {
	Temporary: boolean?, -- removed before player data is saved
	StartedAt: number?,
	CompletedAt: number?, -- set after every SubQuest completes
	ClaimedAt: number?, -- set after rewards are granted; blocks a second claim
	SubQuests: { [string]: QuestSubQuestState },
	RewardsGranted: { [string]: number },
}

export type QuestsData = { [string]: QuestState }

export type SkinData = {
	Id: string, -- id(name) of Skin
	Spec: string, -- Spec name this skin belongs to
	ReceivedTime: number,
	FirstOwnerId: number,
}

export type SpecData = {
	Id: string, -- unique id
	Name: string, -- Spec name
	ReceivedTime: number,
	FirstOwnerId: number,
}

export type InventoryEntry = {
	ItemId: string,
	Count: number?, -- Absent for individual items; stacks always have a count.
}

export type PlayerSaveData = {
	Money: number,
	Experience: number,
	Level: number,
	InventoryLimit: number, -- Maximum total item count, including every copy in stacks.
	Inventory: { [string]: InventoryEntry }, -- unique entry ID -> item or stack
	Quests: QuestsData,

	SpecBinds: { [string]: { [string]: string } },
	Skins: { [string]: SkinData }, -- [unique id]: data
	Specs: { [string]: SpecData }, -- [unique id]: data
	EquippedSkins: { [string]: string }, -- [unique id of owned spec]: skin name

	Spec: string,
	SubSpec: string,
}

return {
	Experience = 0,
	Level = 0,
	Money = 0,
	InventoryLimit = 100,
	Inventory = {},
	Quests = {},

	SpecBinds = {},
	Skins = {},
	Specs = {},
	EquippedSkins = {},

	Spec = "None",
	SubSpec = "None",
} :: PlayerSaveData
