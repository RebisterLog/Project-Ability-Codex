const Players = game:GetService("Players")
const ReplicatedStorage = game:GetService("ReplicatedStorage")
const RunService = game:GetService("RunService")

const LocalPlayer = Players.LocalPlayer

const Fusion = require(ReplicatedStorage.shared.packages.Fusion)
const Crane = require(ReplicatedStorage.shared.packages.Crane)
const Proxy = require(ReplicatedStorage.shared.packages.Proxy)
const PlayerData = require(ReplicatedStorage.shared.schemas.PlayerData)
const GameData = require(ReplicatedStorage.shared.schemas.GameData)
const ChargeState = require(ReplicatedStorage.shared.combat.ChargeState)
const ChargeConfigs = require(ReplicatedStorage.shared.configs.Charges)

const ChargesView = require(script.Parent.Parent.views.ChargesView)

const IDLE_SECONDS = 3
const IDLE_FADE_SECONDS = 0.4
const IDLE_EPSILON = 0.01
const WARNING_SECONDS = 2
const WARNING_DEBOUNCE = 0.25
const CHARGE_ORDER = { "HamonCharge", "KnivesCharge", "BloodCharge" }

type Cell = {
	Snapshot: ChargeState.Snapshot?,
	Amount: number,
	LastAmount: number,
	LastChangeAt: number,
	LastWarningAt: number,
	WarningUntil: number,
	Ratio: Fusion.Value<number>,
	Warning: Fusion.Value<number>,
	Idle: Fusion.Value<number>,
	RequirementCosts: { number },
	Requirements: Fusion.Value<{ number }>,
}

const function orderOf(id: string): number
	const index = table.find(CHARGE_ORDER, id)
	return if index then index else #CHARGE_ORDER + 1
end

const function updateRequirements(state: Cell)
	const max = if state.Snapshot then state.Snapshot.Max else 0
	const ratios: { number } = {}
	for _, cost in state.RequirementCosts do
		table.insert(ratios, if max > 0 then math.clamp(cost / max, 0, 1) else 0)
	end
	state.Requirements:set(ratios)
end

