--[[
	==================== WALKER SENTINELY ====================
	ARQUIVO: MonsterService (ModuleScript)
	LOCAL NO EXPLORER: ServerScriptService > Server > Services > MonsterService
	O QUE FAZ: É o MONSTRO (o "Sentinela"). Ele NÃO caça: ele ENGANA.
	  ESTADOS:
	   - Dormant: espera alguns segundos no início da partida.
	   - Stalking: disfarçado de um jogador (aparência, nome, lanterna, jeito de andar),
	     segue o grupo de longe, conversa (voz artificial + eco da voz real + roubo de voz
	     + chat), copia manias (pulos, giros, paradas, correria) e barulhos de fundo
	     (teclado, ventilador...). Tenta juntar todo mundo ("vem aqui no bloco B").
	   - Transforming: quando TODOS se juntam, ou quando o jogador VERDADEIRO que ele imita
	     aparece, ele se transforma: tremidas, ossos quebrando, cresce, pele fica pálida,
	     acessórios caem, cabeça entorta, grito.
	   - Chasing: corre 10% mais rápido que o jogador (configurável) e mata ao encostar.
	   - Retreating/Cooldown: se perde todo mundo de vista, some, espera e volta com
	     outro disfarce (no Bizarro pode voltar disfarçado de quem já morreu).
	  PROTEÇÕES CONTRA FALHAS: destravar quando preso, teleporte só onde ninguém vê,
	  abrir portas no caminho, trocar de disfarce se o imitado sair do jogo,
	  esconder a lista de jogadores (para ninguém contar quantos são), etc.
	DEPENDE DE: Config, Remotes, Assets, MapBuilder, DoorService, MatchService, MimicBrain,
	  VoiceService.

	INSTRUÇÕES PARA O ROBLOX ASSISTANT:
	  - MODELO DO MONSTRO (opcional, mas recomendado): procure na Toolbox um monstro
	    humanoide R15 "uncanny", "skinwalker", "mimic", "pale humanoid", "tall thin creature".
	    Precisa ter: Humanoid, HumanoidRootPart e ser R15 (ou ter Humanoid funcional).
	    Remova scripts que vierem junto. Coloque em ServerStorage > Assets com o nome "Monster".
	    Se quiser animação de corrida própria, coloque um objeto Animation chamado "Run"
	    dentro do modelo "Monster". Animação de transformação: Animation chamada "Transform".
	  - Sem modelo, o script cria a forma do monstro a partir do avatar copiado
	    (alto, magro, pálido, cabeça torta) - já funciona.
	  - Sons do monstro ficam em ReplicatedStorage > Shared > Assets (TransformCrack,
	    TransformScream, ChaseScream, Jumpscare, MonsterStep...).
]]

local Players = game:GetService("Players")
local PathfindingService = game:GetService("PathfindingService")
local ServerStorage = game:GetService("ServerStorage")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Remotes = require(Shared.Remotes)
local Assets = require(Shared.Assets)
local Util = require(Shared.Util)

local MapBuilder = require(script.Parent.MapBuilder)
local DoorService = require(script.Parent.DoorService)

local MonsterService = {}

local MatchService: any, MimicBrain: any, VoiceService: any

-- Animações padrão do Roblox (R15), públicas
local ANIMS = {
	Idle = "rbxassetid://507766388",
	Walk = "rbxassetid://507777826",
	Run = "rbxassetid://507767714",
	Jump = "rbxassetid://507765000",
	Fall = "rbxassetid://507767968",
}

local monster = {
	State = "Off", -- Off | Dormant | Stalking | Transforming | Chasing | Retreating | Cooldown
	Model = nil :: Model?,
	Humanoid = nil :: Humanoid?,
	Root = nil :: BasePart?,
	Disguise = nil :: number?, -- UserId imitado
	DisguiseName = "",
	Target = nil :: Player?,
	ChaseTarget = nil :: Player?,
	LastSeenTime = 0,
	NextChat = 0,
	NextNoise = 0,
	NextMannerism = 0,
	NextSteal = 0,
	StateSince = 0,
	Path = nil :: any,
	Waypoints = {} :: { PathWaypoint },
	WaypointIndex = 0,
	LastPathTime = 0,
	LastPos = Vector3.zero,
	StuckSince = 0,
	Tracks = {} :: { [string]: AnimationTrack },
	CurrentTrack = nil :: AnimationTrack?,
	PendingReply = nil :: any,
	Speed = 12,
	ForcedState = nil :: string?,
	Frozen = false,
	Kills = 0,
	DeadImitations = {} :: { number },
	CooldownUntil = 0,
}

local folder: Folder
local descCache: { [number]: HumanoidDescription } = {}
local rng = Random.new()

-- ===================== utilidades =====================

local function now(): number
	return os.clock()
end

local function setState(s: string)
	monster.State = s
	monster.StateSince = now()
	if monster.Model then
		monster.Model:SetAttribute("State", s)
	end
	workspace:SetAttribute("MonsterState", s)
	workspace:SetAttribute("Chase", s == "Chasing")
end

local function playSound(parent: Instance, name: string, caption: string?, volume: number?, maxDist: number?)
	local id = Assets.Sound(name)
	if not id then
		return nil
	end
	local s = Instance.new("Sound")
	s.SoundId = id
	s.Volume = volume or 1
	s.RollOffMaxDistance = maxDist or 90
	s:SetAttribute("Group", "Monster")
	if caption then
		s:SetAttribute("Caption", caption)
	end
	s.Parent = parent
	s:Play()
	s.Ended:Once(function()
		s:Destroy()
	end)
	return s
