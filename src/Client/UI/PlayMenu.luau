--[[
	==================== WALKER SENTINELY ====================
	ARQUIVO: PlayMenu (ModuleScript)
	LOCAL NO EXPLORER: StarterPlayer > StarterPlayerScripts > Client > UI > PlayMenu
	O QUE FAZ: Janela "JOGAR".
	  - Lista de salas abertas com PESQUISA (nome, dono ou código).
	  - CRIAR SALA: nome, 2 a 4 jogadores, modo (Fácil, Médio, Difícil, Bizarro),
	    pública ou privada (privada gera um código de 4 dígitos).
	  - Entrar com código.
	  - Sala de espera: quem está na sala, "Pronto", expulsar (dono), convidar amigos,
	    iniciar (dono), contagem regressiva.
	  - Bloqueia o jogo e explica como ativar se o jogador estiver SEM voice chat.
	DEPENDE DE: LobbyService no servidor.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Remotes = require(Shared.Remotes)

local Theme = require(script.Parent.Theme)
local C = require(script.Parent.Components)

local player = Players.LocalPlayer

local PlayMenu = {}
local Deps: any
local modal: any
local views: { [string]: Frame } = {}
local rooms: { any } = {}
local myRoom: any = nil
local hasVoice = true
local searchText = ""
local listFrame: ScrollingFrame
local roomView: any = {}
local voiceBanner: Frame
local countdownLabel: TextLabel

local DIFF_DESC = {
	Facil = "Monstro mais lento, menos corpos, chega mais tarde.",
	Medio = "A experiência pensada para o jogo. Monstro 10% mais rápido que você.",
	Dificil = "Ele chega cedo, percebe grupos maiores, lanterna com bateria.",
	Bizarro = "18% mais rápido, imita os mortos, luzes falhando o tempo todo.",
}

function PlayMenu.CurrentRoomId(): string?
	return myRoom and myRoom.Id
end

local function show(name: string)
	for n, v in views do
		v.Visible = n == name
	end
end

-- ===================== lista =====================

local function renderList()
	for _, ch in listFrame:GetChildren() do
		if ch:IsA("Frame") then
			ch:Destroy()
		end
	end
	local q = string.lower(searchText)
	local count = 0
	for _, r in rooms do
		local match = q == "" or string.find(string.lower(r.Name), q, 1, true) ~= nil or string.find(string.lower(r.Host), q, 1, true) ~= nil
		-- salas privadas só aparecem pesquisando pelo nome
		local visible = if r.Private then (q ~= "" and match) else match
		if not visible then
			continue
		end
		count += 1
		local card = C.new("Frame", {
			BackgroundColor3 = Theme.Colors.PanelAlt,
			BackgroundTransparency = 0.3,
			Size = UDim2.new(1, -6, 0, 64),
			Parent = listFrame,
		}, { C.corner(6) })
		C.Text({
			Text = r.Name .. (if r.Private then "  🔒" else ""),
			Weight = Enum.FontWeight.SemiBold,
			TextSize = Theme.TextSize.Body,
			Position = UDim2.fromOffset(16, 12),
			Size = UDim2.new(0.55, 0, 0, 20),
			TextWrapped = false,
			TextTruncate = Enum.TextTruncate.AtEnd,
			Parent = card,
		})
		C.Text({
			Text = "de " .. r.Host .. (if r.State ~= "Waiting" then "  ·  iniciando..." else ""),
			Muted = true,
			TextSize = Theme.TextSize.Tiny,
			Position = UDim2.fromOffset(16, 36),
			Size = UDim2.new(0.55, 0, 0, 16),
			TextWrapped = false,
			Parent = card,
		})
		local chips = C.new("Frame", {
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -120, 0.5, 0),
			Size = UDim2.fromOffset(220, 24),
			Parent = card,
		}, { C.list(6, true, Enum.HorizontalAlignment.Right) })
		local diff = Config.Difficulties[r.Difficulty]
		C.Chip(diff and diff.Label or r.Difficulty, Theme.Difficulty[r.Difficulty]).Parent = chips
		C.Chip(string.format("%d/%d", r.Count, r.MaxPlayers)).Parent = chips
		local full = r.Count >= r.MaxPlayers or r.State ~= "Waiting"
		local join = C.Button(if full then "Cheia" else "Entrar", if full then "ghost" else "primary", function()
			PlayMenu.Join(r.Id, nil)
		end, {
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -14, 0.5, 0),
			Size = UDim2.fromOffset(92, 34),
			Parent = card,
		})
		C.SetDisabled(join, full or not hasVoice)
	end
	if count == 0 then
		local empty = C.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 120), Parent = listFrame })
		C.Text({
			Text = if q == "" then "Nenhuma sala aberta.\nCrie a sua e convide os amigos." else "Nenhuma sala encontrada para \"" .. searchText .. "\".",
			Muted = true,
			TextXAlignment = Enum.TextXAlignment.Center,
			Size = UDim2.fromScale(1, 1),
			Parent = empty,
		})
	end