return function(
	scope: Fusion.Scope,
	playerProxy: Proxy.ProxyTab<PlayerData.PlayerData>,
	_gameProxy: Proxy.ProxyTab<GameData.GameData>
)
	const chargesScope = scope:innerScope()
	const adornee = chargesScope:Value(nil :: Instance?)
	const cells = chargesScope:Value({} :: { [string]: ChargesView.ChargeCell })
	const states: { [string]: Cell } = {}

	local signature = ""

	const rebuild = function()
		const source = playerProxy()
		const found: { [string]: { [number]: boolean } } = {}

		for _, slotSkills in source.Skills or {} do
			for _, data in slotSkills or {} do
				const parameters = data and data.Parameters
				if not parameters then continue end

				const id = parameters.ChargeId
				if not id or id == "" then continue end
				if not parameters.ChargeCost or parameters.ChargeCost <= 0 then continue end
				if not (ChargeConfigs :: any)[id] then continue end

				const costs = found[id] or {}
				costs[parameters.ChargeCost] = true
				found[id] = costs
			end
		end

		const ids: { string } = {}
		for id in found do
			table.insert(ids, id)
		end
		table.sort(ids, function(a, b)
			return orderOf(a) < orderOf(b)
		end)

		const parts: { string } = {}
		for _, id in ids do
			const costs: { number } = {}
			for cost in found[id] do
				table.insert(costs, cost)
			end
			table.sort(costs)
			table.insert(parts, `{id}:{table.concat(costs, ",")}`)
		end

		const nextSignature = table.concat(parts, "|")
		if nextSignature == signature then return end
		signature = nextSignature

		const next: { [string]: ChargesView.ChargeCell } = {}
		for index, id in ids do
			local state = states[id]
			if not state then
				state = {
					Snapshot = nil,
					Amount = 0,
					LastAmount = 0,
					LastChangeAt = workspace:GetServerTimeNow(),
					LastWarningAt = 0,
					WarningUntil = 0,
					Ratio = chargesScope:Value(0),
					Warning = chargesScope:Value(0),
					Idle = chargesScope:Value(0),
					RequirementCosts = {},
					Requirements = chargesScope:Value({}),
				} :: Cell
				states[id] = state
			end

			const costs: { number } = {}
			for cost in found[id] do
				table.insert(costs, cost)
			end
			table.sort(costs)
			state.RequirementCosts = costs
			updateRequirements(state)

			next[id] = {
				Palette = (ChargeConfigs :: any)[id].Palette,
				Order = index,
				Ratio = state.Ratio,
				Warning = state.Warning,
				Idle = state.Idle,
				Requirements = state.Requirements,
			}
		end

		cells:set(next)
	end

	const syncSnapshots = function()
		const source = playerProxy()
		const parameters = source.CharacterState and source.CharacterState.Parameters
		for id, state in states do
			state.Snapshot = if parameters then (parameters :: any)[id] else nil
			updateRequirements(state)
		end
	end

	rebuild()
	syncSnapshots()

	table.insert(chargesScope, playerProxy:Subscribe("AnyChange", { "Skills" }, rebuild))
	table.insert(
		chargesScope,
		playerProxy:Subscribe("AnyChange", { "CharacterState", "Parameters" }, syncSnapshots)
	)

	table.insert(
		chargesScope,
		RunService.Heartbeat:Connect(function()
			const now = workspace:GetServerTimeNow()
			for _, state in states do
				const snapshot = state.Snapshot
				const amount = if snapshot then ChargeState.Effective(snapshot, now) else 0
				const max = if snapshot then snapshot.Max else 0

				state.Amount = amount
				state.Ratio:set(if max > 0 then math.clamp(amount / max, 0, 1) else 0)

				if math.abs(amount - state.LastAmount) > IDLE_EPSILON then
					state.LastAmount = amount
					state.LastChangeAt = now
				end

				const idleFor = now - state.LastChangeAt - IDLE_SECONDS
				state.Idle:set(
					if idleFor > 0 then math.clamp(idleFor / IDLE_FADE_SECONDS, 0, 1) else 0
				)

				state.Warning:set(
					if state.WarningUntil > now
						then math.clamp((math.sin(now * 24) + 1) * 0.5, 0, 1)
						else 0
				)
			end
		end)
	)

	const bindService = Crane:GetService("BindService")
	table.insert(
		chargesScope,
		bindService.SkillActivated:Connect(function(slot: string, skillId: string)
			const source = playerProxy()
			const slotSkills = source.Skills and source.Skills[slot]
			const data = slotSkills and slotSkills[skillId]
			const parameters = data and data.Parameters
			if not parameters then return end

			const id = parameters.ChargeId
			const state = if id then states[id] else nil
			if not state then return end

			const now = workspace:GetServerTimeNow()
			if now - state.LastWarningAt < WARNING_DEBOUNCE then return end
			state.LastWarningAt = now

			if state.Amount + 0.001 < parameters.ChargeCost then
				state.WarningUntil = now + WARNING_SECONDS
			end
		end)
	)

	const bindCharacter = function(character: Model?)
		if not character then
			adornee:set(nil)
			return
		end

		task.spawn(function()
			const root = character:WaitForChild("HumanoidRootPart", 5)
			if LocalPlayer.Character == character then adornee:set(root) end
		end)
	end

	bindCharacter(LocalPlayer.Character)
	table.insert(chargesScope, LocalPlayer.CharacterAdded:Connect(bindCharacter))
	table.insert(
		chargesScope,
		LocalPlayer.CharacterRemoving:Connect(function()
			adornee:set(nil)
		end)
	)

	return ChargesView(chargesScope, {
		Adornee = adornee,
		Charges = cells,
	})
end
