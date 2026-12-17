--[[
	==================== WALKER SENTINELY ====================
	ARQUIVO: Components (ModuleScript)
	LOCAL NO EXPLORER: StarterPlayer > StarterPlayerScripts > Client > UI > Components
	O QUE FAZ: Peças de interface reutilizáveis, todas no mesmo estilo:
	  Texto, Botão de menu, Botão, Painel, Janela (modal), Slider, Chave liga/desliga,
	  Seletor de opções, Tecla, Campo de texto, Lista com rolagem, Abas, Chip.
	  Funciona com mouse, toque (celular) e controle.
	INSTRUÇÕES PARA O ROBLOX ASSISTANT:
	  - Não crie interfaces no StarterGui manualmente: todas as telas são criadas por código.
]]

local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local SoundService = game:GetService("SoundService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Theme = require(script.Parent.Theme)
local Assets = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Assets"))

local C = {}

local FAST = TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local MED = TweenInfo.new(0.32, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
C.FAST = FAST
C.MED = MED

function C.tween(inst: Instance, info: TweenInfo, props: { [string]: any })
	local t = TweenService:Create(inst, info, props)
	t:Play()
	return t
end

function C.new(className: string, props: { [string]: any }?, children: { Instance }?): any
	local inst = Instance.new(className)
	if props then
		for k, v in props do
			if k ~= "Parent" then
				(inst :: any)[k] = v
			end
		end
	end
	if children then
		for _, c in children do
			c.Parent = inst
		end
	end
	if props and props.Parent then
		inst.Parent = props.Parent
	end
	return inst
end

function C.corner(r: number?): UICorner
	return C.new("UICorner", { CornerRadius = UDim.new(0, r or 6) })
end

function C.stroke(transparency: number?, color: Color3?): UIStroke
	local s = C.new("UIStroke", {
		Color = color or Theme.Colors.Stroke,
		Transparency = transparency or Theme.Transparency.Stroke,
		Thickness = 1,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	})
	s:SetAttribute("ThemeStroke", color == nil)
	return s
end

function C.padding(all: number, horizontal: number?): UIPadding
	local h = horizontal or all
	return C.new("UIPadding", {
		PaddingTop = UDim.new(0, all),
		PaddingBottom = UDim.new(0, all),
		PaddingLeft = UDim.new(0, h),
		PaddingRight = UDim.new(0, h),
	})
end

function C.list(spacing: number?, horizontal: boolean?, align: Enum.HorizontalAlignment?): UIListLayout
	return C.new("UIListLayout", {
		Padding = UDim.new(0, spacing or 8),
		FillDirection = if horizontal then Enum.FillDirection.Horizontal else Enum.FillDirection.Vertical,
		SortOrder = Enum.SortOrder.LayoutOrder,
		HorizontalAlignment = align or Enum.HorizontalAlignment.Left,
		VerticalAlignment = if horizontal then Enum.VerticalAlignment.Center else Enum.VerticalAlignment.Top,
	})
end

function C.playUI(name: string)
	local id = Assets.Sound(name)
	if id then
		local s = Instance.new("Sound")
		s.SoundId = id
		s.Volume = 0.5
		s.SoundGroup = SoundService:FindFirstChild("UI") :: SoundGroup?
		s.Parent = SoundService
		s:Play()
		s.Ended:Once(function()
			s:Destroy()
		end)
	end
end

-- Texto com o tema (atualiza fonte quando o jogador troca nas Configurações)
function C.Text(props: { [string]: any }): TextLabel
	local weight = props.Weight or Enum.FontWeight.Medium
	props.Weight = nil
	local muted = props.Muted
	props.Muted = nil
	local t = C.new("TextLabel", {
		BackgroundTransparency = 1,
		FontFace = Theme.Font(weight),
		TextColor3 = if muted then Theme.Colors.Muted else Theme.Colors.Text,
		TextSize = Theme.TextSize.Body,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextWrapped = true,
		RichText = true,
		Size = UDim2.new(1, 0, 0, 20),
	})
	t:SetAttribute("Weight", weight.Name)
	if muted then
		t:SetAttribute("MutedText", true)
	end
	for k, v in props do
		if k ~= "Parent" then
			(t :: any)[k] = v
		end
	end
	if props.Parent then
		t.Parent = props.Parent
	end
	return t
end

function C.Panel(props: { [string]: any }?): Frame
	local f = C.new("Frame", {
		BackgroundColor3 = Theme.Colors.Panel,
		BackgroundTransparency = Theme.Transparency.Panel,
		BorderSizePixel = 0,
	}, { C.corner(8), C.stroke() })
	f:SetAttribute("ThemePanel", true)
	if props then
		for k, v in props do
			if k ~= "Parent" then
				(f :: any)[k] = v
			end
		end
		if props.Parent then
			f.Parent = props.Parent
		end
	end
	return f
end

-- Botão grande do menu principal (texto + barra de destaque ao passar o mouse)
function C.MenuButton(text: string, sub: string?, onClick: () -> ()): TextButton
	local b = C.new("TextButton", {
		AutoButtonColor = false,
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, if sub then 54 else 44),
		Text = "",
		Selectable = true,
	})
	local bar = C.new("Frame", {
		Name = "Bar",
		BackgroundColor3 = Theme.Colors.Accent,
		BorderSizePixel = 0,
		Size = UDim2.new(0, 2, 0, 0),
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 0, 0.5, 0),
		Parent = b,
	})
	local label = C.Text({
		Text = text,
		Weight = Enum.FontWeight.SemiBold,
		TextSize = 22,
		Size = UDim2.new(1, -20, 0, 26),
		Position = UDim2.fromOffset(16, if sub then 4 else 9),
		TextWrapped = false,
		Parent = b,
	})
	local subLabel
	if sub then
		subLabel = C.Text({
			Text = sub,
			Muted = true,
			TextSize = Theme.TextSize.Tiny,
			Size = UDim2.new(1, -20, 0, 16),
			Position = UDim2.fromOffset(16, 32),
			TextTransparency = 0.4,
			Parent = b,
		})
	end
	local function hover(on: boolean)
		C.tween(bar, FAST, { Size = UDim2.new(0, 2, 0, if on then 30 else 0) })
		C.tween(label, FAST, { Position = UDim2.fromOffset(if on then 24 else 16, if sub then 4 else 9), TextColor3 = if on then Theme.Colors.Accent else Theme.Colors.Text })
		if subLabel then
			C.tween(subLabel, FAST, { Position = UDim2.fromOffset(if on then 24 else 16, 32), TextTransparency = if on then 0 else 0.4 })
		end
		if on then
			C.playUI("UIHover")
		end
	end
	b.MouseEnter:Connect(function()
		hover(true)
	end)
	b.MouseLeave:Connect(function()
		hover(false)
	end)
	b.SelectionGained:Connect(function()
		hover(true)
	end)
	b.SelectionLost:Connect(function()
		hover(false)
	end)
	b.Activated:Connect(function()
		C.playUI("UIClick")
		onClick()
	end)
	return b
