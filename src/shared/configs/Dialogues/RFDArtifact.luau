return {
	Class = "RFDArtifact",

	Replies = {
		{ Text = "You found an artifact humming with an unfamiliar voice." },
		{ Text = "The voice offers a trial in exchange for its power." },
		{ Text = "It asks whether you are willing to accept the risk." },
		{
			Text = "Will you accept the artifact's trial?",

			Answers = {
				{
					Text = "Accept the trial",
					Handler = "Accept",
					Params = { QuestId = "Test" },

					Replies = {
						{ Text = "The artifact recognizes your resolve." },
						{ Text = "A new trial has begun." },
					},
				},
				{
					Text = "Refuse the trial",

					Replies = {
						{ Text = "The artifact falls silent." },
					},
				},
			},
		},
	},
}
