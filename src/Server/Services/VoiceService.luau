--[[
	==================== WALKER SENTINELY ====================
	ARQUIVO: VoiceService (ModuleScript)
	LOCAL NO EXPLORER: ServerScriptService > Server > Services > VoiceService
	O QUE FAZ (lado do servidor do sistema de VOZ):
	  1) OBRIGA voice chat: confere se cada jogador tem voz ativa.
	  2) Cria o microfone de cada jogador (AudioDeviceInput). Como o voice padrão do Roblox
	     fica DESLIGADO (EnableDefaultVoice = false), o script do cliente
	     (Client > Controllers > VoiceController) monta a voz de todo mundo com o
	     FILTRO DE RÁDIO, que fica mais forte quanto mais longe a pessoa está.
	  3) FALA -> TEXTO: cada jogador transcreve a própria fala (AudioSpeechToText) e
	     manda para cá. O texto vai para o MimicBrain (o monstro aprende nomes, apelidos,
	     gírias e piadas PELA VOZ) e vira legenda para quem estiver perto.
	  4) Controla o limite de uso do Roblox para fala->texto
	     (1 + 5 x jogadores pedidos por minuto).
	  5) Escolhe a voz artificial (texto->fala) usada pelo monstro para cada disfarce:
	     VoiceId 1001 (português masculino) ou 1002 (português feminino), tom e velocidade.
	     O dono pode trocar pelo painel.
	  O roubo de voz e o eco são feitos no cliente; aqui só ficam os atributos que mandam.
	DEPENDE DE: Config.Voice, Remotes, MimicBrain.

	PRIVACIDADE: nenhum áudio é gravado. O texto transcrito fica só na memória do
	servidor durante a partida e passa pelo filtro de texto do Roblox antes de aparecer.

	INSTRUÇÕES PARA O ROBLOX ASSISTANT:
	  - Game Settings > Communication: ative "Microphone".
	  - Selecione VoiceChatService no Explorer e defina:
	      UseAudioApi = Enabled
	      EnableDefaultVoice = false   (o jogo monta a voz sozinho, com filtro de rádio)
	  - Para testar voz no Studio use Test > "Team Test" (no "Local Server" a voz não passa
	    de um jogador para outro).
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local VoiceChatService = game:GetService("VoiceChatService")
local TextService = game:GetService("TextService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Remotes = require(Shared.Remotes)

local VoiceService = {}

local cache: { [number]: boolean } = {}
local MimicBrain: any = nil
local MatchService: any = nil

-- ======== voz obrigatória ========

function VoiceService.HasVoice(player: Player): boolean
	if not Config.Voice.Required then
		return true
	end
	if RunService:IsStudio() and Config.Voice.BypassInStudio then
		return true
	end
	if cache[player.UserId] ~= nil then
		return cache[player.UserId]
	end
	local ok, enabled = pcall(function()
		return VoiceChatService:IsVoiceEnabledForUserIdAsync(player.UserId)
	end)
	local result = ok and enabled == true
	cache[player.UserId] = result
	return result
end

-- ======== microfone de cada jogador ========

local function ensureInput(player: Player)
	local input = player:FindFirstChild("VoiceInput")
	if input then
		return input
	end
	local ok = pcall(function()
		local i = Instance.new("AudioDeviceInput")
		i.Name = "VoiceInput"
		i.Player = player
		i.Parent = player
	end)
	if not ok then
		warn("[VoiceService] Audio API indisponível. Ative VoiceChatService.UseAudioApi.")
	end
	return player:FindFirstChild("VoiceInput")
end

-- ======== perfil de voz artificial do disfarce ========

local voiceProfiles: { [number]: { VoiceId: number, Pitch: number, Speed: number } } = {}

function VoiceService.GetTTSProfile(userId: number)
	local p = voiceProfiles[userId]
	if not p then
		local rng = Random.new(userId)
		p = {
			VoiceId = if rng:NextNumber() < 0.5 then 1001 else 1002,
			Pitch = math.floor(rng:NextNumber(-3, 3) * 10) / 10,
			Speed = math.floor(rng:NextNumber(0.95, 1.12) * 100) / 100,
		}
		voiceProfiles[userId] = p
	end
	return p
end

function VoiceService.SetTTSProfile(userId: number, voiceId: number?, pitch: number?, speed: number?)
	local p = VoiceService.GetTTSProfile(userId)
	if voiceId then
		p.VoiceId = voiceId
	end
	if pitch then
		p.Pitch = math.clamp(pitch, -12, 12)
	end
	if speed then
		p.Speed = math.clamp(speed, 0.5, 2)
	end
end

-- ======== fala -> texto ========

local sttWindow: { number } = {}
local perPlayer: { [number]: { number } } = {}

local function budgetPerMinute(): number
	return 1 + 5 * #Players:GetPlayers()
end

local function prune(list: { number }, now: number)
	while list[1] and now - list[1] > 60 do
		table.remove(list, 1)
	end
end

-- Decide quem fica com fala->texto ligado (atributo "STT" no Player)
local function rebalanceSTT()
	local now = os.clock()
	prune(sttWindow, now)
	local budget = budgetPerMinute()
	local used = #sttWindow
	local players = Players:GetPlayers()
	for _, p in players do
		local list = perPlayer[p.UserId] or {}
		perPlayer[p.UserId] = list
		prune(list, now)
		local fairShare = math.max(2, math.floor(budget / math.max(#players, 1)))
		local on = Config.Voice.SpeechToText and p:GetAttribute("InMatch") == true
		if used >= budget - 1 then
			on = false
		elseif #list >= fairShare + 2 then
			on = false
		end
		p:SetAttribute("STT", on)
	end
end

local function filterFor(text: string, userId: number): string?
	local ok, result = pcall(function()
		local r = TextService:FilterStringAsync(text, userId, Enum.TextFilterContext.PublicChat)
		return r:GetNonChatStringForBroadcastAsync()
	end)
	if ok and type(result) == "string" and #result > 0 then
		return result
	end
	return nil
end
VoiceService.Filter = filterFor

-- Manda uma legenda de voz para quem está perto de `pos`
function VoiceService.BroadcastVoiceCaption(speakerName: string, text: string, pos: Vector3, range: number?)
	range = range or 70
	for _, p in Players:GetPlayers() do
		local char = p.Character
		local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
		if hrp and (hrp.Position - pos).Magnitude <= (range :: number) then
			Remotes.Event("Caption"):FireClient(p, {
				Kind = "voice",
				Speaker = speakerName,
				Text = text,
				Position = pos,
			})
		end
	end
end

local function onHeard(player: Player, text: any)
	if type(text) ~= "string" or #text == 0 or #text > 300 then
		return
	end
	if not player:GetAttribute("InMatch") then
		return
	end
	local now = os.clock()
	table.insert(sttWindow, now)
	local list = perPlayer[player.UserId] or {}
	perPlayer[player.UserId] = list
	table.insert(list, now)

	if MimicBrain then
		MimicBrain.Learn(player, text, "voice")
	end
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if hrp then
		task.spawn(function()
			local clean = filterFor(text, player.UserId)
			if clean then
				VoiceService.BroadcastVoiceCaption(player.DisplayName, clean, hrp.Position)
			end
		end)
	end
end

-- Jogador avisa que começou/parou de falar (usado pelo roubo de voz)
local function onVoiceActive(player: Player, active: any)
	player:SetAttribute("Speaking", active == true)
end

function VoiceService.Init(services)
	MimicBrain = services.MimicBrain
	MatchService = services.MatchService

	Remotes.Event("VoiceHeard").OnServerEvent:Connect(onHeard)
	Remotes.Event("VoiceActive").OnServerEvent:Connect(onVoiceActive)

	-- liga o voice padrão do Roblox de novo se a Audio API estiver indisponível
	pcall(function()
		workspace:SetAttribute("CustomVoice", VoiceChatService.UseAudioApi == Enum.AudioApiRollout.Enabled)
	end)

	local function setup(p: Player)
		task.spawn(ensureInput, p)
		VoiceService.GetTTSProfile(p.UserId)
	end
	for _, p in Players:GetPlayers() do
		setup(p)
	end
	Players.PlayerAdded:Connect(setup)
	Players.PlayerRemoving:Connect(function(p)
		cache[p.UserId] = nil
		perPlayer[p.UserId] = nil
	end)

	task.spawn(function()
		while true do
			rebalanceSTT()
			task.wait(3)
		end
	end)
end

return VoiceService