end

local function voiceError()
	Deps.Notifications.Show("Você precisa do voice chat ativo para jogar.", "error")
end

function PlayMenu.Join(roomId: string?, code: string?)
	if not hasVoice then
		voiceError()
		return
	end
	local ok, result = pcall(function()
		return Remotes.Func("JoinRoom"):InvokeServer(roomId, code)
	end)
	if not ok or type(result) ~= "table" then
		Deps.Notifications.Show("Erro ao entrar na sala.", "error")
		return
	end
	if not result.Ok then
		if result.Error == "VOICE" then
			voiceError()
		else
			Deps.Notifications.Show(result.Error or "Erro.", "warn")
		end
	end
end

-- ===================== sala =====================

local function renderRoom()
	if not myRoom then
		show("list")
		return
	end
	show("room")
	local r = myRoom
	roomView.Name.Text = r.Name
	local diff = Config.Difficulties[r.Difficulty]
	roomView.Info.Text = string.format("%s  ·  %d/%d jogadores%s", diff and diff.Label or r.Difficulty, r.Count, r.MaxPlayers, if r.Code then "  ·  código <b>" .. r.Code .. "</b>" else "")
	roomView.Desc.Text = DIFF_DESC[r.Difficulty] or ""
	for _, ch in roomView.Members:GetChildren() do
		if ch:IsA("Frame") then
			ch:Destroy()
		end
	end
	local isHost = r.HostUserId == player.UserId
	for i = 1, r.MaxPlayers do
		local m = r.Members[i]
		local slot = C.new("Frame", {
			BackgroundColor3 = Theme.Colors.PanelAlt,
			BackgroundTransparency = if m then 0.3 else 0.75,
			Size = UDim2.new(1, -6, 0, 54),
			LayoutOrder = i,
			Parent = roomView.Members,
		}, { C.corner(6) })
		if m then
			C.new("ImageLabel", {
				BackgroundColor3 = Theme.Colors.PanelHover,
				Image = string.format("rbxthumb://type=AvatarHeadShot&id=%d&w=150&h=150", m.UserId),
				Size = UDim2.fromOffset(38, 38),
				Position = UDim2.fromOffset(10, 8),
				Parent = slot,
			}, { C.corner(19) })
			C.Text({
				Text = m.Name .. (if m.Host then '  <font color="#E8B04A">dono</font>' else ""),
				Weight = Enum.FontWeight.SemiBold,
				Position = UDim2.fromOffset(60, 17),
				Size = UDim2.new(0.6, 0, 0, 20),
				TextWrapped = false,
				Parent = slot,
			})
			local ready = m.Host or m.Ready
			C.Chip(if m.Host then "Dono" elseif ready then "Pronto" else "Aguardando", if ready then Theme.Colors.Ok else Theme.Colors.Muted).Parent = C.new("Frame", {
				BackgroundTransparency = 1,
				AnchorPoint = Vector2.new(1, 0.5),
				Position = UDim2.new(1, if isHost and not m.Host then -110 else -14, 0.5, 0),
				Size = UDim2.fromOffset(100, 22),
				Parent = slot,
			}, { C.list(0, true, Enum.HorizontalAlignment.Right) })
			if isHost and not m.Host then
				C.Button("Expulsar", "ghost", function()
					Remotes.Event("KickFromRoom"):FireServer(m.UserId)
				end, {
					AnchorPoint = Vector2.new(1, 0.5),
					Position = UDim2.new(1, -12, 0.5, 0),
					Size = UDim2.fromOffset(88, 30),
					Parent = slot,
				})
			end
		else
			C.Text({
				Text = "Vaga livre",
				Muted = true,
				Position = UDim2.fromOffset(16, 17),
				Size = UDim2.new(1, -32, 0, 20),
				Parent = slot,
			})
		end
	end
	roomView.Start.Visible = isHost
	roomView.Ready.Visible = not isHost
	local me
	for _, m in r.Members do
		if m.UserId == player.UserId then
			me = m
		end
	end
	roomView.Ready.Text = if me and me.Ready then "Cancelar pronto" else "Estou pronto"
	roomView.Start.Text = if r.State == "Starting" then "Iniciando..." else "Iniciar partida"
