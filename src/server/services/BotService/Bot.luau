--!native
--!optimize 2

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local Attack = require(script.Parent.Attack)
local BotsCharacters = require(ReplicatedStorage.shared["bot-characters"])
local CombatSnapshot = require(script.Parent.CombatSnapshot)
local Conditions = require(script.Parent.Conditions)
local Crane = require(ReplicatedStorage.shared.packages.Crane)
local Defense = require(script.Parent.Defense)
local NavigationController = require(script.Parent.NavigationController)
local Posture = require(script.Parent.Posture)
local Sense = require(script.Parent.Sense)
local SkillIndex = require(script.Parent.SkillIndex)
local SkillPriority = require(script.Parent.SkillPriority)
local Threat = require(script.Parent.Threat)
local types = require(ServerScriptService.server.types)

local bor = bit32.bor

local TICK_INTERVAL = 1 / 60
local STALL_RECOVERY_TIME = 4
local DEFAULT_GUARD_BUDGET = 1.2
local RETREAT_WINDOW = 0.4
local ATTACK_WINDOW = 0.4

type BotProperties = {
	Target: types.Character?,
	Navigator: NavigationController.NavigationController,
	Config: BotsCharacters.BotCharacterConfig,
	SkillIndex: SkillIndex.SkillIndex,
	Cleaner: typeof(Crane.Buttler.new()),
	TargetCleaner: typeof(Crane.Buttler.new()),
	Character: types.Character,
	Destroyed: boolean,

	Posture: Posture.Posture,
	Roles: Defense.Roles,
	Sense: Sense.Sense,
	Threat: Threat.Threat,

	Combo: BotsCharacters.SkillCombo,
	ComboIndex: number,

	HeldSkill: string?,
	HeldAt: number,
	GuardOpenedAt: number,
	RetreatUntil: number,
	AttackWindowUntil: number,
	Repeats: { [string]: { Count: number, At: number } },
	Blocked: { [string]: boolean },
	NavState: string?,
	DodgeIntent: boolean,
	LastActionAt: number,

	Random: Random,
	Accumulator: number,
}

type BotMethods = {
	SetTarget: (self: Bot, character: types.Character?) -> (),
	ClearTarget: (self: Bot) -> (),
	OnIncoming: (self: Bot, data: types.HitboxData, now: number) -> (),
	OnHit: (self: Bot, data: types.AttackData) -> (),
	TryInterrupt: (self: Bot, now: number) -> boolean,
	Tick: (self: Bot, dt: number, tickId: number, now: number) -> (),
	SetPosture: (self: Bot, posture: Posture.Posture) -> (),

	IsGuardHeld: (self: Bot) -> boolean,
	IsGuardOnCooldown: (self: Bot) -> boolean,
	IsGuardSpent: (self: Bot, now: number) -> boolean,
	ReleaseGuard: (self: Bot) -> (),

	ReleaseHeld: (self: Bot) -> (),
	UpdateHeld: (self: Bot, mask: number, now: number) -> (),

	ActivateSkill: (self: Bot, id: string, owner: types.Spec?, spawned: boolean?) -> (),
	WatchStall: (self: Bot, now: number) -> (),
	Destroy: (self: Bot) -> (),
}

export type Bot = BotProperties & BotMethods

local Bot = {}
Bot.__index = Bot

function Bot.ResolveSkin(specId: string, skinName: string?): string
	local requested = skinName or "None"
	if requested == "None" then return "None" end

	local skins = Crane:GetService("ConfigService"):Get("Skins")
	local specSkins = skins and skins[specId]
	if specSkins and specSkins[requested] then return requested end

	return "None"
end

function Bot.IsGuardHeld(self: Bot): boolean
	local guardId = self.Roles.Guard
	if not guardId then return false end

	local guard, _ = self.SkillIndex:Find(guardId)
	return guard ~= nil and guard.Active
end