end

local function alivePlayers(): { Player }
	return if MatchService then MatchService.AlivePlayers() else {}
end

local function rootOf(p: Player): BasePart?
	local c = p.Character
	return c and c:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function headOf(p: Player): BasePart?
	local c = p.Character
	return c and c:FindFirstChild("Head") :: BasePart?
end

local function ignoreList(): { Instance }
	local list: { Instance } = { folder }
	for _, p in Players:GetPlayers() do
		if p.Character then
			table.insert(list, p.Character)
		end
	end
	local bodies = workspace:FindFirstChild("Bodies")
	if bodies then
		table.insert(list, bodies)
	end
	return list
end

-- Algum jogador vê este ponto?
local function seenByAnyone(pos: Vector3, except: Player?): boolean
	local ignore = ignoreList()
	for _, p in alivePlayers() do
		if p ~= except then
			local h = headOf(p)
			if h and (h.Position - pos).Magnitude < 160 then
				local toPos = (pos - h.Position).Unit
				-- campo de visão aproximado (câmera em 1ª pessoa)
				local facing = h.CFrame.LookVector
				if facing:Dot(toPos) > 0.25 and Util.HasLineOfSight(h.Position, pos, ignore) then
					return true
				end
			end
		end
	end
	return false
end

local function playerSees(p: Player, pos: Vector3, maxDist: number): boolean
	local h = headOf(p)
	if not h or (h.Position - pos).Magnitude > maxDist then
		return false
	end
	return Util.HasLineOfSight(h.Position, pos, ignoreList())
end

local function centroid(list: { Player }): Vector3?
	local sum, n = Vector3.zero, 0
	for _, p in list do
		local r = rootOf(p)
		if r then
			sum += r.Position
			n += 1
		end
	end
	return if n > 0 then sum / n else nil
end

local function hiddenNode(near: Vector3, minDist: number, maxDist: number?): Vector3?
	local info = MapBuilder.Get()
	if not info then
		return nil
	end
	local candidates = {}
	for _, n in info.MonsterNodes do
		local d = (n - near).Magnitude
		if d >= minDist and (not maxDist or d <= maxDist) then
			table.insert(candidates, { Pos = n, D = d })
		end
	end
	table.sort(candidates, function(a, b)
		return a.D < b.D
	end)
	for _, c in candidates do
		if not seenByAnyone(c.Pos) then
			-- longe de todos os jogadores também
			local ok = true
			for _, p in alivePlayers() do
				local r = rootOf(p)
				if r and (r.Position - c.Pos).Magnitude < 25 then
					ok = false
					break
				end
			end
			if ok then
				return c.Pos
			end
		end
	end
	return if #candidates > 0 then candidates[#candidates].Pos else nil
end

-- ===================== modelo / disfarce =====================

local function getDescription(userId: number): HumanoidDescription?
	local p = Players:GetPlayerByUserId(userId)
	if p and p.Character then
		local hum = p.Character:FindFirstChildOfClass("Humanoid")
		if hum then
			local ok, d = pcall(function()
				return hum:GetAppliedDescription()
			end)
			if ok and d then
				descCache[userId] = d
				return d
			end
		end
	end
	if descCache[userId] then
		return descCache[userId]
	end
	local ok, d = pcall(function()
		return Players:GetHumanoidDescriptionFromUserId(math.max(userId, 1))
	end)
	if ok and d then
		descCache[userId] = d
		return d
	end
	return nil
end

local function loadAnims(hum: Humanoid)
	table.clear(monster.Tracks)
	local animator = hum:FindFirstChildOfClass("Animator") or Instance.new("Animator")
	animator.Parent = hum
	for name, id in ANIMS do
		local a = Instance.new("Animation")
		a.AnimationId = id
		local ok, track = pcall(function()
			return animator:LoadAnimation(a)
		end)
		if ok and track then
			track.Looped = name ~= "Jump"
			track.Priority = if name == "Idle" then Enum.AnimationPriority.Idle else Enum.AnimationPriority.Movement
			monster.Tracks[name] = track
		end
	end
end

local function playAnim(name: string, speed: number?)
	local t = monster.Tracks[name]
	if not t then
		return
	end
	if monster.CurrentTrack ~= t then
		if monster.CurrentTrack then
			monster.CurrentTrack:Stop(0.2)
		end
		t:Play(0.2)
		monster.CurrentTrack = t
	end
	t:AdjustSpeed(speed or 1)
end

local function destroyModel()
	if monster.Model then
		monster.Model:Destroy()
	end
	monster.Model = nil
	monster.Humanoid = nil
	monster.Root = nil
	monster.CurrentTrack = nil
	table.clear(monster.Tracks)
end

local function spawnModel(model: Model, at: CFrame)
	destroyModel()
	model.Name = model.Name
	for _, d in model:GetDescendants() do
		if d:IsA("Script") or d:IsA("LocalScript") then
			d:Destroy()
		elseif d:IsA("BasePart") then
			d.Anchored = false
		end
	end
	local hum = model:FindFirstChildOfClass("Humanoid") :: Humanoid
	local root = model:FindFirstChild("HumanoidRootPart") :: BasePart
	model.PrimaryPart = root
	model:PivotTo(at)
	model.Parent = folder
	pcall(function()
		root:SetNetworkOwner(nil)
	end)
	hum.BreakJointsOnDeath = false
	hum.MaxHealth = math.huge
	hum.Health = math.huge
	hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	hum:SetStateEnabled(Enum.HumanoidStateType.Dead, false)
	hum:SetStateEnabled(Enum.HumanoidStateType.FallingDown, false)
	hum:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, false)
	monster.Model = model
	monster.Humanoid = hum
	monster.Root = root
	model:SetAttribute("IsMonster", true)
	model:SetAttribute("State", monster.State)
	loadAnims(hum)
	-- lanterna falsa (copia a do imitado)
	local head = model:FindFirstChild("Head")
	if head then
		local light = Instance.new("SpotLight")
		light.Name = "Flashlight"
		light.Angle = 55
		light.Range = Config.Match.FlashlightRange
		light.Brightness = Config.Match.FlashlightBrightness
		light.Color = Color3.fromRGB(255, 240, 215)
		light.Face = Enum.NormalId.Front
		light.Enabled = false
		light.Parent = head
	end
