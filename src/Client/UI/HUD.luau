--[[
	==================== WALKER SENTINELY ====================
	ARQUIVO: HUD (ModuleScript)
	LOCAL NO EXPLORER: StarterPlayer > StarterPlayerScripts > Client > UI > HUD
	O QUE FAZ: Interface DURANTE a partida (minimalista para não tirar o medo):
	  - Topo: "CORPOS 3/10", tempo restante e o próximo passo (objetivo).
	  - Canto inferior esquerdo: TECLAS NA TELA, sempre visíveis, incluindo o aviso
	    "[Alt] Mouse PRESO / LIVRE" (tecla configurável).
	  - Microfone: indicador "Voice obrigatório" + nível da sua voz.
	  - Barra de stamina (correr) e bateria da lanterna (modos difíceis).
	  - Mira (ponto, cruz, círculo ou nenhuma) e contador de FPS opcional.
	  - Prompts de interação próprios ("[E] Abrir", "Segure [E] Carregar corpo").
	  - Morte: modo espectador (trocar de jogador). Fim: vitória/derrota e volta ao lobby.
	  - Esconde a lista de jogadores do Roblox (para ninguém contar quantos são).
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local UserInputService = game:GetService("UserInputService")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared.Remotes)
local Util = require(Shared.Util)
local Config = require(Shared.Config)

local Theme = require(script.Parent.Theme)
local C = require(script.Parent.Components)

local player = Players.LocalPlayer

local HUD = {}
local Deps: any
local root: Frame
local refs: any = {}
local lastState: any = nil

local function keyName(id: string): string
	local k = Deps.Settings.Get(id) or "?"
	local pretty = {
		LeftAlt = "Alt",
		RightAlt = "Alt Dir.",
		LeftShift = "Shift",
		RightShift = "Shift Dir.",
		LeftControl = "Ctrl",
		RightControl = "Ctrl Dir.",
	}
	return pretty[k] or k
end

local function keyRow(parent: Instance, order: number): (TextLabel, TextLabel)
	local row = C.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 24), LayoutOrder = order, Parent = parent })
	local key = C.new("TextLabel", {
		BackgroundColor3 = Theme.Colors.PanelAlt,
		BackgroundTransparency = 0.2,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(26, 22),
		FontFace = Theme.Font(Enum.FontWeight.Bold),
		TextSize = 12,
		TextColor3 = Theme.Colors.Text,
		Text = "",
		Parent = row,
	}, { C.corner(4), C.padding(0, 7) })
	key:SetAttribute("Weight", "Bold")
	local label = C.Text({
		Text = "",
		TextSize = 13,
		Position = UDim2.fromOffset(0, 0),
		Size = UDim2.new(1, 0, 1, 0),
		TextWrapped = false,
		Parent = row,
	})
	key:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		label.Position = UDim2.fromOffset(key.AbsoluteSize.X + 10, 0)
	end)
	return key, label
end

local function updateKeys()
	if not refs.Keys then
		return
	end
	local touch = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
	refs.KeysPanel.Visible = not touch
	local free = Deps.Camera.MouseFree
	refs.Keys.Mouse[1].Text = keyName("KeyToggleMouse")
	refs.Keys.Mouse[2].Text = if free then '<font color="#E8B04A"><b>Mouse LIVRE</b></font> — aperte para travar' else "Mouse travado — aperte para liberar"
	refs.Keys.Light[1].Text = keyName("KeyFlashlight")
	refs.Keys.Light[2].Text = "Lanterna"
	refs.Keys.Sprint[1].Text = keyName("KeySprint")
	refs.Keys.Sprint[2].Text = if Deps.Settings.Get("SprintMode") == "Alternar" then "Correr (alternar)" else "Correr (segurar)"
	refs.Keys.Use[1].Text = "E"
	refs.Keys.Use[2].Text = "Interagir / carregar corpo"
	refs.Keys.Drop[1].Text = keyName("KeyDropBody")
	refs.Keys.Drop[2].Text = "Soltar corpo"
	refs.MouseBanner.Visible = free and Deps.Camera.Mode == "Play"
