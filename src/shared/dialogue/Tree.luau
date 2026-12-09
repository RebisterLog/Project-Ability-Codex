--!strict

const Tree = {}

export type Answer = {
	Text: string,
	Handler: string?,
	Params: { [string]: any }?,
	Replies: { Reply }?,
}

export type Reply = {
	Text: string,
	Answers: { Answer }?,
	Replies: { Reply }?,
}

export type Config = {
	Class: string,
	Replies: { Reply },
}

local function withSuffix(path: { number }, first: number, second: number?): { number }
	const length = #path
	const result = table.create(length + if second == nil then 1 else 2)

	for index = 1, length do
		result[index] = path[index]
	end

	result[length + 1] = first

	if second ~= nil then result[length + 2] = second end

	return result
end

local function walk(config: Config, path: { number }, length: number): ({ Reply }?, Reply?)
	local replies: { Reply }? = config.Replies
	local reply: Reply? = nil

	for position = 1, length do
		const index = path[position]

		if position % 2 == 1 then
			if replies == nil then return nil, nil end
			reply = replies[index]
			if reply == nil then return nil, nil end
			replies = reply.Replies
		else
			if reply == nil then return nil, nil end
			const answers = reply.Answers
			if answers == nil then return nil, nil end
			const answer = answers[index]
			if answer == nil then return nil, nil end
			reply = nil
			replies = answer.Replies
		end
	end

	return replies, reply
end

function Tree.GetReply(config: Config, path: { number }): Reply?
	const last = #path

	if last == 0 or last % 2 == 0 then return nil end

	return select(2, walk(config, path, last))
end

function Tree.GetAnswer(config: Config, path: { number }, answerIndex: number): Answer?
	const reply = Tree.GetReply(config, path)
	const answers = reply and reply.Answers

	return if answers ~= nil then answers[answerIndex] else nil
end

function Tree.Continue(config: Config, path: { number }): { number }?
	const last = #path

	if last == 0 or last % 2 == 0 then return nil end

	const replies = walk(config, path, last - 1)
	const nextIndex = path[last] + 1

	if replies == nil or replies[nextIndex] == nil then return nil end

	const nextPath = table.create(last)

	for index = 1, last - 1 do
		nextPath[index] = path[index]
	end

	nextPath[last] = nextIndex

	return nextPath
end

local function collectChoices(replies: { Reply }, prefix: { number }, choices: { { number } })
	for index, reply in replies do
		const path = withSuffix(prefix, index)
		const answers = reply.Answers

		if answers ~= nil and #answers > 0 then table.insert(choices, path) end
		if reply.Replies ~= nil then collectChoices(reply.Replies, path, choices) end

		if answers ~= nil then
			for answerIndex, answer in answers do
				if answer.Replies ~= nil then
					collectChoices(answer.Replies, withSuffix(path, answerIndex), choices)
				end
			end
		end
	end
end

local function isAfter(candidate: { number }, path: { number }): boolean
	for index = 1, math.min(#candidate, #path) do
		if candidate[index] ~= path[index] then return candidate[index] > path[index] end
	end

	return #candidate > #path
end

function Tree.FindNextChoice(config: Config, path: { number }): { number }?
	const choices: { { number } } = {}

	collectChoices(config.Replies, {}, choices)

	for _, candidate in choices do
		if isAfter(candidate, path) then return candidate end
	end

	return nil
end

function Tree.EnterAnswer(path: { number }, answerIndex: number): { number }
	return withSuffix(path, answerIndex, 1)
end

return Tree
