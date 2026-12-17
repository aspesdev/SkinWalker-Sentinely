--[[
	==================== WALKER SENTINELY ====================
	ARQUIVO: AdminService (ModuleScript)
	LOCAL NO EXPLORER: ServerScriptService > Server > Services > AdminService
	O QUE FAZ: Servidor do PAINEL DO DONO (tecla F2 ou botão "Painel" no canto).
	  Só o dono acessa. TODO comando é verificado aqui no servidor (um exploiter não
	  consegue usar o painel mesmo que abra a interface).
	  Controla: partida, monstro (disfarce, voz, fala, congelar, perseguir), jogadores
	  (matar, reviver, teleportar, expulsar, banir, velocidade), mundo (hora, neblina,
	  apagão, postes, portas), TODA a Config ao vivo (e salvar), salas, anúncios e feedbacks.
	DEPENDE DE: Config, Remotes, Util, DataService, MatchService, MonsterService, MimicBrain,
	  VoiceService, LobbyService, DoorService.

	INSTRUÇÕES PARA O ROBLOX ASSISTANT:
	  - Para virar dono/admin: coloque seu UserId em ReplicatedStorage > Shared > Config >
	    OwnerUserIds, ex.: OwnerUserIds = { 123456789 }.
	  - O criador do jogo (ou o dono do grupo, rank 255) já é admin automaticamente.
	  - No Studio todo mundo que testa é admin (Config.Admin.StudioEveryoneAdmin).
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Remotes = require(Shared.Remotes)
local Util = require(Shared.Util)

local DataService = require(script.Parent.DataService)
local DoorService = require(script.Parent.DoorService)

local AdminService = {}

local S: any = nil -- serviços
local overrides: { [string]: any } = {}

function AdminService.IsAdmin(player: Player): boolean
	if table.find(Config.OwnerUserIds, player.UserId) then
		return true
	end
	if RunService:IsStudio() and Config.Admin.StudioEveryoneAdmin then
		return true
	end
	if game.CreatorType == Enum.CreatorType.User then
		if player.UserId == game.CreatorId then
			return true
		end
	elseif game.CreatorType == Enum.CreatorType.Group then
		local ok, rank = pcall(function()
			return player:GetRankInGroup(game.CreatorId)
		end)
		if ok and rank and rank >= Config.Admin.GroupMinRank then
			return true
		end
	end
	return false
end

local function log(admin: Player, text: string)
	print(string.format("[ADMIN] %s: %s", admin.Name, text))
	for _, p in Players:GetPlayers() do
		if AdminService.IsAdmin(p) then
			Remotes.Event("AdminLog"):FireClient(p, string.format("%s %s", os.date("%H:%M:%S"), text))
		end
	end
end

local function findPlayer(id: any): Player?
	if type(id) == "number" then
		return Players:GetPlayerByUserId(id)
	end
	return nil
end

local function charRoot(p: Player): BasePart?
	return p.Character and p.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

function AdminService.ApplyConfig(path: string, value: any): boolean
	if not Util.SetPath(Config, path, value) then
		return false
	end
	overrides[path] = value
	Remotes.Event("ConfigChanged"):FireAllClients(path, value)
	-- efeitos imediatos
	if path == "World.ClockTime" then
		Lighting.ClockTime = value
	elseif path == "World.FogEnd" then
		Lighting.FogEnd = value
	elseif path == "World.BlackoutActive" then
		workspace:SetAttribute("Blackout", value)
	elseif path == "World.FlickerEnabled" then
		workspace:SetAttribute("FlickerEnabled", value)
	end
	return true
end

function AdminService.GetOverrides()
	return overrides
end

-- ===================== comandos =====================

local Commands: { [string]: (Player, any) -> any } = {}

-- ---------- Partida ----------
Commands.StartMatch = function(admin, a)
	local players = {}
	for _, p in Players:GetPlayers() do
		table.insert(players, p)
	end
	S.MatchService.Start(players, a.Difficulty or "Medio")
	log(admin, "iniciou partida (" .. tostring(a.Difficulty) .. ")")
	return true
end
Commands.EndMatch = function(admin, a)
	S.MatchService.End(a.Won == true, if a.Won then "Encerrada pelo dono (vitória)." else "Encerrada pelo dono.")
	log(admin, "encerrou a partida")
	return true
end
Commands.PauseMatch = function(admin, a)
	local st = S.MatchService.GetState()
	st.Paused = a.On == true
	S.MonsterService.SetFrozen(st.Paused)
	log(admin, if st.Paused then "pausou a partida" else "despausou a partida")
	return true
end
Commands.SetDelivered = function(admin, a)
	local st = S.MatchService.GetState()
	st.Delivered = math.clamp(math.floor(tonumber(a.Value) or 0), 0, 99)
	if st.Delivered >= st.Required and st.Phase == "Playing" then
		S.MatchService.End(true, "Todos os corpos foram recolhidos.")
	end
	log(admin, "corpos entregues = " .. st.Delivered)
	return true
end
Commands.SetRequired = function(admin, a)
	local st = S.MatchService.GetState()
	st.Required = math.clamp(math.floor(tonumber(a.Value) or 10), 1, 99)
	log(admin, "corpos necessários = " .. st.Required)
	return true
end
Commands.SpawnBodies = function(admin, a)
	S.MatchService.SpawnBodies(math.clamp(math.floor(tonumber(a.Value) or 1), 1, 30))
	log(admin, "criou corpos")
	return true
end
Commands.ClearBodies = function(admin)
	S.MatchService.ClearBodies()
	log(admin, "removeu corpos")
	return true
end
Commands.AddTime = function(admin, a)
	local st = S.MatchService.GetState()
	st.StartTime += tonumber(a.Value) or 60
	log(admin, "alterou o tempo em " .. tostring(a.Value) .. "s")
	return true
end

-- ---------- Monstro ----------
Commands.MonsterSpawn = function(admin, a)
	local pos = nil
	if a.AtMe then
		local r = charRoot(admin)
		pos = r and (r.Position + r.CFrame.LookVector * 15)
	end
	local ok = S.MonsterService.ForceSpawn(tonumber(a.UserId), pos)
	log(admin, "spawnou o monstro")
	return ok
end
Commands.MonsterDespawn = function(admin)
	S.MonsterService.Despawn()
	log(admin, "removeu o monstro")
	return true
end
Commands.MonsterResume = function(admin)
	S.MonsterService.StartMatch(0)
	log(admin, "reativou o monstro")
	return true
end
Commands.MonsterTransform = function(admin)
	task.spawn(S.MonsterService.ForceChase)
	log(admin, "forçou a transformação")
	return true
end
Commands.MonsterFreeze = function(admin, a)
	S.MonsterService.SetFrozen(a.On == true)
	log(admin, if a.On then "congelou o monstro" else "descongelou o monstro")
	return true
end
Commands.MonsterToMe = function(admin)
	local r = charRoot(admin)
	if r then
		S.MonsterService.TeleportTo(r.Position + r.CFrame.LookVector * 10)
	end
	return true
end
Commands.MeToMonster = function(admin)
	local info = S.MonsterService.GetInfo()
	local r = charRoot(admin)
	if r and info.Position then
		r.CFrame = CFrame.new(info.Position + Vector3.new(0, 4, 8))
	end
	return true
end
Commands.MonsterSay = function(admin, a)
	if type(a.Text) ~= "string" or #a.Text == 0 then
		return false
	end
	local text = S.VoiceService.Filter(string.sub(a.Text, 1, 200), admin.UserId)
	if not text then
		return false
	end
	log(admin, "monstro disse: " .. text)
	return S.MonsterService.Say(text, a.Chat == true)
end
Commands.MonsterDisguise = function(admin, a)
	local uid = tonumber(a.UserId)
	if not uid then
		return false
	end
	local info = S.MonsterService.GetInfo()
	local at = if info.Position then CFrame.new(info.Position) else nil
	S.MonsterService.Disguise(uid, at)
	log(admin, "trocou o disfarce para " .. uid)
	return true
end
Commands.SetVoiceProfile = function(admin, a)
	local uid = tonumber(a.UserId)
	if not uid then
		return false
	end
	S.VoiceService.SetTTSProfile(uid, tonumber(a.VoiceId), tonumber(a.Pitch), tonumber(a.Speed))
	log(admin, "ajustou a voz artificial de " .. uid)
	return true
end
Commands.SetNoise = function(admin, a)
	local uid = tonumber(a.UserId)
	if uid and type(a.Sound) == "string" then
		S.MimicBrain.SetNoise(uid, a.Sound)
		log(admin, "mudou o barulho de fundo de " .. uid)
		return true
	end
	return false
end

-- ---------- Jogadores ----------
Commands.Kill = function(admin, a)
	local p = findPlayer(a.UserId)
	if p then
		S.MatchService.Kill(p)
		log(admin, "matou " .. p.Name)
	end
	return p ~= nil
end
Commands.Revive = function(admin, a)
	local p = findPlayer(a.UserId)
	if p then
		task.spawn(S.MatchService.Revive, p)
		log(admin, "reviveu " .. p.Name)
	end
	return p ~= nil
end
Commands.Bring = function(admin, a)
	local p, r = findPlayer(a.UserId), charRoot(admin)
	local pr = p and charRoot(p)
	if pr and r then
		pr.CFrame = r.CFrame * CFrame.new(0, 0, -5)
	end
	return true
end
Commands.GoTo = function(admin, a)
	local p, r = findPlayer(a.UserId), charRoot(admin)
	local pr = p and charRoot(p)
	if pr and r then
		r.CFrame = pr.CFrame * CFrame.new(0, 0, 5)
	end
	return true
end
Commands.SetSpeed = function(admin, a)
	local p = findPlayer(a.UserId)
	local hum = p and p.Character and p.Character:FindFirstChildOfClass("Humanoid")
	if hum then
		hum.WalkSpeed = math.clamp(tonumber(a.Value) or 12, 0, 100)
	end
	return true
end
Commands.Kick = function(admin, a)
	local p = findPlayer(a.UserId)
	if p and p ~= admin then
		log(admin, "expulsou " .. p.Name)
		p:Kick(if type(a.Reason) == "string" and #a.Reason > 0 then a.Reason else "Removido pelo dono do jogo.")
	end
	return true
end
Commands.Ban = function(admin, a)
	local uid = tonumber(a.UserId)
	if not uid or uid == admin.UserId then
		return false
	end
	local reason = if type(a.Reason) == "string" and #a.Reason > 0 then a.Reason else "Banido."
	DataService.SetBan(uid, reason)
	local p = Players:GetPlayerByUserId(uid)
	if p then
		p:Kick(reason)
	end
	log(admin, "baniu " .. uid)
	return true
end
Commands.Unban = function(admin, a)
	local uid = tonumber(a.UserId)
	if uid then
		DataService.SetBan(uid, nil)
		log(admin, "desbaniu " .. uid)
	end
	return true
end
Commands.GiveAdminLight = function(admin, a)
	local p = findPlayer(a.UserId)
	local head = p and p.Character and p.Character:FindFirstChild("Head")
	local light = head and head:FindFirstChild("Flashlight") :: SpotLight?
	if light then
		light.Range = 90
		light.Brightness = 4
	end
	return true
end

-- ---------- Mundo ----------
Commands.SetClock = function(admin, a)
	return AdminService.ApplyConfig("World.ClockTime", math.clamp(tonumber(a.Value) or 0.5, 0, 24))
end
Commands.SetFog = function(admin, a)
	return AdminService.ApplyConfig("World.FogEnd", math.clamp(tonumber(a.Value) or 260, 20, 5000))
end
Commands.Blackout = function(admin, a)
	log(admin, if a.On then "apagão LIGADO" else "apagão desligado")
	return AdminService.ApplyConfig("World.BlackoutActive", a.On == true)
end
Commands.Flicker = function(admin, a)
	return AdminService.ApplyConfig("World.FlickerEnabled", a.On == true)
end
Commands.Doors = function(admin, a)
	if a.Action == "open" then
		DoorService.SetAll(true)
	elseif a.Action == "close" then
		DoorService.SetAll(false)
	elseif a.Action == "lock" then
		DoorService.SetAllLocked(true)
	elseif a.Action == "unlock" then
		DoorService.SetAllLocked(false)
	end
	log(admin, "portas: " .. tostring(a.Action))
	return true
end

-- ---------- Config ----------
Commands.SetConfig = function(admin, a)
	if type(a.Path) ~= "string" then
		return false
	end
	if string.find(a.Path, "^OwnerUserIds") then
		return false
	end
	local current = Util.GetPath(Config, a.Path)
	local value = a.Value
	if type(current) == "number" then
		value = tonumber(value)
	elseif type(current) == "boolean" then
		value = value == true or value == "true"
	elseif type(current) == "string" then
		value = tostring(value)
	end
	if value == nil then
		return false
	end
	local ok = AdminService.ApplyConfig(a.Path, value)
	if ok then
		log(admin, string.format("Config %s = %s", a.Path, tostring(value)))
		if a.Persist then
			task.spawn(DataService.SaveConfigOverride, a.Path, value)
		end
	end
	return ok
end
Commands.ResetConfig = function(admin)
	DataService.ClearConfigOverrides()
	log(admin, "apagou as configs salvas (vale no próximo servidor)")
	return true
end

-- ---------- Servidor ----------
Commands.Announce = function(admin, a)
	if type(a.Text) ~= "string" or #a.Text == 0 then
		return false
	end
	local text = S.VoiceService.Filter(string.sub(a.Text, 1, 200), admin.UserId)
	if text then
		Remotes.Event("Announce"):FireAllClients(text)
	end
	return text ~= nil
end
Commands.CloseRoom = function(admin, a)
	S.LobbyService.CloseRoom(tostring(a.RoomId))
	log(admin, "fechou a sala " .. tostring(a.RoomId))
	return true
end
Commands.ForceStartRoom = function(admin, a)
	return S.LobbyService.ForceStart(tostring(a.RoomId))
end
Commands.GetFeedback = function()
	return DataService.GetFeedback()
end
Commands.ClearFeedback = function(admin)
	DataService.ClearFeedback()
	log(admin, "limpou os feedbacks")
	return true
end
Commands.KickAll = function(admin, a)
	for _, p in Players:GetPlayers() do
		if p ~= admin then
			p:Kick(if type(a.Reason) == "string" and #a.Reason > 0 then a.Reason else "Servidor reiniciando.")
		end
	end
	return true
end

-- ===================== estado para o painel =====================

local function getState()
	local players = {}
	local st = S.MatchService.GetState()
	for _, p in Players:GetPlayers() do
		local ps = st.Players[p]
		local tts = S.VoiceService.GetTTSProfile(p.UserId)
		table.insert(players, {
			UserId = p.UserId,
			Name = p.Name,
			DisplayName = p.DisplayName,
			InMatch = ps ~= nil,
			Alive = ps ~= nil and ps.Alive,
			Carrying = ps ~= nil and ps.Carrying ~= nil,
			Voice = S.VoiceService.HasVoice(p),
			Place = (function()
				local r = charRoot(p)
				return if r then S.MapBuilder.Describe(r.Position) else "-"
			end)(),
			VoiceId = tts.VoiceId,
			Pitch = tts.Pitch,
			Speed = tts.Speed,
		})
	end
	local bans = {}
	for uid, b in DataService.GetBans() do
		table.insert(bans, { UserId = uid, Reason = b.Reason })
	end
	return {
		Match = {
			Phase = st.Phase,
			Difficulty = st.Difficulty,
			Delivered = st.Delivered,
			Required = st.Required,
			Paused = st.Paused,
			Bodies = #st.Bodies,
			Elapsed = if st.Phase == "Playing" then os.clock() - st.StartTime else 0,
		},
		Monster = S.MonsterService.GetInfo(),
		Players = players,
		Brain = S.MimicBrain.Summary(),
		Config = Util.FlattenLeaves(Config),
		Rooms = S.LobbyService.GetRooms(),
		Bans = bans,
		Noises = S.MimicBrain.NoiseProfiles,
		ServerInfo = {
			JobId = game.JobId,
			PlaceId = game.PlaceId,
			IsMatchServer = S.MatchService.IsMatchServer(),
			PlayerCount = #Players:GetPlayers(),
		},
	}
end

function AdminService.Init(services)
	S = services
	local loaded = DataService.LoadConfigOverrides()
	if type(loaded) == "table" then
		overrides = loaded
	end
	DataService.LoadBans()

	Remotes.Func("IsAdmin").OnServerInvoke = function(player)
		return AdminService.IsAdmin(player)
	end

	Remotes.Func("AdminGetState").OnServerInvoke = function(player)
		if not AdminService.IsAdmin(player) then
			return nil
		end
		return getState()
	end

	Remotes.Func("AdminCommand").OnServerInvoke = function(player, cmd, args)
		if not AdminService.IsAdmin(player) then
			warn("[ADMIN] tentativa não autorizada: " .. player.Name)
			return { Ok = false, Error = "Sem permissão." }
		end
		local fn = type(cmd) == "string" and Commands[cmd]
		if not fn then
			return { Ok = false, Error = "Comando desconhecido." }
		end
		local ok, result = pcall(fn, player, if type(args) == "table" then args else {})
		if not ok then
			warn("[ADMIN] erro em " .. cmd .. ": " .. tostring(result))
			return { Ok = false, Error = tostring(result) }
		end
		return { Ok = true, Result = result }
	end

	-- banidos não entram
	local function check(p: Player)
		local banned, reason = DataService.IsBanned(p.UserId)
		if banned then
			p:Kick("Você está banido: " .. tostring(reason))
		end
	end
	for _, p in Players:GetPlayers() do
		check(p)
	end
	Players.PlayerAdded:Connect(check)
end

return AdminService
