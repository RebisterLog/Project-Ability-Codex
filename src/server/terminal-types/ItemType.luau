--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ItemData = require(ReplicatedStorage.shared.configs.ItemData)
local itemIds = {}

for itemId in ItemData do
	table.insert(itemIds, itemId)
end
table.sort(itemIds)

return function(registry)
	registry:RegisterType("item", registry.Cmdr.Util.MakeEnumType("Item", itemIds))
end
