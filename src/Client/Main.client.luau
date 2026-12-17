--[[
	==================== WALKER SENTINELY ====================
	ARQUIVO: Main (LocalScript)
	LOCAL NO EXPLORER: StarterPlayer > StarterPlayerScripts > Client > Main
	O QUE FAZ: Liga TODO o lado do jogador, na ordem certa:
	  1. Desliga o CHAT DE TEXTO por completo (janela, barra de digitar e balões).
	     O jogo é só por VOZ.
	  2. Cria a tela "WalkerUI" e espera a tela de carregamento terminar.
	  3. Inicia os controladores (configurações, câmera, luzes, voz, legendas, monstro, controles).
	  4. Inicia as telas (menu, jogar, configurações, créditos, atualizações, HUD, painel do dono).
	  5. Troca entre MENU (câmera cinematográfica no mapa) e PARTIDA (primeira pessoa)
	     usando o atributo "InMatch" que o servidor coloca no jogador.
	  TERCEIRA PESSOA É PROIBIDA: na partida a câmera é sempre LockFirstPerson, e o modo
	  espectador mostra a visão em primeira pessoa de quem está vivo.
	DEPENDE DE: Controllers/*, UI/*, ReplicatedStorage.Shared (Remotes, Config).
	INSTRUÇÕES PARA O ROBLOX ASSISTANT:
	  - Não reative o chat de texto aqui nem no TextChatService (pedido do dono).
	  - Não mude CameraMode para Classic nem aumente CameraMaxZoomDistance.
	  - Para adicionar uma tela nova: crie o ModuleScript em Client > UI com Init(gui, deps)
	    e chame aqui no bloco "Telas", adicionando-o à tabela deps.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")
local TextChatService = game:GetService("TextChatService")
local Lighting = game:GetService("Lighting")

local player = Players.LocalPlayer
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared.Remotes)

local Controllers = script.Parent:WaitForChild("Controllers")
local UI = script.Parent:WaitForChild("UI")

-- ===================== 1. chat de texto DESLIGADO =====================
local function disableTextChat()
	pcall(function()
		local window = TextChatService:FindFirstChildOfClass("ChatWindowConfiguration")
		if window then
			window.Enabled = false
		end
		local input = TextChatService:FindFirstChildOfClass("ChatInputBarConfiguration")
		if input then
			input.Enabled = false
		end
		local bubbles = TextChatService:FindFirstChildOfClass("BubbleChatConfiguration")
		if bubbles then
			bubbles.Enabled = false
		end
	end)
	-- SetCore/SetCoreGuiEnabled pode falhar se o CoreGui ainda não carregou: tenta algumas vezes
	for _ = 1, 10 do
		local ok = pcall(function()
			StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Chat, false)
		end)
		if ok then
			break
		end
		task.wait(0.5)
	end
end
disableTextChat()
TextChatService.ChildAdded:Connect(function()
	task.defer(disableTextChat)
end)

-- ===================== 2. tela principal =====================
local gui = Instance.new("ScreenGui")
gui.Name = "WalkerUI"
gui.IgnoreGuiInset = true
gui.ResetOnSpawn = false
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.DisplayOrder = 5
gui.Parent = player:WaitForChild("PlayerGui")

local scale = Instance.new("UIScale")
scale.Parent = gui

-- espera a tela de carregamento (ReplicatedFirst > LoadingScreen) terminar
local t0 = os.clock()
while not player:GetAttribute("LoadingDone") and os.clock() - t0 < 60 do
	task.wait(0.1)
end

-- ===================== 3. controladores =====================
local Settings = require(Controllers.SettingsController)
local Camera = require(Controllers.CameraController)
local LightingController = require(Controllers.LightingController)
local Voice = require(Controllers.VoiceController)
local Captions = require(Controllers.CaptionController)
local MonsterFX = require(Controllers.MonsterFX)
local Input = require(Controllers.InputController)

local Theme = require(UI.Theme)
local C = require(UI.Components)
local Notifications = require(UI.Notifications)
local MainMenu = require(UI.MainMenu)
local PlayMenu = require(UI.PlayMenu)
local SettingsMenu = require(UI.SettingsMenu)
local CreditsMenu = require(UI.CreditsMenu)
local UpdatesMenu = require(UI.UpdatesMenu)
local HUD = require(UI.HUD)
local AdminPanel = require(UI.AdminPanel)

local function safeInit(name: string, fn: () -> ())
	local ok, err = pcall(fn)
	if not ok then
		warn("[Walker] erro ao iniciar " .. name .. ": " .. tostring(err))
	end
end

safeInit("Settings", Settings.Init)

-- acessibilidade da interface (antes de criar as telas)
Theme.SetFontChoice(Settings.Get("TextFont"))
Theme.SetHighContrast(Settings.Get("HighContrastUI"))

local function applyScale()
	local cam = workspace.CurrentCamera
	local vp = if cam then cam.ViewportSize else Vector2.new(1280, 720)
	-- telas pequenas (celular) diminuem um pouco para caber tudo
	local base = math.clamp(math.min(vp.X / 1280, vp.Y / 720) * 1.05, 0.55, 1.25)
	scale.Scale = base * ((Settings.Get("UIScale") or 100) / 100)
end
applyScale()
workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(applyScale)

safeInit("Camera", function()
	Camera.Init(Settings)
end)
safeInit("Lighting", function()
	LightingController.Init(Settings)
end)
safeInit("Captions", function()
	Captions.Init(Settings, Theme, gui)
end)
safeInit("MonsterFX", function()
	MonsterFX.Init(Settings, Camera, gui)
end)
safeInit("Input", function()
	Input.Init(Settings)
end)
-- a voz espera o atributo do servidor; roda em paralelo para não travar o resto
task.spawn(function()
	safeInit("Voice", function()
		Voice.Init(Settings)
	end)
end)

-- ===================== 4. telas =====================
local deps = {
	Settings = Settings,
	Camera = Camera,
	Input = Input,
	Voice = Voice,
	Notifications = Notifications,
	MainMenu = MainMenu,
	PlayMenu = PlayMenu,
	SettingsMenu = SettingsMenu,
	CreditsMenu = CreditsMenu,
	UpdatesMenu = UpdatesMenu,
	HUD = HUD,
	AdminPanel = AdminPanel,
}

safeInit("Notifications", function()
	Notifications.Init(gui)
end)
safeInit("HUD", function()
	HUD.Init(gui, deps)
end)
safeInit("MainMenu", function()
	MainMenu.Init(gui, deps)
end)
safeInit("PlayMenu", function()
	PlayMenu.Init(gui, deps)
end)
safeInit("SettingsMenu", function()
	SettingsMenu.Init(gui, deps)
end)
safeInit("CreditsMenu", function()
	CreditsMenu.Init(gui, deps)
end)
safeInit("UpdatesMenu", function()
	UpdatesMenu.Init(gui, deps)
end)
safeInit("AdminPanel", function()
	AdminPanel.Init(gui, deps)
end)

Settings.OnChanged(function(id)
	if id == "UIScale" then
		applyScale()
	elseif id == "TextFont" or id == "HighContrastUI" then
		Theme.SetFontChoice(Settings.Get("TextFont"))
		Theme.SetHighContrast(Settings.Get("HighContrastUI"))
		C.Refresh(gui)
	end
end)

-- ===================== 5. menu <-> partida =====================
local function isMatchServer(): boolean
	return game.PrivateServerId ~= "" and game.PrivateServerOwnerId == 0
end

local function enterMenu()
	HUD.Show(false)
	HUD.Spectate(false)
	Input.SetActive(false)
	Camera.SetMenu()
	MainMenu.Show()
	Lighting:SetAttribute("InMenu", true)
end

local function enterMatch()
	MainMenu.Hide()
	PlayMenu.Close()
	HUD.HideEnd()
	Camera.SetPlay()
	HUD.Show(true)
	Input.SetActive(true)
	Lighting:SetAttribute("InMenu", false)
end

local function onInMatch()
	if player:GetAttribute("InMatch") then
		enterMatch()
	else
		enterMenu()
	end
end
player:GetAttributeChangedSignal("InMatch"):Connect(onInMatch)

if player:GetAttribute("InMatch") then
	enterMatch()
elseif isMatchServer() then
	-- servidor de partida: tela preta curta até o servidor começar a partida
	Notifications.Show("Entrando na partida...", "info")
else
	enterMenu()
end

-- espectador (só em primeira pessoa, olhando pelos olhos de quem está vivo)
Remotes.Event("Spectate").OnClientEvent:Connect(function(on: boolean)
	if on then
		Input.SetActive(false)
		Camera.SetSpectate()
		HUD.Spectate(true)
	else
		HUD.Spectate(false)
		Camera.SetPlay()
		Input.SetActive(true)
	end
end)

Remotes.Event("MatchEnded").OnClientEvent:Connect(function(summary)
	Input.SetActive(false)
	Camera.SetMouseFree(true)
	HUD.ShowEnd(summary)
end)

-- garantia extra contra terceira pessoa: se algo mudar o modo, volta para primeira pessoa
player:GetPropertyChangedSignal("CameraMode"):Connect(function()
	if player:GetAttribute("InMatch") and player.CameraMode ~= Enum.CameraMode.LockFirstPerson then
		player.CameraMode = Enum.CameraMode.LockFirstPerson
	end
end)
player:GetPropertyChangedSignal("CameraMaxZoomDistance"):Connect(function()
	if player.CameraMaxZoomDistance > 0.5 then
		player.CameraMaxZoomDistance = 0.5
	end
end)