function Bot.IsGuardOnCooldown(self: Bot): boolean
	local guardId = self.Roles.Guard
	if not guardId then return true end

	local guard, _ = self.SkillIndex:Find(guardId)
	if not guard then return true end

	return guard:IsOnCooldown()
end

function Bot.ReleaseGuard(self: Bot)
	local guardId = self.Roles.Guard
	if not guardId then return end

	self.GuardOpenedAt = 0
	local _, spec = self.SkillIndex:Find(guardId)
	if spec then spec:DeactivateSkill(guardId) end
end

function Bot.IsGuardSpent(self: Bot, now: number): boolean
	if not self:IsGuardHeld() then return false end

	local guardId = self.Roles.Guard
	if not guardId then return false end

	local options = self.Config.Skills[guardId]
	local budget = if options and options.HoldMaxTime
		then options.HoldMaxTime
		else DEFAULT_GUARD_BUDGET * (0.5 + self.Config.Reaction)

	return (now - self.GuardOpenedAt) >= budget
end

function Bot.ReleaseHeld(self: Bot)
	local skillId = self.HeldSkill
	if not skillId then return end

	self.HeldSkill = nil

	local _, spec = self.SkillIndex:Find(skillId)
	if spec then spec:DeactivateSkill(skillId) end
end

function Bot.UpdateHeld(self: Bot, mask: number, now: number)
	local skillId = self.HeldSkill
	if not skillId then return end

	local skill, _ = self.SkillIndex:Find(skillId)
	if not skill or not skill.Active then
		self.HeldSkill = nil
		return
	end

	local options = self.Config.Skills[skillId]
	local holdMax = options and options.HoldMaxTime

	if holdMax and now - self.HeldAt >= holdMax then
		self:ReleaseHeld()
		return
	end

	if SkillPriority.ShouldRelease(self.Config, skillId, mask, nil) then self:ReleaseHeld() end
end

function Bot.SetPosture(self: Bot, posture: Posture.Posture)
	if self.Posture == posture then return end

	local previous = self.Posture
	self.Posture = posture

	local style = Posture.Get(posture)
	local movementStyle = if posture == "Attack"
		then Posture.RollAttackStyle(self.Config, self.Random)
		elseif posture == "Defend" then Posture.RollDefendStyle(self.Config, self.Random)
		else style.Style

	self.Navigator:SetMovementStyle(movementStyle)
	self.Navigator:SetHoldDistance(style.HoldDistance)

	if previous == "Defend" and posture ~= "Defend" then self:ReleaseGuard() end
end

function Bot.ActivateSkill(self: Bot, id: string, owner: types.Spec?, spawned: boolean?)
	if not owner then return end

	-- AlignOrientation is applied on the next physics step, but hitboxes read
	-- LookVector during this cast. Force the yaw now so skills fired right
	-- after pathfinding still go where the bot is looking.
	self.Navigator:FaceTargetNow()

	-- Dash reads Humanoid.MoveDirection at cast time. A reaction-triggered
	-- dash can arrive before the navigator's next update (or with a stale,
	-- target-facing direction), so pin it away from the target explicitly.
	if
		id == self.Roles.Escape
		and self.Posture == "Defend"
		and self.Target
		and self.Target.RootPart
	then
		const root = self.Character.RootPart
		const away = (root.Position - self.Target.RootPart.Position) * Vector3.new(1, 0, 1)
		if away.Magnitude > 0.01 then
			const direction = away.Unit
			self.Character.Humanoid:Move(direction)
			self.Navigator:MoveForced(direction, 0.2)
		end
	end

	-- Bots have no cursor and no StartSkill packet: the server supplies the
	-- aim point from the bot's current target for any skill with AimRequired.
	local aimPoint: Vector3? = nil
	local skill = owner and owner.Skills[id]
	if skill and skill.Data.AimRequired == true and self.Target then
		const targetModel = if typeof(self.Target) == "Instance"
			then self.Target
			else self.Target.instance
		const root = targetModel and targetModel:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") then aimPoint = root.Position end
	end

	if spawned then
		task.spawn(function()
			owner:ActivateSkill(id, aimPoint)
		end)
	else
		owner:ActivateSkill(id, aimPoint)
	end