end

local function crosshair()
	local ch = refs.Crosshair :: Frame
	ch:ClearAllChildren()
	local style = Deps.Settings.Get("Crosshair")
	local size = Deps.Settings.Get("CrosshairSize")
	if style == "Nenhuma" then
		return
	end
	if style == "Ponto" then
		C.new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(size, size), BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.25, Parent = ch }, { C.corner(size) })
	elseif style == "Cruz" then
		for _, s in { Vector2.new(size * 3, 2), Vector2.new(2, size * 3) } do
			C.new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(s.X, s.Y), BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.25, BorderSizePixel = 0, Parent = ch })
		end
	else
		local ring = C.new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(size * 3, size * 3), BackgroundTransparency = 1, Parent = ch }, { C.corner(size * 3) })
		C.stroke(0.25, Color3.new(1, 1, 1)).Parent = ring
	end
end

local function objectiveText(s: any): string
	if not s.IsAlive then
		return "Você morreu. Assista os outros."
	end
	if s.Carrying then
		return "Leve o corpo até a VAN DO IML, perto do portão."
	end
	if s.Delivered >= s.Required then
		return "Todos os corpos foram recolhidos."
	end
	return "Procure corpos DENTRO dos apartamentos."
end

local function onState(s: any)
	lastState = s
	if not root.Visible then
		return
	end
	refs.Bodies.Text = string.format("CORPOS  <b>%d</b>/%d", s.Delivered, s.Required)
	refs.Time.Text = Util.FormatTime(s.TimeLeft)
	refs.Objective.Text = objectiveText(s)
	refs.Objective.Visible = Deps.Settings.Get("ObjectiveMarker")
	refs.StaminaFill.Size = UDim2.fromScale(math.clamp(s.Stamina, 0, 1), 1)
	refs.Stamina.Visible = s.Stamina < 0.99
	refs.Battery.Visible = s.BatteryEnabled
	refs.BatteryFill.Size = UDim2.fromScale(math.clamp(s.Battery / 100, 0, 1), 1)
	refs.BatteryFill.BackgroundColor3 = if s.Battery < 15 then Theme.Colors.Danger else Theme.Colors.Accent
	Deps.Input.SetCarrying(s.Carrying)
end

-- ===================== prompts =====================

