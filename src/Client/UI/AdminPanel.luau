--[[
	==================== WALKER SENTINELY ====================
	ARQUIVO: AdminPanel (ModuleScript)
	LOCAL NO EXPLORER: StarterPlayer > StarterPlayerScripts > Client > UI > AdminPanel
	O QUE FAZ: PAINEL DO DONO (tecla F2 ou botão "PAINEL"). Só abre para o dono; e mesmo
	  que alguém force a interface, o servidor recusa os comandos (AdminService).
	  ABAS:
	   - Partida: iniciar (com modo), encerrar, pausar, corpos entregues/necessários,
	     criar/remover corpos, +/- tempo.
	   - Monstro: estado, disfarce, local; spawnar, sumir, transformar, congelar,
	     trazer/ir até ele, trocar disfarce, FAZER O MONSTRO FALAR (voz).
	   - Jogadores: matar, reviver, trazer, ir até, velocidade, expulsar, banir,
	     voz artificial de cada um (grave/aguda, tom, velocidade), barulho de fundo.
	   - Cérebro: o que o monstro aprendeu de cada um (nomes, apelidos, gírias, risada).
	   - Mundo: hora, neblina, apagão, postes piscando, portas (abrir/fechar/trancar).
	   - Config: TODAS as opções do jogo editáveis ao vivo (com opção de salvar).
	   - Servidor: salas, anúncio, feedbacks, banidos, expulsar todos.
]]

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared.Remotes)
local Config = require(Shared.Config)
local Util = require(Shared.Util)

local Theme = require(script.Parent.Theme)
local C = require(script.Parent.Components)

local player = Players.LocalPlayer

local AdminPanel = {}
local Deps: any
local modal: any
local isAdmin = false
local state: any = nil
local currentTab = "Partida"
local content: ScrollingFrame
local logBox: TextLabel
local logLines: { string } = {}
local configFilter = ""
local selectedUser: number? = nil

local function cmd(name: string, args: { [string]: any }?)
	local ok, result = pcall(function()
		return Remotes.Func("AdminCommand"):InvokeServer(name, args or {})
	end)
	if not ok or type(result) ~= "table" or not result.Ok then
		Deps.Notifications.Show("Painel: " .. tostring(ok and type(result) == "table" and result.Error or result), "error")
		return nil
	end
	return result.Result
end

-- ===================== helpers de layout =====================

local order = 0
local function nextOrder()
	order += 1
	return order
end

local function section(title: string)
	C.Text({
		Text = string.upper(title),
		Muted = true,
		Weight = Enum.FontWeight.Bold,
		TextSize = 12,
		Size = UDim2.new(1, 0, 0, 22),
		LayoutOrder = nextOrder(),
		Parent = content,
	})
end

local function info(text: string)
	C.Text({
		Text = text,
		TextSize = 14,
		AutomaticSize = Enum.AutomaticSize.Y,
		Size = UDim2.new(1, -8, 0, 0),
		LayoutOrder = nextOrder(),
		Parent = content,
	})
end

local function buttons(list: { { any } })
	local row = C.new("Frame", {
		BackgroundTransparency = 1,
		AutomaticSize = Enum.AutomaticSize.Y,
		Size = UDim2.new(1, -8, 0, 0),
		LayoutOrder = nextOrder(),
		Parent = content,
	})
	local grid = C.new("UIGridLayout", {
		CellSize = UDim2.fromOffset(170, 36),
		CellPadding = UDim2.fromOffset(8, 8),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = row,
	})
	local _ = grid
	for i, b in list do
		local btn = C.Button(b[1], b[3] or "ghost", b[2])
		btn.LayoutOrder = i
		btn.TextSize = 13
		btn.Parent = row
	end
end

local function inputRow(placeholder: string, buttonText: string, onSubmit: (string) -> (), default: string?)
	local row = C.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, -8, 0, 38), LayoutOrder = nextOrder(), Parent = content })
	local box = C.TextInput(placeholder, { Size = UDim2.new(1, -150, 1, 0), Text = default or "", Parent = row })
	C.Button(buttonText, "primary", function()
		onSubmit(box.Text)
	end, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.fromOffset(140, 38), Parent = row })
	return box
end

local function refreshState()
	local ok, s = pcall(function()
		return Remotes.Func("AdminGetState"):InvokeServer()
	end)
	if ok and s then
		state = s
	end
end

local render: () -> ()

