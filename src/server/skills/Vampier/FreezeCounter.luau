--!native
--!optimize 2

--[=[ FREEZECOUNTER

   Blood-fuelled parry. The first hit that lands during the counter window is
   fully negated (damage, stun, ragdoll, knockback and angular are cleared), the
   attacker is interrupted and thrown back with a freezing counter-strike.
   Missing the window leaves the caster vulnerable for the end lag.

   Costs 25 Blood on cast; no refund when the window is missed.


   ASSETS:

   Animations
      Counter : Animation for the counter window stance
      CounterHit : Animation for the counter throw, played on the caster
      EnemyCounter : Animation played on the countered attacker

   Sounds
      CounterStart : Sound played when the window opens
      CounterHit : Sound played when the counter throw connects

   Models
      CounterAura : Particle emitted while the counter window is open
      CounterBurst : Particle emitted at the counter throw
      CounterFrost : Frost particle emitted on the countered attacker
]=]

const Players = game:GetService("Players")
const ReplicatedStorage = game:GetService("ReplicatedStorage")
const ServerScriptService = game:GetService("ServerScriptService")
const Crane = require(ReplicatedStorage.shared.packages.Crane)
const Enums = require(ServerScriptService.server.Enums)
const Sequencer = require(ReplicatedStorage.shared.packages.Sequencer)
const types = require(ServerScriptService.server.types)

const BLOOD_COST = 25
const COUNTER_OFFSET = CFrame.new(0, 0, -4) * CFrame.Angles(0, math.pi, 0)
const START_HIT_FRAME = 30
const FINAL_FRAME = 45
const COUNTER_WINDOW = 45
const END_LAG = 30
const COUNTER_PUSH = 10
const COUNTER_LIFT = 65

const Skill: types.SkillData = {
	DisplayName = "FreezeCounter",
	ChargeId = "BloodCharge",
	ChargeCost = BLOOD_COST,
	BaseSpec = "Vampier",
	Cooldown = 0,
	UseCooldown = 20,

	SkillCharacters = {
		"Counter",
		"Defense",
	},

	-- how long (in frames) incoming hits can still be countered
	CounterWindow = COUNTER_WINDOW,

	-- vulnerable frames after the window closed
	EndLag = END_LAG,

	-- the throw that lands on the countered attacker
	CounterInfo = {
		Priority = Enums.IFrames.Ragdoll,

		Damage = 15,

		Block = {
			Blockable = false,
			PerfectBlockable = false,
			BlockBreak = false,
			BlockCancel = false,
			BlockIgnore = true,
		},

		Knockback = {
			Direction = { Mode = "AwayFromAttacker" },
			Push = COUNTER_PUSH,
			Lift = COUNTER_LIFT,
			Hold = 0.1,
		},

		Ragdoll = {
			Duration = Enums.Ragdoll.Heavy,
		},

		Stun = {
			Priority = Enums.Stun.Heavy,
			Duration = 1.5,
		},
	},
}