end

function MonsterService.Disguise(userId: number, at: CFrame?)
	local desc = getDescription(userId)
	local rig: Model? = nil
	if desc then
		local ok, r = pcall(function()
			return Players:CreateHumanoidModelFromDescription(desc, Enum.HumanoidRigType.R15)
		end)
		if ok then
			rig = r
		end
	end
	if not rig then
		local ok, r = pcall(function()
			return Players:CreateHumanoidModelFromDescription(Instance.new("HumanoidDescription"), Enum.HumanoidRigType.R15)
		end)
		rig = if ok then r else nil
	end
	if not rig then
		warn("[Monster] não foi possível criar o disfarce")
		return
	end
	local player = Players:GetPlayerByUserId(userId)
	local prof = MimicBrain and MimicBrain.Get(userId)
	local display = if player then player.DisplayName elseif prof then prof.DisplayName else "???"
	local name = if player then player.Name elseif prof then prof.Name else "???"
	rig.Name = name
	local hum = rig:FindFirstChildOfClass("Humanoid") :: Humanoid
	hum.DisplayName = display
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.Viewer
	hum.NameDisplayDistance = 40
	hum.WalkSpeed = Config.Monster.DisguisedWalkSpeed

	local pos = at or (monster.Root and monster.Root.CFrame) or CFrame.new(0, 5, 0)
	spawnModel(rig, pos)
	monster.Disguise = userId
	monster.DisguiseName = display
	rig:SetAttribute("DisguiseUserId", userId)
	rig:SetAttribute("Form", "Disguised")
	rig:SetAttribute("Echo", Config.Voice.MonsterVoiceEcho)
	rig:SetAttribute("StealUntil", 0)
	-- perfil de voz artificial (escolhido pelo VoiceService, ajustável no painel)
	if VoiceService then
		local tts = VoiceService.GetTTSProfile(userId)
		rig:SetAttribute("VoiceId", tts.VoiceId)
		rig:SetAttribute("VoicePitch", tts.Pitch)
		rig:SetAttribute("VoiceSpeed", tts.Speed)
	end
	-- copia a lanterna do imitado
	if player and player.Character then
		local h = player.Character:FindFirstChild("Head")
		local pl = h and h:FindFirstChild("Flashlight") :: SpotLight?
		local ml = rig:FindFirstChild("Head") and rig.Head:FindFirstChild("Flashlight") :: SpotLight?
		if pl and ml then
			ml.Enabled = pl.Enabled
		end
	end
end

-- Escolhe quem imitar: prefere quem está LONGE do grupo (difícil de desmascarar)
-- e quem tem mais dados (fala mais).
local function chooseDisguise(): number?
	local alive = alivePlayers()
	local candidates: { { Id: number, Score: number } } = {}
	local center = centroid(alive)
	for _, p in alive do
		local r = rootOf(p)
		local prof = MimicBrain and MimicBrain.Get(p)
		local score = rng:NextNumber(0, 10)
		if r and center then
			score += math.min((r.Position - center).Magnitude, 80) * 0.3
		end
		if prof then
			score += math.min(prof.MessageCount, 30) * 0.5
		end
		table.insert(candidates, { Id = p.UserId, Score = score })
	end
	-- mortos (mais assustador) - no Bizarro e se permitido
	if Config.Monster.ImitateDeadPlayers then
		local diff = MatchService and MatchService.GetState().Difficulty
		for _, uid in monster.DeadImitations do
			table.insert(candidates, { Id = uid, Score = rng:NextNumber(0, if diff == "Bizarro" then 40 else 12) })
		end
	end
	table.sort(candidates, function(a, b)
		return a.Score > b.Score
	end)
	return if candidates[1] then candidates[1].Id else nil
end

-- ===================== movimento =====================

local pathParams = {
	AgentRadius = 2,
	AgentHeight = 5.5,
	AgentCanJump = true,
	WaypointSpacing = 5,
}