end

function Bot.WatchStall(self: Bot, now: number)
	if self.LastActionAt == 0 then
		self.LastActionAt = now
		return
	end
	if now - self.LastActionAt < STALL_RECOVERY_TIME then return end

	self.LastActionAt = now

	-- Waiting out cooldowns inside reach is normal; only a bot that cannot
	-- reach a usable firing position should have its navigation restarted.
	local root = self.Character.RootPart
	local target = self.Target
	if not root or not target or not target.RootPart then return end

	local distance = (root.Position - target.RootPart.Position).Magnitude
	if distance <= self.Navigator.config.ReachDistance + 1 then return end

	if self.Config.Debug then print("Bot stalled, restarting navigation") end
	self.Navigator:RestartNavigation()
end

function Bot.OnIncoming(self: Bot, data: types.HitboxData, now: number)
	local target = self.Target
	if not target then return end
	if not self.Threat:Track(data, target, now) then return end

	self:ReleaseHeld()
	self:SetPosture("Defend")

	local skill = data.Skill
	local decision = Defense.React(data, {
		GuardId = self.Roles.Guard,
		EscapeId = self.Roles.Escape,
		GuardHeld = self:IsGuardHeld(),
		GuardOnCooldown = self:IsGuardOnCooldown(),
		GuardSpent = self:IsGuardSpent(now),
		Episode = self.Threat:IsEpisode(now),
		Unblockable = Defense:IsUnblockable(skill and skill.Data.SkillCharacters),
	})

	if self.Config.Debug then
		print(
			"Bot incoming:",
			decision,
			"hits",
			self.Threat.Hits,
			"spent",
			self:IsGuardSpent(now),
			"nav",
			self.Navigator:GetState()
		)
	end

	if decision == "Escape" then
		self.RetreatUntil = now + RETREAT_WINDOW
		if self:IsGuardHeld() then self:ReleaseGuard() end
	end

	local skillId = if decision == "Press"
		then self.Roles.Guard
		else if decision == "Escape" then self.Roles.Escape else nil
	if not skillId then return end

	local _, spec = self.SkillIndex:Find(skillId)
	self:ActivateSkill(skillId, spec, true)
	if decision == "Press" then self.GuardOpenedAt = now end
	self.LastActionAt = now
end

-- A marked fast skill that lands on a target casting an Interruptable skill
-- stops that cast. Intelligence only gates the decision to try; the hit itself
-- is a guaranteed interrupt so the bot can spend the opener on an immediate attack.
function Bot.OnHit(self: Bot, data: types.AttackData)
	local target = self.Target
	if not target or data.Victim ~= target then return end
	if not data.State.Success then return end

	local skill = data.Skill
	local skillId = skill and skill.Data.Id
	local options = skillId and self.Config.Skills[skillId]
	if not options or not options.CanInterrupt then return end

	local snapshot = CombatSnapshot:Get(target)
	snapshot:Refresh(target, -1)
	if not Conditions.Has(snapshot.ActiveTagMask, "TARGET_INTERRUPTABLE") then return end

	Crane:GetService("CombatService").Interrupted:Fire(target)
	if self.Config.Debug then print("Bot interrupted", skillId) end

	self:ReleaseGuard()
	self.RetreatUntil = 0
	self:SetPosture("Attack")
	self.AttackWindowUntil = workspace:GetServerTimeNow() + ATTACK_WINDOW
end