end

-- ===================== construção =====================

local function buildList(body: Frame)
	local v = C.new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = body })
	views.list = v
	local top = C.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 40), Parent = v })
	local search = C.TextInput("Pesquisar sala, dono ou código...", {
		Size = UDim2.new(1, -330, 1, 0),
		Parent = top,
	})
	search:GetPropertyChangedSignal("Text"):Connect(function()
		searchText = search.Text
		renderList()
	end)
	local code = C.TextInput("Código", {
		Size = UDim2.fromOffset(90, 40),
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -230, 0, 0),
		TextXAlignment = Enum.TextXAlignment.Center,
		Parent = top,
	})
	C.Button("Entrar", "ghost", function()
		if #code.Text > 0 then
			PlayMenu.Join(nil, code.Text)
		end
	end, {
		Size = UDim2.fromOffset(80, 40),
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -144, 0, 0),
		Parent = top,
	})
	C.Button("+ Criar sala", "primary", function()
		if not hasVoice then
			voiceError()
			return
		end
		show("create")
	end, {
		Size = UDim2.fromOffset(134, 40),
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 0, 0, 0),
		Parent = top,
	})
	listFrame = C.Scroll({
		Position = UDim2.fromOffset(0, 54),
		Size = UDim2.new(1, 0, 1, -54),
		Parent = v,
	})
	C.list(8).Parent = listFrame
end

