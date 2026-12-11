const fs = require("@lune/fs")
const luau = require("@lune/luau")
const Tree = require("../../src/shared/dialogue/Tree")
const configs = {
	RFDArtifact = require("../../src/shared/configs/Dialogues/RFDArtifact"),
	RFDArtifactRepeat = require("../../src/shared/configs/Dialogues/RFDArtifactRepeat"),
	Deep = {
		Class = "Deep",
		Replies = {
			{
				Text = "root",
				Answers = {
					{
						Text = "enter",
						Replies = {
							{ Text = "nested", Answers = { { Text = "finish" } } },
						},
					},
				},
			},
		},
	},
}
const source = fs.readFile("src/client/services/DialogueService.luau")

local function fixture()
	const pending = {}
	const closed = {}
	const packages = { Crane = {}, Signal = {} }
	const shared = { packages = packages, dialogue = { Tree = {} }, configs = { Dialogues = {} } }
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
			assert(name == "CloseDialogue", "unexpected packet")
			return {
				send = function(data)
					table.insert(closed, data)
				end,
			}
		end,
	}
	const service = luau.load(source, {
		debugName = "ClientDialogueService",
		environment = {
			game = {
				GetService = function(self, name)
					assert(name == "ReplicatedStorage", "unexpected engine service")
					return { shared = shared }
				end,
			},
			require = function(module)
				if module == packages.Crane then return crane end
				if module == shared.dialogue.Tree then return Tree end
				if module == shared.configs.Dialogues then return configs end
				assert(module == packages.Signal, "unexpected require")
				return function()
					return {
						Fired = {},
						Fire = function(self, state)
							table.insert(self.Fired, state)
						end,
					}
				end
			end,
		},
	})()
	service:onInit()
	service:onStart()
	return service, pending, closed
end

local function call(service, method, ...)
	const arguments = table.pack(...)
	const thread = coroutine.create(function()
		service[method](service, table.unpack(arguments, 1, arguments.n))
	end)
	const ok, message = coroutine.resume(thread)
	assert(ok, tostring(message))
end

local function respond(pending, name, response)
	const request = table.remove(pending, 1)
	assert(request ~= nil and request.Name == name, `expected pending {name}`)
	const ok, message = coroutine.resume(request.Thread, response)
	assert(ok, tostring(message))
	return request.Data
end

local function open(service, pending, resolvedId: string?)
	call(service, "Open", "RFDArtifact", {}, {}, "Explicit name")
	respond(pending, "StartDialogue", { CanStart = true, DialogueId = resolvedId or "RFDArtifact" })
end

local function choice(service, pending, allowed)
	open(service, pending)
	call(service, "Skip")
	respond(pending, "GetDialogueAnswers", { AllowedAnswers = allowed })
end

