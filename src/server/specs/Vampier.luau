const ReplicatedStorage = game:GetService("ReplicatedStorage")
const ServerScriptService = game:GetService("ServerScriptService")
const Crane = require(ReplicatedStorage.shared.packages.Crane)
const types = require(ServerScriptService.server.types)

const CONVERSION_TICK = 1
const MAX_HEAL_PER_TICK = 5

const Spec = {
	Skills = {
		["BloodSuck"] = "@Specs/Vampier/BloodSuck",
		["LaserEyes"] = "@Specs/Vampier/LaserEyes",
		["FreezeCounter"] = "@Specs/Vampier/FreezeCounter",
		["ZombieGrab"] = "@Specs/Vampier/ZombieGrab",
	},

	onInit = function(self: types.Spec)
		const character = self.Character
		const humanoid = character.Humanoid
		const CombatService = Crane:GetService("CombatService")

		self.Cleaner:Every(CONVERSION_TICK, function()
			if humanoid.Health <= 0 or humanoid.Health >= humanoid.MaxHealth then return end
			-- A queued heal does not change Health now; spending here would burn
			-- charge for healing that may never be applied.
			if character:GetParameter("DamageHold") == true then return end

			const blood = CombatService:GetCharge(character, "BloodCharge")
			if blood <= 0 then return end

			-- 1 point of missing HP costs 1 Blood, regardless of MaxHealth.
			const amount = math.min(MAX_HEAL_PER_TICK, blood, humanoid.MaxHealth - humanoid.Health)
			if amount <= 0 then return end

			const before = humanoid.Health
			CombatService:Heal({
				Healer = character,
				Target = character,
				Amount = amount,
			})

			-- Charge is paid for HP actually restored: heal multipliers, the
			-- MaxHealth clamp and NoDeath alter the requested amount.
			const healed = (humanoid.Health - before) * 2
			if healed <= 0 then return end

			CombatService:ConsumeCharge(character, "BloodCharge", math.min(healed, blood))
		end)
	end,
}

return Spec
