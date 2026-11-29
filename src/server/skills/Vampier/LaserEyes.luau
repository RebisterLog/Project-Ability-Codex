--[=[ LASEREYES

   Blood-powered beam attack for the Vampier spec. Costs 15 Blood upfront,
   then charges briefly before a 40-stud eye beam sweeps from -45 to +45
   degrees. Each target is hit at most once per cast. The beam is replicated
   with the existing VampierLaserEyes effect; movement correction is disabled
   on the hitbox on purpose because Origin follows the sweeping beam, not the
   caster's root.

   ASSETS:

   Animations
      LaserEyes : Loopable clip played once for the whole cast.
   Sounds
      LaserEyes : One-shot sound played on the charge-up frame.
   Models
      LaserGlow : Particle emitted at the caster's root on frame 0.
      LaserBeam : Beam template passed to the VampierLaserEyes effect.
      LaserImpact : Hit particle played on every landed beam tick.

]=]

const Players = game:GetService("Players")
const ReplicatedStorage = game:GetService("ReplicatedStorage")
const ServerScriptService = game:GetService("ServerScriptService")
const Crane = require(ReplicatedStorage.shared.packages.Crane)
const Enums = require(ServerScriptService.server.Enums)
const types = require(ServerScriptService.server.types)

const SWEEP_START_FRAME = 30
const SWEEP_END_FRAME = 60
const FINAL_FRAME = 65
const START_PITCH = -45
const END_PITCH = 90
const BLOOD_COST = 15

const Skill: types.SkillData = {
	DisplayName = "LaserEyes",
	ChargeId = "BloodCharge",
	ChargeCost = BLOOD_COST,
	Cooldown = 0,
	UseCooldown = 8,

	SkillCharacters = { "Hit", "Stun", "Projectile" },
}

function Skill.onInit(self)
	const character = self.Character
	const RootPart = character.RootPart
	const VFXService = Crane:GetService("VFXService")
	const CombatService = Crane:GetService("CombatService")

	self.AlreadyHit = {}

	self.Sequence = self.Cleaner:Add(CombatService.CreateSequence(character, {
		Frames = {
			{
				0,
				function(seq)
					table.clear(self.AlreadyHit)
					-- Strong slow for the whole cast; released by seq.Cleaner on end/interrupt.
					seq.Cleaner:Add(character:AddParameter("MaxWalkSpeed", Enums.CastSpeed.Slowed))

					const anim = self:GetAsset("Animations/LaserEyes")
					VFXService:StartEffect(Players:GetPlayers(), "Animation", {
						Character = character.instance,
						Animation = anim,
						Speed = seq.Speed,
					})
					seq.Cleaner:Add(function()
						VFXService:StopEffect(Players:GetPlayers(), "Animation", {
							Character = character.instance,
							Animation = anim.Animation,
						})
					end)

					self.GlowUUID = os.clock()
					VFXService:StartEffect(Players:GetPlayers(), "EmitParticle", {
						UUID = self.GlowUUID,
						Particle = self:GetAsset("Models/LaserGlow"),
						Origin = RootPart,
					})
					seq.Cleaner:Add(function()
						VFXService:StopEffect(Players:GetPlayers(), "EmitParticle", {
							UUID = self.GlowUUID,
						})
					end)

					VFXService:StartEffect(Players:GetPlayers(), "Sound", {
						Origin = RootPart,
						Sound = self:GetAsset("Sounds/LaserEyes"),
					})

					self.BeamUUID = os.clock()
					seq.Cleaner:Add(function()
						VFXService:StopEffect(Players:GetPlayers(), "VampierLaserEyes", {
							UUID = self.BeamUUID,
						})
					end)
				end,
			},

			{
				SWEEP_START_FRAME,
				function(_seq, frame)
					const t = math.clamp(
						(frame - SWEEP_START_FRAME) / (SWEEP_END_FRAME - SWEEP_START_FRAME),
						0,
						1
					)
					const pitch = math.rad(START_PITCH + (END_PITCH - START_PITCH) * t)
					const eye = RootPart.CFrame * CFrame.new(0, 1.4, 0)
					const beamCFrame = eye * CFrame.Angles(pitch, 0, 0)

					VFXService:StartEffect(Players:GetPlayers(), "VampierLaserEyes", {
						UUID = self.BeamUUID,
						Beam = self:GetAsset("Models/LaserBeam"),
						CFrame = beamCFrame,
						Length = 40,
					})

					const Targets = CombatService:Hitbox({
						Skill = self,
						Caster = character,
						Info = {
							Size = Vector3.new(2, 2, 40),
							Offset = CFrame.new(0, 0, -20),
							Origin = beamCFrame,
							SortByDistance = true,
							Debug = true,
						},
					})

					for _, Target in Targets do
						if table.find(self.AlreadyHit, Target) then continue end

						CombatService:Attack({
							Attacker = character,
							Victim = Target,
							Info = {
								Priority = Enums.IFrames.True,
								Damage = 3,
								Block = {
									Blockable = true,
									PerfectBlockable = true,
									BlockBreak = false,
									BlockCancel = false,
									BlockIgnore = false,
								},
								HitEffects = {
									{
										Particle = "Models/LaserImpact",
										Sound = "Default",
									},
								},
							},
						}):andThen(function(data: types.AttackData)
							if data.State.Success then table.insert(self.AlreadyHit, Target) end
						end)
					end
				end,
				SWEEP_END_FRAME,
				Interval = 3,
				Offset = 0,
			},

			{ FINAL_FRAME },
		},
	}))
end

function Skill.Activate(self)
	const CombatService = Crane:GetService("CombatService")
	const paid, _ = CombatService:ConsumeCharge(
		self.Character,
		"BloodCharge",
		self.Proxy().Parameters.ChargeCost
	)
	if not paid then return end

	self:SetCooldown(self.Data.UseCooldown)

	if self.Sequence then
		self.Sequence:Play()
		self.Sequence:Await()
	end
end

function Skill.Interrupt(self)
	if self.Sequence then self.Sequence:Stop() end
end

return Skill
