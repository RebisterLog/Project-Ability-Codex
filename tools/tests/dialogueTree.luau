const Tree = require("../../src/shared/dialogue/Tree")
const RFDArtifact = require("../../src/shared/configs/Dialogues/RFDArtifact")
const RFDArtifactRepeat = require("../../src/shared/configs/Dialogues/RFDArtifactRepeat")

const DialogueConfigs = {
	RFDArtifact = RFDArtifact,
	RFDArtifactRepeat = RFDArtifactRepeat,
}

local function assertPath(actual, expected)
	assert(actual ~= nil, "expected a path")
	assert(#actual == #expected, `expected path length {#expected}, got {#actual}`)

	for index, value in expected do
		assert(actual[index] == value, `path differs at position {index}`)
	end
end

local tests = {}

local function test(name: string, body: () -> ())
	table.insert(tests, { name, body })
end

test("testRootShape", function()
	const root = DialogueConfigs.RFDArtifact
	const replies = root.Replies

	assert(#replies == 4, "root config must have four replies")
	const choice = replies[4]

	assert(choice.Answers ~= nil, "reply 4 must have answers")
	assert(#choice.Answers == 2, "reply 4 must have two answers")
	assert(choice.Answers[1].Handler == "Accept", "first answer handler must be Accept")
	assert(choice.Answers[1].Params ~= nil, "first answer must carry params")
	assert(choice.Answers[1].Params.QuestId == "Test", "first answer QuestId must be Test")
	assert(#choice.Answers[1].Replies == 2, "Accept must have two nested replies")
	assert(choice.Answers[2].Handler == nil, "second answer must not have a handler")
	assert(#choice.Answers[2].Replies == 1, "Refuse must have one nested reply")
	assert(DialogueConfigs.RFDArtifactRepeat.Class == "RFDArtifact", "repeat config Class mismatch")
end)

test("testGetReply", function()
	const root = DialogueConfigs.RFDArtifact
	const fourth = root.Replies[4]
	const branch = fourth.Answers[1].Replies

	assert(Tree.GetReply(root, { 4 }) == fourth, "GetReply must return reply 4")
	assert(Tree.GetReply(root, { 4, 1, 1 }) == branch[1], "GetReply must return nested reply 4.1.1")
	assert(Tree.GetReply(root, { 4, 1, 2 }) == branch[2], "GetReply must return nested reply 4.1.2")
end)

test("testEnterAnswerBranch", function()
	assertPath(Tree.EnterAnswer({ 4 }, 1), { 4, 1, 1 })
end)

test("testContinueSibling", function()
	const root = DialogueConfigs.RFDArtifact

	assertPath(Tree.Continue(root, { 4, 1, 1 }), { 4, 1, 2 })
	assert(Tree.Continue(root, { 4, 1, 2 }) == nil, "leaf reply must close")
end)

test("testFindNextChoice", function()
	const root = DialogueConfigs.RFDArtifact

	assertPath(Tree.FindNextChoice(root, { 2 }), { 4 })
	assert(Tree.FindNextChoice(root, { 4 }) == nil, "reply 4 is the last choice")
	assert(Tree.FindNextChoice(root, { 4, 1, 2 }) == nil, "branch has no later choice")
end)

test("testFindNextChoiceStaysInCurrentBranch", function()
	const branching = {
		Class = "Branching",
		Replies = {
			{ Text = "start" },
			{
				Text = "ask",
				Answers = {
					{
						Text = "yes",
						Replies = {
							{ Text = "child", Answers = { { Text = "deep" } } },
						},
					},
				},
			},
			{ Text = "plain" },
			{
				Text = "later",
				Answers = {
					{
						Text = "go",
						Replies = {
							{ Text = "first" },
							{ Text = "second", Answers = { { Text = "pick" } } },
						},
					},
				},
			},
		},
	}
	const path = { 2 }

	assertPath(Tree.FindNextChoice(branching, { 1 }), { 2 })
	assertPath(Tree.FindNextChoice(branching, path), { 4 })
	assert(
		Tree.FindNextChoice(branching, { 2, 1, 1 }) == nil,
		"nested choice must not leak to parent branch"
	)
	assert(
		Tree.FindNextChoice(branching, { 4 }) == nil,
		"nested choice must not be found from parent"
	)
	assertPath(Tree.FindNextChoice(branching, { 4, 1, 1 }), { 4, 1, 2 })
	assert(#path == 1 and path[1] == 2, "FindNextChoice must not mutate its input path")
end)

test("testInvalidPathReturnsNil", function()
	const root = DialogueConfigs.RFDArtifact

	assert(Tree.GetReply(root, { 99 }) == nil, "out-of-range root reply must be nil")
	assert(Tree.GetReply(root, { 4, 99, 1 }) == nil, "out-of-range answer must be nil")
end)

test("testGetAnswerRejectsOutOfRange", function()
	const root = DialogueConfigs.RFDArtifact

	assert(
		Tree.GetAnswer(root, { 4 }, 1) == root.Replies[4].Answers[1],
		"GetAnswer must return answer 1"
	)
	assert(Tree.GetAnswer(root, { 4 }, 3) == nil, "answer index 3 does not exist")
	assert(Tree.GetAnswer(root, { 4, 1, 1 }, 1) == nil, "nested leaf has no answers")
end)

for _, entry in tests do
	entry[2]()
	print(`PASS {entry[1]}`)
end

print(`PASS {#tests}/{#tests} tests`)
