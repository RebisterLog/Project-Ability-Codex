const fs = require("@lune/fs")
const luau = require("@lune/luau")
const roblox = require("@lune/roblox")
const CFrame = roblox.CFrame
const Vector3 = roblox.Vector3
const Enum = roblox.Enum

assert(
	fs.isFile("src/client/services/LevitationService.luau"),
	"Levitation implementation is missing"
)
assert(fs.isFile("src/client/components/Levitating.luau"), "Levitating component is missing")

local function loadModule(path: string, environment: any): any
	return luau.load(fs.readFile(path), { debugName = path, environment = environment })()
end

const Config = loadModule("src/shared/configs/Levitating.luau", { Enum = Enum })
const HistoricalConfig = table.clone(Config)
HistoricalConfig.Radius = 150
HistoricalConfig.CandidateInterval = 0.25
HistoricalConfig.DurationVariation = 0.1
HistoricalConfig.PauseDuration = 0
HistoricalConfig.EasingStyle = Enum.EasingStyle.Exponential
HistoricalConfig.EasingDirection = Enum.EasingDirection.Out
HistoricalConfig.RotationSpeed = math.rad(1)
table.freeze(HistoricalConfig)

const signal = loadModule("src/shared/packages/Crane/packages/Signal.luau", {
	script = {
		GetAttribute = function(): nil
			return nil
		end,
	},
	task = {
		spawn = function(thread: thread, ...: any)
			const ok, message = coroutine.resume(thread, ...)
			assert(ok, tostring(message))
		end,
	},
})

local function connectionCount(event: any): number
	local count = 0
	local connection = event.Tail
	while connection do
		count += 1
		connection = connection.Next
	end
	return count
end

local function assertPose(actual: CFrame, expected: CFrame, message: string)
	const values = { actual:GetComponents() }
	for index, value in { expected:GetComponents() } do
		assert(math.abs(values[index] - value) < 0.00003, message)
	end
end

local function fixture(config: any?, samples: { number }?): any
	const added, removed, heartbeat = signal(), signal(), signal()
	const tagged = {}
	const world = { CurrentCamera = { CFrame = CFrame.new(0, 5, 0) } }
	const state = {
		Now = 0,
		World = world,
		Added = added,
		Removed = removed,
		Heartbeat = heartbeat,
		RandomSamples = 0,
	}
	const collection = {}
	function collection:GetInstanceAddedSignal(tag: string): any
		assert(tag == "Levitating")
		return added
	end
	function collection:GetInstanceRemovedSignal(tag: string): any
		assert(tag == "Levitating")
		return removed
	end
	function collection:GetTagged(tag: string): { any }
		assert(tag == "Levitating")
		const instances = {}
		for instance in tagged do
			table.insert(instances, instance)
		end
		return instances
	end
	const runService = {
		Heartbeat = heartbeat,
		IsServer = function(): boolean
			return false
		end,
	}
	const utils = { Log = function() end }
	const globals = {}
	const modules = {
		Utils = utils,
		Packets = { packets = {}, queries = {} },
		Buttler = loadModule("src/shared/packages/Crane/packages/Buttler.luau", {
			game = {
				GetService = function(): any
					return {}
				end,
			},
		}),
		CacheTab = {},
		Signal = signal,
	}
	modules.Janitor = loadModule("src/shared/packages/Crane/packages/Janitor/init.luau", {
		script = { Promise = {} },
		require = function(): any
			return {}
		end,
	})
	modules.Component = loadModule("src/shared/packages/Crane/Component.luau", {
		script = { Parent = { packages = { Signal = "Signal" }, Utils = "Utils" } },
		require = function(name: string): any
			return modules[name]
		end,
		_G = globals,
	})
	modules.Service = loadModule("src/shared/packages/Crane/Service.luau", {
		script = { Parent = { Utils = "Utils" } },
		require = function(name: string): any
			return modules[name]
		end,
		_G = globals,
	})
	local nextId = 0
	const crane = loadModule("src/shared/packages/Crane/init.luau", {
		script = {
			Component = "Component",
			Service = "Service",
			Utils = "Utils",
			Packets = "Packets",
			packages = {
				Buttler = "Buttler",
				CacheTab = "CacheTab",
				Janitor = "Janitor",
				Signal = "Signal",
			},
		},
		game = {
			GetService = function(self: any, name: string): any
				if name == "CollectionService" then return collection end
				if name == "RunService" then return runService end
				assert(name == "HttpService")
				return {
					GenerateGUID = function(): string
						nextId += 1
						return tostring(nextId)
					end,
				}
			end,
		},
		require = function(name: string): any
			return modules[name]
		end,
		_G = globals,
	})
	const tweenService = {}
	function tweenService:GetValue(alpha: number, style: any, direction: any): number
		if style == Enum.EasingStyle.Linear then return alpha end
		if style == Enum.EasingStyle.Quad and direction == Enum.EasingDirection.In then
			return alpha ^ 2
		end
		if style == Enum.EasingStyle.Sine and direction == Enum.EasingDirection.InOut then
			return (1 - math.cos(math.pi * alpha)) / 2
		end
		if style == Enum.EasingStyle.Back and direction == Enum.EasingDirection.In then
			return 2.70158 * alpha ^ 3 - 1.70158 * alpha ^ 2
		end
		assert(direction == Enum.EasingDirection.Out, "vertical easing must use Out")
		if style == Enum.EasingStyle.Back then
			const shifted = alpha - 1
			return 1 + 2.70158 * shifted ^ 3 + 1.70158 * shifted ^ 2
		end
		if style == Enum.EasingStyle.Elastic then
			if alpha == 0 or alpha == 1 then return alpha end
			return 1 + 2 ^ (-10 * alpha) * math.sin((alpha * 10 - 0.75) * (2 * math.pi / 3))
		end
		assert(style == Enum.EasingStyle.Exponential, "invalid easing did not fall back")
		return if alpha == 1 then 1 else 1 - 2 ^ (-10 * alpha)
	end
	const environment = {
		game = {
			GetService = function(self: any, name: string): any
				if name == "CollectionService" then return collection end
				if name == "RunService" then return runService end
				if name == "Workspace" then return world end
				if name == "TweenService" then return tweenService end
				assert(name == "ReplicatedStorage")
				return {
					shared = {
						packages = { Crane = crane },
						configs = { Levitating = config or HistoricalConfig },
					},
				}
			end,
		},
		require = function(module: any): any
			return module
		end,
		CFrame = CFrame,
		Vector3 = Vector3,
		Enum = Enum,
		Random = {
			new = function(): any
				return {
					NextNumber = function(self: any, minimum: number, maximum: number): number
						state.RandomSamples += 1
						const sample = if samples then samples[state.RandomSamples] else 0.5
						assert(sample ~= nil, "unexpected duration resample")
						return minimum + (maximum - minimum) * sample
					end,
				}
			end,
		},
		os = {
			clock = function(): number
				return state.Now
			end,
		},
	}
	state.Service = loadModule("src/client/services/LevitationService.luau", environment)
	loadModule("src/client/components/Levitating.luau", environment)
	state.Crane = crane
	function state:Object(className: string, center: CFrame?, offset: CFrame?): any
		const geometry = center or CFrame.new(0, 5, 0)
		const pivotOffset = offset or CFrame.new(4, 2, -3) * CFrame.Angles(0.2, 0.5, -0.3)
		const object = {
			ClassName = className,
			Pose = geometry * pivotOffset,
			CFrame = geometry,
			FromPivot = pivotOffset:Inverse(),
			Parent = world,
			Attributes = {},
			Destroying = signal(),
			AncestryChecks = 0,
			Writes = 0,
			Anchored = true,
		}
		function object:IsA(name: string): boolean
			return name == self.ClassName or (name == "BasePart" and self.ClassName == "Part")
		end
		function object:IsDescendantOf(ancestor: any): boolean
			self.AncestryChecks += 1
			return self.Parent == ancestor
		end
		function object:GetAttribute(name: string): any
			return self.Attributes[name]
		end
		function object:SetAttribute(name: string, value: any)
			self.Attributes[name] = value
		end
		function object:GetFullName(): string
			return "Workspace.LevitatingFixture"
		end
		function object:GetPivot(): CFrame
			return self.Pose
		end
		function object:GetBoundingBox(): (CFrame, Vector3)
			assert(self.ClassName == "Model")
			return self.Pose * self.FromPivot, Vector3.new(4, 6, 2)
		end
		function object:PivotTo(pose: CFrame)
			self.Pose = pose
			self.CFrame = pose * self.FromPivot
			self.Writes += 1
		end
		function object:Destroy()
			self.Destroying:Fire()
			self.Destroying:DisconnectAll()
			self.Parent = nil
		end
		return object
	end
	function state:AddTag(object: any)
		if tagged[object] then return end
		tagged[object] = true
		added:Fire(object)
	end
	function state:RemoveTag(object: any)
		if not tagged[object] then return end
		tagged[object] = nil
		removed:Fire(object)
	end
	function state:Start()
		crane:Start()
	end
	function state:Step(delta: number)
		self.Now += delta
		heartbeat:Fire(delta)
	end
	return state
