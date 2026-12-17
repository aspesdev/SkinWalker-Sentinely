--[[
	MapBuilder - constrói o Condomínio Residencial Sentinela por código.

	- Condomínio fechado com muro, portaria e portão.
	- 3 blocos (A, B, C), cada um com N andares, 2 apartamentos por andar,
	  escadas, corredores e portas interativas.
	- Postes com luz amarela antiga (alguns piscam - controlado no cliente).
	- Van do IML perto do portão (zona de entrega dos corpos).

	Se você colocar modelos em ServerStorage > Assets com os nomes de
	docs/ASSETS.md (ex.: "Van", "Sofa", "Bed", "StreetLight", "Tree", "Car"),
	eles são usados no lugar das peças geradas.
]]

local ServerStorage = game:GetService("ServerStorage")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Util = require(Shared.Util)

local DoorService = require(script.Parent.DoorService)

local MapBuilder = {}

local H = 12 -- altura do andar
local W2, D2 = 28, 18 -- meia largura / meia profundidade do prédio

local rng: Random
local mapInfo: any = nil

-- ===================== helpers =====================

local AssetsFolder = ServerStorage:FindFirstChild("Assets")

local function asset(name: string): Model?
	if not AssetsFolder then
		return nil
	end
	local m = AssetsFolder:FindFirstChild(name)
	if m and m:IsA("Model") then
		return m:Clone()
	end
	return nil
end

local function box(parent: Instance, name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material?, props: { [string]: any }?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if props then
		for k, v in props do
			(p :: any)[k] = v
		end
	end
	p.Parent = parent
	return p
end

local function cyl(parent: Instance, name: string, length: number, diameter: number, cf: CFrame, color: Color3, material: Enum.Material?): Part
	-- cilindro "em pé" (eixo Y)
	local p = box(parent, name, Vector3.new(length, diameter, diameter), cf * CFrame.Angles(0, 0, math.rad(90)), color, material)
	p.Shape = Enum.PartType.Cylinder
	return p
end

local function folder(parent: Instance, name: string): Folder
	local f = Instance.new("Folder")
	f.Name = name
	f.Parent = parent
	return f
end

local function label(part: BasePart, face: Enum.NormalId, text: string, color: Color3, textSize: number?)
	local gui = Instance.new("SurfaceGui")
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 30
	gui.LightInfluence = 1
	gui.Parent = part
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.Size = UDim2.fromScale(1, 1)
	t.Text = text
	t.TextColor3 = color
	t.TextScaled = textSize == nil
	if textSize then
		t.TextSize = textSize
	end
	t.FontFace = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Bold)
	t.Parent = gui
end

-- Parede reta com aberturas (portas/janelas).
-- axis "x": parede corre ao longo de X numa posição fixa de Z (local do prédio).
-- axis "z": parede corre ao longo de Z numa posição fixa de X.
type Opening = { c: number, w: number, b: number, h: number, kind: string? }

local function wall(parent: Instance, base: CFrame, axis: string, from: number, to: number, fixed: number, y0: number, height: number, thick: number, openings: { Opening }, color: Color3, material: Enum.Material, out: { any }?)
	local function seg(a: number, b: number, yb: number, hh: number)
		if b - a < 0.05 or hh < 0.05 then
			return
		end
		local mid = (a + b) / 2
		local size, pos
		if axis == "x" then
			size = Vector3.new(b - a, hh, thick)
			pos = Vector3.new(mid, y0 + yb + hh / 2, fixed)
		else
			size = Vector3.new(thick, hh, b - a)
			pos = Vector3.new(fixed, y0 + yb + hh / 2, mid)
		end
		box(parent, "Wall", size, base * CFrame.new(pos), color, material)
	end

	table.sort(openings, function(a, b)
		return a.c < b.c
	end)
	local cursor = from
	for _, o in openings do
		local a, b = o.c - o.w / 2, o.c + o.w / 2
		seg(cursor, a, 0, height)
		seg(a, b, 0, o.b)
		seg(a, b, o.b + o.h, height - (o.b + o.h))
		cursor = b
		if out then
			table.insert(out, { opening = o, axis = axis, fixed = fixed, y0 = y0 })
		end
	end
	seg(cursor, to, 0, height)
end

local WINDOW_DARK = Color3.fromRGB(18, 22, 28)
local WINDOW_LIT = Color3.fromRGB(255, 196, 120)

local function windowPane(parent: Instance, base: CFrame, axis: string, fixed: number, y0: number, o: Opening, thick: number)
	local lit = rng:NextNumber() < Config.World.LitWindowChance
	local size, pos
	if axis == "x" then
		size = Vector3.new(o.w, o.h, 0.2)
		pos = Vector3.new(o.c, y0 + o.b + o.h / 2, fixed)
	else
		size = Vector3.new(0.2, o.h, o.w)
		pos = Vector3.new(fixed, y0 + o.b + o.h / 2, o.c)
	end
	local pane = box(parent, if lit then "LitWindow" else "Window", size, base * CFrame.new(pos), if lit then WINDOW_LIT else WINDOW_DARK, if lit then Enum.Material.Neon else Enum.Material.Glass, {
		Transparency = if lit then 0.45 else 0.35,
		CastShadow = false,
	})
	-- caixilho
	local frameColor = Color3.fromRGB(70, 70, 72)
	if axis == "x" then
		box(parent, "Sill", Vector3.new(o.w + 0.6, 0.3, thick + 0.5), base * CFrame.new(o.c, y0 + o.b - 0.15, fixed), frameColor, Enum.Material.Concrete)
	else
		box(parent, "Sill", Vector3.new(thick + 0.5, 0.3, o.w + 0.6), base * CFrame.new(fixed, y0 + o.b - 0.15, o.c), frameColor, Enum.Material.Concrete)
	end
	return pane
end

-- ===================== mobília =====================

