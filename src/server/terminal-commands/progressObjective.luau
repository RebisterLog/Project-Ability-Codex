return {
	Name = "progressObjective",
	Aliases = { "pobj" },
	Description = "Advances a matching Objective across target players' active quests",
	Group = "Admin",

	Args = {
		{
			Type = "players",
			Name = "targets",
			Description = "Players whose active quests to update",
		},
		{
			Type = "string",
			Name = "objectiveId",
			Description = "Objective ID to advance",
		},
		{
			Type = "number",
			Name = "amount",
			Description = "Positive integer progress to add; defaults to 1",
			Optional = true,
		},
	},
}
