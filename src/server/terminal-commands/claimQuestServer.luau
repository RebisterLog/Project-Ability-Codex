local ReplicatedStorage = game:GetService("ReplicatedStorage")
const Crane = require(ReplicatedStorage.shared.packages.Crane)

return function(_context, targets: { Player }, questId: string)
	if #targets == 0 then return "No players selected." end

	const QuestService = Crane:GetService("QuestService")
	local results = {}

	for _, player in targets do
		const claimed = QuestService:ClaimQuest(player, questId)
		table.insert(
			results,
			`{player.Name}: {if claimed
				then "quest claimed"
				else "could not claim quest (unfinished, already claimed, or reward failed)"}`
		)
	end

	return table.concat(results, "\n")
end
