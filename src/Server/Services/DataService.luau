--[[
	==================== WALKER SENTINELY ====================
	ARQUIVO: DataService (ModuleScript)
	LOCAL NO EXPLORER: ServerScriptService > Server > Services > DataService
	O QUE FAZ: Salva e carrega dados no DataStore:
	  - configurações de cada jogador (acessibilidade, áudio, controles);
	  - feedbacks enviados pelo botão "Feedback" do menu Atualizações;
	  - lista de banidos (painel do dono);
	  - alterações da Config feitas pelo painel do dono (persistem entre servidores).
	DEPENDE DE: ReplicatedStorage > Shared > SettingsSchema, Config, Util.

	INSTRUÇÕES PARA O ROBLOX ASSISTANT:
	  - Para salvar no Studio, ative: Game Settings > Security > "Enable Studio Access to API Services".
	  - Sem isso o jogo funciona normalmente, só não salva (usa os valores padrão).
	  - Não precisa criar nenhum DataStore manualmente; os nomes são criados sozinhos.
]]

local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local SettingsSchema = require(Shared.SettingsSchema)
local Config = require(Shared.Config)
local Util = require(Shared.Util)

local DataService = {}

local function getStore(name: string): DataStore?
	local ok, store = pcall(function()
		return DataStoreService:GetDataStore(name)
	end)
	return if ok then store else nil
end

local settingsStore = getStore("WS_Settings_v1")
local globalStore = getStore("WS_Global_v1")

local cache: { [number]: { [string]: any } } = {}

local function retry<T>(fn: () -> T): (boolean, T?)
	for attempt = 1, 3 do
		local ok, result = pcall(fn)
		if ok then
			return true, result
		end
		warn("[DataService] tentativa " .. attempt .. " falhou: " .. tostring(result))
		task.wait(attempt)
	end
	return false, nil
end

-- ========== Configurações do jogador ==========

function DataService.LoadSettings(player: Player): { [string]: any }
	if cache[player.UserId] then
		return cache[player.UserId]
	end
	local data = Util.DeepCopy(SettingsSchema.Defaults)
	if settingsStore then
		local ok, saved = retry(function()
			return (settingsStore :: DataStore):GetAsync("u" .. player.UserId)
		end)
		if ok and type(saved) == "table" then
			for k, v in saved do
				local clean = SettingsSchema.Sanitize(k, v)
				if clean ~= nil then
					data[k] = clean
				end
			end
		end
	end
	cache[player.UserId] = data
	return data
end

function DataService.UpdateSettings(player: Player, changes: { [string]: any })
	local data = DataService.LoadSettings(player)
	if type(changes) ~= "table" then
		return
	end
	local count = 0
	for k, v in changes do
		count += 1
		if count > 80 then
			break
		end
		if type(k) == "string" then
			local clean = SettingsSchema.Sanitize(k, v)
			if clean ~= nil then
				data[k] = clean
			end
		end
	end
	data.__dirty = true
end

function DataService.SaveSettings(player: Player)
	local data = cache[player.UserId]
	if not data or not data.__dirty or not settingsStore then
		return
	end
	data.__dirty = nil
	local copy = table.clone(data)
	retry(function()
		(settingsStore :: DataStore):SetAsync("u" .. player.UserId, copy)
	end)
end

function DataService.Release(player: Player)
	DataService.SaveSettings(player)
	cache[player.UserId] = nil
end

-- ========== Feedback ==========

function DataService.AddFeedback(entry: { [string]: any })
	if not globalStore then
		return false
	end
	local ok = retry(function()
		(globalStore :: DataStore):UpdateAsync("Feedback", function(list)
			list = if type(list) == "table" then list else {}
			table.insert(list, 1, entry)
			while #list > 300 do
				table.remove(list)
			end
			return list
		end)
	end)
	return ok
end

function DataService.GetFeedback(): { any }
	if not globalStore then
		return {}
	end
	local ok, list = retry(function()
		return (globalStore :: DataStore):GetAsync("Feedback")
	end)
	return if ok and type(list) == "table" then list else {}
end

function DataService.ClearFeedback()
	if globalStore then
		retry(function()
			(globalStore :: DataStore):SetAsync("Feedback", {})
		end)
	end
end

-- ========== Banimentos ==========

local bans: { [string]: any } = {}

function DataService.LoadBans()
	if not globalStore then
		return bans
	end
	local ok, list = retry(function()
		return (globalStore :: DataStore):GetAsync("Bans")
	end)
	if ok and type(list) == "table" then
		bans = list
	end
	return bans
end

function DataService.IsBanned(userId: number): (boolean, string?)
	local b = bans[tostring(userId)]
	if b then
		return true, b.Reason
	end
	return false, nil
end

function DataService.SetBan(userId: number, reason: string?)
	local key = tostring(userId)
	if reason then
		bans[key] = { Reason = reason, Time = os.time() }
	else
		bans[key] = nil
	end
	if globalStore then
		retry(function()
			(globalStore :: DataStore):UpdateAsync("Bans", function(list)
				list = if type(list) == "table" then list else {}
				list[key] = bans[key]
				return list
			end)
		end)
	end
end

function DataService.GetBans()
	return bans
end

-- ========== Overrides da Config (painel do dono) ==========

function DataService.LoadConfigOverrides(): { [string]: any }?
	if not globalStore then
		return nil
	end
	local ok, overrides = retry(function()
		return (globalStore :: DataStore):GetAsync("ConfigOverrides")
	end)
	if ok and type(overrides) == "table" then
		local applied = {}
		for path, value in overrides do
			if Util.SetPath(Config, path, value) then
				applied[path] = value
			end
		end
		return applied
	end
	return nil
end

function DataService.SaveConfigOverride(path: string, value: any)
	if not globalStore then
		return
	end
	retry(function()
		(globalStore :: DataStore):UpdateAsync("ConfigOverrides", function(o)
			o = if type(o) == "table" then o else {}
			o[path] = value
			return o
		end)
	end)
end

function DataService.ClearConfigOverrides()
	if globalStore then
		retry(function()
			(globalStore :: DataStore):SetAsync("ConfigOverrides", {})
		end)
	end
end

function DataService.NewId(): string
	return HttpService:GenerateGUID(false)
end

return DataService
