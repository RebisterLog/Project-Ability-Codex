const ReplicatedStorage = game:GetService("ReplicatedStorage")
const ChargeState = require(ReplicatedStorage.shared.combat.ChargeState)

const Configs = {
	HamonCharge = {
		Default = {
			Amount = 0,
			LastGainAt = 0,
			Filling = false,
			FillStartedAt = 0,
			FillStartAmount = 0,
			Max = 100,
			FillRate = 20,
			DecayRate = 5,
			HoldSeconds = 10,
			DamageMultiplier = 1.25,
		},
		Palette = {
			Background = Color3.fromRGB(66, 54, 33),
			Progress = Color3.fromRGB(255, 200, 98),
			Warning = Color3.fromRGB(102, 79, 120),
			Requirement = Color3.fromRGB(102, 79, 120),
		},
	},

	-- Discrete knife charges: always fills, one unit every 5 seconds.
	KnivesCharge = {
		Default = {
			Amount = 3,
			LastGainAt = 0,
			Filling = true,
			FillStartedAt = 0,
			FillStartAmount = 3,
			Max = 3,
			FillRate = 1 / 3,
			DecayRate = 0,
			HoldSeconds = 0,
		},
		Palette = {
			Background = Color3.fromRGB(30, 40, 56),
			Progress = Color3.fromRGB(140, 200, 255),
			Warning = Color3.fromRGB(70, 110, 160),
			Requirement = Color3.fromRGB(160, 205, 245),
		},
	},

	-- Vampier: only earned from skills and spent on them / on healing missing HP.
	BloodCharge = {
		Default = {
			Amount = 100,
			LastGainAt = 0,
			Filling = false,
			FillStartedAt = 0,
			FillStartAmount = 0,
			Max = 100,
			FillRate = 0,
			DecayRate = 0,
			HoldSeconds = 0,
		},
		Palette = {
			Background = Color3.fromRGB(48, 22, 28),
			Progress = Color3.fromRGB(240, 80, 96),
			Warning = Color3.fromRGB(150, 70, 90),
			Requirement = Color3.fromRGB(200, 90, 110),
		},
	},
}

export type ChargeId = "HamonCharge" | "KnivesCharge" | "BloodCharge"
export type State = ChargeState.State

return Configs