local function furniture(parent: Instance, base: CFrame, xs: number, xe: number, y0: number, apt: any)
	local wood = Color3.fromRGB(96, 70, 52)
	local fabric = Color3.fromRGB(88, 84, 80)
	local white = Color3.fromRGB(214, 210, 200)
	local dark = Color3.fromRGB(26, 26, 28)
	local cx = (xs + xe) / 2

	local function place(name: string, cf: CFrame, fallback: () -> ())
		local m = asset(name)
		if m then
			m:PivotTo(base * cf)
			m.Parent = parent
		else
			fallback()
		end
	end

	-- Sala (z de -10 a 4)
	place("Sofa", CFrame.new(cx, y0, 1.5) * CFrame.Angles(0, math.pi, 0), function()
		box(parent, "SofaBase", Vector3.new(7, 1.6, 2.6), base * CFrame.new(cx, y0 + 0.8, 1.8), fabric, Enum.Material.Fabric)
		box(parent, "SofaBack", Vector3.new(7, 2.2, 0.8), base * CFrame.new(cx, y0 + 2, 3.2), fabric, Enum.Material.Fabric)
	end)
	box(parent, "Rug", Vector3.new(7, 0.1, 5), base * CFrame.new(cx, y0 + 0.05, -2), Color3.fromRGB(90, 40, 38), Enum.Material.Fabric, { CanCollide = false })
	box(parent, "CoffeeTable", Vector3.new(3.5, 1.2, 2), base * CFrame.new(cx, y0 + 0.6, -1.5), wood, Enum.Material.Wood)
	place("TV", CFrame.new(cx, y0, -9.2), function()
		box(parent, "TVRack", Vector3.new(6, 1.6, 1.4), base * CFrame.new(cx, y0 + 0.8, -9.2), wood, Enum.Material.Wood)
		box(parent, "TV", Vector3.new(4.5, 2.6, 0.3), base * CFrame.new(cx, y0 + 3, -9.4), dark, Enum.Material.Glass)
	end)
	-- Cozinha americana encostada na parede lateral
	local kx = if apt.Index == 1 then xe - 1.3 else xs + 1.3
	box(parent, "Counter", Vector3.new(2.4, 3, 7), base * CFrame.new(kx, y0 + 1.5, -4), white, Enum.Material.Marble)
	place("Fridge", CFrame.new(kx, y0, 2), function()
		box(parent, "Fridge", Vector3.new(2.4, 6, 2.4), base * CFrame.new(kx, y0 + 3, 2), Color3.fromRGB(200, 200, 196), Enum.Material.Metal)
	end)

	-- Quarto (z de 4 a 18)
	place("Bed", CFrame.new(cx - 3, y0, 13), function()
		box(parent, "BedFrame", Vector3.new(5, 1.2, 7.5), base * CFrame.new(cx - 3, y0 + 0.6, 13.5), wood, Enum.Material.Wood)
		box(parent, "Mattress", Vector3.new(4.6, 0.8, 7), base * CFrame.new(cx - 3, y0 + 1.6, 13.5), Color3.fromRGB(170, 168, 160), Enum.Material.Fabric)
		box(parent, "Pillow", Vector3.new(3.6, 0.5, 1.2), base * CFrame.new(cx - 3, y0 + 2.2, 16.4), white, Enum.Material.Fabric)
		box(parent, "Headboard", Vector3.new(5.2, 3.5, 0.5), base * CFrame.new(cx - 3, y0 + 1.75, 17.4), wood, Enum.Material.Wood)
	end)
	place("Wardrobe", CFrame.new(cx + 5, y0, 16.2), function()
		box(parent, "Wardrobe", Vector3.new(5, 8, 2.4), base * CFrame.new(cx + 5, y0 + 4, 16.4), Color3.fromRGB(120, 92, 70), Enum.Material.Wood)
	end)
	box(parent, "Nightstand", Vector3.new(1.6, 1.8, 1.6), base * CFrame.new(cx + 0.4, y0 + 0.9, 16.6), wood, Enum.Material.Wood)
end

-- ===================== prédio =====================

local BUILDING_COLORS = {
	A = Color3.fromRGB(214, 202, 168),
	B = Color3.fromRGB(196, 152, 134),
	C = Color3.fromRGB(166, 180, 190),
}

