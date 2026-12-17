--[[
	==================== WALKER SENTINELY ====================
	ARQUIVO: SettingsMenu (ModuleScript)
	LOCAL NO EXPLORER: StarterPlayer > StarterPlayerScripts > Client > UI > SettingsMenu
	O QUE FAZ: Janela "CONFIGURAÇÕES", gerada automaticamente a partir do
	  ReplicatedStorage > Shared > SettingsSchema. Categorias: Acessibilidade, Vídeo,
	  Áudio, Controles. Salva sozinho (no DataStore) e aplica na hora.
	  Botão "Restaurar padrão".
	INSTRUÇÕES PARA O ROBLOX ASSISTANT:
	  - Não precisa editar este arquivo para adicionar opções: edite o SettingsSchema.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local SettingsSchema = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("SettingsSchema"))

local Theme = require(script.Parent.Theme)
local C = require(script.Parent.Components)

local SettingsMenu = {}
local Deps: any
local modal: any
local content: ScrollingFrame
local currentCategory = SettingsSchema.Schema[1].Category

local function render()
	for _, ch in content:GetChildren() do
		if ch:IsA("Frame") then
			ch:Destroy()
		end
	end
	local S = Deps.Settings
	for _, cat in SettingsSchema.Schema do
		if cat.Category ~= currentCategory then
			continue
		end
		for i, item in cat.Items do
			local value = S.Get(item.Id)
			local row
			if item.Kind == "toggle" then
				row = C.Toggle(item.Label, item.Hint, value, function(v)
					S.Set(item.Id, v)
				end)
			elseif item.Kind == "slider" then
				row = C.Slider(item.Label, item.Hint, item.Min, item.Max, item.Step, value, item.Suffix, function(v)
					S.Set(item.Id, v)
				end)
			elseif item.Kind == "choice" then
				row = C.Choice(item.Label, item.Hint, item.Options, value, function(v)
					S.Set(item.Id, v)
				end)
			elseif item.Kind == "key" then
				row = C.KeyBind(item.Label, item.Hint, value, function(v)
					S.Set(item.Id, v)
				end)
			end
			if row then
				row.LayoutOrder = i
				row.Size = UDim2.new(1, -8, 0, row.Size.Y.Offset)
				row.Parent = content
			end
		end
	end
end

function SettingsMenu.Open()
	render()
	modal.Open()
end

function SettingsMenu.Init(gui: ScreenGui, deps)
	Deps = deps
	modal = C.Modal(gui, "CONFIGURAÇÕES", "Salvo automaticamente", Vector2.new(860, 620))
	modal.Window.Size = UDim2.new(0.92, 0, 0.88, 0)
	local body = modal.Body

	local side = C.new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(0, 190, 1, 0),
		Parent = body,
	}, { C.list(4) })
	local catButtons = {}
	local function select(name: string)
		currentCategory = name
		for n, b in catButtons do
			local on = n == name
			C.tween(b, C.FAST, { BackgroundTransparency = if on then 0.6 else 1, TextColor3 = if on then Theme.Colors.Accent else Theme.Colors.Text })
		end
		render()
	end
	for i, cat in SettingsSchema.Schema do
		local b = C.new("TextButton", {
			AutoButtonColor = false,
			Text = "   " .. cat.Icon .. "   " .. cat.Category,
			TextXAlignment = Enum.TextXAlignment.Left,
			FontFace = Theme.Font(Enum.FontWeight.SemiBold),
			TextSize = Theme.TextSize.Body,
			TextColor3 = Theme.Colors.Text,
			BackgroundColor3 = Theme.Colors.PanelHover,
			BackgroundTransparency = 1,
			Size = UDim2.new(1, -10, 0, 42),
			LayoutOrder = i,
			Parent = side,
		}, { C.corner(6) })
		b:SetAttribute("Weight", "SemiBold")
		catButtons[cat.Category] = b
		b.Activated:Connect(function()
			C.playUI("UIClick")
			select(cat.Category)
		end)
	end
	local reset = C.Button("Restaurar padrão", "ghost", function()
		Deps.Settings.ResetAll()
		render()
		Deps.Notifications.Show("Configurações restauradas.", "ok")
	end, {
		Size = UDim2.new(1, -10, 0, 38),
		LayoutOrder = 99,
		Parent = side,
	})
	reset.TextSize = Theme.TextSize.Small

	content = C.Scroll({
		Position = UDim2.fromOffset(204, 0),
		Size = UDim2.new(1, -204, 1, 0),
		Parent = body,
	})
	C.list(6).Parent = content
	task.defer(select, currentCategory)
end

return SettingsMenu
