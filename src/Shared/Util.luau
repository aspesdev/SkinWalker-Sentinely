--[[
	==================== WALKER SENTINELY ====================
	ARQUIVO: Util (ModuleScript)
	LOCAL NO EXPLORER: ReplicatedStorage > Shared > Util
	O QUE FAZ: Funções de ajuda: ler/escrever caminho "A.B.C" em tabelas (usado pelo painel Config),
	  listar todas as opções, copiar tabelas, embaralhar, formatar tempo, cor e linha de visão.
	DEPENDE DE: nada.
	INSTRUÇÕES PARA O ROBLOX ASSISTANT:
	  - Funções puras; pode adicionar novas aqui sem quebrar nada.
	  - SetPath só altera chaves que já existem e com o mesmo tipo (segurança do painel).
]]

local Util = {}

-- Lê um valor em uma tabela usando caminho "A.B.C"
function Util.GetPath(root: any, path: string): any
	local node = root
	for key in string.gmatch(path, "[^%.]+") do
		if type(node) ~= "table" then
			return nil
		end
		node = node[tonumber(key) or key]
	end
	return node
end

-- Escreve um valor em uma tabela usando caminho "A.B.C" (somente se a chave já existir)
function Util.SetPath(root: any, path: string, value: any): boolean
	local keys = {}
	for key in string.gmatch(path, "[^%.]+") do
		table.insert(keys, tonumber(key) or key)
	end
	local node = root
	for i = 1, #keys - 1 do
		node = node[keys[i]]
		if type(node) ~= "table" then
			return false
		end
	end
	local last = keys[#keys]
	if node[last] == nil then
		return false
	end
	if type(node[last]) ~= type(value) then
		return false
	end
	node[last] = value
	return true
end

-- Lista todas as folhas editáveis (number/boolean/string) de uma tabela
function Util.FlattenLeaves(root: any, prefix: string?, out: { any }?): { any }
	out = out or {}
	local keys = {}
	for k in root do
		table.insert(keys, k)
	end
	table.sort(keys, function(a, b)
		return tostring(a) < tostring(b)
	end)
	for _, k in keys do
		local v = root[k]
		local path = if prefix then prefix .. "." .. tostring(k) else tostring(k)
		local t = type(v)
		if t == "table" then
			Util.FlattenLeaves(v, path, out)
		elseif t == "number" or t == "boolean" or t == "string" then
			table.insert(out :: any, { Path = path, Value = v, Type = t })
		end
	end
	return out :: any
end

function Util.DeepCopy<T>(t: T): T
	if type(t) ~= "table" then
		return t
	end
	local c = {}
	for k, v in t :: any do
		c[k] = Util.DeepCopy(v)
	end
	return c :: any
end

function Util.Shuffle(list: { any }, rng: Random)
	for i = #list, 2, -1 do
		local j = rng:NextInteger(1, i)
		list[i], list[j] = list[j], list[i]
	end
	return list
end

function Util.FormatTime(seconds: number): string
	seconds = math.max(0, math.floor(seconds))
	return string.format("%02d:%02d", seconds // 60, seconds % 60)
end

function Util.Color(rgb: { number }): Color3
	return Color3.fromRGB(rgb[1], rgb[2], rgb[3])
end

-- Linha de visão entre dois pontos ignorando personagens/monstro
function Util.HasLineOfSight(from: Vector3, to: Vector3, ignore: { Instance }): boolean
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	params.IgnoreWater = true
	local dir = to - from
	local result = workspace:Raycast(from, dir, params)
	if not result then
		return true
	end
	-- Vidro/partes transparentes não bloqueiam visão
	return result.Instance.Transparency > 0.6 or (result.Position - to).Magnitude < 2
end

return Util
