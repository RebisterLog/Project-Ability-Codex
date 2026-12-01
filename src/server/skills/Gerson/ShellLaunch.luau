const Debris = game:GetService("Debris")
const Players = game:GetService("Players")
const ReplicatedStorage = game:GetService("ReplicatedStorage")
const RunService = game:GetService("RunService")
const ServerScriptService = game:GetService("ServerScriptService")
const Crane = require(ReplicatedStorage.shared.packages.Crane)
const Enums = require(ServerScriptService.server.Enums)
const types = require(ServerScriptService.server.types)

const Skill: types.SkillData = {
	DisplayName = "Shell Launch",
	BaseSpec = "Gerson",
	Cooldown = 2.5,

	SkillCharacters = {
		"ComboExtender",
		"Hit",
		"Ragdoll",
		"Projectile",
		"IgnoreBlock",
		"Interruptable",
	},

	AttackInfo = {
		--Priority = Enums.IFrames.Ragdoll,
		Damage = 10,

		Block = {
			Blockable = false,
			PerfectBlockable = false,
			BlockBreak = false,
			BlockCancel = true,
			BlockIgnore = false,
		},

		Stun = {
			Priority = Enums.Stun.Medium,
			Duration = 0.7,
		},

		Ragdoll = {
			Duration = 0.75,
		},

		Knockback = {
			Direction = { Mode = "AwayFromAttacker" },
			Push = 40,
			Lift = 30,
			Hold = 0.1,
		},

		Angular = {
			Velocity = Vector3.new(-25, 0, 0),
			Duration = 0.2,
		},

		HitEffects = { {
			Particle = "Default",
			Sound = "Default",
		} },
	},
}

const FindNearestCharacter = function(
	point: Vector3,
	exclude: { types.Character }
): (types.Character?, number?)
	const characters = Crane:GetAllComponents("Character")

	local nearestCharacter, nearestDistance = nil, math.huge

	for i, character in characters do
		if table.find(exclude, character) then continue end

		const distance = (character.RootPart.Position - point).Magnitude
		if distance < nearestDistance then
			nearestCharacter = character
			nearestDistance = distance
		end
	end

	return nearestCharacter, nearestDistance
end

function Skill.onInit(self)
	const character = self.Character :: types.Character
	const RootPart = character.RootPart
	const Humanoid = character.Humanoid
	const VFXService = Crane:GetService("VFXService")
	const CombatService = Crane:GetService("CombatService")

	local shellLaunchAnim = self:GetAsset("Animations/ShellLaunch")
	local shellModel = self:GetAsset("Models/Shell")
	local shellBounceSound = self:GetAsset("Sounds/ShellBounce")
	local shellSlideSound = self:GetAsset("Sounds/ShellSlide")
	const AttackInfo = self.Data.AttackInfo

	self.AlreadyHit = {}
	self.Shell = nil

	self.ShellSequence = self.Cleaner:Add(CombatService.CreateSequence(character, {
		Frames = {
			{
				0,
				function(seq)
					const shell = seq.Cleaner:Clone(shellModel) :: Model
					self.Shell = shell

					const velocity = seq.Cleaner:Construct(Instance, "BodyVelocity") :: BodyVelocity
					velocity.MaxForce = Vector3.new(10_000, 0, 10_000)
					velocity.Velocity = RootPart.CFrame.LookVector * 100 * seq.Speed
					velocity.P = math.huge
					velocity.Parent = shell.PrimaryPart

					const attachment = seq.Cleaner:Construct(Instance, "Attachment") :: Attachment
					attachment.Parent = shell.PrimaryPart

					const gyro = seq.Cleaner:Construct(Instance, "BodyGyro")
					gyro.Parent = shell.PrimaryPart

					const params = RaycastParams.new()
					params.RespectCanCollide = true
					params.FilterType = Enum.RaycastFilterType.Exclude
					params:AddToFilter(shell)

					seq.Cleaner:Add(RunService.Heartbeat:Connect(function(touch)
						const result = workspace:Raycast(
							shell.PrimaryPart.Position,
							velocity.Velocity.Unit * 5,
							params
						)
						if
							result
							and result.Instance
							and result.Instance.CollisionGroup ~= "Default"
						then
							return
						end

						if result and result.Normal then
							const norm = result.Normal
							const reflect = (
								velocity.Velocity - (2 * velocity.Velocity:Dot(norm) * norm)
							)

							const nearest, dist =
								FindNearestCharacter(attachment.WorldPosition, { character })

							VFXService:StartEffect(Players:GetPlayers(), "Sound", {
								Origin = shell.PrimaryPart,
								Sound = shellBounceSound,
								Speed = seq.Speed,
							})

							if nearest and dist < 100 then
								const aimVector = (
									nearest.RootPart.Position - attachment.WorldPosition
								).Unit

								-- If Target is in 60 angles from reflect angle
								if reflect.Unit:Angle(aimVector) < math.rad(60) then
									velocity.Velocity = aimVector
										* reflect.Magnitude
										* Vector3.new(1, 0, 1)
								else
									velocity.Velocity = reflect * Vector3.new(1, 0, 1)
								end
							else
								velocity.Velocity = reflect * Vector3.new(1, 0, 1)
							end

							table.clear(self.AlreadyHit)
						end
					end))

					const slideSound = shellSlideSound.Sound:Clone() :: Sound
					slideSound.Parent = shell.PrimaryPart
					slideSound.Looped = true
					-- shortcut: PlaybackSpeed is capped at 0.5..2 by Roblox.
					slideSound.PlaybackSpeed = math.clamp(seq.Speed, 0.5, 2)
					slideSound:Play()

					seq.Cleaner:Add(slideSound)

					shell:PivotTo(RootPart.CFrame * CFrame.new(0, 0, -3))
					shell.Parent = workspace

					Crane.Utils.ChangeNetworkOwner(shell, nil)
				end,
			},

			{
				6,
				function()
					const targets = CombatService:Hitbox({
						Skill = self,
						Caster = character,
						Info = {
							Size = 3,
							Origin = self.Shell.PrimaryPart.CFrame,
							--Debug = true,
						},
					})

					for _, target in targets do
						if table.find(self.AlreadyHit, target) then return end

						table.insert(self.AlreadyHit, target)

						CombatService:Attack({
							Attacker = character,
							Victim = target,
							Info = AttackInfo,
						})
					end
				end,
				120,
				Interval = 3,
			},

			{ 121 },
		},
	}))

	self.Sequence = self.Cleaner:Add(CombatService.CreateSequence(character, {
		Frames = {
			{
				0,
				function(seq)
					seq.Cleaner:Add(character:AddParameter("MaxWalkSpeed", 12))

					table.clear(self.AlreadyHit)

					VFXService:StartEffect(Players:GetPlayers(), "Animation", {
						Character = character.instance,
						Animation = shellLaunchAnim,
						Speed = seq.Speed,
					})

					VFXService:StartEffect(Players:GetPlayers(), "EquipShell", {
						Character = character.instance,
						Shell = shellModel,
					})
				end,
			},

			{
				30,
				function()
					self.ShellSequence:Play()
				end,
			},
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
	if self.Sequence then self.Sequence:Stop() end
	if self.ShellSequence then self.ShellSequence:Stop() end
end

return Skill
