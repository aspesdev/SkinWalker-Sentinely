local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local player = Players.LocalPlayer
local gui = Instance.new("ScreenGui")
gui.Name = "SkinwalkerHud"
gui.ResetOnSpawn = false
gui.Parent = player:WaitForChild("PlayerGui")

local label = Instance.new("TextLabel")
label.Name = "Status"
label.AnchorPoint = Vector2.new(0.5, 0)
label.Position = UDim2.fromScale(0.5, 0.04)
label.Size = UDim2.fromOffset(460, 72)
label.BackgroundColor3 = Color3.fromRGB(20, 20, 26)
label.BackgroundTransparency = 0.15
label.BorderSizePixel = 0
label.Font = Enum.Font.GothamBold
label.TextColor3 = Color3.fromRGB(255, 255, 255)
label.TextScaled = true
label.TextWrapped = true
label.Parent = gui

local function update()
	local status = Workspace:GetAttribute("RoundStatus")
	local role = player:GetAttribute("SkinwalkerRole")
	local timeLeft = Workspace:GetAttribute("RoundTimeLeft") or 0
	local winner = Workspace:GetAttribute("RoundWinner")

	if status == "Intermission" then
		label.Text = ("Próxima rodada em %d"):format(timeLeft)
	elseif status == "Round" and role == "Skinwalker" then
		label.Text = ("Você é o Skinwalker! Imite seus amigos e toque neles. (%d)"):format(timeLeft)
	elseif status == "Round" and role == "Survivor" then
		label.Text = ("Sobreviva e desconfie dos seus amigos! (%d)"):format(timeLeft)
	elseif status == "Results" then
		label.Text = winner == "Skinwalker" and "O Skinwalker venceu!" or "Os sobreviventes venceram!"
	else
		label.Text = "Aguardando pelo menos 2 jogadores..."
	end
end

Workspace:GetAttributeChangedSignal("RoundStatus"):Connect(update)
Workspace:GetAttributeChangedSignal("RoundTimeLeft"):Connect(update)
Workspace:GetAttributeChangedSignal("RoundWinner"):Connect(update)
player:GetAttributeChangedSignal("SkinwalkerRole"):Connect(update)
update()
