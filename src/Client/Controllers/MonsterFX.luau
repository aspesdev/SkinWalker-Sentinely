--[[
	==================== WALKER SENTINELY ====================
	ARQUIVO: MonsterFX (ModuleScript)
	LOCAL NO EXPLORER: StarterPlayer > StarterPlayerScripts > Client > Controllers > MonsterFX
	O QUE FAZ: Efeitos visuais/sonoros do monstro, só no seu cliente:
	  - TRANSFORMAÇÃO: tela tremendo, cor puxando para o vermelho, distorção, partículas
	    de sangue/poeira, batimento cardíaco (se você estiver perto).
	  - PERSEGUIÇÃO: música de perseguição, vinheta vermelha pulsando.
	  - SUSTO (jumpscare) ao morrer, com 3 níveis nas Configurações:
	    Completo (câmera na cara do monstro + grito + tremida), Reduzido (sem tremida
	    nem flash, volume menor), Desligado (só escurece com "Você foi pego").
	  - CHAT FALSO: mensagens de texto do monstro aparecem iguais às de um jogador
	    (balão em cima dele + chat), com o nome de quem ele imita.
	INSTRUÇÕES PARA O ROBLOX ASSISTANT:
	  - Imagem do jumpscare: ReplicatedStorage > Shared > Assets > Images.MonsterFace.
	  - Música: Assets.Sounds.ChaseMusic. Grito: Assets.Sounds.Jumpscare.
]]

local Players = game:GetService("Players")
local Lighting = game:GetService("Lighting")
local TweenService = game:GetService("TweenService")
local TextChatService = game:GetService("TextChatService")
local SoundService = game:GetService("SoundService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared.Remotes)
local Assets = require(Shared.Assets)

local player = Players.LocalPlayer

local MonsterFX = {}
local Settings: any
local Camera: any
local gui: ScreenGui

local cc: ColorCorrectionEffect
local blur: BlurEffect
local chaseSound: Sound?
local vignette: Frame

local function localSound(name: string, volume: number, group: string): Sound?
	local id = Assets.Sound(name)
	if not id then
		return nil
	end
	local s = Instance.new("Sound")
	s.SoundId = id
	s.Volume = volume
	s.SoundGroup = SoundService:FindFirstChild(group) :: SoundGroup?
	s.Parent = SoundService
	return s
end

local function myRoot(): BasePart?
	local c = player.Character
	return c and c:FindFirstChild("HumanoidRootPart") :: BasePart?
end

-- ===================== transformação =====================

local function onTransform(model: Model, duration: number)
	if not model or not model.PrimaryPart then
		return
	end
	local r = myRoot()
	local dist = if r then (r.Position - model.PrimaryPart.Position).Magnitude else 999
	if dist > 110 then
		return
	end
	local intensity = math.clamp(1 - dist / 110, 0.2, 1)
	local reduce = Settings.Get("ReduceFlashing")

	-- partículas saindo do corpo
	local att = Instance.new("Attachment")
	att.Parent = model.PrimaryPart
	local pe = Instance.new("ParticleEmitter")
	pe.Color = ColorSequence.new(Color3.fromRGB(80, 6, 8), Color3.fromRGB(30, 26, 24))
	pe.Size = NumberSequence.new(0.25, 0.05)
	pe.Lifetime = NumberRange.new(0.6, 1.2)
	pe.Speed = NumberRange.new(4, 9)
	pe.SpreadAngle = Vector2.new(180, 180)
	pe.Rate = if Settings.Quality() == "Baixo" then 15 else 45
	pe.Acceleration = Vector3.new(0, -30, 0)
	pe.Parent = att
	task.delay(duration + 0.3, function()
		pe.Enabled = false
		task.wait(1.5)
		att:Destroy()
	end)

	Camera.Shake(0.25 * intensity, duration)
	TweenService:Create(cc, TweenInfo.new(duration * 0.8), {
		TintColor = Color3.fromRGB(255, 200, 196),
		Saturation = -0.5,
		Contrast = if reduce then 0.05 else 0.25,
	}):Play()
	if not reduce then
		TweenService:Create(blur, TweenInfo.new(duration * 0.5), { Size = 6 * intensity }):Play()
	end
	local beat = localSound("Heartbeat", 0.8, "SFX")
	if beat then
		beat.Looped = true
		beat:Play()
	end
	task.delay(duration, function()
		TweenService:Create(cc, TweenInfo.new(1.2), { TintColor = Color3.new(1, 1, 1), Saturation = 0, Contrast = 0 }):Play()
		TweenService:Create(blur, TweenInfo.new(1), { Size = 0 }):Play()
		if beat then
			beat:Destroy()
		end
		Camera.Shake(0.5 * intensity, 0.6)
	end)
end

-- ===================== perseguição =====================

local pulseToken = 0
local function setChase(on: boolean)
	if on then
		if not chaseSound then
			chaseSound = localSound("ChaseMusic", 0.7, "Music")
			if chaseSound then
				chaseSound.Looped = true
				chaseSound:Play()
			end
		end
		pulseToken += 1
		local token = pulseToken
		task.spawn(function()
			while pulseToken == token do
				local reduce = Settings.Get("ReduceFlashing")
				TweenService:Create(vignette, TweenInfo.new(0.5), { BackgroundTransparency = if reduce then 0.55 else 0.25 }):Play()
				task.wait(0.55)
				TweenService:Create(vignette, TweenInfo.new(0.5), { BackgroundTransparency = 0.75 }):Play()
				task.wait(0.55)
			end
		end)
	else
		pulseToken += 1
		TweenService:Create(vignette, TweenInfo.new(1), { BackgroundTransparency = 1 }):Play()
		if chaseSound then
			local s = chaseSound
			chaseSound = nil
			TweenService:Create(s, TweenInfo.new(2), { Volume = 0 }):Play()
			task.delay(2.1, function()
				s:Destroy()
			end)
		end
	end
end

-- ===================== jumpscare =====================

local function onJumpscare(model: Model?)
	local mode = Settings.Get("Jumpscare")
	local cam = workspace.CurrentCamera
	local overlay = Instance.new("Frame")
	overlay.Size = UDim2.fromScale(1, 1)
	overlay.BackgroundColor3 = Color3.new(0, 0, 0)
	overlay.BackgroundTransparency = 1
	overlay.ZIndex = 200
	overlay.Parent = gui
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Text = ""
	label.TextColor3 = Color3.fromRGB(200, 50, 50)
	label.TextSize = 34
	label.FontFace = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Bold)
	label.TextTransparency = 1
	label.ZIndex = 201
	label.Parent = overlay

	if mode == "Desligado" then
		label.Text = "Você foi pego."
		TweenService:Create(overlay, TweenInfo.new(0.8), { BackgroundTransparency = 0 }):Play()
		TweenService:Create(label, TweenInfo.new(0.8), { TextTransparency = 0 }):Play()
	else
		local full = mode == "Completo"
		local head = model and model:FindFirstChild("Head") :: BasePart?
		if head and cam then
			cam.CameraType = Enum.CameraType.Scriptable
			cam.CFrame = CFrame.lookAt(head.Position + head.CFrame.LookVector * 2.2 + Vector3.new(0, 0.2, 0), head.Position)
			cam.FieldOfView = if full then 50 else 65
		end
		local face = Assets.Image("MonsterFace")
		if face and full then
			local img = Instance.new("ImageLabel")
			img.BackgroundTransparency = 1
			img.Image = face
			img.Size = UDim2.fromScale(1, 1)
			img.ScaleType = Enum.ScaleType.Crop
			img.ZIndex = 202
			img.Parent = overlay
			task.delay(0.6, function()
				img:Destroy()
			end)
		end
		local s = localSound("Jumpscare", if full then 1 else 0.45, "Monster")
		if s then
			s:Play()
		end
		if full then
			Camera.Shake(0.6, 0.9)
		end
		task.wait(if full then 0.9 else 0.6)
		TweenService:Create(overlay, TweenInfo.new(0.5), { BackgroundTransparency = 0 }):Play()
	end
	task.delay(2.5, function()
		TweenService:Create(overlay, TweenInfo.new(1), { BackgroundTransparency = 1 }):Play()
		TweenService:Create(label, TweenInfo.new(1), { TextTransparency = 1 }):Play()
		task.wait(1.1)
		overlay:Destroy()
	end)