function Bot.TryInterrupt(self: Bot, now: number): boolean
	if self.Config.Intelligence <= 0 then return false end
	if self.Random:NextNumber() >= self.Config.Intelligence then return false end

	local snapshot = CombatSnapshot:Get(self.Character)
	snapshot:Refresh(self.Character, -1)
	if snapshot.HasActiveSkills then return false end
	local choice = self.SkillIndex:FindInterrupt(snapshot, now, self.Sense.Distance)
	if not choice then return false end

	self:ReleaseHeld()
	self:ReleaseGuard()
	self.RetreatUntil = 0
	self:SetPosture("Attack")
	self.AttackWindowUntil = now + ATTACK_WINDOW

	-- Defer one resumption so Deactivated can clear the previous cast guard.
	self:ActivateSkill(choice.Id, choice.Spec, true)
	self.LastActionAt = now
	return true
end

function Bot.Tick(self: Bot, dt: number, tickId: number, now: number)
	self.Accumulator += dt
	if self.Accumulator < TICK_INTERVAL then return end

	self.Accumulator -= TICK_INTERVAL
	if self.Accumulator > TICK_INTERVAL then self.Accumulator = 0 end

	if not self.Target then
		self:SetPosture("Idle")
		return
	end

	self.Sense:Refresh(tickId)

	local mask = self.Sense.Mask
	local recent = self.Threat:IsRecent(now)
	if recent then mask = bor(mask, Conditions.Bit("OWN_THREATENED")) end

	self:UpdateHeld(mask, now)

	local guardId = self.Roles.Guard
	local episode = self.Threat:IsEpisode(now)
	local guardSpent = self:IsGuardSpent(now)
	local released = false
	if
		guardId
		and self:IsGuardHeld()
		and Defense.ShouldReleaseGuard(self.Config, guardId, mask, episode)
	then
		self:ReleaseGuard()
		released = true
	end

	-- The budget is paid when a guard is held without new hits. During a live
	-- combo it must not interrupt the stance, clicking pace notwithstanding.
	if guardSpent and not episode then
		self:ReleaseGuard()
		self.RetreatUntil = now + RETREAT_WINDOW
		released = true
	end

	if released then CombatSnapshot:Get(self.Character):Refresh(self.Character, -1) end

	-- A spent or broken guard hands straight to Dash, before attack scoring
	-- gets a chance to spend the same tick on a combo.
	if now < self.RetreatUntil then
		local escapeId = self.Roles.Escape
		if escapeId then
			local escape, owner = self.SkillIndex:Find(escapeId)
			if
				escape
				and CombatSnapshot.IsSkillValid(CombatSnapshot:Get(self.Character), escape, now)
			then
				self.RetreatUntil = 0
				self:ActivateSkill(escapeId, owner, false)
				self.LastActionAt = now
				return
			end
		end
	end

	-- Noticing an enemy cast is worth breaking out of guard or charge: the
	-- interrupt itself is the opener, so the following ticks keep attacking.
	if now >= self.AttackWindowUntil then
		if Conditions.Has(mask, "TARGET_INTERRUPTABLE") and self:TryInterrupt(now) then return end
	else
		self:SetPosture("Attack")
	end

	if self.HeldSkill == "Charge" then
		self:SetPosture("Charge")
		self.LastActionAt = now
		return
	end

	if now >= self.AttackWindowUntil and Defense.ShouldDefend(mask, recent) then
		self:SetPosture("Defend")
		self.LastActionAt = now
		return
	end

	self:SetPosture("Attack")

	local navState = self.Navigator:GetState()
	self.NavState = navState

	if navState == "Pathfinding" or navState == "FollowingPath" then
		self.LastActionAt = now
		return
	end

	self.DodgeIntent = Conditions.Has(mask, "TARGET_ATTACKING")
		or Conditions.Has(mask, "OWN_THREATENED")

	local id, mode = Attack.Step(self, mask, self.Sense.Distance, now)
	if not id then
		self:WatchStall(now)
		return
	end

	self.LastActionAt = now

	if mode == "summon" then
		self:ActivateSkill("Summon", self.SkillIndex:SummonOwner())
		return
	end

	local _, owner = self.SkillIndex:Find(id)
	if mode == "hold" then
		self.HeldSkill = id
		self.HeldAt = now
	end

	self:ActivateSkill(id, owner, mode == "hold")