end

const tests = {}
local function test(name: string, body: () -> ())
	table.insert(tests, { name, body })
end

test("explicit Back In retains its clamped initial dwell", function()
	const config = table.clone(HistoricalConfig)
	config.EasingStyle = Enum.EasingStyle.Back
	config.EasingDirection = Enum.EasingDirection.In
	const f = fixture(config)
	const object = f:Object("Part")
	f:AddTag(object)
	f:Start()
	local flatSamples = 0
	for sample = 1, 40 do
		f:Step(config.Duration / 40)
		const offset = f.Crane:GetComponent("Levitating", object).State.Offset
		if offset == 0 then
			flatSamples += 1
		end
		assert(offset >= 0 and offset <= config.MaxHeight, "Back In exceeded the first leg bounds")
	end
	assert(flatSamples == 25, "explicit Back In no longer preserves its clamp dwell")
end)

test("default Sine InOut has no sampled dwell on the authored ascent or repeated legs", function()
	assert(Config.EasingStyle == Enum.EasingStyle.Sine, "default easing must remove clamp dwell")
	assert(
		Config.EasingDirection == Enum.EasingDirection.InOut,
		"default easing must turn smoothly"
	)
	assert(Config.PauseDuration == 0, "default endpoint pause must be disabled")
	for _, className in { "Model", "Part" } do
		const f = fixture(Config)
		const object = f:Object(className)
		const rest = object:GetPivot()
		object.Attributes.LevitatingMaxHeight = 3
		object.Attributes.LevitatingMaxDepth = 2
		f:AddTag(object)
		f:Start()
		f:Step(0)
		assertPose(object:GetPivot(), rest, "default activation jumped from the authored pose")
		const state = f.Crane:GetComponent("Levitating", object).State
		for leg = 1, 5 do
			local previous = state.Offset
			for sample = 1, 128 do
				f:Step(state.Duration / 128)
				assert(
					if leg % 2 == 1 then state.Offset > previous else state.Offset < previous,
					`{className} default leg {leg} sample {sample} stopped or reversed`
				)
				previous = state.Offset
			end
			assert(
				math.abs(state.Offset - (if leg % 2 == 1 then 3 else -2)) < 0.000001,
				"default easing missed an endpoint"
			)
		end
	end
end)

test("zero and positive endpoint pauses preserve first and repeated leg boundaries", function()
	for _, className in { "Model", "Part" } do
		for _, pause in { 0, 0.75 } do
			const config = table.clone(HistoricalConfig)
			config.Duration = 2
			config.PauseDuration = pause
			config.EasingStyle = Enum.EasingStyle.Linear
			const f = fixture(config)
			const object = f:Object(className)
			const rest = object:GetPivot()
			object.Attributes.LevitatingMaxHeight = 3
			object.Attributes.LevitatingMaxDepth = 2
			f:AddTag(object)
			f:Start()
			f:Step(0)
			assertPose(object:GetPivot(), rest, "endpoint pauses added an initial offset")
			const state = f.Crane:GetComponent("Levitating", object).State
			const cycle = 4 + 2 * pause
			for _, sample in
				{
					{ 0.125, 0.1875 },
					{ 1, 1.5 },
					{ 1.875, 2.8125 },
					{ 2, 3 },
					{ 2 + pause / 2, 3 },
					{ 2 + pause, 3 },
					{ 2.125 + pause, 2.6875 },
					{ 3 + pause, 0.5 },
					{ 3.875 + pause, -1.6875 },
					{ 4 + pause, -2 },
					{ 4 + 1.5 * pause, -2 },
					{ cycle, -2 },
					{ cycle + 0.125, -1.6875 },
					{ cycle + 1, 0.5 },
					{ cycle + 1.875, 2.6875 },
					{ cycle + 2, 3 },
					{ cycle + 2 + pause / 2, 3 },
					{ cycle + 2 + pause, 3 },
					{ cycle + 2.125 + pause, 2.6875 },
					{ 1000 * cycle + 2 + pause / 2, 3 },
					{ 1000 * cycle + 3 + pause, 0.5 },
					{ 1000 * cycle + 4 + 1.5 * pause, -2 },
					{ 98765 * cycle + 1, 0.5 },
				}
			do
				f:Step(sample[1] - state.Time)
				assert(
					math.abs(state.Offset - sample[2]) < 0.000001,
					`{className} pause {pause} at {sample[1]}s: {state.Offset}, expected {sample[2]}`
				)
			end
			assert(f.RandomSamples == 1, "pause cycles resampled the duration multiplier")
		end
	end
end)

test("finite nonnegative pause attributes override the configured fallback", function()
	for _, case in
		{
			{ {}, 0.75 },
			{ { LevitatingPauseDuration = 0 }, 0 },
			{ { LevitatingPauseDuration = 0.25 }, 0.25 },
			{ { LevitatingPauseDuration = -1 }, 0.75 },
			{ { LevitatingPauseDuration = 0 / 0 }, 0.75 },
			{ { LevitatingPauseDuration = math.huge }, 0.75 },
			{ { LevitatingPauseDuration = -math.huge }, 0.75 },
			{ { LevitatingPauseDuration = "0.25" }, 0.75 },
			{ { LevitatingPauseDuration = false }, 0.75 },
		}
	do
		const config = table.clone(HistoricalConfig)
		config.PauseDuration = 0.75
		config.EasingStyle = Enum.EasingStyle.Linear
		const f = fixture(config)
		const object = f:Object("Part")
		object.Attributes = case[1]
		f:AddTag(object)
		f:Start()
		f:Step(0)
		const state = f.Crane:GetComponent("Levitating", object).State
		assert(state.PauseDuration == case[2], "pause attribute validation or precedence failed")
		f:Step(4.5)
		const expected = if case[2] == 0 then 0.75 elseif case[2] == 0.25 then 0.875 else 1
		assert(
			math.abs(state.Offset - expected) < 0.000001,
			"validated pause did not affect motion"
		)
	end
end)

