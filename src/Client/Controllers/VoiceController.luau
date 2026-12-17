--[[
	==================== WALKER SENTINELY ====================
	ARQUIVO: VoiceController (ModuleScript)
	LOCAL NO EXPLORER: StarterPlayer > StarterPlayerScripts > Client > Controllers > VoiceController
	O QUE FAZ: TODO o voice chat do jogo passa por aqui (Audio API do Roblox).
	  1) FILTRO DE RÁDIO: a voz de cada jogador passa por filtros (corta graves e agudos,
	     distorce e dá "picotes"). Quanto MAIS LONGE a pessoa, PIOR o sinal. Perto, quase
	     limpa. O monstro passa pelo MESMO filtro, então ninguém distingue pela qualidade.
	  2) VOZ DO MONSTRO:
	     - Voz artificial em português (AudioTextToSpeech, vozes 1001/1002) com tom e
	       velocidade do disfarce, saindo da boca dele em 3D.
	     - ECO: a voz real ao vivo do imitado sai atrasada e mais grave da boca do monstro.
	     - ROUBO DE VOZ: por alguns segundos a voz real do imitado sai SÓ do monstro para
	       quem está longe do jogador verdadeiro.
	  3) FALA -> TEXTO: transcreve a SUA fala (AudioSpeechToText) e manda ao servidor,
	     que ensina o monstro e mostra legendas. Liga/desliga pelo atributo "STT" que o
	     servidor controla (limite de uso do Roblox).
	  4) Ícone de alto-falante acima de quem está falando (inclusive o monstro).
	  Nada é gravado.
	INSTRUÇÕES PARA O ROBLOX ASSISTANT:
	  - VoiceChatService: UseAudioApi = Enabled e EnableDefaultVoice = false.
	  - Se UseAudioApi estiver desligado, este script não faz nada e o Roblox usa a voz
	    padrão (sem rádio e sem truques do monstro).
	  - Intensidade do rádio: Config.Voice (RadioNearDistance, RadioFarDistance,
	    RadioStrength, RadioDropouts). O dono pode mudar ao vivo pelo painel.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Remotes = require(Shared.Remotes)

local player = Players.LocalPlayer

local VoiceController = {}
VoiceController.MyLevel = 0
VoiceController.Available = false

local Settings: any
local folder: Folder
local rng = Random.new()

type Chain = {
	High: AudioFilter,
	Low: AudioFilter,
	Dist: AudioDistortion,
	Fader: AudioFader,
	Emitter: AudioEmitter,
	Analyzer: AudioAnalyzer,
	Wires: { Wire },
	DropUntil: number,
	Indicator: BillboardGui,
	Home: BasePart?,
}

local chains: { [Player]: Chain } = {}
local monsterChain: Chain? = nil
local echo: { Echo: AudioEcho, Pitch: AudioPitchShifter, SourceWire: Wire?, SourceUserId: number? }? = nil
local activeTTS: { AudioTextToSpeech } = {}

-- ===================== construção =====================

local function wire(src: Instance, dst: Instance): Wire
	local w = Instance.new("Wire")
	w.SourceInstance = src
	w.TargetInstance = dst
	w.Parent = folder
	return w
end

local function makeIndicator(): BillboardGui
	local bb = Instance.new("BillboardGui")
	bb.Name = "WS_Speaking"
	bb.Size = UDim2.fromOffset(34, 22)
	bb.StudsOffset = Vector3.new(0, 2.3, 0)
	bb.AlwaysOnTop = false
	bb.MaxDistance = 60
	bb.Enabled = false
	local f = Instance.new("Frame")
	f.Size = UDim2.fromScale(1, 1)
	f.BackgroundColor3 = Color3.fromRGB(14, 14, 17)
	f.BackgroundTransparency = 0.2
	f.Parent = bb
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(1, 0)
	c.Parent = f
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.Size = UDim2.fromScale(1, 1)
	t.Text = "🔊"
	t.TextScaled = true
	t.TextColor3 = Color3.fromRGB(232, 176, 74)
	t.Parent = f
	return bb
end

