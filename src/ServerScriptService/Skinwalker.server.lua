local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local MIN_PLAYERS = 2
local INTERMISSION_SECONDS = 15
local ROUND_SECONDS = 120
local RESULT_SECONDS = 5
local IMITATE_DISTANCE = 12
local IMITATE_COOLDOWN = 3
local TAG_COOLDOWN = 1.5

local roundActive = false
local currentSkinwalker = nil
local eliminated = {}
local mimicTarget = nil
local lastImitateAt = 0
local lastTagAt = 0
local touchConnections = {}

Workspace:SetAttribute("RoundStatus", "Waiting")
Workspace:SetAttribute("RoundTimeLeft", 0)
Workspace:SetAttribute("RoundWinner", "")

local function setStatus(status, timeLeft, winner)
	Workspace:SetAttribute("RoundStatus", status)
	Workspace:SetAttribute("RoundTimeLeft", timeLeft)
	Workspace:SetAttribute("RoundWinner", winner or "")
end

local function getHumanoid(player)
	local character = player.Character
	return character and character:FindFirstChildOfClass("Humanoid")
end

local function isAlive(player)
	local humanoid = getHumanoid(player)
	return humanoid ~= nil and humanoid.Health > 0
end

local function getRoot(character)
	return character and character:FindFirstChild("HumanoidRootPart")
end

local function isActiveSurvivor(player)
	return roundActive
		and player ~= currentSkinwalker
		and player:GetAttribute("SkinwalkerRole") == "Survivor"
		and not eliminated[player]
		and isAlive(player)
end

local function clearPrompt(character)
	local root = getRoot(character)
	local prompt = root and root:FindFirstChild("SkinwalkerImitatePrompt")
	if prompt then
		prompt:Destroy()
	end
end

local function imitate(target)
	if not roundActive or currentSkinwalker == nil or not isActiveSurvivor(target) then
		return
	end

	if os.clock() - lastImitateAt < IMITATE_COOLDOWN then
		return
	end

	local monsterCharacter = currentSkinwalker.Character
	local targetCharacter = target.Character
	local monsterRoot = getRoot(monsterCharacter)
	local targetRoot = getRoot(targetCharacter)
	local monsterHumanoid = monsterCharacter and monsterCharacter:FindFirstChildOfClass("Humanoid")
	local targetHumanoid = targetCharacter and targetCharacter:FindFirstChildOfClass("Humanoid")
	if not monsterRoot or not targetRoot or not monsterHumanoid or not targetHumanoid then
		return
	end

	if (monsterRoot.Position - targetRoot.Position).Magnitude > IMITATE_DISTANCE then
		return
	end

	local ok, description = pcall(function()
		return targetHumanoid:GetAppliedDescription()
	end)
	if not ok or not description then
		return
	end

	local applied = pcall(function()
		monsterHumanoid:ApplyDescriptionAsync(description)
	end)
	if not applied or not roundActive then
		return
	end

	monsterHumanoid.DisplayName = target.DisplayName
	mimicTarget = target
	lastImitateAt = os.clock()
end

local function addImitatePrompt(target, character)
	clearPrompt(character)
	if not isActiveSurvivor(target) then
		return
	end

	local root = getRoot(character)
	if not root then
		return
	end

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "SkinwalkerImitatePrompt"
	prompt.ActionText = "Imitar"
	prompt.ObjectText = target.DisplayName
	prompt.HoldDuration = 1
	prompt.MaxActivationDistance = IMITATE_DISTANCE
	prompt.RequiresLineOfSight = false
	prompt.Parent = root
	prompt.Triggered:Connect(function(player)
		if player == currentSkinwalker then
			imitate(target)
		end
	end)
end

local function disconnectTouchListeners()
	for _, connection in touchConnections do
		connection:Disconnect()
	end
	table.clear(touchConnections)
end

local function eliminate(player)
	if not isActiveSurvivor(player) then
		return
	end

	eliminated[player] = true
	local humanoid = getHumanoid(player)
	if humanoid then
		humanoid.Health = 0
	end
end

local function connectTagging(character)
	disconnectTouchListeners()
	for _, descendant in character:GetDescendants() do
		if descendant:IsA("BasePart") then
			table.insert(touchConnections, descendant.Touched:Connect(function(hit)
				if not roundActive or os.clock() - lastTagAt < TAG_COOLDOWN then
					return
				end

				local hitCharacter = hit:FindFirstAncestorOfClass("Model")
				local target = hitCharacter and Players:GetPlayerFromCharacter(hitCharacter)
				if target and isActiveSurvivor(target) then
					lastTagAt = os.clock()
					eliminate(target)
				end
			end))
		end
	end
