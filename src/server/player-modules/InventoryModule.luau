--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local HttpService = game:GetService("HttpService")
local ItemData = require(ReplicatedStorage.shared.configs.ItemData)
local PlayerSaveData = require(ReplicatedStorage.shared.schemas.PlayerSaveData)
type InventoryEntry = PlayerSaveData.InventoryEntry
local InventoryModule = {}
local MAX_COUNT = 2147483647
local DEFAULT_LIMIT = PlayerSaveData.InventoryLimit

local function validAmount(amount: number): boolean
	return type(amount) == "number" and amount == amount and amount > 0 and amount <= MAX_COUNT and amount % 1 == 0
end

function InventoryModule.onInit(self: any)
	local limit = self.playerProxy().InventoryLimit
	if type(limit) ~= "number" or limit < 0 or limit > MAX_COUNT or limit % 1 ~= 0 then
		limit = DEFAULT_LIMIT
	end
	local inventory: { [string]: InventoryEntry } = {}
	local source = self.playerProxy().Inventory
	local stacks: { [string]: string } = {}
	local function insert(itemId: string, count: number, oldId: string?)
		local info = ItemData[itemId]
		-- Unknown definitions keep their quantity until the definition returns.
		local stackable = not info or info.Stackable == true
		if stackable then
			local stackId = stacks[itemId]
			if stackId then
				inventory[stackId].Count = (inventory[stackId].Count or 1) + count
			else
				local id = oldId or HttpService:GenerateGUID(false)
				inventory[id] = { ItemId = itemId, Count = count }
				stacks[itemId] = id
			end
		else
			for i = 1, count do
				local id = if i == 1 and oldId then oldId else HttpService:GenerateGUID(false)
				inventory[id] = { ItemId = itemId }
			end
		end
	end
	if type(source) == "table" then
		for key, value in source do
			if type(key) == "number" and type(value) == "string" then
				insert(value, 1, nil)
			elseif type(key) == "string" then
				if type(value) == "number" and validAmount(value) then
					insert(key, value, nil)
				elseif type(value) == "table" and type(value.ItemId) == "string" then
					local count = if value.Count == nil then 1 else value.Count
					if validAmount(count) then insert(value.ItemId, count, key) end
				end
			end
		end
	end
	self.playerProxy:Patch({
		{ Name = "ChangeValue", Path = { "InventoryLimit" }, Args = { limit } },
		{ Name = "ChangeValue", Path = { "Inventory" }, Args = { inventory } },
	})
end

-- Capacity counts every item, including all copies inside stacks.
function InventoryModule.GetTotalCount(self: any): number
	local used = 0
	for _, entry in self.playerProxy().Inventory do used += entry.Count or 1 end
	return used
end

function InventoryModule.GetCount(self: any, itemId: string): number
	local count = 0
	for _, entry in self.playerProxy().Inventory do
		if entry.ItemId == itemId then count += entry.Count or 1 end
	end
	return count
end

function InventoryModule.GetItems(self: any): { [string]: InventoryEntry }
	local items = {}
	for id, entry in self.playerProxy().Inventory do
		items[id] = table.clone(entry)
	end
	return items
end

function InventoryModule.HasItem(self: any, itemId: string, amount: number?): boolean
	local count = amount or 1
	return validAmount(count) and self:GetCount(itemId) >= count
end

-- Server-only operations; clients cannot grant or consume inventory.
function InventoryModule.AddItem(self: any, itemId: string, amount: number?): (boolean, string?)
	local count = amount or 1
	local info = ItemData[itemId]
	if not info then return false, "UnknownItem" end
	if not validAmount(count) then return false, "InvalidAmount" end
	local total = self:GetCount(itemId) + count
	if total > MAX_COUNT then return false, "CountOverflow" end
	local stackId: string? = nil
	if info.Stackable == true then
		for id, entry in self.playerProxy().Inventory do
			if entry.ItemId == itemId then
				stackId = id
				break
			end
		end
	end
	if self:GetTotalCount() + count > self.playerProxy().InventoryLimit then
		return false, "InventoryFull"
	end
	local patches = {}
	if info.Stackable == true then
		table.insert(patches, { Name = "SetDictionary", Path = { "Inventory" }, Args = {
			stackId or HttpService:GenerateGUID(false), { ItemId = itemId, Count = total },
		} })
	else
		for _ = 1, count do
			table.insert(patches, { Name = "SetDictionary", Path = { "Inventory" }, Args = {
				HttpService:GenerateGUID(false), { ItemId = itemId },
			} })
		end
	end
	self.playerProxy:Patch(patches)
	return true, nil
end

function InventoryModule.RemoveItem(self: any, itemId: string, amount: number?): (boolean, string?)
	local count = amount or 1
	if not ItemData[itemId] then return false, "UnknownItem" end
	if not validAmount(count) then return false, "InvalidAmount" end
	if self:GetCount(itemId) < count then return false, "NotEnoughItems" end
	local patches = {}
	for id, entry in self.playerProxy().Inventory do
		if count == 0 then break end
		if entry.ItemId ~= itemId then continue end
		local current = entry.Count or 1
		local removed = math.min(current, count)
		count -= removed
		if removed == current then
			table.insert(patches, { Name = "RemoveDictionary", Path = { "Inventory" }, Args = { id } })
		else
			table.insert(patches, { Name = "SetDictionary", Path = { "Inventory" }, Args = {
				id, { ItemId = itemId, Count = current - removed },
			} })
		end
	end
	self.playerProxy:Patch(patches)
	return true, nil
end

return InventoryModule