end

function Bot.SetTarget(self: Bot, character: types.Character?)
	if not character then
		self:ClearTarget()
		return
	end

	if self.Target == character then return end
	if not (character.Spec or character.SubSpec) then return end

	self.TargetCleaner:Clean()
	if self.Target then CombatSnapshot:Forget(self.Target) end

	self.Target = character
	self.Navigator:SetTarget(character.RootPart)
	self.Sense:SetTarget(character)
	self.Threat:Clear()
	self.RetreatUntil = 0
	self.LastActionAt = 0

	table.clear(self.Repeats)

	self.TargetCleaner:Add(character.Destroying:Once(function()
		self:ClearTarget()
	end))

	self:SetPosture("Defend")
end

function Bot.ClearTarget(self: Bot)
	self.TargetCleaner:Clean()

	self:ReleaseGuard()
	self:ReleaseHeld()

	if self.Target then CombatSnapshot:Forget(self.Target) end
	self.Target = nil
	self.Sense:ClearTarget()
	self.Threat:Clear()
	self.RetreatUntil = 0
	self.LastActionAt = 0

	table.clear(self.Repeats)

	self:SetPosture("Idle")
	self.Navigator:ClearTarget()
end

function Bot.Destroy(self: Bot)
	self.Destroyed = true
	self.TargetCleaner:Clean()
	self.Cleaner:Destroy()
	CombatSnapshot:Forget(self.Character)

	self.Character.Navigator = nil
end

return {
	new = function(character: types.Character, config: BotsCharacters.BotCharacterConfig): Bot
		character:SetSpec(config.Spec, Bot.ResolveSkin(config.Spec, config.SpecSkin))
		if config.SubSpec then
			character:SetSpec(config.SubSpec, Bot.ResolveSkin(config.SubSpec, config.SubSpecSkin))
		end

		local primarySpec = character.Spec
		local random = Random.new()

		local navigator = NavigationController.new(character.instance, {
			ReachDistance = 5,
			HoldDistance = config.Aggressive < 0.5 and 20 or nil,
			ObstacleCheckDistance = 5,
			ObstacleCheckRadius = 4,
			PathRecalculateInterval = 5,
			PathRecalculateDistance = 15,
			AutoJump = true,
			RotateToTarget = true,
			Style = NavigationController.MovementStyles.direct,
			Debug = config.Debug or false,
		})

		character.Navigator = navigator

		local cleaner = character.Cleaner:Scope()
		cleaner:Set("Navigator", navigator)

		local skillIndex = SkillIndex.new(character, config)

		local bot = setmetatable({
			Navigator = navigator,
			Config = config,
			SkillIndex = skillIndex,
			Cleaner = cleaner,
			TargetCleaner = cleaner:Scope(),
			Target = nil,
			Character = character,
			Destroyed = false,

			Posture = "Idle",
			Roles = skillIndex:ResolveRoles(config.Skills),
			Sense = Sense.new(character),
			Threat = Threat.new(character, config.Reaction),

			Combo = Attack.RollCombo(config, random),
			ComboIndex = 1,

			HeldSkill = nil,
			HeldAt = 0,
			GuardOpenedAt = 0,
			RetreatUntil = 0,
			AttackWindowUntil = 0,

			Repeats = {},
			Blocked = {},
			NavState = nil,
			DodgeIntent = false,
			LastActionAt = 0,

			Random = random,
			Accumulator = 0,
		}, Bot)

		if primarySpec then primarySpec:ActivateSkill("Run") end

		cleaner:Add(character.OnTakeDamage:Connect(function(attacker)
			if not attacker then return end

			bot:SetTarget(attacker)
		end))

		Crane:GetService("CollisionService"):SetCollisionGroup("NPC", character.instance)

		return bot
	end,
}