local function setupPrompts()
	ProximityPromptService.PromptShown:Connect(function(prompt, inputType)
		if prompt.Style ~= Enum.ProximityPromptStyle.Custom then
			return
		end
		local bb = C.new("BillboardGui", {
			Name = "WS_Prompt",
			AlwaysOnTop = true,
			Size = UDim2.fromOffset(240, 48),
			StudsOffset = Vector3.new(0, 1.5, 0),
			Adornee = prompt.Parent,
			Parent = player:WaitForChild("PlayerGui"),
		})
		local touch = inputType == Enum.ProximityPromptInputType.Touch
		local btn = C.new("TextButton", {
			AutoButtonColor = false,
			BackgroundColor3 = Theme.Colors.Panel,
			BackgroundTransparency = 0.15,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromOffset(0, 40),
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Text = "",
			Parent = bb,
		}, { C.corner(20), C.padding(0, 6) })
		C.stroke(0.85).Parent = btn
		local layout = C.list(8, true)
		layout.Parent = btn
		local key = C.new("TextLabel", {
			BackgroundColor3 = Theme.Colors.Accent,
			Size = UDim2.fromOffset(28, 28),
			FontFace = Theme.Font(Enum.FontWeight.Bold),
			TextSize = 14,
			TextColor3 = Color3.fromRGB(20, 16, 10),
			Text = if touch then "●" elseif inputType == Enum.ProximityPromptInputType.Gamepad then "X" else prompt.KeyboardKeyCode.Name,
			LayoutOrder = 1,
			Parent = btn,
		}, { C.corner(14) })
		local progress = C.new("Frame", {
			BackgroundColor3 = Color3.new(1, 1, 1),
			BackgroundTransparency = 0.6,
			Size = UDim2.fromScale(0, 1),
			Parent = key,
		}, { C.corner(14) })
		local hold = prompt.HoldDuration > 0
		C.Text({
			Text = (if hold then "Segure  " else "") .. "<b>" .. prompt.ActionText .. "</b>  " .. '<font color="#8C8882">' .. prompt.ObjectText .. "</font>",
			TextSize = 14,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromOffset(0, 40),
			TextWrapped = false,
			LayoutOrder = 2,
			Parent = btn,
		})
		C.new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(6, 1), LayoutOrder = 3, Parent = btn })
		if touch then
			btn.InputBegan:Connect(function(input)
				if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
					prompt:InputHoldBegin()
				end
			end)
			btn.InputEnded:Connect(function(input)
				if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
					prompt:InputHoldEnd()
				end
			end)
			bb.Active = true
		end
		local c1 = prompt.PromptButtonHoldBegan:Connect(function()
			C.tween(progress, TweenInfo.new(prompt.HoldDuration, Enum.EasingStyle.Linear), { Size = UDim2.fromScale(1, 1) })
		end)
		local c2 = prompt.PromptButtonHoldEnded:Connect(function()
			progress.Size = UDim2.fromScale(0, 1)
		end)
		local c3
		c3 = prompt.PromptHidden:Connect(function()
			c1:Disconnect()
			c2:Disconnect()
			c3:Disconnect()
			bb:Destroy()
		end)
	end)
end

-- ===================== construção =====================