end

-- Botão padrão. style: "primary" | "ghost" | "danger"
function C.Button(text: string, style: string?, onClick: (() -> ())?, props: { [string]: any }?): TextButton
	style = style or "ghost"
	local bgColor = if style == "primary" then Theme.Colors.Accent elseif style == "danger" then Theme.Colors.Danger else Theme.Colors.PanelAlt
	local textColor = if style == "primary" then Color3.fromRGB(20, 16, 10) else Theme.Colors.Text
	local b = C.new("TextButton", {
		AutoButtonColor = false,
		BackgroundColor3 = bgColor,
		BackgroundTransparency = if style == "ghost" then 0.1 else 0,
		Size = UDim2.fromOffset(160, 40),
		FontFace = Theme.Font(Enum.FontWeight.SemiBold),
		Text = text,
		TextColor3 = textColor,
		TextSize = Theme.TextSize.Small + 1,
		Selectable = true,
	}, { C.corner(6) })
	b:SetAttribute("Weight", "SemiBold")
	if style == "ghost" then
		C.stroke().Parent = b
	end
	local base = bgColor
	b.MouseEnter:Connect(function()
		C.tween(b, FAST, { BackgroundColor3 = if style == "ghost" then Theme.Colors.PanelHover else base:Lerp(Color3.new(1, 1, 1), 0.12) })
	end)
	b.MouseLeave:Connect(function()
		C.tween(b, FAST, { BackgroundColor3 = base })
	end)
	b.Activated:Connect(function()
		C.playUI("UIClick")
		if onClick and b:GetAttribute("Disabled") ~= true then
			onClick()
		end
	end)
	if props then
		for k, v in props do
			if k ~= "Parent" then
				(b :: any)[k] = v
			end
		end
		if props.Parent then
			b.Parent = props.Parent
		end
	end
	return b
