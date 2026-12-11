--!strict

const CollectionService = game:GetService("CollectionService")
const ReplicatedStorage = game:GetService("ReplicatedStorage")
const ServerScriptService = game:GetService("ServerScriptService")
const Crane = require(ReplicatedStorage.shared.packages.Crane)
const Tree = require(ReplicatedStorage.shared.dialogue.Tree)
const Markup = require(ReplicatedStorage.shared.dialogue.Markup)
const DialogueConfigs = require(ReplicatedStorage.shared.configs.Dialogues)
const Dialogue = require(ServerScriptService.server["dialogue-classes"].Dialogue)
const DialogueModule = require(ServerScriptService.server["player-modules"].DialogueModule)

const MAX_DISTANCE = 16
const DIALOGUE_TAG = "Dialogue"

type StartRequest = { DialogueId: string, Source: Instance?, Session: number }
type AnswersRequest = { DialogueId: string, Path: { number } }
type SelectRequest = { DialogueId: string, Path: { number }, AnswerIndex: number }
type CloseRequest = { Session: number }

const DialogueService = Crane:CreateService({
	Name = "DialogueService",
})

local function sourcePosition(source: Instance): Vector3?
	if source:IsA("BasePart") then return source.Position end
	if source:IsA("Model") then return source:GetPivot().Position end
	if source:IsA("Attachment") then return source.WorldPosition end
	return nil
end

local function isValidSession(session: number): boolean
	return type(session) == "number"
		and session >= 1
		and session <= 9007199254740991
		and session % 1 == 0
end

function DialogueService:onInit()
	self.Configs = DialogueConfigs :: { [string]: Tree.Config }
	self.Classes = {}
	self.Blocked = {}
end

function DialogueService:onStart()
	self.PlayersService = Crane:GetService("PlayersService")

	for _, module in ServerScriptService.server.dialogues:GetChildren() do
		if module:IsA("ModuleScript") then
			self.Classes[module.Name] = require(module) :: Dialogue.DialogueClass
		end
	end

	for dialogueId, config in self.Configs do
		const valid, message = Markup.Validate(config, dialogueId)
		if not valid then
			self.Blocked[dialogueId] = true
			warn(`[DialogueService] {message}`)
		end
	end

	Crane:GetQuery("StartDialogue").listen(function(request: StartRequest, player: Player)
		return self:HandleStart(request, player)
	end)

	Crane:GetQuery("GetDialogueAnswers").listen(function(request: AnswersRequest, player: Player)
		return self:HandleAnswers(request, player)
	end)

	Crane:GetQuery("SelectDialogueAnswer").listen(function(request: SelectRequest, player: Player)
		return self:HandleSelect(request, player)
	end)

	Crane:GetPacket("CloseDialogue").listen(function(request: CloseRequest, player: Player)
		self:HandleClose(request, player)
	end)
end

function DialogueService:GetConfig(dialogueId: string): Tree.Config?
	return self.Configs[dialogueId]
end

function DialogueService:GetClass(dialogueId: string): Dialogue.DialogueClass
	const config = self.Configs[dialogueId]
	if config == nil then return Dialogue end
	return self.Classes[config.Class] or Dialogue
end

function DialogueService:GetAnswer(
	dialogueId: string,
	path: { number },
	answerIndex: number
): Tree.Answer?
	const config = self.Configs[dialogueId]
	if config == nil then return nil end
	return Tree.GetAnswer(config, path, answerIndex)
end

function DialogueService:IsValidSource(
	source: Instance?,
	player: Player,
	requestedDialogueId: string
): boolean
	if source == nil or not source:IsDescendantOf(workspace) then return false end
	if not CollectionService:HasTag(source, DIALOGUE_TAG) then return false end
	if source:GetAttribute(DIALOGUE_TAG) ~= requestedDialogueId then return false end

	const character = player.Character
	const root = if character
		then character:FindFirstChild("HumanoidRootPart") :: BasePart?
		else nil
	const position = sourcePosition(source)
	if root == nil or position == nil then return false end

	return (position - root.Position).Magnitude <= MAX_DISTANCE
end

function DialogueService:HandleStart(
	request: StartRequest,
	player: Player
): { CanStart: boolean, DialogueId: string }
	const denied = { CanStart = false, DialogueId = "" }
	if not isValidSession(request.Session) then return denied end
	const requestedId = request.DialogueId
	if type(requestedId) ~= "string" or requestedId == "" then return denied end
	if self.Configs[requestedId] == nil or self.Blocked[requestedId] then return denied end

	const playerComponent = self.PlayersService:GetPlayer(player)
	if not playerComponent or not playerComponent.Proxy then return denied end
	if not self:IsValidSource(request.Source, player, requestedId) then return denied end
	const module = playerComponent:GetModule("DialogueModule") :: typeof(DialogueModule)
	if not module:Begin(request.Session) then return denied end

	const started, resolvedId =
		self:GetClass(requestedId)
			:Start(player, requestedId, request.Source :: Instance, playerComponent)
	if not started or self.Configs[resolvedId] == nil or self.Blocked[resolvedId] then
		return denied
	end

	if not module:Start(request.Session, resolvedId, request.Source :: Instance) then
		return denied
	end
	return { CanStart = true, DialogueId = resolvedId }
end

function DialogueService:HandleAnswers(
	request: AnswersRequest,
	player: Player
): { AllowedAnswers: { number } }
	const playerComponent = self.PlayersService:GetPlayer(player)
	if not playerComponent then return { AllowedAnswers = {} } end

	const config = self.Configs[request.DialogueId]
	if config == nil or self.Blocked[request.DialogueId] then return { AllowedAnswers = {} } end
	if Tree.GetReply(config, request.Path) == nil then return { AllowedAnswers = {} } end

	const module = playerComponent:GetModule("DialogueModule") :: typeof(DialogueModule)
	return { AllowedAnswers = module:GetAnswers(request.DialogueId, request.Path) }
end

function DialogueService:HandleSelect(request: SelectRequest, player: Player): { Success: boolean }
	const playerComponent = self.PlayersService:GetPlayer(player)
	if not playerComponent then return { Success = false } end

	const config = self.Configs[request.DialogueId]
	if config == nil or self.Blocked[request.DialogueId] then return { Success = false } end
	if Tree.GetAnswer(config, request.Path, request.AnswerIndex) == nil then
		return { Success = false }
	end

	const module = playerComponent:GetModule("DialogueModule") :: typeof(DialogueModule)
	return { Success = module:SelectAnswer(request.DialogueId, request.Path, request.AnswerIndex) }
end

function DialogueService:HandleClose(request: CloseRequest, player: Player)
	if not isValidSession(request.Session) then return end
	const playerComponent = self.PlayersService:GetPlayer(player)
	if not playerComponent then return end

	const module = playerComponent:GetModule("DialogueModule") :: typeof(DialogueModule)
	module:Close(request.Session)
end

return DialogueService
