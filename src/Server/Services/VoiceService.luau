--[[
	==================== WALKER SENTINELY ====================
	ARQUIVO: VoiceService (ModuleScript)
	LOCAL NO EXPLORER: ServerScriptService > Server > Services > VoiceService
	O QUE FAZ:
	  1) Verifica se cada jogador tem voice chat ativo (o jogo OBRIGA voz para jogar).
	  2) "Eco" do monstro: quando o monstro está disfarçado de um jogador, a voz AO VIVO
	     desse jogador também sai da boca do monstro, atrasada e um pouco mais grave.
	     Isso usa a Audio API nova do Roblox (AudioDeviceInput -> AudioEcho ->
	     AudioPitchShifter -> AudioEmitter). Nada é gravado nem salvo.
	DEPENDE DE: Config.Voice.

	INSTRUÇÕES PARA O ROBLOX ASSISTANT:
	  - Em Game Settings > Communication, ATIVE "Microphone" (voice chat).
	  - No Explorer, selecione VoiceChatService e mude a propriedade "UseAudioApi" para
	    "Enabled". Sem isso o eco do monstro fica desligado sozinho (o resto funciona).
	  - Limitação do Roblox: só jogadores com voz verificada (13+ com verificação) podem
	    ter voice chat. Os outros recebem uma mensagem explicando como ativar.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local VoiceChatService = game:GetService("VoiceChatService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local VoiceService = {}

local cache: { [number]: boolean } = {}

function VoiceService.HasVoice(player: Player): boolean
	if not Config.Voice.Required then
		return true
	end
	if RunService:IsStudio() and Config.Voice.BypassInStudio then
		return true
	end
	if cache[player.UserId] ~= nil then
		return cache[player.UserId]
	end
	local ok, enabled = pcall(function()
		return VoiceChatService:IsVoiceEnabledForUserIdAsync(player.UserId)
	end)
	local result = ok and enabled == true
	cache[player.UserId] = result
	return result
end

function VoiceService.Forget(player: Player)
	cache[player.UserId] = nil
end

-- ======== Eco de voz do monstro ========

local echoParts: { Instance } = {}

function VoiceService.StopEcho()
	for _, inst in echoParts do
		inst:Destroy()
	end
	table.clear(echoParts)
end

local function wire(source: Instance, target: Instance, parent: Instance)
	local w = Instance.new("Wire")
	w.SourceInstance = source
	w.TargetInstance = target
	w.Parent = parent
	table.insert(echoParts, w)
	return w
end

-- Liga a voz do jogador `player` (ao vivo) para sair também da cabeça do monstro.
function VoiceService.StartEcho(player: Player, monsterHead: BasePart)
	VoiceService.StopEcho()
	if not Config.Voice.MonsterVoiceEcho then
		return false
	end
	local ok = pcall(function()
		local input = player:FindFirstChildWhichIsA("AudioDeviceInput")
		if not input then
			error("sem AudioDeviceInput (UseAudioApi desligado?)")
		end

		local echo = Instance.new("AudioEcho")
		echo.DelayTime = Config.Voice.EchoDelay
		echo.Feedback = 0
		echo.DryLevel = -80
		echo.WetLevel = 0
		echo.Parent = monsterHead
		table.insert(echoParts, echo)

		local pitch = Instance.new("AudioPitchShifter")
		pitch.Pitch = Config.Voice.EchoPitch
		pitch.Parent = monsterHead
		table.insert(echoParts, pitch)

		local emitter = Instance.new("AudioEmitter")
		emitter.Parent = monsterHead
		table.insert(echoParts, emitter)

		wire(input, echo, monsterHead)
		wire(echo, pitch, monsterHead)
		wire(pitch, emitter, monsterHead)
	end)
	if not ok then
		VoiceService.StopEcho()
	end
	return ok
end

Players.PlayerRemoving:Connect(function(p)
	VoiceService.Forget(p)
end)

return VoiceService
