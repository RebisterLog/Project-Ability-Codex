--[=[ BLOODSUCK

   Hold-to-cast Vampier lunge. After a 30-frame windup (rooted, but still able
   to turn), the caster dashes for 30 frames with a caster-attached hitbox on
   every frame. The first hit immediately grabs the victim, refills Blood to
   full and switches to a short throw sequence with both fighters rooted.
   The lunge itself is free.

   ASSETS:

   Animations
      BloodSuckDash : caster clip played for the whole lunge
      BloodSuckGrab : caster clip played while the victim is held
      BloodSuckVictim : victim clip played while drained

   Sounds
      BloodSuck : lunge sound on cast
      BloodDrain : drain sound on cast

   Models
      BloodTrail : particle emitted along the dash path
      BloodBurst : particle emitted at the grab
      BloodDrain : particle emitted on the grabbed victim
]=]

const Players = game:GetService("Players")
const ReplicatedStorage = game:GetService("ReplicatedStorage")
const ServerScriptService = game:GetService("ServerScriptService")

const Crane = require(ReplicatedStorage.shared.packages.Crane)
const Enums = require(ServerScriptService.server.Enums)
const DashMovement = require(ReplicatedStorage.shared.DashMovement)
const ChargeConfigs = require(ReplicatedStorage.shared.configs.Charges)
const types = require(ServerScriptService.server.types)

const PRECAST_FRAMES = 25
const DASH_END_FRAME = 55
const FINAL_FRAME = 60
const THROW_PUSH = 10
const THROW_LIFT = 65

const Skill: types.SkillData = {
	DisplayName = "Blood Drain",
	Cooldown = 8,

	SkillCharacters = { "Hit", "IgnoreBlock", "ComboStarter" },

	AttackInfo = {
		Priority = Enums.IFrames.True,
		Damage = 8,
		Block = {
			Blockable = false,
			PerfectBlockable = false,
			BlockBreak = false,
			BlockCancel = false,
			BlockIgnore = true,
		},
		Ragdoll = {
			Duration = Enums.Ragdoll.Medium,
		},
		Knockback = {
			Direction = { Mode = "AwayFromAttacker" },
			Push = THROW_PUSH,
			Lift = THROW_LIFT,
			Hold = 0.1,
		},
		Stun = {
			Priority = Enums.Stun.Medium,
			Duration = Enums.StunTime.Light,
		},
	},
}

-- Destroying a LinearVelocity leaves AssemblyLinearVelocity intact, so clear the
-- horizontal momentum explicitly or the caster keeps coasting after the dash.
const function stopDash(self)
	if not self.Cleaner:Has("Mover") then return end
	const root = self.Character.RootPart
	self.Cleaner:Remove("Mover")
	self.DashMover = nil
	self.DashDirection = nil
	const velocity = root.AssemblyLinearVelocity
	root.AssemblyLinearVelocity = Vector3.new(0, velocity.Y, 0)
end

