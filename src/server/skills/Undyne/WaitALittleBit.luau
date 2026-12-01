--!native
--!optimize 2

--[=[ WaitALittleBit

   Big circular sweep attack centered on the caster. Grants hyper armor during the wind-up
   and hits all enemies in a large radius around the caster. Breaks blocking enemies but can
   be perfect blocked.


   ASSETS:

   Animations
      WaitALittleBit : Animation for the sweep

   Sounds
      WaitALittleBit : Sound for the cast
      WaitALittleBitHit : Sound for hit connect
]=]

const Players = game:GetService("Players")
const ReplicatedStorage = game:GetService("ReplicatedStorage")
const ServerScriptService = game:GetService("ServerScriptService")
const Crane = require(ReplicatedStorage.shared.packages.Crane)
const Enums = require(ServerScriptService.server.Enums)
const types = require(ServerScriptService.server.types)

const Skill: types.SkillData = {
	DisplayName = "Wait A Little Bit",
	BaseSpec = "Undyne",
	Cooldown = 4,

	SkillCharacters = {
		"Hit",
		"ComboEnder",
		"PerfectBlockable",
		"Armored",
		"BlockBreaker",
		"Blockable",
		"Ragdoll",
		"Interruptable",
	},

	AttackInfo = {
		Priority = Enums.IFrames.Ragdoll,

		Hitbox = {
			Size = 10,
			Offset = CFrame.new(0, 0, 0),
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

		Ragdoll = {
			Duration = 1.5,
		},

		Knockback = {
			Direction = { Mode = "AwayFromAttacker" },
			Push = 40,
			Lift = 20,
			Hold = 0.1,
		},

		HitEffects = { {
			Particle = "Default",
			Sound = "Default",
		} },
	},
}

function Skill:onInit()
	const character = self.Character :: types.Character
	const RootPart = character.RootPart
	const VFXService = Crane:GetService("VFXService")
	const CombatService = Crane:GetService("CombatService")

	const AttackInfo = self.Data.AttackInfo

	self.AlreadyHit = {}

	self.Sequence = self.Cleaner:Add(CombatService.CreateSequence(character, {
		Frames = {
			{
				0,
				function(seq)
					seq.Cleaner:Set("Armor", CombatService:AddArmor(character, true))
					seq.Cleaner:Add(character:AddParameter("MaxWalkSpeed", 3))
					seq.Cleaner:Add(character:AddParameter("MaxJumpPower", 0))

					table.clear(self.AlreadyHit)

					local waitAnim = self:GetAsset("Animations/WaitALittleBit")
					VFXService:StartEffect(Players:GetPlayers(), "Animation", {
						Character = character.instance,
						Animation = waitAnim,
						Speed = seq.Speed,
					})

					VFXService:StartEffect(Players:GetPlayers(), "Sound", {
						Origin = RootPart,
						Sound = self:GetAsset("Sounds/WaitALittleBit"),
						Speed = seq.Speed,
					})

					seq.Cleaner:Add(function()
						VFXService:StopEffect(Players:GetPlayers(), "Animation", {
							Character = character.instance,
							Animation = waitAnim.Animation,
						})
					end)
				end,
			},

			{
				75,
				function(seq)
					const Targets = CombatService:Hitbox({
						Skill = self,
						Caster = character,
						Info = AttackInfo.Hitbox,
					}) :: { types.Character }

					for _, Target in Targets do
						if table.find(self.AlreadyHit, Target) then continue end

						CombatService:Attack({
							Attacker = character,
							Victim = Target,
							Info = AttackInfo,
						}):andThen(function(Data: types.AttackData)
							if not Data.State.Success then return end
							table.insert(self.AlreadyHit, Target)

							VFXService:StartEffect(Players:GetPlayers(), "Sound", {
								Origin = Target.RootPart,
								Sound = self:GetAsset("Sounds/WaitALittleBitHit"),
								Speed = seq.Speed,
							})
						end)
					end
				end,
				80,
			},

			{
				125,
				function(seq)
					seq.Cleaner:Remove("Armor")
				end,
			},

			{ 130 },
		},
	}))
end

function Skill:Activate()
	if self.Sequence then
		self.Sequence:Play()
		self.Sequence:Await()
	end
end

function Skill:Interrupt()
	const VFXService = Crane:GetService("VFXService")

	if self.Sequence then self.Sequence:Stop() end

	VFXService:StopEffect(Players:GetPlayers(), "Animation", {
		Character = self.Character.instance,
		Animation = self:GetAsset("Animations/WaitALittleBit").Animation,
	})
end

return Skill