test("duration variation changes travel time without randomizing endpoint pauses", function()
	for _, sample in { 0, 1 } do
		for _, custom in { false, true } do
			const config = table.clone(Config)
			config.PauseDuration = 0.75
			config.EasingStyle = Enum.EasingStyle.Linear
			const f = fixture(config, { sample })
			const object = f:Object("Part")
			if custom then object.Attributes.LevitatingDuration = 2 end
			f:AddTag(object)
			f:Start()
			f:Step(0)
			const state = f.Crane:GetComponent("Levitating", object).State
			const base = if custom then 2 else Config.Duration
			const multiplier = if sample == 0
				then 1 - Config.DurationVariation
				else 1 + Config.DurationVariation
			assert(state.Duration == base * multiplier, "pause changed the effective duration")
			assert(state.PauseDuration == 0.75, "pause was randomized with travel duration")
			f:Step(state.Duration)
			assert(state.Offset == 1, "randomized ascent missed its endpoint")
			f:Step(0.375)
			assert(state.Offset == 1, "upper pause ended early")
			f:Step(0.375)
			assert(state.Offset == 1, "upper pause duration changed")
			f:Step(state.Duration / 2)
			assert(math.abs(state.Offset) < 0.000001, "pause changed randomized descent timing")
			f:Step(state.Duration / 2)
			assert(state.Offset == -1, "randomized descent missed its endpoint")
			f:Step(0.375)
			assert(state.Offset == -1, "lower pause ended early")
			f:Step(0.375)
			assert(state.Offset == -1, "lower pause duration changed")
			f:Step(state.Duration / 2)
			assert(math.abs(state.Offset) < 0.000001, "pause changed randomized repeat timing")
			assert(f.RandomSamples == 1, "endpoint holds resampled duration")
		end
	end
end)

test("rotation continues at the configured speed during upper and lower pauses", function()
	for _, className in { "Model", "Part" } do
		const config = table.clone(Config)
		config.PauseDuration = 1
		config.EasingStyle = Enum.EasingStyle.Linear
		const f = fixture(config)
		const object = f:Object(className)
		f:AddTag(object)
		f:Start()
		f:Step(0)
		const state = f.Crane:GetComponent("Levitating", object).State
		for _, endpoint in { config.MaxHeight, -config.MaxDepth } do
			f:Step(state.Duration)
			const position = object.CFrame.Position
			for sample = 1, 2 do
				const rotation = state.Rotation
				f:Step(0.5)
				assert(
					state.Offset == endpoint,
					"vertical position changed during an endpoint pause"
				)
				assert(
					(object.CFrame.Position - position).Magnitude < 0.00003,
					"rotation displaced the geometry during a pause"
				)
				const axis, angle = (rotation:Inverse() * state.Rotation):ToAxisAngle()
				assert(
					math.abs(angle - config.RotationSpeed * 0.5) < 0.00001,
					"endpoint pause stopped or changed rotation speed"
				)
			end
		end
	end
end)

test("camera culling and camera absence exclude elapsed time from endpoint pauses", function()
	for _, pauseAt in { 2.25, 5.25 } do
		const config = table.clone(HistoricalConfig)
		config.Duration = 2
		config.PauseDuration = 1
		config.EasingStyle = Enum.EasingStyle.Linear
		const f, reference = fixture(config), fixture(config)
		const object, expected = f:Object("Part"), reference:Object("Part")
		f:AddTag(object)
		reference:AddTag(expected)
		f:Start()
		reference:Start()
		f:Step(pauseAt)
		reference:Step(pauseAt)
		const state = f.Crane:GetComponent("Levitating", object).State
		const pose, offset = object:GetPivot(), state.Offset
		f.World.CurrentCamera = { CFrame = CFrame.new(1000, 5, 0) }
		f:Step(10)
		f.World.CurrentCamera = nil
		f:Step(10)
		assert(state.Time == pauseAt and state.Offset == offset, "camera pause advanced hold time")
		assertPose(object:GetPivot(), pose, "camera pause changed the held pose or rotation")
		f.World.CurrentCamera = { CFrame = CFrame.new(0, 5, 0) }
		for step = 1, 2 do
			f:Step(0.5)
			reference:Step(0.5)
			assertPose(object:GetPivot(), expected:GetPivot(), "resume consumed camera-paused time")
			assert(
				if step == 1 then state.Offset == offset else state.Offset ~= offset,
				"resumed endpoint pause ended at the wrong active time"
			)
		end
	end
end)

test("native construction leaves signals and registry retirement to Crane", function()
	const f = fixture()
	assert(
		rawget(f.Crane.Components.Levitating, "Instantiate") == nil,
		"Levitating overrides Crane construction"
	)
	const object = f:Object("Model")
	const rest = object:GetPivot()
	f:Start()
	const component = f.Crane:AddComponent(object, "Levitating")
	local destructions = 0
	component.Destroying:Connect(function()
		destructions += 1
	end)
	f:Step(0.3)
	component:Destroy()
	component:Destroy()
	assert(destructions == 0, "feature cleanup fired Crane's instance-destruction signal")
	assert(
		component.State == nil and not component.Cleaner:IsAlive(),
		"feature resources survived cleanup"
	)
	assertPose(object:GetPivot(), rest, "feature cleanup did not restore decoration")
	assert(
		f.Crane:GetComponent("Levitating", object) == component,
		"feature cleanup changed Crane's registry"
	)
	const writes = object.Writes
	f:Step(0.3)
	assert(
		object.Writes == writes and not component:Refresh(),
		"destroyed decoration received a stale update"
	)
	f.Crane:RemoveComponent(object, "Levitating")
	object:Destroy()
	object:Destroy()
	assert(destructions == 1, "native instance destruction did not fire exactly once")
	assert(
		#f.Crane:GetAllComponents("Levitating") == 0,
		"native destruction retained a Crane owner"
	)
end)

test(
	"service shutdown removes the current owner through Crane without firing native signals",
	function()
		const f = fixture()
		const object = f:Object("Model")
		const rest = object:GetPivot()
		f:AddTag(object)
		f:Start()
		f:Step(0.3)
		const retired = f.Crane:GetComponent("Levitating", object)
		local destructions = 0
		retired.Destroying:Connect(function()
			destructions += 1
		end)
		object:SetAttribute("CraneComponentIdCLIENT", nil)
		f.Added:Fire(object)
		const owner = f.Crane:GetComponent("Levitating", object)
		owner.Destroying:Connect(function()
			destructions += 1
		end)
		f.Service:Destroy()
		f.Service:Destroy()
		assert(
			f.Crane:GetComponent("Levitating", object) == nil,
			"shutdown retained the current Crane owner"
		)
		assert(owner.State == nil and retired.State == nil, "shutdown retained animation state")
		assert(destructions == 0, "shutdown fired Crane's native instance signals")
		assertPose(object:GetPivot(), rest, "shutdown did not restore decoration")
		object:Destroy()
		object:Destroy()
		assert(destructions == 2, "native destruction did not fire once for each constructed owner")
		assert(
			#f.Crane:GetAllComponents("Levitating") == 0,
			"native destruction retained old registry entries"
		)
		const late = f:Object("Part")
		f:AddTag(late)
		assert(
			f.Crane:GetComponent("Levitating", late) == nil,
			"shutdown retained a late component"
		)
		assert(connectionCount(f.Removed) == 0, "shutdown retained component tag listeners")
	end
)