local function act(name: string, args: { [string]: any }?)
	return function()
		local r = cmd(name, args)
		if r ~= nil then
			Deps.Notifications.Show("Feito: " .. name, "ok")
		end
		task.delay(0.4, function()
			refreshState()
			render()
		end)
	end
end

-- ===================== abas =====================

local Tabs = {}

Tabs["Partida"] = function()
	local m = state.Match
	section("Estado")
	info(string.format("Fase: <b>%s</b>  ·  Modo: <b>%s</b>  ·  Corpos: <b>%d/%d</b> (no mapa: %d)  ·  Tempo: %s%s",
		m.Phase, m.Difficulty, m.Delivered, m.Required, m.Bodies, Util.FormatTime(m.Elapsed), if m.Paused then "  ·  <font color=\"#E6AA46\">PAUSADA</font>" else ""))
	section("Iniciar com todos do servidor")
	local list = {}
	for _, id in Config.DifficultyOrder do
		table.insert(list, { "Iniciar " .. Config.Difficulties[id].Label, act("StartMatch", { Difficulty = id }), "primary" })
	end
	buttons(list)
	section("Controle")
	buttons({
		{ "Encerrar (vitória)", act("EndMatch", { Won = true }) },
		{ "Encerrar (derrota)", act("EndMatch", { Won = false }), "danger" },
		{ if m.Paused then "Despausar" else "Pausar", act("PauseMatch", { On = not m.Paused }) },
		{ "+1 corpo no mapa", act("SpawnBodies", { Value = 1 }) },
		{ "+5 corpos no mapa", act("SpawnBodies", { Value = 5 }) },
		{ "Remover corpos", act("ClearBodies"), "danger" },
		{ "+5 minutos", act("AddTime", { Value = 300 }) },
		{ "-5 minutos", act("AddTime", { Value = -300 }) },
	})
	inputRow("Corpos entregues (número)", "Definir", function(t)
		act("SetDelivered", { Value = tonumber(t) })()
	end)
	inputRow("Corpos necessários (número)", "Definir", function(t)
		act("SetRequired", { Value = tonumber(t) })()
	end)
end

Tabs["Monstro"] = function()
	local mon = state.Monster
	section("Estado")
	info(string.format("Estado: <b>%s</b>  ·  Disfarçado de: <b>%s</b>  ·  Local: %s  ·  Alvo: %s  ·  Mortes: %d%s",
		mon.State, mon.Disguise ~= "" and mon.Disguise or "-", mon.Place, mon.Target, mon.Kills, if mon.Frozen then "  ·  CONGELADO" else ""))
	section("Ações")
	buttons({
		{ "Spawnar (auto)", act("MonsterSpawn", {}) , "primary" },
		{ "Spawnar na minha frente", act("MonsterSpawn", { AtMe = true }) },
		{ "Transformar e caçar", act("MonsterTransform"), "danger" },
		{ "Sumir", act("MonsterDespawn") },
		{ "Reativar IA", act("MonsterResume") },
		{ if mon.Frozen then "Descongelar" else "Congelar", act("MonsterFreeze", { On = not mon.Frozen }) },
		{ "Trazer até mim", act("MonsterToMe") },
		{ "Ir até ele", act("MeToMonster") },
	})
	section("Disfarçar de")
	local list = {}
	for _, p in state.Players do
		table.insert(list, { p.DisplayName, act("MonsterDisguise", { UserId = p.UserId }) })
	end
	buttons(list)
	section("Fazer o monstro falar (voz artificial do disfarce)")
	inputRow("Texto que o monstro vai falar...", "Falar", function(t)
		act("MonsterSay", { Text = t })()
	end)
end

