const Players = game:GetService("Players")
const ReplicatedStorage = game:GetService("ReplicatedStorage")
const ServerScriptService = game:GetService("ServerScriptService")
const Crane = require(ReplicatedStorage.shared.packages.Crane)
const Enums = require(ServerScriptService.server.Enums)
const Sequencer = require(ReplicatedStorage.shared.packages.Sequencer)
const types = require(ServerScriptService.server.types)

const Skill: types.SkillData = {
	DisplayName = "Bonk",
	BaseSpec = "Gerson",
	Cooldown = 2,

	SkillCharacters = {
		"Ragdoll",
		"PerfectBlockable",
		"Hit",
		"ComboEnder",
		"Armored",
		"BlockBreaker",
		"Blockable",
		"Interruptable",
	},

	AttackInfo = {
		Priority = Enums.IFrames.Ragdoll,

		Hitbox = {
			Size = 7,
			Offset = CFrame.new(0, -2.5, -7),
			Debug = true,
		},

		Damage = 15,

		Block = {
			Blockable = true,
			PerfectBlockable = true,
			BlockBreak = true,
			BlockCancel = false,
			BlockIgnore = false,
		},

		Stun = {
			Priority = Enums.Stun.Medium,
			Duration = 0.7,
		},

		Ragdoll = {
			Duration = 1,
		},

		Knockback = {
			Direction = { Mode = "AwayFromAttacker" },
			Push = 50,
			Lift = 20,
			Hold = 0.1,
		},

		Angular = {
			Velocity = Vector3.new(-15, 0, 0),
			Duration = 0.2,
		},

		HitEffects = { {
			Particle = "Default",
			Sound = "Default",
		} },
	},
}

function Skill.onInit(self)
	const character = self.Character
	const RootPart = character.RootPart
	const Humanoid = character.Humanoid
	const VFXService = Crane:GetService("VFXService")

	const CombatService = Crane:GetService("CombatService")

	const AttackInfo = self.Data.AttackInfo

	self.AlreadyHit = {}

	self.Sequence = self.Cleaner:Add(CombatService.CreateSequence(character, {
		Frames = {
			{
				0,
				function(seq)
					seq.Cleaner:Add(CombatService:AddArmor(character, true))
					seq.Cleaner:Add(character:AddParameter("MaxWalkSpeed", 3))
					seq.Cleaner:Add(character:AddParameter("MaxJumpPower", 0))

					table.clear(self.AlreadyHit)

					VFXService:StartEffect(Players:GetPlayers(), "Animation", {
						Character = character.instance,
						Animation = self:GetAsset("Animations/Bonk"),
						Speed = seq.Speed,
					})

					VFXService:StartEffect(Players:GetPlayers(), "Sound", {
						Origin = RootPart,
						Sound = self:GetAsset("Sounds/BonkSlam"),
						Speed = seq.Speed,
					})
				end,
			},

			{
				24,
				function()
					VFXService:StartEffect(Players:GetPlayers(), "EmitParticle", {
						Particle = self:GetAsset("Models/BonkSlam"),
						Origin = RootPart.CFrame,
						Offset = CFrame.new(0, -2.5, -7),
					})
				end,
			},

			{
				25,
				function(seq, Frame)
					const Targets = CombatService:Hitbox({
						Caster = character,
						Info = AttackInfo.Hitbox,
						Skill = self,
					})

					for _, Target in Targets do
						if table.find(self.AlreadyHit, Target) then continue end

						CombatService:Attack({
							Attacker = character,
							Victim = Target,
							Info = AttackInfo,
						}):andThen(function(Data: types.AttackData)
							if not Data.State.Success then return end
							table.insert(self.AlreadyHit, Target)

							--VFXService:StartEffect(Players:GetPlayers(), "Sound", { Origin = Data.Victim.RootPart.CFrame, Sound = Sounds["ArcSpearStrikeHit"] })
						end)
					end
				end,
				35,
			},

			{ 36 },
		},
	}))
end

function Skill.Activate(self)
	if self.Sequence then
		self.Sequence:Play()
		self.Sequence:Await()
	end
end

function Skill.Interrupt(self)
	const character = self.Character
	const VFXService = Crane:GetService("VFXService")

	if self.Sequence then self.Sequence:Stop() end

	VFXService:StopEffect(Players:GetPlayers(), "Animation", {
		Character = character.instance,
		Animation = self:GetAsset("Animations/Bonk").Animation,
	})
end

return Skill