test("injected shared config controls defaults, motion and candidate selection", function()
	const current = fixture(Config)
	const currentObject = current:Object("Part")
	current:AddTag(currentObject)
	current:Start()
	current:Step(0.25)
	const currentState = current.Crane:GetComponent("Levitating", currentObject).State
	assert(currentState.Duration == Config.Duration, "current duration default was ignored")
	assert(currentState.PauseDuration == Config.PauseDuration, "current pause default was ignored")
	assert(currentState.EasingStyle == Config.EasingStyle, "current easing default was ignored")
	const currentAxis, currentAngle = currentState.Rotation:ToAxisAngle()
	assert(
		math.abs(currentAngle - Config.RotationSpeed * 0.25) < 0.0001,
		"current rotation speed was ignored"
	)
	const currentWrites = currentObject.Writes
	current.World.CurrentCamera = {
		CFrame = CFrame.new(currentObject.CFrame.Position + Vector3.new(Config.Radius, 0, 0)),
	}
	current:Step(0)
	assert(currentObject.Writes == currentWrites + 1, "current radius boundary was ignored")
	current.World.CurrentCamera = {
		CFrame = CFrame.new(currentObject.CFrame.Position + Vector3.new(Config.Radius + 1, 0, 0)),
	}
	current:Step(0.01)
	assert(currentObject.Writes == currentWrites + 1, "current radius culling was ignored")
	const config = table.clone(Config)
	config.Radius = 12
	config.CandidateInterval = 0.75
	config.MaxHeight = 3
	config.MaxDepth = 2
	config.Duration = 2
	config.EasingStyle = Enum.EasingStyle.Quad
	config.EasingDirection = Enum.EasingDirection.In
	config.RotationSpeed = math.rad(12)
	config.AxisNoiseStuds = 17
	config.AxisTimeScale = 0.4
	table.freeze(config)
	const f = fixture(config)
	const object, invalid, custom = f:Object("Part"), f:Object("Part"), f:Object("Part")
	invalid.Attributes = {
		LevitatingMaxHeight = -1,
		LevitatingMaxDepth = "invalid",
		LevitatingDuration = 0,
		LevitatingEasingStyle = "invalid",
	}
	custom.Attributes = {
		LevitatingMaxHeight = 7,
		LevitatingMaxDepth = 5,
		LevitatingDuration = 4,
		LevitatingEasingStyle = "Linear",
	}
	const distant = f:Object("Part", CFrame.new(13, 5, 0))
	for _, target in { object, invalid, custom, distant } do
		f:AddTag(target)
	end
	f:Start()
	f:Step(0)
	const later = f:Object("Part")
	f:AddTag(later)
	f:Step(0.5)
	assert(later.Writes == 0, "candidate refresh ignored the configured interval")
	assert(distant.Writes == 0, "candidate selection ignored the configured radius")
	const axis, angle = f.Crane:GetComponent("Levitating", object).State.Rotation:ToAxisAngle()
	assert(math.abs(angle - math.rad(6)) < 0.0001, "configured rotation speed was ignored")
	for _, field in { "AxisNoiseStuds", "AxisTimeScale" } do
		const alternate = table.clone(config)
		alternate[field] = Config[field]
		const reference = fixture(table.freeze(alternate))
		const target = reference:Object("Part")
		reference:AddTag(target)
		reference:Start()
		reference:Step(0.5)
		const otherAxis =
			reference.Crane:GetComponent("Levitating", target).State.Rotation:ToAxisAngle()
		assert(
			axis:Dot(otherAxis) < math.cos(math.rad(1)),
			`{field} did not affect the rotation axis`
		)
	end
	f:Step(0.25)
	assert(later.Writes == 1, "candidate refresh missed the configured deadline")
	f:Step(0.25)
	for _, target in { object, invalid } do
		assert(
			math.abs(target.CFrame.Position.Y - 5.75) < 0.0001,
			"configured height, duration or easing fallback was ignored"
		)
	end
	assert(math.abs(custom.CFrame.Position.Y - 6.75) < 0.0001, "instance overrides lost precedence")
	f:Step(1)
	for _, target in { object, invalid } do
		assert(
			math.abs(target.CFrame.Position.Y - 8) < 0.0001,
			"configured upper endpoint was ignored"
		)
	end
	f:Step(2)
	for _, target in { object, invalid } do
		assert(
			math.abs(target.CFrame.Position.Y - 3) < 0.0001,
			"configured depth fallback was ignored"
		)
	end
	assert(
		math.abs(custom.CFrame.Position.Y - 12) < 0.0001,
		"instance duration override was ignored"
	)
	const writes = object.Writes
	f.World.CurrentCamera = { CFrame = CFrame.new(object.CFrame.Position + Vector3.new(13, 0, 0)) }
	f:Step(0.01)
	assert(object.Writes == writes, "frame culling ignored the configured radius")
end)

test(
	"rotation varies coherently in position without projecting distinct positions onto one seed",
	function()
		const f = fixture()
		const origin = f:Object("Part", CFrame.new())
		const nearby = f:Object("Part", CFrame.new(0.1, 0, 0))
		const distinct = f:Object("Part", CFrame.new(23, -17, 0))
		for _, object in { origin, nearby, distinct } do
			object.Attributes.LevitatingMaxHeight = 0
			object.Attributes.LevitatingMaxDepth = 0
			f:AddTag(object)
		end
		f:Start()
		for frame = 1, 120 do
			f:Step(1 / 60)
		end
		const originAxis = origin.CFrame.Rotation:ToAxisAngle()
		const nearbyAxis = nearby.CFrame.Rotation:ToAxisAngle()
		const distinctAxis = distinct.CFrame.Rotation:ToAxisAngle()
		assert(
			originAxis:Dot(nearbyAxis) > math.cos(math.rad(5)),
			"nearby positions lost axis coherence"
		)
		assert(
			originAxis:Dot(distinctAxis) < math.cos(math.rad(1)),
			"distinct positions collapsed onto one rotation axis"
		)
	end
)

