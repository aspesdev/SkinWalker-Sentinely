--[[
	==================== WALKER SENTINELY ====================
	ARQUIVO: Credits (ModuleScript)
	LOCAL NO EXPLORER: ReplicatedStorage > Shared > Credits
	O QUE FAZ: Créditos mostrados no menu "Créditos": Criador (destaque no meio), Sub Criador e Mapper Maker.
	  A foto do avatar é carregada automaticamente pelo UserId.
	DEPENDE DE: nada (só dados).
	INSTRUÇÕES PARA O ROBLOX ASSISTANT:
	  - Troque Name e UserId pelos reais (UserId = número no link do perfil do Roblox).
	  - Accent é a cor do cartão em RGB.
]]

return {
	{
		Role = "Criador",
		Name = "Seu Nome",
		UserId = 1,
		Description = "Ideia, direção e design do jogo.",
		Accent = { 232, 176, 74 },
	},
	{
		Role = "Sub Criador",
		Name = "Nome do Sub Criador",
		UserId = 1,
		Description = "Programação, sistemas e testes.",
		Accent = { 170, 190, 210 },
	},
	{
		Role = "Mapper Maker",
		Name = "Nome do Mapper",
		UserId = 1,
		Description = "Construção do condomínio e iluminação.",
		Accent = { 150, 200, 160 },
	},
}
