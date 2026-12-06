const ReplicatedStorage = game:GetService("ReplicatedStorage")

const Fusion = require(ReplicatedStorage.shared.packages.Fusion)

const Children = Fusion.Children
type UsedAs<T> = Fusion.UsedAs<T>

local function getQuestConfig(configs: any, questId: string): any
	local current = configs

	for segment in string.gmatch(questId, "[^%.]+") do
		if type(current) ~= "table" then return nil end
		current = current[segment]
	end

	return current
end

local function humanize(id: string): string
	return (id:gsub("_", " "):gsub("(%l)(%u)", "%1 %2"))
end

local function formatRewardValue(value: any): string
	if type(value) ~= "table" then return tostring(value) end

	local parts = {}
	for key, nestedValue in value do
		table.insert(parts, tostring(key) .. ": " .. formatRewardValue(nestedValue))
	end
	table.sort(parts)
	return table.concat(parts, ", ")
end

return function(
	scope: Fusion.Scope,
	props: {
		Quests: UsedAs<{ [string]: any }>,
		Configs: any,
	}
)
	const questEntries = scope:Computed(function(use)
		local entries = {}

		for questId, quest in use(props.Quests) do
			const definition = getQuestConfig(props.Configs, questId)
			local subQuestEntries = {}
			local allSubQuestsComplete = true

			if type(definition) == "table" and type(definition.SubQuests) == "table" then
				for subQuestId, subQuestDefinition in definition.SubQuests do
					local subQuestState = if type(quest.SubQuests) == "table"
						then quest.SubQuests[subQuestId]
						else nil
					local objectives = {}
					local allObjectivesComplete = true

					for objectiveId, maxProgress in subQuestDefinition.Objectives or {} do
						local progress = if type(subQuestState) == "table"
							and type(subQuestState.Objectives) == "table"
							then subQuestState.Objectives[objectiveId] or 0
							else 0
						if type(progress) ~= "number" then progress = 0 end
						progress = math.clamp(progress, 0, maxProgress)
						local objectiveCompleted = progress >= maxProgress
						if not objectiveCompleted then allObjectivesComplete = false end

						table.insert(objectives, {
							Id = objectiveId,
							Title = humanize(objectiveId),
						Progress = progress,
						Max = maxProgress,
						Completed = objectiveCompleted,
						})
					end

					table.sort(objectives, function(a, b)
						return a.Id < b.Id
					end)

					const subQuestCompleted = (type(subQuestState) == "table" and subQuestState.CompletedAt ~= nil)
						or (#objectives > 0 and allObjectivesComplete)
					if not subQuestCompleted then allSubQuestsComplete = false end

					table.insert(subQuestEntries, {
						Id = subQuestId,
						Title = subQuestDefinition.DisplayName or subQuestDefinition.Name or humanize(subQuestId),
						Completed = subQuestCompleted,
						Objectives = objectives,
					})
				end
			end

			table.sort(subQuestEntries, function(a, b)
				return a.Id < b.Id
			end)

			local rewards = {}
			for rewardId, rewardValue in (definition and definition.Rewards) or {} do
				table.insert(rewards, {
					Id = tostring(rewardId),
					Text = humanize(tostring(rewardId)) .. ": " .. formatRewardValue(rewardValue),
				})
			end

			table.sort(rewards, function(a, b)
				return a.Id < b.Id
			end)

			if #rewards == 0 then
				table.insert(rewards, {
					Id = "None",
					Text = "No rewards configured",
				})
			end

			table.insert(entries, {
				Id = questId,
				Data = quest,
				Title = if definition and (definition.DisplayName or definition.Name)
					then definition.DisplayName or definition.Name
					else humanize(questId),
				Description = if definition and type(definition.Description) == "string"
					then definition.Description
					else "",
				Completed = quest.CompletedAt ~= nil or (#subQuestEntries > 0 and allSubQuestsComplete),
				SubQuests = subQuestEntries,
				Rewards = rewards,
			})
		end

		table.sort(entries, function(a, b)
			if a.Completed ~= b.Completed then return not a.Completed end

			const aStarted = a.Data.StartedAt or 0
			const bStarted = b.Data.StartedAt or 0
			if aStarted ~= bStarted then return aStarted > bStarted end

			return a.Id < b.Id
		end)

		return entries
	end)

	const questCount = scope:Computed(function(use)
		return #use(questEntries)
	end)

	const cards = scope:ForPairs(questEntries, function(_use, cardScope, index, entry)
		const completed = entry.Completed
		const temporary = entry.Data.Temporary == true
		const statusText = if completed then "COMPLETED" else if temporary then "SESSION" else "ACTIVE"
		const statusColor = if completed
			then Color3.fromRGB(0, 230, 118)
			else if temporary then Color3.fromRGB(255, 193, 7) else Color3.fromRGB(170, 190, 200)

		const subQuestCards = cardScope:ForPairs(entry.SubQuests, function(_subQuestUse, subQuestScope, subQuestIndex, subQuest)
			const objectiveRows = subQuestScope:ForPairs(subQuest.Objectives, function(_rowUse, rowScope, objectiveIndex, objective)
				const maxProgress = math.max(objective.Max, 1)
				const progress = math.clamp(objective.Progress, 0, maxProgress)
				const ratio = progress / maxProgress
				const objectiveCompleted = objective.Completed or progress >= maxProgress

				return objective.Id,
					rowScope:New("Frame")({
						Name = "Objective",
						BackgroundTransparency = 1,
						LayoutOrder = objectiveIndex,
						Size = UDim2.new(1, 0, 0, 46),
						ZIndex = 36,

						[Children] = {
							ObjectiveName = rowScope:New("TextLabel")({
								Name = "ObjectiveName",
								BackgroundTransparency = 1,
								FontFace = Font.new("rbxasset://fonts/families/RobotoCondensed.json"),
								Position = UDim2.fromScale(0, 0),
								Size = UDim2.fromScale(0.68, 0.48),
								Text = objective.Title,
								TextColor3 = Color3.fromRGB(235, 239, 240),
								TextScaled = true,
								TextXAlignment = Enum.TextXAlignment.Left,
								ZIndex = 37,
							}),
							ProgressText = rowScope:New("TextLabel")({
								Name = "ProgressText",
								AnchorPoint = Vector2.new(1, 0),
								BackgroundTransparency = 1,
								FontFace = Font.new(
									"rbxasset://fonts/families/RobotoCondensed.json",
									Enum.FontWeight.Bold,
									Enum.FontStyle.Normal
								),
								Position = UDim2.fromScale(1, 0),
								Size = UDim2.fromScale(0.3, 0.48),
								Text = tostring(progress) .. " / " .. tostring(objective.Max),
								TextColor3 = if objectiveCompleted
									then Color3.fromRGB(0, 230, 118)
									else Color3.fromRGB(220, 225, 228),
								TextScaled = true,
								TextXAlignment = Enum.TextXAlignment.Right,
								ZIndex = 37,
							}),
							ProgressTrack = rowScope:New("Frame")({
								Name = "ProgressTrack",
								BackgroundColor3 = Color3.fromRGB(18, 27, 33),
								BorderSizePixel = 0,
								Position = UDim2.fromScale(0, 0.7),
								Size = UDim2.new(1, 0, 0, 7),
								ZIndex = 36,
								[Children] = {
									TrackCorner = rowScope:New("UICorner")({
										CornerRadius = UDim.new(1, 0),
									}),
									ProgressFill = rowScope:New("Frame")({
										Name = "ProgressFill",
										BackgroundColor3 = if objectiveCompleted
											then Color3.fromRGB(0, 230, 118)
											else Color3.fromRGB(255, 193, 7),
										BorderSizePixel = 0,
										Size = UDim2.fromScale(ratio, 1),
										ZIndex = 37,
										[Children] = {
											FillCorner = rowScope:New("UICorner")({
												CornerRadius = UDim.new(1, 0),
											}),
										},
									}),
								},
							}),
						},
					})
			end)

			const subQuestStatus = if subQuest.Completed then "COMPLETE" else "IN PROGRESS"
			const subQuestStatusColor = if subQuest.Completed
				then Color3.fromRGB(0, 230, 118)
				else Color3.fromRGB(170, 190, 200)

			return subQuest.Id,
				subQuestScope:New("Frame")({
					Name = "SubQuest",
					AutomaticSize = Enum.AutomaticSize.Y,
					BackgroundColor3 = Color3.fromRGB(29, 42, 50),
					BorderSizePixel = 0,
					LayoutOrder = subQuestIndex,
					Size = UDim2.new(1, 0, 0, 0),
					ZIndex = 35,

					[Children] = {
						SubQuestCorner = subQuestScope:New("UICorner")({
							CornerRadius = UDim.new(0, 6),
						}),
						SubQuestLayout = subQuestScope:New("UIListLayout")({
							FillDirection = Enum.FillDirection.Vertical,
							Padding = UDim.new(0, 5),
							SortOrder = Enum.SortOrder.LayoutOrder,
						}),
						SubQuestPadding = subQuestScope:New("UIPadding")({
							PaddingBottom = UDim.new(0, 8),
							PaddingLeft = UDim.new(0, 10),
							PaddingRight = UDim.new(0, 10),
							PaddingTop = UDim.new(0, 8),
						}),
						SubQuestHeader = subQuestScope:New("Frame")({
							Name = "SubQuestHeader",
							BackgroundTransparency = 1,
						LayoutOrder = 1,
						Size = UDim2.new(1, 0, 0, 24),
						ZIndex = 36,
						[Children] = {
							SubQuestName = subQuestScope:New("TextLabel")({
								Name = "SubQuestName",
								BackgroundTransparency = 1,
								FontFace = Font.new(
									"rbxasset://fonts/families/RobotoCondensed.json",
									Enum.FontWeight.Bold,
									Enum.FontStyle.Normal
								),
								Position = UDim2.fromScale(0, 0),
								Size = UDim2.new(0.68, 0, 1, 0),
								Text = subQuest.Title,
								TextColor3 = Color3.fromRGB(235, 239, 240),
								TextScaled = true,
								TextXAlignment = Enum.TextXAlignment.Left,
								ZIndex = 37,
							}),
							SubQuestStatus = subQuestScope:New("TextLabel")({
								Name = "SubQuestStatus",
								AnchorPoint = Vector2.new(1, 0),
								BackgroundTransparency = 1,
								FontFace = Font.new(
									"rbxasset://fonts/families/RobotoCondensed.json",
									Enum.FontWeight.Bold,
									Enum.FontStyle.Normal
								),
								Position = UDim2.fromScale(1, 0),
								Size = UDim2.new(0.3, 0, 1, 0),
								Text = subQuestStatus,
								TextColor3 = subQuestStatusColor,
								TextScaled = true,
								TextXAlignment = Enum.TextXAlignment.Right,
								ZIndex = 37,
							}),
						},
					}),
					Objectives = subQuestScope:New("Frame")({
						Name = "Objectives",
						AutomaticSize = Enum.AutomaticSize.Y,
						BackgroundTransparency = 1,
						LayoutOrder = 2,
						Size = UDim2.new(1, 0, 0, 0),
						ZIndex = 36,
						[Children] = {
							Rows = objectiveRows,
							ObjectiveLayout = subQuestScope:New("UIListLayout")({
								FillDirection = Enum.FillDirection.Vertical,
								Padding = UDim.new(0, 2),
								SortOrder = Enum.SortOrder.LayoutOrder,
							}),
						},
					}),
					},
				})
		end)

		const rewardRows = cardScope:ForPairs(entry.Rewards, function(_rowUse, rewardScope, rewardIndex, reward)
			return rewardIndex,
				rewardScope:New("TextLabel")({
					Name = "Reward",
					AutomaticSize = Enum.AutomaticSize.Y,
					BackgroundTransparency = 1,
					FontFace = Font.new("rbxasset://fonts/families/RobotoCondensed.json"),
					LayoutOrder = rewardIndex,
					Size = UDim2.new(1, 0, 0, 0),
					Text = reward.Text,
					TextColor3 = if reward.Id == "None"
						then Color3.fromRGB(180, 195, 203)
						else Color3.fromRGB(0, 230, 118),
					TextSize = 16,
					TextWrapped = true,
					TextXAlignment = Enum.TextXAlignment.Left,
					ZIndex = 35,
				})
		end)

		return index,
			cardScope:New("Frame")({
				Name = "QuestCard",
				AutomaticSize = Enum.AutomaticSize.Y,
				BackgroundColor3 = Color3.fromRGB(35, 48, 57),
				BorderSizePixel = 0,
				LayoutOrder = index,
				Size = UDim2.new(1, -8, 0, 0),
				ZIndex = 33,

				[Children] = {
					CardCorner = cardScope:New("UICorner")({
						CornerRadius = UDim.new(0, 8),
					}),

					CardStroke = cardScope:New("UIStroke")({
						Color = if completed
							then Color3.fromRGB(0, 180, 100)
							else Color3.fromRGB(74, 95, 106),
						Thickness = 1,
					}),

					CardLayout = cardScope:New("UIListLayout")({
						FillDirection = Enum.FillDirection.Vertical,
						Padding = UDim.new(0, 7),
						SortOrder = Enum.SortOrder.LayoutOrder,
					}),

					CardPadding = cardScope:New("UIPadding")({
						PaddingBottom = UDim.new(0, 12),
						PaddingLeft = UDim.new(0, 14),
						PaddingRight = UDim.new(0, 14),
						PaddingTop = UDim.new(0, 12),
					}),

					Header = cardScope:New("Frame")({
						Name = "Header",
						BackgroundTransparency = 1,
						LayoutOrder = 1,
						Size = UDim2.new(1, 0, 0, 34),
						ZIndex = 34,

						[Children] = {
							QuestName = cardScope:New("TextLabel")({
								Name = "QuestName",
								BackgroundTransparency = 1,
								FontFace = Font.new(
									"rbxasset://fonts/families/RobotoCondensed.json",
									Enum.FontWeight.Bold,
									Enum.FontStyle.Normal
								),
								Position = UDim2.fromScale(0, 0),
								Size = UDim2.new(1, -118, 1, 0),
								Text = entry.Title,
								TextColor3 = Color3.fromRGB(245, 247, 248),
								TextScaled = true,
								TextXAlignment = Enum.TextXAlignment.Left,
								ZIndex = 35,

								[Children] = {
									QuestNameTextSize = cardScope:New("UITextSizeConstraint")({
										MaxTextSize = 25,
										MinTextSize = 13,
									}),
								},
							}),

							QuestStatus = cardScope:New("TextLabel")({
								Name = "QuestStatus",
								AnchorPoint = Vector2.new(1, 0),
								BackgroundTransparency = 1,
								FontFace = Font.new(
									"rbxasset://fonts/families/RobotoCondensed.json",
									Enum.FontWeight.Bold,
									Enum.FontStyle.Normal
								),
								Position = UDim2.fromScale(1, 0),
								Size = UDim2.new(0, 112, 1, 0),
								Text = statusText,
								TextColor3 = statusColor,
								TextScaled = true,
								TextXAlignment = Enum.TextXAlignment.Right,
								ZIndex = 35,

								[Children] = {
									QuestStatusTextSize = cardScope:New("UITextSizeConstraint")({
										MaxTextSize = 16,
										MinTextSize = 10,
									}),
								},
							}),
						},
					}),

					Description = cardScope:New("TextLabel")({
						Name = "Description",
						AutomaticSize = Enum.AutomaticSize.Y,
						BackgroundTransparency = 1,
						FontFace = Font.new("rbxasset://fonts/families/RobotoCondensed.json"),
						LayoutOrder = 2,
						Size = UDim2.new(1, 0, 0, 0),
						Text = entry.Description,
						TextColor3 = Color3.fromRGB(185, 198, 204),
						TextSize = 16,
						TextWrapped = true,
						TextXAlignment = Enum.TextXAlignment.Left,
						Visible = entry.Description ~= "",
						ZIndex = 34,
					}),

					SubQuestsTitle = cardScope:New("TextLabel")({
						Name = "SubQuestsTitle",
						BackgroundTransparency = 1,
						FontFace = Font.new(
							"rbxasset://fonts/families/RobotoCondensed.json",
							Enum.FontWeight.Bold,
							Enum.FontStyle.Normal
						),
						LayoutOrder = 3,
						Size = UDim2.new(1, 0, 0, 20),
						Text = "SUBQUESTS",
						TextColor3 = Color3.fromRGB(135, 158, 169),
						TextSize = 14,
						TextXAlignment = Enum.TextXAlignment.Left,
						ZIndex = 34,
					}),

					SubQuests = cardScope:New("Frame")({
						Name = "SubQuests",
						AutomaticSize = Enum.AutomaticSize.Y,
						BackgroundTransparency = 1,
						LayoutOrder = 4,
						Size = UDim2.new(1, 0, 0, 0),
						ZIndex = 34,

						[Children] = {
							Rows = subQuestCards,
							SubQuestListLayout = cardScope:New("UIListLayout")({
								FillDirection = Enum.FillDirection.Vertical,
								Padding = UDim.new(0, 6),
								SortOrder = Enum.SortOrder.LayoutOrder,
							}),
						},
					}),

					RewardsTitle = cardScope:New("TextLabel")({
						Name = "RewardsTitle",
						BackgroundTransparency = 1,
						FontFace = Font.new(
							"rbxasset://fonts/families/RobotoCondensed.json",
							Enum.FontWeight.Bold,
							Enum.FontStyle.Normal
						),
						LayoutOrder = 5,
						Size = UDim2.new(1, 0, 0, 20),
						Text = "REWARDS",
						TextColor3 = Color3.fromRGB(135, 158, 169),
						TextSize = 14,
						TextXAlignment = Enum.TextXAlignment.Left,
						ZIndex = 34,
					}),

					Rewards = cardScope:New("Frame")({
						Name = "Rewards",
						AutomaticSize = Enum.AutomaticSize.Y,
						BackgroundTransparency = 1,
						LayoutOrder = 6,
						Size = UDim2.new(1, 0, 0, 0),
						ZIndex = 34,

						[Children] = {
							Rows = rewardRows,
							RewardLayout = cardScope:New("UIListLayout")({
								FillDirection = Enum.FillDirection.Vertical,
								Padding = UDim.new(0, 2),
								SortOrder = Enum.SortOrder.LayoutOrder,
							}),
						},
					}),
				},
			})
	end)

	const empty = scope:Computed(function(use)
		return #use(questEntries) == 0
	end)

	return scope:New("Frame")({
		Name = "QuestsPage",
		BackgroundColor3 = Color3.fromRGB(7, 11, 14),
		BackgroundTransparency = 0.32,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 30,

		[Children] = {
			QuestWindow = scope:New("Frame")({
				Name = "QuestWindow",
				AnchorPoint = Vector2.new(0.5, 0.5),
				BackgroundColor3 = Color3.fromRGB(27, 42, 53),
				BorderSizePixel = 0,
				Position = UDim2.fromScale(0.5, 0.5),
				Size = UDim2.fromScale(0.84, 0.82),
				ZIndex = 31,

				[Children] = {
					WindowSizeConstraint = scope:New("UISizeConstraint")({
						MinSize = Vector2.new(300, 340),
						MaxSize = Vector2.new(1050, 850),
					}),

					WindowCorner = scope:New("UICorner")({
						CornerRadius = UDim.new(0, 10),
					}),

					WindowStroke = scope:New("UIStroke")({
						Color = Color3.fromRGB(0, 230, 118),
						Thickness = 2,
					}),

					Title = scope:New("TextLabel")({
						Name = "Title",
						BackgroundTransparency = 1,
						FontFace = Font.new(
							"rbxasset://fonts/families/RobotoCondensed.json",
							Enum.FontWeight.Bold,
							Enum.FontStyle.Normal
						),
						Position = UDim2.new(0, 22, 0, 15),
						Size = UDim2.new(0.88, 0, 0, 42),
						Text = "QUESTS",
						TextColor3 = Color3.fromRGB(0, 230, 118),
						TextScaled = true,
						TextXAlignment = Enum.TextXAlignment.Left,
						ZIndex = 32,

						[Children] = {
							TitleTextSize = scope:New("UITextSizeConstraint")({
								MaxTextSize = 34,
								MinTextSize = 18,
							}),
						},
					}),

					Subtitle = scope:New("TextLabel")({
						Name = "Subtitle",
						BackgroundTransparency = 1,
						FontFace = Font.new("rbxasset://fonts/families/RobotoCondensed.json"),
						Position = UDim2.new(0, 24, 0, 57),
						Size = UDim2.new(0.9, 0, 0, 24),
						Text = scope:Computed(function(use)
							local count = use(questCount)
							local suffix = if count == 1 then " quest" else " quests"
							return tostring(count) .. suffix .. " • Press P to close"
						end),
						TextColor3 = Color3.fromRGB(180, 195, 203),
						TextScaled = true,
						TextXAlignment = Enum.TextXAlignment.Left,
						ZIndex = 32,

						[Children] = {
							SubtitleTextSize = scope:New("UITextSizeConstraint")({
								MaxTextSize = 17,
								MinTextSize = 11,
							}),
						},
					}),


					QuestList = scope:New("ScrollingFrame")({
						Name = "QuestList",
						AutomaticCanvasSize = Enum.AutomaticSize.Y,
						BackgroundTransparency = 1,
						BorderSizePixel = 0,
						CanvasSize = UDim2.new(0, 0, 0, 0),
						Position = UDim2.new(0, 18, 0, 98),
						ScrollBarImageColor3 = Color3.fromRGB(0, 230, 118),
						ScrollBarThickness = 7,
						ScrollingDirection = Enum.ScrollingDirection.Y,
						Size = UDim2.new(1, -36, 1, -116),
						Visible = scope:Computed(function(use)
							return not use(empty)
						end),
						ZIndex = 32,

						[Children] = {
							Cards = cards,

							ListLayout = scope:New("UIListLayout")({
								FillDirection = Enum.FillDirection.Vertical,
								Padding = UDim.new(0, 11),
								SortOrder = Enum.SortOrder.LayoutOrder,
							}),

							ListPadding = scope:New("UIPadding")({
								PaddingBottom = UDim.new(0, 8),
								PaddingLeft = UDim.new(0, 4),
								PaddingRight = UDim.new(0, 8),
								PaddingTop = UDim.new(0, 4),
							}),
						},
					}),

					EmptyState = scope:New("TextLabel")({
						Name = "EmptyState",
						AnchorPoint = Vector2.new(0.5, 0.5),
						BackgroundTransparency = 1,
						FontFace = Font.new("rbxasset://fonts/families/RobotoCondensed.json"),
						Position = UDim2.fromScale(0.5, 0.59),
						Size = UDim2.new(0.84, 0, 0, 60),
						Text = "No quests yet. Talk to an NPC to get started.",
						TextColor3 = Color3.fromRGB(180, 195, 203),
						TextScaled = true,
						TextWrapped = true,
						Visible = empty,
						ZIndex = 33,

						[Children] = {
							EmptyTextSize = scope:New("UITextSizeConstraint")({
								MaxTextSize = 22,
								MinTextSize = 13,
							}),
						},
					}),
				},
			}),
		},
	})
end