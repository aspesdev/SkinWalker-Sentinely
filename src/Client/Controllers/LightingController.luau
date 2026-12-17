--[[
	==================== WALKER SENTINELY ====================
	ARQUIVO: LightingController (ModuleScript)
	LOCAL NO EXPLORER: StarterPlayer > StarterPlayerScripts > Client > Controllers > LightingController
	O QUE FAZ: Faz os POSTES e lâmpadas PISCAREM em tempos aleatórios (só no cliente =
	  leve para o servidor). Cada luz marcada com a tag "WS_Light" e atributo
	  FlickerLight = true tem seu próprio timer.
	  - Modo fotossensível ("Reduzir luzes piscando"): em vez de piscar, a luz só
	    diminui e volta devagar.
	  - Apagão (painel do dono): todas as luzes apagam.
	  - Celular simples (qualidade Baixa): luzes longe da câmera são desligadas e
	    nenhuma luz faz sombra.
	  - Lâmpadas perto do monstro piscam mais (dica sutil).
	INSTRUÇÕES PARA O ROBLOX ASSISTANT:
	  - Para uma luz nova piscar: coloque a tag "WS_Light" na peça (Tag Editor) e o
	    atributo booleano "FlickerLight" = true. A luz (PointLight/SpotLight) fica dentro dela.
]]

local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Assets = require(Shared.Assets)

local player = Players.LocalPlayer

local LightingController = {}
local Settings: any

type LightData = {
	Part: BasePart,
	Lights: { Light },
	Base: { [Light]: number },
	OnColor: Color3,
	OnMaterial: Enum.Material,
	Flicker: boolean,
	Next: number,
	Busy: boolean,
	Shadow: { [Light]: boolean },
}

local data: { [BasePart]: LightData } = {}
local rng = Random.new()

local function setOn(d: LightData, factor: number)
	for _, l in d.Lights do
		l.Brightness = d.Base[l] * factor
		l.Enabled = factor > 0.02
	end
	if factor < 0.15 then
		d.Part.Material = Enum.Material.SmoothPlastic
		d.Part.Color = d.OnColor:Lerp(Color3.fromRGB(30, 28, 26), 0.85)
	else
		d.Part.Material = d.OnMaterial
		d.Part.Color = d.OnColor
	end
end

local function register(part: Instance)
	if not part:IsA("BasePart") or data[part] then
		return
	end
	local lights = {}
	local base = {}
	local shadow = {}
	for _, l in part:GetChildren() do
		if l:IsA("Light") then
			table.insert(lights, l)
			base[l] = l.Brightness
			shadow[l] = l.Shadows
		end
	end
	data[part] = {
		Part = part,
		Lights = lights,
		Base = base,
		OnColor = part.Color,
		OnMaterial = part.Material,
		Flicker = part:GetAttribute("FlickerLight") == true,
		Next = os.clock() + rng:NextNumber(1, 10),
		Busy = false,
		Shadow = shadow,
	}
	-- buzz elétrico dos postes
	local buzz = Assets.Sound("LampBuzz")
	if buzz and part:GetAttribute("StreetLight") then
		local s = Instance.new("Sound")
		s.SoundId = buzz
		s.Looped = true
		s.Volume = 0.15
		s.RollOffMaxDistance = 25
		s:SetAttribute("Group", "Ambient")
		s.Parent = part
		s:Play()
	end
end

