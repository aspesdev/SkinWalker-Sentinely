--[[
	==================== WALKER SENTINELY ====================
	ARQUIVO: CameraController (ModuleScript)
	LOCAL NO EXPLORER: StarterPlayer > StarterPlayerScripts > Client > Controllers > CameraController
	O QUE FAZ:
	  - MENU: câmera cinematográfica passeando devagar pelo condomínio (o mapa de verdade
	    fica atrás do menu, com os postes piscando).
	  - JOGO: primeira pessoa obrigatória. Tecla (padrão Alt esquerdo) SOLTA/PRENDE o mouse;
	    o aviso fica sempre na tela. Balanço de cabeça (pode desligar), FOV configurável,
	    tremida de câmera (desliga com "Reduzir movimento").
	  - ESPECTADOR: depois de morrer, vê pelos OLHOS de quem ainda está vivo
	    (primeira pessoa). TERCEIRA PESSOA É PROIBIDA em todo o jogo.
	INSTRUÇÕES PARA O ROBLOX ASSISTANT:
	  - Em StarterPlayer, CameraMode já fica LockFirstPerson pelo projeto. Não mude.
	  - Para trocar a tecla padrão do mouse, altere Config.Keys.ToggleMouse e
	    SettingsSchema (KeyToggleMouse). O jogador também pode trocar nas Configurações.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ContextActionService = game:GetService("ContextActionService")
local TweenService = game:GetService("TweenService")

local player = Players.LocalPlayer

local CameraController = {}
CameraController.Mode = "None" -- Menu | Play | Spectate
CameraController.SpectatingPlayer = nil :: Player?
CameraController.MouseFree = false
CameraController.Changed = Instance.new("BindableEvent")

local Settings: any
local shakeAmount = 0
local menuToken = 0
local spectateIndex = 1

-- ===================== MENU =====================

local function menuLoop(token: number)
	local cam = workspace.CurrentCamera
	local map = workspace:WaitForChild("Map")
	local shotsFolder = map:WaitForChild("MenuCameras", 30)
	local shots = {}
	if shotsFolder then
		for _, v in shotsFolder:GetChildren() do
			if v:IsA("CFrameValue") then
				table.insert(shots, { From = v.Value, To = v:GetAttribute("To") or v.Value })
			end
		end
	end
	if #shots == 0 then
		shots = { { From = CFrame.lookAt(Vector3.new(0, 20, 120), Vector3.new(0, 10, 0)), To = CFrame.lookAt(Vector3.new(10, 22, 110), Vector3.new(0, 10, 0)) } }
	end
	table.sort(shots, function(a, b)
		return a.From.X < b.From.X
	end)
	local i = 1
	while CameraController.Mode == "Menu" and menuToken == token do
		local shot = shots[i]
		cam.CameraType = Enum.CameraType.Scriptable
		cam.FieldOfView = 60
		cam.CFrame = shot.From
		local t = TweenService:Create(cam, TweenInfo.new(22, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut), { CFrame = shot.To })
		t:Play()
		local start = os.clock()
		while os.clock() - start < 21.5 and CameraController.Mode == "Menu" and menuToken == token do
			task.wait(0.2)
		end
		t:Cancel()
		i = (i % #shots) + 1
	end
end

local hiddenChar: Model? = nil
local function hideCharacter(char: Model?)
	if hiddenChar == char then
		return
	end
	if hiddenChar then
		for _, d in hiddenChar:GetDescendants() do
			if d:IsA("BasePart") or d:IsA("Decal") then
				d.LocalTransparencyModifier = 0
			end
		end
	end
	hiddenChar = char
end

function CameraController.SetMenu()
	CameraController.Mode = "Menu"
	menuToken += 1
	CameraController.SetMouseFree(true)
	task.spawn(menuLoop, menuToken)
	CameraController.Changed:Fire()
end

-- ===================== JOGO =====================

function CameraController.SetMouseFree(free: boolean)
	CameraController.MouseFree = free
	UserInputService.MouseIconEnabled = free or CameraController.Mode ~= "Play"
	CameraController.Changed:Fire()
end

function CameraController.ToggleMouse()
	if CameraController.Mode ~= "Play" then
		return
	end
	CameraController.SetMouseFree(not CameraController.MouseFree)
end

function CameraController.SetPlay()
	hideCharacter(nil)
	CameraController.Mode = "Play"
	menuToken += 1
	local cam = workspace.CurrentCamera
	cam.CameraType = Enum.CameraType.Custom
	player.CameraMode = Enum.CameraMode.LockFirstPerson
	player.CameraMinZoomDistance = 0.5
	player.CameraMaxZoomDistance = 0.5
	local char = player.Character
	if char then
		cam.CameraSubject = char:FindFirstChildOfClass("Humanoid")
	end
	cam.FieldOfView = Settings and Settings.Get("FOV") or 75
	CameraController.SetMouseFree(false)
	CameraController.Changed:Fire()
end

-- ===================== ESPECTADOR =====================

local function aliveOthers(): { Player }
	local list = {}
	for _, p in Players:GetPlayers() do
		if p ~= player and p:GetAttribute("InMatch") and p.Character then
			local h = p.Character:FindFirstChildOfClass("Humanoid")
			if h and h.Health > 0 then
				table.insert(list, p)
			end
		end
	end
	return list
end

function CameraController.SpectateTarget(): Player?
	local list = aliveOthers()
	if #list == 0 then
		return nil
	end
	spectateIndex = ((spectateIndex - 1) % #list) + 1
	return list[spectateIndex]
end

function CameraController.SpectateNext(dir: number)
	spectateIndex += dir
	CameraController.UpdateSpectate()
end

function CameraController.UpdateSpectate()
	CameraController.SpectatingPlayer = CameraController.SpectateTarget()
	CameraController.Changed:Fire()
end

function CameraController.SetSpectate()
	CameraController.Mode = "Spectate"
	menuToken += 1
	-- primeira pessoa SEMPRE: a câmera fica na cabeça de quem está vivo
	player.CameraMode = Enum.CameraMode.LockFirstPerson
	player.CameraMinZoomDistance = 0.5
	player.CameraMaxZoomDistance = 0.5
	workspace.CurrentCamera.CameraType = Enum.CameraType.Scriptable
	CameraController.SetMouseFree(true)
	CameraController.UpdateSpectate()
end

local function spectateStep()
	local target = CameraController.SpectatingPlayer
	local char = target and target.Character
	local head = char and char:FindFirstChild("Head") :: BasePart?
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not head or not hum or hum.Health <= 0 then
		CameraController.UpdateSpectate()
		return
	end
	hideCharacter(char)
	-- esconde o corpo de quem você está assistindo (visão de dentro da cabeça)
	for _, d in (char :: Model):GetDescendants() do
		if (d:IsA("BasePart") or d:IsA("Decal")) and not d:FindFirstAncestorOfClass("Tool") then
			d.LocalTransparencyModifier = 1
		end
	end
	local cam = workspace.CurrentCamera
	cam.CameraType = Enum.CameraType.Scriptable
	cam.CFrame = head.CFrame * CFrame.new(0, 0.25, -0.4)
	cam.FieldOfView = Settings and Settings.Get("FOV") or 75
end

-- ===================== efeitos =====================

function CameraController.Shake(amount: number, duration: number)
	if Settings and Settings.Get("ReduceMotion") then
		return
	end
	shakeAmount = math.max(shakeAmount, amount)
	task.delay(duration, function()
		shakeAmount = 0
	end)
end

local bobTime = 0
local function renderStep(dt: number)
	if CameraController.Mode == "Play" then
		-- mouse livre: sobrepõe o LockCenter da primeira pessoa
		if CameraController.MouseFree then
			UserInputService.MouseBehavior = Enum.MouseBehavior.Default
			UserInputService.MouseIconEnabled = true
		else
			UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
		end
		local char = player.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if hum then
			local offset = Vector3.zero
			local bobOn = Settings and Settings.Get("HeadBob") and not Settings.Get("ReduceMotion")
			local speed = hum.MoveDirection.Magnitude * hum.WalkSpeed
			if bobOn and speed > 1 then
				bobTime += dt * (speed / 2.2)
				offset = Vector3.new(math.cos(bobTime) * 0.08, math.abs(math.sin(bobTime)) * 0.12, 0)
			end
			if shakeAmount > 0 then
				offset += Vector3.new(math.random() - 0.5, math.random() - 0.5, 0) * shakeAmount
			end
			hum.CameraOffset = hum.CameraOffset:Lerp(offset, math.min(dt * 12, 1))
		end
	elseif CameraController.Mode == "Spectate" then
		spectateStep()
	elseif CameraController.Mode == "Menu" then
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
		UserInputService.MouseIconEnabled = true
	end
	-- trava de segurança: o jogador nunca fica em terceira pessoa
	if CameraController.Mode == "Play" and player.CameraMode ~= Enum.CameraMode.LockFirstPerson then
		player.CameraMode = Enum.CameraMode.LockFirstPerson
		player.CameraMaxZoomDistance = 0.5
	end
end

function CameraController.Init(settings)
	Settings = settings
	RunService:BindToRenderStep("WS_Camera", Enum.RenderPriority.Camera.Value + 1, renderStep)

	ContextActionService:BindActionAtPriority("WS_ToggleMouse", function(_, state)
		if state == Enum.UserInputState.Begin then
			CameraController.ToggleMouse()
		end
		return Enum.ContextActionResult.Pass
	end, false, 3000, settings.Key("KeyToggleMouse"))

	settings.OnChanged(function(id, value)
		if id == "KeyToggleMouse" then
			ContextActionService:UnbindAction("WS_ToggleMouse")
			ContextActionService:BindActionAtPriority("WS_ToggleMouse", function(_, state)
				if state == Enum.UserInputState.Begin then
					CameraController.ToggleMouse()
				end
				return Enum.ContextActionResult.Pass
			end, false, 3000, settings.Key("KeyToggleMouse"))
			CameraController.Changed:Fire()
		elseif id == "FOV" and CameraController.Mode == "Play" then
			workspace.CurrentCamera.FieldOfView = value
		end
	end)

	player.CharacterAdded:Connect(function(char)
		if CameraController.Mode == "Play" then
			task.wait()
			workspace.CurrentCamera.CameraSubject = char:WaitForChild("Humanoid")
		end
	end)
end

return CameraController
