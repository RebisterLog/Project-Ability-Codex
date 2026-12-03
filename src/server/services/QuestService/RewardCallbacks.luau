local function isPositiveInteger(value: any): boolean
	return type(value) == "number"
		and value == value
		and value > 0
		and value < math.huge
		and value % 1 == 0
end

return {
	Currency = function(player: Player, amount: any, questId: string, playerComponent: any)
		if not isPositiveInteger(amount) then
			error("Currency reward must be a positive integer")
		end
		if not playerComponent or not playerComponent.Proxy then
			error("Player proxy is unavailable")
		end

		local proxy = playerComponent.Proxy
		local currentMoney = proxy().Money
		if not isPositiveInteger(currentMoney) and currentMoney ~= 0 then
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
		print("[QuestReward] Test reward " .. tostring(amount) .. " for " .. player.Name .. " from " .. questId)
	end,
}