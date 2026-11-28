const ReplicatedStorage = game:GetService("ReplicatedStorage")
const ServerScriptService = game:GetService("ServerScriptService")
const Crane = require(ReplicatedStorage.shared.packages.Crane)
const types = require(ServerScriptService.server.types)
const AllowedBinds = require(ReplicatedStorage.shared.configs.Binds)

const SpecModule = {
	Name = "SpecModule",
} :: types.PlayerModule

const function toBind(value: string): types.Bind?
	for _, option in AllowedBinds.Allowed do
		if tostring(option.Bind) == value then return option.Bind end
	end

	return nil
end

function SpecModule.CustomBinds(
	self: typeof(SpecModule),
	specName: string
): { [string]: types.Bind }
	const result: { [string]: types.Bind } = {}
	const source = self.playerProxy()
	const saved = source.SpecBinds and source.SpecBinds[specName]
	if not saved then return result end

	for skillId, value in saved do
		const bind = toBind(value)
		if bind then result[skillId] = bind end
	end

	return result
end

const function EquipSpec(self: typeof(SpecModule), slot: types.SpecSlot, specId: string): boolean
	const proxy = self.playerProxy
	const ownedSpec = proxy().Specs[specId]

	if not ownedSpec then return false end

	const specService = Crane:GetService("SpecService")
	if specService:GetSpecType(ownedSpec.Name) ~= slot then return false end

	const character = self.player.instance.Character
	const characterComponent: types.Character? = character
		and Crane:GetComponent("Character", character) :: types.Character?

	if not characterComponent then
		-- No character yet: the id is saved here, the equip happens on respawn.
		proxy:Patch({
			{ Name = "ChangeValue", Path = { slot }, Args = { specId } },
		})
		return true
	end

	const skinName = proxy().EquippedSkins[specId] or "None"
	const spec = characterComponent:SetSpec(
		ownedSpec.Name,
		skinName,
		self:CustomBinds(ownedSpec.Name),
		specId
	)
	if not spec then return false end

	self:ReplicateSkills(slot, spec)

	proxy:Patch({
		{ Name = "ChangeValue", Path = { slot }, Args = { specId } },
	})

	return true
end

function SpecModule:onStart()
	self.player.Janitor:Add(Crane:GetPacket("RebindSkill").listen(function(request, player)
		if player ~= self.player.instance then return end
		self:Rebind(request.SpecName, request.SkillId, request.Bind)
	end))

	self.player.Janitor:Add(Crane:GetPacket("SetSpecSlot").listen(function(request, player)
		if player ~= self.player.instance then return end

		const slot = request.Slot
		if slot ~= "Spec" and slot ~= "SubSpec" then return end

		if not request.SpecName then
			if slot == "SubSpec" then self:ClearSlot("SubSpec") end
			return
		end

		const specId = self:GetSpecIdByName(request.SpecName)
		if not specId then return end

		if slot == "Spec" then
			self:SetSpec(specId)
		else
			self:SetSubSpec(specId)
		end
	end))

	self.player.Janitor:Add(Crane:GetPacket("DeleteItem").listen(function(request, player)
		if player ~= self.player.instance then return end
		if request.Kind == "Spec" then self:DeleteSpec(request.Id) end
	end))

	if self.playerProxy().Spec == "None" then
		const starterSpec: types.SpecSaveData = {
			Id = Crane.Utils.GenerateUUID(),
			Name = "Standless",
			ReceivedTime = os.date(),
			FirstOwnerId = self.player.instance.UserId,
		}

		self:AddSpec(starterSpec)
		self:SetSpec(starterSpec.Id)
	end
end

function SpecModule.AddSpec(self: typeof(SpecModule), data: types.SpecSaveData)
	self.playerProxy:Patch({
		{ Name = "SetDictionary", Path = { "Specs" }, Args = { data.Id, data } },
	})
end

function SpecModule.SetSpec(self: typeof(SpecModule), specId: string): boolean
	return EquipSpec(self, "Spec", specId)
end

function SpecModule.SetSubSpec(self: typeof(SpecModule), specId: string): boolean
	return EquipSpec(self, "SubSpec", specId)
end