local function buildBuilding(parent: Instance, letter: string, origin: CFrame, info: any)
	local model = Instance.new("Model")
	model.Name = "Bloco" .. letter
	model.Parent = parent

	local floors = Config.World.Floors
	local outer = BUILDING_COLORS[letter]
	local inner = Color3.fromRGB(206, 200, 188)
	local slabColor = Color3.fromRGB(120, 116, 110)
	local tile = Color3.fromRGB(150, 144, 132)
	local woodFloor = Color3.fromRGB(122, 92, 64)

	local building = {
		Letter = letter,
		Origin = origin,
		Floors = floors,
		Model = model,
	}
	table.insert(info.Buildings, building)

	for f = 0, floors - 1 do
		local y0 = f * H + 1
		local fm = Instance.new("Model")
		fm.Name = "Andar" .. (f + 1)
		fm.Parent = model

		-- Lajes
		if f == 0 then
			box(fm, "Slab", Vector3.new(W2 * 2, 1, D2 * 2), origin * CFrame.new(0, 0.5, 0), slabColor, Enum.Material.Concrete)
		else
			box(fm, "Slab", Vector3.new(44, 1, 36), origin * CFrame.new(6, y0 - 0.5, 0), slabColor, Enum.Material.Concrete)
			box(fm, "Landing", Vector3.new(12, 1, 6), origin * CFrame.new(-22, y0 - 0.5, -15), slabColor, Enum.Material.Concrete)
		end
		-- piso do corredor e dos apartamentos (acabamento)
		box(fm, "CorridorFloor", Vector3.new(44, 0.1, 8), origin * CFrame.new(6, y0 + 0.05, -14), tile, Enum.Material.Slate, { CanCollide = false })

		local wallH = H - 1
		local thick = 1

		-- Paredes externas
		-- Sul (corredor): janelas
		wall(fm, origin, "x", -W2, W2, -D2, y0, wallH, thick, {
			{ c = 0, w = 6, b = 3, h = 5, kind = "window" },
			{ c = 18, w = 6, b = 3, h = 5, kind = "window" },
			{ c = -22, w = 4, b = 6, h = 3, kind = "window" },
		}, outer, Enum.Material.Concrete)
		windowPane(fm, origin, "x", -D2, y0, { c = 0, w = 6, b = 3, h = 5 }, thick)
		windowPane(fm, origin, "x", -D2, y0, { c = 18, w = 6, b = 3, h = 5 }, thick)

		-- Norte (quartos)
		wall(fm, origin, "x", -W2, W2, D2, y0, wallH, thick, {
			{ c = -5, w = 6, b = 3, h = 5 },
			{ c = 17, w = 6, b = 3, h = 5 },
			{ c = -22, w = 4, b = 3, h = 4 },
		}, outer, Enum.Material.Concrete)
		windowPane(fm, origin, "x", D2, y0, { c = -5, w = 6, b = 3, h = 5 }, thick)
		windowPane(fm, origin, "x", D2, y0, { c = 17, w = 6, b = 3, h = 5 }, thick)

		-- Leste (entrada no térreo / janela nos outros)
		local eastOpenings: { Opening } = {
			{ c = -3, w = 6, b = 3, h = 5 },
			{ c = 11, w = 6, b = 3, h = 5 },
		}
		if f == 0 then
			table.insert(eastOpenings, { c = -14, w = 5, b = 0, h = 8 })
		else
			table.insert(eastOpenings, { c = -14, w = 4, b = 3, h = 5 })
		end
		wall(fm, origin, "z", -D2, D2, W2, y0, wallH, thick, eastOpenings, outer, Enum.Material.Concrete)
		windowPane(fm, origin, "z", W2, y0, { c = -3, w = 6, b = 3, h = 5 }, thick)
		windowPane(fm, origin, "z", W2, y0, { c = 11, w = 6, b = 3, h = 5 }, thick)
		if f == 0 then
			local door = DoorService.Create(fm, origin * CFrame.new(W2, y0, -14) * CFrame.Angles(0, math.pi / 2, 0), 5, 8, {
				Name = "Entrada Bloco " .. letter,
				Color = Color3.fromRGB(60, 62, 66),
				Material = Enum.Material.Metal,
				Swing = 1,
			})
			table.insert(info.Doors, door)
			-- marquise + placa
			local canopy = box(fm, "Canopy", Vector3.new(6, 0.8, 12), origin * CFrame.new(W2 + 3, y0 + 9.4, -14), Color3.fromRGB(80, 80, 82), Enum.Material.Concrete)
			local sign = box(fm, "Sign", Vector3.new(0.4, 2, 8), origin * CFrame.new(W2 + 0.7, y0 + 11.2 - 0.2, -14), Color3.fromRGB(30, 30, 32), Enum.Material.Metal)
			label(sign, Enum.NormalId.Right, "BLOCO " .. letter, Color3.fromRGB(230, 210, 170))
			local glow = Instance.new("PointLight")
			glow.Color = Util.Color(Config.World.StreetLightColor)
			glow.Range = 14
			glow.Brightness = 0.8
			glow.Shadows = false
			glow.Parent = canopy
			canopy:SetAttribute("FlickerLight", true)
			table.insert(info.Lights, canopy)
		else
			windowPane(fm, origin, "z", W2, y0, { c = -14, w = 4, b = 3, h = 5 }, thick)
		end

		-- Oeste (escada)
		wall(fm, origin, "z", -D2, D2, -W2, y0, wallH, thick, {
			{ c = 15, w = 3, b = 7, h = 3 },
		}, outer, Enum.Material.Concrete)

		-- Paredes internas
		-- parede da escada com o apto 1 (abre para o corredor)
		wall(fm, origin, "z", -10, D2, -16, y0, wallH, 0.6, {}, inner, Enum.Material.Plaster)
		-- parede central entre os lances da escada
		wall(fm, origin, "z", -12, 12, -22, y0, wallH, 0.4, {}, inner, Enum.Material.Plaster)

		-- parede do corredor com portas dos apartamentos
		wall(fm, origin, "x", -16, W2, -10, y0, wallH, 0.6, {
			{ c = -5, w = 4, b = 0, h = 7.5 },
			{ c = 17, w = 4, b = 0, h = 7.5 },
		}, inner, Enum.Material.Plaster)
		-- parede entre os dois apartamentos
		wall(fm, origin, "z", -10, D2, 6, y0, wallH, 0.6, {}, inner, Enum.Material.Plaster)

		-- Luz do corredor
		local lamp = box(fm, "CorridorLamp", Vector3.new(2, 0.3, 1), origin * CFrame.new(6, y0 + wallH - 0.2, -14), Color3.fromRGB(255, 220, 170), Enum.Material.Neon, { CastShadow = false })
		local pl = Instance.new("PointLight")
		pl.Color = Color3.fromRGB(255, 190, 120)
		pl.Range = 16
		pl.Brightness = 0.7
		pl.Shadows = false
		pl.Parent = lamp
		lamp:SetAttribute("FlickerLight", rng:NextNumber() < 0.6)
		table.insert(info.Lights, lamp)

		-- Apartamentos
		for i, span in { { -16, 6 }, { 6, W2 } } do
			local xs, xe = span[1], span[2]
			local cx = (xs + xe) / 2
			local number = (f + 1) * 100 + i
			local am = Instance.new("Model")
			am.Name = "Apto" .. number
			am.Parent = fm

			box(am, "Floor", Vector3.new(xe - xs - 0.6, 0.1, 27.4), origin * CFrame.new(cx, y0 + 0.05, 4), woodFloor, Enum.Material.WoodPlanks, { CanCollide = false })

			-- parede interna sala/quarto com passagem
			local doorX = if i == 1 then cx + 6 else cx - 6
			wall(am, origin, "x", xs, xe, 4, y0, wallH, 0.4, {
				{ c = doorX, w = 4, b = 0, h = 7.5 },
			}, inner, Enum.Material.Plaster)

			-- porta do apartamento (abre para dentro)
			local aptDoor = DoorService.Create(am, origin * CFrame.new(cx, y0, -10), 4, 7.5, {
				Name = "Apto " .. number,
				Color = Color3.fromRGB(110, 78, 54),
				Material = Enum.Material.Wood,
				Swing = -1,
				Number = tostring(number),
			})
			table.insert(info.Doors, aptDoor)
			-- porta do quarto
			local roomDoor = DoorService.Create(am, origin * CFrame.new(doorX, y0, 4), 4, 7.5, {
				Name = "Quarto",
				Color = Color3.fromRGB(196, 190, 176),
				Material = Enum.Material.Wood,
				Swing = -1,
			})
			table.insert(info.Doors, roomDoor)

			local apt = {
				Id = letter .. "-" .. number,
				Building = letter,
				Floor = f + 1,
				Number = number,
				Index = i,
				Model = am,
				FloorY = y0,
				-- pontos (no mundo) onde corpos podem aparecer
				BodySpots = {
					(origin * CFrame.new(cx - 2, y0 + 0.2, -5)).Position,
					(origin * CFrame.new(cx + 2, y0 + 0.2, 0)).Position,
					(origin * CFrame.new(cx + 1, y0 + 0.2, 9)).Position,
					(origin * CFrame.new(cx - 3, y0 + 0.2, 8.5)).Position,
				},
				Center = (origin * CFrame.new(cx, y0 + 3, 0)).Position,
				Light = nil :: BasePart?,
			}
			furniture(am, origin, xs, xe, y0, apt)

			-- luminária do apartamento (algumas acesas)
			local aLamp = box(am, "CeilingLamp", Vector3.new(1.4, 0.4, 1.4), origin * CFrame.new(cx, y0 + wallH - 0.3, -3), Color3.fromRGB(255, 214, 160), Enum.Material.Neon, { CastShadow = false })
			local apl = Instance.new("PointLight")
			apl.Color = Color3.fromRGB(255, 180, 110)
			apl.Range = 14
			apl.Brightness = 0.6
			apl.Shadows = false
			apl.Enabled = rng:NextNumber() < 0.35
			apl.Parent = aLamp
			if not apl.Enabled then
				aLamp.Material = Enum.Material.SmoothPlastic
				aLamp.Color = Color3.fromRGB(60, 58, 54)
			else
				aLamp:SetAttribute("FlickerLight", rng:NextNumber() < 0.5)
				table.insert(info.Lights, aLamp)
			end
			apt.Light = aLamp

			table.insert(info.Apartments, apt)
			table.insert(info.MonsterNodes, apt.Center)
		end

		-- corredor como nó de navegação
		table.insert(info.MonsterNodes, (origin * CFrame.new(6, y0 + 3, -14)).Position)
		table.insert(info.MonsterNodes, (origin * CFrame.new(-22, y0 + 3, -15)).Position)

		-- Escadas (rampas suaves: funcionam bem com pathfinding e celular)
		if f <= floors - 2 then
			local function ramp(a: Vector3, b: Vector3, width: number)
				local wa, wb = (origin * CFrame.new(a)).Position, (origin * CFrame.new(b)).Position
				local mid = (wa + wb) / 2
				local cf = CFrame.lookAt(mid, wb) * CFrame.new(0, -0.5, 0)
				box(fm, "Stair", Vector3.new(width, 1, (wb - wa).Magnitude + 0.6), cf, slabColor, Enum.Material.Concrete)
			end
			ramp(Vector3.new(-25, y0, -12), Vector3.new(-25, y0 + H / 2, 12), 6)
			box(fm, "MidLanding", Vector3.new(12, 1, 6), origin * CFrame.new(-22, y0 + H / 2 - 0.5, 15), slabColor, Enum.Material.Concrete)
			ramp(Vector3.new(-19, y0 + H / 2, 12), Vector3.new(-19, y0 + H, -12), 6)
		end
	end

	-- Cobertura
	local roofY = floors * H
	box(model, "Roof", Vector3.new(W2 * 2 + 1, 1, D2 * 2 + 1), origin * CFrame.new(0, roofY + 0.5, 0), slabColor, Enum.Material.Concrete)
	for _, s in { { 0, D2 + 0.25, W2 * 2 + 1.5, 0.5 }, { 0, -D2 - 0.25, W2 * 2 + 1.5, 0.5 } } do
		box(model, "Parapet", Vector3.new(s[3], 2.5, s[4]), origin * CFrame.new(s[1], roofY + 2.25, s[2]), outer, Enum.Material.Concrete)
	end
	box(model, "Parapet", Vector3.new(0.5, 2.5, D2 * 2), origin * CFrame.new(W2 + 0.25, roofY + 2.25, 0), outer, Enum.Material.Concrete)
	box(model, "Parapet", Vector3.new(0.5, 2.5, D2 * 2), origin * CFrame.new(-W2 - 0.25, roofY + 2.25, 0), outer, Enum.Material.Concrete)
	-- caixa d'água
	box(model, "WaterTankBase", Vector3.new(12, 6, 10), origin * CFrame.new(-22, roofY + 4, 0), outer, Enum.Material.Concrete)
	box(model, "WaterTank", Vector3.new(10, 4, 8), origin * CFrame.new(-22, roofY + 9, 0), Color3.fromRGB(40, 70, 110), Enum.Material.Plastic)
	cyl(model, "Antenna", 10, 0.3, origin * CFrame.new(14, roofY + 6, 8), Color3.fromRGB(90, 90, 90), Enum.Material.Metal)
	-- faixa decorativa no térreo
	box(model, "BaseBand", Vector3.new(W2 * 2 + 0.6, 3, D2 * 2 + 0.6), origin * CFrame.new(0, 1.5, 0), Color3.fromRGB(70, 68, 66), Enum.Material.Slate, { CanCollide = false, CanQuery = false, Transparency = 0 })
	-- (a faixa fica por fora das paredes; o interior não é afetado porque as paredes têm 1 stud)

	building.Bounds = { Min = Vector3.new(-W2, 0, -D2), Max = Vector3.new(W2, roofY + 1, D2) }
	return building