local function moveTo(goal: Vector3, run: boolean)
	local hum, root = monster.Humanoid, monster.Root
	if not hum or not root or monster.Frozen then
		return
	end
	local t = now()
	local dist = (goal - root.Position).Magnitude
	local direct = dist < 45 and math.abs(goal.Y - root.Position.Y) < 3 and Util.HasLineOfSight(root.Position, goal, ignoreList())

	if direct then
		monster.Waypoints = {}
		hum:MoveTo(goal)
	elseif t - monster.LastPathTime > (if run then 0.6 else 1.4) or #monster.Waypoints == 0 then
		monster.LastPathTime = t
		local path = PathfindingService:CreatePath(pathParams)
		local ok = pcall(function()
			path:ComputeAsync(root.Position, goal)
		end)
		if ok and path.Status == Enum.PathStatus.Success then
			monster.Waypoints = path:GetWaypoints()
			monster.WaypointIndex = 2
		else
			monster.Waypoints = {}
			hum:MoveTo(goal)
		end
	end

	if #monster.Waypoints > 0 then
		local wp = monster.Waypoints[monster.WaypointIndex]
		if wp then
			if (Vector3.new(wp.Position.X, root.Position.Y, wp.Position.Z) - root.Position).Magnitude < 3 then
				monster.WaypointIndex += 1
				wp = monster.Waypoints[monster.WaypointIndex]
			end
			if wp then
				if wp.Action == Enum.PathWaypointAction.Jump then
					hum.Jump = true
				end
				hum:MoveTo(wp.Position)
			end
		end
	end

	-- abre portas no caminho
	if Config.Monster.OpensDoors then
		local door = DoorService.Nearest(root.Position, 6)
		if door and not door:GetAttribute("Open") then
			DoorService.SetOpen(door, true)
		end
	end

	-- destravar
	if (root.Position - monster.LastPos).Magnitude > 1 then
		monster.LastPos = root.Position
		monster.StuckSince = t
	elseif t - monster.StuckSince > 2.5 then
		hum.Jump = true
		monster.LastPathTime = 0
		if Config.Monster.StuckTeleport and t - monster.StuckSince > 6 and not seenByAnyone(root.Position) then
			local node = hiddenNode(goal, 15, 80)
			if node then
				root.CFrame = CFrame.new(node)
			end
			monster.StuckSince = t
		end
	end
end

local function stopMoving()
	if monster.Humanoid and monster.Root then
		monster.Humanoid:MoveTo(monster.Root.Position)
	end
	monster.Waypoints = {}
end

local function updateAnimation()
	local hum, root = monster.Humanoid, monster.Root
	if not hum or not root then
		return
	end
	local v = Vector3.new(root.AssemblyLinearVelocity.X, 0, root.AssemblyLinearVelocity.Z).Magnitude
	if v < 0.8 then
		playAnim("Idle")
	elseif v > 15 then
		playAnim("Run", v / 16)
	else
		playAnim("Walk", v / 12)
	end
end

-- ===================== fala =====================

local function speak(kind: string, listener: Player?, ctx: { [string]: any }?, viaChat: boolean?)
	if not monster.Disguise or not monster.Model or not MimicBrain then
		return
	end
	local root = monster.Root
	if not root then
		return
	end
	ctx = ctx or {}
	;(ctx :: any).Position = root.Position
	local text = MimicBrain.Generate(kind, monster.Disguise, listener, ctx)
	task.spawn(function()
		local clean = MimicBrain.Filter(text, monster.Disguise :: number)
		if not clean or not monster.Model then
			return
		end
		local head = monster.Model:FindFirstChild("Head")
		local pos = root.Position
		for _, p in Players:GetPlayers() do
			local r = rootOf(p)
			if r and (r.Position - pos).Magnitude <= Config.Voice.MonsterTTSMaxDistance then
				if viaChat then
					Remotes.Event("MimicChat"):FireClient(p, {
						Speaker = monster.DisguiseName,
						UserId = monster.Disguise,
						Text = clean,
						Head = head,
					})
				elseif Config.Voice.MonsterTTS then
					Remotes.Event("MonsterSpeak"):FireClient(p, {
						Text = clean,
						Head = head,
						VoiceId = monster.Model:GetAttribute("VoiceId") or 1001,
						Pitch = monster.Model:GetAttribute("VoicePitch") or 0,
						Speed = monster.Model:GetAttribute("VoiceSpeed") or 1,
					})
				end
			end
		end
		if not viaChat and VoiceService and Config.Voice.VoiceCaptions then
			VoiceService.BroadcastVoiceCaption(monster.DisguiseName, clean, pos)
		end
	end)
end

function MonsterService.Say(text: string, viaChat: boolean?)
	-- usado pelo painel do dono: o monstro fala exatamente este texto
	if not monster.Disguise or not monster.Model then
		return false
	end
	local head = monster.Model:FindFirstChild("Head")
	for _, p in Players:GetPlayers() do
		if viaChat then
			Remotes.Event("MimicChat"):FireClient(p, { Speaker = monster.DisguiseName, UserId = monster.Disguise, Text = text, Head = head })
		else
			Remotes.Event("MonsterSpeak"):FireClient(p, {
				Text = text,
				Head = head,
				VoiceId = monster.Model:GetAttribute("VoiceId") or 1001,
				Pitch = monster.Model:GetAttribute("VoicePitch") or 0,
				Speed = monster.Model:GetAttribute("VoiceSpeed") or 1,
			})
		end
	end
	return true
end

local function nearestListener(maxDist: number): Player?
	local root = monster.Root
	if not root then
		return nil
	end
	local best, bestD = nil, maxDist
	for _, p in alivePlayers() do
		if p.UserId ~= monster.Disguise then
			local r = rootOf(p)
			if r then
				local d = (r.Position - root.Position).Magnitude
				if d < bestD then
					best, bestD = p, d
				end
			end
		end
	end
	return best
end

-- Reage ao que alguém falou (voz transcrita ou chat)
local function onHeard(player: Player, text: string)
	if monster.State ~= "Stalking" or not monster.Root or not MimicBrain then
		return
	end
	if player.UserId == monster.Disguise then
		return
	end
	local r = rootOf(player)
	if not r or (r.Position - monster.Root.Position).Magnitude > 90 then
		return
	end
	local disguisedAs = Players:GetPlayerByUserId(monster.Disguise or 0)
	local kind = MimicBrain.Classify(text, disguisedAs)
	if not kind then
		return
	end
	-- nem sempre responde (fica mais natural)
	if kind == "laugh" and rng:NextNumber() > 0.5 then
		return
	end
	monster.PendingReply = {
		Kind = kind,
		Listener = player,
		At = now() + rng:NextNumber(1.2, 2.8),
	}
