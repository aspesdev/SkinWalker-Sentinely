--[[
	==================== WALKER SENTINELY ====================
	ARQUIVO: Notifications (ModuleScript)
	LOCAL NO EXPLORER: StarterPlayer > StarterPlayerScripts > Client > UI > Notifications
	O QUE FAZ: Avisos curtos no topo da tela (ex.: "Fulano colocou um corpo na van")
	  e anúncios do dono (tela cheia, discreto). Tipos: info, ok, warn, error, danger.
]]

local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Remotes"))
local Theme = require(script.Parent.Theme)
local C = require(script.Parent.Components)

local Notifications = {}
local holder: Frame

local COLORS = {
	info = Theme.Colors.Info,
	ok = Theme.Colors.Ok,
	warn = Theme.Colors.Warn,
	error = Theme.Colors.Danger,
	danger = Theme.Colors.Danger,
}

function Notifications.Show(text: string, kind: string?)
	if not holder then
		return
	end
	local color = COLORS[kind or "info"] or Theme.Colors.Info
	local card = C.Panel({
		AutomaticSize = Enum.AutomaticSize.XY,
		Size = UDim2.fromOffset(0, 0),
		BackgroundTransparency = 1,
		Parent = holder,
	})
	C.padding(10, 16).Parent = card
	local dot = C.new("Frame", {
		BackgroundColor3 = color,
		Size = UDim2.fromOffset(6, 6),
		Position = UDim2.fromOffset(-8, 7),
		Parent = card,
	}, { C.corner(3) })
	local label = C.Text({
		Text = text,
		TextSize = Theme.TextSize.Small + 1,
		AutomaticSize = Enum.AutomaticSize.XY,
		Size = UDim2.fromOffset(0, 0),
		TextWrapped = false,
		TextTransparency = 1,
		Position = UDim2.fromOffset(6, 0),
		Parent = card,
	})
	C.new("UISizeConstraint", { MaxSize = Vector2.new(620, 200) }).Parent = card
	C.tween(card, C.MED, { BackgroundTransparency = Theme.Transparency.Panel })
	C.tween(label, C.MED, { TextTransparency = 0 })
	task.delay(math.clamp(#text * 0.06, 3, 7), function()
		C.tween(card, C.MED, { BackgroundTransparency = 1 })
		C.tween(label, C.MED, { TextTransparency = 1 })
		C.tween(dot, C.MED, { BackgroundTransparency = 1 })
		task.wait(0.35)
		card:Destroy()
	end)
	while #holder:GetChildren() > 5 do
		for _, ch in holder:GetChildren() do
			if ch:IsA("Frame") then
				ch:Destroy()
				break
			end
		end
	end
end

function Notifications.Announce(text: string)
	local overlay = C.new("Frame", {
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 120),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.3),
		ZIndex = 50,
		Parent = holder.Parent,
	})
	local small = C.Text({
		Text = "AVISO DO DONO",
		Muted = true,
		TextSize = Theme.TextSize.Tiny,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.new(1, 0, 0, 16),
		Position = UDim2.fromOffset(0, 24),
		TextTransparency = 1,
		ZIndex = 51,
		Parent = overlay,
	})
	local big = C.Text({
		Text = text,
		Weight = Enum.FontWeight.Bold,
		TextSize = 26,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.new(1, -80, 0, 60),
		Position = UDim2.fromOffset(40, 44),
		TextTransparency = 1,
		ZIndex = 51,
		Parent = overlay,
	})
	C.tween(overlay, C.MED, { BackgroundTransparency = 0.4 })
	C.tween(small, C.MED, { TextTransparency = 0 })
	C.tween(big, C.MED, { TextTransparency = 0 })
	task.delay(6, function()
		C.tween(overlay, C.MED, { BackgroundTransparency = 1 })
		C.tween(small, C.MED, { TextTransparency = 1 })
		C.tween(big, C.MED, { TextTransparency = 1 })
		task.wait(0.4)
		overlay:Destroy()
	end)
end

function Notifications.Init(gui: ScreenGui)
	holder = C.new("Frame", {
		Name = "Notifications",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 70),
		Size = UDim2.new(0, 640, 0, 300),
		ZIndex = 60,
		Parent = gui,
	}, { C.list(6, false, Enum.HorizontalAlignment.Center) })
	Remotes.Event("Notify").OnClientEvent:Connect(function(text, kind)
		Notifications.Show(tostring(text), kind)
	end)
	Remotes.Event("Announce").OnClientEvent:Connect(function(text)
		Notifications.Announce(tostring(text))
	end)
end

return Notifications
