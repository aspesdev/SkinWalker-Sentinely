--[[
	==================== WALKER SENTINELY ====================
	ARQUIVO: Remotes (ModuleScript)
	LOCAL NO EXPLORER: ReplicatedStorage > Shared > Remotes
	O QUE FAZ: Cria (no servidor) e encontra (no jogador) todos os RemoteEvents e RemoteFunctions,
	  dentro da pasta ReplicatedStorage > Remotes. Use Remotes.Event("Nome") e Remotes.Func("Nome").
	DEPENDE DE: nada.
	INSTRUÇÕES PARA O ROBLOX ASSISTANT:
	  - Para um remote novo, adicione o nome na lista EVENTS ou FUNCTIONS abaixo.
	  - Sempre valide no servidor tudo que chega do jogador.
	  - Não recrie remotes de chat de texto (o jogo é só por voz).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local EVENTS = {
	-- Lobby / salas
	"RoomsUpdated", "RoomChanged", "LeaveRoom", "ToggleReady", "StartRoom", "KickFromRoom", "RoomCountdown",
	-- Configurações
	"SaveSettings",
	-- Partida
	"MatchState", "Notify", "Jumpscare", "DropBody", "Flashlight", "Sprint",
	"Caption", "Transform", "MatchEnded", "Spectate",
	-- Voz
	"VoiceHeard", "VoiceActive", "MonsterSpeak", "MonsterVoiceState",
	-- Admin / global
	"ConfigChanged", "Announce", "AdminLog",
}

local FUNCTIONS = {
	"GetLobbyState", "CreateRoom", "JoinRoom", "CheckVoice",
	"GetSettings", "SubmitFeedback",
	"AdminCommand", "AdminGetState", "IsAdmin",
}

local Remotes = {}

local folder: Folder
if RunService:IsServer() then
	folder = ReplicatedStorage:FindFirstChild("Remotes") :: Folder
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "Remotes"
		folder.Parent = ReplicatedStorage
	end
	for _, name in EVENTS do
		if not folder:FindFirstChild(name) then
			local e = Instance.new("RemoteEvent")
			e.Name = name
			e.Parent = folder
		end
	end
	for _, name in FUNCTIONS do
		if not folder:FindFirstChild(name) then
			local f = Instance.new("RemoteFunction")
			f.Name = name
			f.Parent = folder
		end
	end
else
	folder = ReplicatedStorage:WaitForChild("Remotes") :: Folder
end

function Remotes.Event(name: string): RemoteEvent
	return folder:WaitForChild(name) :: RemoteEvent
end

function Remotes.Func(name: string): RemoteFunction
	return folder:WaitForChild(name) :: RemoteFunction
end

return Remotes