local function segmented(parent: Instance, options: { { string } }, initial: string, onPick: (string) -> ())
	local bar = C.new("Frame", {
		BackgroundColor3 = Theme.Colors.PanelAlt,
		Size = UDim2.new(1, 0, 0, 40),
		Parent = parent,
	}, { C.corner(6), C.padding(4) })
	C.list(4, true).Parent = bar
	local buttons = {}
	local function pick(id: string)
		for oid, b in buttons do
			local on = oid == id
			local color = Theme.Difficulty[oid] or Theme.Colors.Accent
			C.tween(b, C.FAST, {
				BackgroundTransparency = if on then 0 else 1,
				BackgroundColor3 = color,
				TextColor3 = if on then Color3.fromRGB(18, 14, 10) else Theme.Colors.Muted,
			})
		end
		onPick(id)
	end
	for i, o in options do
		local b = C.new("TextButton", {
			AutoButtonColor = false,
			Text = o[2],
			LayoutOrder = i,
			FontFace = Theme.Font(Enum.FontWeight.SemiBold),
			TextSize = Theme.TextSize.Small,
			TextColor3 = Theme.Colors.Muted,
			BackgroundTransparency = 1,
			Size = UDim2.new(1 / #options, -4, 1, 0),
			Parent = bar,
		}, { C.corner(4) })
		b:SetAttribute("Weight", "SemiBold")
		buttons[o[1]] = b
		b.Activated:Connect(function()
			C.playUI("UIClick")
			pick(o[1])
		end)
	end
	task.defer(pick, initial)
	return bar
end

local function buildCreate(body: Frame)
	local v = C.new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Visible = false, Parent = body })
	views.create = v
	local form = C.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 1, -56), Parent = v }, { C.list(10) })
	local data = { Name = "", MaxPlayers = 4, Difficulty = "Medio", Private = false }

	local function label(text: string, order: number)
		C.Text({ Text = text, Muted = true, TextSize = Theme.TextSize.Small, Size = UDim2.new(1, 0, 0, 18), LayoutOrder = order, Parent = form })
	end
	label("Nome da sala", 1)
	local name = C.TextInput("Sala de " .. player.DisplayName, { LayoutOrder = 2, Parent = form })
	name:GetPropertyChangedSignal("Text"):Connect(function()
		if #name.Text > Config.Room.NameMaxLength then
			name.Text = string.sub(name.Text, 1, Config.Room.NameMaxLength)
		end
		data.Name = name.Text
	end)
	label("Jogadores", 3)
	local opts = {}
	for n = Config.Room.MinPlayers, Config.Room.MaxPlayers do
		table.insert(opts, { tostring(n), n .. " jogadores" })
	end
	segmented(form, opts, tostring(Config.Room.MaxPlayers), function(id)
		data.MaxPlayers = tonumber(id) :: number
	end).LayoutOrder = 4
	label("Modo", 5)
	local diffs = {}
	for _, id in Config.DifficultyOrder do
		table.insert(diffs, { id, Config.Difficulties[id].Label })
	end
	local desc
	segmented(form, diffs, "Medio", function(id)
		data.Difficulty = id
		if desc then
			desc.Text = DIFF_DESC[id] or ""
		end
	end).LayoutOrder = 6
	desc = C.Text({ Text = DIFF_DESC.Medio, Muted = true, TextSize = Theme.TextSize.Small, Size = UDim2.new(1, 0, 0, 20), LayoutOrder = 7, Parent = form })
	local priv = C.Toggle("Sala privada", "Só entra quem tiver o código de 4 dígitos.", false, function(on)
		data.Private = on
	end)
	priv.LayoutOrder = 8
	priv.Parent = form

	local actions = C.new("Frame", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, 44),
		Parent = v,
	})
	C.Button("Voltar", "ghost", function()
		show("list")
	end, { Size = UDim2.fromOffset(120, 44), Parent = actions })
	C.Button("Criar sala", "primary", function()
		local ok, result = pcall(function()
			return Remotes.Func("CreateRoom"):InvokeServer(data)
		end)
		if ok and type(result) == "table" and result.Ok then
			Deps.Notifications.Show("Sala criada. Chame seus amigos!", "ok")
		elseif ok and type(result) == "table" and result.Error == "VOICE" then
			voiceError()
		else
			Deps.Notifications.Show("Não foi possível criar a sala.", "error")
		end
	end, {
		Size = UDim2.fromOffset(180, 44),
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Parent = actions,
	})
end

