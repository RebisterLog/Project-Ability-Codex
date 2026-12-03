local ReplicatedStorage = game:GetService("ReplicatedStorage")

local QuestIds = {}

for name in require(ReplicatedStorage.shared.configs.Quests) do
	table.insert(QuestIds, name)
end

return function(registry)
	registry:RegisterType("quest", registry.Cmdr.Util.MakeEnumType("Quest", QuestIds))
end
