--[[
	==================== WALKER SENTINELY ====================
	ARQUIVO: SettingsController (ModuleScript)
	LOCAL NO EXPLORER: StarterPlayer > StarterPlayerScripts > Client > Controllers > SettingsController
	O QUE FAZ: Guarda as configurações do jogador (carrega do servidor, salva automático)
	  e APLICA cada uma: FOV, sensibilidade, inverter Y, brilho, contraste, modos de
	  daltonismo, volumes por categoria, tamanho da interface, fonte, alto contraste,
	  qualidade gráfica (inclusive o modo automático para celular simples).
	  Também recebe mudanças da Config feitas ao vivo pelo painel do dono.
	INSTRUÇÕES PARA O ROBLOX ASSISTANT:
	  - Para adicionar uma configuração nova, edite ReplicatedStorage > Shared > SettingsSchema
	    e depois aplique o efeito na função apply() abaixo.
]]

local Players = game:GetService("Players")
local Lighting = game:GetService("Lighting")
local SoundService = game:GetService("SoundService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local SettingsSchema = require(Shared.SettingsSchema)
local Remotes = require(Shared.Remotes)
local Config = require(Shared.Config)
local Util = require(Shared.Util)

local player = Players.LocalPlayer

local SettingsController = {}
SettingsController.Values = table.clone(SettingsSchema.Defaults)

local listeners: { (string, any) -> () } = {}
local pending: { [string]: any } = {}
local saveScheduled = false

function SettingsController.Get(id: string): any
	return SettingsController.Values[id]
end

function SettingsController.OnChanged(fn: (string, any) -> ())
	table.insert(listeners, fn)
end

-- Qualidade efetiva ("Baixo"/"Médio"/"Alto")
function SettingsController.Quality(): string
	local q = SettingsController.Values.Quality
	if q == "Automático" then
		return player:GetAttribute("AutoQuality") or "Médio"
	end
	return q
end

function SettingsController.Key(id: string): Enum.KeyCode
	local name = SettingsController.Values[id]
	local ok, key = pcall(function()
		return (Enum.KeyCode :: any)[name]
	end)
	return if ok and key then key else Enum.KeyCode.Unknown
end

-- ===================== efeitos =====================

local cc: ColorCorrectionEffect
local function ensureCC()
	if not cc or not cc.Parent then
		cc = Instance.new("ColorCorrectionEffect")
		cc.Name = "AccessibilityCC"
		cc.Parent = Lighting
	end
	return cc
end

local COLORBLIND = {
	["Nenhum"] = { Tint = Color3.new(1, 1, 1), Sat = 0 },
	["Protanopia"] = { Tint = Color3.fromRGB(255, 236, 214), Sat = -0.05 },
	["Deuteranopia"] = { Tint = Color3.fromRGB(255, 228, 236), Sat = -0.05 },
	["Tritanopia"] = { Tint = Color3.fromRGB(228, 246, 255), Sat = -0.05 },
}

local function setGroupVolume(name: string, v: number)
	local g = SoundService:FindFirstChild(name)
	if g and g:IsA("SoundGroup") then
		g.Volume = v
	end
end

local function apply(id: string?)
	local v = SettingsController.Values
	local all = id == nil
	if all or id == "FOV" then
		local cam = workspace.CurrentCamera
		if cam and player:GetAttribute("InMatch") then
			cam.FieldOfView = v.FOV
		end
	end
	if all or id == "Sensitivity" then
		UserInputService.MouseDeltaSensitivity = v.Sensitivity / 100
	end
	if all or id == "InvertY" then
		pcall(function()
			(UserSettings().GameSettings :: any).CameraYInverted = v.InvertY
		end)
	end
	if all or id == "Brightness" or id == "Gamma" or id == "ColorblindMode" then
		local c = ensureCC()
		local cb = COLORBLIND[v.ColorblindMode] or COLORBLIND["Nenhum"]
		c.Brightness = v.Brightness / 250
		c.Contrast = v.Gamma / 250
		c.TintColor = cb.Tint
		c.Saturation = cb.Sat
	end
	if all or string.find(id :: string, "Volume") then
		local m = v.MasterVolume / 100
		setGroupVolume("Music", m * v.MusicVolume / 100)
		setGroupVolume("SFX", m * v.SFXVolume / 100)
		setGroupVolume("Ambient", m * v.AmbientVolume / 100)
		setGroupVolume("Monster", m * v.MonsterVolume / 100)
		setGroupVolume("UI", m * v.UIVolume / 100)
	end
	if all or id == "Quality" then
		local q = SettingsController.Quality()
		player:SetAttribute("EffectiveQuality", q)
		for _, e in Lighting:GetChildren() do
			if e:IsA("BloomEffect") then
				e.Enabled = q ~= "Baixo"
			elseif e:IsA("Atmosphere") then
				e.Density = if q == "Baixo" then 0.36 else 0.42
			end
		end
	end
	for _, fn in listeners do
		task.spawn(fn, id or "*", if id then v[id] else nil)
	end
end
SettingsController.Apply = apply

function SettingsController.Set(id: string, value: any)
	local clean = SettingsSchema.Sanitize(id, value)
	if clean == nil then
		return
	end
	SettingsController.Values[id] = clean
	pending[id] = clean
	apply(id)
	if not saveScheduled then
		saveScheduled = true
		task.delay(2, function()
			saveScheduled = false
			local batch = pending
			pending = {}
			Remotes.Event("SaveSettings"):FireServer(batch)
		end)
	end
end

function SettingsController.ResetAll()
	for k, v in SettingsSchema.Defaults do
		SettingsController.Set(k, v)
	end
end

-- Coloca cada Sound no grupo certo (atributo "Group" vindo do servidor)
local function assignGroup(s: Instance)
	if s:IsA("Sound") then
		local g = s:GetAttribute("Group")
		if g then
			local sg = SoundService:FindFirstChild(g)
			if sg and sg:IsA("SoundGroup") then
				s.SoundGroup = sg
			end
		end
	end
end

function SettingsController.Init()
	local ok, data = pcall(function()
		return Remotes.Func("GetSettings"):InvokeServer()
	end)
	if ok and type(data) == "table" then
		for k, val in data.Settings or {} do
			if SettingsSchema.Index[k] then
				SettingsController.Values[k] = val
			end
		end
		for path, val in data.ConfigOverrides or {} do
			Util.SetPath(Config, path, val)
		end
	end

	Remotes.Event("ConfigChanged").OnClientEvent:Connect(function(path, value)
		Util.SetPath(Config, path, value)
	end)

	for _, d in workspace:GetDescendants() do
		assignGroup(d)
	end
	for _, d in SoundService:GetDescendants() do
		assignGroup(d)
	end
	workspace.DescendantAdded:Connect(assignGroup)
	SoundService.DescendantAdded:Connect(assignGroup)

	player:GetAttributeChangedSignal("AutoQuality"):Connect(function()
		apply("Quality")
	end)
	player:GetAttributeChangedSignal("InMatch"):Connect(function()
		apply("FOV")
	end)
	apply(nil)
end

return SettingsController