end

-- ===================== chat falso =====================

local function onMimicChat(data: any)
	if type(data) ~= "table" or type(data.Text) ~= "string" then
		return
	end
	local head = data.Head
	if typeof(head) == "Instance" and head:IsA("BasePart") then
		pcall(function()
			TextChatService:DisplayBubble(head, data.Text)
		end)
	end
	-- mensagem no chat igual à de um jogador
	pcall(function()
		local channels = TextChatService:FindFirstChild("TextChannels")
		local general = channels and channels:FindFirstChild("RBXGeneral") :: TextChannel?
		if general then
			general:DisplaySystemMessage(data.Text, "WS_Mimic|" .. tostring(data.Speaker))
		end
	end)
end

local function setupChatStyle()
	-- deixa as mensagens do monstro com a mesma cara das mensagens de jogador
	TextChatService.OnIncomingMessage = function(message: TextChatMessage)
		local props = Instance.new("TextChatMessageProperties")
		local meta = message.Metadata
		if type(meta) == "string" and string.sub(meta, 1, 9) == "WS_Mimic|" then
			local name = string.sub(meta, 10)
			-- mesma cor que o Roblox usaria para esse nome
			local p = nil
			for _, pl in Players:GetPlayers() do
				if pl.DisplayName == name then
					p = pl
				end
			end
			local color = "#FFFFFF"
			if p and p.Team then
				color = "#" .. p.TeamColor.Color:ToHex()
			end
			props.PrefixText = string.format('<font color="%s">%s:</font>', color, name)
			props.Text = message.Text
		end
		return props
	end
end

function MonsterFX.Init(settings, camera, screenGui: ScreenGui)
	Settings = settings
	Camera = camera
	gui = screenGui

	cc = Instance.new("ColorCorrectionEffect")
	cc.Name = "MonsterFX"
	cc.Parent = Lighting
	blur = Instance.new("BlurEffect")
	blur.Size = 0
	blur.Parent = Lighting

	vignette = Instance.new("Frame")
	vignette.Name = "ChaseVignette"
	vignette.BorderSizePixel = 0
	vignette.Size = UDim2.fromScale(1, 1)
	vignette.BackgroundColor3 = Color3.fromRGB(120, 0, 0)
	vignette.BackgroundTransparency = 1
	vignette.ZIndex = 5
	vignette.Parent = gui
	local grad = Instance.new("UIGradient")
	grad.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.25, 0.85),
		NumberSequenceKeypoint.new(0.75, 0.85),
		NumberSequenceKeypoint.new(1, 0),
	})
	grad.Parent = vignette

	Remotes.Event("Transform").OnClientEvent:Connect(onTransform)
	Remotes.Event("Jumpscare").OnClientEvent:Connect(onJumpscare)
	Remotes.Event("MimicChat").OnClientEvent:Connect(onMimicChat)
	workspace:GetAttributeChangedSignal("Chase"):Connect(function()
		setChase(workspace:GetAttribute("Chase") == true and player:GetAttribute("InMatch") == true)
	end)
	pcall(setupChatStyle)
end

return MonsterFX