end

function C.SetDisabled(b: GuiButton, disabled: boolean)
	b:SetAttribute("Disabled", disabled)
	b.BackgroundTransparency = if disabled then 0.6 else 0
	if b:IsA("TextButton") then
		b.TextTransparency = if disabled then 0.5 else 0
	end
end

function C.Chip(text: string, color: Color3?): Frame
	local f = C.new("Frame", {
		BackgroundColor3 = color or Theme.Colors.PanelAlt,
		BackgroundTransparency = 0.82,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 22),
	}, { C.corner(11), C.padding(0, 10) })
	C.Text({
		Text = text,
		TextColor3 = color or Theme.Colors.Text,
		TextSize = Theme.TextSize.Tiny,
		Weight = Enum.FontWeight.SemiBold,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromScale(0, 1),
		TextWrapped = false,
		Parent = f,
	})
	return f
end

function C.Scroll(props: { [string]: any }?): ScrollingFrame
	local s = C.new("ScrollingFrame", {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 3,
		ScrollBarImageColor3 = Theme.Colors.Muted,
		ScrollBarImageTransparency = 0.4,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		Size = UDim2.fromScale(1, 1),
	})
	if props then
		for k, v in props do
			if k ~= "Parent" then
				(s :: any)[k] = v
			end
		end
		if props.Parent then
			s.Parent = props.Parent
		end
	end
	return s
end

function C.TextInput(placeholder: string, props: { [string]: any }?): TextBox
	local box = C.new("TextBox", {
		BackgroundColor3 = Theme.Colors.PanelAlt,
		BackgroundTransparency = 0,
		Size = UDim2.new(1, 0, 0, 38),
		FontFace = Theme.Font(),
		PlaceholderText = placeholder,
		PlaceholderColor3 = Theme.Colors.Muted,
		Text = "",
		TextColor3 = Theme.Colors.Text,
		TextSize = Theme.TextSize.Small + 1,
		TextXAlignment = Enum.TextXAlignment.Left,
		ClearTextOnFocus = false,
	}, { C.corner(6), C.padding(0, 12) })
	local st = C.stroke()
	st.Parent = box
	box.Focused:Connect(function()
		C.tween(st, FAST, { Color = Theme.Colors.Accent, Transparency = 0.3 })
	end)
	box.FocusLost:Connect(function()
		C.tween(st, FAST, { Color = Theme.Colors.Stroke, Transparency = Theme.Transparency.Stroke })
	end)
	if props then
		for k, v in props do
			if k ~= "Parent" then
				(box :: any)[k] = v
			end
		end
		if props.Parent then
			box.Parent = props.Parent
		end
	end
	return box
end

-- Linha de configuração: rótulo à esquerda, controle à direita
local function row(label: string, hint: string?): (Frame, Frame)
	local f = C.new("Frame", {
		BackgroundColor3 = Theme.Colors.PanelAlt,
		BackgroundTransparency = 0.5,
		Size = UDim2.new(1, 0, 0, if hint then 62 else 46),
	}, { C.corner(6) })
	C.Text({
		Text = label,
		Weight = Enum.FontWeight.SemiBold,
		TextSize = Theme.TextSize.Small + 1,
		Size = UDim2.new(0.55, -16, 0, 20),
		Position = UDim2.fromOffset(14, if hint then 9 else 13),
		TextWrapped = false,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Parent = f,
	})
	if hint then
		C.Text({
			Text = hint,
			Muted = true,
			TextSize = Theme.TextSize.Tiny,
			Size = UDim2.new(0.55, -16, 0, 30),
			Position = UDim2.fromOffset(14, 29),
			TextYAlignment = Enum.TextYAlignment.Top,
			Parent = f,
		})
	end
	local control = C.new("Frame", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -14, 0.5, 0),
		Size = UDim2.new(0.42, 0, 0, 30),
		Parent = f,
	})
	return f, control