Tabs["Jogadores"] = function()
	section("Jogadores no servidor")
	for _, p in state.Players do
		local selected = selectedUser == p.UserId
		local row = C.new("TextButton", {
			AutoButtonColor = false,
			Text = "",
			BackgroundColor3 = if selected then Theme.Colors.PanelHover else Theme.Colors.PanelAlt,
			BackgroundTransparency = 0.3,
			Size = UDim2.new(1, -8, 0, 44),
			LayoutOrder = nextOrder(),
			Parent = content,
		}, { C.corner(6) })
		C.Text({
			Text = string.format("<b>%s</b> <font color=\"#8C8882\">@%s</font>   %s   %s   %s   <font color=\"#8C8882\">%s</font>",
				p.DisplayName, p.Name,
				if not p.InMatch then "lobby" elseif p.Alive then "<font color=\"#78BE82\">vivo</font>" else "<font color=\"#D64840\">morto</font>",
				if p.Carrying then "· carregando corpo" else "",
				if p.Voice then "🎙" else "<font color=\"#D64840\">sem voz</font>",
				p.Place),
			TextSize = 14,
			Position = UDim2.fromOffset(12, 12),
			Size = UDim2.new(1, -24, 0, 20),
			TextWrapped = false,
			Parent = row,
		})
		row.Activated:Connect(function()
			selectedUser = if selectedUser == p.UserId then nil else p.UserId
			render()
		end)
		if selected then
			local uid = p.UserId
			buttons({
				{ "Matar", act("Kill", { UserId = uid }), "danger" },
				{ "Reviver", act("Revive", { UserId = uid }) },
				{ "Trazer", act("Bring", { UserId = uid }) },
				{ "Ir até", act("GoTo", { UserId = uid }) },
				{ "Velocidade 12", act("SetSpeed", { UserId = uid, Value = 12 }) },
				{ "Velocidade 30", act("SetSpeed", { UserId = uid, Value = 30 }) },
				{ "Lanterna forte", act("GiveAdminLight", { UserId = uid }) },
				{ "Expulsar", act("Kick", { UserId = uid }), "danger" },
				{ "Banir", act("Ban", { UserId = uid, Reason = "Banido pelo dono." }), "danger" },
			})
			section("Voz artificial do monstro quando imita " .. p.DisplayName)
			info(string.format("Atual: %s  ·  tom %.1f  ·  velocidade %.2f", if p.VoiceId == 1002 or p.VoiceId == "1002" then "feminina (1002)" else "masculina (1001)", p.Pitch, p.Speed))
			buttons({
				{ "Voz masculina", act("SetVoiceProfile", { UserId = uid, VoiceId = 1001 }) },
				{ "Voz feminina", act("SetVoiceProfile", { UserId = uid, VoiceId = 1002 }) },
				{ "Mais grave (-1)", act("SetVoiceProfile", { UserId = uid, Pitch = p.Pitch - 1 }) },
				{ "Mais aguda (+1)", act("SetVoiceProfile", { UserId = uid, Pitch = p.Pitch + 1 }) },
				{ "Mais lenta", act("SetVoiceProfile", { UserId = uid, Speed = p.Speed - 0.05 }) },
				{ "Mais rápida", act("SetVoiceProfile", { UserId = uid, Speed = p.Speed + 0.05 }) },
			})
			section("Barulho de fundo que o monstro copia")
			local noises = {}
			for _, n in state.Noises do
				table.insert(noises, { n.Name, act("SetNoise", { UserId = uid, Sound = n.Sound }) })
			end
			buttons(noises)
		end
	end
	section("Desbanir (UserId)")
	inputRow("UserId", "Desbanir", function(t)
		act("Unban", { UserId = tonumber(t) })()
	end)
end

Tabs["Cérebro"] = function()
	section("O que o monstro aprendeu de cada jogador (pela voz)")
	if #state.Brain == 0 then
		info("Nada ainda. Ele aprende durante a partida, ouvindo vocês.")
	end
	for _, b in state.Brain do
		local card = C.Panel({ AutomaticSize = Enum.AutomaticSize.Y, Size = UDim2.new(1, -8, 0, 0), LayoutOrder = nextOrder(), Parent = content })
		C.padding(10, 14).Parent = card
		C.Text({
			Text = string.format("<b>%s</b>   nome real: <b>%s</b>   é chamado de: <b>%s</b>\nRisada: %s   ·   Falas ouvidas: %d   ·   Piadas guardadas: %d   ·   Barulho: %s\nGírias: %s\nComo chama os outros: %s\nPula: %s   ·   Corre: %s   ·   Parado: %s",
				b.Name, b.RealName, b.CalledBy, b.Laugh, b.Messages, b.Jokes, b.Noise,
				if b.Slang ~= "" then b.Slang else "-",
				if b.Nicknames ~= "" then b.Nicknames else "-",
				b.Jump, b.Sprint, b.Idle),
			TextSize = 13,
			AutomaticSize = Enum.AutomaticSize.Y,
			Size = UDim2.new(1, 0, 0, 0),
			Parent = card,
		})
	end
end

