--[[
	==================== WALKER SENTINELY ====================
	ARQUIVO: MimicBrain (ModuleScript)
	LOCAL NO EXPLORER: ServerScriptService > Server > Services > MimicBrain
	O QUE FAZ: É o "cérebro" que o monstro usa para enganar o grupo.
	  Ele observa cada jogador durante a partida e aprende:
	  - NOMES: como cada um chama o outro (apelidos), nome verdadeiro
	    ("meu nome é...", "me chama de...", "sou o..."), e o nick (o mais usado).
	  - JEITO DE ESCREVER: gírias, risada (kkkk, kssks, hahaha, rsrs), tudo
	    minúsculo ou não, abreviações (vc, tb, pq), tamanho das mensagens, emojis.
	  - PIADAS: mensagens que fizeram o grupo rir são guardadas e repetidas depois.
	  - MANIAS DE MOVIMENTO: pula muito? corre o tempo todo? fica parado olhando?
	    gira a câmera? anda colado nos outros?
	  - BARULHO DE FUNDO: cada jogador recebe um "perfil de ruído" (teclado mecânico,
	    ventilador, clique de mouse, tosse...) que o monstro reproduz quando imita ele.
	  E gera frases novas no estilo do jogador imitado, chamando os outros
	  pelos apelidos que ESSE jogador usa.

	LIMITAÇÕES DO ROBLOX (importante):
	  - O Roblox NÃO permite transformar voz em texto nem clonar voz. Por isso o
	    aprendizado de fala vem do CHAT DE TEXTO. A voz é tratada pelo "eco ao vivo"
	    (VoiceService): a voz real do jogador imitado sai atrasada da boca do monstro.
	  - Tudo que o monstro escreve passa pelo filtro de texto do Roblox (obrigatório).
	DEPENDE DE: Config, Remotes, MapBuilder.

	INSTRUÇÕES PARA O ROBLOX ASSISTANT:
	  - Não precisa configurar nada. Para adicionar gírias, edite a tabela SLANG abaixo.
	  - Para adicionar frases do monstro, edite a tabela TEMPLATES abaixo.
	    Use {nome} = apelido de quem ouve, {lugar} = local atual, {risada} = risada do imitado.
]]

