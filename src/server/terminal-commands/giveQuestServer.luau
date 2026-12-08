const ReplicatedStorage = game:GetService("ReplicatedStorage")
const Crane = require(ReplicatedStorage.shared.packages.Crane)

return function(_context, targets: { Player }, questId: string, temporary: boolean?)
	if #targets == 0 then return "No players selected." end

	const QuestService = Crane:GetService("QuestService")
	local results = {}

	for _, player in targets do
		const given = QuestService:GiveQuest(player, questId, temporary)
		table.insert(
			results,
			`{player.Name}: {if given then "quest given" else "could not give quest"}`
		)
	end

	return table.concat(results, "\n")
end