Tabs["Mundo"] = function()
	section("Hora e neblina")
	inputRow("Hora (0 a 24) - ex.: 0.5 = meia-noite e meia", "Definir hora", function(t)
		act("SetClock", { Value = tonumber(t) })()
	end, tostring(Config.World.ClockTime))
	inputRow("Distância da neblina (20 a 5000)", "Definir neblina", function(t)
		act("SetFog", { Value = tonumber(t) })()
	end, tostring(Config.World.FogEnd))
	section("Luzes")
	buttons({
		{ "Apagão LIGAR", act("Blackout", { On = true }), "danger" },
		{ "Apagão DESLIGAR", act("Blackout", { On = false }) },
		{ "Postes piscando ON", act("Flicker", { On = true }) },
		{ "Postes piscando OFF", act("Flicker", { On = false }) },
	})
	section("Portas")
	buttons({
		{ "Abrir todas", act("Doors", { Action = "open" }) },
		{ "Fechar todas", act("Doors", { Action = "close" }) },
		{ "Trancar todas", act("Doors", { Action = "lock" }), "danger" },
		{ "Destrancar todas", act("Doors", { Action = "unlock" }) },
	})
end

Tabs["Config"] = function()
	section("Todas as opções do jogo (valem na hora para todos)")
	local filterBox = C.TextInput("Filtrar (ex.: Monster, Voice, Radio, Match...)", { Text = configFilter, Size = UDim2.new(1, -8, 0, 38), LayoutOrder = nextOrder(), Parent = content })
	filterBox.FocusLost:Connect(function()
		configFilter = filterBox.Text
		render()
	end)
	local persist = false
	local t = C.Toggle("Salvar alterações (valem também nos próximos servidores)", nil, false, function(v)
		persist = v
	end)
	t.Size = UDim2.new(1, -8, 0, 46)
	t.LayoutOrder = nextOrder()
	t.Parent = content
	local shown = 0
	for _, leaf in state.Config do
		if configFilter ~= "" and not string.find(string.lower(leaf.Path), string.lower(configFilter), 1, true) then
			continue
		end
		if string.find(leaf.Path, "^OwnerUserIds") then
			continue
		end
		shown += 1
		if shown > 120 then
			info("... use o filtro para ver mais.")
			break
		end
		local row = C.new("Frame", { BackgroundColor3 = Theme.Colors.PanelAlt, BackgroundTransparency = 0.5, Size = UDim2.new(1, -8, 0, 40), LayoutOrder = nextOrder(), Parent = content }, { C.corner(6) })
		C.Text({ Text = leaf.Path, TextSize = 13, Position = UDim2.fromOffset(12, 10), Size = UDim2.new(0.55, 0, 0, 20), TextWrapped = false, TextTruncate = Enum.TextTruncate.AtEnd, Parent = row })
		if leaf.Type == "boolean" then
			local b
			b = C.Button(if leaf.Value then "LIGADO" else "DESLIGADO", if leaf.Value then "primary" else "ghost", function()
				local r = cmd("SetConfig", { Path = leaf.Path, Value = not leaf.Value, Persist = persist })
				if r then
					leaf.Value = not leaf.Value
					b.Text = if leaf.Value then "LIGADO" else "DESLIGADO"
				end
			end, { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -8, 0.5, 0), Size = UDim2.fromOffset(130, 30), Parent = row })
		else
			local box = C.TextInput(tostring(leaf.Value), {
				Text = tostring(leaf.Value),
				AnchorPoint = Vector2.new(1, 0.5),
				Position = UDim2.new(1, -8, 0.5, 0),
				Size = UDim2.new(0.4, 0, 0, 30),
				Parent = row,
			})
			box.FocusLost:Connect(function(enter)
				if enter and box.Text ~= tostring(leaf.Value) then
					local value: any = if leaf.Type == "number" then tonumber(box.Text) else box.Text
					if value == nil then
						box.Text = tostring(leaf.Value)
						return
					end
					local r = cmd("SetConfig", { Path = leaf.Path, Value = value, Persist = persist })
					if r then
						leaf.Value = value
						Deps.Notifications.Show(leaf.Path .. " = " .. tostring(value), "ok")
					else
						box.Text = tostring(leaf.Value)
					end
				end
			end)
		end
	end
	section("Perigo")
	buttons({ { "Apagar configs salvas", act("ResetConfig"), "danger" } })
end

