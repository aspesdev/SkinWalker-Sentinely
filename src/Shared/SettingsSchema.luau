--[[
	==================== WALKER SENTINELY ====================
	ARQUIVO: SettingsSchema (ModuleScript)
	LOCAL NO EXPLORER: ReplicatedStorage > Shared > SettingsSchema
	O QUE FAZ: Lista de TODAS as configurações do jogador (Acessibilidade, Vídeo, Áudio, Controles).
	  A tela de Configurações é gerada sozinha a partir daqui, e o servidor usa Sanitize
	  para validar o que o jogador salva.
	DEPENDE DE: nada (só dados).
	INSTRUÇÕES PARA O ROBLOX ASSISTANT:
	  - Para nova opção: adicione { Id, Label, Hint, Kind, Default, ... } na categoria certa e
	    aplique o efeito em Client > Controllers > SettingsController (função Apply).
	  - Kind: "slider" | "toggle" | "choice" | "key".
	  - A força do rádio na voz NÃO é opção de jogador: só o dono muda (Config.Voice.RadioStrength).
]]

export type Setting = {
	Id: string,
	Label: string,
	Hint: string?,
	Kind: string,
	Default: any,
	Min: number?,
	Max: number?,
	Step: number?,
	Options: { string }?,
	Suffix: string?,
}

