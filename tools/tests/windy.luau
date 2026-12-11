const fs = require("@lune/fs")
const luau = require("@lune/luau")
const roblox = require("@lune/roblox")
const CFrame = roblox.CFrame
const Vector3 = roblox.Vector3
const Wind = require("../../src/shared/configs/Wind")

assert(fs.isFile("src/client/services/WindService.luau"), "Windy implementation is missing")

local function loadModule(path: string, environment: any): any
	return luau.load(fs.readFile(path), { debugName = path, environment = environment })()
end

local function resume(thread: thread, ...: any)
	const ok, message = coroutine.resume(thread, ...)
	assert(ok, tostring(message))
end

const signal = loadModule("src/shared/packages/Crane/packages/Signal.luau", {
	script = {
		GetAttribute = function(): nil
			return nil
		end,
	},
	task = { spawn = resume },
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
		assert(math.abs(values[index] - value) < 0.00001, message)
	end
end

local function tilt(pose: CFrame, rest: CFrame): number
	return math.atan2(
		pose.UpVector:Cross(rest.UpVector).Magnitude,
		pose.UpVector:Dot(rest.UpVector)
	)
end

local function assertBounds(part: any, rest: CFrame)
	const base = (part.CFrame * CFrame.new(0, -part.Size.Y / 2, 0)).Position
	const restBase = (rest * CFrame.new(0, -part.Size.Y / 2, 0)).Position
	assert(
		(base - restBase).Magnitude <= Wind.MaxDisplacement + 0.00002,
		"base exceeded displacement cap"
	)
	assert(math.abs(base.Y - restBase.Y) < 0.00002, "horizontal sway moved the base vertically")
	assert(tilt(part.CFrame, rest) <= Wind.MaxAngle + 0.00002, "tilt exceeded angle cap")
end

local function fixture(config: any?): any
	const added = signal()
	const removed = signal()
	const heartbeat = signal()
	const tagged = {}
	const warnings = {}
	const world = { CurrentCamera = { CFrame = CFrame.new() }, GlobalWind = Vector3.new(15, 0, 0) }
	const state = {
		Now = 10,
		World = world,
		Warnings = warnings,
		Heartbeat = heartbeat,
		RandomSamples = 0,
		RandomConstructions = 0,
	}
	const collection = {}
	function collection:GetInstanceAddedSignal(tag: string): any
		assert(tag == "Windy")
		return added
	end
	function collection:GetInstanceRemovedSignal(tag: string): any
		assert(tag == "Windy")
		return removed
	end
	function collection:GetTagged(tag: string): { any }
		assert(tag == "Windy")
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
	const buttler = loadModule("src/shared/packages/Crane/packages/Buttler.luau", {
		game = {
			GetService = function(): any
				return {}
			end,
		},
	})
	const component = loadModule("src/shared/packages/Crane/Component.luau", {
		script = { Parent = { packages = { Signal = "Signal" }, Utils = "Utils" } },
		require = function(module: string): any
			return if module == "Signal" then signal else utils
		end,
		_G = globals,
	})
	const serviceBase = loadModule("src/shared/packages/Crane/Service.luau", {
		script = { Parent = { Utils = "Utils" } },
		require = function(): any
			return utils
		end,
		_G = globals,
	})
	const modules = {
		Component = component,
		Service = serviceBase,
		Utils = utils,
		Packets = { packets = {}, queries = {} },
		Buttler = buttler,
		CacheTab = {},
		Signal = signal,
	}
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
	const replicatedStorage =
		{ shared = { packages = { Crane = crane }, configs = { Wind = config or Wind } } }
	const environment = {
		game = {
			GetService = function(self: any, name: string): any
				if name == "CollectionService" then return collection end
				if name == "RunService" then return runService end
				if name == "Workspace" then return world end
				assert(name == "ReplicatedStorage")
				return replicatedStorage
			end,
		},
		require = function(module: any): any
			return module
		end,
		CFrame = CFrame,
		Vector3 = Vector3,
		Random = {
			new = function(seed: number?): any
				state.RandomConstructions += 1
				local value = math.max(bit32.band(math.floor(seed or 123456789), 4294967295), 1)
				local function nextValue(): number
					value = bit32.bxor(value, bit32.lshift(value, 13))
					value = bit32.bxor(value, bit32.rshift(value, 17))
					value = bit32.bxor(value, bit32.lshift(value, 5))
					return value / 4294967296
				end
				for round = 1, 4 do
					nextValue()
				end
				const generator = {}
				function generator:NextNumber(minimum: number, maximum: number): number
					state.RandomSamples += 1
					return minimum + (maximum - minimum) * nextValue()
				end
				function generator:NextInteger(minimum: number, maximum: number): number
					return math.floor(self:NextNumber(minimum, maximum + 1))
				end
				return generator
			end,
		},
		os = {
			clock = function(): number
				return state.Now
			end,
		},
		warn = function(message: string)
			table.insert(warnings, message)
		end,
	}
	state.Service = loadModule("src/client/services/WindService.luau", environment)
	loadModule("src/client/components/Windy.luau", environment)
	state.Crane = crane
	state.Added = added
	state.Removed = removed
	function state:Part(rest: CFrame?, className: string?): any
		const part = {
			CFrame = rest or CFrame.new(0, 5, 0),
			Size = Vector3.new(2, 10, 2),
			Anchored = true,
			CanQuery = false,
			ClassName = className or "Part",
			Parent = world,
			Destroying = signal(),
			Attributes = {},
			AncestryChecks = 0,
		}
		part.Connections = { part }
		function part:IsA(name: string): boolean
			if name == "BasePart" then
				return self.ClassName == "Part" or self.ClassName == "MeshPart"
			end
			return name == self.ClassName
		end
		function part:IsDescendantOf(ancestor: any): boolean
			self.AncestryChecks += 1
			return self.Parent == ancestor
		end
		function part:GetConnectedParts(recursive: boolean?): { any }
			return self.Connections
		end
		function part:GetFullName(): string
			return "Workspace.WindyFixture"
		end
		function part:GetAttribute(name: string): any
			return self.Attributes[name]
		end
		function part:SetAttribute(name: string, value: any)
			self.Attributes[name] = value
		end
		function part:Destroy()
			self.Destroying:Fire()
			self.Destroying:DisconnectAll()
			self.Parent = nil
		end
		return part
	end
	function state:AddTag(part: any)
		if tagged[part] then return end
		tagged[part] = true
		added:Fire(part)
	end
	function state:RemoveTag(part: any)
		if not tagged[part] then return end
		tagged[part] = nil
		removed:Fire(part)
	end
	function state:Start()
		crane:Start()
	end
	function state:Step(delta: number)
		self.Now += delta
		heartbeat:Fire(delta)
	end
	function state:Warm()
		self:Step(0)
		self:Step(5)
	end
	return state
end

const tests = {}
local function test(name: string, body: () -> ())
	table.insert(tests, { name, body })
end

test("autonomous motion ignores unchanged, zero and changing GlobalWind", function()
	const f = fixture()
	f.World.GlobalWind = Vector3.zero
	const part = f:Part()
	const rest = part.CFrame
	f:AddTag(part)
	f:Start()
	f:Warm()
	assert(tilt(part.CFrame, rest) > 0.01, "zero GlobalWind suppressed autonomous sway")
	const pose = part.CFrame
	for _, globalWind in { Vector3.new(1000, 700, 0), Vector3.new(-15, 0, 0), Vector3.zero } do
		f.World.GlobalWind = globalWind
		f:Step(0)
		assertPose(part.CFrame, pose, "GlobalWind changed autonomous motion")
	end
	f.World.GlobalWind = nil
	f:Step(0.1)
	assert(tilt(part.CFrame, rest) > 0.01, "autonomous sway required a GlobalWind property")
end)

test("native construction leaves signals and registry retirement to Crane", function()
	const f = fixture()
	assert(
		rawget(f.Crane.Components.Windy, "Instantiate") == nil,
		"Windy overrides Crane construction"
	)
	const part = f:Part()
	const rest = part.CFrame
	f:Start()
	const component = f.Crane:AddComponent(part, "Windy")
	local destructions = 0
	component.Destroying:Connect(function()
		destructions += 1
	end)
	f:Warm()
	component:Destroy()
	component:Destroy()
	assert(destructions == 0, "feature cleanup fired Crane's instance-destruction signal")
	assert(
		component.State == nil and not component.Cleaner:IsAlive(),
		"feature resources survived cleanup"
	)
	assertPose(part.CFrame, rest, "feature cleanup did not restore foliage")
	assert(
		f.Crane:GetComponent("Windy", part) == component,
		"feature cleanup changed Crane's registry"
	)
	f:Step(0.3)
	assert(not component:Refresh(), "destroyed foliage remained active")
	assertPose(part.CFrame, rest, "destroyed foliage received a stale update")
	f.Crane:RemoveComponent(part, "Windy")
	part.Destroying:Fire()
	part.Destroying:Fire()
	assert(destructions == 1, "native instance destruction did not fire exactly once")
	assert(#f.Crane:GetAllComponents("Windy") == 0, "native destruction retained a Crane owner")
end)

test(
	"base Crane lifecycle exposes retained native listeners and same-ID callback retirement",
	function()
		const f = fixture()
		f.Crane:CreateComponent({ Name = "NativeProbe" })
		f:Start()
		const part = f:Part()
		const retired = f.Crane:AddComponent(part, "NativeProbe")
		const staleDestroy = part.Destroying.Tail.Callback
		local retiredSignals, ownerSignals = 0, 0
		retired.Destroying:Connect(function()
			retiredSignals += 1
		end)
		retired:Destroy()
		assert(
			f.Crane:GetComponent("NativeProbe", part) == retired,
			"base Destroy unexpectedly retires components"
		)
		f.Crane:RemoveComponent(part, "NativeProbe")
		assert(
			retiredSignals == 0 and connectionCount(part.Destroying) == 1,
			"unexpected native early-removal contract"
		)
		const owner = f.Crane:AddComponent(part, "NativeProbe")
		owner.Destroying:Connect(function()
			ownerSignals += 1
		end)
		assert(
			connectionCount(part.Destroying) == 2,
			"unexpected native replacement listener count"
		)
		staleDestroy()
		assert(
			retiredSignals == 1 and ownerSignals == 0,
			"native stale callback fired the replacement signal"
		)
		assert(
			f.Crane:GetComponent("NativeProbe", part) == nil,
			"native stale callback behavior changed"
		)
		part.Destroying:Fire()
		part.Destroying:Fire()
		assert(retiredSignals == 1 and ownerSignals == 1, "native callbacks fired more than once")
		print(
			"FRAMEWORK LIMIT: early removal retains listeners; an old same-ID callback clears the replacement registry entry"
		)
	end
)

test("anchored foliage accepts empty and self-only connection lists", function()
	for _, className in { "MeshPart", "Part" } do
		for _, includesSelf in { true, false } do
			const f = fixture()
			const part = f:Part(nil, className)
			if not includesSelf then part.Connections = {} end
			const rest = part.CFrame
			f:AddTag(part)
			f:Start()
			f:Warm()
			assert(
				tilt(part.CFrame, rest) > 0.00001,
				`{className} foliage with {#part.Connections} self connections did not animate`
			)
			assert(#f.Warnings == 0, "independent foliage produced an unsafe warning")
			f:RemoveTag(part)
			assertPose(part.CFrame, rest, "independent foliage did not restore its rest pose")
		end
	end
end)

test(
	"service shutdown removes the current owner through Crane without firing native signals",
	function()
		const f = fixture()
		const part = f:Part()
		const rest = part.CFrame
		f:AddTag(part)
		f:Start()
		f:Warm()
		const retired = f.Crane:GetComponent("Windy", part)
		local destructions = 0
		retired.Destroying:Connect(function()
			destructions += 1
		end)
		part:SetAttribute("CraneComponentIdCLIENT", nil)
		f.Added:Fire(part)
		const owner = f.Crane:GetComponent("Windy", part)
		owner.Destroying:Connect(function()
			destructions += 1
		end)
		f.Service:Destroy()
		f.Service:Destroy()
		assert(
			f.Crane:GetComponent("Windy", part) == nil,
			"shutdown retained the current Crane owner"
		)
		assert(owner.State == nil and retired.State == nil, "shutdown retained animation state")
		assert(destructions == 0, "shutdown fired Crane's native instance signals")
		assertPose(part.CFrame, rest, "shutdown did not restore foliage")
		part.Destroying:Fire()
		part.Destroying:Fire()
		assert(destructions == 2, "native destruction did not fire once for each constructed owner")
		assert(
			#f.Crane:GetAllComponents("Windy") == 0,
			"native destruction retained old registry entries"
		)
		const late = f:Part()
		f:AddTag(late)
		assert(f.Crane:GetComponent("Windy", late) == nil, "shutdown retained a late component")
		assert(connectionCount(f.Removed) == 0, "shutdown retained component tag listeners")
	end
)

test("Crane components own foliage state and API removal stops shared updates", function()
	const f = fixture()
	const part = f:Part()
	const rest = part.CFrame
	f:Start()
	const component = f.Crane:AddComponent(part, "Windy")
	local destructions = 0
	component.Destroying:Connect(function()
		destructions += 1
	end)
	f:Warm()
	assert(
		tilt(part.CFrame, rest) > 0.00001,
		"Crane-added foliage did not animate without a tag registry"
	)
	assert(
		component.State.Rest == rest and component.State.Pivot ~= nil,
		"component did not own its rest transform"
	)
	assert(component.Cleaner:IsAlive(), "component did not own a live Cleaner")
	assert(f.Service.Cleaner:IsAlive(), "service did not own a live Cleaner")
	f.Crane:RemoveComponent(part, "Windy")
	component:Destroy()
	assert(destructions == 0, "early cleanup fired Crane's instance-destruction signal")
	assertPose(part.CFrame, rest, "Crane removal did not restore foliage")
	assert(not component.Cleaner:IsAlive(), "Crane removal did not destroy the component Cleaner")
	f:Warm()
	assertPose(part.CFrame, rest, "removed component remained in the shared update")
	part:Destroy()
	component:Destroy()
	assert(destructions == 1, "native instance destruction did not fire exactly once")
end)

test("client ID loss transfers foliage state despite retained native bookkeeping", function()
	const f = fixture()
	const part = f:Part()
	const rest = part.CFrame
	f:AddTag(part)
	f:Start()
	f:Step(0.3)
	const state = f.Crane:GetComponent("Windy", part).State
	const staleCallbacks = {}
	local destructions = 0
	for cycle = 1, 3 do
		const retired = f.Crane:GetComponent("Windy", part)
		table.insert(staleCallbacks, part.Destroying.Head.Callback)
		retired.Destroying:Connect(function()
			destructions += 1
		end)
		const pose = part.CFrame
		part:SetAttribute("CraneComponentIdCLIENT", nil)
		f.Added:Fire(part)
		const owner = f.Crane:GetComponent("Windy", part)
		assert(owner ~= retired and owner.State == state, "client ID loss reset foliage state")
		assertPose(part.CFrame, pose, "client ID loss reset the current pose")
		assert(
			retired.State == nil and not retired.Cleaner:IsAlive(),
			"ID loss retained feature resources"
		)
		assert(
			#f.Crane:GetAllComponents("Windy") == cycle + 1,
			"unexpected native ID-loss registry retention"
		)
		assert(
			connectionCount(part.Destroying) == cycle + 1,
			"ID loss added more than one native listener"
		)
		retired:Destroy()
		f:Step(0.3)
		assert(#f.Service.Active == 1, "ID loss duplicated foliage updates")
	end
	assert(destructions == 0, "replacement cleanup fired native destruction signals")
	const owner = f.Crane:GetComponent("Windy", part)
	for _, callback in staleCallbacks do
		callback()
	end
	assert(destructions == 3, "retired native callbacks did not fire once per owner")
	assert(
		owner.State == state and f.Crane:GetComponent("Windy", part) == owner,
		"stale destruction changed the live owner"
	)
	assert(
		#f.Crane:GetAllComponents("Windy") == 1,
		"native callbacks retained old registry entries"
	)
	f:Step(0.3)
	f:RemoveTag(part)
	assertPose(part.CFrame, rest, "removal of the replacement did not restore the original rest")
	assert(#f.Crane:GetAllComponents("Windy") == 0, "removal retained the current owner")
	part:Destroy()
	assert(destructions == 3, "retired native callbacks fired more than once")
end)

test("independently sampled neighbors keep moving within geometric bounds", function()
	const f = fixture()
	f:Start()
	const rest = CFrame.new(10, 5, -6) * CFrame.Angles(0.15, 0.7, -0.1)
	const part = f:Part(rest)
	const nearby = f:Part(rest)
	const neighbor = f:Part(CFrame.new(10.01, 5, -6))
	for _, foliage in { part, nearby, neighbor } do
		f.Crane:AddComponent(foliage, "Windy")
	end
	f:Warm()
	local maxDifference, maxExcursion = 0, 0
	const first = part.CFrame
	local peakTilt, peakBase = 0, 0
	for frame = 1, 640 do
		f:Step(0.05)
		assertBounds(part, rest)
		assertBounds(nearby, rest)
		assertBounds(neighbor, CFrame.new(10.01, 5, -6))
		maxDifference =
			math.max(maxDifference, (part.CFrame.UpVector - nearby.CFrame.UpVector).Magnitude)
		maxExcursion = math.max(maxExcursion, (part.CFrame.Position - first.Position).Magnitude)
		peakTilt = math.max(peakTilt, tilt(part.CFrame, rest))
		peakBase = math.max(
			peakBase,
			((part.CFrame * CFrame.new(0, -5, 0)).Position - (rest * CFrame.new(0, -5, 0)).Position).Magnitude
		)
	end
	assert(
		maxDifference > 0.02,
		"same-position neighbors shared motion instead of sampled independence"
	)
	assert(maxExcursion > 0.1, "autonomous wind produced an imperceptible static lean")
	assert(connectionCount(f.Heartbeat) == 1, "foliage created per-component frame loops")
	print(
		string.format(
			"INDEPENDENCE same-position up-vector difference=%.4f; center excursion=%.4fstud; peak tilt=%.3fdeg base=%.4fstud",
			maxDifference,
			maxExcursion,
			math.deg(peakTilt),
			peakBase
		)
	)
end)

test("repeated elapsed frames are stable without randomness or accumulated drift", function()
	const f = fixture()
	const part = f:Part()
	const rest = part.CFrame
	f:AddTag(part)
	f:Start()
	f:Warm()
	const pose = part.CFrame
	const samples = f.RandomSamples
	const constructions = f.RandomConstructions
	for iteration = 1, 200 do
		f:Step(0)
	end
	assertPose(part.CFrame, pose, "repeating one elapsed coordinate accumulated sway")
	assert(
		f.RandomSamples == samples and f.RandomConstructions == constructions,
		"animation resampled randomness per frame"
	)
	f:RemoveTag(part)
	assertPose(part.CFrame, rest, "tag removal did not restore rest")
end)

test("speed range remains separate from the authored FullWindSpeed scale", function()
	assert(Wind.MinSpeed == 15 and Wind.MaxSpeed == 60, "autonomous speed range changed")
	assert(Wind.TargetInterval == 120 and Wind.TransitionDuration == 5, "target timing changed")
	const weakerConfig = table.clone(Wind)
	weakerConfig.FullWindSpeed *= 2
	const normal, weaker = fixture(), fixture(weakerConfig)
	const first, second = normal:Part(), weaker:Part()
	normal:AddTag(first)
	weaker:AddTag(second)
	normal:Start()
	weaker:Start()
	normal:Warm()
	weaker:Warm()
	const ratio = tilt(first.CFrame, CFrame.new(0, 5, 0)) / tilt(second.CFrame, CFrame.new(0, 5, 0))
	assert(math.abs(ratio - 2) < 0.0001, "new speed range normalized away FullWindSpeed tuning")
end)

test("target changes begin at 120 real seconds and boundaries remain continuous", function()
	const f = fixture()
	f:Start()
	const part = f:Part()
	const component = f.Crane:AddComponent(part, "Windy")
	f:Warm()
	const state = component.State
	const firstTarget = state.Target
	f:Step(114.99)
	assert(
		state.Cycle == 0 and state.Target == firstTarget,
		"first target changed before 120 seconds"
	)
	local maxPositionStep, maxRotationStep, maxPhaseStep = 0, 0, 0
	for _, boundary in { 120, 125, 240, 245 } do
		const before = boundary - 0.01
		f:Step(before - f.Service.Elapsed)
		for frame = 1, 2 do
			const pose, phase = part.CFrame, state.Phase
			f:Step(0.01)
			const positionStep = (part.CFrame.Position - pose.Position).Magnitude
			const rotationStep = tilt(part.CFrame, pose)
			const phaseStep = state.Phase - phase
			maxPositionStep = math.max(maxPositionStep, positionStep)
			maxRotationStep = math.max(maxRotationStep, rotationStep)
			maxPhaseStep = math.max(maxPhaseStep, math.abs(phaseStep))
			assert(
				positionStep < 0.025 and rotationStep < math.rad(0.25),
				"adjacent-frame target boundary spike"
			)
			assert(
				phaseStep > 0
					and phaseStep < Wind.GustFrequency * (1 + Wind.FrequencyVariation) * 0.01001,
				"frequency transition reset phase"
			)
			assertBounds(part, state.Rest)
		end
		assert(state.Cycle == math.floor(boundary / 120), "elapsed target cycle did not catch up")
		assert(
			state.Target.Speed >= 15 and state.Target.Speed <= 60,
			"target speed left configured bounds"
		)
	end
	assert(state.Target ~= firstTarget, "target was not renewed")
	print(
		string.format(
			"CONTINUITY 10ms boundary steps: center=%.6fstud rotation=%.6fdeg phase=%.6f",
			maxPositionStep,
			math.deg(maxRotationStep),
			maxPhaseStep
		)
	)
end)

test("direction reversal blends through the shortest angle", function()
	const config = table.clone(Wind)
	config.DirectionVariation = 0
	const f = fixture(config)
	f:Start()
	const part = f:Part()
	const component = f.Crane:AddComponent(part, "Windy")
	f:Warm()
	f:Step(115)
	component.State.From.Angle = math.rad(179)
	component.State.Target.Angle = math.rad(-179)
	f:Step(2.5)
	assert(part.CFrame.UpVector.X < 0, "direction crossed the long arc through zero")
	assert(
		math.abs(part.CFrame.UpVector.Z) < 0.001,
		"shortest-angle midpoint was not horizontal reversal"
	)
	component.State.From.Angle = 0
	component.State.Target.Angle = math.pi
	f:Step(0)
	assert(
		math.abs(part.CFrame.UpVector.X) < 0.001,
		"opposite target collapsed instead of rotating"
	)
	assert(
		math.abs(part.CFrame.UpVector.Z) > 0.01,
		"opposite targets lost their direction at midpoint"
	)
end)

test("frequency changes integrate a full blend instead of rescaling past elapsed time", function()
	const f = fixture()
	f:Start()
	const part = f:Part()
	const component = f.Crane:AddComponent(part, "Windy")
	f:Warm()
	const state = component.State
	const noiseOffset, phaseOffset = state.NoiseOffset, state.PhaseOffset
	f:Step(115)
	const startPhase = state.Phase
	const from, target = state.From.Frequency, state.Target.Frequency
	assert(
		math.abs(target - from) > Wind.GustFrequency * 0.01,
		"fixture did not exercise a material frequency change"
	)
	assert(
		math.abs(startPhase - phaseOffset - 120 * from) < 0.000001,
		"first frequency was not maintained for 120 seconds"
	)
	f:Step(2.5)
	assert(state.Phase > startPhase, "transition phase stopped or reversed")
	f:Step(2.5)
	assert(
		math.abs(state.Phase - startPhase - 2.5 * (from + target)) < 0.000001,
		"five-second phase did not integrate the frequency blend"
	)
	const endPhase = state.Phase
	f:Step(10)
	assert(
		math.abs(state.Phase - endPhase - 10 * target) < 0.000001,
		"frequency target was not reached after five seconds"
	)
	assert(
		state.NoiseOffset == noiseOffset and state.PhaseOffset == phaseOffset,
		"target changes replaced fixed noise coordinates"
	)
	print(
		string.format(
			"FREQUENCY %.6f -> %.6f noise units/s; integrated 5sec phase=%.6f",
			from,
			target,
			endPhase - startPhase
		)
	)
end)

test(
	"service-relative time ignores a huge absolute clock and late States get a full interval",
	function()
		const early, late = fixture(), fixture()
		early.Now = 0
		late.Now = 1000000000
		early:Start()
		late:Start()
		const first, second = early:Part(), late:Part()
		const firstOwner = early.Crane:AddComponent(first, "Windy")
		late.Crane:AddComponent(second, "Windy")
		early:Warm()
		late:Warm()
		for _, delta in { 20, 94.99, 0.01, 2.5, 2.5, 115, 10000 } do
			early:Step(delta)
			late:Step(delta)
			assertPose(first.CFrame, second.CFrame, "absolute clock entered autonomous noise")
		end
		assert(firstOwner.State.Cycle > 2, "long frame gap did not catch up targets")
		const fresh = early.Crane:AddComponent(early:Part(), "Windy")
		early:Step(0.3)
		early:Step(119.69)
		assert(fresh.State.Cycle == 0, "late State randomized or shortened its first interval")
		early:Step(0.02)
		assert(fresh.State.Cycle == 1, "late State failed to change at its own 120 seconds")
	end
)

test(
	"culled real time catches up directly and reactivation ramps from rest for five seconds",
	function()
		const reference, culled = fixture(), fixture()
		reference:Start()
		culled:Start()
		const first, second = reference:Part(), culled:Part()
		const firstOwner = reference.Crane:AddComponent(first, "Windy")
		const secondOwner = culled.Crane:AddComponent(second, "Windy")
		reference:Warm()
		culled:Warm()
		culled.World.CurrentCamera = nil
		reference:Step(0.3)
		culled:Step(0.3)
		assertPose(second.CFrame, secondOwner.State.Rest, "culling did not restore rest")
		for interval = 1, 100 do
			reference:Step(120)
		end
		const samples = culled.RandomSamples
		culled:Step(12000)
		assert(culled.RandomSamples == samples, "culled component updated targets every interval")
		assert(
			math.abs(culled.Service.Elapsed - reference.Service.Elapsed) < 0.000001,
			"culling paused real elapsed time"
		)
		culled.World.CurrentCamera = { CFrame = CFrame.new() }
		reference:Step(0.3)
		culled:Step(0.3)
		assertPose(
			second.CFrame,
			secondOwner.State.Rest,
			"returning camera caused instantaneous sway"
		)
		assert(
			secondOwner.State.Cycle == firstOwner.State.Cycle and secondOwner.State.Cycle == 100,
			"reactivation used active time instead of real time"
		)
		assert(
			math.abs(secondOwner.State.Phase - firstOwner.State.Phase) < 0.000001,
			"gap catchup lost continuous phase"
		)
		assert(culled.RandomSamples - samples < 20, "gap catchup replayed missed target intervals")
		reference:Step(0.01)
		culled:Step(0.01)
		assert(
			tilt(second.CFrame, secondOwner.State.Rest) < math.rad(0.001),
			"reactivation first frame jumped"
		)
		reference:Step(2.49)
		culled:Step(2.49)
		assert(
			math.abs(
				tilt(second.CFrame, secondOwner.State.Rest)
						/ tilt(first.CFrame, firstOwner.State.Rest)
					- 0.5
			) < 0.0001,
			"reactivation did not reach half strength at 2.5 seconds"
		)
		reference:Step(2.5)
		culled:Step(2.5)
		assertPose(
			second.CFrame,
			first.CFrame,
			"five-second activation did not reach current autonomous motion"
		)
		print(
			string.format(
				"CATCHUP 100 culled intervals: %d RNG samples; cycle=%d; phase delta=%.9f",
				culled.RandomSamples - samples,
				secondOwner.State.Cycle,
				secondOwner.State.Phase - firstOwner.State.Phase
			)
		)
	end
)

test("mid-transition owner handoff preserves whole State and subsequent motion", function()
	const control, replaced = fixture(), fixture()
	control:Start()
	replaced:Start()
	const first, second = control:Part(), replaced:Part()
	control.Crane:AddComponent(first, "Windy")
	replaced.Crane:AddComponent(second, "Windy")
	control:Warm()
	replaced:Warm()
	control:Step(117)
	replaced:Step(117)
	const retired = replaced.Crane:GetComponent("Windy", second)
	const state, pose = retired.State, second.CFrame
	const samples = replaced.RandomSamples
	second:SetAttribute("CraneComponentIdCLIENT", nil)
	const owner = replaced.Crane:AddComponent(second, "Windy")
	assert(owner.State == state and retired.State == nil, "replacement lost the entire State")
	assert(replaced.RandomSamples == samples, "owner handoff resampled wind")
	assertPose(second.CFrame, pose, "owner handoff restored a mid-transition pose")
	for _, delta in { 0.01, 0.3, 2.69, 115, 0.01, 5 } do
		control:Step(delta)
		replaced:Step(delta)
		assertPose(
			second.CFrame,
			first.CFrame,
			"owner handoff changed transition phase or activation"
		)
	end
	assert(#replaced.Service.Active == 1, "handoff duplicated shared updates")
end)

test(
	"distance fade reaches rest at the configured radius and camera replacement or absence works",
	function()
		const f = fixture()
		const part = f:Part()
		const rest = part.CFrame
		f:AddTag(part)
		f:Start()
		f:Warm()
		const nearTilt = tilt(part.CFrame, rest)
		f.World.CurrentCamera = { CFrame = CFrame.new((Wind.FadeStart + Wind.Radius) / 2, 5, 0) }
		f:Step(0)
		assert(
			tilt(part.CFrame, rest) > 0 and tilt(part.CFrame, rest) < nearTilt,
			"distance fade was not applied"
		)
		f.World.CurrentCamera.CFrame = CFrame.new(Wind.Radius, 5, 0)
		f:Step(0)
		assertPose(part.CFrame, rest, "foliage at the radius must be at rest")
		f.World.CurrentCamera = nil
		f:Step(0)
		assertPose(part.CFrame, rest, "missing camera left a swayed pose")
		f.World.CurrentCamera = { CFrame = CFrame.new() }
		f:Step(0.3)
		assertPose(part.CFrame, rest, "new camera skipped the activation ramp")
		f:Step(5)
		assert(tilt(part.CFrame, rest) > 0.00001, "new camera did not reactivate foliage")
	end
)

test("invalid, unanchored and rigidly connected tagged instances never animate", function()
	const f = fixture()
	const model = f:Part(nil, "Model")
	const unanchored = f:Part()
	unanchored.Anchored = false
	const welded = f:Part()
	const weldedWithSelf = f:Part(nil, "MeshPart")
	const neighbor = f:Part(CFrame.new(5, 5, 0))
	welded.Connections = { neighbor }
	weldedWithSelf.Connections = { weldedWithSelf, neighbor }
	for _, part in { model, unanchored, welded, weldedWithSelf } do
		f:AddTag(part)
	end
	f:Start()
	f:Step(0.3)
	for _, part in { model, unanchored, welded, weldedWithSelf } do
		assertPose(part.CFrame, CFrame.new(0, 5, 0), "unsafe tagged instance moved")
	end
	assertPose(neighbor.CFrame, CFrame.new(5, 5, 0), "connected neighbor moved")
	assert(#f.Warnings == 4, "invalid foliage must produce one actionable warning per registration")
end)

test("new foreign connections and unanchoring stop animation before pose writes", function()
	for _, unsafe in { "foreign", "self and foreign", "anchor" } do
		const f = fixture()
		const part = f:Part(nil, "MeshPart")
		f:AddTag(part)
		f:Start()
		f:Warm()
		assert(
			tilt(part.CFrame, CFrame.new(0, 5, 0)) > 0.00001,
			"safe foliage did not animate before becoming unsafe"
		)
		const pose = part.CFrame
		if unsafe == "foreign" then
			part.Connections = { f:Part() }
		elseif unsafe == "self and foreign" then
			part.Connections = { part, f:Part() }
		else
			part.Anchored = false
		end
		f:Step(0.01)
		assertPose(part.CFrame, pose, "newly unsafe part was moved")
		assert(#f.Warnings == 1, "newly unsafe foliage did not produce one warning")
		f:RemoveTag(part)
		f.Service:Destroy()
		assertPose(part.CFrame, pose, "cleanup moved an unsafe assembly")
	end
end)

test("new foreign connections and unanchoring prevent unsafe restoration", function()
	for _, unsafe in { "foreign", "self and foreign", "anchor" } do
		const f = fixture()
		const part = f:Part(nil, "MeshPart")
		f:AddTag(part)
		f:Start()
		f:Warm()
		assert(
			tilt(part.CFrame, CFrame.new(0, 5, 0)) > 0.00001,
			"safe foliage did not animate before becoming unsafe"
		)
		const pose = part.CFrame
		if unsafe == "foreign" then
			part.Connections = { f:Part() }
		elseif unsafe == "self and foreign" then
			part.Connections = { part, f:Part() }
		else
			part.Anchored = false
		end
		f:RemoveTag(part)
		f.Service:Destroy()
		assertPose(part.CFrame, pose, "restoration moved a newly unsafe assembly")
	end
end)

test("repeated tag cycles retire active owners despite native listener retention", function()
	const f = fixture()
	const part = f:Part()
	f:AddTag(part)
	f:Start()
	const connections = connectionCount(part.Destroying)
	local destructions = 0
	for iteration = 1, 100 do
		const previous = f.Crane:GetComponent("Windy", part)
		previous.Destroying:Connect(function()
			destructions += 1
		end)
		f:Step(0.3)
		f:RemoveTag(part)
		assertPose(part.CFrame, CFrame.new(0, 5, 0), "tag cycle failed to restore rest")
		assert(f.Crane:GetComponent("Windy", part) == nil, "tag removal retained a Crane owner")
		assert(
			previous.State == nil and not previous.Cleaner:IsAlive(),
			"tag removal retained feature resources"
		)
		assert(not previous:Refresh(), "retired foliage remained active")
		f:AddTag(part)
		assert(f.Crane:GetComponent("Windy", part) ~= previous, "tag readd reused a retired owner")
		f:Step(0.3)
		assert(#f.Service.Active == 1, "tag cycle duplicated foliage updates")
	end
	assert(destructions == 0, "tag cycles fired native instance signals")
	assert(#f.Crane:GetAllComponents("Windy") == 1, "duplicate component retained")
	assert(
		connectionCount(part.Destroying) == connections + 100,
		"unexpected native listener retention"
	)
	assert(connectionCount(f.Heartbeat) == 1, "foliage created extra frame loops")
	part:Destroy()
	part:Destroy()
	assert(destructions == 100, "native destruction did not fire once per retired owner")
	assert(#f.Crane:GetAllComponents("Windy") == 0, "native destruction retained a Crane owner")
	f:Step(0.3)
	assertPose(part.CFrame, CFrame.new(0, 5, 0), "native destruction left stale foliage updates")
end)

test("Workspace ancestry restores and recaptures the placed rest transform", function()
	const f = fixture()
	const part = f:Part()
	f:AddTag(part)
	f:Start()
	f:Warm()
	part.Parent = {}
	f:Step(0.3)
	assertPose(part.CFrame, CFrame.new(0, 5, 0), "leaving Workspace did not restore rest")
	const placedRest = CFrame.new(20, 8, 0) * CFrame.Angles(0, -0.3, 0)
	part.CFrame = placedRest
	part.Parent = f.World
	f:Step(0.3)
	assertPose(part.CFrame, placedRest, "Workspace reentry skipped the rest ramp")
	f:Step(5)
	assert(tilt(part.CFrame, placedRest) > 0.00001, "returning foliage did not animate")
	f:RemoveTag(part)
	assertPose(part.CFrame, placedRest, "returning foliage used its old rest transform")
end)

test("tagged foliage initially outside Workspace captures rest on entry", function()
	const f = fixture()
	const part = f:Part()
	part.Parent = {}
	f:AddTag(part)
	f:Start()
	f:Step(0.3)
	const placedRest = CFrame.new(10, 9, 2)
	part.CFrame = placedRest
	part.Parent = f.World
	f:Step(0.3)
	f:RemoveTag(part)
	assertPose(part.CFrame, placedRest, "initially staged foliage used a stale rest transform")
end)

test("streaming ID resets retain one active owner with native bookkeeping limits", function()
	for _, clearBeforeRemoval in { false, true } do
		const f = fixture()
		const part = f:Part()
		const rest = part.CFrame
		f:AddTag(part)
		f:Start()
		for cycle = 1, 10 do
			f:Step(0.3)
			const retired = f.Crane:GetComponent("Windy", part)
			const staleDestroy = part.Destroying.Head.Callback
			const nativeConnections = connectionCount(part.Destroying)
			part.Parent = nil
			if clearBeforeRemoval then part:SetAttribute("CraneComponentIdCLIENT", nil) end
			f.Removed:Fire(part)
			assertPose(part.CFrame, rest, "stream-out failed to restore")
			assert(
				retired.State == nil and not retired.Cleaner:IsAlive(),
				"stream-out retained feature resources"
			)
			assert(
				#f.Crane:GetAllComponents("Windy") == (if clearBeforeRemoval then 1 else 0),
				"unexpected native registry retention after ID loss"
			)
			assert(
				connectionCount(part.Destroying) == nativeConnections,
				"early cleanup changed native listeners"
			)
			part:SetAttribute("CraneComponentIdCLIENT", nil)
			part.Parent = f.World
			f.Added:Fire(part)
			const owner = f.Crane:GetComponent("Windy", part)
			const state = owner.State
			assert(owner ~= retired, "streaming reused a retired component")
			assert(
				#f.Crane:GetAllComponents("Windy") == (if clearBeforeRemoval then 2 else 1),
				"stream-in added unexpected native entries"
			)
			assert(
				connectionCount(part.Destroying) == nativeConnections + 1,
				"stream-in added more than one native listener"
			)
			f:Step(0.3)
			assert(#f.Service.Active == 1, "streaming duplicated active foliage")
			staleDestroy()
			retired:Destroy()
			assert(
				owner.State == state and f.Crane:GetComponent("Windy", part) == owner,
				"stale destruction changed the live owner"
			)
			assert(
				#f.Crane:GetAllComponents("Windy") == 1,
				"native callback retained its old registry entry"
			)
		end
		part:Destroy()
		assertPose(part.CFrame, rest, "destruction did not restore")
		assert(#f.Crane:GetAllComponents("Windy") == 0, "destroyed component retained")
		f:Step(0.3)
		assertPose(part.CFrame, rest, "destroyed foliage remained active")
		assert(connectionCount(f.Heartbeat) == 1, "streaming duplicated the shared updater")
	end
end)

test(
	"distant candidates are checked at lower frequency and service cleanup is idempotent",
	function()
		const f = fixture()
		const distant = f:Part(CFrame.new(1000, 5, 0))
		const near = f:Part()
		f:AddTag(distant)
		f:AddTag(near)
		f:Start()
		f:Step(0.3)
		const checks = distant.AncestryChecks
		for frame = 1, 10 do
			f:Step(0.01)
		end
		assert(distant.AncestryChecks == checks, "distant foliage was scanned every frame")
		f.Service:Destroy()
		f.Service:Destroy()
		assertPose(near.CFrame, CFrame.new(0, 5, 0), "service cleanup left foliage swayed")
		assert(connectionCount(f.Heartbeat) == 0, "service cleanup leaked Heartbeat")
		assert(connectionCount(f.Removed) == 0, "service cleanup leaked tag-removal listener")
		assert(connectionCount(f.Added) == 1, "service cleanup leaked its tag-addition listener")
		f:RemoveTag(near)
		f:AddTag(near)
		f:Step(0.3)
		assertPose(near.CFrame, CFrame.new(0, 5, 0), "destroyed service reactivated")
	end
)

for _, entry in tests do
	entry[2]()
	print(`PASS {entry[1]}`)
end
print(`PASS {#tests}/{#tests} tests`)