Tabs["Servidor"] = function()
	local si = state.ServerInfo
	section("Servidor")
	info(string.format("Jogadores: %d  ·  Servidor de partida: %s  ·  PlaceId: %d", si.PlayerCount, tostring(si.IsMatchServer), si.PlaceId))
	section("Anúncio para todos")
	inputRow("Mensagem...", "Anunciar", function(t)
		act("Announce", { Text = t })()
	end)
	section("Salas abertas")
	if #state.Rooms == 0 then
		info("Nenhuma sala.")
	end
	for _, r in state.Rooms do
		info(string.format("<b>%s</b> (%s) · %d/%d · %s · código %s", r.Name, r.Host, r.Count, r.MaxPlayers, r.Difficulty, tostring(r.Code)))
		buttons({
			{ "Forçar início", act("ForceStartRoom", { RoomId = r.Id }) },
			{ "Fechar sala", act("CloseRoom", { RoomId = r.Id }), "danger" },
		})
	end
	section("Feedbacks dos jogadores")
	buttons({
		{ "Carregar feedbacks", function()
			local list = cmd("GetFeedback")
			if type(list) == "table" then
				state.Feedback = list
				render()
			end
		end },
		{ "Apagar feedbacks", act("ClearFeedback"), "danger" },
	})
	if state.Feedback then
		if #state.Feedback == 0 then
			info("Nenhum feedback.")
		end
		for i, f in state.Feedback do
			if i > 60 then
				break
			end
			info(string.format("%s <b>%s</b> (v%s) %s\n<font color=\"#8C8882\">%s</font>", if f.Rating then string.rep("★", f.Rating) else "", tostring(f.Name), tostring(f.Version), os.date("%d/%m %H:%M", f.Time or 0), tostring(f.Text)))
		end
	end
	section("Banidos")
	if #state.Bans == 0 then
		info("Ninguém banido.")
	end
	for _, b in state.Bans do
		info(string.format("%s — %s", tostring(b.UserId), tostring(b.Reason)))
	end
	section("Emergência")
	buttons({ { "Expulsar todos", act("KickAll", { Reason = "Servidor reiniciando." }), "danger" } })
end

render = function()
	if not content or not state then
		return
	end
	for _, ch in content:GetChildren() do
		if not ch:IsA("UIListLayout") then
			ch:Destroy()
		end
	end
	order = 0
	local fn = Tabs[currentTab]
	if fn then
		local ok, err = pcall(fn)
		if not ok then
			warn("[Painel] " .. tostring(err))
		end
	end
end

function AdminPanel.Toggle()
	if not isAdmin then
		return
	end
	if modal.IsOpen then
		modal.Close()
		return
	end
	modal.Open()
	Deps.Camera.SetMouseFree(true)
	refreshState()
	render()
end

function AdminPanel.Init(gui: ScreenGui, deps)
	Deps = deps
	task.spawn(function()
		local ok, v = pcall(function()
			return Remotes.Func("IsAdmin"):InvokeServer()
		end)
		isAdmin = ok and v == true
	end)
	modal = C.Modal(gui, "PAINEL DO DONO", "Controle total do jogo  ·  F2 abre/fecha", Vector2.new(980, 660))
	modal.Window.Size = UDim2.new(0.95, 0, 0.92, 0)
	modal.Root.ZIndex = 90
	local tabs = C.Tabs({ "Partida", "Monstro", "Jogadores", "Cérebro", "Mundo", "Config", "Servidor" }, function(name)
		currentTab = name
		refreshState()
		render()
	end, { Parent = modal.Body })
	local _ = tabs
	content = C.Scroll({ Position = UDim2.fromOffset(0, 48), Size = UDim2.new(1, 0, 1, -110), Parent = modal.Body })
	C.list(8).Parent = content
	logBox = C.Text({
		Text = "",
		Muted = true,
		TextSize = 12,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, 52),
		TextYAlignment = Enum.TextYAlignment.Bottom,
		Parent = modal.Body,
	})
	Remotes.Event("AdminLog").OnClientEvent:Connect(function(line)
		table.insert(logLines, tostring(line))
		while #logLines > 3 do
			table.remove(logLines, 1)
		end
		logBox.Text = table.concat(logLines, "\n")
	end)

	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		if input.KeyCode.Name == Config.Keys.AdminPanel then
			AdminPanel.Toggle()
		end
	end)
	-- atualiza o painel aberto de tempos em tempos
	task.spawn(function()
		while true do
			task.wait(3)
			if modal.IsOpen and (currentTab == "Partida" or currentTab == "Monstro") then
				refreshState()
				render()
			end
		end
	end)
	local _p = player
end

return AdminPanel
