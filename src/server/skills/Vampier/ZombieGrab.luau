--[=[ ZOMBIEGRAB

   Summons a zombie clone that lunges and grabs the nearest living target,
   holding them in place without dealing damage. Costs 50 Blood. The zombie
   is a cosmetic clone: no Character component, no health, never a target.

   ASSETS:

   Animations
      ZombieSummon : summon animation played on the caster
      ZombieLunge  : lunge animation played on the zombie
      ZombieHold   : hold animation played on the zombie
      ZombieVictim : hold animation played on the grabbed target

   Sounds
      ZombieSpawn : summon sound at the caster's root
      ZombieGrowl : lunge sound at the zombie
      ZombieClaw  : grab sound at the zombie

   Models
      Zombie        : model cloned into workspace.Live
      ZombieSpawn   : particle emitted at the zombie on summon
      ZombieClaw    : particle emitted at the victim on grab
      ZombieHold    : particle emitted at the zombie on grab
      ZombieDissolve: particle emitted at the zombie when the grab ends
]=]

const Players = game:GetService("Players")
const ReplicatedStorage = game:GetService("ReplicatedStorage")
const ServerScriptService = game:GetService("ServerScriptService")
const Crane = require(ReplicatedStorage.shared.packages.Crane)
const Enums = require(ServerScriptService.server.Enums)
const Sequencer = require(ReplicatedStorage.shared.packages.Sequencer)
const types = require(ServerScriptService.server.types)

-- Stop() is idempotent, so this is safe from Activate, Interrupt and onDestroy.
const function stopSequences(self)
	if self.Sequence then self.Sequence:Stop() end
	if self.ZombieSequence then self.ZombieSequence:Stop() end
end

const Skill: types.SkillData = {
	DisplayName = "ZombieGrab",
	Cooldown = 15,
	SkillCharacters = { "Stun", "IgnoreBlock" },
	Checks = {
		IsGrounded = true,
	},
	onDestroy = stopSequences,
}

-- Clone once per cast and strip every physical interaction up front. The
-- model is stored on the skill so all frames address the same instance.
const function prepareZombie(self)
	const zombie = self:GetAsset("Models/Zombie"):Clone() :: Model

	if not zombie.PrimaryPart then
		zombie.PrimaryPart = (
			zombie:FindFirstChild("HumanoidRootPart")
			or zombie:FindFirstChildWhichIsA("BasePart")
		) :: BasePart?
	end

	for _, part in zombie:QueryDescendants("BasePart") :: { BasePart } do
		part.Massless = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
	end

	-- The service recursively assigns the group to the whole model, so an
	-- authored "Default" group on a swapped asset cannot collide with the caster.
	Crane:GetService("CollisionService"):SetCollisionGroup("NoCollision", zombie)

	const controller = zombie:FindFirstChildOfClass("AnimationController")
		or Instance.new("AnimationController")
	if not controller.Parent then controller.Parent = zombie end

	const animator = controller:FindFirstChildOfClass("Animator") or Instance.new("Animator")
	if not animator.Parent then animator.Parent = controller end

	self.Zombie = zombie
	return zombie, zombie.PrimaryPart :: BasePart
end

