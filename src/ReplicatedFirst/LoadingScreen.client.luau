--[[
	==================== WALKER SENTINELY ====================
	ARQUIVO: LoadingScreen (LocalScript)
	LOCAL NO EXPLORER: ReplicatedFirst > LoadingScreen
	O QUE FAZ: Primeira coisa que o jogador vê.
	  - Remove a tela de carregamento padrão do Roblox.
	  - Mostra o logo e uma barra de progresso com etapas reais:
	    carregar assets -> detectar aparelho -> otimizar -> construir o condomínio -> interface.
	  - DETECTA CELULAR SIMPLES (tela touch, pouca memória gráfica, FPS baixo) e liga o
	    modo de qualidade "Baixo" (menos luzes, sem sombras, sem efeitos pesados).
	    O resultado fica no atributo "AutoQuality" do jogador (Baixo/Médio/Alto).
	  - Avisa o resto do jogo quando terminou (atributo "LoadingDone" = true).
	DEPENDE DE: nada (roda antes de tudo).

	INSTRUÇÕES PARA O ROBLOX ASSISTANT:
	  - Deve ficar em ReplicatedFirst (só lá ele roda cedo o bastante).
	  - Logo opcional: coloque o ID da imagem em ReplicatedStorage > Shared > Assets > Images.Logo.
]]

local Players = game:GetService("Players")
local ContentProvider = game:GetService("ContentProvider")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local GuiService = game:GetService("GuiService")

local player = Players.LocalPlayer
pcall(function()
	ReplicatedFirst:RemoveDefaultLoadingScreen()
end)

local ACCENT = Color3.fromRGB(232, 176, 74)
local TEXT = Color3.fromRGB(236, 232, 224)
local MUTED = Color3.fromRGB(130, 126, 120)
local FONT = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Medium)
local FONT_BOLD = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Bold)

local gui = Instance.new("ScreenGui")
gui.Name = "LoadingScreen"
gui.IgnoreGuiInset = true
gui.ResetOnSpawn = false
gui.DisplayOrder = 1000
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

local bg = Instance.new("Frame")
bg.Size = UDim2.fromScale(1, 1)
bg.BackgroundColor3 = Color3.fromRGB(6, 6, 8)
bg.BorderSizePixel = 0
bg.Parent = gui

local glow = Instance.new("Frame")
glow.AnchorPoint = Vector2.new(0.5, 0.5)
glow.Position = UDim2.fromScale(0.5, 0.42)
glow.Size = UDim2.fromScale(0.9, 0.9)
glow.BackgroundColor3 = ACCENT
glow.BackgroundTransparency = 0.94
glow.BorderSizePixel = 0
glow.Parent = bg
local gc = Instance.new("UICorner")
gc.CornerRadius = UDim.new(1, 0)
gc.Parent = glow
local gg = Instance.new("UIGradient")
gg.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(0.7, 1), NumberSequenceKeypoint.new(1, 1) })
gg.Parent = glow
local ga = Instance.new("UIAspectRatioConstraint")
ga.Parent = glow

local scale = Instance.new("UIScale")
scale.Parent = bg
local function rescale()
	local cam = workspace.CurrentCamera
	local vp = if cam then cam.ViewportSize else Vector2.new(1280, 720)
	scale.Scale = math.clamp(math.min(vp.X / 1280, vp.Y / 720), 0.55, 1.4)
end
rescale()

local center = Instance.new("Frame")
center.AnchorPoint = Vector2.new(0.5, 0.5)
center.Position = UDim2.fromScale(0.5, 0.5)
center.Size = UDim2.fromOffset(560, 260)
center.BackgroundTransparency = 1
center.Parent = bg

local small = Instance.new("TextLabel")
small.BackgroundTransparency = 1
small.Size = UDim2.new(1, 0, 0, 18)
small.Position = UDim2.fromOffset(0, 0)
small.FontFace = FONT
small.Text = "C O N D O M Í N I O   R E S I D E N C I A L"
small.TextColor3 = MUTED
small.TextSize = 13
small.Parent = center

local title = Instance.new("TextLabel")
title.BackgroundTransparency = 1
title.Size = UDim2.new(1, 0, 0, 70)
title.Position = UDim2.fromOffset(0, 26)
title.FontFace = FONT_BOLD
title.Text = "WALKER SENTINELY"
title.TextColor3 = TEXT
title.TextSize = 54
title.Parent = center

local line = Instance.new("Frame")
line.AnchorPoint = Vector2.new(0.5, 0)
line.Position = UDim2.new(0.5, 0, 0, 108)
line.Size = UDim2.fromOffset(46, 2)
line.BackgroundColor3 = ACCENT
line.BorderSizePixel = 0
line.Parent = center

local barBg = Instance.new("Frame")
barBg.AnchorPoint = Vector2.new(0.5, 0)
barBg.Position = UDim2.new(0.5, 0, 0, 170)
barBg.Size = UDim2.fromOffset(360, 3)
barBg.BackgroundColor3 = Color3.fromRGB(40, 40, 44)
barBg.BorderSizePixel = 0
barBg.Parent = center
local bar = Instance.new("Frame")
bar.Size = UDim2.fromScale(0, 1)
bar.BackgroundColor3 = ACCENT
bar.BorderSizePixel = 0
bar.Parent = barBg

local status = Instance.new("TextLabel")
status.BackgroundTransparency = 1
status.AnchorPoint = Vector2.new(0.5, 0)
status.Position = UDim2.new(0.5, 0, 0, 184)
status.Size = UDim2.fromOffset(360, 18)
status.FontFace = FONT
status.TextColor3 = MUTED
status.TextSize = 13
status.Text = "Iniciando..."
status.Parent = center