end

function C.Toggle(label: string, hint: string?, value: boolean, onChange: (boolean) -> ()): Frame
	local f, control = row(label, hint)
	local track = C.new("TextButton", {
		AutoButtonColor = false,
		Text = "",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, 0, 0.5, 0),
		Size = UDim2.fromOffset(46, 24),
		BackgroundColor3 = Theme.Colors.PanelHover,
		Parent = control,
	}, { C.corner(12) })
	local knob = C.new("Frame", {
		Size = UDim2.fromOffset(18, 18),
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 3, 0.5, 0),
		BackgroundColor3 = Theme.Colors.Text,
		Parent = track,
	}, { C.corner(9) })
	local state = value
	local function render()
		C.tween(track, FAST, { BackgroundColor3 = if state then Theme.Colors.Accent else Theme.Colors.PanelHover })
		C.tween(knob, FAST, { Position = UDim2.new(0, if state then 25 else 3, 0.5, 0) })
	end
	render()
	track.Activated:Connect(function()
		state = not state
		C.playUI("UIClick")
		render()
		onChange(state)
	end)
	f:SetAttribute("Kind", "toggle")
	return f
end

function C.Slider(label: string, hint: string?, min: number, max: number, step: number, value: number, suffix: string?, onChange: (number) -> ()): Frame
	local f, control = row(label, hint)
	local valueLabel = C.Text({
		Text = tostring(value) .. (suffix or ""),
		TextXAlignment = Enum.TextXAlignment.Right,
		TextSize = Theme.TextSize.Small,
		Size = UDim2.fromOffset(52, 20),
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, 0, 0.5, 0),
		TextWrapped = false,
		Parent = control,
	})
	local track = C.new("TextButton", {
		AutoButtonColor = false,
		Text = "",
		BackgroundColor3 = Theme.Colors.PanelHover,
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 0, 0.5, 0),
		Size = UDim2.new(1, -64, 0, 4),
		Parent = control,
	}, { C.corner(2) })
	local hit = C.new("TextButton", { -- área de toque maior (celular)
		BackgroundTransparency = 1,
		Text = "",
		Size = UDim2.new(1, 0, 0, 30),
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 0, 0.5, 0),
		Parent = track,
	})
	local fill = C.new("Frame", {
		BackgroundColor3 = Theme.Colors.Accent,
		Size = UDim2.fromScale(0, 1),
		BorderSizePixel = 0,
		Parent = track,
	}, { C.corner(2) })
	local knob = C.new("Frame", {
		Size = UDim2.fromOffset(14, 14),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0, 0.5),
		BackgroundColor3 = Theme.Colors.Text,
		Parent = track,
	}, { C.corner(7) })
	local current = value
	local function render()
		local a = (current - min) / (max - min)
		fill.Size = UDim2.fromScale(a, 1)
		knob.Position = UDim2.fromScale(a, 0.5)
		valueLabel.Text = tostring(current) .. (suffix or "")
	end
	render()
	local dragging = false
	local function setFromX(x: number)
		local a = math.clamp((x - track.AbsolutePosition.X) / track.AbsoluteSize.X, 0, 1)
		local v = min + a * (max - min)
		v = math.floor(v / step + 0.5) * step
		v = math.clamp(v, min, max)
		if math.abs(v - current) > 1e-6 then
			current = v
			render()
			onChange(current)
		end
	end
	hit.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			setFromX(input.Position.X)
		end
	end)
	UserInputService.InputChanged:Connect(function(input)
		if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			setFromX(input.Position.X)
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = false
		end
	end)
	-- controle/teclado: setas
	f:SetAttribute("Kind", "slider")
	return f
