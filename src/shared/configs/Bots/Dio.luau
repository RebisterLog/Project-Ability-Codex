const ReplicatedStorage = game:GetService("ReplicatedStorage")
const BotsCharacters = require(ReplicatedStorage.shared["bot-characters"])

const Dio: BotsCharacters.BotCharacterConfig = {
	Spec = "TheWorld",
	SubSpec = "Vampier",
	MaxHealth = 200,
	Chaotic = 0,
	Aggressive = 1,
	Reaction = 1,
	Agility = 1,
	Intelligence = 1,

	ConditionWeight = 1,
	ComboWeight = 1,

	Skills = {
		["Dash"] = {
			Distance = 18,
			PreferredDistance = {
				Min = 8,
				Max = 18,
			},
			-- MaxRepeats = 1,
			-- RepeatResetTime = 2,

			PreferredConditions = {
				"TARGET_ATTACKING",
				"TARGET_IGNORE_BLOCK",
			},
		},

		["StandBarrage"] = {
			Distance = 10,
			StandSummon = true,
			PreferredDistance = {
				Min = 5,
				Max = 10,
			},
			ForbiddenConditions = {
				"TARGET_RAGDOLLED",
				"TARGET_ARMORED",
			},
			HoldMaxTime = 1.2,
		},

		["StopSign"] = {
			StandSummon = true,
			Priority = 7,
			Distance = 6,

			ForbiddenConditions = {
				"TARGET_RAGDOLLED",
			},

			PreferredConditions = {
				"TARGET_STUNNED",
				"TARGET_BLOCKING",
			},
		},

		["Punch"] = {
			CanInterrupt = true,
			-- One activation = one hit; Punch itself chains up to MaxCombo.
			MaxRepeats = 3,
			-- Matches Punch's ComboResetTime: the chain dies before this expires.
			RepeatResetTime = 1.5,
			Priority = 11,
			Distance = 8,
			PreferredDistance = {
				Min = 5,
				Max = 8,
			},

			ForbiddenConditions = {
				"TARGET_RAGDOLLED",
				"TARGET_BLOCKING",
				"TARGET_PERFECT_BLOCKING",
			},

			PreferredConditions = {
				"TARGET_SHORT_RANGE",
			},

			PenaltyConditions = {
				"TARGET_ATTACKING",
				"TARGET_DODGING",
			},
		},

		["Block"] = {
			PreferredConditions = {
				"TARGET_BLOCKABLE",
				"TARGET_PERFECT_BLOCKABLE",
			},

			ForbiddenConditions = {
				"TARGET_IGNORE_BLOCK",
				"TARGET_BLOCK_BREAKING",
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
				"TARGET_BLOCK_BREAKING",
			},
		},

		["Knives"] = {
			-- AimRequired skills get a server-generated AimPoint from Bot.ActivateSkill.
			Distance = 30,
			Priority = 3,

			MaxRepeats = 2,
			-- Matches Punch's ComboResetTime: the chain dies before this expires.
			RepeatResetTime = 2,

			ForbiddenConditions = {
				"TARGET_RAGDOLLED",
			},
		},

		["LegBarrage"] = {
			StandSummon = true,
			Priority = 4,
			Distance = 8,
			PreferredDistance = {
				Min = 5,
				Max = 8,
			},

			ForbiddenConditions = {
				"TARGET_RAGDOLLED",
				"TARGET_ARMORED",
			},
		},

		["DistanceSlam"] = {
			-- Always casts on the nearest enemy within 50 studs and spends its cooldown.
			StandSummon = true,
			Distance = 50,

			ForbiddenConditions = {
				"TARGET_RAGDOLLED",
			},
		},

		-- Vampier SubSpec skills.
		["BloodSuck"] = {
			Distance = 12,
			Priority = 10,
			MaxRepeats = 1,
			RepeatResetTime = 3,

			PreferredConditions = {
				"TARGET_BLOCKING",
				"TARGET_PERFECT_BLOCKING",
			},

			ForbiddenConditions = {
				"TARGET_RAGDOLLED",
			},
		},

		["LaserEyes"] = {
			-- Beam reaches 40 studs; the skill's Priority = 10000 already lands on ragdolled targets.
			Distance = 30,
			Priority = 1,
			PreferredDistance = {
				Min = 12,
				Max = 30,
			},

			RequiredConditions = {
				"TARGET_RAGDOLLED",
			},
			-- Soft only: a hard short-range ban would stall combos that list LaserEyes first.
			PreferredConditions = {
				"TARGET_LARGE_RANGE",
			},
			PenaltyConditions = {
				"TARGET_SHORT_RANGE",
			},
		},

		["FreezeCounter"] = {
			Distance = 10,
			Priority = 15,

			RequiredConditions = {
				"TARGET_ATTACKING",
			},

			PreferredConditions = {
				"TARGET_BLOCKABLE",
				"TARGET_ARMORED",
				"TARGET_IGNORE_BLOCK",
			},

			ForbiddenConditions = {
				"TARGET_STUNNED",
				"TARGET_RAGDOLLED",
			},
		},

		["ZombieGrab"] = {
			Distance = 20,
			Priority = 8,

			PreferredDistance = {
				Min = 20,
				Max = 30,
			},

			ForbiddenConditions = {
				"TARGET_RAGDOLLED",
			},

			PreferredConditions = {
				"TARGET_STUNNED",
				"TARGET_BLOCKING",
			},
		},
	},

	Combos = {
		{ "Knives", "Punch", "Punch", "LaserEyes", "StandBarrage", "StopSign" },
		{ "Punch", "Punch", "Knives", "ZombieGrab", "StandBarrage", "LegBarrage" },
		{ "Knives", "ZombieGrab", "Punch", "Punch", "LaserEyes", "BloodSuck" },
		{ "Punch", "Punch", "StandBarrage", "LaserEyes", "Knives", "LegBarrage" },
		{ "Knives", "Punch", "Punch", "StandBarrage", "ZombieGrab", "BloodSuck" },
		{ "Dash", "Punch", "Punch", "StandBarrage", "ZombieGrab", "BloodSuck" },
		{ "Knives", "Punch", "LaserEyes", "ZombieGrab", "StandBarrage", "BloodSuck" },
		{ "Punch", "Punch", "Knives", "StandBarrage", "ZombieGrab", "LegBarrage" },
		{ "Dash", "Knives", "Punch", "Punch", "StandBarrage", "DistanceSlam" },
		{ "Punch", "ZombieGrab", "Punch", "LaserEyes", "StandBarrage", "BloodSuck" },
	},
}

return Dio
