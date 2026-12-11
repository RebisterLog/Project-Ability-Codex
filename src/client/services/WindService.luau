--!strict

const ReplicatedStorage = game:GetService("ReplicatedStorage")
const RunService = game:GetService("RunService")
const Workspace = game:GetService("Workspace")
const Crane = require(ReplicatedStorage.shared.packages.Crane)
const Wind = require(ReplicatedStorage.shared.configs.Wind)

const WindService = Crane:CreateService({ Name = "WindService" })

local function refreshCandidates(service: typeof(WindService), cameraPosition: Vector3?): ()
	table.clear(service.Active)
	for _, component in Crane:GetAllComponents("Windy") do
		if
			component:Refresh()
			and cameraPosition
			and (component.State.Rest.Position - cameraPosition).Magnitude < Wind.Radius
		then
			table.insert(service.Active, component)
		else
			component:Restore()
		end
	end
end

local function update(service: typeof(WindService)): ()
	const now = service:GetElapsed()
	service.Elapsed = now
	const camera = Workspace.CurrentCamera
	const cameraPosition = if camera then camera.CFrame.Position else nil
	if now >= service.NextRefreshAt then
		service.NextRefreshAt = now + Wind.CandidateInterval
		refreshCandidates(service, cameraPosition)
	end

	if cameraPosition == nil then
		for _, component in service.Active do
			component:Restore()
		end
		return
	end

	for index = #service.Active, 1, -1 do
		local component = service.Active[index]
		if not component:Refresh() then
			const owner = Crane:GetComponent("Windy", component.instance)
			if owner == nil or not owner:Refresh() then
				table.remove(service.Active, index)
				continue
			end
			component = owner
			service.Active[index] = component
		end

		const distance = (component.State.Rest.Position - cameraPosition).Magnitude
		const fade = math.clamp((Wind.Radius - distance) / (Wind.Radius - Wind.FadeStart), 0, 1)
		component:Animate(now, fade)
	end
end

function WindService:onInit(): ()
	self.Active = {}
	self.NextRefreshAt = 0
	self.Elapsed = 0
	self.Destroyed = false
end

function WindService:onStart(): ()
	self.Cleaner = Crane.Buttler.new()
	self.StartedAt = os.clock()
	self.Cleaner:Connect(RunService.Heartbeat, function()
		update(self)
	end)
end

function WindService:GetElapsed(): number
	return os.clock() - self.StartedAt
end

function WindService:Destroy(): ()
	if self.Destroyed then return end
	self.Destroyed = true
	self.Cleaner:Destroy()
	for _, component in Crane:GetAllComponents("Windy") do
		if Crane:GetComponent("Windy", component.instance) == component then
			Crane:RemoveComponent(component.instance, "Windy")
		else
			component:Destroy()
		end
	end
	table.clear(self.Active)
end

return WindService
