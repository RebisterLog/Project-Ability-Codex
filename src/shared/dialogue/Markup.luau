--!strict

const Markup = {}
const Tree = require("./Tree")

export type Token = {
	Kind: "Grapheme" | "Pause" | "LineBreak",
	Text: string?,
	Color: string?,
	Bold: boolean?,
	Italic: boolean?,
	At: number,
}

type Frame = {
	Kind: "b" | "i" | "font" | "speed",
	Bold: boolean?,
	Color: string?,
	Speed: number?,
}

type ParseResult = {
	Ok: boolean,
	Tokens: { Token },
	Duration: number,
	Error: string?,
}

local function fail(message: string): ParseResult
	return { Ok = false, Tokens = {}, Duration = 0, Error = message }
end

local function forGraphemes(text: string, callback: (number, number) -> ())
	-- Lune's older Luau has no utf8.graphemes; Roblox does.
	const iterator = utf8.graphemes

	if iterator ~= nil then
		for first, last in iterator(text) do
			callback(first, last)
		end
		return
	end

	const starts = {}
	for index in utf8.codes(text) do
		table.insert(starts, index)
	end

	for index, first in starts do
		callback(first, if index < #starts then starts[index + 1] - 1 else #text)
	end
end

local function parse(text: string, defaultSpeed: number): ParseResult
	const tokens: { Token } = {}
	const pieces: { string } = {}
	const stack: { Frame } = {}

	local time = 0
	local speed = defaultSpeed
	local bold = false
	local italic = false
	local color: string? = nil

	local function flush()
		if #pieces == 0 then return end

		const chunk = table.concat(pieces)
		table.clear(pieces)

		forGraphemes(chunk, function(first, last)
			tokens[#tokens + 1] = {
				Kind = "Grapheme",
				Text = string.sub(chunk, first, last),
				Color = color,
				Bold = if bold then true else nil,
				Italic = if italic then true else nil,
				At = time,
			}
			time += speed
		end)
	end

	local function closeTag(kind: "b" | "i" | "font" | "speed", content: string): string?
		const frame = stack[#stack]

		if frame == nil or frame.Kind ~= kind then return `unexpected tag <{content}>` end

		if kind == "b" then
			bold = frame.Bold :: boolean
		elseif kind == "i" then
			italic = frame.Bold :: boolean
		elseif kind == "font" then
			color = frame.Color
		else
			speed = frame.Speed :: number
		end

		table.remove(stack)
		return nil
	end

	local index = 1

	while index <= #text do
		const byte = string.sub(text, index, index)

		if byte == "<" then
			flush()
			const close = string.find(text, ">", index + 1, true)

			if close == nil then return fail("unclosed tag") end

			const content = string.sub(text, index + 1, close - 1)
			const fontColor = string.match(content, '^font color="(#%x%x%x%x%x%x)"$')
			const speedValue = string.match(content, "^speed=(%d+%.?%d*)$")
			const pauseValue = string.match(content, "^pause=(%d+%.?%d*)/$")

			if content == "b" then
				stack[#stack + 1] = { Kind = "b", Bold = bold }
				bold = true
			elseif content == "/b" then
				const message = closeTag("b", content)
				if message ~= nil then return fail(message) end
			elseif content == "i" then
				stack[#stack + 1] = { Kind = "i", Bold = italic }
				italic = true
			elseif content == "/i" then
				const message = closeTag("i", content)
				if message ~= nil then return fail(message) end
			elseif fontColor ~= nil then
				stack[#stack + 1] = { Kind = "font", Color = color }
				color = fontColor
			elseif content == "/font" then
				const message = closeTag("font", content)
				if message ~= nil then return fail(message) end
			elseif speedValue ~= nil then
				stack[#stack + 1] = { Kind = "speed", Speed = speed }
				speed = tonumber(speedValue) :: number
			elseif content == "/speed" then
				const message = closeTag("speed", content)
				if message ~= nil then return fail(message) end
			elseif content == "br/" then
				tokens[#tokens + 1] = { Kind = "LineBreak", At = time }
			elseif pauseValue ~= nil then
				tokens[#tokens + 1] = { Kind = "Pause", At = time }
				time += tonumber(pauseValue) :: number
			else
				return fail(`unknown tag <{content}>`)
			end

			index = close + 1
		elseif byte == "&" then
			if string.sub(text, index, index + 3) == "&lt;" then
				table.insert(pieces, "<")
				index += 4
			elseif string.sub(text, index, index + 3) == "&gt;" then
				table.insert(pieces, ">")
				index += 4
			elseif string.sub(text, index, index + 4) == "&amp;" then
				table.insert(pieces, "&")
				index += 5
			else
				table.insert(pieces, byte)
				index += 1
			end
		else
			table.insert(pieces, byte)
			index += 1
		end
	end

	flush()

	if #stack > 0 then return fail(`unclosed tag <{stack[#stack].Kind}>`) end

	return { Ok = true, Tokens = tokens, Duration = time }
end

function Markup.Parse(text: string, defaultSpeed: number): ({ Token }, number)
	const result = parse(text, defaultSpeed)

	if not result.Ok then error(result.Error :: string) end

	return result.Tokens, result.Duration
end

local function validateText(
	text: string,
	dialogueId: string,
	kind: string,
	path: string
): (boolean, string?)
	const result = parse(text, 0.1)

	if result.Ok then return true, nil end

	return false, `Dialogue {dialogueId} {kind} {path}: {result.Error}`
end

local function validateReplies(
	replies: { Tree.Reply },
	dialogueId: string,
	prefix: string
): (boolean, string?)
	for replyIndex, reply in replies do
		const replyPath = if prefix == "" then tostring(replyIndex) else `{prefix}.{replyIndex}`
		const replyOk, replyError = validateText(reply.Text, dialogueId, "reply", replyPath)
		if not replyOk then return false, replyError end

		if reply.Answers ~= nil then
			for answerIndex, answer in reply.Answers do
				const answerPath = `{replyPath}.{answerIndex}`
				const answerOk, answerError =
					validateText(answer.Text, dialogueId, "answer", answerPath)
				if not answerOk then return false, answerError end

				if answer.Replies ~= nil then
					const branchOk, branchError =
						validateReplies(answer.Replies, dialogueId, answerPath)
					if not branchOk then return false, branchError end
				end
			end
		end

		if reply.Replies ~= nil then
			const branchOk, branchError = validateReplies(reply.Replies, dialogueId, replyPath)
			if not branchOk then return false, branchError end
		end
	end

	return true, nil
end

function Markup.Validate(config: Tree.Config, dialogueId: string): (boolean, string?)
	return validateReplies(config.Replies, dialogueId, "")
end

return Markup
