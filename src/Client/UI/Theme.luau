--[[
	==================== WALKER SENTINELY ====================
	ARQUIVO: Theme (ModuleScript)
	LOCAL NO EXPLORER: StarterPlayer > StarterPlayerScripts > Client > UI > Theme
	O QUE FAZ: Cores, fontes e medidas de TODA a interface (estilo minimalista escuro,
	  com destaque âmbar = cor da luz dos postes). Mudar aqui muda o jogo inteiro.
	  Também guarda as variações de acessibilidade (alto contraste e fontes).
	INSTRUÇÕES PARA O ROBLOX ASSISTANT:
	  - Para trocar a cor de destaque, altere Colors.Accent.
	  - Não renomeie as chaves; outros scripts usam esses nomes.
]]

local Theme = {}

Theme.Colors = {
	Background = Color3.fromRGB(8, 8, 10),
	Panel = Color3.fromRGB(14, 14, 17),
	PanelAlt = Color3.fromRGB(22, 22, 26),
	PanelHover = Color3.fromRGB(30, 30, 35),
	Stroke = Color3.fromRGB(255, 255, 255),
	Text = Color3.fromRGB(236, 232, 224),
	Muted = Color3.fromRGB(140, 136, 130),
	Accent = Color3.fromRGB(232, 176, 74),
	AccentDim = Color3.fromRGB(120, 92, 44),
	Danger = Color3.fromRGB(214, 72, 64),
	Ok = Color3.fromRGB(120, 190, 130),
	Warn = Color3.fromRGB(230, 170, 70),
	Info = Color3.fromRGB(150, 180, 210),
}

Theme.Transparency = {
	Panel = 0.08,
	Stroke = 0.9,
	Overlay = 0.35,
}

Theme.Difficulty = {
	Facil = Color3.fromRGB(120, 190, 130),
	Medio = Color3.fromRGB(230, 190, 90),
	Dificil = Color3.fromRGB(226, 120, 70),
	Bizarro = Color3.fromRGB(190, 60, 70),
}

local FONTS = {
	["Padrão"] = "rbxasset://fonts/families/GothamSSm.json",
	["Leitura fácil"] = "rbxasset://fonts/families/Arimo.json",
	["Mono"] = "rbxasset://fonts/families/RobotoMono.json",
}
Theme.FontFamily = FONTS["Padrão"]

function Theme.Font(weight: Enum.FontWeight?): Font
	return Font.new(Theme.FontFamily, weight or Enum.FontWeight.Medium)
end

function Theme.SetFontChoice(choice: string)
	Theme.FontFamily = FONTS[choice] or FONTS["Padrão"]
end

Theme.HighContrast = false
function Theme.SetHighContrast(on: boolean)
	Theme.HighContrast = on
	if on then
		Theme.Colors.Muted = Color3.fromRGB(210, 206, 200)
		Theme.Transparency.Panel = 0
		Theme.Transparency.Stroke = 0.4
	else
		Theme.Colors.Muted = Color3.fromRGB(140, 136, 130)
		Theme.Transparency.Panel = 0.08
		Theme.Transparency.Stroke = 0.9
	end
end

Theme.TextSize = {
	Tiny = 12,
	Small = 14,
	Body = 16,
	Large = 20,
	Title = 30,
	Hero = 64,
}

return Theme