--- Mirrors the skill set of a live spec into `playerProxy.Skills[slot]`.
function SpecModule.ReplicateSkills(
	self: typeof(SpecModule),
	slot: types.SpecSlot,
	spec: types.Spec
)
	const function mirror()
		-- Clone the outer table: Proxy ignores a SetDictionary whose value is
		-- the same reference, so publishing spec.Proxy().Skills directly would
		-- freeze the client's copy at the first snapshot.
		self.playerProxy:Patch({
			{
				Name = "SetDictionary",
				Path = { "Skills" },
				Args = { slot, table.clone(spec.Proxy().Skills) },
			},
		})
	end

	spec.Cleaner:Add(spec.Proxy:Subscribe("AnyChange", { "Skills" }, mirror))

	mirror()
end

--- Empties a slot on both the player data and the live character.
function SpecModule.ClearSlot(self: typeof(SpecModule), slot: types.SpecSlot): boolean
	const character = self.player.instance.Character
	const characterComponent = character and Crane:GetComponent("Character", character)

	if characterComponent then
		if slot == "SubSpec" then
			characterComponent:ClearSubSpec()
		else
			characterComponent:ClearSpec()
		end
	end

	self.playerProxy:Patch({
		{ Name = "SetDictionary", Path = { "Skills" }, Args = { slot, {} } },
		{ Name = "ChangeValue", Path = { slot }, Args = { "None" } },
	})

	return true
end

function SpecModule.Rebind(
	self: typeof(SpecModule),
	specName: string,
	skillId: string,
	value: string
)
	const function reject(reason: string)
		Crane.Utils.Log(
			script.Name,
			`RebindSkill rejected ({specName}/{skillId}/{value}): {reason}`,
			"warn"
		)
	end

	if not self:GetSpecIdByName(specName) then
		reject("spec not owned")
		return
	end

	const bind = toBind(value)
	if not bind then
		reject("bind not allowed")
		return
	end

	const specService = Crane:GetService("SpecService")
	const specData = specService:GetSpecData({ Id = specName, Skin = "None" })
	if not specData or not specData.Skills[skillId] then
		reject("skill not in spec")
		return
	end

	const source = self.playerProxy()
	const saved = table.clone((source.SpecBinds and source.SpecBinds[specName]) or {})
	saved[skillId] = value
	self.playerProxy:Patch({
		{ Name = "SetDictionary", Path = { "SpecBinds" }, Args = { specName, saved } },
	})

	const slot = specService:GetSpecType(specName)
	const character = self.player.instance.Character
	const characterComponent: types.Character? = character
		and Crane:GetComponent("Character", character) :: types.Character?
	const liveSpec = if characterComponent and slot then characterComponent[slot] else nil
	const skill = if liveSpec and liveSpec.Data.Id == specName
		then liveSpec.Skills[skillId]
		else nil
	if skill then
		skill:SetBind(bind)
	else
		Crane.Utils.Log(
			script.Name,
			`RebindSkill saved for {specName}/{skillId} but the spec is not equipped`,
			"warn"
		)
	end
end

--- The id of the owned spec by its config name, if the player owns it.
function SpecModule.GetSpecIdByName(self: typeof(SpecModule), specName: string): string?
	for specId, ownedSpec in self.playerProxy().Specs do
		if ownedSpec.Name == specName then return specId end
	end

	return nil
end

function SpecModule.DeleteSpec(self: typeof(SpecModule), id: string)
	const owned = self.playerProxy().Specs[id]
	if not owned or owned.Name == "Standless" then return end

	if self:GetSpec() == id then
		const standlessId = self:GetSpecIdByName("Standless")
		if not standlessId or not self:SetSpec(standlessId) then return end
	elseif self:GetSubSpec() == id then
		self:ClearSlot("SubSpec")
	end

	self.playerProxy:Patch({
		{ Name = "RemoveDictionary", Path = { "Specs" }, Args = { id } },
		{ Name = "RemoveDictionary", Path = { "EquippedSkins" }, Args = { id } },
		{ Name = "RemoveDictionary", Path = { "SpecBinds" }, Args = { owned.Name } },
	})
end

function SpecModule.GetSpec(self: typeof(SpecModule)): string
	return self.playerProxy().Spec or "None"
end

function SpecModule.GetSubSpec(self: typeof(SpecModule)): string
	return self.playerProxy().SubSpec or "None"
end

return SpecModule
