const Markup = require("../../src/shared/dialogue/Markup")
const RFDArtifact = require("../../src/shared/configs/Dialogues/RFDArtifact")

local function near(actual: number?, expected: number, label: string)
	assert(
		actual ~= nil and math.abs(actual - expected) < 1e-9,
		`{label}: expected {expected}, got {tostring(actual)}`
	)
end

-- Lune 0.11 predates utf8.graphemes; fall back to codepoint byte ranges there.
local function graphemes(text: string): { string }
	const result = {}

	if utf8.graphemes ~= nil then
		for first, last in utf8.graphemes(text) do
			table.insert(result, string.sub(text, first, last))
		end
	else
		const starts = {}
		for index in utf8.codes(text) do
			table.insert(starts, index)
		end

		for index, first in starts do
			const last = if index < #starts then starts[index + 1] - 1 else #text
			table.insert(result, string.sub(text, first, last))
		end
	end

	return result
end

local function cloneReplies(replies)
	const copy = table.create(#replies)

	for index, reply in replies do
		const node = { Text = reply.Text }

		if reply.Answers ~= nil then
			const answers = table.create(#reply.Answers)

			for answerIndex, answer in reply.Answers do
				const entry = { Text = answer.Text }
				if answer.Replies ~= nil then entry.Replies = cloneReplies(answer.Replies) end
				answers[answerIndex] = entry
			end

			node.Answers = answers
		end

		copy[index] = node
	end

	return copy
end

local function configWithBadMarkup(path: { number }, text: string)
	const config = { Class = RFDArtifact.Class, Replies = cloneReplies(RFDArtifact.Replies) }
	local node
	local container = config.Replies

	for position, index in path do
		if position % 2 == 1 then
			node = container[index]
			container = node.Replies
		else
			const answer = node.Answers[index]
			container = answer.Replies
		end
	end

	node.Text = text
	return config
end

local tests = {}

local function test(name: string, body: () -> ())
	table.insert(tests, { name, body })
end

test("testNestedStyleAndColor", function()
	const tokens = Markup.Parse('<b><font color="#FF0000">xy</font></b>', 0.1)

	assert(#tokens == 2, "expected two graphemes")
	assert(tokens[1].Kind == "Grapheme", "first token must be a grapheme")
	assert(tokens[1].Text == "x", "first grapheme must be x")
	assert(tokens[1].Bold == true, "bold style must apply to the first grapheme")
	assert(tokens[1].Color == "#FF0000", "font color must apply to the first grapheme")
	near(tokens[1].At, 0, "first At")
	assert(tokens[2].Kind == "Grapheme", "second token must be a grapheme")
	assert(tokens[2].Text == "y", "second grapheme must be y")
	assert(tokens[2].Bold == true, "bold style must survive nesting")
	assert(tokens[2].Color == "#FF0000", "font color must survive nesting")
	near(tokens[2].At, 0.1, "second At")
end)

test("testSpeedPauseTiming", function()
	const tokens, duration = Markup.Parse("<speed=0.04>ab</speed><pause=0.35/>c", 0.1)

	assert(#tokens == 4, "expected two graphemes, a pause and a trailing grapheme")
	assert(tokens[1].Kind == "Grapheme" and tokens[1].Text == "a", "first grapheme must be a")
	near(tokens[1].At, 0, "a At")
	assert(tokens[2].Kind == "Grapheme" and tokens[2].Text == "b", "second grapheme must be b")
	near(tokens[2].At, 0.04, "b At")
	assert(tokens[3].Kind == "Pause", "third token must be a pause")
	near(tokens[3].At, 0.08, "pause At")
	assert(tokens[4].Kind == "Grapheme" and tokens[4].Text == "c", "last grapheme must be c")
	near(tokens[4].At, 0.43, "c At")
	near(duration, 0.53, "total duration")
end)

test("testCyrillicEmojiAndRepeatedChars", function()
	const text = "Привет🙂ра"
	const expected = graphemes(text)
	const tokens = Markup.Parse(text, 0.1)

	assert(#expected < #text, "utf8 grapheme count must be smaller than byte length")
	assert(#tokens == #expected, "each grapheme must produce exactly one token")

	for index, grapheme in expected do
		assert(tokens[index].Kind == "Grapheme", `token {index} must be a grapheme`)
		assert(tokens[index].Text == grapheme, `token {index} must preserve grapheme {grapheme}`)
	end

	const banana = Markup.Parse("banana", 0.1)
	assert(#banana == 6, "banana must produce six tokens")

	for index, char in { "b", "a", "n", "a", "n", "a" } do
		assert(banana[index].Text == char, `banana token {index} must be {char}`)
	end
end)

test("testEntitiesAndLineBreak", function()
	const tokens = Markup.Parse("&lt;b&gt;&amp;<br/>x", 0.1)

	assert(#tokens == 6, "expected four entity graphemes, a line break and x")
	const expected = { "<", "b", ">", "&" }

	for index, char in expected do
		assert(tokens[index].Kind == "Grapheme", `entity token {index} must be a grapheme`)
		assert(tokens[index].Text == char, `entity token {index} must be {char}`)
		assert(tokens[index].Bold ~= true, `entity token {index} must not be bold`)
		assert(tokens[index].Color == nil, `entity token {index} must not be colored`)
	end

	assert(tokens[5].Kind == "LineBreak", "fifth token must be a line break")
	assert(tokens[6].Kind == "Grapheme" and tokens[6].Text == "x", "last token must be x")
end)

test("testValidateReportsDialogueAndReplyContext", function()
	const rootConfig = configWithBadMarkup({ 1 }, "<b>x")
	const ok, message = Markup.Validate(rootConfig, "RFDArtifact")

	assert(ok == false, "unclosed tag must fail validation")
	assert(message ~= nil, "failure must carry a message")
	assert(string.find(message, "RFDArtifact", 1, true) ~= nil, "message must name the dialogue")
	assert(string.find(message, "reply 1", 1, true) ~= nil, "message must name the reply index")

	const nested = configWithBadMarkup({ 4, 1, 1 }, "<b>x")
	const nestedOk, nestedMessage = Markup.Validate(nested, "RFDArtifact")
	assert(nestedOk == false, "nested unclosed tag must fail validation")
	assert(
		nestedMessage ~= nil
			and string.find(nestedMessage, "Dialogue RFDArtifact reply 4.1.1", 1, true) ~= nil,
		"message must carry the full nested path"
	)

	const validOk = Markup.Validate(RFDArtifact, "RFDArtifact")
	assert(validOk == true, "the shipped config must validate")
end)

test("testUnknownTagFails", function()
	const config = configWithBadMarkup({ 4, 1, 1 }, "<nope>x</nope>")
	const ok, message = Markup.Validate(config, "RFDArtifact")

	assert(ok == false, "unknown tag must fail validation")
	assert(
		message ~= nil and string.find(message, "Dialogue RFDArtifact reply 4.1.1", 1, true) ~= nil,
		"unknown tag message must carry the full nested path"
	)
end)

for _, entry in tests do
	entry[2]()
	print(`PASS {entry[1]}`)
end

print(`PASS {#tests}/{#tests} tests`)