end

-- ===================== manias =====================

local function mannerisms()
	local hum, root = monster.Humanoid, monster.Root
	if not hum or not root or not monster.Disguise or not MimicBrain then
		return
	end
	local t = now()
	if t < monster.NextMannerism then
		return
	end
	monster.NextMannerism = t + rng:NextNumber(2, 5)
	local style = MimicBrain.MovementStyle(monster.Disguise)
	-- pula com a mesma frequência
	if rng:NextNumber() < math.clamp(style.JumpPerMinute / 20, 0, 0.6) then
		hum.Jump = true
	end
	-- gira olhando em volta
	if rng:NextNumber() < math.clamp(style.SpinPerMinute / 6, 0, 0.4) then
		task.spawn(function()
			for i = 1, 12 do
				if not monster.Root or monster.State ~= "Stalking" then
					break
				end
				monster.Root.CFrame *= CFrame.Angles(0, math.rad(30), 0)
				task.wait(0.04)
			end
		end)
	end
	-- barulho de fundo do imitado (teclado, ventilador...)
	if t > monster.NextNoise then
		monster.NextNoise = t + rng:NextNumber(Config.Monster.NoiseIntervalMin, Config.Monster.NoiseIntervalMax)
		local prof = MimicBrain.Get(monster.Disguise)
		if prof and monster.Model then
			local head = monster.Model:FindFirstChild("Head")
			if head then
				playSound(head, prof.Noise.Sound, nil, 0.35, 35)
			end
		end
	end
end

-- ===================== transformação =====================

local function paleify(model: Model, alpha: number)
	local pale = Color3.fromRGB(196, 190, 182)
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") and d.Name ~= "HumanoidRootPart" then
			local orig = d:GetAttribute("OrigColor")
			if not orig then
				d:SetAttribute("OrigColor", d.Color)
				orig = d.Color
			end
			d.Color = (orig :: Color3):Lerp(pale, alpha)
		end
	end
end

function MonsterService.Transform()
	if not monster.Model or monster.State == "Transforming" or monster.State == "Chasing" then
		return
	end
	local model = monster.Model :: Model
	local hum = monster.Humanoid :: Humanoid
	local root = monster.Root :: BasePart
	setState("Transforming")
	model:SetAttribute("Form", "Transforming")
	model:SetAttribute("Echo", false)
	model:SetAttribute("StealUntil", 0)
	stopMoving()
	root.Anchored = true
	local duration = Config.Monster.TransformSeconds

	Remotes.Event("Transform"):FireAllClients(model, duration)
	local head = model:FindFirstChild("Head") :: BasePart?
	if head then
		playSound(head, "TransformBreath", "[respiração molhada]", 1, 120)
	end

	-- animação de transformação customizada?
	local customAnim = nil
	local monsterAsset = ServerStorage:FindFirstChild("Assets") and ServerStorage.Assets:FindFirstChild("Monster")
	if monsterAsset then
		customAnim = monsterAsset:FindFirstChild("Transform")
	end
	if customAnim and customAnim:IsA("Animation") then
		local animator = hum:FindFirstChildOfClass("Animator")
		if animator then
			pcall(function()
				animator:LoadAnimation(customAnim):Play()
			end)
		end
	end

	local motors = {}
	for _, d in model:GetDescendants() do
		if d:IsA("Motor6D") then
			table.insert(motors, { M = d, C0 = d.C0 })
		end
	end
	local steps = math.max(10, math.floor(duration / 0.08))
	local dropped = false
	local faceRemoved = false
	local startScale = model:GetScale()
	local targetScale = Config.Monster.Scale
	for i = 1, steps do
		if not model.Parent then
			return
		end
		local a = i / steps
		-- tremidas violentas e cada vez mais fortes
		for _, m in motors do
			local k = a * 0.5
			if m.M.Name ~= "Root" then
				m.M.C0 = m.C0 * CFrame.Angles(rng:NextNumber(-k, k), rng:NextNumber(-k, k), rng:NextNumber(-k, k))
			end
		end
		paleify(model, a)
		pcall(function()
			model:ScaleTo(startScale + (targetScale - startScale) * a)
		end)
		if a > 0.25 and not faceRemoved then
			faceRemoved = true
			if head then
				local face = head:FindFirstChildOfClass("Decal")
				if face then
					face:Destroy()
				end
				playSound(head, "TransformCrack", "[ossos estalando]", 1, 120)
			end
		end
		if a > 0.4 and not dropped then
			dropped = true
			for _, acc in model:GetChildren() do
				if acc:IsA("Accessory") then
					local handle = acc:FindFirstChild("Handle") :: BasePart?
					if handle then
						for _, w in handle:GetChildren() do
							if w:IsA("Weld") or w:IsA("WeldConstraint") or w:IsA("RigidConstraint") then
								w:Destroy()
							end
						end
						handle.CanCollide = true
						acc.Parent = workspace
						game:GetService("Debris"):AddItem(acc, 20)
					end
				elseif acc:IsA("Shirt") or acc:IsA("Pants") or acc:IsA("ShirtGraphic") then
					acc:Destroy()
				end
			end
		end
		if i % 6 == 0 and head then
			playSound(head, "TransformCrack", nil, 0.7, 100)
		end
		task.wait(duration / steps)
	end

	-- forma final
	local finalModel: Model? = nil
	if monsterAsset and monsterAsset:IsA("Model") then
		finalModel = monsterAsset:Clone()
	end
	if finalModel and finalModel:FindFirstChildOfClass("Humanoid") and finalModel:FindFirstChild("HumanoidRootPart") then
		local at = root.CFrame
		spawnModel(finalModel, at)
		local run = (finalModel :: Model):FindFirstChild("Run")
		if run and run:IsA("Animation") then
			local animator = (monster.Humanoid :: Humanoid):FindFirstChildOfClass("Animator")
			if animator then
				local ok, tr = pcall(function()
					return animator:LoadAnimation(run)
				end)
				if ok and tr then
					tr.Looped = true
					monster.Tracks.Run = tr
					monster.Tracks.Walk = tr
				end
			end
		end
	else
		-- forma procedural: alto, magro, pálido, cabeça torta
		for _, m in motors do
			m.M.C0 = m.C0
			if m.M.Name == "Neck" then
				m.M.C0 = m.C0 * CFrame.Angles(0, 0, math.rad(38))
			end
		end
		for _, n in { "BodyHeightScale", "BodyWidthScale", "BodyDepthScale", "HeadScale" } do
			local v = hum:FindFirstChild(n) :: NumberValue?
			if v then
				v.Value = if n == "BodyHeightScale" then 1.3 elseif n == "HeadScale" then 0.8 else 0.65
			end
		end
		if head then
			for _, side in { -0.22, 0.22 } do
				local eye = Instance.new("Part")
				eye.Name = "Eye"
				eye.Shape = Enum.PartType.Ball
				eye.Size = Vector3.new(0.32, 0.42, 0.2)
				eye.Color = Color3.new(0, 0, 0)
				eye.Material = Enum.Material.Glass
				eye.CanCollide = false
				eye.Massless = true
				eye.CFrame = head.CFrame * CFrame.new(side * head.Size.X, 0.15 * head.Size.Y, -head.Size.Z * 0.48)
				eye.Parent = model
				local w = Instance.new("WeldConstraint")
				w.Part0 = head
				w.Part1 = eye
				w.Parent = eye
			end
			local fl = head:FindFirstChild("Flashlight")
			if fl then
				fl:Destroy()
			end
		end
		hum.DisplayName = ""
		hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
		model:SetAttribute("Form", "Monster")
	end
	if monster.Model then
		monster.Model:SetAttribute("Form", "Monster")
		monster.Model:SetAttribute("DisguiseUserId", 0)
		local h2 = monster.Humanoid :: Humanoid
		h2.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	end
	if monster.Root then
		monster.Root.Anchored = false
		local h = monster.Model and monster.Model:FindFirstChild("Head")
		if h then
			playSound(h, "TransformScream", "[GRITO DESUMANO]", 1, 200)
			playSound(h, "ChaseScream", nil, 1, 200)
		end
	end
	monster.Disguise = nil
	setState("Chasing")
	monster.LastSeenTime = now()
