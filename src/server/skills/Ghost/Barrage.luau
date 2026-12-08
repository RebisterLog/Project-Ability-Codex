--!native
--!optimize 2
--[[
	Ghost Barrage

	Stationary 2-second barrage. The caster is rooted for 120 frames and a
	hitbox in front of the caster is queried every 8 frames (Sequencer runs at
	60 frames per second). GhostFlame is welded in front for the cast.

	ASSETS
	- Animations/Barrage
	- Sounds/Barrage
	- Models/GhostFlame
]]

const Players = game:GetService("Players")
const ReplicatedStorage = game:GetService("ReplicatedStorage")
const ServerScriptService = game:GetService("ServerScriptService")
const Crane = require(ReplicatedStorage.shared.packages.Crane)
const Enums = require(ServerScriptService.server.Enums)
const types = require(ServerScriptService.server.types)

const Skill: types.SkillData = {
	DisplayName = "Ghost Barrage",
	Cooldown = 2,

	SkillCharacters = { "Hit", "Blockable" },

	BarrageInfo = {
		Hitbox = {
			Size = Vector3.new(6, 6, 8),
			Offset = CFrame.new(0, 0, -4),
		},

		Damage = 0.1,

		Block = {
			Blockable = true,
			PerfectBlockable = false,
			BlockBreak = false,
			BlockCancel = false,
			BlockIgnore = false,
		},

		Stun = {
			Priority = Enums.Stun.Heavy,
			Duration = Enums.StunTime.ExtraLight,
		},

		Knockback = {
			Direction = { Mode = "AwayFromAttacker" },
			Push = 6,
			Lift = 0,
			Hold = 0.05,
		},
	} :: types.AttackInfo,
}

function Skill:onInit()
	const character = self.Character
	const RootPart = character.RootPart
	const VFXService = Crane:GetService("VFXService")
	const CombatService = Crane:GetService("CombatService")

	const barrageAnim = self:GetAsset("Animations/Barrage")
	const barrageSound = self:TryGetAsset("Sounds/Barrage")
	const flameVFX = self:GetAsset("Models/GhostFlame")

	self.Sequence = self.Cleaner:Add(CombatService.CreateSequence(character, {
		Frames = {
			{
				0,
				function(seq)
					seq.Cleaner:Add(character:AddParameter("MaxWalkSpeed", 0))
					seq.Cleaner:Add(character:AddParameter("MaxJumpPower", 0))

					VFXService:StartEffect(Players:GetPlayers(), "Animation", {
						Character = character.instance,
						Animation = barrageAnim,
						Speed = seq.Speed,
					})
					if barrageSound then
						VFXService:StartEffect(Players:GetPlayers(), "Sound", {
							Origin = RootPart,
							Sound = barrageSound,
							Speed = seq.Speed,
						})
					end

					const flameUUID = os.clock()
					VFXService:StartEffect(Players:GetPlayers(), "ForgeVFXHold", {
						UUID = flameUUID,
						Template = flameVFX,
						Origin = RootPart,
						Offset = CFrame.new(0, 0, -4),
					})

					seq.Cleaner:Add(function()
						VFXService:StopEffect(Players:GetPlayers(), "Animation", {
							Character = character.instance,
							Animation = barrageAnim.Animation,
						})
						if barrageSound then
							VFXService:StopEffect(Players:GetPlayers(), "Sound", {
								Origin = RootPart,
								Sound = barrageSound,
							})
						end
						VFXService:StopEffect(Players:GetPlayers(), "ForgeVFXHold", {
							UUID = flameUUID,
						})
					end)
				end,
			},

			{
				8,
				function()
					const targets = CombatService:Hitbox({
						Skill = self,
						Caster = character,
						Info = self.Data.BarrageInfo.Hitbox,
					})

					for _, target in targets do
						CombatService:Attack({
							Skill = self,
							Victim = target,
							Info = self.Data.BarrageInfo,
						})
					end
				end,
				120,
				Interval = 8,
			},

			{ 121 },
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
	if self.Sequence then self.Sequence:Stop() end
end

return Skill