end

-- ===================== exterior =====================

local function streetLight(parent: Instance, pos: Vector3, facing: number, info: any)
	local m = asset("StreetLight")
	local lampPart: BasePart
	if m then
		m:PivotTo(CFrame.new(pos) * CFrame.Angles(0, facing, 0))
		m.Parent = parent
		lampPart = (m:FindFirstChild("Lamp", true) or m.PrimaryPart or m:FindFirstChildWhichIsA("BasePart", true)) :: BasePart
	else
		m = Instance.new("Model")
		m.Name = "Poste"
		m.Parent = parent
		local base = CFrame.new(pos) * CFrame.Angles(0, facing, 0)
		local gray = Color3.fromRGB(70, 72, 74)
		cyl(m, "Pole", 15, 0.7, base * CFrame.new(0, 7.5, 0), gray, Enum.Material.Metal)
		box(m, "Arm", Vector3.new(0.4, 0.4, 4), base * CFrame.new(0, 14.8, -2), gray, Enum.Material.Metal)
		box(m, "Housing", Vector3.new(1.4, 0.6, 2.2), base * CFrame.new(0, 14.7, -4), Color3.fromRGB(50, 50, 52), Enum.Material.Metal)
		lampPart = box(m, "Lamp", Vector3.new(1, 0.2, 1.6), base * CFrame.new(0, 14.35, -4), Util.Color(Config.World.StreetLightColor), Enum.Material.Neon, { CastShadow = false })
	end
	assert(m)
	local light = Instance.new("SpotLight")
	light.Face = Enum.NormalId.Bottom
	light.Angle = 120
	light.Range = Config.World.StreetLightRange
	light.Brightness = Config.World.StreetLightBrightness
	light.Color = Util.Color(Config.World.StreetLightColor)
	light.Shadows = rng:NextNumber() < 0.35
	light.Parent = lampPart
	local halo = Instance.new("PointLight")
	halo.Range = 7
	halo.Brightness = 0.5
	halo.Color = light.Color
	halo.Shadows = false
	halo.Parent = lampPart
	lampPart:SetAttribute("FlickerLight", rng:NextNumber() < Config.World.FlickerChance)
	lampPart:SetAttribute("StreetLight", true)
	table.insert(info.Lights, lampPart)
	table.insert(info.StreetLights, m)
	return m
