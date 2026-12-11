--!strict

const ReplicatedStorage = game:GetService("ReplicatedStorage")
const Fusion = require(ReplicatedStorage.shared.packages.Fusion)
const Tree = require(ReplicatedStorage.shared.dialogue.Tree)
const Button = require(script.Parent.Parent.utils.Button)
const DialogueView = require(script.Parent.Parent.views.DialogueView)
const peek = Fusion.peek

return {
	fusion = Fusion,
	controls = { IsShown = true, Busy = false, Filtered = false, Portrait = true, Restart = false },
	story = function(props)
		const scope = Fusion.scoped(Fusion, { Button = Button })
		table.insert(props.scope, function()
			Fusion.doCleanup(scope)
		end)
		const model = scope:New("Model")({
			Name = "StoryPortrait",
			[Fusion.Children] = {
				scope:New("Part")({
					Name = "Body",
					Anchored = true,
					Size = Vector3.new(3, 4, 1.5),
					Color = Color3.fromRGB(72, 94, 150),
				}),
				scope:New("Part")({
					Name = "Head",
					Anchored = true,
					Shape = Enum.PartType.Ball,
					Size = Vector3.new(2, 2, 2),
					Position = Vector3.new(0, 3, 0),
					Color = Color3.fromRGB(240, 200, 158),
				}),
			},
		})
		const config = {
			Replies = {
				{ Text = "There is no time for this!<br/>We need to find the last artifact." },
				{
					Text = 'Привет🙂 banana аа! <b>Жирный <i>курсив</i></b><br/><br/><font color="#FFD166">Цвет &lt;b&gt; &amp; пробелы</font><pause=0.35/><speed=0.08> Медленно…</speed>',
				},
				{
					Text = "Что ты выберешь? 🙂",
					Answers = {
						{
							Text = "I'll stay and look around!",
							Replies = {
								{ Text = "Accepted. Продолжай!" },
								{ Text = "The artifact is waiting." },
							},
						},
						{
							Text = "Refuse — ответ №2",
							Replies = {
								{ Text = "Ветка второго ответа. Пока! 🙂" },
							},
						},
					},
				},
			},
		}
		const path = scope:Value({ 1 })
		const animationId = scope:Value(1)
		scope:Observer(props.controls.Restart):onChange(function()
			animationId:set(peek(animationId) + 1)
		end)
		local function navigate(nextPath: { number }?)
			if nextPath then
				path:set(nextPath)
				animationId:set(peek(animationId) + 1)
			else
				props.controls.IsShown:set(false)
			end
		end
		const state = scope:Computed(function(use)
			const currentPath = use(path)
			local replies = config.Replies
			for index = 1, #currentPath - 1, 2 do
				replies = replies[currentPath[index]].Answers[currentPath[index + 1]].Replies
			end
			const replyIndex = currentPath[#currentPath]
			const reply = replies[replyIndex]
			return {
				IsShown = use(props.controls.IsShown),
				DialogueId = "Story",
				Model = if use(props.controls.Portrait) then model else nil,
				DisplayName = "RFD Real Name",
				Replies = replies,
				ReplyIndex = replyIndex,
				Path = currentPath,
				Answers = if reply.Answers
					then (if use(props.controls.Filtered) then { 2 } else { 1, 2 })
					else {},
				Busy = use(props.controls.Busy),
				AnimationId = use(animationId),
			}
		end)
		return scope:New("Frame")({
			Name = "DialogueStory",
			BackgroundColor3 = Color3.fromRGB(32, 32, 32),
			BorderSizePixel = 0,
			Size = UDim2.fromScale(1, 1),
			Parent = props.target,
			[Fusion.Children] = DialogueView(scope, {
				State = state,
				OnContinue = function()
					navigate(Tree.Continue(config, peek(path)))
				end,
				OnSkip = function()
					navigate(Tree.FindNextChoice(config, peek(path)))
				end,
				OnSelectAnswer = function(answerIndex: number)
					navigate(Tree.EnterAnswer(peek(path), answerIndex))
				end,
				OnClose = function()
					props.controls.IsShown:set(false)
				end,
			}),
		})
	end,
}