test("service discovers initial and later components through Crane", function()
	const f = fixture()
	const initial, later = f:Object("Model"), f:Object("Part")
	f:AddTag(initial)
	f:Start()
	f:Step(0.3)
	assert(initial.Writes == 1, "initial tag did not animate exactly once")
	const component = f.Crane:AddComponent(later, "Levitating")
	local destructions = 0
	component.Destroying:Connect(function()
		destructions += 1
	end)
	f:Step(0.3)
	assert(
		initial.Writes == 2 and later.Writes == 1,
		"Crane component discovery missed or duplicated animation"
	)
	assert(
		component.State.Rest ~= nil and component.State.Time == 0.3,
		"component did not own animation state"
	)
	assert(component.Cleaner:IsAlive(), "component did not own a live Cleaner")
	assert(f.Service.Cleaner:IsAlive(), "service did not own a live Cleaner")
	const rest = component.State.Rest
	f.Crane:RemoveComponent(later, "Levitating")
	component:Destroy()
	assert(destructions == 0, "early cleanup fired Crane's instance-destruction signal")
	assertPose(later:GetPivot(), rest, "Crane removal did not restore the original pivot")
	assert(not component.Cleaner:IsAlive(), "Crane removal did not destroy the component Cleaner")
	const writes = later.Writes
	f:Step(0.3)
	assert(later.Writes == writes, "removed component remained in the shared update")
	later:Destroy()
	component:Destroy()
	assert(destructions == 1, "native instance destruction did not fire exactly once")
end)

test("services leave tag discovery and removal to Crane and its components", function()
	const f = fixture()
	f:Start()
	assert(connectionCount(f.Added) == 1, "service independently subscribed to tag additions")
	assert(connectionCount(f.Removed) == 0, "service independently subscribed to tag removal")
	const object = f:Object("Part")
	f:AddTag(object)
	f:Step(0.3)
	assert(object.Writes == 1, "Crane-created component was not discovered")
	f:RemoveTag(object)
	assert(connectionCount(f.Removed) == 0, "component cleanup retained its tag-removal bridge")
end)

test("rolling rotation stays near one degree per second on smooth changing axes", function()
	for _, className in { "Model", "Part" } do
		for _, position in
			{
				Vector3.zero,
				Vector3.new(0, 5, 0),
				Vector3.new(12, -7, 31),
				Vector3.new(-53.25, 18.5, 9.75),
			}
		do
			const f = fixture()
			const object = f:Object(className, CFrame.new(position) * CFrame.Angles(0.3, -0.2, 0.4))
			object.Attributes.LevitatingMaxHeight = 0
			object.Attributes.LevitatingMaxDepth = 0
			f.World.CurrentCamera = { CFrame = CFrame.new(position) }
			f:AddTag(object)
			f:Start()
			f:Step(0)
			const rotations = { object.CFrame.Rotation }
			local firstAxis: Vector3? = nil
			local previousAxis: Vector3? = nil
			local changedAxis = false
			for frame = 1, 600 do
				f:Step(1 / 60)
				const rotation = object.CFrame.Rotation
				table.insert(rotations, rotation)
				if frame < 60 or frame % 15 ~= 0 then continue end
				const axis, angle = (rotations[frame - 59]:Inverse() * rotation):ToAxisAngle()
				const speed = math.deg(angle)
				assert(
					speed >= 0.9 and speed <= 1.1,
					`{className} at {position}, {frame / 60}s: rolling speed {speed} deg/s, expected near 1`
				)
				if previousAxis then
					assert(
						axis:Dot(previousAxis) > math.cos(math.rad(10)),
						`{className} at {position}: rotation axis jumped between rolling samples`
					)
				end
				if firstAxis == nil then firstAxis = axis end
				if frame >= 300 and axis:Dot(firstAxis) < math.cos(math.rad(5)) then
					changedAxis = true
				end
				previousAxis = axis
			end
			assert(
				changedAxis,
				`{className} at {position}: axis did not change over five to ten seconds`
			)
		end
	end
end)

test("Model and BasePart rotate slowly about geometry despite offset authored pivots", function()
	for _, className in { "Model", "Part" } do
		const f = fixture()
		const object = f:Object(className)
		const rest = object:GetPivot()
		object.Attributes.LevitatingMaxHeight = 0
		object.Attributes.LevitatingMaxDepth = 0
		f:AddTag(object)
		f:Start()
		f:Step(0)
		assertPose(object:GetPivot(), rest, "registration jumped from the authored pose")
		for frame = 1, 120 do
			f:Step(1 / 60)
		end
		const firstRotation = object.CFrame.Rotation
		const axis, angle = firstRotation:ToAxisAngle()
		assert(angle > 0.00001 and angle < math.rad(2), "rotation was absent or too fast")
		for frame = 1, 1800 do
			f:Step(1 / 60)
		end
		assert(
			(object.CFrame.Position - Vector3.new(0, 5, 0)).Magnitude < 0.0001,
			"geometry orbited the authored pivot"
		)
		const laterAxis = object.CFrame.Rotation:ToAxisAngle()
		assert(axis:Cross(laterAxis).Magnitude > 0.01, "rotation stayed on a fixed axis")
		assert(object.Anchored, "animation changed anchoring")
		object.Destroying:Fire()
		assertPose(object:GetPivot(), rest, "destruction failed to restore the authored pivot")
	end
end)

test("four second vertical legs honor magnitudes, Exponential Out and valid Linear", function()
	for _, custom in { false, true } do
		const f = fixture()
		const object = f:Object("Model")
		if custom then
			object.Attributes.LevitatingMaxHeight = 3
			object.Attributes.LevitatingMaxDepth = 2
			object.Attributes.LevitatingEasingStyle = "Linear"
		end
		f:AddTag(object)
		f:Start()
		f:Step(2)
		assert(
			math.abs(object.CFrame.Position.Y - (if custom then 6.5 else 5.96875)) < 0.0001,
			"first leg ignored easing or magnitude"
		)
		f:Step(2)
		assert(
			math.abs(object.CFrame.Position.Y - (if custom then 8 else 6)) < 0.0001,
			"upper endpoint is wrong"
		)
		f:Step(4)
		assert(
			math.abs(object.CFrame.Position.Y - (if custom then 3 else 4)) < 0.0001,
			"lower endpoint is wrong"
		)
		f:Step(4)
		assert(
			math.abs(object.CFrame.Position.Y - (if custom then 8 else 6)) < 0.0001,
			"vertical loop did not repeat"
		)
	end
	for _, invalid in { -2, math.huge, -math.huge, 0 / 0, "1", false } do
		const f = fixture()
		const object = f:Object("Part")
		object.Attributes.LevitatingMaxHeight = invalid
		object.Attributes.LevitatingMaxDepth = invalid
		object.Attributes.LevitatingEasingStyle = "GetEnumItems"
		f:AddTag(object)
		f:Start()
		f:Step(4)
		assert(math.abs(object.CFrame.Position.Y - 6) < 0.0001, "invalid height did not default")
		f:Step(4)
		assert(math.abs(object.CFrame.Position.Y - 4) < 0.0001, "invalid depth did not default")
	end
end)

test("positive durations set the initial ascent and repeated vertical leg timing", function()
	for _, className in { "Model", "Part" } do
		for _, duration in { 2, 6, 0.5 } do
			const f = fixture()
			const object = f:Object(className)
			object.Attributes.LevitatingMaxHeight = 3
			object.Attributes.LevitatingMaxDepth = 2
			object.Attributes.LevitatingEasingStyle = "Linear"
			object.Attributes.LevitatingDuration = duration
			f:AddTag(object)
			f:Start()
			for leg = 1, 5 do
				f:Step(duration / 2)
				assert(
					math.abs(object.CFrame.Position.Y - (if leg == 1 then 6.5 else 5.5)) < 0.0001,
					`{className} duration {duration} leg {leg} has the wrong midpoint`
				)
				f:Step(duration / 2)
				assert(
					math.abs(object.CFrame.Position.Y - (if leg % 2 == 1 then 8 else 3)) < 0.0001,
					`{className} duration {duration} leg {leg} has the wrong endpoint`
				)
			end
		end
	end
end)

