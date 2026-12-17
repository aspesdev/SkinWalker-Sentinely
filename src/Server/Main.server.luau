--[[
	==================== WALKER SENTINELY ====================
	ARQUIVO: Main (Script de servidor)
	LOCAL NO EXPLORER: ServerScriptService > Server > Main
	O QUE FAZ: Liga tudo no servidor, na ordem certa:
	  mapa -> iluminação noturna -> dados -> voz -> cérebro do monstro -> partida ->
	  monstro -> salas -> painel do dono. Também responde configurações do jogador
	  e feedbacks, e esconde a lista de jogadores durante a partida.
	DEPENDE DE: todos os módulos em ServerScriptService > Server > Services.

	INSTRUÇÕES PARA O ROBLOX ASSISTANT:
	  - Este é o ÚNICO Script de servidor. Não duplique.
	  - Em Lighting, se puder, mude "Technology" para "Future" (PC) - o script já
	    ajusta o resto (névoa, cores, atmosfera). Em celular fraco o jogo reduz sozinho.
]]

local Players = game:GetService("Players")
local Lighting = game:GetService("Lighting")
local SoundService = game:GetService("SoundService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Remotes = require(Shared.Remotes) -- cria os RemoteEvents
local Assets = require(Shared.Assets)

local Services = script.Parent:WaitForChild("Services")
local MapBuilder = require(Services.MapBuilder)
local DataService = require(Services.DataService)
local VoiceService = require(Services.VoiceService)
local MimicBrain = require(Services.MimicBrain)
local MatchService = require(Services.MatchService)
local MonsterService = require(Services.MonsterService)
local LobbyService = require(Services.LobbyService)
local AdminService = require(Services.AdminService)

-- ===================== iluminação noturna =====================
local function setupLighting()
	Lighting.ClockTime = Config.World.ClockTime
	Lighting.Brightness = 0.2
	Lighting.FogEnd = Config.World.FogEnd
	Lighting.FogStart = 20
	Lighting.FogColor = Color3.fromRGB(12, 13, 20)
	Lighting.Ambient = Color3.fromRGB(16, 16, 22)
	Lighting.OutdoorAmbient = Color3.fromRGB(28, 28, 38)
	Lighting.EnvironmentDiffuseScale = 0.2
	Lighting.EnvironmentSpecularScale = 0.3
	Lighting.GlobalShadows = true

	-- Remove os efeitos PADRÃO do Baseplate (Atmosphere, Sky, Bloom, DepthOfField, SunRays...).
	-- Eles são de dia e brigariam com os efeitos noturnos criados abaixo.
	local OURS = { NightAtmosphere = true, NightGrade = true, LampBloom = true, NightSky = true }
	for _, child in Lighting:GetChildren() do
		if not OURS[child.Name] and (child:IsA("PostEffect") or child:IsA("Atmosphere") or child:IsA("Sky") or child:IsA("Clouds")) then
			child:Destroy()
		end
	end

	local function ensure(className: string, name: string)
		local inst = Lighting:FindFirstChild(name)
		if not inst then
			inst = Instance.new(className)
			inst.Name = name
			inst.Parent = Lighting
		end
		return inst
	end
	local atm = ensure("Atmosphere", "NightAtmosphere") :: Atmosphere
	atm.Density = 0.42
	atm.Offset = 0.1
	atm.Color = Color3.fromRGB(40, 42, 56)
	atm.Decay = Color3.fromRGB(20, 18, 24)
	atm.Glare = 0
	atm.Haze = 2.2
	local cc = ensure("ColorCorrectionEffect", "NightGrade") :: ColorCorrectionEffect
	cc.Saturation = -0.25
	cc.Contrast = 0.12
	cc.Brightness = -0.02
	cc.TintColor = Color3.fromRGB(235, 228, 215)
	local bloom = ensure("BloomEffect", "LampBloom") :: BloomEffect
	bloom.Intensity = 0.6
	bloom.Size = 30
	bloom.Threshold = 1.4
	local sky = ensure("Sky", "NightSky") :: Sky
	sky.StarCount = 400
	sky.MoonAngularSize = 8
	sky.CelestialBodiesShown = true

	-- grupos de som (volumes por categoria controlados nas Configurações do jogador)
	for _, g in { "Music", "SFX", "Ambient", "Monster", "UI", "Voice" } do
		if not SoundService:FindFirstChild(g) then
			local sg = Instance.new("SoundGroup")
			sg.Name = g
			sg.Parent = SoundService
		end
	end

	-- som ambiente global
	local amb = Assets.Sound("AmbientNight")
	if amb then
		local s = Instance.new("Sound")
		s.Name = "AmbientNight"
		s.SoundId = amb
		s.Looped = true
		s.Volume = 0.5
		s:SetAttribute("Group", "Ambient")
		s.Parent = SoundService
		s:Play()
	end
	workspace:SetAttribute("FlickerEnabled", Config.World.FlickerEnabled)
	workspace:SetAttribute("Blackout", Config.World.BlackoutActive)
	workspace:SetAttribute("FlickerMultiplier", 1)
end

-- ===================== início =====================
local services = {
	MapBuilder = MapBuilder,
	DataService = DataService,
	VoiceService = VoiceService,
	MimicBrain = MimicBrain,
	MatchService = MatchService,
	MonsterService = MonsterService,
	LobbyService = LobbyService,
	AdminService = AdminService,
}

AdminService.Init(services) -- carrega Config salva antes de construir o mapa
MapBuilder.Build()
setupLighting()
MimicBrain.Init()
VoiceService.Init(services)
MatchService.Init(services)
MonsterService.Init(services)
LobbyService.Init(MatchService)

workspace:SetAttribute("IsMatchServer", MatchService.IsMatchServer())

-- ===================== chat de TEXTO desligado =====================
-- O jogo é só por voz. Mesmo que alguém crie um canal de texto, nada é entregue.
local TextChatService = game:GetService("TextChatService")
local function blockChannel(ch: Instance)
	if ch:IsA("TextChannel") then
		ch.ShouldDeliverCallback = function()
			return false
		end
	end
end
for _, d in TextChatService:GetDescendants() do
	blockChannel(d)
end
TextChatService.DescendantAdded:Connect(blockChannel)

-- ===================== configurações do jogador =====================
Remotes.Func("GetSettings").OnServerInvoke = function(player)
	local data = table.clone(DataService.LoadSettings(player))
	data.__dirty = nil
	return {
		Settings = data,
		ConfigOverrides = AdminService.GetOverrides(),
	}
end

local lastSave: { [number]: number } = {}
Remotes.Event("SaveSettings").OnServerEvent:Connect(function(player, changes)
	DataService.UpdateSettings(player, changes)
	local t = os.clock()
	if not lastSave[player.UserId] or t - lastSave[player.UserId] > 15 then
		lastSave[player.UserId] = t
		task.delay(6, function()
			DataService.SaveSettings(player)
		end)
	end
end)

-- ===================== feedback =====================
local lastFeedback: { [number]: number } = {}
Remotes.Func("SubmitFeedback").OnServerInvoke = function(player, text, rating)
	if type(text) ~= "string" or #text < 3 then
		return { Ok = false, Error = "Escreva um pouco mais." }
	end
	if lastFeedback[player.UserId] and os.clock() - lastFeedback[player.UserId] < 60 then
		return { Ok = false, Error = "Aguarde um minuto para enviar outro." }
	end
	lastFeedback[player.UserId] = os.clock()
	text = string.sub(text, 1, Config.FeedbackMaxLength)
	local filtered = VoiceService.Filter(text, player.UserId) or "[filtrado]"
	local ok = DataService.AddFeedback({
		UserId = player.UserId,
		Name = player.Name,
		Text = filtered,
		Rating = if type(rating) == "number" then math.clamp(math.floor(rating), 1, 5) else nil,
		Version = Config.Version,
		Time = os.time(),
	})
	return { Ok = ok, Error = if ok then nil else "Não foi possível salvar agora." }
end

Players.PlayerRemoving:Connect(function(p)
	DataService.Release(p)
	lastSave[p.UserId] = nil
end)

game:BindToClose(function()
	for _, p in Players:GetPlayers() do
		DataService.SaveSettings(p)
	end
end)

print(string.format("[%s] servidor pronto (v%s) - partida: %s", Config.GameName, Config.Version, tostring(MatchService.IsMatchServer())))
