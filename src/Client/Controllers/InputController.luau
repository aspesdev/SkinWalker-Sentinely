--[[
	==================== WALKER SENTINELY ====================
	ARQUIVO: InputController (ModuleScript)
	LOCAL NO EXPLORER: StarterPlayer > StarterPlayerScripts > Client > Controllers > InputController
	O QUE FAZ: Controles da partida no PC, celular e controle:
	  - Lanterna (F / botão no celular / ButtonY)
	  - Correr (Shift - segurar ou alternar / botão no celular / L3)
	  - Soltar corpo (G / botão no celular / ButtonB)
	  - Interação: "Segurar" ou "Tocar" (acessibilidade) muda o tempo dos ProximityPrompts.
	  - O prompt da van só aparece quando você está carregando um corpo.
	  Os botões de celular são criados pelo próprio Roblox (ContextActionService) e o tamanho
	  segue a configuração "Botões no celular".
	INSTRUÇÕES PARA O ROBLOX ASSISTANT:
	  - Teclas padrão em ReplicatedStorage > Shared > SettingsSchema (KeyFlashlight, KeySprint...).
]]

local Players = game:GetService("Players")
local ContextActionService = game:GetService("ContextActionService")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared.Remotes)

local player = Players.LocalPlayer

local InputController = {}
InputController.Flashlight = false
InputController.Sprinting = false
InputController.Carrying = false

local Settings: any
local bound = false

local function setFlashlight(on: boolean)
	InputController.Flashlight = on
	Remotes.Event("Flashlight"):FireServer(on)
end

local function setSprint(on: boolean)
	if InputController.Sprinting == on then
		return
	end
	InputController.Sprinting = on
	Remotes.Event("Sprint"):FireServer(on)
end

local function styleButton(name: string, title: string, pos: UDim2)
	local size = (Settings and Settings.Get("MobileButtonSize") or 100) / 100
	ContextActionService:SetTitle(name, title)
	ContextActionService:SetPosition(name, pos)
	local b = ContextActionService:GetButton(name)
	if b then
		b.Size = UDim2.fromOffset(64 * size, 64 * size)
	end
end

local function bind()
	if bound then
		return
	end
	bound = true
	ContextActionService:BindAction("WS_Flashlight", function(_, state)
		if state == Enum.UserInputState.Begin then
			setFlashlight(not InputController.Flashlight)
		end
		return Enum.ContextActionResult.Sink
	end, true, Settings.Key("KeyFlashlight"), Enum.KeyCode.ButtonY)
	styleButton("WS_Flashlight", "Luz", UDim2.new(1, -150, 1, -230))

	ContextActionService:BindAction("WS_Sprint", function(_, state)
		local toggle = Settings.Get("SprintMode") == "Alternar"
		if toggle then
			if state == Enum.UserInputState.Begin then
				setSprint(not InputController.Sprinting)
			end
		else
			setSprint(state == Enum.UserInputState.Begin)
		end
		return Enum.ContextActionResult.Pass
	end, true, Settings.Key("KeySprint"), Enum.KeyCode.ButtonL3)
	styleButton("WS_Sprint", "Correr", UDim2.new(1, -230, 1, -150))

	ContextActionService:BindAction("WS_Drop", function(_, state)
		if state == Enum.UserInputState.Begin then
			Remotes.Event("DropBody"):FireServer()
		end
		return Enum.ContextActionResult.Sink
	end, true, Settings.Key("KeyDropBody"), Enum.KeyCode.ButtonB)
	styleButton("WS_Drop", "Soltar", UDim2.new(1, -150, 1, -310))
end

local function unbind()
	if not bound then
		return
	end
	bound = false
	ContextActionService:UnbindAction("WS_Flashlight")
	ContextActionService:UnbindAction("WS_Sprint")
	ContextActionService:UnbindAction("WS_Drop")
	setSprint(false)
end

function InputController.SetActive(on: boolean)
	if on then
		bind()
	else
		unbind()
		InputController.Flashlight = false
	end
end

local function updatePrompt(prompt: ProximityPrompt)
	if not prompt:GetAttribute("WS_Prompt") then
		return
	end
	local base = prompt:GetAttribute("BaseHold")
	if base == nil then
		base = prompt.HoldDuration
		prompt:SetAttribute("BaseHold", base)
	end
	prompt.HoldDuration = if Settings.Get("HoldToInteract") == "Tocar" then 0 else base
	if prompt:GetAttribute("RequiresCarry") then
		prompt.Enabled = InputController.Carrying
	end
end

function InputController.SetCarrying(on: boolean)
	if InputController.Carrying == on then
		return
	end
	InputController.Carrying = on
	for _, d in workspace:GetDescendants() do
		if d:IsA("ProximityPrompt") and d:GetAttribute("RequiresCarry") then
			d.Enabled = on
		end
	end
end

function InputController.Init(settings)
	Settings = settings
	ProximityPromptService.PromptShown:Connect(function(prompt)
		updatePrompt(prompt)
	end)
	for _, d in workspace:GetDescendants() do
		if d:IsA("ProximityPrompt") then
			updatePrompt(d)
		end
	end
	workspace.DescendantAdded:Connect(function(d)
		if d:IsA("ProximityPrompt") then
			task.defer(updatePrompt, d)
		end
	end)
	settings.OnChanged(function(id)
		if string.sub(id, 1, 3) == "Key" or id == "MobileButtonSize" then
			if bound then
				unbind()
				bind()
			end
		elseif id == "HoldToInteract" then
			for _, d in workspace:GetDescendants() do
				if d:IsA("ProximityPrompt") then
					updatePrompt(d)
				end
			end
		end
	end)
	player.CharacterAdded:Connect(function()
		InputController.Flashlight = false
		InputController.Sprinting = false
	end)
end

return InputController