end

-- Seletor "< opção >"
function C.Choice(label: string, hint: string?, options: { string }, value: string, onChange: (string) -> ()): Frame
	local f, control = row(label, hint)
	local idx = table.find(options, value) or 1
	local function arrow(t: string, x: number, anchor: number)
		return C.new("TextButton", {
			AutoButtonColor = false,
			Text = t,
			FontFace = Theme.Font(Enum.FontWeight.Bold),
			TextColor3 = Theme.Colors.Muted,
			TextSize = 18,
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(anchor, 0.5),
			Position = UDim2.new(x, 0, 0.5, 0),
			Size = UDim2.fromOffset(28, 28),
			Parent = control,
		})
	end
	local left = arrow("‹", 0, 0)
	local right = arrow("›", 1, 1)
	local valueLabel = C.Text({
		Text = options[idx],
		TextXAlignment = Enum.TextXAlignment.Center,
		TextSize = Theme.TextSize.Small + 1,
		Weight = Enum.FontWeight.SemiBold,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(1, -60, 0, 20),
		TextWrapped = false,
		Parent = control,
	})
	local function go(d: number)
		idx = ((idx - 1 + d) % #options) + 1
		valueLabel.Text = options[idx]
		C.playUI("UIClick")
		onChange(options[idx])
	end
	left.Activated:Connect(function()
		go(-1)
	end)
	right.Activated:Connect(function()
		go(1)
	end)
	f:SetAttribute("Kind", "choice")
	return f
end

-- Trocar tecla
function C.KeyBind(label: string, hint: string?, value: string, onChange: (string) -> ()): Frame
	local f, control = row(label, hint)
	local b = C.Button(value, "ghost", nil, {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, 0, 0.5, 0),
		Size = UDim2.fromOffset(140, 30),
		Parent = control,
	})
	local listening = false
	b.Activated:Connect(function()
		if listening then
			return
		end
		listening = true
		b.Text = "Aperte uma tecla..."
		local conn
		conn = UserInputService.InputBegan:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.Keyboard then
				conn:Disconnect()
				listening = false
				if input.KeyCode == Enum.KeyCode.Escape then
					b.Text = value
					return
				end
				value = input.KeyCode.Name
				b.Text = value
				onChange(value)
			end
		end)
	end)
	f:SetAttribute("Kind", "key")
	return f
end

-- Abas horizontais
function C.Tabs(names: { string }, onSelect: (string) -> (), props: { [string]: any }?): Frame
	local bar = C.new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 36),
	}, { C.list(6, true) })
	local buttons = {}
	local function select(name: string)
		for n, b in buttons do
			local on = n == name
			C.tween(b, FAST, {
				BackgroundTransparency = if on then 0 else 1,
				TextColor3 = if on then Color3.fromRGB(20, 16, 10) else Theme.Colors.Muted,
			})
		end
		onSelect(name)
	end
	for i, n in names do
		local b = C.new("TextButton", {
			AutoButtonColor = false,
			Text = n,
			LayoutOrder = i,
			FontFace = Theme.Font(Enum.FontWeight.SemiBold),
			TextSize = Theme.TextSize.Small,
			TextColor3 = Theme.Colors.Muted,
			BackgroundColor3 = Theme.Colors.Accent,
			BackgroundTransparency = 1,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromOffset(0, 30),
			Parent = bar,
		}, { C.corner(15), C.padding(0, 14) })
		b:SetAttribute("Weight", "SemiBold")
		buttons[n] = b
		b.Activated:Connect(function()
			C.playUI("UIClick")
			select(n)
		end)
	end
	;(bar :: any):SetAttribute("Tabs", true)
	if props then
		for k, v in props do
			if k ~= "Parent" then
				(bar :: any)[k] = v
			end
		end
		if props.Parent then
			bar.Parent = props.Parent
		end
	end
	task.defer(select, names[1])
	return bar
end

