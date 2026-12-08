--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ItemData = require(ReplicatedStorage.shared.configs.ItemData)

return function(_context, targets: { Player }, itemId: string, amount: number?)
	if #targets == 0 then return "No players selected." end
	if not ItemData[itemId] then return "Unknown item ID." end
	local count = amount or 1
	if count ~= count or count <= 0 or count > 2147483647 or count % 1 ~= 0 then
		return "Amount must be an integer between 1 and 2147483647."
	end

	local Crane = require(ReplicatedStorage.shared.packages.Crane)
	local playersService = Crane:GetService("PlayersService")
	local results = {}
	for _, player in targets do
		local component = playersService:GetPlayer(player)
		local inventory = component and component.Proxy and component:GetModule("InventoryModule")
		if not inventory then
			table.insert(results, `{player.Name}: inventory is not loaded.`)
			continue
		end

		local success, reason = inventory:AddItem(itemId, count)
		table.insert(results, if success
			then `{player.Name}: given {count} x {ItemData[itemId].DisplayName}.`
			else `{player.Name}: could not give items ({reason or "UnknownError"}).`)
	end
	return table.concat(results, "\n")
end