local Players = game:GetService("Players")
local TextService = game:GetService("TextService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)

local MapBuilder = require(script.Parent.MapBuilder)

local MimicBrain = {}

-- ===================== dicionários =====================

local SLANG = {
	"mano", "mn", "véi", "vei", "slk", "slc", "pprt", "tlgd", "mds", "oxe", "oxi", "bora", "partiu",
	"tipo", "irmão", "irmao", "cara", "parça", "parca", "brother", "bro", "mlk", "moleque", "fi",
	"uai", "bah", "tchê", "tche", "eita", "vish", "nossa", "caraca", "caramba", "pô", "po", "aff",
	"oloco", "olha", "pqp", "krl", "vtnc", "bixo", "bicho", "ae", "aê", "fml", "rapaziada", "galera",
	"gente", "tmj", "vlw", "flw", "blz", "suave", "dahora", "massa", "top", "sinistro", "brabo",
	"zika", "real", "fato", "papo", "nmrl", "sério", "serio", "ue", "ué", "kk", "né", "ne",
}
local SLANG_SET = {}
for _, w in SLANG do
	SLANG_SET[w] = true
end

local STOPWORDS = {}
for _, w in {
	"a", "o", "e", "é", "de", "do", "da", "que", "eu", "vc", "voce", "você", "tu", "ele", "ela", "um", "uma",
	"no", "na", "em", "pra", "para", "com", "se", "não", "nao", "sim", "to", "tô", "ta", "tá", "aqui", "ali",
	"isso", "esse", "essa", "foi", "vai", "vou", "tem", "ter", "mais", "mas", "só", "so", "já", "ja", "me",
	"te", "os", "as", "dos", "das", "nos", "nas", "por", "sem", "the", "i", "you", "is", "it",
} do
	STOPWORDS[w] = true
end

local ABBREV = { "vc", "tb", "pq", "q", "blz", "msm", "mt", "mto", "td", "tds", "cmg", "ctg", "hj", "agr", "dps", "n", "s" }

-- Frases que o monstro usa. {nome}, {lugar}, {risada}, {giria}
local TEMPLATES = {
	lure = {
		"{nome} vem aqui no {lugar}",
		"achei um corpo aqui no {lugar}",
		"{nome} cola aqui rapidão",
		"gente todo mundo vem pro {lugar}",
		"{giria} vem ver isso aqui no {lugar}",
		"{nome} preciso de ajuda pra carregar, to no {lugar}",
		"aqui tem dois corpos, vem todo mundo",
		"{nome} vem cá, rápido",
		"to com medo sozinho aqui, cola {nome}",
		"vamo ficar junto galera, to no {lugar}",
	},
	greet = {
		"{nome}?",
		"oi {nome}",
		"{nome} tu ta onde",
		"{giria} {nome}",
		"e ai {nome}",
	},
	answerWhere = {
		"to no {lugar}",
		"aqui no {lugar} {nome}",
		"{lugar}, vem",
		"to indo pro {lugar}",
		"perto do {lugar}",
	},
	answerIdentity = {
		"sou eu {nome} {risada}",
		"claro q sou eu né",
		"para de besteira {nome}",
		"{giria} sou eu mesmo",
		"vc ta paranoico {nome} {risada}",
		"pergunta algo entao",
		"oxe sou eu",
	},
	laugh = {
		"{risada}",
		"{risada} {nome}",
		"{risada} mds",
		"{risada} para",
	},
	agree = {
		"bora", "pode ser", "blz", "fechou", "sim", "uhum", "{giria}", "verdade",
	},
	scared = {
		"vcs ouviram isso?",
		"{nome} tinha alguem atras de mim",
		"que barulho foi esse",
		"mano to com medo",
		"algo ta errado aqui",
	},
	afterDeath = {
		"cade o {morto}?",
		"o {morto} sumiu",
		"{morto} responde",
		"vcs viram o {morto}?",
	},
}

-- Perfis de barulho de fundo (nomes de sons em Shared.Assets.Sounds)
local NOISE_PROFILES = {
	{ Name = "Teclado mecânico", Sound = "KeyboardMechanical" },
	{ Name = "Teclado de membrana", Sound = "KeyboardMembrane" },
	{ Name = "Clique de mouse", Sound = "MouseClick" },
	{ Name = "Ventilador", Sound = "Fan" },
	{ Name = "Tosse", Sound = "Cough" },
	{ Name = "Fungada", Sound = "Sniff" },
	{ Name = "Respiração pesada", Sound = "Breathing" },
	{ Name = "Cadeira rangendo", Sound = "ChairSqueak" },
}
MimicBrain.NoiseProfiles = NOISE_PROFILES

-- ===================== perfis =====================

export type Profile = {
	UserId: number,
	Name: string,
	DisplayName: string,
	RealName: string?,
	Messages: { string },
	WordCount: { [string]: number },
	Slang: { [string]: number },
	Laugh: { [string]: number },
	Abbrev: { [string]: number },
	LowerRatio: number,
	PunctRatio: number,
	AvgLength: number,
	MessageCount: number,
	Emoji: { [string]: number },
	NicknamesFor: { [number]: { [string]: number } }, -- como ESTE jogador chama os outros
	CalledBy: { [string]: number }, -- como os outros chamam este jogador
	Jokes: { string },
	-- movimento
	Samples: number,
	JumpCount: number,
	SprintTime: number,
	IdleTime: number,
	SpinCount: number,
	NearOthersTime: number,
	LastYaw: number?,
	YawAccum: number,
	Noise: { Name: string, Sound: string },
	LastMessageTime: number,
}

local profiles: { [number]: Profile } = {}
local recentMessages: { { UserId: number, Text: string, Time: number } } = {}
local connections: { RBXScriptConnection } = {}
local active = false

local function newProfile(player: Player): Profile
	local rng = Random.new(player.UserId)
	return {
		UserId = player.UserId,
		Name = player.Name,
		DisplayName = player.DisplayName,
		RealName = nil,
		Messages = {},
		WordCount = {},
		Slang = {},
		Laugh = {},
		Abbrev = {},
		LowerRatio = 0.7,
		PunctRatio = 0.2,
		AvgLength = 18,
		MessageCount = 0,
		Emoji = {},
		NicknamesFor = {},
		CalledBy = {},
		Jokes = {},
		Samples = 0,
		JumpCount = 0,
		SprintTime = 0,
		IdleTime = 0,
		SpinCount = 0,
		NearOthersTime = 0,
		LastYaw = nil,
		YawAccum = 0,
		Noise = NOISE_PROFILES[rng:NextInteger(1, #NOISE_PROFILES)],
		LastMessageTime = 0,
	}
end

function MimicBrain.Get(player: Player | number): Profile?
	local uid = if typeof(player) == "Instance" then (player :: Player).UserId else player :: number
	local p = profiles[uid]
	if not p and typeof(player) == "Instance" then
		p = newProfile(player :: Player)
		profiles[uid] = p
	end
	return p
end

local function top(map: { [string]: number }): (string?, number)
	local best, n = nil, 0
	for k, v in map do
		if v > n then
			best, n = k, v
		end
	end
	return best, n
end

local function lower(s: string): string
	return string.lower(s)
end

-- normaliza acentos básicos para comparar nomes
local ACCENTS = { ["á"] = "a", ["à"] = "a", ["â"] = "a", ["ã"] = "a", ["é"] = "e", ["ê"] = "e", ["í"] = "i", ["ó"] = "o", ["ô"] = "o", ["õ"] = "o", ["ú"] = "u", ["ç"] = "c" }
local function normalize(s: string): string
	s = lower(s)
	for k, v in ACCENTS do
		s = string.gsub(s, k, v)
	end
	return s
end

local function tokens(text: string): { string }
	local list = {}
	for w in string.gmatch(text, "[^%s%p]+") do
		table.insert(list, w)
	end
	return list
end

-- Um apelido "parece" o nome de alguém?
local function matchesPlayer(word: string, other: Player): boolean
	local w = normalize(word)
	if #w < 3 then
		return false
	end
	local n1, n2 = normalize(other.Name), normalize(other.DisplayName)
	-- começo igual (ex.: "gabi" -> "GabrielXP"), ou contido
	return string.sub(n1, 1, #w) == w or string.sub(n2, 1, #w) == w or (#w >= 4 and (string.find(n1, w, 1, true) ~= nil or string.find(n2, w, 1, true) ~= nil))
end

local ADDRESS_WORDS = { "ei", "ow", "oi", "fala", "cade", "cadê", "vem", "corre", "ajuda", "eai", "e", "ô", "o", "oh", "olha" }

local function nearestOther(player: Player, list: { Player }): Player?
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not hrp then
		return nil
	end
	local best, bestD = nil, 40
	for _, o in list do
		if o ~= player then
			local oc = o.Character
			local ohrp = oc and oc:FindFirstChild("HumanoidRootPart") :: BasePart?
			if ohrp then
				local d = (ohrp.Position - hrp.Position).Magnitude
				if d < bestD then
					best, bestD = o, d
				end
			end
		end
	end
	return best
end

local function isLaugh(word: string): string?
	local w = lower(word)
	if string.match(w, "^k+$") and #w >= 2 then
		return w
	end
	if string.match(w, "^[ks]+$") and #w >= 4 and string.find(w, "s") then
		return w
	end
	if string.match(w, "^h[ah]+$") and #w >= 4 then
		return w
	end
	if string.match(w, "^[rs]+$") and string.find(w, "rs") then
		return w
	end
	if string.match(w, "^(ja)+$") and #w >= 4 then
		return w
	end
	return nil
end

-- ===================== aprendizado (chat) =====================

function MimicBrain.Learn(player: Player, text: string)
	if not active then
		return
	end
	local prof = MimicBrain.Get(player) :: Profile
	if #text == 0 or #text > 200 then
		return
	end
	-- mensagens só de "#" já foram censuradas pelo Roblox
	if string.match(text, "^#+$") then
		return
	end
	prof.MessageCount += 1
	prof.LastMessageTime = os.clock()
	table.insert(prof.Messages, text)
	if #prof.Messages > 40 then
		table.remove(prof.Messages, 1)
	end
	local n = prof.MessageCount
	prof.AvgLength = prof.AvgLength + (#text - prof.AvgLength) / n
	prof.LowerRatio = prof.LowerRatio + ((if text == lower(text) then 1 else 0) - prof.LowerRatio) / n
	prof.PunctRatio = prof.PunctRatio + ((if string.match(text, "[%.!?]$") then 1 else 0) - prof.PunctRatio) / n

	local others = {}
	for _, p in Players:GetPlayers() do
		if p ~= player then
			table.insert(others, p)
		end
	end

	local words = tokens(text)
	local ltext = normalize(text)

	-- nome verdadeiro
	local real = string.match(ltext, "meu nome e (%a+)") or string.match(ltext, "me chama de (%a+)") or string.match(ltext, "pode me chamar de (%a+)") or string.match(ltext, "^sou o (%a+)") or string.match(ltext, "^sou a (%a+)") or string.match(ltext, "my name is (%a+)")
	if real and #real >= 2 and #real <= 16 then
		prof.RealName = real
	end

	for i, w in words do
		local lw = lower(w)
		prof.WordCount[lw] = (prof.WordCount[lw] or 0) + 1
		if SLANG_SET[lw] then
			prof.Slang[lw] = (prof.Slang[lw] or 0) + 1
		end
		if table.find(ABBREV, lw) then
			prof.Abbrev[lw] = (prof.Abbrev[lw] or 0) + 1
		end
		local laugh = isLaugh(w)
		if laugh then
			prof.Laugh[laugh] = (prof.Laugh[laugh] or 0) + 1
		end

		-- apelidos: palavra parecida com o nome de alguém
		for _, o in others do
			if matchesPlayer(w, o) then
				prof.NicknamesFor[o.UserId] = prof.NicknamesFor[o.UserId] or {}
				prof.NicknamesFor[o.UserId][lw] = (prof.NicknamesFor[o.UserId][lw] or 0) + 1
				local op = MimicBrain.Get(o) :: Profile
				op.CalledBy[lw] = (op.CalledBy[lw] or 0) + 1
			end
		end

		-- apelido desconhecido: "ei fulano", "fulano," -> atribui ao mais próximo
		local prev = if i > 1 then normalize(words[i - 1]) else nil
		local isAddress = (prev and table.find(ADDRESS_WORDS, prev)) or (i == 1 and string.find(text, "^" .. w .. ","))
		if isAddress and #lw >= 3 and not STOPWORDS[lw] and not SLANG_SET[lw] and not isLaugh(w) then
			local target = nearestOther(player, others)
			if target then
				prof.NicknamesFor[target.UserId] = prof.NicknamesFor[target.UserId] or {}
				prof.NicknamesFor[target.UserId][lw] = (prof.NicknamesFor[target.UserId][lw] or 0) + 0.5
				local tp = MimicBrain.Get(target) :: Profile
				tp.CalledBy[lw] = (tp.CalledBy[lw] or 0) + 0.5
			end
		end
	end

	for emoji in string.gmatch(text, "[\240-\244][\128-\191][\128-\191][\128-\191]") do
		prof.Emoji[emoji] = (prof.Emoji[emoji] or 0) + 1
	end

	-- piada: se depois desta mensagem alguém rir em até 8s, guarda como piada que funcionou
	local now = os.clock()
	table.insert(recentMessages, { UserId = player.UserId, Text = text, Time = now })
	if #recentMessages > 30 then
		table.remove(recentMessages, 1)
	end
	local hasLaugh = false
	for _, w in words do
		if isLaugh(w) then
			hasLaugh = true
			break
		end
	end
	if hasLaugh then
		for i = #recentMessages - 1, 1, -1 do
			local m = recentMessages[i]
			if now - m.Time > 8 then
				break
			end
			if m.UserId ~= player.UserId and #m.Text > 6 then
				local jp = profiles[m.UserId]
				if jp and not table.find(jp.Jokes, m.Text) then
					table.insert(jp.Jokes, m.Text)
					if #jp.Jokes > 10 then
						table.remove(jp.Jokes, 1)
					end
				end
				break
			end
		end
	end

	if MimicBrain.OnChat then
		MimicBrain.OnChat(player, text)
	end
end

-- ===================== aprendizado (movimento) =====================

local function sampleMovement(dt: number)
	local alive = {}
	for _, p in Players:GetPlayers() do
		if p:GetAttribute("InMatch") and p.Character then
			table.insert(alive, p)
		end
	end
	for _, p in alive do
		local prof = MimicBrain.Get(p) :: Profile
		local char = p.Character :: Model
		local hum = char:FindFirstChildOfClass("Humanoid")
		local hrp = char:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not hum or not hrp or hum.Health <= 0 then
			continue
		end
		prof.Samples += 1
		local speed = Vector3.new(hrp.AssemblyLinearVelocity.X, 0, hrp.AssemblyLinearVelocity.Z).Magnitude
		if speed < 1 then
			prof.IdleTime += dt
		elseif speed > Config.Match.WalkSpeed + 2 then
			prof.SprintTime += dt
		end
		local st = hum:GetState()
		if st == Enum.HumanoidStateType.Jumping then
			prof.JumpCount += 1
		end
		-- giros (gira a câmera / personagem em volta)
		local look = hrp.CFrame.LookVector
		local yaw = math.atan2(look.X, look.Z)
		if prof.LastYaw then
			local d = yaw - prof.LastYaw
			if d > math.pi then
				d -= math.pi * 2
			elseif d < -math.pi then
				d += math.pi * 2
			end
			prof.YawAccum = prof.YawAccum * 0.85 + math.abs(d)
			if prof.YawAccum > math.pi * 1.6 then
				prof.SpinCount += 1
				prof.YawAccum = 0
			end
		end
		prof.LastYaw = yaw
		-- anda perto dos outros?
		for _, o in alive do
			if o ~= p and o.Character then
				local ohrp = o.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
				if ohrp and (ohrp.Position - hrp.Position).Magnitude < 12 then
					prof.NearOthersTime += dt
					break
				end
			end
		end
	end
end

-- Estatísticas de movimento para o monstro copiar
function MimicBrain.MovementStyle(userId: number)
	local prof = profiles[userId]
	if not prof or prof.Samples < 10 then
		return { JumpPerMinute = 1, SprintRatio = 0.3, IdleRatio = 0.2, SpinPerMinute = 0.3, Clingy = 0.5 }
	end
	local total = prof.Samples * 0.25
	local minutes = math.max(total / 60, 0.25)
	return {
		JumpPerMinute = prof.JumpCount / minutes,
		SprintRatio = prof.SprintTime / total,
		IdleRatio = prof.IdleTime / total,
		SpinPerMinute = prof.SpinCount / minutes,
		Clingy = prof.NearOthersTime / total,
	}
end

-- ===================== geração de frases =====================

-- Nome que o jogador imitado (speaker) usa para chamar listener
function MimicBrain.NameFor(speakerId: number, listener: Player): string
	local sp = profiles[speakerId]
	if sp and sp.NicknamesFor[listener.UserId] then
		local nick = top(sp.NicknamesFor[listener.UserId])
		if nick then
			return nick
		end
	end
	local lp = profiles[listener.UserId]
	if lp then
		if lp.RealName then
			return lp.RealName
		end
		local called = top(lp.CalledBy)
		if called then
			return called
		end
	end
	-- nick: primeira parte do nome, minúscula (é como a galera costuma chamar)
	local base = listener.DisplayName
	local short = string.match(base, "^[%a]+") or base
	if #short > 8 then
		short = string.sub(short, 1, 6)
	end
	return lower(short)
end

function MimicBrain.LaughOf(userId: number): string
	local p = profiles[userId]
	local l = p and top(p.Laugh)
	return l or "kkkk"
end

local function slangOf(userId: number, rng: Random): string
	local p = profiles[userId]
	if p then
		local list = {}
		for w, c in p.Slang do
			for _ = 1, math.min(c, 5) do
				table.insert(list, w)
			end
		end
		if #list > 0 then
			return list[rng:NextInteger(1, #list)]
		end
	end
	local defaults = { "mano", "gente", "galera", "vei" }
	return defaults[rng:NextInteger(1, #defaults)]
end

-- Aplica o estilo de escrita do imitado
local function stylize(userId: number, text: string, rng: Random): string
	local p = profiles[userId]
	if not p then
		return text
	end
	if p.LowerRatio > 0.6 then
		text = lower(text)
	elseif #text > 0 then
		text = string.upper(string.sub(text, 1, 1)) .. string.sub(text, 2)
	end
	-- abreviações
	if (p.Abbrev["vc"] or 0) > 0 then
		text = string.gsub(text, "você", "vc")
	end
	if (p.Abbrev["tb"] or 0) > 0 then
		text = string.gsub(text, "também", "tb")
	end
	if (p.Abbrev["pq"] or 0) > 0 then
		text = string.gsub(text, "porque", "pq")
	end
	if p.PunctRatio > 0.5 and not string.match(text, "[%.!?]$") then
		text ..= if rng:NextNumber() < 0.5 then "." else "!"
	end
	local emoji = top(p.Emoji)
	if emoji and rng:NextNumber() < 0.25 then
		text ..= " " .. emoji
	end
	return text
end

function MimicBrain.Generate(kind: string, speakerId: number, listener: Player?, ctx: { [string]: any }?): string
	local rng = Random.new()
	local list = TEMPLATES[kind] or TEMPLATES.greet
	-- às vezes repete uma mensagem real do imitado ou uma piada dele
	local p = profiles[speakerId]
	if p and kind == "laugh" and #p.Jokes > 0 and rng:NextNumber() < 0.3 then
		return stylize(speakerId, p.Jokes[rng:NextInteger(1, #p.Jokes)], rng)
	end
	if p and kind == "agree" and #p.Messages > 3 and rng:NextNumber() < 0.35 then
		local short = {}
		for _, m in p.Messages do
			if #m <= 14 then
				table.insert(short, m)
			end
		end
		if #short > 0 then
			return short[rng:NextInteger(1, #short)]
		end
	end
	local text = list[rng:NextInteger(1, #list)]
	local name = if listener then MimicBrain.NameFor(speakerId, listener) else "galera"
	local where = if ctx and ctx.Position then MapBuilder.Describe(ctx.Position) else "aqui"
	text = string.gsub(text, "{nome}", name)
	text = string.gsub(text, "{lugar}", where)
	text = string.gsub(text, "{risada}", MimicBrain.LaughOf(speakerId))
	text = string.gsub(text, "{giria}", slangOf(speakerId, rng))
	text = string.gsub(text, "{morto}", if ctx and ctx.Dead then ctx.Dead else name)
	text = string.gsub(text, "%s+", " ")
	return stylize(speakerId, text, rng)
end

-- Filtra o texto como se fosse escrito pelo jogador imitado (obrigatório no Roblox)
function MimicBrain.Filter(text: string, asUserId: number): string?
	local ok, result = pcall(function()
		local r = TextService:FilterStringAsync(text, asUserId, Enum.TextFilterContext.PublicChat)
		return r:GetNonChatStringForBroadcastAsync()
	end)
	if ok and type(result) == "string" and #result > 0 then
		return result
	end
	return nil
end

-- ===================== análise de mensagens recebidas =====================

-- Classifica o que alguém disse perto do monstro, para ele responder
function MimicBrain.Classify(text: string, disguisedAs: Player?): string?
	local t = normalize(text)
	local mentionsDisguise = false
	if disguisedAs then
		for _, w in tokens(t) do
			if matchesPlayer(w, disguisedAs) then
				mentionsDisguise = true
				break
			end
		end
		local p = profiles[disguisedAs.UserId]
		if p then
			for nick in p.CalledBy do
				if string.find(t, nick, 1, true) then
					mentionsDisguise = true
				end
			end
			if p.RealName and string.find(t, p.RealName, 1, true) then
				mentionsDisguise = true
			end
		end
	end
	if string.find(t, "e voce") or string.find(t, "e vc") or string.find(t, "e tu mesmo") or string.find(t, "prova") or string.find(t, "monstro") or string.find(t, "fake") or string.find(t, "impostor") or string.find(t, "nao e voce") or string.find(t, "n e vc") then
		return "answerIdentity"
	end
	if string.find(t, "cade") or string.find(t, "onde") or string.find(t, "ta aonde") or string.find(t, "where") then
		return if mentionsDisguise or string.find(t, "voce") or string.find(t, "vc") or string.find(t, "tu") then "answerWhere" else nil
	end
	for _, w in tokens(t) do
		if isLaugh(w) then
			return "laugh"
		end
	end
	if string.find(t, "bora") or string.find(t, "vamo") or string.find(t, "vamos") then
		return "agree"
	end
	if mentionsDisguise then
		return "greet"
	end
	return nil
end

-- ===================== eventos =====================

MimicBrain.OnChat = nil :: ((Player, string) -> ())?
MimicBrain.OnEventHandlers = {} :: { (string, Player) -> () }

function MimicBrain.OnEvent(kind: string, player: Player)
	for _, fn in MimicBrain.OnEventHandlers do
		task.spawn(fn, kind, player)
	end
end

function MimicBrain.StartMatch(players: { Player })
	active = true
	for _, p in players do
		MimicBrain.Get(p)
	end
end

function MimicBrain.SetNoise(userId: number, soundName: string)
	local p = profiles[userId]
	if not p then
		return
	end
	for _, n in NOISE_PROFILES do
		if n.Sound == soundName then
			p.Noise = n
		end
	end
end

-- Resumo para o painel do dono
function MimicBrain.Summary()
	local out = {}
	for uid, p in profiles do
		local nicks = {}
		for otherId, map in p.NicknamesFor do
			local n = top(map)
			local other = Players:GetPlayerByUserId(otherId)
			if n and other then
				table.insert(nicks, other.DisplayName .. "→" .. n)
			end
		end
		local slangList = {}
		for w in p.Slang do
			table.insert(slangList, w)
		end
		local style = MimicBrain.MovementStyle(uid)
		table.insert(out, {
			UserId = uid,
			Name = p.DisplayName,
			RealName = p.RealName or "-",
			Laugh = MimicBrain.LaughOf(uid),
			Slang = table.concat(slangList, ", "),
			Nicknames = table.concat(nicks, ", "),
			CalledBy = (top(p.CalledBy)) or "-",
			Messages = p.MessageCount,
			Jokes = #p.Jokes,
			Noise = p.Noise.Name,
			Jump = string.format("%.1f/min", style.JumpPerMinute),
			Sprint = string.format("%d%%", math.floor(style.SprintRatio * 100)),
			Idle = string.format("%d%%", math.floor(style.IdleRatio * 100)),
		})
	end
	return out
end

function MimicBrain.Init()
	local function hook(p: Player)
		table.insert(connections, p.Chatted:Connect(function(msg)
			MimicBrain.Learn(p, msg)
		end))
	end
	for _, p in Players:GetPlayers() do
		hook(p)
	end
	Players.PlayerAdded:Connect(hook)
	Players.PlayerRemoving:Connect(function(p)
		-- mantém o perfil (o monstro pode imitar quem saiu), mas atualiza nome
		local prof = profiles[p.UserId]
		if prof then
			prof.DisplayName = p.DisplayName
		end
	end)

	task.spawn(function()
		while true do
			local dt = task.wait(0.25)
			if active then
				sampleMovement(dt)
			end
		end
	end)
end

return MimicBrain
