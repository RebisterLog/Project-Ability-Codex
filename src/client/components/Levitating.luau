--!strict

const CollectionService = game:GetService("CollectionService")
const ReplicatedStorage = game:GetService("ReplicatedStorage")
const TweenService = game:GetService("TweenService")
const Workspace = game:GetService("Workspace")
const Crane = require(ReplicatedStorage.shared.packages.Crane)
const Config = require(ReplicatedStorage.shared.configs.Levitating)
const random = Random.new()

type Decoration = {
	Rest: CFrame,
	Center: Vector3,
	FromCenter: CFrame,
	Rotation: CFrame,
	Height: number,
	Depth: number,
	Duration: number,
	DurationMultiplier: number,
	PauseDuration: number,
	EasingStyle: Enum.EasingStyle,
	Time: number,
	Offset: number,
	InWorkspace: boolean,
	Moved: boolean,
}

const easingStyles: { [string]: Enum.EasingStyle } = {}
for _, style in Enum.EasingStyle:GetEnumItems() do
	easingStyles[style.Name] = style
end

const Levitating = Crane:CreateComponent({ Name = "Levitating", Tag = "Levitating" })

local function magnitudeAttribute(instance: Instance, name: string, fallback: number): number
	const value = instance:GetAttribute(name)
	return if type(value) == "number" and value >= 0 and value < math.huge then value else fallback
end

local function captureRest(state: Decoration, instance: Model | BasePart): ()
	state.Rest = instance:GetPivot()
	state.Center = if instance:IsA("Model")
		then instance:GetBoundingBox().Position
		else instance.CFrame.Position
	state.FromCenter = state.Rest - state.Center
	state.Rotation = CFrame.identity
	state.Height = magnitudeAttribute(instance, "LevitatingMaxHeight", Config.MaxHeight)
	state.Depth = magnitudeAttribute(instance, "LevitatingMaxDepth", Config.MaxDepth)
	const duration = instance:GetAttribute("LevitatingDuration")
	const baseDuration = if type(duration) == "number"
			and duration > 0
			and duration < math.huge
		then duration
		else Config.Duration
	state.Duration = baseDuration * state.DurationMultiplier
	state.PauseDuration =
		magnitudeAttribute(instance, "LevitatingPauseDuration", Config.PauseDuration)
	const styleName = instance:GetAttribute("LevitatingEasingStyle")
	state.EasingStyle = if type(styleName) == "string" and easingStyles[styleName]
		then easingStyles[styleName]
		else Config.EasingStyle
	state.Time = 0
	state.Offset = 0
end

function Levitating:onStart(): ()
	self.Cleaner = Crane.Buttler.new()
	self.Destroyed = false
	for _, previous in Crane:GetAllComponents("Levitating") do
		if previous ~= self and previous.instance == self.instance and not previous.Destroyed then
			self.State = previous.State
			previous.State = nil
			previous:Destroy()
		end
	end
	if Crane:GetService("LevitationService").Destroyed then
		Crane:RemoveComponent(self.instance, "Levitating")
		return
	end
	-- Crane tracks tag additions only; route removal through its component lifecycle.
	self.Cleaner:Connect(
		CollectionService:GetInstanceRemovedSignal("Levitating"),
		function(instance: Instance)
			if instance ~= self.instance then return end
			if Crane:GetComponent("Levitating", instance) == self then
				Crane:RemoveComponent(instance, "Levitating")
			else
				self:Destroy()
			end
		end
	)
	if self.State then return end
	const instance = self.instance
	if not (instance:IsA("Model") or instance:IsA("BasePart")) then return end
	self.State = {
		Rest = CFrame.identity,
		Center = Vector3.zero,
		FromCenter = CFrame.identity,
		Rotation = CFrame.identity,
		Height = Config.MaxHeight,
		Depth = Config.MaxDepth,
		Duration = Config.Duration,
		PauseDuration = Config.PauseDuration,
		DurationMultiplier = random:NextNumber(
			1 - Config.DurationVariation,
			1 + Config.DurationVariation
		),
		EasingStyle = Config.EasingStyle,
		Time = 0,
		Offset = 0,
		InWorkspace = false,
		Moved = false,
	} :: Decoration
	captureRest(self.State, instance)
end

function Levitating:Restore(): ()
	const state = self.State
	if state == nil or not state.Moved then return end
	self.instance:PivotTo(state.Rest)
	state.Moved = false
end

function Levitating:Refresh(): boolean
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

function Levitating:GetPosition(): Vector3
	return self.State.Center + Vector3.new(0, self.State.Offset, 0)
end

function Levitating:Animate(deltaTime: number): ()
	const state = self.State
	state.Time += deltaTime
	const duration = state.Duration
	const legTime = duration + state.PauseDuration
	const cycleTime = state.Time % (2 * legTime)
	const ascending = cycleTime < legTime
	const from = if state.Time < duration then 0 elseif ascending then -state.Depth else state.Height
	const to = if ascending then state.Height else -state.Depth
	const alpha = math.clamp(
		TweenService:GetValue(
			math.min(cycleTime % legTime, duration) / duration,
			state.EasingStyle,
			Config.EasingDirection
		),
		0,
		1
	)
	state.Offset = from * (1 - alpha) + to * alpha

	const position = state.Center / Config.AxisNoiseStuds
	const time = state.Time * Config.AxisTimeScale
	const yaw = math.noise(position.X, position.Y, position.Z + time) * 2 * math.pi
	-- Different coordinate planes keep yaw and pitch from following the same noise channel.
	const pitch = math.noise(position.Z, position.X + time, position.Y) * math.pi
	const axis = Vector3.new(
		math.cos(pitch) * math.cos(yaw),
		math.sin(pitch),
		math.cos(pitch) * math.sin(yaw)
	)
	state.Rotation *= CFrame.fromAxisAngle(axis, Config.RotationSpeed * deltaTime)
	self.instance:PivotTo(CFrame.new(self:GetPosition()) * state.Rotation * state.FromCenter)
	state.Moved = true
end

function Levitating:Destroy(): ()
	if self.Destroyed then return end
	self.Destroyed = true
	self:Restore()
	self.State = nil
	self.Cleaner:Destroy()
end

return Levitating