local function build(gui: ScreenGui)
	root = C.new("Frame", { Name = "HUD", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Visible = false, Parent = gui })

	-- topo
	local top = C.new("Frame", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 18),
		Size = UDim2.fromOffset(520, 70),
		Parent = root,
	})
	refs.Bodies = C.Text({ Text = "CORPOS 0/10", TextSize = 18, Weight = Enum.FontWeight.SemiBold, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.new(1, 0, 0, 22), TextWrapped = false, Parent = top })
	refs.Time = C.Text({ Text = "00:00", Muted = true, TextSize = 13, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(0, 24), Size = UDim2.new(1, 0, 0, 16), TextWrapped = false, Parent = top })
	refs.Objective = C.Text({ Text = "", TextSize = 13, TextColor3 = Theme.Colors.Accent, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(0, 44), Size = UDim2.new(1, 0, 0, 18), TextWrapped = false, Parent = top })

	-- microfone (voice obrigatório)
	local mic = C.Panel({
		Position = UDim2.fromOffset(18, 18),
		Size = UDim2.fromOffset(210, 40),
		Parent = root,
	})
	C.Text({ Text = "🎙  Voice obrigatório", TextSize = 13, Position = UDim2.fromOffset(12, 4), Size = UDim2.new(1, -24, 0, 18), TextWrapped = false, Parent = mic })
	local level = C.new("Frame", { BackgroundColor3 = Theme.Colors.PanelHover, Position = UDim2.fromOffset(12, 26), Size = UDim2.new(1, -24, 0, 4), Parent = mic }, { C.corner(2) })
	refs.MicFill = C.new("Frame", { BackgroundColor3 = Theme.Colors.Ok, Size = UDim2.fromScale(0, 1), Parent = level }, { C.corner(2) })

	-- teclas na tela
	refs.KeysPanel = C.new("Frame", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 20, 1, -20),
		Size = UDim2.fromOffset(340, 140),
		Parent = root,
	}, { C.list(4) })
	refs.KeysPanel:FindFirstChildOfClass("UIListLayout").VerticalAlignment = Enum.VerticalAlignment.Bottom
	refs.Keys = {
		Mouse = { keyRow(refs.KeysPanel, 1) },
		Light = { keyRow(refs.KeysPanel, 2) },
		Sprint = { keyRow(refs.KeysPanel, 3) },
		Use = { keyRow(refs.KeysPanel, 4) },
		Drop = { keyRow(refs.KeysPanel, 5) },
	}

	-- aviso grande quando o mouse está livre
	refs.MouseBanner = C.new("Frame", {
		BackgroundColor3 = Theme.Colors.Accent,
		BackgroundTransparency = 0.85,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 96),
		Size = UDim2.fromOffset(380, 30),
		Visible = false,
		Parent = root,
	}, { C.corner(15) })
	refs.MouseBannerText = C.Text({
		Text = "",
		TextSize = 13,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.fromScale(1, 1),
		TextWrapped = false,
		Parent = refs.MouseBanner,
	})

	-- stamina e bateria
	refs.Stamina = C.new("Frame", {
		BackgroundColor3 = Theme.Colors.PanelHover,
		BackgroundTransparency = 0.3,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -34),
		Size = UDim2.fromOffset(220, 3),
		Parent = root,
	}, { C.corner(2) })
	refs.StaminaFill = C.new("Frame", { BackgroundColor3 = Theme.Colors.Text, Size = UDim2.fromScale(1, 1), Parent = refs.Stamina }, { C.corner(2) })
	refs.Battery = C.new("Frame", {
		BackgroundColor3 = Theme.Colors.PanelHover,
		BackgroundTransparency = 0.3,
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -24, 1, -24),
		Size = UDim2.fromOffset(90, 6),
		Visible = false,
		Parent = root,
	}, { C.corner(3) })
	refs.BatteryFill = C.new("Frame", { BackgroundColor3 = Theme.Colors.Accent, Size = UDim2.fromScale(1, 1), Parent = refs.Battery }, { C.corner(3) })
	C.Text({ Text = "🔦", TextSize = 14, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(0, -6, 0.5, 0), Size = UDim2.fromOffset(20, 20), Parent = refs.Battery })

	refs.Crosshair = C.new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = root })

	refs.FPS = C.Text({
		Text = "",
		Muted = true,
		TextSize = 12,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -16, 0, 14),
		Size = UDim2.fromOffset(80, 16),
		TextXAlignment = Enum.TextXAlignment.Right,
		Visible = false,
		Parent = root,
	})

	-- espectador
	refs.Spectate = C.new("Frame", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -40),
		Size = UDim2.fromOffset(420, 90),
		Visible = false,
		Parent = gui,
	})
	C.Text({ Text = "VOCÊ MORREU", Weight = Enum.FontWeight.Bold, TextColor3 = Theme.Colors.Danger, TextSize = 22, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.new(1, 0, 0, 26), Parent = refs.Spectate })
	refs.SpectateName = C.Text({ Text = "", Muted = true, TextSize = 14, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(0, 30), Size = UDim2.new(1, 0, 0, 18), Parent = refs.Spectate })
	C.Button("‹", "ghost", function()
		Deps.Camera.SpectateNext(-1)
	end, { Position = UDim2.fromOffset(110, 54), Size = UDim2.fromOffset(44, 32), Parent = refs.Spectate })
	C.Button("›", "ghost", function()
		Deps.Camera.SpectateNext(1)
	end, { Position = UDim2.fromOffset(266, 54), Size = UDim2.fromOffset(44, 32), Parent = refs.Spectate })

	-- tela final
	refs.End = C.new("Frame", {
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Visible = false,
		ZIndex = 80,
		Parent = gui,
	})
	refs.EndTitle = C.Text({ Text = "", Weight = Enum.FontWeight.Heavy, TextSize = 54, TextXAlignment = Enum.TextXAlignment.Center, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.38), Size = UDim2.fromOffset(800, 70), ZIndex = 81, Parent = refs.End })
	refs.EndReason = C.Text({ Text = "", Muted = true, TextSize = 18, TextXAlignment = Enum.TextXAlignment.Center, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.46), Size = UDim2.fromOffset(800, 26), ZIndex = 81, Parent = refs.End })
	refs.EndStats = C.Text({ Text = "", TextSize = 16, TextXAlignment = Enum.TextXAlignment.Center, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.56), Size = UDim2.fromOffset(800, 60), ZIndex = 81, Parent = refs.End })