local function flicker(d: LightData)
	d.Busy = true
	task.spawn(function()
		local reduce = Settings and Settings.Get("ReduceFlashing")
		if reduce then
			-- versão suave (fotossensível)
			for i = 1, 10 do
				setOn(d, 1 - 0.04 * i)
				task.wait(0.05)
			end
			task.wait(rng:NextNumber(0.3, 1))
			for i = 1, 10 do
				setOn(d, 0.6 + 0.04 * i)
				task.wait(0.05)
			end
		else
			local snd = Assets.Sound("LampFlicker")
			if snd and rng:NextNumber() < 0.5 then
				local s = Instance.new("Sound")
				s.SoundId = snd
				s.Volume = 0.5
				s.RollOffMaxDistance = 40
				s:SetAttribute("Group", "Ambient")
				s:SetAttribute("Caption", "[lâmpada estalando]")
				s.Parent = d.Part
				s:Play()
				s.Ended:Once(function()
					s:Destroy()
				end)
			end
			local pattern = rng:NextInteger(1, 4)
			if pattern == 1 then
				-- gaguejo rápido
				for _ = 1, rng:NextInteger(3, 7) do
					setOn(d, 0)
					task.wait(rng:NextNumber(0.03, 0.09))
					setOn(d, rng:NextNumber(0.5, 1))
					task.wait(rng:NextNumber(0.04, 0.12))
				end
			elseif pattern == 2 then
				-- apaga por um tempo
				setOn(d, 0)
				task.wait(rng:NextNumber(0.8, 3.5))
				for _ = 1, 3 do
					setOn(d, 0.7)
					task.wait(0.05)
					setOn(d, 0)
					task.wait(0.08)
				end
			elseif pattern == 3 then
				-- fraca, morrendo
				for _ = 1, 8 do
					setOn(d, rng:NextNumber(0.2, 0.6))
					task.wait(rng:NextNumber(0.05, 0.15))
				end
			else
				setOn(d, 0)
				task.wait(0.06)
			end
			setOn(d, 1)
		end
		d.Busy = false
	end)
end

local lodAccum = 0
local function step(dt: number)
	local now = os.clock()
	local blackout = workspace:GetAttribute("Blackout") == true
	local flickerOn = workspace:GetAttribute("FlickerEnabled") ~= false
	local mult = workspace:GetAttribute("FlickerMultiplier") or 1
	local quality = Settings and Settings.Quality() or "Médio"
	local cam = workspace.CurrentCamera
	local camPos = if cam then cam.CFrame.Position else Vector3.zero

	-- posição do monstro (luzes perto dele falham mais)
	local monsterPos: Vector3? = nil
	local mf = workspace:FindFirstChild("Monster")
	local m = mf and mf:FindFirstChildWhichIsA("Model")
	if m and m.PrimaryPart then
		monsterPos = m.PrimaryPart.Position
	end

	lodAccum += dt
	local doLod = lodAccum > 0.5
	if doLod then
		lodAccum = 0
	end

	for part, d in data do
		if not part.Parent then
			data[part] = nil
			continue
		end
		if blackout then
			if not d.Busy then
				setOn(d, 0)
			end
			continue
		end
		if doLod then
			local dist = (part.Position - camPos).Magnitude
			local maxDist = if quality == "Baixo" then 90 elseif quality == "Médio" then 160 else 400
			local visible = dist < maxDist
			for _, l in d.Lights do
				if not d.Busy then
					l.Enabled = visible
				end
				l.Shadows = d.Shadow[l] and quality == "Alto"
			end
		end
		if flickerOn and Config.World.FlickerEnabled and d.Flicker and not d.Busy and now >= d.Next then
			local near = monsterPos and (monsterPos - part.Position).Magnitude < 35
			local wait = rng:NextNumber(Config.World.FlickerMinWait, Config.World.FlickerMaxWait) / math.max(mult, 0.1)
			if near then
				wait *= 0.25
			end
			d.Next = now + wait
			flicker(d)
		end
	end
end

function LightingController.Init(settings)
	Settings = settings
	for _, p in CollectionService:GetTagged("WS_Light") do
		register(p)
	end
	CollectionService:GetInstanceAddedSignal("WS_Light"):Connect(register)
	RunService.Heartbeat:Connect(step)
	workspace:GetAttributeChangedSignal("Blackout"):Connect(function()
		if workspace:GetAttribute("Blackout") ~= true then
			for _, d in data do
				setOn(d, 1)
			end
		end
	end)
end

return LightingController
