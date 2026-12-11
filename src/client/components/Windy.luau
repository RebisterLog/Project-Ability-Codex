--!strict

const CollectionService = game:GetService("CollectionService")
const ReplicatedStorage = game:GetService("ReplicatedStorage")
const Workspace = game:GetService("Workspace")
const Crane = require(ReplicatedStorage.shared.packages.Crane)
const Wind = require(ReplicatedStorage.shared.configs.Wind)
const random = Random.new()

type WindTarget = {
	Angle: number,
	Speed: number,
	Frequency: number,
	Offset: number,
}

type Foliage = {
	Rest: CFrame,
	Pivot: Vector3,
	FromPivot: CFrame,
	InWorkspace: boolean,
	Moved: boolean,
	Seed: number,
	NoiseOffset: Vector3,
	PhaseOffset: number,
	Phase: number,
	CreatedAt: number,
	ActivatedAt: number?,
	Cycle: number,
	Initial: WindTarget,
	From: WindTarget,
	Target: WindTarget,
}

const Windy = Crane:CreateComponent({ Name = "Windy", Tag = "Windy" })

local function sampleTarget(seed: number, cycle: number): WindTarget
	const generator = Random.new(seed + cycle)
	const range = Wind.GustFrequency * Wind.FrequencyVariation / 2
	const offset = generator:NextNumber(-range, range)
	const nextOffset = Random.new(seed + cycle + 1):NextNumber(-range, range)
	return {
		Angle = generator:NextNumber(-math.pi, math.pi),
		Speed = generator:NextNumber(Wind.MinSpeed, Wind.MaxSpeed),
		Frequency = Wind.GustFrequency + nextOffset - offset,
		Offset = offset,
	}
end

local function smoothstep(alpha: number): number
	return alpha * alpha * (3 - 2 * alpha)
end

local function advanceWind(state: Foliage, elapsed: number): (number, number)
	const age = math.max(elapsed - state.CreatedAt, 0)
	const cycle = math.floor(age / Wind.TargetInterval)
	const time = age - cycle * Wind.TargetInterval
	if cycle ~= state.Cycle then
		state.From = sampleTarget(state.Seed, cycle - 1)
		state.Target = sampleTarget(state.Seed, cycle)
		state.Cycle = cycle
	end
	const alpha = math.clamp(time / Wind.TransitionDuration, 0, 1)
	const blend = smoothstep(alpha)
	const from, target = state.From, state.Target
	const angleDelta = (target.Angle - from.Angle + math.pi) % (2 * math.pi) - math.pi
	const angle = from.Angle + angleDelta * blend
	const speed = from.Speed + (target.Speed - from.Speed) * blend
	-- Frequency offsets telescope across skipped cycles; integrate the smoothstep blend exactly.
	const blendArea = if time < Wind.TransitionDuration
		then Wind.TransitionDuration * (alpha ^ 3 - alpha ^ 4 / 2)
		else time - Wind.TransitionDuration / 2
	state.Phase = state.PhaseOffset
		+ Wind.TargetInterval * (cycle * Wind.GustFrequency + target.Offset - state.Initial.Offset)
		+ Wind.TransitionDuration / 2 * (state.Initial.Frequency - from.Frequency)
		+ time * from.Frequency
		+ (target.Frequency - from.Frequency) * blendArea
	return angle, speed
end

local function canMove(part: BasePart): boolean
	if not part.Anchored then return false end
	for _, connected in part:GetConnectedParts(false) do
		if connected ~= part then return false end
	end
	return true
end

local function warnUnsafe(instance: Instance): ()
	warn(
		`Windy ignored {instance:GetFullName()}: use an anchored, independent BasePart; repair and reapply the tag.`
	)
end

local function captureRest(state: Foliage, part: BasePart): ()
	state.Rest = part.CFrame
	state.Pivot = (state.Rest * CFrame.new(0, -part.Size.Y / 2, 0)).Position
	state.FromPivot = state.Rest - state.Pivot
	state.ActivatedAt = nil
end

