--[[
	==================== WALKER SENTINELY ====================
	ARQUIVO: CaptionController (ModuleScript)
	LOCAL NO EXPLORER: StarterPlayer > StarterPlayerScripts > Client > Controllers > CaptionController
	O QUE FAZ (acessibilidade para surdos / quem joga sem fone):
	  - LEGENDAS DE SONS: todo Sound com o atributo "Caption" (ex.: "[porta batendo]")
	    vira texto na parte de baixo da tela quando toca perto de você.
	  - LEGENDAS DE VOZ: o que os jogadores falam (transcrito pelo Roblox) aparece como
	    "Nome: texto". O monstro também aparece assim (com o nome de quem ele imita).
	  - INDICADOR VISUAL DE SOM: setas em volta da mira mostram a DIREÇÃO do som.
	  Tamanho, fundo e liga/desliga ficam nas Configurações.
	INSTRUÇÕES PARA O ROBLOX ASSISTANT:
	  - Para legendar um som novo, coloque no Sound o atributo de texto "Caption".
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared.Remotes)

local player = Players.LocalPlayer

local CaptionController = {}
local Settings: any
local Theme: any
local root: Frame
local list: Frame
local radar: Frame

local SIZES = { ["Pequeno"] = 14, ["Médio"] = 18, ["Grande"] = 22, ["Enorme"] = 28 }

local function sizeNow(): number
	return SIZES[Settings.Get("SubtitleSize")] or 18
end

local function radarArrow(pos: Vector3)
	if not Settings.Get("SoundRadar") then
		return
	end
	local cam = workspace.CurrentCamera
	if not cam then
		return
	end
	local rel = cam.CFrame:PointToObjectSpace(pos)
	local angle = math.atan2(rel.X, -rel.Z)
	local arrow = Instance.new("TextLabel")
	arrow.BackgroundTransparency = 1
	arrow.AnchorPoint = Vector2.new(0.5, 0.5)
	arrow.Size = UDim2.fromOffset(28, 28)
	arrow.Position = UDim2.new(0.5, math.sin(angle) * 90, 0.5, -math.cos(angle) * 90)
	arrow.Rotation = math.deg(angle)
	arrow.Text = "▲"
	arrow.TextSize = 22
	arrow.TextColor3 = Theme.Colors.Accent
	arrow.Parent = radar
	TweenService:Create(arrow, TweenInfo.new(1.6), { TextTransparency = 1 }):Play()
	task.delay(1.7, function()
		arrow:Destroy()
	end)
end

function CaptionController.Show(text: string, speaker: string?, pos: Vector3?)
	if not Settings.Get("Subtitles") then
		if pos then
			radarArrow(pos)
		end
		return
	end
	local bgT = 1 - Settings.Get("SubtitleBackground") / 100
	local line = Instance.new("Frame")
	line.BackgroundColor3 = Color3.new(0, 0, 0)
	line.BackgroundTransparency = bgT
	line.AutomaticSize = Enum.AutomaticSize.XY
	line.Size = UDim2.fromOffset(0, 0)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 4)
	c.Parent = line
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 10)
	pad.PaddingRight = UDim.new(0, 10)
	pad.PaddingTop = UDim.new(0, 4)
	pad.PaddingBottom = UDim.new(0, 4)
	pad.Parent = line
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.AutomaticSize = Enum.AutomaticSize.XY
	t.Size = UDim2.fromOffset(0, 0)
	t.RichText = true
	t.FontFace = Theme.Font(Enum.FontWeight.Medium)
	t.TextSize = sizeNow()
	t.TextColor3 = Color3.fromRGB(240, 238, 232)
	t.TextWrapped = false
	local safe = string.gsub(text, "[<>&]", { ["<"] = "&lt;", [">"] = "&gt;", ["&"] = "&amp;" })
	if speaker then
		local sp = string.gsub(speaker, "[<>&]", "")
		t.Text = string.format('<font color="#E8B04A"><b>%s:</b></font> %s', sp, safe)
	else
		t.Text = '<i>' .. safe .. '</i>'
	end
	t.Parent = line
	line.Parent = list
	if pos then
		radarArrow(pos)
	end
	while #list:GetChildren() > 6 do
		for _, ch in list:GetChildren() do
			if ch:IsA("Frame") then
				ch:Destroy()
				break
			end
		end
	end
	task.delay(math.clamp(#text * 0.07, 2.5, 7), function()
		if line.Parent then
			TweenService:Create(line, TweenInfo.new(0.4), { BackgroundTransparency = 1 }):Play()
			TweenService:Create(t, TweenInfo.new(0.4), { TextTransparency = 1 }):Play()
			task.wait(0.45)
			line:Destroy()
		end
	end)
end

local watched: { [Sound]: boolean } = {}
local function watch(s: Instance)
	if not s:IsA("Sound") or watched[s] then
		return
	end
	watched[s] = true
	local function played()
		local caption = s:GetAttribute("Caption")
		if not caption then
			return
		end
		local part = s.Parent
		local pos = if part and part:IsA("BasePart") then part.Position else nil
		local cam = workspace.CurrentCamera
		if pos and cam and (pos - cam.CFrame.Position).Magnitude > s.RollOffMaxDistance then
			return
		end
		CaptionController.Show(caption, nil, pos)
	end
	s.Played:Connect(played)
	if s.IsPlaying then
		task.defer(played)
	end
	s.Destroying:Connect(function()
		watched[s] = nil
	end)
end

function CaptionController.Init(settings, theme, gui: ScreenGui)
	Settings = settings
	Theme = theme
	root = Instance.new("Frame")
	root.Name = "Captions"
	root.BackgroundTransparency = 1
	root.Size = UDim2.fromScale(1, 1)
	root.ZIndex = 30
	root.Parent = gui

	list = Instance.new("Frame")
	list.BackgroundTransparency = 1
	list.AnchorPoint = Vector2.new(0.5, 1)
	list.Position = UDim2.new(0.5, 0, 1, -120)
	list.Size = UDim2.new(0.7, 0, 0, 200)
	list.Parent = root
	local layout = Instance.new("UIListLayout")
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.VerticalAlignment = Enum.VerticalAlignment.Bottom
	layout.Padding = UDim.new(0, 4)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = list

	radar = Instance.new("Frame")
	radar.BackgroundTransparency = 1
	radar.Size = UDim2.fromScale(1, 1)
	radar.Parent = root

	for _, d in workspace:GetDescendants() do
		watch(d)
	end
	workspace.DescendantAdded:Connect(watch)

	CaptionController.Bind()
end

function CaptionController.Bind()
	Remotes.Event("Caption").OnClientEvent:Connect(function(data)
		if type(data) ~= "table" then
			return
		end
		if data.Kind == "voice" then
			if not Settings.Get("VoiceCaptions") then
				if typeof(data.Position) == "Vector3" then
					radarArrow(data.Position)
				end
				return
			end
			CaptionController.Show(tostring(data.Text), tostring(data.Speaker), if typeof(data.Position) == "Vector3" then data.Position else nil)
		else
			CaptionController.Show(tostring(data.Text), nil, if typeof(data.Position) == "Vector3" then data.Position else nil)
		end
	end)
end

return CaptionController
