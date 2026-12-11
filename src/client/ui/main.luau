const Players = game:GetService("Players")
const ReplicatedStorage = game:GetService("ReplicatedStorage")
const RunService = game:GetService("RunService")
const StarterPlayer = game:GetService("StarterPlayer")
const UserInputService = game:GetService("UserInputService")

const LocalPlayer = Players.LocalPlayer

const GameData = require(ReplicatedStorage.shared.schemas.GameData)
const LoadingScreen = require(StarterPlayer.StarterPlayerScripts.client.ui.views.LoadingScreen)
const PlayerData = require(ReplicatedStorage.shared.schemas.PlayerData)
const Proxy = require(ReplicatedStorage.shared.packages.Proxy)
const PlayerGui = LocalPlayer:WaitForChild("PlayerGui")

const Router = require(script.Parent.utils.Router)

const Fusion = require(ReplicatedStorage.shared.packages.Fusion)

const Children = Fusion.Children
const scoped = Fusion.scoped
const peek = Fusion.peek
type UsedAs<T> = Fusion.UsedAs<T>

-- Components
const Button = require(script.Parent.utils.Button)
const AmmoComponent = require(script.Parent.components.AmmoComponent)
const ChargesComponent = require(script.Parent.components.ChargesComponent)
const DialogueComponent = require(script.Parent.components.DialogueComponent)
const HamonComponent = require(script.Parent.components.HamonComponent)
const Helix = require(script.Parent.utils.Helix)
const InventoryComponent = require(script.Parent.components.InventoryComponent)
const QuestsComponent = require(script.Parent.components.QuestsComponent)
const PlayerHUDComponent = require(script.Parent.components.PlayerHUDComponent)
const PreloadingComponent = require(script.Parent.components.PreloadingComponent)
const Settings = require(script.Parent.components.Settings)
const Shadow = require(script.Parent.utils.Shadow)
const SkillBarComponent = require(script.Parent.components.SkillBarComponent)

const scope = scoped(Fusion, {
	Button = Button,
	Helix = Helix,
	Shadow = Shadow,
})

const Statements = {
	Loading = scope:Value(false),
}

scope.Statements = Statements

return function(
	playerProxy: Proxy.ProxyTab<PlayerData.PlayerData>,
	gameProxy: Proxy.ProxyTab<GameData.GameData>
)
	const proxies = {
		PlayerProxy = playerProxy,
		GameProxy = gameProxy,
	}

	const router = Router.new(scope)

	const toggleQuestPage = function()
		if router.CurrentPage and router.CurrentPage.Props.Name == "Quests" then
			router:SwitchPage("PlayerHUD", nil)
		else
			router:SwitchPage("Quests", nil)
		end
	end

	table.insert(
		scope,
		UserInputService.InputBegan:Connect(function(input, gameProcessed)
			if gameProcessed or input.KeyCode ~= Enum.KeyCode.P then return end
			toggleQuestPage()
		end)
	)

	router:ProvidePages({
		{
			Name = "LoadingScreen",
			Page = function(pageScope)
				pageScope.Text = pageScope:Value("")
				pageScope.Progress = pageScope:Value(-1)

				return LoadingScreen(pageScope, {
					IsShown = scope.Statements.Loading,
					Text = pageScope.Text,
					Progress = pageScope.Progress,
				})
			end,

			OnEnter = function(
				pageScope,
				instance,
				data: { Text: UsedAs<string>?, Progress: UsedAs<number>? }?
			)
				scope.Statements.Loading:set(true)

				if data and data.Text then
					--pageScope:Observer()
				end

				-- pageScope.Text:set(data.Text)
				-- pageScope.Progress:set(data.Progress)
			end,

			OnLeave = function(pageScope)
				scope.Statements.Loading:set(false)
			end,
		},
		{
			Name = "PlayerHUD",
			Page = function(pageScope)
				ChargesComponent(pageScope, playerProxy, gameProxy)

				return {
					PlayerHUDComponent(pageScope, proxies, router),
					SkillBarComponent(pageScope, playerProxy, gameProxy),
				}
			end,
		},
		{
			Name = "Inventory",
			Page = InventoryComponent(scope, proxies, router),
		},
		{
			Name = "Quests",
			Page = QuestsComponent(scope, proxies),
		},
	})

	return scope:New("ScreenGui")({
		Name = "Root",

		IgnoreGuiInset = true,
		Parent = PlayerGui,
		ResetOnSpawn = false,
		--	ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets,

		[Children] = {
			RootRouter = router:Render("PlayerHUD"),
			PreloadingComponent = PreloadingComponent(scope, proxies, router),
			DialogueComponent = DialogueComponent(scope),
		},
	})
end
