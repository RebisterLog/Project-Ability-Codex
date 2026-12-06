--!native
--!optimize 2
--[[
	Ghost Punch — 3-hit combo, third hit knocks back.

	ASSETS
	- Animations/Punch1, Punch2, Punch3 (Ghost.None)
	- Sounds/Punch1, Punch2, Punch3 (expected; Sounds folder is empty until config integration)
	- Stats: MaxCombo = 3, ComboCooldown = 1.5, ComboResetTime = 1.5
]]

const Players = game:GetService("Players")
const ReplicatedStorage = game:GetService("ReplicatedStorage")
const ServerScriptService = game:GetService("ServerScriptService")
const Crane = require(ReplicatedStorage.shared.packages.Crane)
const Enums = require(ServerScriptService.server.Enums)
const types = require(ServerScriptService.server.types)

const Skill: types.SkillData = {
	DisplayName = "Punch",
	ComboCooldown = 1.5,
	ComboResetTime = 1.5,
	MaxCombo = 3,

	SkillCharacters = {
		"Hit",
		"ComboStarter",
		"Blockable",
	},

	PunchInfo = {
		Damage = 2.5,
		Block = {
			Blockable = true,
			PerfectBlockable = false,
			BlockBreak = false,
			BlockCancel = false,
			BlockIgnore = false,
		},
		Knockback = {
			Direction = { Mode = "AwayFromAttacker" },
			Push = 8,
			Hold = 0.2,
			MaxForce = Vector3.new(20_000, 0, 20_000),
		},
		HitAnimations = "Default",
		HitEffects = { {
			Particle = "Default",
			Sound = "Default",
		} },
		Stun = {
			Priority = Enums.Stun.Medium,
			Duration = 0.4,
		},
	},

	FinalPunchInfo = {
		Damage = 2.5,
		Block = {
			Blockable = true,
			PerfectBlockable = false,
			BlockBreak = false,
			BlockCancel = false,
			BlockIgnore = false,
		},
		Knockback = {
			Direction = { Mode = "AwayFromAttacker" },
			Push = 75,
			Hold = 0.2,
			MaxForce = Vector3.new(20_000, 0, 20_000),
		},
		HitAnimations = "Default",
		HitEffects = { {
			Particle = "Default",
			Sound = "Default",
		} },
		Stun = {
			Priority = Enums.Stun.Medium,
			Duration = 0.2,
		},
	},
}

function Skill:onInit()
	const character = self.Character :: types.Character
	const RootPart = character.RootPart

	const VFXService = Crane:GetService("VFXService")
	const CombatService = Crane:GetService("CombatService")

	self.PunchCount = 1
	self.AlreadyHit = {}

	self.Sequence = self.Cleaner:Add(CombatService.CreateSequence(character, {
		Frames = {
			{
				0,
				function(seq)
					seq.Cleaner:Add(character:AddParameter("MaxWalkSpeed", Enums.CastSpeed.Medium))
					seq.Cleaner:Add(character:AddParameter("MaxJumpPower", 0))

					table.clear(self.AlreadyHit)

					if self.PunchCount > 1 then
						VFXService:StopEffect(Players:GetPlayers(), "Animation", {
							Character = character.instance,
							Animation = self:GetAsset("Animations/Punch" .. (self.PunchCount - 1)).Animation,
						})
					end

					VFXService:StartEffect(Players:GetPlayers(), "Animation", {
						Character = character.instance,
						Animation = self:GetAsset("Animations/Punch" .. self.PunchCount),
						Speed = seq.Speed,
					})

					const punchSound = self:TryGetAsset("Sounds/Punch" .. self.PunchCount)
					if punchSound then
						VFXService:StartEffect(Players:GetPlayers(), "Sound", {
							Origin = RootPart,
							Sound = punchSound,
							Speed = seq.Speed,
						})
					end
				end,
			},

			{
				14,
				function(seq)
					const isFinalHit = self.PunchCount == self.Data.MaxCombo
					const info = isFinalHit and self.Data.FinalPunchInfo or self.Data.PunchInfo
					const Targets = CombatService:Hitbox({
						Skill = self,
						Caster = character,
						Info = {
							MovementCorrection = true,
							Size = Vector3.new(7, 7, 7),
							Offset = CFrame.new(0, 0, -3),
						},
					}) :: { types.Character }

					for _, Target in Targets do
						if table.find(self.AlreadyHit, Target) then continue end

						CombatService:Attack({
							Attacker = character,
							Victim = Target,
							Info = info,
						}):andThen(function(data)
							if data.State.Success then table.insert(self.AlreadyHit, Target) end
						end)
					end
				end,
				16,
			},
		},
	}))
end

function Skill:Activate()
	if self.ResetPunches then
		task.cancel(self.ResetPunches)
		self.ResetPunches = nil
	end

	if self.Sequence then
		self.Sequence:Play()
		self.Sequence:Await()
	end

	self.PunchCount += 1

	if self.PunchCount > self.Data.MaxCombo then
		self.PunchCount = 1
		self:SetCooldown(self.Data.ComboCooldown)
	elseif self.Data.ComboResetTime then
		const oldCount = self.PunchCount

		-- Combo window runs outside the sequence, so it needs a detached timer; cancelled on the next press.
		self.ResetPunches = task.delay(self.Data.ComboResetTime, function()
			if oldCount == self.PunchCount then self.PunchCount = 1 end
		end)
	end
end

function Skill:Interrupt()
	const VFXService = Crane:GetService("VFXService")

	const PunchCount = self.PunchCount

	if self.Sequence then self.Sequence:Stop() end

	VFXService:StopEffect(Players:GetPlayers(), "Animation", {
		Character = self.Character.instance,
		Animation = self:GetAsset("Animations/Punch" .. PunchCount).Animation,
	})
end

return Skill
