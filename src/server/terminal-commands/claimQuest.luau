return {
	Name = "claimQuest",
	Aliases = { "cq" },
	Description = "Claims the rewards and removes a completed parent quest",
	Group = "Admin",

	Args = {
		{
			Type = "players",
			Name = "targets",
			Description = "Players whose completed quest to claim",
		},
		{
			Type = "quest",
			Name = "questId",
			Description = 'Parent quest config ID, e.g. "Test"',
		},
	},
}
