const ReplicatedStorage = game:GetService("ReplicatedStorage")
const BotsCharacters = require(ReplicatedStorage.shared["bot-characters"])

const Gerson: BotsCharacters.BotCharacterConfig = {
	Spec = "Gerson",
	MaxHealth = 100,
	Chaotic = 0,
	Aggressive = 0.5,
	Reaction = 0.6,
	Agility = 0.6,
	Intelligence = 0.3,

	ConditionWeight = 1,
	ComboWeight = 1,

	Skills = {
		["Punch"] = {
			CanInterrupt = true,
			-- One activation = one hit; Punch itself chains up to MaxCombo.
			MaxRepeats = 2,
			-- Matches Punch's ComboResetTime: the chain dies before this expires.
			RepeatResetTime = 1.5,
			Priority = 1,
			Distance = 8,
			PreferredDistance = {
				Min = 5,
				Max = 8,
			},

			ForbiddenConditions = {
				"TARGET_RAGDOLLED",
				"TARGET_BLOCKING",
			},

			PenaltyConditions = {
				"TARGET_ATTACKING",
			},
		},

		["Block"] = {
			PreferredConditions = {
				"TARGET_BLOCKABLE",
				"TARGET_PERFECT_BLOCKABLE",
			},

			ForbiddenConditions = {
				"TARGET_IGNORE_BLOCK",
			},

			HoldWhile = {
				"TARGET_ATTACKING",
				"TARGET_BLOCKABLE",
				"TARGET_PERFECT_BLOCKABLE",
			},

			HoldUntil = {
				"TARGET_STUNNED",
				"TARGET_RAGDOLLED",
				"TARGET_BLOCKING",
				"TARGET_PERFECT_BLOCKABLE",
				"TARGET_PERFECT_BLOCKING",
				"TARGET_IGNORE_BLOCK",
			},
		},

		["Grab"] = {
			Distance = 6,
			PreferredDistance = {
				Min = 4,
				Max = 6,
			},

			RequiredConditions = {
				"TARGET_BLOCKING",
			},

			PreferredConditions = {
				"TARGET_BLOCKING",
				"TARGET_STUNNED",
			},
		},

		["Bonk"] = {
			Distance = 10,
			PreferredDistance = {
				Min = 6,
				Max = 10,
			},

			ForbiddenConditions = {
				"TARGET_PERFECT_BLOCKING",
			},

			PreferredConditions = {
				"TARGET_STUNNED",
			},
		},

		["ShellLaunch"] = {
			PreferredDistance = {
				Min = 12,
			},

			ForbiddenConditions = {
				"TARGET_RAGDOLLED",
			},

			PreferredConditions = {
				"TARGET_MIDDLE_RANGE",
				"TARGET_LARGE_RANGE",
			},
		},

		["Dash"] = {
			Distance = 18,
			Priority = 3,
			PreferredDistance = {
				Min = 12,
				Max = 18,
			},
			MaxRepeats = 1,
			RepeatResetTime = 3,

			PreferredConditions = {
				"TARGET_ATTACKING",
				"TARGET_IGNORE_BLOCK",
			},
		},
	},

	Combos = {
		{
			"ShellLaunch",
			"Dash",
			"Bonk",
		},

		{
			"Bonk",
			"ShellLaunch",
		},

		{
			"Dash",
			"Punch",
			"Grab",
		},

		{
			"Punch",
			"Bonk",
		},

		{
			"Punch",
			"ShellLaunch",
		},
	},
}

return Gerson