local Schema: { { Category: string, Icon: string, Items: { Setting } } } = {
	{
		Category = "Acessibilidade",
		Icon = "◎",
		Items = {
			{ Id = "Subtitles", Label = "Legendas de sons", Hint = "Mostra em texto os sons importantes (passos, portas, monstro).", Kind = "toggle", Default = true },
			{ Id = "SubtitleSize", Label = "Tamanho da legenda", Kind = "choice", Options = { "Pequeno", "Médio", "Grande", "Enorme" }, Default = "Médio" },
			{ Id = "SubtitleBackground", Label = "Fundo da legenda", Kind = "slider", Min = 0, Max = 100, Step = 5, Default = 60, Suffix = "%" },
			{ Id = "SoundRadar", Label = "Indicador visual de som", Hint = "Setas na tela mostram de onde vem cada som. Ótimo para surdos e quem joga sem fone.", Kind = "toggle", Default = false },
			{ Id = "ReduceFlashing", Label = "Reduzir luzes piscando", Hint = "Modo fotossensível: postes e lanterna não piscam de forma brusca.", Kind = "toggle", Default = false },
			{ Id = "Jumpscare", Label = "Intensidade do susto", Kind = "choice", Options = { "Completo", "Reduzido", "Desligado" }, Default = "Completo" },
			{ Id = "ColorblindMode", Label = "Modo daltonismo", Kind = "choice", Options = { "Nenhum", "Protanopia", "Deuteranopia", "Tritanopia" }, Default = "Nenhum" },
			{ Id = "HighContrastUI", Label = "Interface de alto contraste", Kind = "toggle", Default = false },
			{ Id = "UIScale", Label = "Tamanho da interface", Kind = "slider", Min = 75, Max = 150, Step = 5, Default = 100, Suffix = "%" },
			{ Id = "TextFont", Label = "Fonte do texto", Hint = "\"Leitura fácil\" ajuda pessoas com dislexia.", Kind = "choice", Options = { "Padrão", "Leitura fácil", "Mono" }, Default = "Padrão" },
			{ Id = "ReduceMotion", Label = "Reduzir movimento", Hint = "Remove balanço da câmera e tremidas de tela (enjoo).", Kind = "toggle", Default = false },
			{ Id = "VoiceIndicator", Label = "Mostrar quem está falando", Hint = "Ícone de alto-falante acima de quem fala.", Kind = "toggle", Default = true },
			{ Id = "VoiceCaptions", Label = "Legendas das vozes", Hint = "Transforma a fala dos jogadores em texto na tela (precisa de Legendas ligado).", Kind = "toggle", Default = true },
			{ Id = "ObjectiveMarker", Label = "Lembrete de objetivo", Hint = "Mostra o próximo passo na tela.", Kind = "toggle", Default = true },
			{ Id = "HoldToInteract", Label = "Interação", Kind = "choice", Options = { "Segurar", "Tocar" }, Default = "Segurar" },
			{ Id = "SprintMode", Label = "Correr", Kind = "choice", Options = { "Segurar", "Alternar" }, Default = "Segurar" },
		},
	},
	{
		Category = "Vídeo",
		Icon = "▣",
		Items = {
			{ Id = "Quality", Label = "Qualidade", Hint = "Automático detecta celulares simples e reduz efeitos.", Kind = "choice", Options = { "Automático", "Baixo", "Médio", "Alto" }, Default = "Automático" },
			{ Id = "Brightness", Label = "Brilho", Kind = "slider", Min = -50, Max = 50, Step = 5, Default = 0, Suffix = "" },
			{ Id = "Gamma", Label = "Contraste", Kind = "slider", Min = -50, Max = 50, Step = 5, Default = 0, Suffix = "" },
			{ Id = "FOV", Label = "Campo de visão", Kind = "slider", Min = 60, Max = 100, Step = 1, Default = 75, Suffix = "°" },
			{ Id = "HeadBob", Label = "Balanço da cabeça", Kind = "toggle", Default = true },
			{ Id = "Vignette", Label = "Vinheta escura", Kind = "slider", Min = 0, Max = 100, Step = 10, Default = 60, Suffix = "%" },
			{ Id = "Grain", Label = "Granulado de filme", Kind = "toggle", Default = true },
			{ Id = "ShowFPS", Label = "Mostrar FPS", Kind = "toggle", Default = false },
		},
	},
	{
		Category = "Áudio",
		Icon = "♪",
		Items = {
			{ Id = "MasterVolume", Label = "Volume geral", Kind = "slider", Min = 0, Max = 100, Step = 5, Default = 100, Suffix = "%" },
			{ Id = "MusicVolume", Label = "Música", Kind = "slider", Min = 0, Max = 100, Step = 5, Default = 70, Suffix = "%" },
			{ Id = "SFXVolume", Label = "Efeitos", Kind = "slider", Min = 0, Max = 100, Step = 5, Default = 100, Suffix = "%" },
			{ Id = "AmbientVolume", Label = "Ambiente", Kind = "slider", Min = 0, Max = 100, Step = 5, Default = 80, Suffix = "%" },
			{ Id = "MonsterVolume", Label = "Monstro", Kind = "slider", Min = 0, Max = 100, Step = 5, Default = 100, Suffix = "%" },
			{ Id = "UIVolume", Label = "Interface", Kind = "slider", Min = 0, Max = 100, Step = 5, Default = 60, Suffix = "%" },
			{ Id = "VoiceVolume", Label = "Vozes", Hint = "Volume da voz dos outros jogadores (e de quem parece ser um jogador...).", Kind = "slider", Min = 0, Max = 150, Step = 5, Default = 100, Suffix = "%" },
		},
	},
	{
		Category = "Controles",
		Icon = "⌘",
		Items = {
			{ Id = "Sensitivity", Label = "Sensibilidade", Kind = "slider", Min = 10, Max = 300, Step = 10, Default = 100, Suffix = "%" },
			{ Id = "InvertY", Label = "Inverter eixo Y", Kind = "toggle", Default = false },
			{ Id = "Crosshair", Label = "Mira", Kind = "choice", Options = { "Ponto", "Cruz", "Círculo", "Nenhuma" }, Default = "Ponto" },
			{ Id = "CrosshairSize", Label = "Tamanho da mira", Kind = "slider", Min = 2, Max = 16, Step = 1, Default = 4, Suffix = "px" },
			{ Id = "KeyToggleMouse", Label = "Liberar/prender mouse", Kind = "key", Default = "LeftAlt" },
			{ Id = "KeyFlashlight", Label = "Lanterna", Kind = "key", Default = "F" },
			{ Id = "KeySprint", Label = "Correr", Kind = "key", Default = "LeftShift" },
			{ Id = "KeyDropBody", Label = "Soltar corpo", Kind = "key", Default = "G" },
			{ Id = "MobileButtonSize", Label = "Botões no celular", Kind = "slider", Min = 70, Max = 160, Step = 10, Default = 100, Suffix = "%" },
		},
	},
}

local Defaults = {}
for _, cat in Schema do
	for _, item in cat.Items do
		Defaults[item.Id] = item.Default
	end
end

local Index = {}
for _, cat in Schema do
	for _, item in cat.Items do
		Index[item.Id] = item
	end
end

-- Valida um valor recebido do cliente
local function sanitize(id: string, value: any): any
	local item = Index[id]
	if not item then
		return nil
	end
	if item.Kind == "toggle" then
		return if type(value) == "boolean" then value else nil
	elseif item.Kind == "slider" then
		if type(value) ~= "number" or value ~= value then
			return nil
		end
		return math.clamp(value, item.Min :: number, item.Max :: number)
	elseif item.Kind == "choice" then
		if type(value) ~= "string" then
			return nil
		end
		return if table.find(item.Options :: { string }, value) then value else nil
	elseif item.Kind == "key" then
		if type(value) ~= "string" or #value > 32 then
			return nil
		end
		local ok = pcall(function()
			return (Enum.KeyCode :: any)[value]
		end)
		return if ok then value else nil
	end
	return nil
end

return {
	Schema = Schema,
	Defaults = Defaults,
	Index = Index,
	Sanitize = sanitize,
}
