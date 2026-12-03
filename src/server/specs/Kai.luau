const ReplicatedStorage = game:GetService("ReplicatedStorage")
const ServerScriptService = game:GetService("ServerScriptService")
const Crane = require(ReplicatedStorage.shared.packages.Crane)
const types = require(ServerScriptService.server.types)

const Spec = {
	Skills = {
		["Dash"] = "~/skills/Dash",
		["Punch"] = "~/skills/Punch",
		["Block"] = "~/skills/Block",
		["Run"] = "~/skills/Run",

		["SwordMode"] = "@Specs/Kai/SwordMode",
	},

	onInit = function(self: types.Spec)
		const CombatService = Crane:GetService("CombatService")
		const sword = CombatService:Equip(self.Character, self.Data.Assets.Models["Sword"])
		self.Cleaner:Add(sword)
	end,
}

return Spec
