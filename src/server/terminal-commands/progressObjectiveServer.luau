const ReplicatedStorage = game:GetService("ReplicatedStorage")
const Crane = require(ReplicatedStorage.shared.packages.Crane)

return function(_context, targets: { Player }, objectiveId: string, amount: number?)
	if #targets == 0 then return "No players selected." end

	const increment = if amount == nil then 1 else amount
	if increment <= 0 or increment % 1 ~= 0 then
		return "Amount must be a positive integer."
	end

	const QuestService = Crane:GetService("QuestService")
	local results = {}

	for _, player in targets do
		const changed, completedQuestIds = QuestService:Progress(player, objectiveId, increment)

		if changed == 0 then
			table.insert(results, `{player.Name}: no active objective matched "{objectiveId}"`)
			continue
		end

		local result = `{player.Name}: added {increment} to {changed} objective(s) "{objectiveId}"`
		if #completedQuestIds > 0 then
			result = result .. `; completed: {table.concat(completedQuestIds, ", ")}`
		end
		table.insert(results, result)
	end

	return table.concat(results, "\n")
end