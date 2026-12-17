--[[
	==================== WALKER SENTINELY ====================
	ARQUIVO: LobbyService (ModuleScript)
	LOCAL NO EXPLORER: ServerScriptService > Server > Services > LobbyService
	O QUE FAZ: Sistema de salas do menu "Jogar".
	  - Criar sala (nome, 2 a 4 jogadores, modo Fácil/Médio/Difícil/Bizarro, pública/privada).
	  - Pesquisar e entrar em salas (privadas pedem código de 4 dígitos).
	  - Pronto / expulsar / iniciar (só o dono da sala).
	  - Ao iniciar: cria um servidor reservado só para o grupo e teleporta todos.
	    No Roblox Studio (sem teleporte) a partida roda no mesmo servidor.
	  - Convites de amigos chegam com o código da sala (LaunchData) e entram direto.
	DEPENDE DE: Config, Remotes, VoiceService, MatchService.

	INSTRUÇÕES PARA O ROBLOX ASSISTANT:
	  - O jogo usa UM place só. A partida acontece em servidores reservados do mesmo place.
	  - Precisa estar publicado para teleportar. Ative "Allow Third Party Teleports" não é
	    necessário (é o mesmo jogo).
	  - Para testar com 2+ jogadores no Studio use Test > Clients and Servers (2 jogadores).
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TeleportService = game:GetService("TeleportService")
local MemoryStoreService = game:GetService("MemoryStoreService")
local TextService = game:GetService("TextService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Remotes = require(Shared.Remotes)

local VoiceService = require(script.Parent.VoiceService)

local LobbyService = {}

type Room = {
	Id: string,
	Name: string,
	HostUserId: number,
	MaxPlayers: number,
	Difficulty: string,
	Private: boolean,
	Code: string,
	Members: { number },
	Ready: { [number]: boolean },
	State: string,
	Created: number,
}

local rooms: { [string]: Room } = {}
local playerRoom: { [number]: string } = {}
local nextId = 1
local rng = Random.new()

local MatchService -- definido em Init (evita require circular)

local function roomSummary(room: Room, forUserId: number?)
	local members = {}
	for _, uid in room.Members do
		local p = Players:GetPlayerByUserId(uid)
		table.insert(members, {
			UserId = uid,
			Name = if p then p.DisplayName else "?",
			Ready = room.Ready[uid] == true,
			Host = uid == room.HostUserId,
		})
	end
	local isMember = forUserId ~= nil and table.find(room.Members, forUserId) ~= nil
	return {
		Id = room.Id,
		Name = room.Name,
		Host = if Players:GetPlayerByUserId(room.HostUserId) then (Players:GetPlayerByUserId(room.HostUserId) :: Player).DisplayName else "?",
		HostUserId = room.HostUserId,
		MaxPlayers = room.MaxPlayers,
		Count = #room.Members,
		Difficulty = room.Difficulty,
		Private = room.Private,
		Code = if isMember then room.Code else nil,
		State = room.State,
		Members = members,
	}
end

local function broadcastList()
	for _, p in Players:GetPlayers() do
		local list = {}
		for _, room in rooms do
			table.insert(list, roomSummary(room, p.UserId))
		end
		table.sort(list, function(a, b)
			return a.Id < b.Id
		end)
		Remotes.Event("RoomsUpdated"):FireClient(p, list)
	end
end

local function pushRoom(room: Room?)
	if not room then
		return
	end
	for _, uid in room.Members do
		local p = Players:GetPlayerByUserId(uid)
		if p then
			Remotes.Event("RoomChanged"):FireClient(p, roomSummary(room, uid))
		end
	end
end

local function filterName(player: Player, text: string): string
	text = string.sub(text, 1, Config.Room.NameMaxLength)
	local ok, result = pcall(function()
		local r = TextService:FilterStringAsync(text, player.UserId)
		return r:GetNonChatStringForBroadcastAsync()
	end)
	if ok and result and #result > 0 then
		return result
	end
	return "Sala de " .. player.DisplayName
end

local function leave(player: Player)
	local id = playerRoom[player.UserId]
	if not id then
		return
	end
	playerRoom[player.UserId] = nil
	local room = rooms[id]
	if not room then
		return
	end
	local idx = table.find(room.Members, player.UserId)
	if idx then
		table.remove(room.Members, idx)
	end
	room.Ready[player.UserId] = nil
	if #room.Members == 0 then
		rooms[id] = nil
	elseif room.HostUserId == player.UserId then
		room.HostUserId = room.Members[1]
	end
	Remotes.Event("RoomChanged"):FireClient(player, nil)
	pushRoom(rooms[id])
	broadcastList()
end

local function voiceError(player: Player): string?
	if VoiceService.HasVoice(player) then
		return nil
	end
	return "VOICE"
end

function LobbyService.Create(player: Player, data: any)
	if type(data) ~= "table" then
		return { Ok = false, Error = "Dados inválidos." }
	end
	local err = voiceError(player)
	if err then
		return { Ok = false, Error = err }
	end
	leave(player)
	local maxPlayers = math.clamp(math.floor(tonumber(data.MaxPlayers) or 4), Config.Room.MinPlayers, Config.Room.MaxPlayers)
	local difficulty = if type(data.Difficulty) == "string" and Config.Difficulties[data.Difficulty] then data.Difficulty else "Medio"
	local name = if type(data.Name) == "string" and #data.Name > 0 then filterName(player, data.Name) else "Sala de " .. player.DisplayName

	local id = tostring(nextId)
	nextId += 1
	local room: Room = {
		Id = id,
		Name = name,
		HostUserId = player.UserId,
		MaxPlayers = maxPlayers,
		Difficulty = difficulty,
		Private = data.Private == true,
		Code = string.format("%04d", rng:NextInteger(0, 9999)),
		Members = { player.UserId },
		Ready = {},
		State = "Waiting",
		Created = os.time(),
	}
	rooms[id] = room
	playerRoom[player.UserId] = id
	pushRoom(room)
	broadcastList()
	return { Ok = true, Room = roomSummary(room, player.UserId) }
end

function LobbyService.Join(player: Player, roomId: any, code: any)
	local err = voiceError(player)
	if err then
		return { Ok = false, Error = err }
	end
	local room: Room? = nil
	if type(roomId) == "string" then
		room = rooms[roomId]
	end
	-- entrar só pelo código (sala privada)
	if not room and type(code) == "string" then
		for _, r in rooms do
			if r.Code == code then
				room = r
				break
			end
		end
	end
	if not room then
		return { Ok = false, Error = "Sala não encontrada." }
	end
	if room.State ~= "Waiting" then
		return { Ok = false, Error = "A partida já começou." }
	end
	if #room.Members >= room.MaxPlayers then
		return { Ok = false, Error = "Sala cheia." }
	end
	if room.Private and code ~= room.Code and not table.find(room.Members, player.UserId) then
		return { Ok = false, Error = "Código incorreto." }
	end
	if table.find(room.Members, player.UserId) then
		return { Ok = true, Room = roomSummary(room, player.UserId) }
	end
	leave(player)
	table.insert(room.Members, player.UserId)
	playerRoom[player.UserId] = room.Id
	pushRoom(room)
	broadcastList()
	return { Ok = true, Room = roomSummary(room, player.UserId) }
end

local function startRoom(room: Room)
	room.State = "Starting"
	pushRoom(room)
	broadcastList()
	for i = Config.Room.CountdownSeconds, 1, -1 do
		for _, uid in room.Members do
			local p = Players:GetPlayerByUserId(uid)
			if p then
				Remotes.Event("RoomCountdown"):FireClient(p, i)
			end
		end
		task.wait(1)
		if not rooms[room.Id] then
			return
		end
	end

	local players = {}
	for _, uid in room.Members do
		local p = Players:GetPlayerByUserId(uid)
		if p then
			table.insert(players, p)
		end
	end
	if #players == 0 then
		rooms[room.Id] = nil
		return
	end

	local canTeleport = not RunService:IsStudio() and game.PlaceId ~= 0
	if canTeleport then
		local ok, err = pcall(function()
			local accessCode, privateServerId = TeleportService:ReserveServer(game.PlaceId)
			local map = MemoryStoreService:GetHashMap("WS_Matches")
			map:SetAsync(privateServerId, {
				Difficulty = room.Difficulty,
				Name = room.Name,
				Expected = #players,
			}, 3600)
			local options = Instance.new("TeleportOptions")
			options.ReservedServerAccessCode = accessCode
			options:SetTeleportData({ Difficulty = room.Difficulty, RoomName = room.Name })
			TeleportService:TeleportAsync(game.PlaceId, players, options)
		end)
		if not ok then
			warn("[Lobby] teleporte falhou: " .. tostring(err))
			room.State = "Waiting"
			for _, p in players do
				Remotes.Event("Notify"):FireClient(p, "Falha ao iniciar a partida. Tente de novo.", "error")
			end
			pushRoom(room)
			broadcastList()
			return
		end
	else
		-- Studio / teste local: partida neste servidor
		for _, p in players do
			playerRoom[p.UserId] = nil
		end
		rooms[room.Id] = nil
		broadcastList()
		MatchService.Start(players, room.Difficulty)
		return
	end
	rooms[room.Id] = nil
	broadcastList()
end

function LobbyService.CloseRoom(roomId: string)
	local room = rooms[roomId]
	if not room then
		return
	end
	for _, uid in table.clone(room.Members) do
		local p = Players:GetPlayerByUserId(uid)
		if p then
			leave(p)
		end
	end
	rooms[roomId] = nil
	broadcastList()
end

function LobbyService.GetRooms()
	local list = {}
	for _, r in rooms do
		table.insert(list, roomSummary(r, r.HostUserId))
		list[#list].Code = r.Code
	end
	return list
end

function LobbyService.ForceStart(roomId: string)
	local room = rooms[roomId]
	if room and room.State == "Waiting" then
		task.spawn(startRoom, room)
		return true
	end
	return false
end

function LobbyService.Init(matchService)
	MatchService = matchService

	Remotes.Func("CheckVoice").OnServerInvoke = function(player)
		return VoiceService.HasVoice(player)
	end

	Remotes.Func("GetLobbyState").OnServerInvoke = function(player)
		local list = {}
		for _, room in rooms do
			table.insert(list, roomSummary(room, player.UserId))
		end
		local my = playerRoom[player.UserId]
		return {
			Rooms = list,
			MyRoom = if my and rooms[my] then roomSummary(rooms[my], player.UserId) else nil,
			HasVoice = VoiceService.HasVoice(player),
			IsMatchServer = MatchService.IsMatchServer(),
		}
	end

	Remotes.Func("CreateRoom").OnServerInvoke = function(player, data)
		return LobbyService.Create(player, data)
	end

	Remotes.Func("JoinRoom").OnServerInvoke = function(player, roomId, code)
		return LobbyService.Join(player, roomId, code)
	end

	Remotes.Event("LeaveRoom").OnServerEvent:Connect(leave)

	Remotes.Event("ToggleReady").OnServerEvent:Connect(function(player)
		local id = playerRoom[player.UserId]
		local room = id and rooms[id]
		if room and room.State == "Waiting" then
			room.Ready[player.UserId] = not room.Ready[player.UserId]
			pushRoom(room)
			broadcastList()
		end
	end)

	Remotes.Event("KickFromRoom").OnServerEvent:Connect(function(player, userId)
		local id = playerRoom[player.UserId]
		local room = id and rooms[id]
		if room and room.HostUserId == player.UserId and type(userId) == "number" and userId ~= player.UserId then
			local target = Players:GetPlayerByUserId(userId)
			if target then
				leave(target)
				Remotes.Event("Notify"):FireClient(target, "Você foi removido da sala.", "warn")
			end
		end
	end)

	Remotes.Event("StartRoom").OnServerEvent:Connect(function(player)
		local id = playerRoom[player.UserId]
		local room = id and rooms[id]
		if not room or room.HostUserId ~= player.UserId or room.State ~= "Waiting" then
			return
		end
		local minPlayers = Config.Room.MinPlayers
		if RunService:IsStudio() and Config.Room.AllowSoloInStudio then
			minPlayers = 1
		end
		if #room.Members < minPlayers then
			Remotes.Event("Notify"):FireClient(player, "Precisa de pelo menos " .. minPlayers .. " jogadores.", "warn")
			return
		end
		for _, uid in room.Members do
			if uid ~= room.HostUserId and not room.Ready[uid] then
				Remotes.Event("Notify"):FireClient(player, "Todos precisam estar prontos.", "warn")
				return
			end
			local p = Players:GetPlayerByUserId(uid)
			if p and not VoiceService.HasVoice(p) then
				Remotes.Event("Notify"):FireClient(player, p.DisplayName .. " está sem voice chat.", "warn")
				return
			end
		end
		task.spawn(startRoom, room)
	end)

	Players.PlayerAdded:Connect(function(player)
		-- convite de amigo: LaunchData = id da sala
		local ok, joinData = pcall(function()
			return player:GetJoinData()
		end)
		if ok and joinData and type(joinData.LaunchData) == "string" then
			local roomId = joinData.LaunchData
			task.delay(4, function()
				if player.Parent and rooms[roomId] then
					local result = LobbyService.Join(player, roomId, rooms[roomId].Code)
					if result.Ok then
						Remotes.Event("Notify"):FireClient(player, "Você entrou na sala do seu amigo!", "ok")
					end
				end
			end)
		end
	end)

	Players.PlayerRemoving:Connect(leave)
end

function LobbyService.RoomOf(player: Player): string?
	return playerRoom[player.UserId]
end

return LobbyService
