--[[
	==================== WALKER SENTINELY ====================
	ARQUIVO: DoorService (ModuleScript)
	LOCAL NO EXPLORER: ServerScriptService > Server > Services > DoorService
	O QUE FAZ: Cria e controla todas as portas que dá para abrir e fechar (apartamentos,
	  quartos, entradas dos blocos, portaria). Cada porta tem um ProximityPrompt
	  "Abrir/Fechar" e gira na dobradiça com Tween. O monstro também abre portas.
	DEPENDE DE: nada além dos serviços do Roblox.
	USADO POR: MapBuilder (criação), MonsterService (abrir porta no caminho), AdminService.

	INSTRUÇÕES PARA O ROBLOX ASSISTANT:
	  - Não mova este script. Ele é um ModuleScript chamado por outros scripts.
	  - Opcional: se o usuário quiser portas realistas, procure na Toolbox um modelo de
	    porta de madeira ("wooden door") e uma "metal door", coloque em
	    ServerStorage > Assets com os nomes "DoorWood" e "DoorMetal". O script usa a peça
	    maior do modelo como folha da porta (precisa ter cerca de 4 x 7.5 studs).
	  - Áudios das portas ficam em ReplicatedStorage > Shared > Assets (DoorOpen, DoorClose).
]]

local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Assets = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Assets"))

local DoorService = {}

local doorsFolder: Instance = workspace
local allDoors: { Model } = {}
local busy: { [Model]: boolean } = {}
local appliers: { [Model]: (boolean, Player?) -> () } = {}

local TWEEN = TweenInfo.new(0.55, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

function DoorService.SetFolder(f: Instance)
	doorsFolder = f
end

local function playSound(part: BasePart, name: string, caption: string)
	local id = Assets.Sound(name)
	if not id then
		return
	end
	local s = Instance.new("Sound")
	s.SoundId = id
	s.RollOffMaxDistance = 60
	s.Volume = 0.8
	s:SetAttribute("Caption", caption)
	s:SetAttribute("Group", "SFX")
	s.Parent = part
	s:Play()
	s.Ended:Once(function()
		s:Destroy()
	end)
end

--[[
	cf: CFrame da BASE da abertura (centro, no chão). O eixo X local é a largura da porta.
	opts.Swing: 1 ou -1 (lado para onde abre)
]]
function DoorService.Create(_parent: Instance, cf: CFrame, width: number, height: number, opts: { [string]: any }): Model
	local model = Instance.new("Model")
	model.Name = "Door"
	model:SetAttribute("DoorName", opts.Name or "Porta")
	model:SetAttribute("Open", false)
	model:SetAttribute("Locked", false)
	if opts.Number then
		model:SetAttribute("Number", opts.Number)
	end

	local panel: BasePart
	local custom = ServerStorage:FindFirstChild("Assets") and ServerStorage.Assets:FindFirstChild(if opts.Material == Enum.Material.Metal then "DoorMetal" else "DoorWood")
	if custom and custom:IsA("Model") then
		local clone = custom:Clone()
		local biggest: BasePart? = nil
		for _, d in clone:GetDescendants() do
			if d:IsA("BasePart") and (not biggest or d.Size.Magnitude > biggest.Size.Magnitude) then
				biggest = d
			end
		end
		if biggest then
			biggest.Parent = model
			biggest.Size = Vector3.new(width - 0.15, height - 0.1, math.min(biggest.Size.Z, 0.5))
			panel = biggest
		end
		clone:Destroy()
	end
	if not panel then
		panel = Instance.new("Part")
		panel.Color = opts.Color or Color3.fromRGB(110, 78, 54)
		panel.Material = opts.Material or Enum.Material.Wood
		panel.Size = Vector3.new(width - 0.15, height - 0.1, 0.35)
		panel.Parent = model
	end
	panel.Name = "Panel"
	panel.Anchored = true
	panel.CFrame = cf * CFrame.new(0, height / 2, 0)

	-- maçaneta
	local knob = Instance.new("Part")
	knob.Name = "Knob"
	knob.Anchored = true
	knob.CanCollide = false
	knob.Size = Vector3.new(0.3, 0.3, 0.7)
	knob.Color = Color3.fromRGB(170, 160, 120)
	knob.Material = Enum.Material.Metal
	knob.CFrame = panel.CFrame * CFrame.new(width / 2 - 0.6, -0.4, 0)
	knob.Parent = model

	-- O pathfinding ignora a porta (o monstro abre ao chegar perto)
	local mod = Instance.new("PathfindingModifier")
	mod.PassThrough = true
	mod.Parent = panel

	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Abrir"
	prompt.ObjectText = opts.Name or "Porta"
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.MaxActivationDistance = 7
	prompt.RequiresLineOfSight = false
	prompt.HoldDuration = 0
	prompt.Style = Enum.ProximityPromptStyle.Custom
	prompt:SetAttribute("WS_Prompt", true)
	prompt.Parent = panel

	model:SetAttribute("Swing", opts.Swing or 1)
	model:SetAttribute("Width", width)
	model.PrimaryPart = panel

	local closed = panel.CFrame
	local hinge = closed * CFrame.new(-width / 2, 0, 0)
	local swing = (opts.Swing or 1)
	local openCF = hinge * CFrame.Angles(0, math.rad(95) * swing, 0) * CFrame.new(width / 2, 0, 0)

	local knobOffset = closed:ToObjectSpace(knob.CFrame)

	local function apply(open: boolean, by: Player?)
		if busy[model] then
			return
		end
		if model:GetAttribute("Locked") and open then
			return
		end
		busy[model] = true
		model:SetAttribute("Open", open)
		prompt.ActionText = if open then "Fechar" else "Abrir"
		local target = if open then openCF else closed
		local t = TweenService:Create(panel, TWEEN, { CFrame = target })
		local k = TweenService:Create(knob, TWEEN, { CFrame = target * knobOffset })
		t:Play()
		k:Play()
		playSound(panel, if open then "DoorOpen" else "DoorClose", if open then "[porta abrindo]" else "[porta batendo]")
		t.Completed:Once(function()
			busy[model] = nil
		end)
	end

	prompt.Triggered:Connect(function(player)
		apply(not model:GetAttribute("Open"), player)
	end)

	appliers[model] = apply
	model.Parent = doorsFolder
	table.insert(allDoors, model)
	return model
end

function DoorService.SetOpen(door: Model, open: boolean)
	local fn = appliers[door]
	if fn and door:GetAttribute("Open") ~= open then
		fn(open)
	end
end

function DoorService.All(): { Model }
	return allDoors
end

function DoorService.Nearest(pos: Vector3, maxDist: number): Model?
	local best, bestD = nil, maxDist
	for _, d in allDoors do
		local p = d.PrimaryPart
		if p then
			local dist = (p.Position - pos).Magnitude
			if dist < bestD then
				best, bestD = d, dist
			end
		end
	end
	return best
end

function DoorService.SetAll(open: boolean)
	for _, d in allDoors do
		DoorService.SetOpen(d, open)
	end
end

function DoorService.SetAllLocked(locked: boolean)
	for _, d in allDoors do
		d:SetAttribute("Locked", locked)
	end
end

return DoorService
