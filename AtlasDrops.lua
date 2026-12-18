-- MasterCrafter Forever · de qué jefe sale cada receta, leído en tiempo real de AtlasLoot si está instalado
-- (no se copia nada: se consulta su base de datos pública AtlasLoot.ItemDB.Storage en el juego)
local ADDON, ns = ...
local A = {}
ns.AtlasDrops = A

local MODULE = "AtlasLootClassic_DungeonsAndRaids"
local index      -- [objeto receta] = { {content, boss, npc}, ... }
local state = "idle" -- idle | loading | ready | missing

local function atlas() return _G.AtlasLoot end

function A.Installed()
	local AL = atlas()
	if AL and AL.ItemDB then return true end
	local f = C_AddOns and C_AddOns.GetAddOnInfo
	if f then
		local name, _, _, loadable = ns.SafeCall(f, "AtlasLootClassic")
		return name ~= nil and loadable and true or false
	end
	return false
end

local function wanted()
	local set = {}
	for _, list in pairs(ns.Recipes or {}) do
		for _, r in pairs(list) do if r[7] and r[7] > 0 then set[r[7]] = true end end
	end
	for _, s in pairs(ns.Sources or {}) do if s.i then set[s.i] = true end end
	return set
end

function A.Build()
	local AL = atlas()
	local store = AL and AL.ItemDB and AL.ItemDB.Storage and AL.ItemDB.Storage[MODULE]
	if type(store) ~= "table" then return false end
	local want = wanted()
	index = {}
	for contentName, content in pairs(store) do
		local items = type(content) == "table" and rawget(content, "items")
		if type(items) == "table" then
			for bossIdx, boss in ipairs(items) do
				if type(boss) == "table" then
					local seen = {}
					for k, list in pairs(boss) do
						if type(k) == "number" and type(list) == "table" then
							for _, e in ipairs(list) do
								local id = type(e) == "table" and e[2]
								if type(id) == "number" and want[id] and not seen[id] then
									seen[id] = true
									local npc = boss.npcID
									if type(npc) == "table" then npc = npc[1] end
									index[id] = index[id] or {}
									table.insert(index[id], { content = contentName, boss = bossIdx, npc = npc })
								end
							end
						end
					end
				end
			end
		end
	end
	state = "ready"
	return true
end

-- Carga el módulo de mazmorras y bandas de AtlasLoot la primera vez que hace falta
function A.Ensure()
	if state == "ready" or state == "loading" then return state end
	if not A.Installed() then state = "missing" return state end
	if A.Build() then return state end
	local AL = atlas()
	state = "loading"
	local function done()
		if A.Build() then ns.Fire("DATA") else state = "missing" end
	end
	if AL and AL.Loader and AL.Loader.LoadModule then
		local ok = pcall(AL.Loader.LoadModule, AL.Loader, MODULE, done)
		if ok then
			C_Timer.After(2, function() if state == "loading" then done() end end)
			return state
		end
	end
	local load = C_AddOns and C_AddOns.LoadAddOn or LoadAddOn
	if load then pcall(load, "AtlasLootClassic") pcall(load, MODULE) end
	done()
	return state
end

function A.State() return state end

-- Lista legible: { { instance, boss, rate }, ... } o nil si AtlasLoot no la tiene
function A.For(itemID)
	if not itemID or state ~= "ready" or not index then return nil end
	local list = index[itemID]
	if not list then return nil end
	local AL = atlas()
	local out = {}
	for _, e in ipairs(list) do
		local inst, boss = ns.SafeCall(AL.ItemDB.GetNameData_UNSAFE, AL.ItemDB, MODULE, e.content, e.boss)
		local rate
		if e.npc and AL.Data and AL.Data.Droprate and AL.Data.Droprate.GetData then
			rate = ns.SafeCall(AL.Data.Droprate.GetData, AL.Data.Droprate, e.npc, itemID)
		end
		out[#out + 1] = { instance = inst or e.content, boss = boss, rate = rate, npc = e.npc }
	end
	return out
end

-- solo para pruebas
function A._Reset() index, state = nil, "idle" end

-------------------------------------------------------------------------------
-- Diario de mazmorras (si está instalado): de qué jefe cae y abrirlo en ese jefe
-------------------------------------------------------------------------------
local J = {}
ns.Journal = J

local function fdj()
	local t = _G.ForeverDungeonJournal_NS
	if type(t) == "table" and t.GetItemSource then return t end
	return nil
end

function J.Available() return fdj() ~= nil end

-- Texto localizado "Botín de <jefe>, <mazmorra>" o nil si el diario no lo tiene
function J.Text(itemID)
	local t = fdj()
	if not t or not itemID then return nil end
	local txt = t.BossDropText and ns.SafeCall(t.BossDropText, itemID)
	if txt and txt ~= "" then return txt end
	local src = ns.SafeCall(t.GetItemSource, itemID)
	if src and src.dungeonName then return src.dungeonName end
	return nil
end

function J.Has(itemID)
	local t = fdj()
	if not t or not itemID then return false end
	return ns.SafeCall(t.GetItemSource, itemID) ~= nil
end

-- Abre el diario en la mazmorra y el jefe del objeto (con el objeto resaltado si puede)
function J.Open(itemID)
	local t = fdj()
	if not t or not itemID then return false end
	local journal = _G.ForeverDungeonJournalFrame
	if journal and not journal:IsShown() then
		if t.ToggleJournal then ns.SafeCall(t.ToggleJournal) else journal:Show() end
	end
	if t.BossDropSource and ns.SafeCall(t.BossDropSource, itemID) and t.JumpToBossDrop then
		if ns.SafeCall(t.JumpToBossDrop, itemID) then return true end
	end
	return ns.SafeCall(t.OpenItemSource, itemID) and true or false
end
