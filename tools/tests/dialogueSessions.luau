const fs = require("@lune/fs")
const luau = require("@lune/luau")
const process = require("@lune/process")
const roblox = require("@lune/roblox")
const Tree = require("../../src/shared/dialogue/Tree")
const configs = {
	RFDArtifact = require("../../src/shared/configs/Dialogues/RFDArtifact"),
	RFDArtifactRepeat = require("../../src/shared/configs/Dialogues/RFDArtifactRepeat"),
}

local function fixture()
	const game = roblox.Instance.new("DataModel")
	const workspace = game:GetService("Workspace")
	const replicatedStorage = game:GetService("ReplicatedStorage")
	const serverStorage = game:GetService("ServerScriptService")
	const dependencies = {}
	local function dependency(root, path, value)
		local parent = root
		const names = string.split(path, ".")
		for index, name in names do
			local child = parent:FindFirstChild(name)
			if child == nil then
				child = roblox.Instance.new(if index == #names then "ModuleScript" else "Folder")
				child.Name = name
				child.Parent = parent
			end
			parent = child
		end
		dependencies[parent] = value
		return parent
	end
	const pending, packets, cleanup = {}, {}, {}
	const crane = {
		CreateService = function(self, definition)
			return definition
		end,
		GetQuery = function(self, name)
			return {
				invoke = function(data)
					table.insert(
						pending,
						{ Name = name, Data = data, Thread = coroutine.running() }
					)
					return coroutine.yield()
				end,
			}
		end,
		GetPacket = function(self, name)
			assert(name == "CloseDialogue")
			return {
				send = function(data)
					table.insert(packets, data)
				end,
			}
		end,
	}
	dependency(replicatedStorage, "shared.packages.Crane", crane)
	dependency(replicatedStorage, "shared.packages.Signal", function()
		return { Fire = function() end }
	end)
	dependency(replicatedStorage, "shared.dialogue.Tree", Tree)
	dependency(replicatedStorage, "shared.dialogue.Markup", {})
	dependency(replicatedStorage, "shared.configs.Dialogues", configs)
	dependency(serverStorage, "server.types", {})
	const environment = {
		game = {
			GetService = function(self, name)
				if name == "CollectionService" then
					return {
						HasTag = function(self, source, tag)
							return source:HasTag(tag)
						end,
					}
				end
				return game:GetService(name)
			end,
		},
		workspace = workspace,
		require = function(module)
			assert(dependencies[module] ~= nil, `unexpected require {module}`)
			return dependencies[module]
		end,
	}
	local function load(path)
		return luau.load(fs.readFile(path), { debugName = path, environment = environment })()
	end
	const class = load("src/server/dialogue-classes/Dialogue.luau")
	dependency(serverStorage, "server.dialogue-classes.Dialogue", class)
	const artifact = load("src/server/dialogues/RFDArtifact.luau")
	const module = load("src/server/player-modules/DialogueModule.luau")
	dependency(serverStorage, "server.player-modules.DialogueModule", module)
	const server = load("src/server/services/DialogueService.luau")
	crane.GetService = function(self, name)
		assert(name == "DialogueService")
		return server
	end
	server:onInit()
	server.Classes.RFDArtifact = artifact
	const player = roblox.Instance.new("Player")
	const character = roblox.Instance.new("Model")
	const root = roblox.Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Position = roblox.Vector3.new(0, 0, 0)
	root.Parent = character
	character.Parent = workspace
	player.Character = character
	const source = roblox.Instance.new("Part")
	source.Position = roblox.Vector3.new(0, 0, 3)
	source:SetAttribute("Dialogue", "RFDArtifact")
	source:AddTag("Dialogue")
	source.Parent = workspace
	const data = { Quests = {} }
	const component = {
		instance = player,
		Proxy = function()
			return data
		end,
		GetModule = function(self, name)
			assert(name == "DialogueModule")
			return module
		end,
		Janitor = {
			Add = function(self, callback)
				table.insert(cleanup, callback)
			end,
		},
	}
	server.PlayersService = {
		GetPlayer = function()
			return component
		end,
	}
	module.player = component
	module:onInit()
	module:onStart()
	const client = load("src/client/services/DialogueService.luau")
	client:onInit()
	client:onStart()
	const fixture = {
		Client = client,
		Server = server,
		Module = module,
		Source = source,
		Player = player,
		Data = data,
		Class = artifact,
		Pending = pending,
		Packets = packets,
	}
	function fixture:Open()
		const thread = coroutine.create(function()
			client:Open("RFDArtifact", source, {}, "Artifact")
		end)
		const ok, message = coroutine.resume(thread)
		assert(ok, tostring(message))
		return table.remove(pending, #pending)
	end
	function fixture:Start(request)
		return server:HandleStart(request.Data, player)
	end
	function fixture:Respond(request, response)
		const ok, message = coroutine.resume(request.Thread, response)
		assert(ok, tostring(message))
	end
	function fixture:Close(index)
		server:HandleClose(table.remove(packets, index or 1), player)
	end
	function fixture:Cleanup()
		for _, callback in cleanup do
			callback()
		end
		player:Destroy()
		game:Destroy()
	end
	return fixture
end

const tests = {}
local function test(name, body)
	table.insert(tests, { name, body })
end

test("old close preserves a new same-id session", function()
	const f = fixture()
	const first = f:Open()
	f:Respond(first, f:Start(first))
	f.Client:Close()
	const second = f:Open()
	f:Respond(second, f:Start(second))
	f:Close()
	assert(
		f.Module.ActiveDialogueId == "RFDArtifact",
		"old Close cleared the fresh same-ID session"
	)
	assert(
		#f.Server:HandleAnswers({ DialogueId = "RFDArtifact", Path = { 4 } }, f.Player).AllowedAnswers
			== 2
	)
	f:Cleanup()
end)

test("close during redirected start clears server state", function()
	const f = fixture()
	f.Data.Quests.Test = {}
	const request = f:Open()
	const response = f:Start(request)
	assert(response.DialogueId == "RFDArtifactRepeat")
	f.Client:Close()
	f:Close()
	f:Respond(request, response)
	assert(not f.Client:GetState().IsShown and not f.Client:GetState().Busy)
	assert(
		f.Module.ActiveDialogueId == nil and f.Module.Source == nil,
		"redirected Start survived Close"
	)
	f:Cleanup()
end)

test("cancellation before start prevents activation", function()
	const f = fixture()
	const request = f:Open()
	f.Client:Close()
	f:Close()
	const response = f:Start(request)
	f:Respond(request, response)
	assert(not response.CanStart, "Start ignored earlier cancellation")
	assert(f.Module.ActiveDialogueId == nil and f.Module.Source == nil)
	f:Cleanup()
end)

test("cancellation during yielding resolution prevents activation", function()
	const f = fixture()
	const original = f.Class.Start
	f.Class.Start = function(self, ...)
		coroutine.yield("resolving")
		return original(self, ...)
	end
	const request = f:Open()
	local response
	const thread = coroutine.create(function()
		response = f:Start(request)
	end)
	const ok, message = coroutine.resume(thread)
	assert(ok and message == "resolving")
	f.Client:Close()
	f:Close()
	const resumed, failure = coroutine.resume(thread)
	assert(resumed, tostring(failure))
	assert(not response.CanStart, "yielding Start committed after cancellation")
	assert(f.Module.ActiveDialogueId == nil and f.Module.Source == nil)
	f:Respond(request, response)
	f:Cleanup()
end)

test("reordered starts keep the newest open", function()
	const f = fixture()
	const first = f:Open()
	f.Client:Close()
	const second = f:Open()
	f:Respond(second, f:Start(second))
	const stale = f:Start(first)
	assert(not stale.CanStart, "old Start superseded a newer open")
	f:Respond(first, stale)
	f:Close()
	assert(f.Module.ActiveDialogueId == "RFDArtifact" and f.Client:GetState().IsShown)
	f:Cleanup()
end)

test("old yielding resolution cannot replace a newer open", function()
	const f = fixture()
	const original = f.Class.Start
	f.Class.Start = function(self, ...)
		coroutine.yield("resolving")
		return original(self, ...)
	end
	const first = f:Open()
	local response
	const thread = coroutine.create(function()
		response = f:Start(first)
	end)
	const ok, message = coroutine.resume(thread)
	assert(ok and message == "resolving")
	f.Client:Close()
	f.Class.Start = original
	const second = f:Open()
	f:Respond(second, f:Start(second))
	const resumed, failure = coroutine.resume(thread)
	assert(resumed, tostring(failure))
	assert(not response.CanStart, "old resolution replaced a newer open")
	f:Respond(first, response)
	f:Close()
	assert(f.Module.ActiveDialogueId == "RFDArtifact" and f.Client:GetState().IsShown)
	f:Cleanup()
end)

test("newer cancellation retires older active and delayed starts", function()
	const f = fixture()
	const first = f:Open()
	f:Respond(first, f:Start(first))
	f.Client:Close()
	const second = f:Open()
	f.Client:Close()
	f:Close(2)
	assert(f.Module.ActiveDialogueId == nil and f.Module.Source == nil)
	assert(not f:Start(second).CanStart)
	assert(not f:Start(first).CanStart)
	f:Close()
	f:Cleanup()
end)

test("malformed generations neither start nor cancel an active session", function()
	const f = fixture()
	const first = f:Open()
	f:Respond(first, f:Start(first))
	for _, value in { false, "2", 0, -1, 1.5, math.huge, -math.huge, 0 / 0, 9007199254740992 } do
		const request = { Session = value, DialogueId = "RFDArtifact", Source = f.Source }
		assert(not f.Server:HandleStart(request, f.Player).CanStart, "invalid generation started")
		f.Server:HandleClose(request, f.Player)
		assert(f.Module.ActiveDialogueId == "RFDArtifact", "invalid generation cancelled session")
	end
	assert(
		not f.Server:HandleStart({ DialogueId = "RFDArtifact", Source = f.Source }, f.Player).CanStart
	)
	f.Server:HandleClose({}, f.Player)
	assert(f.Module.ActiveDialogueId == "RFDArtifact")
	assert(not f:Start(first).CanStart, "duplicate Start reactivated its token")
	f:Cleanup()
end)

test("player cleanup cancels yielding resolution and reconnect starts fresh", function()
	const f = fixture()
	f.Class.Start = function()
		coroutine.yield("resolving")
		return true, "RFDArtifact"
	end
	const request = f:Open()
	local response
	const thread = coroutine.create(function()
		response = f:Start(request)
	end)
	const ok, message = coroutine.resume(thread)
	assert(ok and message == "resolving")
	f:Cleanup()
	const resumed, failure = coroutine.resume(thread)
	assert(resumed, tostring(failure))
	assert(not response.CanStart and f.Module.ActiveDialogueId == nil and f.Module.Source == nil)
	const reconnect = fixture()
	const fresh = reconnect:Open()
	assert(reconnect:Start(fresh).CanStart, "new player lifetime inherited cancellation")
	reconnect:Cleanup()
end)

local count = 0
for _, entry in tests do
	if process.args[1] == nil or string.find(entry[1], process.args[1], 1, true) then
		entry[2]()
		count += 1
		print(`PASS {entry[1]}`)
	end
end
assert(count > 0, "no matching test")
print(`PASS {count}/{count} tests`)