local function newChain(): Chain
	local high = Instance.new("AudioFilter")
	high.FilterType = Enum.AudioFilterType.Highpass12dB
	high.Frequency = 120
	high.Parent = folder
	local low = Instance.new("AudioFilter")
	low.FilterType = Enum.AudioFilterType.Lowpass24dB
	low.Frequency = 9000
	low.Parent = folder
	local dist = Instance.new("AudioDistortion")
	dist.Level = 0
	dist.Parent = folder
	local fader = Instance.new("AudioFader")
	fader.Volume = 1
	fader.Parent = folder
	local emitter = Instance.new("AudioEmitter")
	emitter.Name = "WS_VoiceEmitter"
	pcall(function()
		emitter:SetDistanceAttenuation({
			[0] = 1,
			[12] = 0.9,
			[40] = 0.55,
			[80] = 0.25,
			[Config.Voice.VoiceMaxDistance] = 0,
		})
	end)
	local analyzer = Instance.new("AudioAnalyzer")
	analyzer.SpectrumEnabled = false
	analyzer.Parent = folder
	local chain: Chain = {
		High = high,
		Low = low,
		Dist = dist,
		Fader = fader,
		Emitter = emitter,
		Analyzer = analyzer,
		Wires = {},
		DropUntil = 0,
		Indicator = makeIndicator(),
		Home = nil,
	}
	table.insert(chain.Wires, wire(high, low))
	table.insert(chain.Wires, wire(low, dist))
	table.insert(chain.Wires, wire(dist, fader))
	table.insert(chain.Wires, wire(fader, emitter))
	return chain
end

local function destroyChain(c: Chain)
	for _, w in c.Wires do
		w:Destroy()
	end
	for _, i in { c.High, c.Low, c.Dist, c.Fader, c.Emitter, c.Analyzer, c.Indicator } do
		(i :: Instance):Destroy()
	end
end

local function placeEmitter(c: Chain, part: BasePart?)
	if part then
		c.Emitter.Parent = part
		c.Indicator.Parent = part
		c.Indicator.Adornee = part
	else
		c.Emitter.Parent = folder
		c.Indicator.Parent = folder
	end
end

local function ensureListener()
	local cam = workspace.CurrentCamera
	if not cam then
		return
	end
	local listener = cam:FindFirstChildWhichIsA("AudioListener")
	if not listener then
		listener = Instance.new("AudioListener")
		listener.Name = "WS_Listener"
		listener.Parent = cam
	end
	local hasOutput = false
	pcall(function()
		for _, w in (listener :: AudioListener):GetConnectedWires("Output") do
			if w.TargetInstance and w.TargetInstance:IsA("AudioDeviceOutput") then
				hasOutput = true
			end
		end
	end)
	if not hasOutput then
		local out = Instance.new("AudioDeviceOutput")
		out.Name = "WS_Output"
		out.Parent = folder
		wire(listener :: Instance, out)
	end
end

-- ===================== jogadores =====================

local function setupPlayer(p: Player)
	if p == player or chains[p] then
		return
	end
	local input = p:WaitForChild("VoiceInput", 30)
	if not input or not p.Parent then
		return
	end
	local chain = newChain()
	table.insert(chain.Wires, wire(input, chain.High))
	table.insert(chain.Wires, wire(input, chain.Analyzer))
	chains[p] = chain
	local function onChar(char: Model)
		local head = char:WaitForChild("Head", 10) :: BasePart?
		chain.Home = head
		placeEmitter(chain, head)
	end
	if p.Character then
		task.spawn(onChar, p.Character)
	end
	p.CharacterAdded:Connect(onChar)
end

-- ===================== monstro =====================

local function currentMonster(): Model?
	local f = workspace:FindFirstChild("Monster")
	return f and f:FindFirstChildWhichIsA("Model")
end

local function ensureMonsterChain(head: BasePart?)
	if not monsterChain then
		monsterChain = newChain()
		local e = Instance.new("AudioEcho")
		e.Feedback = 0
		e.DryLevel = -80
		e.WetLevel = 0
		e.DelayTime = Config.Voice.EchoDelay
		e.Parent = folder
		local ps = Instance.new("AudioPitchShifter")
		ps.Pitch = Config.Voice.EchoPitch
		ps.Parent = folder
		table.insert((monsterChain :: Chain).Wires, wire(e, ps))
		table.insert((monsterChain :: Chain).Wires, wire(ps, (monsterChain :: Chain).High))
		table.insert((monsterChain :: Chain).Wires, wire(ps, (monsterChain :: Chain).Analyzer))
		echo = { Echo = e, Pitch = ps, SourceWire = nil, SourceUserId = nil }
	end
	local mc = monsterChain :: Chain
	if head and mc.Home ~= head then
		mc.Home = head
		placeEmitter(mc, head)
	end
	return mc