local function buildRoom(body: Frame)
	local v = C.new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Visible = false, Parent = body })
	views.room = v
	roomView.Name = C.Text({ Text = "", Weight = Enum.FontWeight.Bold, TextSize = 22, Size = UDim2.new(1, 0, 0, 26), TextWrapped = false, Parent = v })
	roomView.Info = C.Text({ Text = "", Muted = true, TextSize = Theme.TextSize.Small, Position = UDim2.fromOffset(0, 30), Size = UDim2.new(1, 0, 0, 18), TextWrapped = false, Parent = v })
	roomView.Desc = C.Text({ Text = "", Muted = true, TextSize = Theme.TextSize.Tiny, Position = UDim2.fromOffset(0, 50), Size = UDim2.new(1, 0, 0, 16), TextWrapped = false, Parent = v })
	roomView.Members = C.new("Frame", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, 78),
		Size = UDim2.new(1, 0, 1, -140),
		Parent = v,
	}, { C.list(6) })
	local actions = C.new("Frame", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, 44),
		Parent = v,
	}, { C.list(8, true) })
	C.Button("Sair", "ghost", function()
		Remotes.Event("LeaveRoom"):FireServer()
	end, { Size = UDim2.fromOffset(90, 44), LayoutOrder = 1, Parent = actions })
	C.Button("Convidar amigos", "ghost", function()
		Deps.MainMenu.Invite()
	end, { Size = UDim2.fromOffset(160, 44), LayoutOrder = 2, Parent = actions })
	roomView.Ready = C.Button("Estou pronto", "primary", function()
		Remotes.Event("ToggleReady"):FireServer()
	end, { Size = UDim2.fromOffset(200, 44), LayoutOrder = 3, Parent = actions })
	roomView.Start = C.Button("Iniciar partida", "primary", function()
		Remotes.Event("StartRoom"):FireServer()
	end, { Size = UDim2.fromOffset(200, 44), LayoutOrder = 4, Parent = actions })

	countdownLabel = C.Text({
		Text = "",
		Weight = Enum.FontWeight.Heavy,
		TextSize = 96,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextColor3 = Theme.Colors.Accent,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(300, 120),
		TextTransparency = 1,
		ZIndex = 40,
		Parent = v,
	})
end

local function buildVoiceBanner(body: Frame)
	voiceBanner = C.new("Frame", {
		BackgroundColor3 = Theme.Colors.Danger,
		BackgroundTransparency = 0.82,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, 58),
		Visible = false,
		ZIndex = 5,
		Parent = body,
	}, { C.corner(6), C.padding(8, 14) })
	C.Text({
		Text = "<b>Voice chat obrigatório.</b> Ative em Configurações do Roblox > Privacidade > Chat de voz (precisa de verificação de idade, 13+). Depois volte para o jogo.",
		TextSize = Theme.TextSize.Small,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 6,
		Parent = voiceBanner,
	})
end

function PlayMenu.Open()
	modal.Open()
	task.spawn(function()
		local ok, state = pcall(function()
			return Remotes.Func("GetLobbyState"):InvokeServer()
		end)
		if ok and type(state) == "table" then
			rooms = state.Rooms or {}
			myRoom = state.MyRoom
			hasVoice = state.HasVoice ~= false
			voiceBanner.Visible = not hasVoice
			Deps.MainMenu.SetVoice(hasVoice)
			renderList()
			renderRoom()
		end
	end)
end

function PlayMenu.Close()
	modal.Close()
end

function PlayMenu.Init(gui: ScreenGui, deps)
	Deps = deps
	modal = C.Modal(gui, "JOGAR", "Salas de até 4 jogadores", Vector2.new(820, 600))
	modal.Window.Size = UDim2.new(0.92, 0, 0.86, 0)
	buildVoiceBanner(modal.Body)
	buildList(modal.Body)
	buildCreate(modal.Body)
	buildRoom(modal.Body)
	show("list")

	Remotes.Event("RoomsUpdated").OnClientEvent:Connect(function(list)
		rooms = list or {}
		renderList()
	end)
	Remotes.Event("RoomChanged").OnClientEvent:Connect(function(room)
		myRoom = room
		renderRoom()
		if not room and modal.IsOpen then
			show("list")
		end
	end)
	Remotes.Event("RoomCountdown").OnClientEvent:Connect(function(n)
		countdownLabel.Text = tostring(n)
		countdownLabel.TextTransparency = 0
		countdownLabel.TextSize = 120
		C.tween(countdownLabel, TweenInfo.new(0.9), { TextTransparency = 1, TextSize = 90 })
	end)

	task.spawn(function()
		local ok, v = pcall(function()
			return Remotes.Func("CheckVoice"):InvokeServer()
		end)
		hasVoice = not ok or v ~= false
		Deps.MainMenu.SetVoice(hasVoice)
	end)
end

return PlayMenu
