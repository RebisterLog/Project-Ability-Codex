return {
	Name = "giveQuest",
	Aliases = { "gq" },
	Description = "Gives a configured parent quest and all of its SubQuests",
	Group = "Admin",

	Args = {
		{
			Type = "players",
			Name = "targets",
			Description = "Players to receive the quest",
		},
		{
			Type = "quest",
			Name = "questId",
			Description = 'Quest config folder, e.g. "Test"',
		},
		{
			Type = "boolean",
			Name = "temporary",
			Description = "Override the quest config's temporary setting",
			Optional = true,
		},
	},
}
