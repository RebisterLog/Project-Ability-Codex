const Debris = game:GetService("Debris")
const ReplicatedStorage = game:GetService("ReplicatedStorage")
const ForgeVFX = require(ReplicatedStorage.shared.packages.ForgeVFX)
const FXUtil = require(ReplicatedStorage.shared.utility.FXUtil)

type EmitData = {
	UUID: number?,
	-- Templates are not guaranteed to be BaseParts: hit feedback uses an
	-- Attachment (BaseHitVFX) and Leg Barrage uses a Folder of VFX parts.
	Particle: Instance?,
	Origin: CFrame | Vector3 | Instance?,
	LookAt: Vector3?,
	Offset: CFrame?,
	UseForge: boolean?,
}

type EmitStopData = {
	UUID: number?,
}

const Particles = {}

@native
local function prepareParticle(object: Instance)
	if object:IsA("BasePart") then
		object.Anchored = true
		object.CanCollide = false
		object.CanQuery = false
		object.CastShadow = false
		object.Massless = true
		object.Transparency = 1
	elseif object:IsA("Decal") then
		object.Transparency = 1
	end
end

-- Folder and Attachment templates need a container to move and to be cleaned up.
local function placeParticle(particle: Instance, origin: CFrame): Instance?
	if particle:IsA("BasePart") then
		particle.CFrame = origin
		return particle
	elseif particle:IsA("Model") then
		particle:PivotTo(origin)
		return particle
	elseif particle:IsA("Folder") then
		const model = Instance.new("Model")
		for _, child in particle:GetChildren() do
			child.Parent = model
		end
		particle:Destroy()
		model:PivotTo(origin)
		return model
	elseif particle:IsA("Attachment") then
		const anchor = Instance.new("Part")
		anchor.Anchored = true
		anchor.CanCollide = false
		anchor.CanQuery = false
		anchor.CanTouch = false
		anchor.CastShadow = false
		anchor.Transparency = 1
		anchor.CFrame = origin
		particle.Parent = anchor
		return anchor
	end

	particle:Destroy()
	return nil
end

return {
	onStart = function(self, Data: EmitData)
		const template = Data.Particle
		if not template then return end

		const Particle = template:Clone()
		local Origin = FXUtil.TranslateToCFrame(Data.Origin)
		if not Origin then
			Particle:Destroy()
			return
		end
		const LookAt = Data.LookAt
		if LookAt and LookAt ~= Origin.Position then
			Origin = CFrame.lookAt(Origin.Position, LookAt)
		end
		const Offset = FXUtil.TranslateToCFrame(Data.Offset)
		const UseForge = Data.UseForge

		prepareParticle(Particle)
		for _, object in Particle:GetDescendants() do
			prepareParticle(object)
		end

		if Offset then
			Origin *= Offset
		end

		const container = placeParticle(Particle, Origin)
		if not container then return end

		container.Parent = workspace.Effects
		if Data.UUID then
			const uuid = Data.UUID
			Particles[uuid] = container
			container.Destroying:Connect(function()
				if Particles[uuid] == container then Particles[uuid] = nil end
			end)
		end

		if UseForge then
			ForgeVFX.emit(container).Finished:andThen(function()
				Debris:AddItem(container)
			end)
			return
		end

		local MaxLifetime = 0
		for _, emitter in container:QueryDescendants("ParticleEmitter") do
			const emitCount = emitter:GetAttribute("EmitCount") or 0
			const emitDelay = emitter:GetAttribute("EmitDelay") or 0
			const emitEnable = emitter:GetAttribute("EmitEnable") or false

			if emitter.Lifetime.Max > MaxLifetime then MaxLifetime = emitter.Lifetime.Max end

			task.delay(emitDelay, function()
				if emitEnable then
					emitter.Enabled = true
				else
					emitter:Emit(emitCount)
				end
			end)
		end

		task.delay(MaxLifetime, function()
			for _, emitter in container:QueryDescendants("ParticleEmitter") do
				emitter.Enabled = false
			end
		end)

		Debris:AddItem(container, MaxLifetime + 3)
	end,

	onStop = function(self, data: EmitStopData)
		if not data.UUID then return end
		const particle = Particles[data.UUID]
		if particle then particle:Destroy() end
		Particles[data.UUID] = nil
	end,
}