end

-- ===================== condições de revelação =====================

local function shouldReveal(): (boolean, string?)
	local root = monster.Root
	if not root then
		return false, nil
	end
	local alive = alivePlayers()
	if #alive == 0 then
		return false, nil
	end
	local diff = MatchService and MatchService.GetDifficulty() or {}
	local radius = diff.GroupRadius or Config.Monster.GroupRadius

	-- 1) todos juntos (e o monstro perto deles)
	if Config.Monster.RevealWhenAllTogether then
		local center = centroid(alive)
		if center then
			local together = true
			for _, p in alive do
				local r = rootOf(p)
				if not r or (r.Position - center).Magnitude > radius then
					together = false
					break
				end
			end
			local minForGroup = if #alive >= 2 then true else (root.Position - center).Magnitude < 10
			if together and minForGroup and (root.Position - center).Magnitude < radius + 12 then
				return true, "group"
			end
		end
	end

	-- 2) o jogador verdadeiro apareceu
	if Config.Monster.RevealWhenOriginalSeen and monster.Disguise then
		local original = Players:GetPlayerByUserId(monster.Disguise)
		if original and table.find(alive, original) then
			if playerSees(original, root.Position + Vector3.new(0, 1.5, 0), Config.Monster.OriginalSeenDistance) then
				return true, "original"
			end
			-- alguém vê os dois ao mesmo tempo
			local origRoot = rootOf(original)
			if origRoot then
				for _, p in alive do
					if p ~= original and playerSees(p, root.Position, 60) and playerSees(p, origRoot.Position, 60) then
						return true, "both"
					end
				end
			end
		end
	end
	return false, nil
end

-- ===================== estados =====================

