--[[
	==================== WALKER SENTINELY ====================
	ARQUIVO: MainMenu (ModuleScript)
	LOCAL NO EXPLORER: StarterPlayer > StarterPlayerScripts > Client > UI > MainMenu
	O QUE FAZ: Interface inicial, depois da tela de carregamento.
	  - O fundo é o MAPA DE VERDADE (câmera cinematográfica) com os postes piscando,
	    escurecido à esquerda para o texto ficar legível.
	  - Botões: JOGAR, CONFIGURAÇÕES, CONVIDAR AMIGOS (sistema de convite do Roblox),
	    CRÉDITOS, ATUALIZAÇÕES. Botão "PAINEL" aparece só para o dono.
	  - Mostra se o voice chat está ativo (obrigatório).
	INSTRUÇÕES PARA O ROBLOX ASSISTANT:
	  - Textos do menu podem ser editados aqui (procure por "Text =").
	  - Logo em imagem (opcional): Assets.Images.Logo substitui o título em texto.
]]

local Players = game:GetService("Players")
local SocialService = game:GetService("SocialService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Assets = require(Shared.Assets)
local Remotes = require(Shared.Remotes)

local Theme = require(script.Parent.Theme)
local C = require(script.Parent.Components)

local player = Players.LocalPlayer

local MainMenu = {}
local root: Frame
local Deps: any
local voiceLabel: TextLabel
local adminButton: TextButton

function MainMenu.Invite()
	local ok, can = pcall(function()
		return SocialService:CanSendGameInviteAsync(player)
	end)
	if not ok or not can then
		Deps.Notifications.Show("Convites não estão disponíveis na sua conta agora.", "warn")
		return
	end
	local options = Instance.new("ExperienceInviteOptions")
	options.PromptMessage = "Bora jogar Walker Sentinely comigo? Traz fone."
	local room = Deps.PlayMenu and Deps.PlayMenu.CurrentRoomId()
	if room then
		options.LaunchData = room
	end
	pcall(function()
		SocialService:PromptGameInvite(player, options)
	end)
end

function MainMenu.Show()
	root.Visible = true
	C.tween(root, C.MED, { GroupTransparency = 0 })
end

function MainMenu.Hide()
	local t = C.tween(root, C.FAST, { GroupTransparency = 1 })
	t.Completed:Once(function()
		if root.GroupTransparency > 0.9 then
			root.Visible = false
		end
	end)
end

function MainMenu.SetVoice(hasVoice: boolean)
	if hasVoice then
		voiceLabel.Text = '<font color="#78BE82">●</font>  Voice chat ativo'
	else
		voiceLabel.Text = '<font color="#D64840">●</font>  Voice chat desativado — obrigatório para jogar'
	end
end

function MainMenu.Init(gui: ScreenGui, deps)
	Deps = deps
	root = C.new("CanvasGroup", {
		Name = "MainMenu",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Visible = false,
		GroupTransparency = 1,
		Parent = gui,
	})

	-- escurecimento lateral (legibilidade) + vinheta
	local shade = C.new("Frame", {
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 0,
		Size = UDim2.fromScale(1, 1),
		Parent = root,
	})
	C.new("UIGradient", {
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.05),
			NumberSequenceKeypoint.new(0.38, 0.35),
			NumberSequenceKeypoint.new(0.7, 0.85),
			NumberSequenceKeypoint.new(1, 0.7),
		}),
	}).Parent = shade
	local bottom = C.new("Frame", {
		BackgroundColor3 = Color3.new(0, 0, 0),
		Size = UDim2.fromScale(1, 0.35),
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Parent = root,
	})
	C.new("UIGradient", {
		Rotation = 90,
		Transparency = NumberSequence.new(1, 0.25),
	}).Parent = bottom
	local bg = Assets.Image("MenuBackground")
	if bg then
		C.new("ImageLabel", {
			BackgroundTransparency = 1,
			Image = bg,
			ImageTransparency = 0.65,
			ScaleType = Enum.ScaleType.Crop,
			Size = UDim2.fromScale(1, 1),
			ZIndex = 0,
			Parent = root,
		})
	end

	-- coluna esquerda
	local column = C.new("Frame", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 80, 0.5, 0),
		Size = UDim2.fromOffset(420, 560),
		Parent = root,
	})
	C.Text({
		Text = "C O N D O M Í N I O   R E S I D E N C I A L",
		Muted = true,
		TextSize = 12,
		Size = UDim2.new(1, 0, 0, 16),
		TextWrapped = false,
		Parent = column,
	})
	local logo = Assets.Image("Logo")
	local title
	if logo then
		title = C.new("ImageLabel", {
			BackgroundTransparency = 1,
			Image = logo,
			ScaleType = Enum.ScaleType.Fit,
			Size = UDim2.fromOffset(400, 140),
			Position = UDim2.fromOffset(0, 24),
			Parent = column,
		})
	else
		title = C.Text({
			Text = "WALKER\nSENTINELY",
			Weight = Enum.FontWeight.Heavy,
			TextSize = 66,
			LineHeight = 0.9,
			Size = UDim2.new(1, 0, 0, 130),
			Position = UDim2.fromOffset(0, 26),
			TextYAlignment = Enum.TextYAlignment.Top,
			Parent = column,
		})
		-- título "falhando" como lâmpada velha
		task.spawn(function()
			while true do
				task.wait(math.random(30, 80) / 10)
				if Deps.Settings.Get("ReduceFlashing") or not root.Visible then
					continue
				end
				for _ = 1, math.random(1, 3) do
					title.TextTransparency = 0.5
					task.wait(0.05)
					title.TextTransparency = 0
					task.wait(0.08)
				end
			end
		end)
	end
	C.new("Frame", {
		BackgroundColor3 = Theme.Colors.Accent,
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(44, 2),
		Position = UDim2.fromOffset(0, 170),
		Parent = column,
	})

	local buttons = C.new("Frame", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(-16, 196),
		Size = UDim2.new(1, 0, 0, 320),
		Parent = column,
	}, { C.list(2) })

	local items = {
		{ "JOGAR", "Criar ou entrar em uma sala (2 a 4 jogadores)", function()
			Deps.PlayMenu.Open()
		end },
		{ "CONFIGURAÇÕES", "Acessibilidade, vídeo, áudio e controles", function()
			Deps.SettingsMenu.Open()
		end },
		{ "CONVIDAR AMIGOS", nil, MainMenu.Invite },
		{ "CRÉDITOS", nil, function()
			Deps.CreditsMenu.Open()
		end },
		{ "ATUALIZAÇÕES", "Novidades da v" .. Config.Version, function()
			Deps.UpdatesMenu.Open()
		end },
	}
	for i, it in items do
		local b = C.MenuButton(it[1], it[2], it[3])
		b.LayoutOrder = i
		b.Parent = buttons
	end

	-- rodapé
	voiceLabel = C.Text({
		Text = "Verificando voice chat...",
		Muted = true,
		TextSize = Theme.TextSize.Small,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 80, 1, -54),
		Size = UDim2.fromOffset(520, 18),
		TextWrapped = false,
		Parent = root,
	})
	C.Text({
		Text = "v" .. Config.Version .. "   ·   Use fones de ouvido",
		Muted = true,
		TextSize = Theme.TextSize.Tiny,
		TextTransparency = 0.3,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 80, 1, -32),
		Size = UDim2.fromOffset(400, 16),
		TextWrapped = false,
		Parent = root,
	})

	adminButton = C.Button("PAINEL", "ghost", function()
		Deps.AdminPanel.Toggle()
	end, {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -24, 0, 24),
		Size = UDim2.fromOffset(110, 34),
		Visible = false,
		Parent = root,
	})

	task.spawn(function()
		local ok, isAdmin = pcall(function()
			return Remotes.Func("IsAdmin"):InvokeServer()
		end)
		adminButton.Visible = ok and isAdmin == true
	end)
end

return MainMenu
