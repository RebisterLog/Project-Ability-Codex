const Players = game:GetService("Players")
const ReplicatedStorage = game:GetService("ReplicatedStorage")
const ServerScriptService = game:GetService("ServerScriptService")
const Crane = require(ReplicatedStorage.shared.packages.Crane)
const SpecClass = require(ServerScriptService.server["combat-classes"].Spec)
const Specs = require(ReplicatedStorage.shared.configs.Specs)
const Configuration = ServerScriptService.server.Configuration

const ConfigsFolder = ReplicatedStorage.shared.configs

const ConfigService = Crane:CreateService({
	Name = "ConfigService",
})
ConfigService.Configs = {}

function ConfigService:onStart()
	for i, module in ConfigsFolder:QueryDescendants("ModuleScript") do
		local config = require(module)
		if not table.isfrozen(config) then
			config = table.freeze(config)
		end
		self.Configs[module.Name] = config
	end
end

function ConfigService:Get(name: string)
	return self.Configs[name] or require(ConfigsFolder:FindFirstChild(name))
end

return ConfigService