function Skill.onInit(self)
	const character = self.Character :: types.Character
	const RootPart = character.RootPart
	const VFXService = Crane:GetService("VFXService")
	const CombatService = Crane:GetService("CombatService")

	self.Countered = false
	self.CanCounter = false
	self.Target = nil :: types.Character?

	self.CounterSequence = self.Cleaner:Add(CombatService.CreateSequence(character, {
		Validator = function()
			const target = self.Target
			if not target or not target.instance.Parent then return false end

			return true
		end,

		Frames = {
			{
				0,
				function(seq: Sequencer.Sequencer)
					const target = self.Target
					if not target then return end

					seq.Cleaner:Add(character:AddParameter("MaxWalkSpeed", Enums.CastSpeed.None))
					seq.Cleaner:Add(character:AddParameter("MaxJumpPower", Enums.CastSpeed.None))

					const casterClip = self:GetAsset("Animations/CounterHit")
					const targetClip = self:GetAsset("Animations/EnemyCounter")
					const hitSound = self:GetAsset("Sounds/CounterHit")
					const burstUUID = os.clock()
					const frostUUID = burstUUID + 1 -- distinct keys for independent cleanup

					VFXService:StartEffect(Players:GetPlayers(), "Animation", {
						Character = character.instance,
						Animation = casterClip,
						Speed = seq.Speed,
					})

					VFXService:StartEffect(Players:GetPlayers(), "Animation", {
						Character = target.instance,
						Animation = targetClip,
						Speed = seq.Speed,
					})

					VFXService:StartEffect(Players:GetPlayers(), "Sound", {
						Origin = RootPart,
						Sound = hitSound,
						Speed = seq.Speed,
					})

					-- World-point flashes driven by ForgeVFX.
					VFXService:StartEffect(Players:GetPlayers(), "EmitParticle", {
						UUID = burstUUID,
						Particle = self:GetAsset("Models/CounterBurst"),
						Origin = RootPart,
						UseForge = true,
					})

					VFXService:StartEffect(Players:GetPlayers(), "EmitParticle", {
						UUID = frostUUID,
						Particle = self:GetAsset("Models/CounterFrost"),
						Origin = target.RootPart,
						UseForge = true,
					})

					seq.Cleaner:Add(function()
						VFXService:StopEffect(Players:GetPlayers(), "Animation", {
							Character = character.instance,
							Animation = casterClip.Animation,
						})
					end)

					seq.Cleaner:Add(function()
						VFXService:StopEffect(Players:GetPlayers(), "Animation", {
							Character = target.instance,
							Animation = targetClip.Animation,
						})
					end)

					seq.Cleaner:Add(function()
						VFXService:StopEffect(
							Players:GetPlayers(),
							"EmitParticle",
							{ UUID = burstUUID }
						)
					end)

					seq.Cleaner:Add(function()
						VFXService:StopEffect(
							Players:GetPlayers(),
							"EmitParticle",
							{ UUID = frostUUID }
						)
					end)

					seq.Cleaner:Set(
						"GrabObject",
						CombatService:CreateGrab(
							character,
							target,
							{
								Attacker = {},
								Victim = {
									Bind = {
										Part0 = RootPart,
										Part1 = target.RootPart,
										Offset = COUNTER_OFFSET,
									},
								},
							} :: types.GrabData
						)
					)
				end,
			},

			{
				START_HIT_FRAME,
				function(seq)
					const target = self.Target
					if not target then return end

					seq.Cleaner:Remove("GrabObject")

					CombatService:Attack({
						Attacker = character,
						Victim = target,
						Info = self.Data.CounterInfo,
					})
				end,
			},

			{ FINAL_FRAME },
		},
	}))

	self.Sequence = self.Cleaner:Add(CombatService.CreateSequence(character, {
		Frames = {
			{
				0,
				function(seq)
					seq.Cleaner:Add(character:AddParameter("MaxWalkSpeed", Enums.CastSpeed.None))
					seq.Cleaner:Add(character:AddParameter("MaxJumpPower", Enums.CastSpeed.None))

					self.Countered = false
					self.CanCounter = true
					self.Target = nil

					const clip = self:GetAsset("Animations/Counter")
					const auraUUID = os.clock()

					VFXService:StartEffect(Players:GetPlayers(), "Animation", {
						Character = character.instance,
						Animation = clip,
						Speed = seq.Speed,
					})

					VFXService:StartEffect(Players:GetPlayers(), "Sound", {
						Origin = RootPart,
						Sound = self:GetAsset("Sounds/CounterStart"),
						Speed = seq.Speed,
					})

					-- Aura rides the caster for the whole counter window.
					VFXService:StartEffect(Players:GetPlayers(), "ForgeVFXHold", {
						UUID = auraUUID,
						Template = self:GetAsset("Models/CounterAura"),
						Origin = RootPart,
					})

					seq.Cleaner:Add(function()
						VFXService:StopEffect(Players:GetPlayers(), "Animation", {
							Character = character.instance,
							Animation = clip.Animation,
						})
					end)

					seq.Cleaner:Add(function()
						VFXService:StopEffect(
							Players:GetPlayers(),
							"ForgeVFXHold",
							{ UUID = auraUUID }
						)
					end)

					seq.Cleaner:Add(
						CombatService.Attacked:Connect(
							function(Type: string, Data: types.AttackData)
								if Type ~= "Precast" or Data.Victim ~= character then return end
								if not self.CanCounter or self.Countered then return end
								if Data.Attacker == character then return end

								self.Countered = true
								self.CanCounter = false

								-- Info is shared between Precast and Cast, so clearing it here
								-- prevents damage, stun, knockback, ragdoll and angular from applying
								Data.Info.Damage = nil
								Data.Info.Stun = nil
								Data.Info.Ragdoll = nil
								Data.Info.Knockback = nil
								Data.Info.Angular = nil

								Data.State.Success = false
								Data.State.Continue = false

								-- stops the attacker's current skill and drops their hyper armor
								CombatService.Interrupted:Fire(Data.Attacker)

								for _, armor in table.clone(Data.Attacker.Parameters.Armor.Objects) do
									armor:Destroy()
								end

								self.Target = Data.Attacker

								self.CounterSequence:Play()
								seq:Stop()
							end
						)
					)
				end,
			},

			{
				COUNTER_WINDOW,
				function()
					self.CanCounter = false
					if self.Countered then return end

					VFXService:StartEffect(Players:GetPlayers(), "Highlight", {
						Character = character.instance,
						FillColor = Color3.fromRGB(255, 60, 60),
						OutlineColor = Color3.fromRGB(255, 60, 60),
						FillTransparency = 0.5,
						OutlineTransparency = 0,
						Lifetime = 1,
						Tween = true,
					})
				end,
			},

			{ COUNTER_WINDOW + END_LAG },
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

	if self.CounterSequence and self.CounterSequence:IsPlaying() then
		self.CounterSequence:Await()
	end
end

function Skill.Interrupt(self)
	if self.Sequence then self.Sequence:Stop() end
	if self.CounterSequence then self.CounterSequence:Stop() end

	self.CanCounter = false
	self.Countered = true
end

return Skill
