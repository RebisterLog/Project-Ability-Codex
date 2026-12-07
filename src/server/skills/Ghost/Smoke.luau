--!native
--!optimize 2

--[[
	Smoke (Ghost, unique)
	Lock movement and rotation during startup. At frame45 a detached fog
	sequence starts and owns 30 hitbox ticks (every 2 frames, absolute 45-103)
	against a large area fixed at the cast-start position. Its first tick
	releases movement and starts the sound, dust and the 8-second GhostForm
	timer. The main cast ends at frame46 so the skill's Active guard clears
	promptly; the fog and form are owned by self.Cleaner and not awaited.

	ASSETS
	- Animations/Smoke
	- Sounds/Smoke
	- Models/GhostDust
]]

const Players = game:GetService("Players")
const ReplicatedStorage = game:GetService("ReplicatedStorage")
const ServerScriptService = game:GetService("ServerScriptService")
const Crane = require(ReplicatedStorage.shared.packages.Crane)
const Enums = require(ServerScriptService.server.Enums)
const types = require(ServerScriptService.server.types)

const Skill: types.SkillData = {
	DisplayName = "Smoke",
	Cooldown = 10,

	SkillCharacters = { "Hit", "Blockable" },

	AttackInfo = {
		Hitbox = {
			Size = Vector3.new(20, 10, 20),
		},

		Damage = 0.2,

		Block = {
			Blockable = true,
			PerfectBlockable = false,
			BlockBreak = false,
			BlockCancel = false,
			BlockIgnore = false,
		},

		Stun = {
			Priority = Enums.Stun.Medium,
			Duration = 0.7,
		},
	},
}

function Skill:onInit()
	const character = self.Character
	const RootPart = character.RootPart
	const CombatService = Crane:GetService("CombatService")
	const VFXService = Crane:GetService("VFXService")

	const AttackInfo = self.Data.AttackInfo
	const smokeAnim = self:GetAsset("Animations/Smoke")
	const smokeSound = self:TryGetAsset("Sounds/Smoke")
	const dustVFX = self:GetAsset("Models/GhostDust")

	local function stopFog()
		if self.FogStopped then return end

		self.FogStopped = true
		VFXService:StopEffect(Players:GetPlayers(), "EmitParticle", { UUID = self.FogUUID })
	end

	self.Sequence = self.Cleaner:Add(CombatService.CreateSequence(character, {
		Frames = {
			{
				0,
				function(seq)
					seq.Cleaner:Set("WalkSpeed", character:AddParameter("MaxWalkSpeed", 0))
					seq.Cleaner:Set("JumpPower", character:AddParameter("MaxJumpPower", 0))
					seq.Cleaner:Set("NoRotate", character:AddParameter("NoRotate", true))

					self.CastOrigin = RootPart.CFrame

					VFXService:StartEffect(Players:GetPlayers(), "Animation", {
						Character = character.instance,
						Animation = smokeAnim,
						Speed = seq.Speed,
					})
					seq.Cleaner:Add(function()
						VFXService:StopEffect(Players:GetPlayers(), "Animation", {
							Character = character.instance,
							Animation = smokeAnim.Animation,
						})
					end)
				end,
			},

			{
				45,
				function()
					-- Detached so the 30-tick fog does not hold the skill's Active guard.
					const field = self.Cleaner:Set(
						"SmokeField",
						CombatService.CreateSequence(character, {
							Frames = {
								{
									0,
									function(seq, frame)
										const targets = CombatService:Hitbox({
											Skill = self,
											Caster = character,
											Info = {
												Size = AttackInfo.Hitbox.Size,
												Origin = self.CastOrigin,
											},
										}) :: { types.Character }

										for _, target in targets do
											CombatService:Attack({
												Skill = self,
												Attacker = character,
												Victim = target,
												Info = AttackInfo,
											})
										end

										if frame == 0 then
											self.Sequence.Cleaner:Remove("WalkSpeed")
											self.Sequence.Cleaner:Remove("JumpPower")
											self.Sequence.Cleaner:Remove("NoRotate")

											self.FogStopped = false
											seq.Cleaner:Add(stopFog)

											if smokeSound then
												VFXService:StartEffect(Players:GetPlayers(), "Sound", {
													Origin = RootPart,
													Sound = smokeSound,
												})
												seq.Cleaner:Add(function()
													VFXService:StopEffect(Players:GetPlayers(), "Sound", {
														Origin = RootPart,
														Sound = smokeSound,
													})
												end)
											end

											self.FogUUID = os.clock()
											VFXService:StartEffect(Players:GetPlayers(), "EmitParticle", {
												UUID = self.FogUUID,
												Particle = dustVFX,
												Origin = self.CastOrigin,
												Offset = CFrame.identity,
											})

											-- The 8-second form outlives the cast; detached and owned by self.Cleaner.
											const formTimer = self.Cleaner:Set(
												"GhostFormTimer",
												CombatService.CreateSequence(character, {
													Frames = {
														{
															0,
															function(timer)
																VFXService:StartEffect(
																	Players:GetPlayers(),
																	"GhostForm",
																	{
																		Character = character.instance,
																	}
																)
																timer.Cleaner:Add(function()
																	VFXService:StopEffect(
																		Players:GetPlayers(),
																		"GhostForm",
																		{
																			Character = character.instance,
																		}
																	)
																end)
															end,
														},

														{ 480 },
													},
												}),
												"Destroy"
											)
											formTimer:Play()
										end

										if frame == 58 then stopFog() end
									end,
									58,
									Interval = 2,
								},
							},
						}),
						"Destroy"
					)
					field:Play()
				end,
			},

			{ 46 },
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
