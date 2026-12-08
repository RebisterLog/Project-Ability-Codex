const ServerScriptService = game:GetService("ServerScriptService")
const types = require(ServerScriptService.server.types)

return {
	Currency = function(
		player: Player,
		amount: any,
		questId: string,
		playerComponent: types.PlayerComponent
	)
		if type(amount) ~= "number" or amount <= 0 or amount % 1 ~= 0 then
			error("Currency reward must be a positive integer")
		end
		if not playerComponent or not playerComponent.Proxy then
			error("Player proxy is unavailable")
		end

		const proxy = playerComponent.Proxy
		const currentMoney = proxy().Money
		if type(currentMoney) ~= "number" or currentMoney < 0 or currentMoney % 1 ~= 0 then
			error("Player currency is invalid")
		end

		proxy:Patch({
			{
				Name = "ChangeValue",
				Path = { "Money" },
				Args = { currentMoney + amount },
			},
		})
	end,

	-- Example handler showing how a custom reward type is registered.
	Test = function(player: Player, amount: any, questId: string)
		print(
			"[QuestReward] Test reward "
				.. tostring(amount)
				.. " for "
				.. player.Name
				.. " from "
				.. questId
		)
	end,
}