local tip = Instance.new("TextLabel")
tip.BackgroundTransparency = 1
tip.AnchorPoint = Vector2.new(0.5, 1)
tip.Position = UDim2.new(0.5, 0, 1, -32)
tip.Size = UDim2.fromOffset(700, 20)
tip.FontFace = FONT
tip.TextColor3 = MUTED
tip.TextSize = 14
tip.TextTransparency = 0.2
tip.Parent = bg

local TIPS = {
	"Use fones de ouvido. O jogo depende do som.",
	"O voice chat é obrigatório. Fale com o seu grupo.",
	"Se alguém te chamar de longe... confirme antes de ir.",
	"Quanto mais longe, pior o sinal do rádio. E mais fácil de mentir.",
	"Os corpos estão dentro dos apartamentos.",
	"Ele aprende seus apelidos. Inclusive os que vocês inventam.",
	"Aperte a tecla indicada na tela para soltar ou prender o mouse.",
}
tip.Text = TIPS[math.random(1, #TIPS)]

gui.Parent = player:WaitForChild("PlayerGui")

local function setProgress(p: number, text: string)
	status.Text = text
	TweenService:Create(bar, TweenInfo.new(0.35, Enum.EasingStyle.Quad), { Size = UDim2.fromScale(p, 1) }):Play()
end

-- luz "piscando" no título (desligada se o jogador pediu menos flashes - ainda não sabemos aqui, é bem sutil)
local running = true
task.spawn(function()
	while running do
		task.wait(math.random(15, 40) / 10)
		if not running then
			break
		end
		for _ = 1, math.random(1, 3) do
			title.TextTransparency = 0.35
			task.wait(0.05)
			title.TextTransparency = 0
			task.wait(0.07)
		end
	end
end)

-- ========== etapas ==========
setProgress(0.08, "Conectando ao condomínio...")
if not game:IsLoaded() then
	game.Loaded:Wait()
end

setProgress(0.25, "Detectando seu aparelho...")
local isTouch = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
local isConsole = GuiService:IsTenFootInterface()
local cam = workspace.CurrentCamera
local vp = if cam then cam.ViewportSize else Vector2.new(1280, 720)

-- mede o FPS por ~1,2 s
local frames, t0 = 0, os.clock()
local conn = RunService.RenderStepped:Connect(function()
	frames += 1
end)
task.wait(1.2)
conn:Disconnect()
local fps = frames / (os.clock() - t0)

local quality = "Alto"
local savedQuality = 10
pcall(function()
	savedQuality = UserSettings().GameSettings.SavedQualityLevel.Value
end)
if isTouch then
	quality = if fps < 40 or vp.X < 900 then "Baixo" else "Médio"
elseif fps < 35 then
	quality = "Baixo"
elseif fps < 55 or isConsole then
	quality = "Médio"
end
if savedQuality > 0 and savedQuality <= 3 then
	quality = "Baixo"
end
player:SetAttribute("AutoQuality", quality)
player:SetAttribute("DeviceType", if isTouch then "Celular" elseif isConsole then "Console" else "Computador")

setProgress(0.42, string.format("%s detectado - qualidade %s", if isTouch then "Celular" elseif isConsole then "Console" else "Computador", quality))
task.wait(0.4)

setProgress(0.55, "Carregando sons e imagens...")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local shared = ReplicatedStorage:WaitForChild("Shared", 30)
if shared then
	local ok, Assets = pcall(require, shared:WaitForChild("Assets"))
	if ok and Assets then
		local list = {}
		for _, kind in { "Sounds", "Images" } do
			for _, id in Assets[kind] do
				if id ~= 0 then
					if kind == "Sounds" then
						local s = Instance.new("Sound")
						s.SoundId = "rbxassetid://" .. id
						table.insert(list, s)
					else
						local d = Instance.new("Decal")
						d.Texture = "rbxassetid://" .. id
						table.insert(list, d)
					end
				end
			end
		end
		if #list > 0 then
			local done = 0
			pcall(function()
				ContentProvider:PreloadAsync(list, function()
					done += 1
					setProgress(0.55 + 0.2 * (done / #list), string.format("Carregando sons e imagens... %d/%d", done, #list))
				end)
			end)
		end
	end
end

setProgress(0.8, "Construindo o condomínio...")
local map = workspace:WaitForChild("Map", 60)
if map then
	local t = os.clock()
	while not map:GetAttribute("Built") and os.clock() - t < 30 do
		task.wait(0.2)
	end
end

setProgress(0.92, "Otimizando para o seu aparelho...")
task.wait(0.3)
setProgress(1, "Pronto.")
task.wait(0.5)

running = false
player:SetAttribute("LoadingDone", true)
local fade = TweenInfo.new(0.9, Enum.EasingStyle.Quad)
for _, d in gui:GetDescendants() do
	if d:IsA("TextLabel") then
		TweenService:Create(d, fade, { TextTransparency = 1 }):Play()
	elseif d:IsA("Frame") and d ~= bg and d ~= glow then
		TweenService:Create(d, fade, { BackgroundTransparency = 1 }):Play()
	end
end
TweenService:Create(glow, fade, { BackgroundTransparency = 1 }):Play()
TweenService:Create(bg, fade, { BackgroundTransparency = 1 }):Play()
task.wait(1)
gui:Destroy()