end

local function setEchoSource(userId: number?)
	if not echo then
		return
	end
	if echo.SourceUserId == userId then
		return
	end
	if echo.SourceWire then
		echo.SourceWire:Destroy()
		echo.SourceWire = nil
	end
	echo.SourceUserId = userId
	if userId then
		local p = Players:GetPlayerByUserId(userId)
		local input = p and p:FindFirstChild("VoiceInput")
		if input then
			echo.SourceWire = wire(input, echo.Echo)
		end
	end
end

local function playTTS(data: any)
	if type(data) ~= "table" or type(data.Text) ~= "string" then
		return
	end
	local head = data.Head
	if typeof(head) ~= "Instance" or not head:IsA("BasePart") then
		return
	end
	local mc = ensureMonsterChain(head)
	local tts = Instance.new("AudioTextToSpeech")
	tts.Text = string.sub(data.Text, 1, 290)
	tts.VoiceId = tostring(data.VoiceId or 1001)
	tts.Pitch = tonumber(data.Pitch) or 0
	tts.Speed = tonumber(data.Speed) or 1
	tts.Volume = 1.2
	pcall(function()
		tts.AutoLocalize = false
	end)
	tts.Parent = folder
	local w1 = wire(tts, mc.High)
	local w2 = wire(tts, mc.Analyzer)
	table.insert(activeTTS, tts)
	task.spawn(function()
		local ok = pcall(function()
			tts:LoadAsync()
		end)
		if ok and tts.Parent then
			tts:Play()
			local t0 = os.clock()
			while tts.Parent and tts.IsPlaying and os.clock() - t0 < 20 do
				task.wait(0.2)
			end
		end
		local i = table.find(activeTTS, tts)
		if i then
			table.remove(activeTTS, i)
		end
		w1:Destroy()
		w2:Destroy()
		tts:Destroy()
	end)
end

-- ===================== atualização =====================

local function applyRadio(c: Chain, camPos: Vector3, now: number)
	local part = c.Emitter.Parent
	if not part or not part:IsA("BasePart") then
		c.Indicator.Enabled = false
		return
	end
	local d = (part.Position - camPos).Magnitude
	local v = Config.Voice
	local r = 0
	if v.RadioEnabled then
		r = math.clamp((d - v.RadioNearDistance) / math.max(v.RadioFarDistance - v.RadioNearDistance, 1), 0, 1) * v.RadioStrength
	end
	-- sempre um leve "rádio" para tudo soar igual
	local base = if v.RadioEnabled then 0.12 * v.RadioStrength else 0
	local k = math.clamp(base + r, 0, 1)
	c.High.Frequency = 120 + 480 * k
	c.Low.Frequency = 9000 - 6400 * k
	c.Dist.Level = 0.04 + 0.5 * k
	-- picotes de sinal ruim
	if v.RadioDropouts and r > 0.45 and now > c.DropUntil and rng:NextNumber() < 0.05 * r then
		c.DropUntil = now + rng:NextNumber(0.07, 0.25)
	end
	local master = (Settings and Settings.Get("MasterVolume") or 100) / 100
	local voiceVol = (Settings and Settings.Get("VoiceVolume") or 100) / 100
	local muted = now < c.DropUntil or d > v.VoiceMaxDistance
	c.Fader.Volume = if muted then 0 else master * voiceVol

	-- indicador de quem fala
	local speaking = c.Analyzer.RmsLevel > 0.015
	c.Indicator.Enabled = speaking and (Settings == nil or Settings.Get("VoiceIndicator") == true)
end

local accum = 0
local lastVoiceActive = false
local sttEnabledLast = nil

