--[[
	==================== WALKER SENTINELY ====================
	ARQUIVO: Config (ModuleScript)
	LOCAL NO EXPLORER: ReplicatedStorage > Shared > Config
	O QUE FAZ: Configuração CENTRAL do jogo (servidor e jogadores leem daqui): donos, voz e rádio,
	  salas, partida, monstro, modos de dificuldade, mundo/luzes, teclas.
	  Tudo que é número, booleano ou texto pode ser alterado AO VIVO pelo Painel do Dono
	  (aba "Config"); as mudanças vão para todos e podem ser salvas no DataStore.
	DEPENDE DE: nada (só dados).
	INSTRUÇÕES PARA O ROBLOX ASSISTANT:
	  - Para virar dono: coloque seu UserId em OwnerUserIds.
	  - Para mudar a força do rádio na voz: Voice.RadioStrength (0 = voz limpa, 1 = rádio no máximo).
	  - Não troque nomes de chaves: o painel e os scripts usam os caminhos (ex.: "Monster.KillDistance").
	  - Não adicione opção de chat de texto nem de terceira pessoa (proibidos pelo dono).
]]

local Config = {
	GameName = "Walker Sentinely",
	Version = "0.1.0",

	-- Coloque aqui o SEU UserId (número do seu perfil Roblox).
	-- O dono do jogo (ou dono do grupo, rank 255) já é admin automaticamente.
	OwnerUserIds = {} :: { number },
	Admin = {
		StudioEveryoneAdmin = true, -- no Studio, quem testa é admin
		GroupMinRank = 255, -- se o jogo for de grupo: rank mínimo para ser admin
	},

	-- ============ VOZ ============
	Voice = {
		Required = true, -- obriga voice chat para jogar
		BypassInStudio = true, -- no Studio não exige

		-- FALA -> TEXTO: o monstro aprende nomes, apelidos e gírias ouvindo a voz
		SpeechToText = true,
		VoiceCaptions = true, -- legendas das falas (para quem ativou Legendas)

		-- FILTRO DE RÁDIO em TODAS as vozes (jogadores e monstro)
		RadioEnabled = true,
		RadioNearDistance = 12, -- até aqui a voz é quase limpa
		RadioFarDistance = 75, -- daqui em diante o rádio está no máximo
		RadioStrength = 1, -- 0 a 1 (só o dono muda, pelo painel)
		RadioDropouts = true, -- "picotes" de sinal ruim quando longe
		VoiceMaxDistance = 120,

		-- ECO: a voz real (ao vivo) do imitado também sai da boca do monstro
		MonsterVoiceEcho = true,
		EchoDelay = 0.55,
		EchoPitch = 0.94,

		-- ROUBO DE VOZ: por alguns segundos a voz real do imitado sai SÓ do monstro
		-- (para quem está longe do jogador verdadeiro)
		StealVoice = true,
		StealSeconds = 6,
		StealCooldown = 35,
		StealListenerMinDistance = 30,

		-- VOZ ARTIFICIAL do monstro (texto -> fala), PT-BR
		MonsterTTS = true,
		MonsterTTSMaxDistance = 110,
	},

	-- ============ SALAS ============
	Room = {
		MinPlayers = 2,
		MaxPlayers = 4,
		AllowSoloInStudio = true,
		NameMaxLength = 24,
		CountdownSeconds = 5,
	},

	-- ============ PARTIDA ============
	Match = {
		BodiesToCollect = 10,
		BodiesSpawned = 10,
		TimeLimitSeconds = 1800,
		WalkSpeed = 12,
		SprintSpeed = 18,
		CarrySpeedMultiplier = 0.72,
		StaminaMax = 100,
		StaminaDrainPerSecond = 16,
		StaminaRegenPerSecond = 11,
		FlashlightRange = 46,
		FlashlightBrightness = 2.2,
		ReturnToLobbyDelay = 12,
		SpectateOnDeath = true,
	},

	-- ============ MONSTRO ============
	Monster = {
		Enabled = true,
		-- Velocidade na perseguição = velocidade do jogador mais rápido * multiplicador
		ChaseSpeedMultiplier = 1.10,
		DisguisedWalkSpeed = 12,
		FollowMinDistance = 9,
		FollowMaxDistance = 38,
		GroupRadius = 22, -- "todos juntos" = todos vivos dentro desse raio
		RevealWhenAllTogether = true,
		RevealWhenOriginalSeen = true,
		OriginalSeenDistance = 45,
		TransformSeconds = 3.6,
		KillDistance = 4.2,
		ChaseGiveUpSeconds = 9,
		CooldownMin = 18,
		CooldownMax = 40,
		StartDelaySeconds = 25,
		ChatIntervalMin = 14,
		ChatIntervalMax = 32,
		ImitateDeadPlayers = true,
		StuckTeleport = true,
		OpensDoors = true,
		NoiseIntervalMin = 6,
		NoiseIntervalMax = 18,
		Scale = 1.35, -- tamanho final depois da transformação
	},

	-- ============ DIFICULDADES ============
	Difficulties = {
		Facil = {
			Label = "Fácil",
			ChaseSpeedMultiplier = 1.05,
			GroupRadius = 16,
			MonsterStartDelay = 60,
			BodiesToCollect = 6,
			FlashlightBattery = false,
			LightsFlicker = 0.6,
		},
		Medio = {
			Label = "Médio",
			ChaseSpeedMultiplier = 1.10,
			GroupRadius = 22,
			MonsterStartDelay = 35,
			BodiesToCollect = 10,
			FlashlightBattery = false,
			LightsFlicker = 1,
		},
		Dificil = {
			Label = "Difícil",
			ChaseSpeedMultiplier = 1.10,
			GroupRadius = 28,
			MonsterStartDelay = 20,
			BodiesToCollect = 10,
			FlashlightBattery = true,
			LightsFlicker = 1.4,
		},
		Bizarro = {
			Label = "Bizarro",
			ChaseSpeedMultiplier = 1.18,
			GroupRadius = 34,
			MonsterStartDelay = 10,
			BodiesToCollect = 10,
			FlashlightBattery = true,
			LightsFlicker = 2.2,
		},
	},
	DifficultyOrder = { "Facil", "Medio", "Dificil", "Bizarro" },

	-- ============ MUNDO / LUZES ============
	World = {
		Seed = 1987,
		ClockTime = 0.5,
		FogEnd = 260,
		StreetLightColor = { 255, 176, 92 },
		StreetLightBrightness = 1.6,
		StreetLightRange = 34,
		FlickerEnabled = true,
		FlickerChance = 0.45, -- % de postes que piscam
		FlickerMinWait = 2,
		FlickerMaxWait = 14,
		LitWindowChance = 0.12,
		Floors = 4,
		BlackoutActive = false,
	},

	-- ============ TECLAS (nomes de Enum.KeyCode) ============
	Keys = {
		ToggleMouse = "LeftAlt",
		Flashlight = "F",
		Sprint = "LeftShift",
		DropBody = "G",
		AdminPanel = "F2",
	},

	-- ============ LINKS ============
	FeedbackMaxLength = 500,
}

return Config