end

local function configureCharacter(player, character)
	local humanoid = character:WaitForChild("Humanoid", 10)
	if not humanoid or player.Character ~= character or not roundActive then
		return
	end

	if eliminated[player] then
		humanoid.Health = 0
		return
	end

	if player == currentSkinwalker then
		connectTagging(character)
		if mimicTarget and isActiveSurvivor(mimicTarget) then
			task.spawn(function()
				local targetHumanoid = getHumanoid(mimicTarget)
				if targetHumanoid and player.Character == character then
					local ok, description = pcall(function()
						return targetHumanoid:GetAppliedDescription()
					end)
					if ok and description then
						pcall(function()
							humanoid:ApplyDescriptionAsync(description)
							humanoid.DisplayName = mimicTarget.DisplayName
						end)
					end
				end
			end)
		end
	else
		addImitatePrompt(player, character)
	end
end

local function alivePlayers()
	local result = {}
	for _, player in Players:GetPlayers() do
		if isAlive(player) then
			table.insert(result, player)
		end
	end
	return result
end

local function survivorCount()
	local count = 0
	for _, player in Players:GetPlayers() do
		if isActiveSurvivor(player) then
			count += 1
		end
	end
	return count
end

local function clearRound()
	roundActive = false
	disconnectTouchListeners()
	for _, player in Players:GetPlayers() do
		player:SetAttribute("SkinwalkerRole", "Waiting")
		clearPrompt(player.Character)
	end
	currentSkinwalker = nil
	mimicTarget = nil
	eliminated = {}
end

local function playRound()
	local participants = alivePlayers()
	if #participants < MIN_PLAYERS then
		return
	end

	currentSkinwalker = participants[math.random(1, #participants)]
	mimicTarget = nil
	eliminated = {}
	lastImitateAt = 0
	lastTagAt = 0
	roundActive = true

	for _, player in Players:GetPlayers() do
		player:SetAttribute("SkinwalkerRole", "Waiting")
	end
	for _, player in participants do
		player:SetAttribute("SkinwalkerRole", player == currentSkinwalker and "Skinwalker" or "Survivor")
	end

	setStatus("Round", ROUND_SECONDS)
	for _, player in participants do
		if player.Character then
			task.spawn(configureCharacter, player, player.Character)
		end
	end

	local winner = ""
	for secondsLeft = ROUND_SECONDS, 1, -1 do
		if not currentSkinwalker
			or currentSkinwalker.Parent ~= Players
			or eliminated[currentSkinwalker]
			or not isAlive(currentSkinwalker)
		then
			winner = "Survivors"
			break
		end
		if survivorCount() == 0 then
			winner = "Skinwalker"
			break
		end

		setStatus("Round", secondsLeft)
		task.wait(1)
	end

	if winner == "" then
		winner = "Survivors"
	end
	setStatus("Results", 0, winner)
	task.wait(RESULT_SECONDS)
	clearRound()
end

local function setupPlayer(player)
	player:SetAttribute("SkinwalkerRole", "Waiting")
	player.CharacterAdded:Connect(function(character)
		local humanoid = character:WaitForChild("Humanoid", 10)
		if not humanoid then
			return
		end

		humanoid.Died:Connect(function()
			if roundActive
				and (player == currentSkinwalker or player:GetAttribute("SkinwalkerRole") == "Survivor")
			then
				eliminated[player] = true
			end
		end)

		configureCharacter(player, character)
	end)
end

Players.PlayerAdded:Connect(setupPlayer)
Players.PlayerRemoving:Connect(function(player)
	eliminated[player] = true
end)

for _, player in Players:GetPlayers() do
	setupPlayer(player)
end

while true do
	if #Players:GetPlayers() < MIN_PLAYERS then
		setStatus("Waiting", 0)
		task.wait(1)
	else
		local ready = true
		for secondsLeft = INTERMISSION_SECONDS, 1, -1 do
			if #alivePlayers() < MIN_PLAYERS then
				ready = false
				break
			end
			setStatus("Intermission", secondsLeft)
			task.wait(1)
		end

		if ready then
			playRound()
		else
			setStatus("Waiting", 0)
			task.wait(1)
		end
	end
end
