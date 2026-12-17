--[[
	==================== WALKER SENTINELY ====================
	ARQUIVO: MatchService (ModuleScript)
	LOCAL NO EXPLORER: ServerScriptService > Server > Services > MatchService
	O QUE FAZ: Controla a partida inteira.
	  - Coloca os jogadores perto da van do IML (eles chegaram nela).
	  - Espalha os corpos SOMENTE dentro dos apartamentos.
	  - Carregar corpo (segurar E), soltar (G), colocar na van (E na traseira da van).
	  - Correr com stamina, lanterna (F) e bateria nos modos difíceis.
	  - Vitória: entregar todos os corpos. Derrota: todos mortos ou tempo acabou.
	  - Ao final volta para o lobby.
	DEPENDE DE: Config, Remotes, MapBuilder, MonsterService, MimicBrain.

	INSTRUÇÕES PARA O ROBLOX ASSISTANT:
	  - Corpo realista (opcional): procure na Toolbox um "body bag" ou "corpse" ou
	    "dead body" (R15, sem scripts), coloque em ServerStorage > Assets com o nome "Body".
	    Se não existir, o script gera um corpo cinza pálido com sangue.
	  - Não coloque SpawnLocation no mapa: o script posiciona os jogadores sozinho.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")
local TeleportService = game:GetService("TeleportService")
local MemoryStoreService = game:GetService("MemoryStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Remotes = require(Shared.Remotes)
local Assets = require(Shared.Assets)
local Util = require(Shared.Util)

local MapBuilder = require(script.Parent.MapBuilder)

local MatchService = {}

local Services: any = nil -- preenchido no Init (MonsterService, MimicBrain)

type PState = {
	Player: Player,
	Alive: boolean,
	Carrying: Model?,
	Stamina: number,
	Sprinting: boolean,
	Flashlight: boolean,
	Battery: number,
	Light: SpotLight?,
}

local state = {
	Phase = "Idle", -- Idle | Playing | Ended
	Difficulty = "Medio",
	Required = 10,
	Delivered = 0,
	StartTime = 0,
	Players = {} :: { [Player]: PState },
	Bodies = {} :: { Model },
	Paused = false,
	Winner = nil :: boolean?,
}

local bodiesFolder: Folder

-- ===================== utilitários =====================

function MatchService.IsMatchServer(): boolean
	return game.PrivateServerId ~= "" and game.PrivateServerOwnerId == 0
end

function MatchService.GetState()
	return state
end

function MatchService.GetDifficulty()
	return Config.Difficulties[state.Difficulty] or Config.Difficulties.Medio
end

function MatchService.AlivePlayers(): { Player }
	local list = {}
	for p, s in state.Players do
		if s.Alive and p.Parent and p.Character and p.Character:FindFirstChildOfClass("Humanoid") then
			table.insert(list, p)
		end
	end
	return list
end

function MatchService.IsPlaying(): boolean
	return state.Phase == "Playing"
end

local function notifyAll(text: string, kind: string?)
	for p in state.Players do
		if p.Parent then
			Remotes.Event("Notify"):FireClient(p, text, kind or "info")
		end
	end
end
MatchService.NotifyAll = notifyAll

local function sound(parent: Instance, name: string, caption: string?, volume: number?, group: string?)
	local id = Assets.Sound(name)
	if not id then
		return nil
	end
	local s = Instance.new("Sound")
	s.SoundId = id
	s.Volume = volume or 0.8
	s.RollOffMaxDistance = 80
	if caption then
		s:SetAttribute("Caption", caption)
	end
	s:SetAttribute("Group", group or "SFX")
	s.Parent = parent
	s:Play()
	s.Ended:Once(function()
		s:Destroy()
	end)
	return s
end
MatchService.PlaySound = sound

local function walkSpeedFor(s: PState): number
	local base = if s.Sprinting and s.Stamina > 0 then Config.Match.SprintSpeed else Config.Match.WalkSpeed
	if s.Carrying then
		base *= Config.Match.CarrySpeedMultiplier
	end
	return base
end

-- Velocidade máxima atual dos jogadores (o monstro corre 10% a mais que isso)
function MatchService.FastestPlayerSpeed(): number
	return Config.Match.SprintSpeed
end

-- ===================== corpos =====================

local function makeBody(): Model
	local custom = ServerStorage:FindFirstChild("Assets") and ServerStorage.Assets:FindFirstChild("Body")
	local model: Model
	if custom and custom:IsA("Model") then
		model = custom:Clone()
	else
		local desc = Instance.new("HumanoidDescription")
		local skin = Color3.fromRGB(170, 160, 150)
		desc.HeadColor = skin
		desc.TorsoColor = Color3.fromRGB(70, 68, 66)
		desc.LeftArmColor = skin
		desc.RightArmColor = skin
		desc.LeftLegColor = Color3.fromRGB(50, 52, 60)
		desc.RightLegColor = Color3.fromRGB(50, 52, 60)
		local ok, rig = pcall(function()
			return Players:CreateHumanoidModelFromDescription(desc, Enum.HumanoidRigType.R15)
		end)
		if ok and rig then
			model = rig
			local hum = model:FindFirstChildOfClass("Humanoid")
			if hum then
				hum:Destroy()
			end
			local head = model:FindFirstChild("Head")
			if head then
				local face = head:FindFirstChildOfClass("Decal")
				if face then
					face:Destroy()
				end
			end
		else
			model = Instance.new("Model")
			local torso = Instance.new("Part")
			torso.Name = "HumanoidRootPart"
			torso.Size = Vector3.new(2, 5, 1.2)
			torso.Color = Color3.fromRGB(60, 60, 64)
			torso.Parent = model
			model.PrimaryPart = torso
		end
	end
	model.Name = "Corpo"
	if not model.PrimaryPart then
		model.PrimaryPart = (model:FindFirstChild("HumanoidRootPart") or model:FindFirstChildWhichIsA("BasePart", true)) :: BasePart
	end
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
			d.CanQuery = true
			d.Massless = true
		elseif d:IsA("Script") or d:IsA("LocalScript") then
			d:Destroy()
		end
	end
	return model
end

local function layBody(body: Model, pos: Vector3, yaw: number)
	for _, d in body:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = true
		end
	end
	body:PivotTo(CFrame.new(pos + Vector3.new(0, 0.6, 0)) * CFrame.Angles(0, yaw, 0) * CFrame.Angles(math.rad(-90), 0, 0))
end

local function addBloodPool(body: Model, pos: Vector3)
	local pool = Instance.new("Part")
	pool.Name = "Blood"
	pool.Shape = Enum.PartType.Cylinder
	pool.Size = Vector3.new(0.06, 5, 5)
	pool.CFrame = CFrame.new(pos + Vector3.new(0, 0.12, 0)) * CFrame.Angles(0, 0, math.rad(90))
	pool.Color = Color3.fromRGB(70, 6, 8)
	pool.Material = Enum.Material.Glass
	pool.Transparency = 0.15
	pool.Anchored = true
	pool.CanCollide = false
	pool.CanQuery = false
	pool.Parent = bodiesFolder
	body:SetAttribute("BloodPool", pool.Name)
	return pool
end

local function setupBodyPrompt(body: Model)
	local root = body.PrimaryPart :: BasePart
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "CarryPrompt"
	prompt.ActionText = "Carregar corpo"
	prompt.ObjectText = "Vítima"
	prompt.HoldDuration = 1.2
	prompt.MaxActivationDistance = 8
	prompt.RequiresLineOfSight = false
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.Style = Enum.ProximityPromptStyle.Custom
	prompt:SetAttribute("WS_Prompt", true)
	prompt.Parent = root
	prompt.Triggered:Connect(function(player)
		MatchService.PickUp(player, body)
	end)
end

function MatchService.SpawnBodies(count: number)
	local info = MapBuilder.Get()
	if not info then
		return
	end
	local rng = Random.new()
	local apts = Util.Shuffle(table.clone(info.Apartments), rng)
	for i = 1, count do
		local apt = apts[((i - 1) % #apts) + 1]
		local spot = apt.BodySpots[rng:NextInteger(1, #apt.BodySpots)]
		local body = makeBody()
		body:SetAttribute("Apartment", apt.Id)
		layBody(body, spot, rng:NextNumber(0, math.pi * 2))
		body.Parent = bodiesFolder
		addBloodPool(body, spot)
		setupBodyPrompt(body)
		table.insert(state.Bodies, body)
	end
end

function MatchService.ClearBodies()
	for _, b in state.Bodies do
		b:Destroy()
	end
	table.clear(state.Bodies)
	if bodiesFolder then
		bodiesFolder:ClearAllChildren()
	end
end

function MatchService.PickUp(player: Player, body: Model)
	local s = state.Players[player]
	if not s or not s.Alive or s.Carrying or state.Phase ~= "Playing" then
		return
	end
	if body:GetAttribute("CarriedBy") then
		return
	end
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not hrp then
		return
	end
	local root = body.PrimaryPart :: BasePart
	if (root.Position - hrp.Position).Magnitude > 12 then
		return
	end

	body:SetAttribute("CarriedBy", player.UserId)
	local prompt = root:FindFirstChild("CarryPrompt") :: ProximityPrompt?
	if prompt then
		prompt.Enabled = false
	end
	-- carregar no ombro
	body:PivotTo(hrp.CFrame * CFrame.new(0, 1.4, 0.6) * CFrame.Angles(0, math.rad(90), math.rad(90)))
	for _, d in body:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = false
			d.CanCollide = false
			d.Massless = true
		end
	end
	local weld = Instance.new("WeldConstraint")
	weld.Name = "CarryWeld"
	weld.Part0 = hrp
	weld.Part1 = root
	weld.Parent = root
	s.Carrying = body
	sound(hrp, "PickupBody", "[corpo sendo levantado]")
	local hum = char:FindFirstChildOfClass("Humanoid")
	if hum then
		hum.WalkSpeed = walkSpeedFor(s)
	end
end

function MatchService.Drop(player: Player)
	local s = state.Players[player]
	if not s or not s.Carrying then
		return
	end
	local body = s.Carrying
	s.Carrying = nil
	local root = body.PrimaryPart :: BasePart
	local weld = root:FindFirstChild("CarryWeld")
	if weld then
		weld:Destroy()
	end
	body:SetAttribute("CarriedBy", nil)
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local pos = if hrp then (hrp.CFrame * CFrame.new(0, -2.6, -3)).Position else root.Position
	-- encosta no chão
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { body, char :: any }
	local hit = workspace:Raycast(pos + Vector3.new(0, 3, 0), Vector3.new(0, -12, 0), params)
	if hit then
		pos = hit.Position
	end
	layBody(body, pos, math.random() * math.pi * 2)
	local prompt = root:FindFirstChild("CarryPrompt") :: ProximityPrompt?
	if prompt then
		prompt.Enabled = true
	end
	sound(root, "DropBody", "[corpo caindo no chão]")
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if hum then
		hum.WalkSpeed = walkSpeedFor(s)
	end
end

function MatchService.Deliver(player: Player)
	local s = state.Players[player]
	if not s or not s.Carrying or state.Phase ~= "Playing" then
		return
	end
	local info = MapBuilder.Get()
	local body = s.Carrying
	s.Carrying = nil
	local root = body.PrimaryPart :: BasePart
	local weld = root:FindFirstChild("CarryWeld")
	if weld then
		weld:Destroy()
	end
	state.Delivered += 1
	local idx = table.find(state.Bodies, body)
	if idx then
		table.remove(state.Bodies, idx)
	end
	-- deixa o corpo deitado dentro da van
	local slot = info.VanBodySlots[math.min(state.Delivered, #info.VanBodySlots)]
	for _, d in body:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = true
		elseif d:IsA("ProximityPrompt") then
			d:Destroy()
		end
	end
	body:PivotTo(slot * CFrame.Angles(math.rad(-90), 0, 0) * CFrame.new(0, 0, 0))
	body:SetAttribute("Delivered", true)
	sound(info.VanDropZone, "VanDoor", "[porta da van]")
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if hum then
		hum.WalkSpeed = walkSpeedFor(s)
	end
	notifyAll(string.format("%s colocou um corpo na van (%d/%d)", player.DisplayName, state.Delivered, state.Required), "ok")
	if Services and Services.MimicBrain then
		Services.MimicBrain.OnEvent("delivered", player)
	end
	if state.Delivered >= state.Required then
		MatchService.End(true, "Todos os corpos foram recolhidos.")
	end
end

-- ===================== jogadores =====================

local function setupCharacter(player: Player, char: Model, spawnCF: CFrame)
	local s = state.Players[player]
	local hum = char:WaitForChild("Humanoid") :: Humanoid
	local head = char:WaitForChild("Head") :: BasePart
	char:PivotTo(spawnCF)
	hum.WalkSpeed = Config.Match.WalkSpeed
	hum.JumpPower = 40
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.Viewer
	hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	hum.NameDisplayDistance = 40
	hum.BreakJointsOnDeath = false

	local att = Instance.new("Attachment")
	att.Name = "FlashlightAttachment"
	att.Position = Vector3.new(0.4, -0.3, -0.6)
	att.Parent = head
	local light = Instance.new("SpotLight")
	light.Name = "Flashlight"
	light.Angle = 55
	light.Range = Config.Match.FlashlightRange
	light.Brightness = Config.Match.FlashlightBrightness
	light.Color = Color3.fromRGB(255, 240, 215)
	light.Shadows = true
	light.Enabled = false
	light.Face = Enum.NormalId.Front
	light.Parent = head
	s.Light = light
	s.Flashlight = false

	hum.Died:Connect(function()
		MatchService.OnDeath(player)
	end)
end

function MatchService.OnDeath(player: Player)
	local s = state.Players[player]
	if not s or not s.Alive then
		return
	end
	if s.Carrying then
		MatchService.Drop(player)
	end
	s.Alive = false
	notifyAll(player.DisplayName .. " desapareceu...", "danger")
	if Services and Services.MimicBrain then
		Services.MimicBrain.OnEvent("death", player)
	end
	if Config.Match.SpectateOnDeath then
		Remotes.Event("Spectate"):FireClient(player, true)
	end
	if #MatchService.AlivePlayers() == 0 and state.Phase == "Playing" then
		task.delay(2, function()
			if state.Phase == "Playing" then
				MatchService.End(false, "Ninguém sobreviveu.")
			end
		end)
	end
end

function MatchService.Kill(player: Player)
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if hum then
		hum.Health = 0
	end
end

function MatchService.Revive(player: Player)
	local s = state.Players[player]
	if not s or state.Phase ~= "Playing" then
		return
	end
	s.Alive = true
	s.Stamina = Config.Match.StaminaMax
	local info = MapBuilder.Get()
	player:LoadCharacter()
	local char = player.Character or player.CharacterAdded:Wait()
	setupCharacter(player, char, info.PlayerSpawns[1])
	Remotes.Event("Spectate"):FireClient(player, false)
end

-- ===================== ciclo da partida =====================

function MatchService.Start(players: { Player }, difficulty: string)
	if state.Phase == "Playing" then
		return
	end
	local info = MapBuilder.Get() or MapBuilder.Build()
	state.Phase = "Playing"
	state.Difficulty = if Config.Difficulties[difficulty] then difficulty else "Medio"
	state.Required = MatchService.GetDifficulty().BodiesToCollect or Config.Match.BodiesToCollect
	state.Delivered = 0
	state.StartTime = os.clock()
	state.Winner = nil
	table.clear(state.Players)

	MatchService.ClearBodies()
	MatchService.SpawnBodies(math.max(state.Required, Config.Match.BodiesSpawned))

	workspace:SetAttribute("Difficulty", state.Difficulty)
	workspace:SetAttribute("FlickerMultiplier", MatchService.GetDifficulty().LightsFlicker or 1)
	workspace:SetAttribute("MatchActive", true)

	for i, p in players do
		state.Players[p] = {
			Player = p,
			Alive = true,
			Carrying = nil,
			Stamina = Config.Match.StaminaMax,
			Sprinting = false,
			Flashlight = false,
			Battery = 100,
			Light = nil,
		}
		task.spawn(function()
			p:LoadCharacter()
			local char = p.Character or p.CharacterAdded:Wait()
			setupCharacter(p, char, info.PlayerSpawns[((i - 1) % #info.PlayerSpawns) + 1])
		end)
		p:SetAttribute("InMatch", true)
	end

	if Services and Services.MimicBrain then
		Services.MimicBrain.StartMatch(players)
	end
	if Services and Services.MonsterService then
		local delay = MatchService.GetDifficulty().MonsterStartDelay or Config.Monster.StartDelaySeconds
		Services.MonsterService.StartMatch(delay)
	end

	task.delay(1.5, function()
		notifyAll("Encontre os corpos dentro dos apartamentos e leve até a van do IML.", "info")
		task.wait(4)
		notifyAll("Não confie em ninguém. Nem em quem você conhece.", "danger")
	end)
end

function MatchService.End(won: boolean, reason: string)
	if state.Phase ~= "Playing" then
		return
	end
	state.Phase = "Ended"
	state.Winner = won
	workspace:SetAttribute("MatchActive", false)
	if Services and Services.MonsterService then
		Services.MonsterService.StopMatch()
	end
	local survivors = {}
	for p, s in state.Players do
		if s.Alive then
			table.insert(survivors, p.DisplayName)
		end
	end
	local summary = {
		Won = won,
		Reason = reason,
		Delivered = state.Delivered,
		Required = state.Required,
		Time = os.clock() - state.StartTime,
		Survivors = survivors,
		Difficulty = state.Difficulty,
	}
	for p in state.Players do
		if p.Parent then
			Remotes.Event("MatchEnded"):FireClient(p, summary)
		end
	end

	task.delay(Config.Match.ReturnToLobbyDelay, function()
		local list = {}
		for p in state.Players do
			if p.Parent then
				table.insert(list, p)
			end
		end
		if MatchService.IsMatchServer() then
			pcall(function()
				TeleportService:TeleportAsync(game.PlaceId, list)
			end)
		else
			-- Studio / local: volta todos para o menu
			for _, p in list do
				p:SetAttribute("InMatch", false)
				if p.Character then
					p.Character:Destroy()
				end
				p.Character = nil
			end
		end
		MatchService.ClearBodies()
		table.clear(state.Players)
		state.Phase = "Idle"
	end)
end

-- ===================== loop =====================

local function tick(dt: number)
	if state.Phase ~= "Playing" or state.Paused then
		return
	end
	local diff = MatchService.GetDifficulty()
	for p, s in state.Players do
		if not s.Alive then
			continue
		end
		local char = p.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if not hum then
			continue
		end
		local moving = hum.MoveDirection.Magnitude > 0.1
		if s.Sprinting and moving and s.Stamina > 0 then
			s.Stamina = math.max(0, s.Stamina - Config.Match.StaminaDrainPerSecond * dt)
		else
			s.Stamina = math.min(Config.Match.StaminaMax, s.Stamina + Config.Match.StaminaRegenPerSecond * dt * (if moving then 0.5 else 1))
		end
		hum.WalkSpeed = walkSpeedFor(s)

		if s.Light then
			if diff.FlashlightBattery and s.Flashlight then
				s.Battery = math.max(0, s.Battery - dt * 0.45)
			elseif not s.Flashlight then
				s.Battery = math.min(100, s.Battery + dt * 0.8)
			end
			local on = s.Flashlight and s.Battery > 0
			s.Light.Enabled = on
			-- lanterna fraca quando a bateria está acabando
			s.Light.Brightness = Config.Match.FlashlightBrightness * (if s.Battery < 15 then 0.45 else 1)
		end
	end

	local limit = Config.Match.TimeLimitSeconds
	if limit > 0 and os.clock() - state.StartTime >= limit then
		MatchService.End(false, "O tempo acabou. A van foi embora sem vocês.")
	end
end

local broadcastAccum = 0
local function broadcast(dt: number)
	broadcastAccum += dt
	if broadcastAccum < 0.25 then
		return
	end
	broadcastAccum = 0
	if state.Phase ~= "Playing" then
		return
	end
	local alive = #MatchService.AlivePlayers()
	local total = 0
	for _ in state.Players do
		total += 1
	end
	local timeLeft = math.max(0, Config.Match.TimeLimitSeconds - (os.clock() - state.StartTime))
	for p, s in state.Players do
		if p.Parent then
			Remotes.Event("MatchState"):FireClient(p, {
				Phase = state.Phase,
				Delivered = state.Delivered,
				Required = state.Required,
				Alive = alive,
				Total = total,
				TimeLeft = timeLeft,
				Stamina = s.Stamina / Config.Match.StaminaMax,
				Battery = s.Battery,
				BatteryEnabled = MatchService.GetDifficulty().FlashlightBattery == true,
				Carrying = s.Carrying ~= nil,
				Flashlight = s.Flashlight,
				IsAlive = s.Alive,
				Difficulty = state.Difficulty,
			})
		end
	end
end

-- ===================== init =====================

function MatchService.Init(services)
	Services = services
	bodiesFolder = Instance.new("Folder")
	bodiesFolder.Name = "Bodies"
	bodiesFolder.Parent = workspace

	local info = MapBuilder.Get()
	-- Prompt da van
	local vanPrompt = Instance.new("ProximityPrompt")
	vanPrompt.Name = "DeliverPrompt"
	vanPrompt.ActionText = "Colocar corpo na van"
	vanPrompt.ObjectText = "Van do IML"
	vanPrompt.HoldDuration = 0.8
	vanPrompt.MaxActivationDistance = 12
	vanPrompt.RequiresLineOfSight = false
	vanPrompt.Style = Enum.ProximityPromptStyle.Custom
	vanPrompt:SetAttribute("WS_Prompt", true)
	vanPrompt:SetAttribute("RequiresCarry", true)
	vanPrompt.Parent = info.VanDropZone
	vanPrompt.Triggered:Connect(function(player)
		MatchService.Deliver(player)
	end)

	Remotes.Event("DropBody").OnServerEvent:Connect(function(player)
		MatchService.Drop(player)
	end)

	Remotes.Event("Sprint").OnServerEvent:Connect(function(player, on)
		local s = state.Players[player]
		if s then
			s.Sprinting = on == true
		end
	end)

	Remotes.Event("Flashlight").OnServerEvent:Connect(function(player, on)
		local s = state.Players[player]
		if s and s.Alive and type(on) == "boolean" then
			s.Flashlight = on
			if s.Light then
				s.Light.Enabled = on and s.Battery > 0
				local head = s.Light.Parent :: BasePart
				if head then
					sound(head, "Flashlight", nil, 0.5)
				end
			end
		end
	end)

	RunService.Heartbeat:Connect(function(dt)
		tick(dt)
		broadcast(dt)
	end)

	Players.PlayerRemoving:Connect(function(p)
		local s = state.Players[p]
		if s then
			if s.Carrying then
				MatchService.Drop(p)
			end
			state.Players[p] = nil
			if state.Phase == "Playing" and #MatchService.AlivePlayers() == 0 then
				MatchService.End(false, "Todos saíram.")
			end
		end
	end)

	-- Servidor de partida (reservado): espera o grupo chegar e começa
	if MatchService.IsMatchServer() then
		task.spawn(function()
			local difficulty, expected = "Medio", 1
			pcall(function()
				local data = MemoryStoreService:GetHashMap("WS_Matches"):GetAsync(game.PrivateServerId)
				if data then
					difficulty = data.Difficulty or difficulty
					expected = data.Expected or expected
				end
			end)
			local t0 = os.clock()
			while #Players:GetPlayers() < expected and os.clock() - t0 < 25 do
				task.wait(0.5)
			end
			if difficulty == "Medio" then
				-- fallback: dado do teleporte
				for _, p in Players:GetPlayers() do
					local ok, jd = pcall(function()
						return p:GetJoinData()
					end)
					if ok and jd and type(jd.TeleportData) == "table" and Config.Difficulties[jd.TeleportData.Difficulty] then
						difficulty = jd.TeleportData.Difficulty
						break
					end
				end
			end
			task.wait(2)
			MatchService.Start(Players:GetPlayers(), difficulty)
		end)
	end
end

return MatchService