local function assertPath(actual, expected)
	assert(#actual == #expected, "wrong path length")
	for index, value in expected do
		assert(actual[index] == value, `wrong path index {index}`)
	end
end

const tests = {}
local function test(name: string, body: () -> ())
	table.insert(tests, { name, body })
end

test("close discards a delayed start response", function()
	const service, pending = fixture()
	call(service, "Open", "RFDArtifact", {}, {}, "Name")
	assert(service:GetState().Busy, "start must be busy before yielding")
	service:Close()
	const changes = #service.Changed.Fired
	respond(pending, "StartDialogue", { CanStart = true, DialogueId = "RFDArtifact" })
	assert(not service:GetState().IsShown and not service:GetState().Busy, "late start reopened")
	assert(#service.Changed.Fired == changes, "late start emitted a state change")
end)

test("old same-id response cannot replace a reopened session", function()
	const service, pending = fixture()
	call(service, "Open", "RFDArtifact", {}, {}, "Old")
	service:Close()
	call(service, "Open", "RFDArtifact", {}, {}, "New")
	respond(pending, "StartDialogue", { CanStart = true, DialogueId = "RFDArtifact" })
	assert(service:GetState().Busy and not service:GetState().IsShown, "old session was applied")
	respond(pending, "StartDialogue", { CanStart = true, DialogueId = "RFDArtifactRepeat" })
	const state = service:GetState()
	assert(state.IsShown and state.DisplayName == "New", "new session was lost")
	assert(state.DialogueId == "RFDArtifactRepeat", "resolved id was ignored")
end)

test("duplicate open emits only one start query", function()
	const service, pending = fixture()
	call(service, "Open", "RFDArtifact", {}, {}, "First")
	call(service, "Open", "RFDArtifact", {}, {}, "Second")
	assert(#pending == 1, "duplicate start query")
	respond(pending, "StartDialogue", { CanStart = false, DialogueId = "" })
	assert(not service:GetState().IsShown and not service:GetState().Busy, "denial stayed busy")
end)

test("filtered original index and busy guard select the refuse branch once", function()
	const service, pending = fixture()
	choice(service, pending, { 2 })
	assertPath(service:GetState().Answers, { 2 })
	call(service, "SelectAnswer", 1)
	assert(#pending == 0, "a filtered-out answer was sent")
	call(service, "SelectAnswer", 2)
	call(service, "SelectAnswer", 2)
	assert(#pending == 1 and service:GetState().Busy, "duplicate selection was sent")
	const request = respond(pending, "SelectDialogueAnswer", { Success = true })
	assert(request.AnswerIndex == 2, "display index replaced the original index")
	assertPath(request.Path, { 4 })
	const state = service:GetState()
	assertPath(state.Path, { 4, 2, 1 })
	assert(
		state.Replies[state.ReplyIndex].Text
			== configs.RFDArtifact.Replies[4].Answers[2].Replies[1].Text
	)
end)

test("close discards delayed answers and selection responses", function()
	const service, pending = fixture()
	open(service, pending)
	call(service, "Skip")
	service:Close()
	const afterAnswersClose = #service.Changed.Fired
	respond(pending, "GetDialogueAnswers", { AllowedAnswers = { 1, 2 } })
	assert(#service.Changed.Fired == afterAnswersClose, "late answers changed state")
	choice(service, pending, { 2 })
	call(service, "SelectAnswer", 2)
	service:Close()
	const afterSelectClose = #service.Changed.Fired
	respond(pending, "SelectDialogueAnswer", { Success = true })
	assert(#service.Changed.Fired == afterSelectClose, "late selection changed state")
	assert(not service:GetState().IsShown, "late selection reopened")
end)

test("continue uses branch siblings and closes the leaf", function()
	const service, pending, closed = fixture()
	choice(service, pending, { 1, 2 })
	call(service, "SelectAnswer", 1)
	respond(pending, "SelectDialogueAnswer", { Success = true })
	const before = service:GetState().AnimationId
	call(service, "Continue")
	assertPath(service:GetState().Path, { 4, 1, 2 })
	assert(service:GetState().AnimationId > before, "text change did not restart animation")
	call(service, "Continue")
	assert(not service:GetState().IsShown, "leaf did not close")
	assert(closed[#closed].DialogueId == "RFDArtifact", "close packet used the wrong id")
end)

test("skip with no next choice closes the current branch", function()
	const service, pending = fixture()
	choice(service, pending, { 2 })
	call(service, "SelectAnswer", 2)
	respond(pending, "SelectDialogueAnswer", { Success = true })
	call(service, "Skip")
	assert(not service:GetState().IsShown, "skip escaped a leaf branch")
end)

test("close retains drawable content for the later UI fade", function()
	const service, pending = fixture()
	open(service, pending)
	const before = service:GetState()
	service:Close()
	const state = service:GetState()
	assert(not state.IsShown and not state.Busy, "close must hide immediately")
	assert(
		state.Model == before.Model and state.DisplayName == "Explicit name",
		"close lost portrait"
	)
	assert(
		state.Replies[state.ReplyIndex].Text == before.Replies[before.ReplyIndex].Text,
		"close lost text"
	)
end)

test("denied selection keeps the current choice available", function()
	const service, pending = fixture()
	choice(service, pending, { 2 })
	call(service, "SelectAnswer", 2)
	respond(pending, "SelectDialogueAnswer", { Success = false })
	const state = service:GetState()
	assert(state.IsShown and not state.Busy, "denial closed or wedged the dialogue")
	assertPath(state.Path, { 4 })
	assertPath(state.Answers, { 2 })
end)

test("snapshots preserve past paths and isolate caller mutations", function()
	const service, pending = fixture()
	open(service, pending)
	const snapshot = service:GetState()
	const emitted = service.Changed.Fired[#service.Changed.Fired]
	call(service, "Continue")
	assertPath(snapshot.Path, { 1 })
	assertPath(emitted.Path, { 1 })
	assert(snapshot.ReplyIndex == 1 and emitted.ReplyIndex == 1, "past snapshots were mutated")
	snapshot.Path[1] = 99
	assertPath(service:GetState().Path, { 2 })
	call(service, "Skip")
	respond(pending, "GetDialogueAnswers", { AllowedAnswers = { 2 } })
	const choiceState = service:GetState()
	choiceState.Answers[1] = 1
	assertPath(service:GetState().Answers, { 2 })
end)

test("arbitrary nested choices and answer without replies close", function()
	const service, pending = fixture()
	call(service, "Open", "Deep", {}, {}, "Deep")
	respond(pending, "StartDialogue", { CanStart = true, DialogueId = "Deep" })
	respond(pending, "GetDialogueAnswers", { AllowedAnswers = { 1 } })
	call(service, "SelectAnswer", 1)
	respond(pending, "SelectDialogueAnswer", { Success = true })
	respond(pending, "GetDialogueAnswers", { AllowedAnswers = { 1 } })
	assertPath(service:GetState().Path, { 1, 1, 1 })
	call(service, "SelectAnswer", 1)
	respond(pending, "SelectDialogueAnswer", { Success = true })
	assert(not service:GetState().IsShown, "answer without replies did not close")
end)

for _, entry in tests do
	entry[2]()
	print(`PASS {entry[1]}`)
end
print(`PASS {#tests}/{#tests} tests`)