local function stalk()
	local root = monster.Root
	if not root then
		return
	end
	local t = now()
	local alive = alivePlayers()
	if #alive == 0 then
		stopMoving()
		return
	end

	-- o imitado saiu do jogo: troca de disfarce longe dos olhos
	if monster.Disguise and not Players:GetPlayerByUserId(monster.Disguise) and not table.find(monster.DeadImitations, monster.Disguise) then
		if not seenByAnyone(root.Position) then
			local newId = chooseDisguise()
			if newId then
				MonsterService.Disguise(newId, root.CFrame)
			end
		end
	end

	-- alvo: quem está mais isolado (e não é o imitado)
	if not monster.Target or not table.find(alive, monster.Target) or t - monster.StateSince > 40 then
		local center = centroid(alive)
		local best, bestScore = nil, -math.huge
		for _, p in alive do
			if p.UserId ~= monster.Disguise then
				local r = rootOf(p)
				if r then
					local score = (if center then (r.Position - center).Magnitude else 0) + rng:NextNumber(0, 20)
					if score > bestScore then
						best, bestScore = p, score
					end
				end
			end
		end
		monster.Target = best or alive[1]
		monster.StateSince = t
	end

	local target = monster.Target :: Player
	local tr = rootOf(target)
	if tr then
		local d = (tr.Position - root.Position).Magnitude
		local style = MimicBrain and monster.Disguise and MimicBrain.MovementStyle(monster.Disguise) or { SprintRatio = 0.3, IdleRatio = 0.2, Clingy = 0.5 }
		local followDist = Config.Monster.FollowMinDistance + (1 - math.clamp(style.Clingy, 0, 1)) * (Config.Monster.FollowMaxDistance - Config.Monster.FollowMinDistance)
		local hum = monster.Humanoid :: Humanoid
		if d > Config.Monster.FollowMaxDistance + 30 then
			-- muito longe: reaparece perto, sem ninguém ver
			if not seenByAnyone(root.Position) then
				local node = hiddenNode(tr.Position, 30, 70)
				if node and not seenByAnyone(node) then
					root.CFrame = CFrame.new(node)
				end
			end
			hum.WalkSpeed = Config.Match.SprintSpeed
			moveTo(tr.Position, true)
		elseif d > followDist then
			local sprint = rng:NextNumber() < style.SprintRatio + 0.1
			hum.WalkSpeed = if sprint then Config.Match.SprintSpeed else Config.Match.WalkSpeed
			moveTo(tr.Position, sprint)
		else
			-- perto: às vezes para e "olha" (como o imitado faz)
			if rng:NextNumber() < style.IdleRatio then
				stopMoving()
			else
				local side = (tr.CFrame.RightVector * rng:NextNumber(-6, 6))
				hum.WalkSpeed = Config.Match.WalkSpeed
				moveTo(tr.Position + side, false)
			end
		end
	end

	mannerisms()

	-- resposta pendente a algo que alguém disse
	local pr = monster.PendingReply
	if pr and t >= pr.At then
		monster.PendingReply = nil
		speak(pr.Kind, pr.Listener)
	end

	-- fala por conta própria (atrair o grupo)
	if t > monster.NextChat then
		monster.NextChat = t + rng:NextNumber(Config.Monster.ChatIntervalMin, Config.Monster.ChatIntervalMax)
		local listener = nearestListener(120)
		if listener then
			local roll = rng:NextNumber()
			local kind = if roll < 0.55 then "lure" elseif roll < 0.75 then "greet" elseif roll < 0.9 then "scared" else "agree"
			local ctx = {}
			if #monster.DeadImitations > 0 and rng:NextNumber() < 0.3 then
				local dead = MimicBrain.Get(monster.DeadImitations[rng:NextInteger(1, #monster.DeadImitations)])
				if dead then
					kind = "afterDeath"
					ctx.Dead = MimicBrain.NameFor(monster.Disguise :: number, Players:GetPlayerByUserId(dead.UserId) or listener)
				end
			end
			speak(kind, listener, ctx)
		end
	end

	-- roubo de voz: quando o imitado está falando e longe do monstro
	if Config.Voice.StealVoice and monster.Disguise and t > monster.NextSteal and monster.Model then
		local original = Players:GetPlayerByUserId(monster.Disguise)
		local or_ = original and rootOf(original)
		if original and or_ and original:GetAttribute("Speaking") and (or_.Position - root.Position).Magnitude > 50 then
			monster.NextSteal = t + Config.Voice.StealCooldown
			monster.Model:SetAttribute("StealUntil", workspace:GetServerTimeNow() + Config.Voice.StealSeconds)
		end
	end

	local reveal = shouldReveal()
	if reveal then
		MonsterService.Transform()
	end
end

local function chase()
	local root, hum = monster.Root, monster.Humanoid
	if not root or not hum then
		return
	end
	local t = now()
	local alive = alivePlayers()
	if #alive == 0 then
		setState("Retreating")
		return
	end
	-- alvo: o mais próximo que ele consegue ver
	local best, bestD = nil, math.huge
	for _, p in alive do
		local r = rootOf(p)
		if r then
			local d = (r.Position - root.Position).Magnitude
			local visible = d < 30 or Util.HasLineOfSight(root.Position + Vector3.new(0, 2, 0), r.Position, ignoreList())
			if visible and d < bestD then
				best, bestD = p, d
			end
		end
	end
	if best then
		monster.ChaseTarget = best
		monster.LastSeenTime = t
	end
	local target = monster.ChaseTarget
	local tr = target and rootOf(target)
	if not tr or not target or not table.find(alive, target) then
		if t - monster.LastSeenTime > Config.Monster.ChaseGiveUpSeconds then
			setState("Retreating")
		end
		return
	end

	local diff = MatchService and MatchService.GetDifficulty() or {}
	local mult = diff.ChaseSpeedMultiplier or Config.Monster.ChaseSpeedMultiplier
	hum.WalkSpeed = MatchService.FastestPlayerSpeed() * mult
	moveTo(tr.Position, true)

	if (tr.Position - root.Position).Magnitude <= Config.Monster.KillDistance * (monster.Model and monster.Model:GetScale() or 1) then
		MonsterService.KillPlayer(target)
	end
	if t - monster.LastSeenTime > Config.Monster.ChaseGiveUpSeconds then
		setState("Retreating")
	end
end

function MonsterService.KillPlayer(p: Player)
	if p:GetAttribute("BeingKilled") then
		return
	end
	p:SetAttribute("BeingKilled", true)
	monster.Kills += 1
	Remotes.Event("Jumpscare"):FireClient(p, monster.Model)
	local h = monster.Model and monster.Model:FindFirstChild("Head")
	if h then
		playSound(h, "Jumpscare", "[grito]", 1, 60)
	end
	-- trava o jogador por um instante (o susto), depois morre
	local hrp = rootOf(p)
	if hrp then
		hrp.Anchored = true
	end
	if not table.find(monster.DeadImitations, p.UserId) then
		table.insert(monster.DeadImitations, p.UserId)
	end
	task.delay(1.1, function()
		if hrp then
			hrp.Anchored = false
		end
		p:SetAttribute("BeingKilled", nil)
		MatchService.Kill(p)
	end)
end

local function retreat()
	local root = monster.Root
	if not root then
		setState("Cooldown")
		return
	end
	local hum = monster.Humanoid :: Humanoid
	hum.WalkSpeed = Config.Match.SprintSpeed * 1.1
	local center = centroid(alivePlayers()) or root.Position
	local node = hiddenNode(center, 70)
	if node then
		moveTo(node, true)
	end
	if not seenByAnyone(root.Position) or now() - monster.StateSince > 12 then
		-- some
		destroyModel()
		setState("Cooldown")
		monster.StateSince = now()
		monster.CooldownUntil = now() + rng:NextNumber(Config.Monster.CooldownMin, Config.Monster.CooldownMax)
	end
end

local function cooldown()
	if now() < (monster.CooldownUntil or 0) then
		return
	end
	local alive = alivePlayers()
	if #alive == 0 then
		return
	end
	local center = centroid(alive) :: Vector3
	local node = hiddenNode(center, 45, 110)
	if not node then
		return
	end
	local uid = chooseDisguise()
	if not uid then
		return
	end
	MonsterService.Disguise(uid, CFrame.new(node))
	monster.NextChat = now() + rng:NextNumber(6, 12)
	setState("Stalking")
end

-- ===================== ciclo =====================

function MonsterService.StartMatch(delaySeconds: number)
	if not Config.Monster.Enabled then
		return
	end
	destroyModel()
	table.clear(monster.DeadImitations)
	monster.Kills = 0
	setState("Dormant")
	monster.CooldownUntil = now() + delaySeconds
	monster.NextSteal = now() + 20
	task.delay(delaySeconds, function()
		if monster.State == "Dormant" then
			setState("Cooldown")
			monster.CooldownUntil = 0
		end
	end)
end

function MonsterService.StopMatch()
	destroyModel()
	setState("Off")
end

function MonsterService.Despawn()
	destroyModel()
	setState("Cooldown")
	monster.CooldownUntil = math.huge
end

function MonsterService.ForceSpawn(userId: number?, pos: Vector3?)
	local uid = userId or chooseDisguise()
	if not uid then
		return false
	end
	local at = pos or hiddenNode(centroid(alivePlayers()) or Vector3.zero, 40) or Vector3.new(0, 5, 0)
	MonsterService.Disguise(uid, CFrame.new(at))
	setState("Stalking")
	return true
end

function MonsterService.ForceChase()
	if monster.State == "Stalking" then
		MonsterService.Transform()
	elseif not monster.Model then
		MonsterService.ForceSpawn()
		task.wait(0.3)
		MonsterService.Transform()
	end
end

function MonsterService.SetFrozen(on: boolean)
	monster.Frozen = on
	if monster.Root then
		monster.Root.Anchored = on
	end
end

function MonsterService.TeleportTo(pos: Vector3)
	if monster.Root then
		monster.Root.CFrame = CFrame.new(pos + Vector3.new(0, 3, 0))
	end
end

function MonsterService.GetInfo()
	return {
		State = monster.State,
		Disguise = monster.DisguiseName,
		DisguiseUserId = monster.Disguise,
		Position = monster.Root and monster.Root.Position,
		Place = monster.Root and MapBuilder.Describe(monster.Root.Position) or "-",
		Kills = monster.Kills,
		Target = monster.Target and monster.Target.DisplayName or "-",
		Frozen = monster.Frozen,
	}
end

function MonsterService.Init(services)
	MatchService = services.MatchService
	MimicBrain = services.MimicBrain
	VoiceService = services.VoiceService

	folder = Instance.new("Folder")
	folder.Name = "Monster"
	folder.Parent = workspace

	MimicBrain.OnChat = function(player, text)
		onHeard(player, text)
	end
	table.insert(MimicBrain.OnEventHandlers, function(kind, player)
		if kind == "death" and monster.State == "Stalking" and monster.Disguise == player.UserId then
			-- imitando quem acabou de morrer: ainda melhor, continua
		end
	end)

	local accum = 0
	RunService.Heartbeat:Connect(function(dt)
		accum += dt
		if accum < 0.12 then
			return
		end
		accum = 0
		if not MatchService or not MatchService.IsPlaying() then
			return
		end
		local ok, err = pcall(function()
			local s = monster.State
			if s == "Stalking" then
				stalk()
			elseif s == "Chasing" then
				chase()
			elseif s == "Retreating" then
				retreat()
			elseif s == "Cooldown" then
				cooldown()
			end
			updateAnimation()
		end)
		if not ok then
			warn("[Monster] erro: " .. tostring(err))
		end
	end)
end

return MonsterService