end

local function tree(parent: Instance, pos: Vector3)
	local m = asset("Tree")
	if m then
		m:PivotTo(CFrame.new(pos) * CFrame.Angles(0, rng:NextNumber() * math.pi * 2, 0))
		m.Parent = parent
		return
	end
	local t = Instance.new("Model")
	t.Name = "Arvore"
	t.Parent = parent
	local h = rng:NextNumber(7, 11)
	cyl(t, "Trunk", h, 1.1, CFrame.new(pos + Vector3.new(0, h / 2, 0)), Color3.fromRGB(64, 48, 36), Enum.Material.Wood)
	for _ = 1, 3 do
		local s = rng:NextNumber(6, 9)
		local leaf = box(t, "Leaves", Vector3.new(s, s, s), CFrame.new(pos + Vector3.new(rng:NextNumber(-2, 2), h + rng:NextNumber(-1, 2), rng:NextNumber(-2, 2))), Color3.fromRGB(28, 44, 30), Enum.Material.Grass)
		leaf.Shape = Enum.PartType.Ball
		leaf.CastShadow = true
	end
end

local function car(parent: Instance, cf: CFrame)
	local m = asset("Car")
	if m then
		m:PivotTo(cf)
		m.Parent = parent
		return
	end
	local c = Instance.new("Model")
	c.Name = "Carro"
	c.Parent = parent
	local colors = { Color3.fromRGB(150, 150, 154), Color3.fromRGB(40, 40, 44), Color3.fromRGB(110, 30, 30), Color3.fromRGB(200, 200, 196), Color3.fromRGB(40, 60, 90) }
	local col = colors[rng:NextInteger(1, #colors)]
	box(c, "Body", Vector3.new(6, 2, 12), cf * CFrame.new(0, 1.6, 0), col, Enum.Material.SmoothPlastic)
	box(c, "Cabin", Vector3.new(5.6, 1.8, 6), cf * CFrame.new(0, 3.5, 0.5), Color3.fromRGB(20, 24, 30), Enum.Material.Glass, { Transparency = 0.2 })
	for _, o in { { -2.8, -4 }, { 2.8, -4 }, { -2.8, 4 }, { 2.8, 4 } } do
		local w = box(c, "Wheel", Vector3.new(1, 2, 2), cf * CFrame.new(o[1], 1, o[2]), Color3.fromRGB(20, 20, 20), Enum.Material.Rubber)
		w.Shape = Enum.PartType.Cylinder
	end
end

local function buildVan(parent: Instance, cf: CFrame, info: any)
	local van = asset("Van")
	if van then
		van:PivotTo(cf)
		van.Name = "VanIML"
		van.Parent = parent
	else
		van = Instance.new("Model")
		van.Name = "VanIML"
		van.Parent = parent
		local white = Color3.fromRGB(226, 226, 222)
		local black = Color3.fromRGB(18, 18, 20)
		local body = box(van, "Body", Vector3.new(7, 7, 14), cf * CFrame.new(0, 4.6, 1.5), white, Enum.Material.SmoothPlastic)
		box(van, "Cab", Vector3.new(7, 5, 4), cf * CFrame.new(0, 3.6, -7.5), white, Enum.Material.SmoothPlastic)
		box(van, "Windshield", Vector3.new(6.4, 2.4, 0.3), cf * CFrame.new(0, 5, -9.4), Color3.fromRGB(16, 20, 26), Enum.Material.Glass, { Transparency = 0.15 })
		box(van, "Stripe", Vector3.new(7.1, 1, 18), cf * CFrame.new(0, 3, -0.5), black, Enum.Material.SmoothPlastic)
		label(body, Enum.NormalId.Left, "I.M.L.", black)
		label(body, Enum.NormalId.Right, "I.M.L.", black)
		label(body, Enum.NormalId.Top, "IML", black)
		for _, o in { { -3.5, -6.5 }, { 3.5, -6.5 }, { -3.5, 5.5 }, { 3.5, 5.5 } } do
			local w = box(van, "Wheel", Vector3.new(1.2, 2.6, 2.6), cf * CFrame.new(o[1], 1.3, o[2]), Color3.fromRGB(18, 18, 18), Enum.Material.Rubber)
			w.Shape = Enum.PartType.Cylinder
		end
		-- portas traseiras abertas
		box(van, "RearDoorL", Vector3.new(0.3, 6, 3.4), cf * CFrame.new(-3.6, 4.6, 10.2) * CFrame.Angles(0, math.rad(-15), 0), white, Enum.Material.SmoothPlastic)
		box(van, "RearDoorR", Vector3.new(0.3, 6, 3.4), cf * CFrame.new(3.6, 4.6, 10.2) * CFrame.Angles(0, math.rad(15), 0), white, Enum.Material.SmoothPlastic)
		-- giroflex apagado/fraco
		local bar = box(van, "LightBar", Vector3.new(4, 0.5, 1), cf * CFrame.new(0, 6.3, -7.8), Color3.fromRGB(120, 20, 20), Enum.Material.Neon)
		local pl = Instance.new("PointLight")
		pl.Color = Color3.fromRGB(255, 40, 40)
		pl.Range = 12
		pl.Brightness = 0.6
		pl.Parent = bar
		bar:SetAttribute("SirenLight", true)
		-- maca dentro
		box(van, "Stretcher", Vector3.new(2.4, 0.4, 7), cf * CFrame.new(0, 2.4, 4), Color3.fromRGB(160, 160, 160), Enum.Material.Metal)
	end
	assert(van)

	local zone = box(parent, "VanDropZone", Vector3.new(10, 8, 8), cf * CFrame.new(0, 4, 13), Color3.new(1, 1, 1), Enum.Material.SmoothPlastic, {
		Transparency = 1,
		CanCollide = false,
		CanQuery = true,
		CanTouch = true,
	})
	info.Van = van
	info.VanDropZone = zone
	-- contador de corpos dentro da van (visual)
	info.VanBodySlots = {}
	for i = 1, 12 do
		local row = (i - 1) // 4
		local col = (i - 1) % 4
		table.insert(info.VanBodySlots, cf * CFrame.new(-1.8 + col * 1.2, 2.3 + row * 0.9, 1 + (col % 2) * 2) * CFrame.Angles(0, 0, 0))
	end
end

local function buildExterior(parent: Instance, info: any)
	local ground = Color3.fromRGB(38, 46, 34)
	local asphalt = Color3.fromRGB(40, 40, 42)
	local walk = Color3.fromRGB(110, 106, 100)
	local wallC = Color3.fromRGB(150, 140, 124)

	box(parent, "Ground", Vector3.new(420, 2, 380), CFrame.new(0, -1, 0), ground, Enum.Material.Grass)
	-- ruas internas
	box(parent, "MainRoad", Vector3.new(16, 0.2, 208), CFrame.new(0, 0.1, 36), asphalt, Enum.Material.Asphalt)
	box(parent, "CrossRoad", Vector3.new(144, 0.2, 16), CFrame.new(0, 0.1, -44), asphalt, Enum.Material.Asphalt)
	box(parent, "SideWalkW", Vector3.new(4, 0.5, 190), CFrame.new(-10, 0.25, 45), walk, Enum.Material.Concrete)
	box(parent, "SideWalkE", Vector3.new(4, 0.5, 190), CFrame.new(10, 0.25, 45), walk, Enum.Material.Concrete)
	box(parent, "SideWalkN", Vector3.new(144, 0.5, 4), CFrame.new(0, 0.25, -54), walk, Enum.Material.Concrete)
	-- faixas da rua
	for z = -50, 130, 14 do
		box(parent, "RoadMark", Vector3.new(0.5, 0.05, 6), CFrame.new(0, 0.23, z), Color3.fromRGB(190, 170, 110), Enum.Material.SmoothPlastic, { CanCollide = false })
	end
	-- calçada até as portas dos blocos
	box(parent, "PathA", Vector3.new(4, 0.5, 8), CFrame.new(-70, 0.25, -44), walk, Enum.Material.Concrete)
	box(parent, "PathC", Vector3.new(4, 0.5, 8), CFrame.new(70, 0.25, -44), walk, Enum.Material.Concrete)

	-- Estacionamento
	box(parent, "Parking", Vector3.new(120, 0.2, 26), CFrame.new(0, 0.1, -20 + 0), asphalt, Enum.Material.Asphalt)
	for x = -54, 54, 9 do
		if math.abs(x) > 9 then
			box(parent, "ParkMark", Vector3.new(0.3, 0.05, 10), CFrame.new(x, 0.23, -16), Color3.fromRGB(200, 200, 196), Enum.Material.SmoothPlastic, { CanCollide = false })
			if rng:NextNumber() < 0.45 then
				car(parent, CFrame.new(x + 4.5, 0.2, -16) * CFrame.Angles(0, if rng:NextNumber() < 0.5 then 0 else math.pi, 0))
			end
		end
	end
	table.insert(info.Zones, { Name = "estacionamento", Min = Vector3.new(-60, -5, -34), Max = Vector3.new(60, 30, -6) })

	-- Muro perimetral
	local hx, hz, wh = 160, 140, 9
	box(parent, "WallN", Vector3.new(hx * 2, wh, 2), CFrame.new(0, wh / 2, -hz), wallC, Enum.Material.Concrete)
	box(parent, "WallW", Vector3.new(2, wh, hz * 2), CFrame.new(-hx, wh / 2, 0), wallC, Enum.Material.Concrete)
	box(parent, "WallE", Vector3.new(2, wh, hz * 2), CFrame.new(hx, wh / 2, 0), wallC, Enum.Material.Concrete)
	box(parent, "WallS1", Vector3.new(hx - 14, wh, 2), CFrame.new(-(hx + 14) / 2, wh / 2, hz), wallC, Enum.Material.Concrete)
	box(parent, "WallS2", Vector3.new(hx - 14, wh, 2), CFrame.new((hx + 14) / 2, wh / 2, hz), wallC, Enum.Material.Concrete)
	-- cerca elétrica
	for i = 0, 3 do
		local y = wh + 0.4 + i * 0.5
		for _, s in { { Vector3.new(hx * 2, 0.08, 0.08), Vector3.new(0, y, -hz) }, { Vector3.new(0.08, 0.08, hz * 2), Vector3.new(-hx, y, 0) }, { Vector3.new(0.08, 0.08, hz * 2), Vector3.new(hx, y, 0) } } do
			box(parent, "Fence", s[1], CFrame.new(s[2]), Color3.fromRGB(30, 30, 30), Enum.Material.Metal, { CanCollide = false, CastShadow = false })
		end
	end
	-- Portão (emperrado, meio aberto) + barreira invisível: ninguém sai
	box(parent, "GateL", Vector3.new(14, 8, 0.6), CFrame.new(-12, 4.2, hz + 1.5), Color3.fromRGB(46, 48, 50), Enum.Material.DiamondPlate)
	box(parent, "GateR", Vector3.new(14, 8, 0.6), CFrame.new(16, 4.2, hz + 1.5), Color3.fromRGB(46, 48, 50), Enum.Material.DiamondPlate)
	box(parent, "GateBarrier", Vector3.new(30, 40, 1), CFrame.new(0, 20, hz + 3), Color3.new(), Enum.Material.SmoothPlastic, { Transparency = 1 })
	-- rua de fora (só visual)
	box(parent, "Street", Vector3.new(420, 0.2, 30), CFrame.new(0, 0.1, hz + 18), asphalt, Enum.Material.Asphalt)

	-- Portaria
	local booth = Instance.new("Model")
	booth.Name = "Portaria"
	booth.Parent = parent
	local bcf = CFrame.new(26, 0, hz - 12)
	box(booth, "Floor", Vector3.new(12, 1, 10), bcf * CFrame.new(0, 0.5, 0), Color3.fromRGB(120, 116, 110), Enum.Material.Concrete)
	wall(booth, bcf, "x", -6, 6, -5, 1, 8, 0.6, { { c = 0, w = 6, b = 3, h = 4 } }, Color3.fromRGB(190, 184, 170), Enum.Material.Concrete)
	wall(booth, bcf, "x", -6, 6, 5, 1, 8, 0.6, { { c = 0, w = 8, b = 3, h = 4 } }, Color3.fromRGB(190, 184, 170), Enum.Material.Concrete)
	wall(booth, bcf, "z", -5, 5, 6, 1, 8, 0.6, {}, Color3.fromRGB(190, 184, 170), Enum.Material.Concrete)
	wall(booth, bcf, "z", -5, 5, -6, 1, 8, 0.6, { { c = 0, w = 4, b = 0, h = 7 } }, Color3.fromRGB(190, 184, 170), Enum.Material.Concrete)
	box(booth, "Roof", Vector3.new(14, 0.8, 12), bcf * CFrame.new(0, 9.4, 0), Color3.fromRGB(70, 70, 72), Enum.Material.Concrete)
	box(booth, "Desk", Vector3.new(8, 3, 2), bcf * CFrame.new(0, 2.5, 3.6), Color3.fromRGB(90, 70, 52), Enum.Material.Wood)
	local monitor = box(booth, "Monitor", Vector3.new(2, 1.6, 0.3), bcf * CFrame.new(-1.5, 4.8, 3.6), Color3.fromRGB(110, 150, 170), Enum.Material.Neon)
	monitor:SetAttribute("FlickerLight", true)
	local mpl = Instance.new("PointLight")
	mpl.Range = 8
	mpl.Brightness = 0.6
	mpl.Color = Color3.fromRGB(140, 190, 220)
	mpl.Parent = monitor
	table.insert(info.Lights, monitor)
	table.insert(info.Doors, DoorService.Create(booth, bcf * CFrame.new(-6, 1, 0) * CFrame.Angles(0, math.pi / 2, 0), 4, 7, { Name = "Portaria", Color = Color3.fromRGB(90, 90, 92), Swing = 1 }))
	table.insert(info.Zones, { Name = "portaria", Min = Vector3.new(10, -5, hz - 30), Max = Vector3.new(40, 30, hz) })

	-- Parquinho
	local pq = Instance.new("Model")
	pq.Name = "Parquinho"
	pq.Parent = parent
	local pcf = CFrame.new(70, 0, 70)
	box(pq, "Sand", Vector3.new(36, 0.4, 30), pcf * CFrame.new(0, 0.2, 0), Color3.fromRGB(150, 130, 96), Enum.Material.Sand)
	-- balanço
	for _, x in { -8, 0 } do
		box(pq, "SwingPost", Vector3.new(0.5, 9, 0.5), pcf * CFrame.new(x - 4, 4.5, -8), Color3.fromRGB(150, 50, 40), Enum.Material.Metal)
	end
	box(pq, "SwingTop", Vector3.new(9, 0.5, 0.5), pcf * CFrame.new(-8, 9, -8), Color3.fromRGB(150, 50, 40), Enum.Material.Metal)
	box(pq, "SwingSeat", Vector3.new(2, 0.3, 1), pcf * CFrame.new(-8, 2.5, -8) * CFrame.Angles(math.rad(8), 0, 0), Color3.fromRGB(40, 40, 40), Enum.Material.Rubber)
	box(pq, "SwingRope", Vector3.new(0.1, 6.5, 0.1), pcf * CFrame.new(-8.8, 5.8, -8), Color3.fromRGB(80, 80, 80), Enum.Material.Metal, { CanCollide = false })
	box(pq, "SwingRope", Vector3.new(0.1, 6.5, 0.1), pcf * CFrame.new(-7.2, 5.8, -8), Color3.fromRGB(80, 80, 80), Enum.Material.Metal, { CanCollide = false })
	-- escorregador
	box(pq, "SlideTower", Vector3.new(4, 6, 4), pcf * CFrame.new(8, 3, 4), Color3.fromRGB(60, 90, 130), Enum.Material.Plastic)
	box(pq, "Slide", Vector3.new(2.6, 0.4, 10), pcf * CFrame.new(8, 3, -4.5) * CFrame.Angles(math.rad(-30), 0, 0), Color3.fromRGB(180, 150, 40), Enum.Material.Plastic)
	table.insert(info.Zones, { Name = "parquinho", Min = Vector3.new(50, -5, 52), Max = Vector3.new(90, 30, 88) })

	-- Churrasqueira / salão de festas
	local sf = Instance.new("Model")
	sf.Name = "Churrasqueira"
	sf.Parent = parent
	local scf = CFrame.new(-70, 0, 70)
	box(sf, "Floor", Vector3.new(30, 1, 22), scf * CFrame.new(0, 0.5, 0), Color3.fromRGB(140, 120, 100), Enum.Material.Slate)
	box(sf, "Roof", Vector3.new(32, 1, 24), scf * CFrame.new(0, 10.5, 0), Color3.fromRGB(110, 60, 40), Enum.Material.Brick)
	for _, o in { { -14, -10 }, { 14, -10 }, { -14, 10 }, { 14, 10 } } do
		box(sf, "Pillar", Vector3.new(1.2, 9, 1.2), scf * CFrame.new(o[1], 5.5, o[2]), Color3.fromRGB(200, 190, 170), Enum.Material.Concrete)
	end
	box(sf, "Grill", Vector3.new(6, 6, 3), scf * CFrame.new(0, 4, 9), Color3.fromRGB(120, 60, 40), Enum.Material.Brick)
	box(sf, "Table", Vector3.new(14, 0.6, 4), scf * CFrame.new(0, 3.5, -2), Color3.fromRGB(90, 70, 52), Enum.Material.Wood)
	box(sf, "TableLegs", Vector3.new(12, 3, 2), scf * CFrame.new(0, 2, -2), Color3.fromRGB(70, 52, 40), Enum.Material.Wood)
	local bulb = box(sf, "Bulb", Vector3.new(0.6, 0.6, 0.6), scf * CFrame.new(0, 9.5, 0), Color3.fromRGB(255, 200, 130), Enum.Material.Neon, { CastShadow = false })
	local bpl = Instance.new("PointLight")
	bpl.Range = 18
	bpl.Brightness = 0.8
	bpl.Color = Color3.fromRGB(255, 180, 110)
	bpl.Parent = bulb
	bulb:SetAttribute("FlickerLight", true)
	table.insert(info.Lights, bulb)
	table.insert(info.Zones, { Name = "churrasqueira", Min = Vector3.new(-90, -5, 55), Max = Vector3.new(-50, 30, 85) })

	-- Lixeiras e caixas
	for _, p in { Vector3.new(-14, 0, 120), Vector3.new(14, 0, 100), Vector3.new(-40, 0, -60), Vector3.new(44, 0, -60) } do
		box(parent, "Lixeira", Vector3.new(3, 4, 3), CFrame.new(p + Vector3.new(0, 2, 0)), Color3.fromRGB(30, 70, 40), Enum.Material.Plastic)
	end

	-- Postes
	local lightsFolder = folder(parent, "Postes")
	for z = -30, 130, 32 do
		streetLight(lightsFolder, Vector3.new(-12.5, 0.5, z), math.pi / 2, info)
		streetLight(lightsFolder, Vector3.new(12.5, 0.5, z + 16), -math.pi / 2, info)
	end
	for _, x in { -60, -30, 30, 60 } do
		streetLight(lightsFolder, Vector3.new(x, 0.5, -56.5), math.pi, info)
	end
	streetLight(lightsFolder, Vector3.new(60, 0.5, 54), math.pi / 2, info)
	streetLight(lightsFolder, Vector3.new(-60, 0.5, 54), -math.pi / 2, info)
	streetLight(lightsFolder, Vector3.new(-120, 0.5, 20), math.pi / 2, info)
	streetLight(lightsFolder, Vector3.new(120, 0.5, 20), -math.pi / 2, info)

	-- Árvores ao longo do muro
	local treeFolder = folder(parent, "Arvores")
	for i = 1, 34 do
		local side = rng:NextInteger(1, 4)
		local p
		if side == 1 then
			p = Vector3.new(rng:NextNumber(-150, 150), 0, -132)
		elseif side == 2 then
			p = Vector3.new(-152, 0, rng:NextNumber(-130, 130))
		elseif side == 3 then
			p = Vector3.new(152, 0, rng:NextNumber(-130, 130))
		else
			p = Vector3.new(rng:NextNumber(30, 150) * (if rng:NextNumber() < 0.5 then -1 else 1), 0, rng:NextNumber(100, 130))
		end
		if not (i > 30 and math.abs(p.X) < 40) then
			tree(treeFolder, p)
		end
	end

	-- nós externos para o monstro
	for _, p in {
		Vector3.new(0, 3, 100), Vector3.new(0, 3, 40), Vector3.new(0, 3, -44), Vector3.new(-60, 3, -44), Vector3.new(60, 3, -44),
		Vector3.new(-120, 3, -100), Vector3.new(120, 3, -100), Vector3.new(-130, 3, 100), Vector3.new(130, 3, 100),
		Vector3.new(-70, 3, 70), Vector3.new(70, 3, 70), Vector3.new(-40, 3, 10), Vector3.new(40, 3, 10),
		Vector3.new(-120, 3, 40), Vector3.new(120, 3, 40),
	} do
		table.insert(info.MonsterNodes, p)
	end
end

-- ===================== API =====================

function MapBuilder.Build()
	if mapInfo then
		return mapInfo
	end
	rng = Random.new(Config.World.Seed)

	local old = workspace:FindFirstChild("Map")
	if old then
		old:Destroy()
	end
	local map = Instance.new("Model")
	map.Name = "Map"

	local info = {
		Model = map,
		Buildings = {},
		Apartments = {},
		Doors = {},
		Lights = {},
		StreetLights = {},
		MonsterNodes = {},
		Zones = {},
		PlayerSpawns = {},
		Van = nil :: Model?,
		VanDropZone = nil :: BasePart?,
		VanBodySlots = {},
		MenuCameras = {},
	}

	local doorsFolder = folder(map, "Doors")
	DoorService.SetFolder(doorsFolder)
	local buildingsFolder = folder(map, "Blocos")
	local exterior = folder(map, "Exterior")

	buildBuilding(buildingsFolder, "A", CFrame.new(-100, 0, -30), info)
	buildBuilding(buildingsFolder, "B", CFrame.new(-14, 0, -95) * CFrame.Angles(0, -math.pi / 2, 0), info)
	buildBuilding(buildingsFolder, "C", CFrame.new(100, 0, -30) * CFrame.Angles(0, math.pi, 0), info)
	buildExterior(exterior, info)
	buildVan(exterior, CFrame.new(0, 0, 112) * CFrame.Angles(0, math.pi, 0), info)

	for i = 0, 3 do
		table.insert(info.PlayerSpawns, CFrame.new(-6 + i * 4, 3, 95) * CFrame.Angles(0, 0, 0))
	end

	-- câmeras do menu (vistas cinematográficas do condomínio)
	info.MenuCameras = {
		{ From = CFrame.lookAt(Vector3.new(30, 16, 128), Vector3.new(-20, 10, -40)), To = CFrame.lookAt(Vector3.new(-10, 18, 126), Vector3.new(-40, 12, -50)) },
		{ From = CFrame.lookAt(Vector3.new(-40, 8, 20), Vector3.new(-100, 22, -30)), To = CFrame.lookAt(Vector3.new(-20, 10, 0), Vector3.new(-100, 28, -40)) },
		{ From = CFrame.lookAt(Vector3.new(50, 6, -10), Vector3.new(100, 20, -40)), To = CFrame.lookAt(Vector3.new(30, 8, 20), Vector3.new(96, 26, -40)) },
	}
	local camFolder = folder(map, "MenuCameras")
	for i, c in info.MenuCameras do
		local v = Instance.new("CFrameValue")
		v.Name = "Shot" .. i
		v.Value = c.From
		v:SetAttribute("To", c.To)
		v.Parent = camFolder
	end

	-- etiqueta das luzes para o cliente controlar o piscar
	for _, l in info.Lights do
		l:AddTag("WS_Light")
	end

	map:SetAttribute("Built", true)
	map.Parent = workspace
	mapInfo = info
	return info
end

function MapBuilder.Get()
	return mapInfo
end

-- Descreve um lugar em português ("Bloco A, 2º andar", "estacionamento"...)
function MapBuilder.Describe(pos: Vector3): string
	if not mapInfo then
		return "aqui"
	end
	for _, b in mapInfo.Buildings do
		local lp = b.Origin:PointToObjectSpace(pos)
		if math.abs(lp.X) <= W2 + 1 and math.abs(lp.Z) <= D2 + 1 and lp.Y < b.Floors * H + 2 then
			local floor = math.clamp(math.floor((lp.Y - 1) / H) + 1, 1, b.Floors)
			if lp.Z > -10 then
				local num = floor * 100 + (if lp.X < 6 then 1 else 2)
				return string.format("bloco %s, apê %d", b.Letter, num)
			end
			if lp.X < -16 then
				return string.format("escada do bloco %s", b.Letter)
			end
			return string.format("bloco %s, %dº andar", b.Letter, floor)
		end
	end
	for _, z in mapInfo.Zones do
		if pos.X >= z.Min.X and pos.X <= z.Max.X and pos.Z >= z.Min.Z and pos.Z <= z.Max.Z then
			return z.Name
		end
	end
	if pos.Z > 90 then
		return "perto da van"
	end
	return "pátio"
end

-- Retorna (building, floor) ou nil
function MapBuilder.IsInside(pos: Vector3): boolean
	if not mapInfo then
		return false
	end
	for _, b in mapInfo.Buildings do
		local lp = b.Origin:PointToObjectSpace(pos)
		if math.abs(lp.X) <= W2 and math.abs(lp.Z) <= D2 and lp.Y < b.Floors * H then
			return true
		end
	end
	return false
end

return MapBuilder
