return {
	Class = "RFDArtifact",

	Replies = {
		{
			Text = `You found <pause=0.5/> an <speed=2>artifact</speed> <br/> humming <b>with</b> an unfamiliar <font color="#FFCC66">text</font>`,
		},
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