--[[
	Janela modal centralizada com título e botão fechar.
	Retorna { Root, Body, Open(), Close(), Title }
]]
function C.Modal(parent: Instance, title: string, subtitle: string?, size: Vector2): any
	local overlay = C.new("TextButton", {
		Name = "Modal_" .. title,
		AutoButtonColor = false,
		Text = "",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 1,
		Visible = false,
		ZIndex = 20,
		Parent = parent,
	})
	local win = C.Panel({
		Name = "Window",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.53),
		Size = UDim2.fromOffset(size.X, size.Y),
		Parent = overlay,
	})
	C.new("UISizeConstraint", { MaxSize = Vector2.new(size.X, size.Y) }).Parent = win
	local header = C.new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 64),
		Parent = win,
	})
	local titleLabel = C.Text({
		Text = title,
		Weight = Enum.FontWeight.Bold,
		TextSize = 24,
		Size = UDim2.new(1, -80, 0, 28),
		Position = UDim2.fromOffset(24, if subtitle then 12 else 18),
		TextWrapped = false,
		Parent = header,
	})
	if subtitle then
		C.Text({
			Text = subtitle,
			Muted = true,
			TextSize = Theme.TextSize.Small - 1,
			Size = UDim2.new(1, -80, 0, 18),
			Position = UDim2.fromOffset(24, 40),
			TextWrapped = false,
			Parent = header,
		})
	end
	local close = C.new("TextButton", {
		AutoButtonColor = false,
		Text = "✕",
		FontFace = Theme.Font(Enum.FontWeight.Bold),
		TextColor3 = Theme.Colors.Muted,
		TextSize = 18,
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -14, 0, 14),
		Size = UDim2.fromOffset(36, 36),
		Parent = header,
	})
	C.new("Frame", {
		BackgroundColor3 = Theme.Colors.Stroke,
		BackgroundTransparency = 0.92,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(24, 64),
		Size = UDim2.new(1, -48, 0, 1),
		Parent = win,
	})
	local body = C.new("Frame", {
		Name = "Body",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(24, 80),
		Size = UDim2.new(1, -48, 1, -100),
		Parent = win,
	})

	local modal = { Root = overlay, Window = win, Body = body, Title = titleLabel, IsOpen = false, OnClose = nil :: (() -> ())? }
	function modal.Open()
		modal.IsOpen = true
		overlay.Visible = true
		overlay.BackgroundTransparency = 1
		win.Position = UDim2.fromScale(0.5, 0.56)
		C.tween(overlay, MED, { BackgroundTransparency = Theme.Transparency.Overlay })
		C.tween(win, MED, { Position = UDim2.fromScale(0.5, 0.5) })
	end
	function modal.Close()
		if not modal.IsOpen then
			return
		end
		modal.IsOpen = false
		C.tween(overlay, FAST, { BackgroundTransparency = 1 })
		local t = C.tween(win, FAST, { Position = UDim2.fromScale(0.5, 0.54) })
		t.Completed:Once(function()
			if not modal.IsOpen then
				overlay.Visible = false
			end
		end)
		if modal.OnClose then
			modal.OnClose()
		end
	end
	close.Activated:Connect(function()
		C.playUI("UIClick")
		modal.Close()
	end)
	return modal
end

-- Reaplica fonte e cores (usado quando o jogador muda acessibilidade)
function C.Refresh(root: Instance)
	for _, d in root:GetDescendants() do
		if d:IsA("TextLabel") or d:IsA("TextButton") or d:IsA("TextBox") then
			local w = d:GetAttribute("Weight")
			local weight = if w then (Enum.FontWeight :: any)[w] else Enum.FontWeight.Medium
			d.FontFace = Theme.Font(weight)
			if d:GetAttribute("MutedText") then
				d.TextColor3 = Theme.Colors.Muted
			end
		elseif d:IsA("UIStroke") and d:GetAttribute("ThemeStroke") then
			d.Transparency = Theme.Transparency.Stroke
		elseif d:IsA("Frame") and d:GetAttribute("ThemePanel") then
			d.BackgroundTransparency = Theme.Transparency.Panel
		end
	end
end

return C
