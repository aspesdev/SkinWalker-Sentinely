--[[
	==================== WALKER SENTINELY ====================
	ARQUIVO: CreditsMenu (ModuleScript)
	LOCAL NO EXPLORER: StarterPlayer > StarterPlayerScripts > Client > UI > CreditsMenu
	O QUE FAZ: Janela "CRÉDITOS" com cartões: Criador no centro (maior, em destaque),
	  Sub Criador e Mapper Maker dos lados. Cada cartão mostra a foto do avatar
	  (carregada pelo UserId), o cargo, o nome e uma descrição.
	INSTRUÇÕES PARA O ROBLOX ASSISTANT:
	  - Para trocar nomes/fotos, edite ReplicatedStorage > Shared > Credits
	    (UserId = número do perfil Roblox de cada pessoa).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Credits = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Credits"))
local Config = require(ReplicatedStorage.Shared.Config)
local Util = require(ReplicatedStorage.Shared.Util)

local Theme = require(script.Parent.Theme)
local C = require(script.Parent.Components)

local CreditsMenu = {}
local modal: any

local function card(entry: any, featured: boolean, order: number): Frame
	local accent = Util.Color(entry.Accent or { 232, 176, 74 })
	local f = C.Panel({
		Size = UDim2.new(if featured then 0.36 else 0.3, 0, if featured then 1 else 0.88, 0),
		LayoutOrder = order,
		BackgroundColor3 = Theme.Colors.PanelAlt,
	})
	local top = C.new("Frame", {
		BackgroundColor3 = accent,
		BackgroundTransparency = 0.85,
		Size = UDim2.new(1, 0, 0.42, 0),
		Parent = f,
	}, { C.corner(8) })
	C.new("UIGradient", { Rotation = 90, Transparency = NumberSequence.new(0, 1) }).Parent = top
	local size = if featured then 120 else 92
	local avatar = C.new("ImageLabel", {
		BackgroundColor3 = Theme.Colors.Panel,
		Image = string.format("rbxthumb://type=AvatarHeadShot&id=%d&w=420&h=420", entry.UserId or 1),
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, if featured then 34 else 30),
		Size = UDim2.fromOffset(size, size),
		Parent = f,
	}, { C.corner(size // 2) })
	C.stroke(0.2, accent).Parent = avatar
	local y = (if featured then 34 else 30) + size + 16
	C.Text({
		Text = string.upper(entry.Role),
		TextColor3 = accent,
		Weight = Enum.FontWeight.Bold,
		TextSize = Theme.TextSize.Tiny + 1,
		TextXAlignment = Enum.TextXAlignment.Center,
		Position = UDim2.fromOffset(0, y),
		Size = UDim2.new(1, 0, 0, 16),
		Parent = f,
	})
	C.Text({
		Text = entry.Name,
		Weight = Enum.FontWeight.Bold,
		TextSize = if featured then 24 else 20,
		TextXAlignment = Enum.TextXAlignment.Center,
		Position = UDim2.fromOffset(0, y + 20),
		Size = UDim2.new(1, 0, 0, 28),
		Parent = f,
	})
	C.Text({
		Text = entry.Description or "",
		Muted = true,
		TextSize = Theme.TextSize.Small,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextYAlignment = Enum.TextYAlignment.Top,
		Position = UDim2.new(0, 18, 0, y + 54),
		Size = UDim2.new(1, -36, 0, 60),
		Parent = f,
	})
	return f
end

function CreditsMenu.Open()
	modal.Open()
end

function CreditsMenu.Init(gui: ScreenGui, _deps)
	modal = C.Modal(gui, "CRÉDITOS", "Quem fez " .. Config.GameName, Vector2.new(880, 520))
	modal.Window.Size = UDim2.new(0.92, 0, 0.8, 0)
	local row = C.new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 1, -30),
		Parent = modal.Body,
	})
	local layout = C.list(16, true, Enum.HorizontalAlignment.Center)
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.Parent = row
	-- ordem visual: Sub Criador | Criador (destaque) | Mapper Maker
	local creator, others = nil, {}
	for _, e in Credits do
		if e.Role == "Criador" and not creator then
			creator = e
		else
			table.insert(others, e)
		end
	end
	if others[1] then
		card(others[1], false, 1).Parent = row
	end
	if creator then
		card(creator, true, 2).Parent = row
	end
	for i = 2, #others do
		card(others[i], false, i + 1).Parent = row
	end
	C.Text({
		Text = "Obrigado por jogar. Use fones de ouvido.",
		Muted = true,
		TextSize = Theme.TextSize.Tiny,
		TextXAlignment = Enum.TextXAlignment.Center,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, 18),
		Parent = modal.Body,
	})
end

return CreditsMenu
