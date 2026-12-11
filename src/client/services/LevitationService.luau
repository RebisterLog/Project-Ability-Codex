--!strict

const ReplicatedStorage = game:GetService("ReplicatedStorage")
const RunService = game:GetService("RunService")
const Workspace = game:GetService("Workspace")
const Crane = require(ReplicatedStorage.shared.packages.Crane)
const Config = require(ReplicatedStorage.shared.configs.Levitating)

const LevitationService = Crane:CreateService({ Name = "LevitationService" })

local function isNear(position: Vector3, cameraPosition: Vector3): boolean
	const distance = position - cameraPosition
	return distance:Dot(distance) <= Config.Radius * Config.Radius
end

local function refreshCandidates(service: typeof(LevitationService), cameraPosition: Vector3?): ()
	table.clear(service.Active)
	for _, component in Crane:GetAllComponents("Levitating") do
		if
			component:Refresh()
			and cameraPosition
			and isNear(component:GetPosition(), cameraPosition)
		then
			table.insert(service.Active, component)
		end
	end
end

local function update(service: typeof(LevitationService), deltaTime: number): ()
	const now = os.clock()
	const camera = Workspace.CurrentCamera
	const cameraPosition = if camera then camera.CFrame.Position else nil
	if now >= service.NextRefreshAt then
		service.NextRefreshAt = now + Config.CandidateInterval
		refreshCandidates(service, cameraPosition)
	end
	if cameraPosition == nil then return end

	for index = #service.Active, 1, -1 do
		const component = service.Active[index]
		if not component:Refresh() then
			table.remove(service.Active, index)
			continue
		end
		if isNear(component:GetPosition(), cameraPosition) then component:Animate(deltaTime) end
	end
end

function LevitationService:onInit(): ()
	self.Active = {}
	self.NextRefreshAt = 0
	self.Destroyed = false
	self.Cleaner = Crane.Buttler.new()
end

function LevitationService:onStart(): ()
	self.Cleaner:Connect(RunService.Heartbeat, function(deltaTime: number)
		update(self, deltaTime)
	end)
end

function LevitationService:Destroy(): ()
	if self.Destroyed then return end
	self.Destroyed = true
	self.Cleaner:Destroy()
	for _, component in Crane:GetAllComponents("Levitating") do
		if Crane:GetComponent("Levitating", component.instance) == component then
			Crane:RemoveComponent(component.instance, "Levitating")
		else
			component:Destroy()
		end
	end
	table.clear(self.Active)
end

return LevitationService