test("missing and invalid durations default to four seconds per vertical leg", function()
	for _, attributes in
		{
			{},
			{ LevitatingDuration = 0 },
			{ LevitatingDuration = -2 },
			{ LevitatingDuration = 0 / 0 },
			{ LevitatingDuration = math.huge },
			{ LevitatingDuration = -math.huge },
			{ LevitatingDuration = "2" },
			{ LevitatingDuration = false },
		}
	do
		const f = fixture()
		const object = f:Object("Model")
		object.Attributes = attributes
		object.Attributes.LevitatingEasingStyle = "Linear"
		f:AddTag(object)
		f:Start()
		f:Step(2)
		assert(
			math.abs(object.CFrame.Position.Y - 5.5) < 0.0001,
			"duration fallback midpoint is wrong"
		)
		f:Step(2)
		assert(math.abs(object.CFrame.Position.Y - 6) < 0.0001, "duration fallback upper is wrong")
		f:Step(4)
		assert(math.abs(object.CFrame.Position.Y - 4) < 0.0001, "duration fallback lower is wrong")
		f:Step(4)
		assert(math.abs(object.CFrame.Position.Y - 6) < 0.0001, "duration fallback did not repeat")
	end
end)

test("vertical duration leaves the rotation rate unchanged", function()
	const f = fixture()
	const reference = f:Object("Model")
	f:AddTag(reference)
	const objects = {}
	for _, duration in { 2, 6 } do
		const object = f:Object("Model")
		object.Attributes.LevitatingDuration = duration
		f:AddTag(object)
		table.insert(objects, object)
	end
	f:Start()
	for frame = 1, 480 do
		f:Step(1 / 60)
		for _, object in objects do
			assertPose(
				object.CFrame.Rotation,
				reference.CFrame.Rotation,
				"vertical duration changed rotation at equal elapsed time"
			)
		end
	end
end)

