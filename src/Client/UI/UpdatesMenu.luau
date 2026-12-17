--[[
	==================== WALKER SENTINELY ====================
	ARQUIVO: UpdatesMenu (ModuleScript)
	LOCAL NO EXPLORER: StarterPlayer > StarterPlayerScripts > Client > UI > UpdatesMenu
	O QUE FAZ: Janela "ATUALIZAÇÕES": novidades da última versão (e anteriores) e
	  botão "Enviar feedback" (nota de 1 a 5 + texto). O feedback é filtrado e salvo
	  no DataStore; o dono lê no Painel (aba Servidor).
	INSTRUÇÕES PARA O ROBLOX ASSISTANT:
	  - Para publicar novidades, edite ReplicatedStorage > Shared > Updates
	    (a primeira entrada da lista é a mais recente) e aumente Config.Version.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Updates = require(Shared.Updates)
local Remotes = require(Shared.Remotes)
local Config = require(Shared.Config)

local Theme = require(script.Parent.Theme)
local C = require(script.Parent.Components)

local UpdatesMenu = {}
local Deps: any
local modal: any
local notesView: Frame
local feedbackView: Frame

local function buildNotes(parent: Frame)
	local scroll = C.Scroll({ Size = UDim2.new(1, 0, 1, -56), Parent = parent })
	C.list(18).Parent = scroll
	for i, u in Updates do
		local block = C.new("Frame", {
			BackgroundTransparency = 1,
			AutomaticSize = Enum.AutomaticSize.Y,
			Size = UDim2.new(1, -8, 0, 0),
			LayoutOrder = i,
			Parent = scroll,
		}, { C.list(8) })
		local head = C.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 30), LayoutOrder = 0, Parent = block }, { C.list(10, true) })
		C.Chip("v" .. u.Version, if i == 1 then Theme.Colors.Accent else Theme.Colors.Muted).Parent = head
		C.Text({
			Text = u.Title,
			Weight = Enum.FontWeight.Bold,
			TextSize = 20,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromOffset(0, 26),
			TextWrapped = false,
			LayoutOrder = 2,
			Parent = head,
		})
		C.Text({ Text = u.Date or "", Muted = true, TextSize = Theme.TextSize.Tiny, AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 26), TextWrapped = false, LayoutOrder = 3, Parent = head })
		for j, n in u.Notes do
			local line = C.new("Frame", { BackgroundTransparency = 1, AutomaticSize = Enum.AutomaticSize.Y, Size = UDim2.new(1, 0, 0, 0), LayoutOrder = j, Parent = block })
			C.new("Frame", { BackgroundColor3 = Theme.Colors.Accent, Size = UDim2.fromOffset(5, 5), Position = UDim2.fromOffset(4, 8), Parent = line }, { C.corner(3) })
			C.Text({ Text = n, AutomaticSize = Enum.AutomaticSize.Y, Size = UDim2.new(1, -22, 0, 0), Position = UDim2.fromOffset(20, 0), TextSize = Theme.TextSize.Body - 1, Parent = line })
		end
	end
	C.Button("Enviar feedback", "primary", function()
		notesView.Visible = false
		feedbackView.Visible = true
	end, {
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.fromScale(1, 1),
		Size = UDim2.fromOffset(190, 44),
		Parent = parent,
	})
end

local function buildFeedback(parent: Frame)
	local rating = 0
	C.Text({ Text = "Como está o jogo?", Weight = Enum.FontWeight.SemiBold, TextSize = 18, Size = UDim2.new(1, 0, 0, 22), Parent = parent })
	local stars = C.new("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 30), Size = UDim2.new(1, 0, 0, 40), Parent = parent }, { C.list(6, true) })
	local starButtons = {}
	local function paint()
		for i, b in starButtons do
			b.TextColor3 = if i <= rating then Theme.Colors.Accent else Theme.Colors.Muted
		end
	end
	for i = 1, 5 do
		local b = C.new("TextButton", {
			AutoButtonColor = false,
			BackgroundTransparency = 1,
			Text = "★",
			TextSize = 30,
			FontFace = Theme.Font(),
			TextColor3 = Theme.Colors.Muted,
			Size = UDim2.fromOffset(40, 40),
			LayoutOrder = i,
			Parent = stars,
		})
		starButtons[i] = b
		b.Activated:Connect(function()
			rating = i
			C.playUI("UIClick")
			paint()
		end)
	end
	local box = C.TextInput("Conte o que achou, bugs, ideias... (até " .. Config.FeedbackMaxLength .. " caracteres)", {
		Position = UDim2.fromOffset(0, 84),
		Size = UDim2.new(1, 0, 1, -150),
		MultiLine = true,
		TextWrapped = true,
		TextYAlignment = Enum.TextYAlignment.Top,
		Parent = parent,
	})
	box:FindFirstChildOfClass("UIPadding").PaddingTop = UDim.new(0, 10)
	local actions = C.new("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.new(1, 0, 0, 44), Parent = parent })
	C.Button("Voltar", "ghost", function()
		feedbackView.Visible = false
		notesView.Visible = true
	end, { Size = UDim2.fromOffset(120, 44), Parent = actions })
	local send
	send = C.Button("Enviar", "primary", function()
		if #box.Text < 3 then
			Deps.Notifications.Show("Escreva um pouco mais.", "warn")
			return
		end
		C.SetDisabled(send, true)
		local ok, result = pcall(function()
			return Remotes.Func("SubmitFeedback"):InvokeServer(box.Text, if rating > 0 then rating else nil)
		end)
		C.SetDisabled(send, false)
		if ok and type(result) == "table" and result.Ok then
			Deps.Notifications.Show("Obrigado! Seu feedback foi enviado.", "ok")
			box.Text = ""
			rating = 0
			paint()
			feedbackView.Visible = false
			notesView.Visible = true
		else
			Deps.Notifications.Show(if ok and type(result) == "table" and result.Error then result.Error else "Não foi possível enviar agora.", "error")
		end
	end, { Size = UDim2.fromOffset(160, 44), AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Parent = actions })
end

function UpdatesMenu.Open()
	notesView.Visible = true
	feedbackView.Visible = false
	modal.Open()
end

function UpdatesMenu.Init(gui: ScreenGui, deps)
	Deps = deps
	modal = C.Modal(gui, "ATUALIZAÇÕES", "Versão atual: v" .. Config.Version, Vector2.new(760, 580))
	modal.Window.Size = UDim2.new(0.92, 0, 0.86, 0)
	notesView = C.new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = modal.Body })
	feedbackView = C.new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Visible = false, Parent = modal.Body })
	buildNotes(notesView)
	buildFeedback(feedbackView)
end

return UpdatesMenu
