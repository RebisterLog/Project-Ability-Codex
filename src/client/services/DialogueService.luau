--!strict

const ReplicatedStorage = game:GetService("ReplicatedStorage")
const Crane = require(ReplicatedStorage.shared.packages.Crane)
const Signal = require(ReplicatedStorage.shared.packages.Signal)
const Tree = require(ReplicatedStorage.shared.dialogue.Tree)
const DialogueConfigs = require(ReplicatedStorage.shared.configs.Dialogues)

export type State = {
	IsShown: boolean,
	DialogueId: string?,
	Model: Model?,
	DisplayName: string,
	Replies: { Tree.Reply },
	ReplyIndex: number,
	Path: { number },
	Answers: { number },
	Busy: boolean,
	AnimationId: number,
}

const DialogueService = Crane:CreateService({ Name = "DialogueService" })

local function matchesRequest(
	service: typeof(DialogueService),
	session: number,
	dialogueId: string,
	path: { number }
): boolean
	const state = service.State
	if service.SessionToken ~= session or state.DialogueId ~= dialogueId then return false end
	if #state.Path ~= #path then return false end
	for index, value in path do
		if state.Path[index] ~= value then return false end
	end
	return true
end

local function changed(service: typeof(DialogueService))
	service.Changed:Fire(service:GetState())
end

local function showReply(
	service: typeof(DialogueService),
	path: { number },
	replies: { Tree.Reply }
)
	const replyIndex = path[#path]
	const reply = replies[replyIndex]
	if reply == nil then
		service:Close()
		return
	end

	const state = service.State
	state.Path = path
	state.Replies = replies
	state.ReplyIndex = replyIndex
	state.Answers = {}
	state.AnimationId += 1
	state.Busy = reply.Answers ~= nil and #reply.Answers > 0
	const session = service.SessionToken
	const dialogueId = state.DialogueId :: string
	const requestPath = table.clone(path)
	changed(service)
	if not state.Busy then return end

	const response = service.AnswersQuery.invoke({ DialogueId = dialogueId, Path = requestPath })
	if not matchesRequest(service, session, dialogueId, requestPath) then return end
	state.Answers = table.clone(response.AllowedAnswers)
	state.Busy = false
	changed(service)
end

function DialogueService:onInit()
	self.SessionToken = 0
	self.Changed = Signal()
	self.State = {
		IsShown = false,
		DisplayName = "",
		Replies = {},
		ReplyIndex = 0,
		Path = {},
		Answers = {},
		Busy = false,
		AnimationId = 0,
	} :: State
end

function DialogueService:onStart()
	self.StartQuery = Crane:GetQuery("StartDialogue")
	self.AnswersQuery = Crane:GetQuery("GetDialogueAnswers")
	self.SelectQuery = Crane:GetQuery("SelectDialogueAnswer")
	self.ClosePacket = Crane:GetPacket("CloseDialogue")
end

function DialogueService:GetState(): State
	const snapshot = table.clone(self.State)
	snapshot.Replies = table.clone(snapshot.Replies)
	snapshot.Path = table.clone(snapshot.Path)
	snapshot.Answers = table.clone(snapshot.Answers)
	return snapshot
end

function DialogueService:Open(
	requestedDialogueId: string,
	source: Instance,
	model: Model,
	displayName: string
)
	if self.State.Busy then return end
	if self.State.IsShown then self:Close() end
	self.SessionToken += 1
	self.State = {
		IsShown = false,
		DialogueId = requestedDialogueId,
		Model = model,
		DisplayName = displayName,
		Replies = {},
		ReplyIndex = 0,
		Path = {},
		Answers = {},
		Busy = true,
		AnimationId = self.State.AnimationId,
	}
	const session = self.SessionToken
	const path = table.clone(self.State.Path)
	changed(self)
	const response = self.StartQuery.invoke({
		DialogueId = requestedDialogueId,
		Source = source,
		Session = session,
	})
	if not matchesRequest(self, session, requestedDialogueId, path) then return end
	if not response.CanStart then
		self:Close()
		return
	end

	self.State.DialogueId = response.DialogueId
	self.State.IsShown = true
	showReply(self, { 1 }, DialogueConfigs[response.DialogueId].Replies)
end

function DialogueService:Continue()
	const state = self.State
	if not state.IsShown or state.Busy then return end
	const path = Tree.Continue(DialogueConfigs[state.DialogueId :: string], state.Path)
	if path == nil then
		self:Close()
		return
	end
	showReply(self, path, state.Replies)
end

function DialogueService:Skip()
	const state = self.State
	if not state.IsShown or state.Busy then return end
	const path = Tree.FindNextChoice(DialogueConfigs[state.DialogueId :: string], state.Path)
	if path == nil then
		self:Close()
		return
	end
	showReply(self, path, state.Replies)
end

function DialogueService:SelectAnswer(answerIndex: number)
	const state = self.State
	if not state.IsShown or state.Busy or not table.find(state.Answers, answerIndex) then return end
	const currentReply = state.Replies[state.ReplyIndex]
	const answer = (currentReply.Answers :: { Tree.Answer })[answerIndex]
	const session = self.SessionToken
	const dialogueId = state.DialogueId :: string
	const path = table.clone(state.Path)
	state.Busy = true
	changed(self)
	const response = self.SelectQuery.invoke({
		DialogueId = dialogueId,
		Path = path,
		AnswerIndex = answerIndex,
	})
	if not matchesRequest(self, session, dialogueId, path) then return end
	if not response.Success then
		state.Busy = false
		changed(self)
		return
	end
	const replies = answer.Replies
	if replies == nil or #replies == 0 then
		self:Close()
		return
	end
	showReply(self, Tree.EnterAnswer(path, answerIndex), replies)
end

function DialogueService:Close()
	const state = self.State
	const session = if state.IsShown or state.Busy then self.SessionToken else nil
	self.SessionToken += 1
	state.IsShown = false
	state.Busy = false
	changed(self)
	if session ~= nil then self.ClosePacket.send({ Session = session }) end
end

return DialogueService