local function step(dt: number)
	accum += dt
	if accum < 0.08 then
		return
	end
	accum = 0
	local cam = workspace.CurrentCamera
	if not cam then
		return
	end
	local camPos = cam.CFrame.Position
	local now = os.clock()

	-- monstro
	local model = currentMonster()
	local head = model and model:FindFirstChild("Head") :: BasePart?
	local disguise = model and model:GetAttribute("DisguiseUserId")
	local stealUntil = model and model:GetAttribute("StealUntil") or 0
	local stealing = Config.Voice.StealVoice and type(disguise) == "number" and disguise ~= 0 and workspace:GetServerTimeNow() < stealUntil

	if model and head then
		local mc = ensureMonsterChain(head)
		if echo then
			local echoOn = Config.Voice.MonsterVoiceEcho and model:GetAttribute("Echo") == true and not stealing
			setEchoSource(if echoOn and type(disguise) == "number" and disguise ~= 0 then disguise else nil)
			echo.Echo.DelayTime = Config.Voice.EchoDelay
			echo.Pitch.Pitch = Config.Voice.EchoPitch
		end
		applyRadio(mc, camPos, now)
	else
		setEchoSource(nil)
		if monsterChain then
			placeEmitter(monsterChain, nil)
			monsterChain.Home = nil
			monsterChain.Indicator.Enabled = false
		end
	end

	-- jogadores (com roubo de voz)
	for p, c in chains do
		if not p.Parent then
			destroyChain(c)
			chains[p] = nil
			continue
		end
		local target = c.Home
		if stealing and head and p.UserId == disguise and c.Home then
			local myRoot = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
			local farFromReal = not myRoot or (myRoot.Position - c.Home.Position).Magnitude >= Config.Voice.StealListenerMinDistance
			if farFromReal then
				target = head
			end
		end
		if c.Emitter.Parent ~= target then
			placeEmitter(c, target)
		end
		applyRadio(c, camPos, now)
	end

	-- fala -> texto (minha voz)
	local sttOn = player:GetAttribute("STT") == true and Config.Voice.SpeechToText
	if VoiceController.STT and sttEnabledLast ~= sttOn then
		sttEnabledLast = sttOn
		VoiceController.STT.Enabled = sttOn
	end
	if VoiceController.MyAnalyzer then
		VoiceController.MyLevel = VoiceController.MyAnalyzer.RmsLevel
	end
	local active = (VoiceController.STT and VoiceController.STT.VoiceDetected) or VoiceController.MyLevel > 0.02
	if active ~= lastVoiceActive then
		lastVoiceActive = active
		Remotes.Event("VoiceActive"):FireServer(active)
	end
end

local function setupSelf()
	local input = player:WaitForChild("VoiceInput", 30)
	if not input then
		return
	end
	local analyzer = Instance.new("AudioAnalyzer")
	analyzer.SpectrumEnabled = false
	analyzer.Parent = folder
	wire(input, analyzer)
	VoiceController.MyAnalyzer = analyzer

	local ok = pcall(function()
		local stt = Instance.new("AudioSpeechToText")
		stt.Enabled = false
		stt.Parent = folder
		wire(input, stt)
		VoiceController.STT = stt
		local lastSent = ""
		stt:GetPropertyChangedSignal("Text"):Connect(function()
			local text = stt.Text
			if type(text) == "string" and #text > 0 and text ~= lastSent then
				lastSent = text
				Remotes.Event("VoiceHeard"):FireServer(text)
			end
		end)
	end)
	if not ok then
		warn("[Voice] fala->texto indisponível neste aparelho/servidor")
	end
end

function VoiceController.Init(settings)
	Settings = settings
	-- espera o servidor dizer se a Audio API está ligada
	local t0 = os.clock()
	while workspace:GetAttribute("CustomVoice") == nil and os.clock() - t0 < 10 do
		task.wait(0.25)
	end
	if workspace:GetAttribute("CustomVoice") ~= true then
		warn("[Voice] VoiceChatService.UseAudioApi não está Enabled - usando voz padrão do Roblox.")
		return
	end
	VoiceController.Available = true
	folder = Instance.new("Folder")
	folder.Name = "WS_VoiceRig"
	folder.Parent = SoundService

	ensureListener()
	workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(ensureListener)

	for _, p in Players:GetPlayers() do
		task.spawn(setupPlayer, p)
	end
	Players.PlayerAdded:Connect(function(p)
		task.spawn(setupPlayer, p)
	end)
	task.spawn(setupSelf)

	Remotes.Event("MonsterSpeak").OnClientEvent:Connect(playTTS)
	RunService.Heartbeat:Connect(step)
end

return VoiceController