test("sampled Back and Elastic stay bounded on the initial ascent and repeated legs", function()
	const failures = {}
	for _, className in { "Model", "Part" } do
		for _, style in { "Back", "Elastic" } do
			const f = fixture()
			const object = f:Object(className)
			object.Attributes.LevitatingMaxHeight = 3
			object.Attributes.LevitatingMaxDepth = 2
			object.Attributes.LevitatingEasingStyle = style
			f:AddTag(object)
			f:Start()
			for leg = 1, 5 do
				local lowest, highest = math.huge, -math.huge
				for sample = 1, 64 do
					f:Step(1 / 16)
					const offset = object.CFrame.Position.Y - 5
					lowest = math.min(lowest, offset)
					highest = math.max(highest, offset)
				end
				if lowest < -2.0001 or highest > 3.0001 then
					table.insert(failures, `{style} {className} leg {leg}: [{lowest}, {highest}]`)
				end
				assert(
					math.abs(object.CFrame.Position.Y - (if leg % 2 == 1 then 8 else 3)) < 0.0001,
					`{style} {className} leg {leg} did not reach its endpoint`
				)
			end
		end
	end
	assert(#failures == 0, `vertical bounds exceeded: {table.concat(failures, "; ")}`)
end)

test(
	"150 stud culling and camera absence pause time and replacement resumes without a jump",
	function()
		const f, reference = fixture(), fixture()
		const object, expected = f:Object("Part"), reference:Object("Part")
		f:AddTag(object)
		reference:AddTag(expected)
		f:Start()
		reference:Start()
		f:Step(0.2)
		reference:Step(0.2)
		const paused = object:GetPivot()
		f.World.CurrentCamera =
			{ CFrame = CFrame.new(object.CFrame.Position + Vector3.new(151, 0, 0)) }
		f:Step(0.01)
		assertPose(object:GetPivot(), paused, "per-frame radius check allowed distant animation")
		f:Step(10)
		f.World.CurrentCamera = nil
		f:Step(10)
		assertPose(object:GetPivot(), paused, "camera culling reset the pose or advanced time")
		f.World.CurrentCamera = { CFrame = CFrame.new(0, 5, 0) }
		f:Step(0.3)
		reference:Step(0.3)
		assertPose(object:GetPivot(), expected:GetPivot(), "resume advanced through paused time")
	end
)

test("149/150/151 stud culling uses the current center and includes the boundary", function()
	for _, className in { "Model", "Part" } do
		for _, refresh in { false, true } do
			for _, distance in { 149, 150, 151 } do
				const f = fixture()
				const object = f:Object(className, CFrame.new(0, 5, 0), CFrame.new(4, 2, -3))
				object.Attributes.LevitatingMaxHeight = 3
				object.Attributes.LevitatingEasingStyle = "Linear"
				f:AddTag(object)
				f:Start()
				f:Step(2)
				const entry = f.Crane:GetComponent("Levitating", object).State
				assert(entry.Offset == 1.5, "boundary fixture did not move from its rest center")
				const center = entry.Center + Vector3.new(0, entry.Offset, 0)
				f.World.CurrentCamera =
					{ CFrame = CFrame.new(center + Vector3.new(distance, 0, 0)) }
				if refresh then f.Service.NextRefreshAt = 0 end
				const writes = object.Writes
				f:Step(1 / 16)
				assert(
					object.Writes == writes + (if distance <= 150 then 1 else 0),
					`{className} at {distance} studs failed {if refresh
						then "candidate refresh"
						else "frame culling"}`
				)
			end
		end
	end
end)

test("tag cycles restore the pose and replace owners despite native listener retention", function()
	const f = fixture()
	const object = f:Object("Model")
	const rest = object:GetPivot()
	f:AddTag(object)
	f:Start()
	const connections = connectionCount(object.Destroying)
	for cycle = 1, 10 do
		const component = f.Crane:GetComponent("Levitating", object)
		f:Step(0.3)
		f:RemoveTag(object)
		assert(component.State == nil, "tag removal retained animation state")
		assert(not component.Cleaner:IsAlive(), "tag removal retained component resources")
		assertPose(object:GetPivot(), rest, "tag removal did not restore the original pivot")
		assert(#f.Crane:GetAllComponents("Levitating") == 0, "tag removal retained a Crane owner")
		f:AddTag(object)
		assert(
			f.Crane:GetComponent("Levitating", object) ~= component,
			"tag cycle reused a retired owner"
		)
		const writes = object.Writes
		f:Step(0.3)
		assert(
			object.Writes == writes + 1 and #f.Service.Active == 1,
			"tag cycle duplicated animation"
		)
	end
	-- Native Crane keeps its private instance listener after early component removal.
	assert(
		connectionCount(object.Destroying) == connections + 10,
		"unexpected native listener retention"
	)
	assert(connectionCount(f.Heartbeat) == 1, "tag cycles duplicated the shared updater")
	object:Destroy()
	assertPose(object:GetPivot(), rest, "destruction failed to restore")
	assert(#f.Crane:GetAllComponents("Levitating") == 0, "destroyed component was retained")
	const writes = object.Writes
	object:Destroy()
	f:Step(0.3)
	assert(object.Writes == writes, "destroyed instance remained active")
end)

test("Workspace exit restores the pose and entry captures new placement and attributes", function()
	const f = fixture()
	const object = f:Object("Model")
	const rest = object:GetPivot()
	f:AddTag(object)
	f:Start()
	f:Step(0.3)
	object.Parent = nil
	f:Step(5)
	assertPose(object:GetPivot(), rest, "Workspace exit did not restore the original pivot")
	const placed = CFrame.new(20, 8, 0) * CFrame.Angles(0.1, 0.2, 0.3)
	object:PivotTo(placed)
	object.Attributes.LevitatingDuration = 2
	object.Attributes.LevitatingPauseDuration = 0.75
	object.Parent = f.World
	f:Step(0.3)
	const component = f.Crane:GetComponent("Levitating", object)
	assert(component.State.Duration == 2, "Workspace entry did not recapture attributes")
	assert(component.State.PauseDuration == 0.75, "Workspace entry did not recapture the pause")
	f:RemoveTag(object)
	assertPose(object:GetPivot(), placed, "Workspace entry did not capture the placed pivot")
end)

test("streaming ID resets restore component state despite retained native bookkeeping", function()
	for _, clearBeforeRemoval in { false, true } do
		const f = fixture()
		const object = f:Object("Model")
		object.Attributes.LevitatingMaxHeight = 0
		object.Attributes.LevitatingMaxDepth = 0
		const rest = object:GetPivot()
		f:AddTag(object)
		f:Start()
		for cycle = 1, 10 do
			f:Step(0.3)
			const retired = f.Crane:GetComponent("Levitating", object)
			const staleDestroy = object.Destroying.Head.Callback
			const nativeConnections = connectionCount(object.Destroying)
			object.Parent = nil
			if clearBeforeRemoval then object:SetAttribute("CraneComponentIdCLIENT", nil) end
			f.Removed:Fire(object)
			assertPose(object:GetPivot(), rest, "stream out did not restore the rest pose")
			assert(retired.State == nil, "stream out retained animation state")
			assert(not retired.Cleaner:IsAlive(), "stream out retained component resources")
			assert(
				#f.Crane:GetAllComponents("Levitating") == (if clearBeforeRemoval then 1 else 0),
				"unexpected native registry retention after ID loss"
			)
			-- Without the client ID, only Crane's eventual instance callback can clear its old record.
			assert(
				connectionCount(object.Destroying) == nativeConnections,
				"early cleanup changed Crane's private instance listeners"
			)
			object:SetAttribute("CraneComponentIdCLIENT", nil)
			object.Parent = f.World
			f.Added:Fire(object)
			const owner = f.Crane:GetComponent("Levitating", object)
			const state = owner.State
			assert(owner ~= retired, "stream in did not create a live owner")
			assert(
				#f.Crane:GetAllComponents("Levitating") == (if clearBeforeRemoval then 2 else 1),
				"stream in added unexpected native registry entries"
			)
			assert(
				connectionCount(object.Destroying) == nativeConnections + 1,
				"stream in added more than one native listener"
			)
			const writes = object.Writes
			f:Step(0.3)
			assert(object.Writes == writes + 1, "stream in did not animate exactly once")
			assert(#f.Service.Active == 1, "streaming duplicated active entries")
			staleDestroy()
			retired:Destroy()
			assert(owner.State == state, "stale destruction changed the live state")
			assert(
				f.Crane:GetComponent("Levitating", object) == owner,
				"stale destruction removed the live owner"
			)
			assert(
				#f.Crane:GetAllComponents("Levitating") == 1,
				"native callback retained its old registry entry"
			)
		end
		object:Destroy()
		assertPose(object:GetPivot(), rest, "actual destruction failed to restore the rest pose")
		assert(
			#f.Crane:GetAllComponents("Levitating") == 0,
			"actual destruction retained native components"
		)
		assert(connectionCount(f.Heartbeat) == 1, "streaming duplicated the shared updater")
	end
end)

test("client ID loss transfers state while native callbacks retain old registry entries", function()
	const f = fixture()
	const object = f:Object("Model")
	const rest = object:GetPivot()
	f:AddTag(object)
	f:Start()
	f:Step(0.3)
	const entry = f.Crane:GetComponent("Levitating", object).State
	const staleCallbacks = {}
	for cycle = 1, 3 do
		const retired = f.Crane:GetComponent("Levitating", object)
		table.insert(staleCallbacks, object.Destroying.Head.Callback)
		const pose = object:GetPivot()
		object:SetAttribute("CraneComponentIdCLIENT", nil)
		f.Added:Fire(object)
		const owner = f.Crane:GetComponent("Levitating", object)
		assert(owner ~= retired and owner.State == entry, "client ID loss reset animation state")
		assert(
			retired.State == nil and not retired.Cleaner:IsAlive(),
			"ID loss retained active component resources"
		)
		assert(
			#f.Crane:GetAllComponents("Levitating") == cycle + 1,
			"unexpected native ID-loss registry retention"
		)
		assert(
			connectionCount(object.Destroying) == cycle + 1,
			"ID loss added more than one native listener"
		)
		assertPose(object:GetPivot(), pose, "client ID loss reset the current pose")
		retired:Destroy()
		const writes = object.Writes
		f:Step(0.3)
		assert(
			object.Writes == writes + 1 and #f.Service.Active == 1,
			"ID loss duplicated animation"
		)
	end
	const owner = f.Crane:GetComponent("Levitating", object)
	for _, callback in staleCallbacks do
		callback()
	end
	assert(
		owner.State == entry and f.Crane:GetComponent("Levitating", object) == owner,
		"stale destruction changed the live owner"
	)
	assert(
		#f.Crane:GetAllComponents("Levitating") == 1,
		"native callbacks retained their old registry entries"
	)
	const writes = object.Writes
	f:Step(0.3)
	assert(object.Writes == writes + 1 and #f.Service.Active == 1, "ID loss duplicated animation")
	object:Destroy()
	assertPose(object:GetPivot(), rest, "actual destruction did not restore")
	assert(#f.Crane:GetAllComponents("Levitating") == 0, "destruction retained a Crane owner")
	assert(connectionCount(object.Destroying) == 0, "destruction retained its listener")
end)

test("distant candidates are throttled and shutdown restores through component cleanup", function()
	const f = fixture()
	const distant = f:Object("Part", CFrame.new(1000, 5, 0))
	const near = f:Object("Part")
	const unsupported = f:Object("Folder")
	const rest = near:GetPivot()
	for _, object in { near, distant, unsupported } do
		f:AddTag(object)
	end
	f:Start()
	f:Step(0.3)
	const checks = distant.AncestryChecks
	for frame = 1, 10 do
		f:Step(0.01)
	end
	assert(distant.AncestryChecks == checks, "distant instances were scanned each frame")
	assert(unsupported.Writes == 0, "unsupported instance was animated")
	assert(connectionCount(f.Heartbeat) == 1, "per-object frame connections were created")
	f.Service:Destroy()
	f.Service:Destroy()
	assertPose(near:GetPivot(), rest, "service shutdown did not restore the original pivot")
	assert(#f.Crane:GetAllComponents("Levitating") == 0, "service shutdown retained Crane owners")
	f:Step(0.3)
	assertPose(near:GetPivot(), rest, "service shutdown retained the updater")
	for _, object in { near, distant, unsupported } do
		object.Destroying:Fire()
	end
	assertPose(near:GetPivot(), rest, "component destruction failed to restore after shutdown")
	assert(#f.Service.Active == 0, "component cleanup retained animation")
	assert(connectionCount(f.Heartbeat) == 0, "service cleanup leaked Heartbeat")
	assert(connectionCount(f.Removed) == 0, "service subscribed to tag removal")
	assert(connectionCount(f.Added) == 1, "service subscribed to tag addition")
	const late = f:Object("Part")
	f:AddTag(late)
	f:Step(0.3)
	assert(
		late.Writes == 0 and #f.Crane:GetAllComponents("Levitating") == 0,
		"destroyed service reactivated"
	)
end)

test("each decoration samples one bounded rhythm without a phase or rotation change", function()
	for _, className in { "Model", "Part" } do
		const f = fixture(HistoricalConfig, { 0, 1 })
		f:Start()
		const fast, slow = f:Object(className), f:Object(className)
		const rest = fast:GetPivot()
		for _, object in { fast, slow } do
			object.Attributes.LevitatingEasingStyle = "Linear"
			f:AddTag(object)
		end
		const fastState = f.Crane:GetComponent("Levitating", fast).State
		const slowState = f.Crane:GetComponent("Levitating", slow).State
		assert(
			math.abs(fastState.Duration - HistoricalConfig.Duration * 0.9) < 0.000001,
			"low sample did not produce a duration 10% below the base"
		)
		assert(
			math.abs(slowState.Duration - HistoricalConfig.Duration * 1.1) < 0.000001,
			"high sample did not produce a duration 10% above the base"
		)
		assert(
			HistoricalConfig.DurationVariation == 0.1,
			"historical duration variation is not 10%"
		)
		f:Step(0)
		for _, object in { fast, slow } do
			assertPose(object:GetPivot(), rest, "duration variation jumped from the authored pose")
		end
		assert(fastState.Time == 0 and slowState.Time == 0, "duration variation randomized phase")
		f:Step(fastState.Duration / 2)
		assert(math.abs(fastState.Offset - 0.5) < 0.0001, "fast initial ascent lost its timing")
		assert(slowState.Offset < fastState.Offset - 0.05, "distinct samples stayed synchronized")
		for frame = 1, 600 do
			f:Step(1 / 60)
			for _, state in { fastState, slowState } do
				assert(
					state.Duration >= HistoricalConfig.Duration * 0.9,
					"duration fell below its lower bound"
				)
				assert(
					state.Duration <= HistoricalConfig.Duration * 1.1,
					"duration exceeded its upper bound"
				)
				assert(state.Offset >= -1.0001 and state.Offset <= 1.0001, "rhythm changed bounds")
			end
			assertPose(fastState.Rotation, slowState.Rotation, "duration sample changed rotation")
		end
		assert(f.RandomSamples == 2, "duration was resampled after initial state creation")
	end
end)

test("zero duration variation restores exact base and attribute timing", function()
	const config = table.clone(Config)
	config.DurationVariation = 0
	const f = fixture(table.freeze(config), { 0, 1 })
	f:Start()
	const default, custom = f:Object("Model"), f:Object("Part")
	custom.Attributes.LevitatingDuration = 2
	for _, object in { default, custom } do
		object.Attributes.LevitatingEasingStyle = "Linear"
		f:AddTag(object)
	end
	assert(f.Crane:GetComponent("Levitating", default).State.Duration == Config.Duration)
	assert(f.Crane:GetComponent("Levitating", custom).State.Duration == 2)
	f:Step(1)
	assert(math.abs(default.CFrame.Position.Y - 5.25) < 0.0001, "default midpoint shifted")
	assert(math.abs(custom.CFrame.Position.Y - 5.5) < 0.0001, "attribute midpoint shifted")
	f:Step(1)
	assert(math.abs(custom.CFrame.Position.Y - 6) < 0.0001, "attribute upper endpoint shifted")
	f:Step(2)
	assert(math.abs(default.CFrame.Position.Y - 6) < 0.0001, "default upper endpoint shifted")
	assert(math.abs(custom.CFrame.Position.Y - 4) < 0.0001, "attribute lower endpoint shifted")
	assert(f.RandomSamples == 2, "zero variation changed the state sampling lifetime")
end)

test("duration variation multiplies the validated attribute or configured fallback", function()
	const config = table.clone(Config)
	config.Duration = 3
	config.DurationVariation = 0.25
	table.freeze(config)
	for _, duration in { 2, 0, -2, 0 / 0, math.huge, -math.huge, "2", false } do
		const f = fixture(config, { 1 })
		const object = f:Object("Part")
		object.Attributes.LevitatingDuration = duration
		f:Start()
		f:AddTag(object)
		f:Step(0)
		const state = f.Crane:GetComponent("Levitating", object).State
		const base = if duration == 2 then 2 else 3
		assert(
			state.Duration == base * 1.25,
			"duration variation bypassed attribute validation or configured defaults"
		)
	end
end)

test(
	"duration samples survive reentry and ownership transfer but refresh after tag removal",
	function()
		for _, className in { "Model", "Part" } do
			const f = fixture(HistoricalConfig, { 0, 1 })
			const object = f:Object(className)
			const rest = object:GetPivot()
			f:Start()
			f:AddTag(object)
			const original = f.Crane:GetComponent("Levitating", object)
			const state = original.State
			f:Step(0.3)
			assert(
				state.Duration == HistoricalConfig.Duration * 0.9,
				"first refresh compounded the multiplier"
			)
			object.Parent = nil
			f:Step(5)
			assertPose(object:GetPivot(), rest, "Workspace exit did not restore the original pose")
			object.Attributes.LevitatingDuration = 2
			object.Parent = f.World
			f.Service.NextRefreshAt = 0
			f:Step(0)
			assert(state.Duration == 1.8, "Workspace reentry rerolled or compounded the multiplier")
			assert(state.Time == 0, "Workspace reentry did not retain the authored starting phase")
			assertPose(object:GetPivot(), rest, "Workspace reentry jumped from the authored pose")
			f:Step(0.3)
			const pose, time = object:GetPivot(), state.Time
			object:SetAttribute("CraneComponentIdCLIENT", nil)
			f.Added:Fire(object)
			const owner = f.Crane:GetComponent("Levitating", object)
			assert(owner ~= original and owner.State == state, "ownership transfer replaced state")
			assert(
				state.Duration == 1.8 and state.Time == time,
				"ownership transfer changed rhythm"
			)
			assertPose(object:GetPivot(), pose, "ownership transfer jumped from the current pose")
			assert(f.RandomSamples == 1, "reentry or ownership transfer resampled duration")
			f:Step(0.3)
			f:RemoveTag(object)
			f:AddTag(object)
			const replacement = f.Crane:GetComponent("Levitating", object)
			assert(replacement.State ~= state, "genuine tag removal retained the previous state")
			assert(replacement.State.Duration == 2.2, "new state did not sample a fresh duration")
			f:Step(0)
			assert(replacement.State.Duration == 2.2, "new state compounded its duration on entry")
			assert(f.RandomSamples == 2, "new state did not sample exactly once")
		end
	end
)

for _, entry in tests do
	entry[2]()
	print(`PASS {entry[1]}`)
end
print(`PASS {#tests}/{#tests} tests`)
