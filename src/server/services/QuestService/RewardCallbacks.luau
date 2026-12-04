return {
	Currency = function(player: Player, amount: any, questId: string, playerComponent: any)
		if type(amount) ~= "number" or amount <= 0 or amount % 1 ~= 0 then
			error("Currency reward must be a positive integer")
		end
		if not playerComponent or not playerComponent.Proxy then
			error("Player proxy is unavailable")
		end

		local proxy = playerComponent.Proxy
		local currentMoney = proxy().Money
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
