--[[
	Walker Sentinely - IDs de assets

	Coloque aqui os IDs (números) dos áudios/imagens que você escolher na
	Toolbox do Roblox Studio. Valor 0 = desligado (o jogo funciona sem).
	Veja docs/ASSETS.md para a lista do que procurar.

	MODELOS 3D (monstro, van, móveis, corpos) NÃO vão aqui: arraste o
	modelo para ServerStorage > Assets com o nome indicado em docs/ASSETS.md.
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