function Skill.onInit(self)
	const character = self.Character
	const RootPart = character.RootPart

	const VFXService = Crane:GetService("VFXService")
	const CombatService = Crane:GetService("CombatService")

	const AttackInfo = self.Data.AttackInfo

	self.AlreadyHit = {}
	self.Target = nil

	self.GrabSequence = self.Cleaner:Add(CombatService.CreateSequence(character, {
		Validator = function()
			return self.Target ~= nil
				and self.Target.instance.Parent ~= nil
				and self.Target.Humanoid.Health > 0
		end,

		Frames = {
			{
				0,
				function(seq)
					const target = self.Target

					-- Both fighters stay rooted while the grab animation plays.
					seq.Cleaner:Add(character:AddParameter("NoRotate", true))
					seq.Cleaner:Add(character:AddParameter("MaxWalkSpeed", Enums.CastSpeed.None))
					seq.Cleaner:Add(character:AddParameter("MaxJumpPower", Enums.CastSpeed.None))

					const grabClip = self:GetAsset("Animations/BloodSuckGrab")
					const victimClip = self:GetAsset("Animations/BloodSuckVictim")
					VFXService:StartEffect(Players:GetPlayers(), "Animation", {
						Character = character.instance,
						Animation = grabClip,
						Speed = seq.Speed,
					})
					VFXService:StartEffect(Players:GetPlayers(), "Animation", {
						Character = target.instance,
						Animation = victimClip,
						Speed = seq.Speed,
					})

					const burstUUID = os.clock()
					-- One-shot burst at the grab point, driven by ForgeVFX.
					VFXService:StartEffect(Players:GetPlayers(), "EmitParticle", {
						UUID = burstUUID,
						Particle = self:GetAsset("Models/BloodBurst"),
						Origin = RootPart,
						UseForge = true,
					})

					const drainUUID = os.clock()
					-- Stream follows the victim for as long as the grab lasts.
					VFXService:StartEffect(Players:GetPlayers(), "ForgeVFXHold", {
						UUID = drainUUID,
						Template = self:GetAsset("Models/BloodDrain"),
						Origin = target.RootPart,
					})

					seq.Cleaner:Add(function()
						VFXService:StopEffect(Players:GetPlayers(), "Animation", {
							Character = character.instance,
							Animation = grabClip.Animation,
						})
						VFXService:StopEffect(Players:GetPlayers(), "Animation", {
							Character = target.instance,
							Animation = victimClip.Animation,
						})
						VFXService:StopEffect(Players:GetPlayers(), "EmitParticle", {
							UUID = burstUUID,
						})
						VFXService:StopEffect(Players:GetPlayers(), "ForgeVFXHold", {
							UUID = drainUUID,
						})
					end)
				end,
			},

			{
				180,
				function()
					self.Cleaner:Remove("Grab")
					if not self.Target then return end

					CombatService:Attack({
						Attacker = character,
						Victim = self.Target,
						Info = AttackInfo,
					})

					CombatService:AddCharge(
						character,
						"BloodCharge",
						ChargeConfigs.BloodCharge.Default.Max / 2
					)
				end,
			},

			{ 190 },
		},
	}))

	-- No Validator on the lunge sequence: Target is created and cleared by its
	-- own frames, so validating on it could stop the cast before frame 0.
	self.Sequence = self.Cleaner:Add(CombatService.CreateSequence(character, {
		Frames = {
			{
				0,
				function(seq)
					table.clear(self.AlreadyHit)
					self.Target = nil

					-- Rooted during the windup; NoRotate is deliberately absent.
					seq.Cleaner:Add(character:AddParameter("MaxWalkSpeed", Enums.CastSpeed.None))
					seq.Cleaner:Add(character:AddParameter("MaxJumpPower", Enums.CastSpeed.None))
				end,
			},

			{
				PRECAST_FRAMES,
				function(seq)
					const look = RootPart.CFrame.LookVector
					const direction = Vector3.new(look.X, 0, look.Z).Unit
					const mover = DashMovement.Apply(RootPart, direction)
					-- Apply() reads the global Dash.Config.Speed; override it with a
					-- sharp one-frame burst that the next frames taper down.
					mover.Velocity.VectorVelocity = direction * 150
					self.Cleaner:Set("Mover", mover, "Destroy")
					self.DashMover = mover
					self.DashDirection = direction

					const dashClip = self:GetAsset("Animations/BloodSuckDash")
					VFXService:StartEffect(Players:GetPlayers(), "Animation", {
						Character = character.instance,
						Animation = dashClip,
						Speed = seq.Speed,
					})
					VFXService:StartEffect(Players:GetPlayers(), "Sound", {
						Origin = RootPart,
						Sound = self:GetAsset("Sounds/BloodSuck"),
					})
					VFXService:StartEffect(Players:GetPlayers(), "Sound", {
						Origin = RootPart,
						Sound = self:GetAsset("Sounds/BloodDrain"),
					})

					const trailUUID = os.clock()
					-- Dash trail rides the moving caster's root.
					VFXService:StartEffect(Players:GetPlayers(), "ForgeVFXHold", {
						UUID = trailUUID,
						Template = self:GetAsset("Models/BloodTrail"),
						Origin = RootPart,
					})

					seq.Cleaner:Add(function()
						VFXService:StopEffect(Players:GetPlayers(), "Animation", {
							Character = character.instance,
							Animation = dashClip.Animation,
						})
						VFXService:StopEffect(Players:GetPlayers(), "ForgeVFXHold", {
							UUID = trailUUID,
						})
					end)
				end,
			},

			{
				PRECAST_FRAMES,
				function(_seq, frame)
					-- Linear taper from the opening burst to a near-stop.
					const t = (frame - PRECAST_FRAMES) / (DASH_END_FRAME - PRECAST_FRAMES)
					const speed = Enums.CastSpeed.Lunge
						+ (Enums.CastSpeed.Slowed - Enums.CastSpeed.Lunge) * t
					const mover = self.DashMover
					if mover and mover.Velocity then
						mover.Velocity.VectorVelocity = self.DashDirection * speed
					end
				end,
				DASH_END_FRAME,
				Interval = 1,
			},

			{
				PRECAST_FRAMES,
				function(seq)
					-- No explicit Origin: the box follows the caster's RootPart and
					-- rotates with them for the whole lunge.
					const targets = CombatService:Hitbox({
						Skill = self,
						Caster = character,
						Info = {
							Size = Vector3.new(4, 4, 6),
							Offset = CFrame.new(0, 0, -2),
							SortByDistance = true,
							Debug = true,
						},
					})

					-- Probe only: run the IFrames/Armor/Block hooks without
					-- dealing damage or applying the throw's effects.
					const probeInfo = table.clone(AttackInfo)
					probeInfo.Damage = nil
					probeInfo.Stun = nil
					probeInfo.Ragdoll = nil
					probeInfo.Knockback = nil
					probeInfo.HitEffects = nil

					for _, target in targets do
						if self.Target then break end
						if table.find(self.AlreadyHit, target) then continue end

						table.insert(self.AlreadyHit, target)

						CombatService:Attack({
							Attacker = character,
							Victim = target,
							Info = probeInfo,
						}):andThen(function(Data: types.AttackData)
							-- Armor keeps Success true but clears Continue.
							if
								not Data.State.Success
								or not Data.State.Continue
								or self.Target
								or not seq:IsPlaying()
							then
								self.Target = nil
								table.clear(self.AlreadyHit)
								self.Cleaner:Remove("Grab")
								stopDash(self)
								seq:Stop()
								return
							end

							self.Target = target
							self.Cleaner:Set(
								"Grab",
								CombatService:CreateGrab(character, target, {
									Victim = {
										Bind = {
											Part0 = RootPart,
											Part1 = target.RootPart,
											Offset = CFrame.new(0, 0, -3),
										},
									},
								})
							)

							stopDash(self)
							seq:Stop()
							self.GrabSequence:Play()
						end)

						break -- nearest target only
					end
				end,
				DASH_END_FRAME,
				Interval = 1,
			},

			{
				DASH_END_FRAME,
				function()
					stopDash(self)
				end,
			},

			{ FINAL_FRAME },
		},
	}))

	self.Cleaner:Add(self.Deactivated:Connect(function()
		-- Releasing during the windup must not cancel before the dash starts.
		if not self.Cleaner:Has("Mover") then return end
		if self.Sequence and self.Sequence:IsPlaying() then self.Sequence:Stop() end
		stopDash(self)
	end))
end

function Skill.Activate(self)
	self.Target = nil
	table.clear(self.AlreadyHit)

	if self.Sequence then
		self.Sequence:Play()
		self.Sequence:Await()
	end

	if self.GrabSequence and self.GrabSequence:IsPlaying() then self.GrabSequence:Await() end
end

function Skill.Interrupt(self)
	if self.Sequence then self.Sequence:Stop() end
	if self.GrabSequence then self.GrabSequence:Stop() end
	stopDash(self)
	self.Cleaner:Remove("Grab")
end

return Skill