function Skill.onInit(self)
	const character = self.Character
	const root = character.RootPart
	const CombatService = Crane:GetService("CombatService")
	const VFXService = Crane:GetService("VFXService")

	self.AlreadyHit = {}
	self.Target = nil
	self.Zombie = nil

	-- The zombie and the victim live in their own sequence so that stopping the
	-- short cast sequence on a grab does not destroy them.
	self.ZombieSequence = self.Cleaner:Add(CombatService.CreateSequence(character, {
		-- The zombie is spawned by frame 0, so it must not be a precondition:
		-- the sequencer validates before running that frame and would Stop() here.
		Validator = function()
			return not self.Target or self.Target.instance.Parent ~= nil
		end,

		Frames = {
			{
				0,
				function(seq: Sequencer.Sequencer)
					table.clear(self.AlreadyHit)
					self.Target = nil
					self.Zombie = nil
					self.Align = nil
					self.PositionAlign = nil

					-- Armor belongs to the zombie sequence: the short cast
					-- sequence stops on grab and would drop it immediately.
					seq.Cleaner:Add(CombatService:AddArmor(character))

					const zombie, zombieRoot = prepareZombie(self)

					const casterAttachment = Instance.new("Attachment")
					casterAttachment.Name = "ZombieFaceAttachment"
					casterAttachment.Parent = root
					seq.Cleaner:Add(casterAttachment)

					const zombieAttachment = Instance.new("Attachment")
					zombieAttachment.Name = "ZombieFaceAttachment"
					zombieAttachment.Parent = zombieRoot

					-- Attachment0 is the driven one: the zombie follows the caster,
					-- never the other way around. Reaction torque is off by default.
					const align = Instance.new("AlignOrientation")
					align.Name = "ZombieFaceCaster"
					align.Mode = Enum.OrientationAlignmentMode.TwoAttachment
					align.Attachment0 = zombieAttachment
					align.Attachment1 = casterAttachment
					align.RigidityEnabled = true
					align.Parent = zombieRoot
					seq.Cleaner:Add(align)
					self.Align = align

					const spawnCFrame = root.CFrame * CFrame.new(0, 0, -15)
					zombie:PivotTo(spawnCFrame)

					-- Hold the summon point without dragging the caster: reaction
					-- force is disabled by default and the zombie is Attachment0.
					const positionAlign = Instance.new("AlignPosition")
					positionAlign.Name = "ZombieHoldPosition"
					positionAlign.Mode = Enum.PositionAlignmentMode.OneAttachment
					positionAlign.Attachment0 = zombieAttachment
					positionAlign.Position = spawnCFrame.Position
					positionAlign.RigidityEnabled = true
					positionAlign.Parent = zombieRoot
					seq.Cleaner:Add(positionAlign)
					self.PositionAlign = positionAlign

					zombie.Parent = workspace.Live
					if character.Player then
						Crane.Utils.ChangeNetworkOwner(zombie, character.Player)
					end

					seq.Cleaner:Add(zombie)

					const summonClip = self:GetAsset("Animations/ZombieSummon")
					VFXService:StartEffect(Players:GetPlayers(), "Animation", {
						Character = character.instance,
						Animation = summonClip,
						Speed = seq.Speed,
					})
					seq.Cleaner:Add(function()
						VFXService:StopEffect(Players:GetPlayers(), "Animation", {
							Character = character.instance,
							Animation = summonClip.Animation,
						})
					end)
					const spawnUUID = os.clock()
					VFXService:StartEffect(Players:GetPlayers(), "EmitParticle", {
						UUID = spawnUUID,
						Particle = self:GetAsset("Models/ZombieSpawn"),
						Origin = zombieRoot,
						UseForge = true,
					})
					seq.Cleaner:Add(function()
						VFXService:StopEffect(Players:GetPlayers(), "EmitParticle", {
							UUID = spawnUUID,
						})
					end)
					VFXService:StartEffect(Players:GetPlayers(), "Sound", {
						Origin = root,
						Sound = self:GetAsset("Sounds/ZombieSpawn"),
					})
				end,
			},

			{
				2,
				function(seq: Sequencer.Sequencer)
					const zombieRoot = self.Zombie.PrimaryPart :: BasePart
					VFXService:StartEffect(Players:GetPlayers(), "Animation", {
						Character = self.Zombie,
						Animation = self:GetAsset("Animations/ZombieLunge"),
						Speed = seq.Speed,
					})
					VFXService:StartEffect(Players:GetPlayers(), "Sound", {
						Origin = zombieRoot,
						Sound = self:GetAsset("Sounds/ZombieGrowl"),
					})
				end,
			},

			{
				30,
				function(seq: Sequencer.Sequencer)
					-- Once a target is held the zombie is only a visual part of
					-- the victim: stop querying and stop steering it.
					if self.Target then return end

					const zombieRoot = self.Zombie.PrimaryPart :: BasePart
					const params = OverlapParams.new()
					params.FilterType = Enum.RaycastFilterType.Include
					params.FilterDescendantsInstances = { workspace.Live }

					const targets = CombatService:Hitbox({
						Skill = self,
						Caster = character,
						Info = {
							Size = Vector3.new(12, 7, 12),
							-- Half depth: the rear face stays 3 studs ahead of the zombie.
							Offset = CFrame.new(0, 0, -8),
							Origin = zombieRoot.CFrame,
							SortByDistance = true,
							Parameters = params,
							Debug = true,
						},
					})

					for _, target in targets do
						if self.Target then break end
						if table.find(self.AlreadyHit, target) then continue end
						if target.Humanoid.Health <= 0 then continue end
						table.insert(self.AlreadyHit, target)

						CombatService:Attack({
							Attacker = character,
							Victim = target,
							Info = {
								Priority = Enums.IFrames.True,
								Block = {
									Blockable = false,
									PerfectBlockable = false,
									BlockBreak = false,
									BlockCancel = false,
									BlockIgnore = true,
								},
								Stun = {
									Priority = Enums.Stun.Heavy,
									Duration = 2,
								},
							},
						}):andThen(function(data: types.AttackData)
							if not data.State.Success or self.Target or not seq:IsPlaying() then
								return
							end

							self.Target = target

							-- Release the caster now: the cast sequence owns only
							-- the temporary slow, and Activate waits for it.
							if self.Sequence and self.Sequence:IsPlaying() then
								self.Sequence:Stop()
							end

							-- After a hit the zombie is only a visual part of the
							-- victim: detach both constraints and weld it as a
							-- follower. CreateGrab cannot be used here — its Victim
							-- branch forces PlatformStand and drops the victim.
							if self.Align then self.Align.Enabled = false end
							if self.PositionAlign then self.PositionAlign.Enabled = false end
							zombieRoot.CFrame = target.RootPart.CFrame
							zombieRoot.AssemblyLinearVelocity = Vector3.zero
							zombieRoot.AssemblyAngularVelocity = Vector3.zero

							const weld = Instance.new("WeldConstraint")
							weld.Name = "ZombieVisualWeld"
							weld.Part0 = target.RootPart
							weld.Part1 = zombieRoot
							weld.Parent = zombieRoot
							seq.Cleaner:Set("Grab", weld)

							-- No IFrames layer here: the held victim must stay hittable.
							seq.Cleaner:Add(
								target:AddParameter("MaxWalkSpeed", Enums.CastSpeed.Slowed)
							)
							seq.Cleaner:Add(target:AddParameter("NoRotate", true))

							const holdClip = self:GetAsset("Animations/ZombieHold")
							const victimClip = self:GetAsset("Animations/ZombieVictim")
							VFXService:StartEffect(Players:GetPlayers(), "Animation", {
								Character = self.Zombie,
								Animation = holdClip,
								Speed = seq.Speed,
							})
							VFXService:StartEffect(Players:GetPlayers(), "Animation", {
								Character = target.instance,
								Animation = victimClip,
								Speed = seq.Speed,
							})
							seq.Cleaner:Add(function()
								VFXService:StopEffect(Players:GetPlayers(), "Animation", {
									Character = target.instance,
									Animation = victimClip.Animation,
								})
							end)
							const holdUUID = os.clock()
							-- Hold aura follows the zombie, which is welded to the victim.
							VFXService:StartEffect(Players:GetPlayers(), "ForgeVFXHold", {
								UUID = holdUUID,
								Template = self:GetAsset("Models/ZombieHold"),
								Origin = zombieRoot,
							})
							const clawUUID = holdUUID + 1
							VFXService:StartEffect(Players:GetPlayers(), "EmitParticle", {
								UUID = clawUUID,
								Particle = self:GetAsset("Models/ZombieClaw"),
								Origin = target.RootPart,
								UseForge = true,
							})
							seq.Cleaner:Add(function()
								VFXService:StopEffect(Players:GetPlayers(), "ForgeVFXHold", {
									UUID = holdUUID,
								})
								VFXService:StopEffect(Players:GetPlayers(), "EmitParticle", {
									UUID = clawUUID,
								})
							end)
							VFXService:StartEffect(Players:GetPlayers(), "Sound", {
								Origin = zombieRoot,
								Sound = self:GetAsset("Sounds/ZombieClaw"),
							})
						end)
					end
				end,
				40,
			},

			{
				140,
				function(seq: Sequencer.Sequencer)
					seq.Cleaner:Remove("Grab")
					const zombieRoot = self.Zombie and self.Zombie.PrimaryPart :: BasePart?
					if not zombieRoot then return end

					const dissolveUUID = os.clock()
					VFXService:StartEffect(Players:GetPlayers(), "EmitParticle", {
						UUID = dissolveUUID,
						Particle = self:GetAsset("Models/ZombieDissolve"),
						Origin = zombieRoot,
						UseForge = true,
					})
					seq.Cleaner:Add(function()
						VFXService:StopEffect(Players:GetPlayers(), "EmitParticle", {
							UUID = dissolveUUID,
						})
					end)
				end,
			},

			{ 145 },
		},
	}))

	-- Short cast sequence: it owns only the caster's temporary slow. Stopping
	-- it on a grab releases Activate and the global cast lock, while the
	-- zombie/victim sequence keeps running independently.
	self.Sequence = self.Cleaner:Add(CombatService.CreateSequence(character, {
		Frames = {
			{
				0,
				function(seq: Sequencer.Sequencer)
					seq.Cleaner:Add(character:AddParameter("MaxWalkSpeed", Enums.CastSpeed.Slowed))
				end,
			},
			{ 46 },
		},
	}))

	-- Active is already false after the early release, so the base Interrupt
	-- guard would skip us; stop both sequences ourselves on stun/ragdoll.
	self.Cleaner:Add(CombatService.Interrupted:Connect(function(Target)
		if Target ~= character then return end
		if self.Sequence and (self.Sequence:IsPlaying() or self.Sequence:IsPaused()) then
			self.Sequence:Stop()
		end
		if
			self.ZombieSequence
			and (self.ZombieSequence:IsPlaying() or self.ZombieSequence:IsPaused())
		then
			self.ZombieSequence:Stop()
		end
	end))
end

function Skill.Activate(self)
	stopSequences(self)
	
	self.ZombieSequence:Play()
	self.Sequence:Play()
	self.Sequence:Await()
end

function Skill.Interrupt(self)
	stopSequences(self)
end

return Skill
