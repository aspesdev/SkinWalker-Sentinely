--[[
	==================== WALKER SENTINELY ====================
	ARQUIVO: Assets (ModuleScript)
	LOCAL NO EXPLORER: ReplicatedStorage > Shared > Assets
	O QUE FAZ: IDs de ÁUDIOS e IMAGENS usados no jogo. Valor 0 = desligado (o jogo funciona sem).
	  MODELOS 3D (monstro, van, móveis, corpos, postes) NÃO vão aqui: arraste o modelo
	  para ServerStorage > Assets com o nome indicado em docs/ASSETS.md.
	DEPENDE DE: nada (só dados). Usado por quase todos os scripts via Assets.Sound(nome) e Assets.Image(nome).
	INSTRUÇÕES PARA O ROBLOX ASSISTANT:
	  - Procure na Toolbox (Áudio/Imagens) o que cada nome descreve e troque o 0 pelo ID numérico.
	  - Use apenas áudios públicos ou do próprio dono, senão não tocam no jogo publicado.
	  - Não renomeie as chaves.
]]

local Assets = {
	Images = {
		Logo = 0,
		MenuBackground = 0, -- opcional: print do mapa (o menu já usa o mapa 3D ao vivo)
		MonsterFace = 0, -- usado no jumpscare
		Vignette = 0,
	},

	Sounds = {
		-- Ambiente
		AmbientNight = 0, -- grilos, cidade distante
		AmbientDrone = 0, -- zumbido grave de tensão
		MenuMusic = 0,
		LampBuzz = 0, -- zumbido elétrico do poste
		LampFlicker = 0, -- estalo do poste piscando

		-- Interação
		DoorOpen = 0,
		DoorClose = 0,
		PickupBody = 0,
		DropBody = 0,
		VanDoor = 0,
		VanEngine = 0,
		Footstep = 0,
		Flashlight = 0,
		UIHover = 0,
		UIClick = 0,

		-- Monstro
		TransformCrack = 0, -- ossos quebrando
		TransformScream = 0, -- grito distorcido
		TransformBreath = 0, -- respiração úmida
		ChaseScream = 0,
		ChaseMusic = 0,
		Heartbeat = 0, -- batimento cardíaco (transformação perto de você)
		Jumpscare = 0,
		MonsterStep = 0,
		MonsterWhisper = 0,

		-- "Manias" que o monstro copia
		KeyboardMechanical = 0,
		KeyboardMembrane = 0,
		MouseClick = 0,
		Fan = 0,
		Cough = 0,
		Sniff = 0,
		Breathing = 0,
		ChairSqueak = 0,
	},
}

function Assets.Sound(name: string): string?
	local id = Assets.Sounds[name]
	if id and id ~= 0 then
		return "rbxassetid://" .. tostring(id)
	end
	return nil
end

function Assets.Image(name: string): string?
	local id = Assets.Images[name]
	if id and id ~= 0 then
		return "rbxassetid://" .. tostring(id)
	end
	return nil
end

return Assets