end

function HUD.Show(on: boolean)
	root.Visible = on
	pcall(function()
		StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.PlayerList, not on)
		StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Health, false)
		StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)
	end)
	updateKeys()
	crosshair()
	if lastState then
		onState(lastState)
	end
end

function HUD.Spectate(on: boolean)
	refs.Spectate.Visible = on
	refs.Crosshair.Visible = not on
	refs.KeysPanel.Visible = not on
end

function HUD.ShowEnd(summary: any)
	refs.End.Visible = true
	refs.End.BackgroundTransparency = 1
	C.tween(refs.End, TweenInfo.new(1.5), { BackgroundTransparency = 0.15 })
	refs.EndTitle.Text = if summary.Won then "VOCÊS ESCAPARAM" else "FIM"
	refs.EndTitle.TextColor3 = if summary.Won then Theme.Colors.Accent else Theme.Colors.Danger
	refs.EndReason.Text = summary.Reason or ""
	local survivors = if #summary.Survivors > 0 then table.concat(summary.Survivors, ", ") else "ninguém"
	refs.EndStats.Text = string.format("Corpos recolhidos: <b>%d/%d</b>   ·   Tempo: <b>%s</b>   ·   Modo: <b>%s</b>\nSobreviventes: %s", summary.Delivered, summary.Required, Util.FormatTime(summary.Time), (Config.Difficulties[summary.Difficulty] or {}).Label or "?", survivors)
	task.spawn(function()
		for i = Config.Match.ReturnToLobbyDelay, 1, -1 do
			refs.EndReason.Text = (summary.Reason or "") .. "   ·   voltando ao lobby em " .. i
			task.wait(1)
		end
	end)
end

function HUD.HideEnd()
	refs.End.Visible = false
end

function HUD.Init(gui: ScreenGui, deps)
	Deps = deps
	build(gui)
	setupPrompts()
	Remotes.Event("MatchState").OnClientEvent:Connect(onState)
	Deps.Camera.Changed.Event:Connect(function()
		updateKeys()
		if Deps.Camera.Mode == "Spectate" then
			local t = Deps.Camera.SpectateTarget()
			refs.SpectateName.Text = if t then "Assistindo: " .. t.DisplayName else "Ninguém vivo para assistir"
		end
		refs.MouseBannerText.Text = "Mouse LIVRE  ·  aperte " .. keyName("KeyToggleMouse") .. " para voltar a olhar em volta"
	end)
	Deps.Settings.OnChanged(function(id)
		if id == "Crosshair" or id == "CrosshairSize" then
			crosshair()
		elseif string.sub(id, 1, 3) == "Key" or id == "SprintMode" then
			updateKeys()
		end
	end)
	local frames, t0 = 0, os.clock()
	RunService.RenderStepped:Connect(function()
		frames += 1
		if os.clock() - t0 >= 0.5 then
			refs.FPS.Text = string.format("%d FPS", math.floor(frames / (os.clock() - t0)))
			refs.FPS.Visible = Deps.Settings.Get("ShowFPS")
			frames, t0 = 0, os.clock()
		end
		if root.Visible and Deps.Voice then
			local lvl = math.clamp((Deps.Voice.MyLevel or 0) * 8, 0, 1)
			refs.MicFill.Size = UDim2.fromScale(lvl, 1)
		end
	end)
end

return HUD
