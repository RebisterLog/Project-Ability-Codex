const Players = game:GetService("Players")
const ReplicatedStorage = game:GetService("ReplicatedStorage")
const ServerScriptService = game:GetService("ServerScriptService")
const Crane = require(ReplicatedStorage.shared.packages.Crane)
const Lapis = require(ReplicatedStorage.shared.packages.Lapis)
const PlayerDynamicData = require(ReplicatedStorage.shared.schemas.PlayerDynamicData)
const PlayerSaveData = require(ReplicatedStorage.shared.schemas.PlayerSaveData)
const types = require(ServerScriptService.server.types)

const PlayersService = Crane:CreateService({
	Name = "PlayersService",
	LoadOrder = 200,
})

local function removeTemporaryQuests(data: any)
	if type(data) ~= "table" or type(data.Quests) ~= "table" then return end

	for questId, quest in data.Quests do
		if type(quest) == "table" and quest.Temporary == true then data.Quests[questId] = nil end
	end
end

local function makeSaveData(sourceData: any): any
	local data = Crane.Utils.DeepClone(sourceData)

	for key in PlayerDynamicData do
		data[key] = nil
	end

	removeTemporaryQuests(data)

	return data
end

function PlayersService.onInit(self: typeof(PlayersService))
	self.Players = {}
	self.Documents = {}
	self.Collection = Lapis.createCollection("PlayerData", {
		defaultData = PlayerSaveData,
	})
end

function PlayersService.onStart(self: typeof(PlayersService))
	Players.PlayerAdded:Connect(function(player)
		const playerComponent = Crane:AddComponent(player, "Player")
		self.Players[player] = playerComponent

		self.Collection
			:load(`Player{player.UserId}`, { player.UserId })
			:andThen(function(document)
				if player.Parent == nil then
					document:close():catch(warn)
					return
				end

				self.Documents[player] = document

				local savedData = Crane.Utils.DeepClone(document:read())
				removeTemporaryQuests(savedData)
				playerComponent:LoadDocumentData(savedData)

				document:beforeSave(function()
					if self.Players[player] ~= playerComponent or not playerComponent.Proxy then
						return
					end
					document:write(makeSaveData(playerComponent.Proxy()))
				end)
			end)
			:catch(function(message)
				warn(`Player {player.Name}'s data failed to load: {message}`)
				player:Kick("Data failed to load.")
			end)
	end)

	Players.PlayerRemoving:Connect(function(player: Player, reason: Enum.PlayerExitReason)
		const component: types.PlayerComponent? = self.Players[player]
		self.Players[player] = nil

		const document = self.Documents[player]
		self.Documents[player] = nil

		if not component then
			if document then document:close():catch(warn) end
			return
		end

		const data = if component.Proxy then makeSaveData(component.Proxy()) else nil
		Crane:RemoveComponent(player, "Player")

		if not document then return end
		if data then document:write(data) end
		document:close():catch(warn)
	end)

	for i, player in Players:GetPlayers() do
		if self.Players[player] then continue end

		const playerComponent = Crane:AddComponent(player, "Player")
		self.Players[player] = playerComponent

		self.Collection
			:load(`Player{player.UserId}`, { player.UserId })
			:andThen(function(document)
				if player.Parent == nil then
					document:close():catch(warn)
					return
				end

				self.Documents[player] = document

				local savedData = Crane.Utils.DeepClone(document:read())
				removeTemporaryQuests(savedData)
				playerComponent:LoadDocumentData(savedData)

				document:beforeSave(function()
					if self.Players[player] ~= playerComponent or not playerComponent.Proxy then
						return
					end
					document:write(makeSaveData(playerComponent.Proxy()))
				end)
			end)
			:catch(function(message)
				warn(`Player {player.Name}'s data failed to load: {message}`)
				player:Kick("Data failed to load.")
			end)
	end

	Crane:GetPacket("RequestProxy").listen(function(data: nil, player: Player)
		const component = self.Players[player]
		if not component then return end

		if not component.Proxy then return end

		Crane:GetPacket("RequestProxy").sendTo({
			component.Proxy(),
			Crane:GetService("GameDataService").Proxy(),
		}, player)
	end)
end

function PlayersService:GetPlayer(player: Player)
	return self.Players[player]
end

return PlayersService
