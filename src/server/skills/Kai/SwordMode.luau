const Players = game:GetService("Players")
const ReplicatedStorage = game:GetService("ReplicatedStorage")
const ServerScriptService = game:GetService("ServerScriptService")
const Crane = require(ReplicatedStorage.shared.packages.Crane)
const Enums = require(ServerScriptService.server.Enums)
const Sequencer = require(ReplicatedStorage.shared.packages.Sequencer)
const types = require(ServerScriptService.server.types)

const Skill: types.SkillData = {
	DisplayName = "Sword mode",
	Cooldown = 30,
	Toggle = true,

	SkillCharacters = {},
}

const MOVEMENT_ANIMATIONS = {
	"Idle",
	"Run",
	"Walk",
	"Jump",
	"FreeFall",
}

function Skill.onInit(self)
	const CombatService = Crane:GetService("CombatService")
	const character = self.Character

	self.SwordMode = false

	self.Character:SetEnableSkills("SwordMode", self.SwordMode)
	self.Character:SetEnableSkills("HandsMode", not self.SwordMode)

	self.Sequence = CombatService.CreateSequence(self.Character, {
		Frames = {
			{
				0,
				function(seq)
					seq.Cleaner:Add(character:AddParameter("Armor", true))
					seq.Cleaner:Add(character:AddParameter("MaxWalkSpeed", Enums.CastSpeed.None))
					seq.Cleaner:Add(character:AddParameter("MaxJumpPower", Enums.CastSpeed.None))
					seq.Cleaner:Add(character:AddParameter("NoRotate", true))

					self.SwordMode = not self.SwordMode
					self.Character:SetEnableSkills("SwordMode", self.SwordMode)
					self.Character:SetEnableSkills("HandsMode", not self.SwordMode)

					--TODO: play animation, sound and VFX
					const animPrefix = self.SwordMode == true and "Sword" or "Hands"

					for i, name in MOVEMENT_ANIMATIONS do
						self.Character.instance:SetAttribute(
							name,
							self:TryGetAsset(`Animations/{animPrefix}{name}`)
						)
					end
				end,
			},

			{ 180 },
		},
	})
end

function Skill.Activate(self: types.Skill)
	if self.Sequence then
		self.Sequence:Play()
		self.Sequence:Await()
	end
end

return Skill
