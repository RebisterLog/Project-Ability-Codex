const ServerScriptService = game:GetService("ServerScriptService")
const types = require(ServerScriptService.server.types)

const Spec = {
	Skills = {
		["GhostPunch"] = "@Specs/Ghost/GhostPunch",
		["Barrage"] = "@Specs/Ghost/Barrage",
		["Smoke"] = "@Specs/Ghost/Smoke",
		["Run"] = "~/skills/Run",
	},

	onInit = function(self: types.Spec) end,
}

return Spec