function Windy:onStart(): ()
	self.Cleaner = Crane.Buttler.new()
	self.Destroyed = false
	for _, previous in Crane:GetAllComponents("Windy") do
		if previous ~= self and previous.instance == self.instance and not previous.Destroyed then
			self.State = previous.State
			previous.State = nil
			previous:Destroy()
		end
	end
	const service = Crane:GetService("WindService")
	if service.Destroyed then
		Crane:RemoveComponent(self.instance, "Windy")
		return
	end
	-- Crane tracks tag additions only; route removal through its component lifecycle.
	self.Cleaner:Connect(
		CollectionService:GetInstanceRemovedSignal("Windy"),
		function(instance: Instance)
			if instance ~= self.instance then return end
			if Crane:GetComponent("Windy", instance) == self then
				Crane:RemoveComponent(instance, "Windy")
			else
				self:Destroy()
			end
		end
	)
	if self.State then return end
	const part = self.instance
	if not part:IsA("BasePart") or not canMove(part) then
		warnUnsafe(part)
		return
	end
	const seed = random:NextInteger(1, 2147483646)
	const initial = sampleTarget(seed, 0)
	self.State = {
		Rest = part.CFrame,
		Pivot = Vector3.zero,
		FromPivot = CFrame.identity,
		InWorkspace = false,
		Moved = false,
		Seed = seed,
		NoiseOffset = Vector3.new(
			random:NextNumber(-1000, 1000),
			random:NextNumber(-1000, 1000),
			random:NextNumber(-1000, 1000)
		) * Wind.PositionScale,
		PhaseOffset = random:NextNumber(0, 256),
		Phase = 0,
		CreatedAt = service:GetElapsed(),
		Cycle = 0,
		Initial = initial,
		From = initial,
		Target = initial,
	} :: Foliage
	captureRest(self.State, part)
end

function Windy:Restore(): ()
	const state = self.State
	if state == nil then return end
	state.ActivatedAt = nil
	if not state.Moved then return end
	-- A weld or unanchoring added during sway must never move another assembly during cleanup.
	if canMove(self.instance) then self.instance.CFrame = state.Rest end
	state.Moved = false
end

function Windy:Refresh(): boolean
	const state = self.State
	if self.Destroyed or state == nil then return false end
	const inWorkspace = self.instance:IsDescendantOf(Workspace)
	if inWorkspace ~= state.InWorkspace then
		if inWorkspace then
			captureRest(state, self.instance)
		else
			self:Restore()
		end
		state.InWorkspace = inWorkspace
	end
	return inWorkspace
end

function Windy:Animate(elapsed: number, fade: number): ()
	if not canMove(self.instance) then
		self.State = nil
		warnUnsafe(self.instance)
		return
	end
	if fade == 0 then
		self:Restore()
		return
	end
	const state = self.State
	const angle, speed = advanceWind(state, elapsed)
	const offset, phase = state.NoiseOffset, state.Phase
	const directionAngle = angle + math.noise(offset.X, phase, offset.Z) * Wind.DirectionVariation
	const direction = Vector3.new(math.cos(directionAngle), 0, math.sin(directionAngle))
	const gust = 0.5
		+ math.noise(phase, offset.Y, offset.Z) * Wind.GustVariation
		+ math.noise(offset.Z, offset.X, phase) * Wind.PositionVariation
	if state.ActivatedAt == nil then state.ActivatedAt = elapsed end
	const activation =
		smoothstep(math.clamp((elapsed - state.ActivatedAt) / Wind.TransitionDuration, 0, 1))
	const sway = math.min(speed / Wind.FullWindSpeed, 1)
		* math.clamp(gust, 0, 1)
		* smoothstep(fade)
		* activation
	self.instance.CFrame = CFrame.new(state.Pivot + direction * (Wind.MaxDisplacement * sway))
		* CFrame.fromAxisAngle(Vector3.yAxis:Cross(direction), Wind.MaxAngle * sway)
		* state.FromPivot
	state.Moved = true
end

function Windy:Destroy(): ()
	if self.Destroyed then return end
	self.Destroyed = true
	self:Restore()
	self.State = nil
	self.Cleaner:Destroy()
end

return Windy
