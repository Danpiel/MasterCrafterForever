-- MasterCrafter Forever · núcleo: base de datos guardada, profesiones, probabilidad de subir y capturas
local ADDON, ns = ...
local L = ns.L

ns.VERSION = (C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(ADDON, "Version"))
	or (GetAddOnMetadata and GetAddOnMetadata(ADDON, "Version")) or "?"

-- Colores de dificultad (los mismos del juego que usa SkillUp)
ns.COLORS = {
	red    = { 1, 0.1, 0.1 },
	orange = { 1, 0.5, 0.25 },
	yellow = { 1, 1, 0 },
	green  = { 0.25, 0.75, 0.25 },
	grey   = { 0.5, 0.5, 0.5 },
	unknown = { 0.6, 0.6, 0.6 },
}
ns.GOLD = { 1, 0.82, 0 }
ns.FOREVER_ATLAS = "logo-wow-forever"
ns.FOREVER_TINT = { 1, 0.82, 0.3 }

-- Orden de profesiones en la interfaz
ns.PROFESSIONS = { 171, 164, 333, 202, 165, 197, 185, 129, 186 }
-- Fabricación de las profesiones de recolección en Forever (cada una con su hechizo que abre la ventana):
-- Fundición (minería), Jardinería (herboristería), Curtido (desuello), Cebo y aparejos (pesca)
ns.CRAFT_SPELL = { [186] = 2656, [182] = 1278062, [393] = 1278068, [356] = 1278067 }
-- Hechizo que abre la ventana de cada profesión (para abrirla con un botón seguro)
ns.OPEN_SPELL = { [171] = 2259, [164] = 2018, [333] = 7411, [202] = 4036, [165] = 2108, [197] = 3908,
	[185] = 2550, [129] = 3273, [186] = 2656, [182] = 1278062, [393] = 1278068, [356] = 1278067,
	[40] = 2842 }   -- (1.22) Venenos del pícaro
-- Macro que abre una profesión («/cast Alquimia»)
function ns.OpenMacro(skill)
	local id = ns.OPEN_SPELL[skill]
	local name = id and ns.W and ns.W.SpellName(id)
	if not name or name == "" then return nil end
	return "/cast " .. name
end
-- líneas «hijas» de Forever → profesión clásica
ns.PARENT_SKILL = { [2937] = 171, [2938] = 164, [2939] = 185, [2940] = 333, [2941] = 202, [2942] = 129,
	[2943] = 356, [2944] = 182, [2945] = 165, [2946] = 186, [2947] = 393, [2948] = 197, [2988] = 40 }

-- Vista de una profesión de recolección: "GATHER" (lo que se recoge) o "CRAFT" (sus recetas)
function ns.GatherViewMode(skill)
	if skill == 186 then return (ns.P.recipes.mineView == "SMELT") and "CRAFT" or "GATHER" end
	local g = ns.P.recipes.gview
	return (g and g[skill]) or "GATHER"
end
function ns.SetGatherView(skill, mode)
	if skill == 186 then ns.P.recipes.mineView = (mode == "CRAFT") and "SMELT" or "NODES" return end
	ns.P.recipes.gview = ns.P.recipes.gview or {}
	ns.P.recipes.gview[skill] = mode
end
-- con las de recolección (herboristería, desuello, pesca) para pestañas y desplegable
ns.ALL_PROFESSIONS = { 171, 164, 333, 202, 165, 197, 185, 129, 186, 182, 393, 356, 40 }
-- Color de la barra de progreso de cada profesión, parecido al de las barras del juego
ns.PROF_BAR_COLOR = {
	[171] = { 0.30, 0.75, 0.25 },   -- Alquimia: verde
	[164] = { 0.85, 0.40, 0.15 },   -- Herrería: naranja de fragua
	[333] = { 0.60, 0.35, 0.90 },   -- Encantamiento: morado
	[202] = { 0.90, 0.70, 0.20 },   -- Ingeniería: latón
	[165] = { 0.65, 0.42, 0.22 },   -- Peletería: cuero
	[197] = { 0.30, 0.50, 0.90 },   -- Sastrería: azul
	[185] = { 0.90, 0.55, 0.20 },   -- Cocina: naranja
	[129] = { 0.85, 0.20, 0.20 },   -- Primeros auxilios: rojo
	[186] = { 0.55, 0.60, 0.70 },   -- Minería: piedra
	[182] = { 0.45, 0.80, 0.30 },   -- Herboristería: hoja
	[393] = { 0.75, 0.35, 0.25 },   -- Desuello: rojizo
	[356] = { 0.20, 0.65, 0.85 },   -- Pesca: agua
	[40] = { 0.45, 0.78, 0.20 },    -- Venenos: verde veneno
}
ns.PROF_ICON = {
	[171] = 136240, [164] = 136241, [333] = 136244, [202] = 136243, [165] = 133611,
	[197] = 136249, [185] = 133971, [129] = 135966, [186] = 136248,
	[182] = 136246, [393] = 134366, [356] = 136245,
	[40] = "Interface\\ICONS\\Trade_BrewPoison",
}

-------------------------------------------------------------------------------
-- Utilidades seguras (valores secretos del cliente)
-------------------------------------------------------------------------------
function ns.issecret(v)
	return issecretvalue and issecretvalue(v) or false
end

function ns.Plain(v)
	if ns.issecret(v) then return nil end
	return v
end

function ns.SafeCall(f, ...)
	if type(f) ~= "function" then return nil end
	local ok, a, b, c, d, e, g, h, i, j = pcall(f, ...)
	if not ok then return nil end
	return a, b, c, d, e, g, h, i, j
end

function ns.Print(msg)
	DEFAULT_CHAT_FRAME:AddMessage("|cffd9a441MasterCrafter|r " .. tostring(msg))
end

local function copyDefaults(src, dst)
	for k, v in pairs(src) do
		if type(v) == "table" then
			if type(dst[k]) ~= "table" then dst[k] = {} end
			copyDefaults(v, dst[k])
		elseif dst[k] == nil then
			dst[k] = v
		end
	end
	return dst
end
ns.CopyDefaults = copyDefaults

-------------------------------------------------------------------------------
-- Dinero
-------------------------------------------------------------------------------
function ns.Money(c, signed)
	if c == nil then return "" .. ns.MC() .. "?|r" end
	local neg = c < 0
	c = math.floor(math.abs(c) + 0.5)
	local g, s, cu = math.floor(c / 10000), math.floor(c / 100) % 100, c % 100
	local parts = {}
	if g > 0 then parts[#parts + 1] = g .. "|cffffd100g|r" end
	if s > 0 or g > 0 then parts[#parts + 1] = s .. "|cffc7c7cfs|r" end
	parts[#parts + 1] = cu .. "|cffeda55fc|r"
	local txt = table.concat(parts, " ")
	if signed then
		return (neg and "|cffff5a4a-|r" or "|cff40bf40+|r") .. txt
	end
	return (neg and "-" or "") .. txt
end

-- Dinero con los iconos de moneda del juego. "approx" antepone ~ (margen aproximado).
ns.COIN_GOLD = "Interface\\MoneyFrame\\UI-GoldIcon"
ns.COIN_SILVER = "Interface\\MoneyFrame\\UI-SilverIcon"
ns.COIN_COPPER = "Interface\\MoneyFrame\\UI-CopperIcon"
function ns.Coins(c, signed, approx, short)
	if c == nil then return "" .. ns.MC() .. "?|r" end
	local neg = c < 0
	c = math.floor(math.abs(c) + 0.5)
	local g, s, cu = math.floor(c / 10000), math.floor(c / 100) % 100, c % 100
	local ic = ":0:0:1:0|t"
	local parts = {}
	if g > 0 then parts[#parts + 1] = g .. "|T" .. ns.COIN_GOLD .. ic end
	if s > 0 and not (short and g >= 10) then parts[#parts + 1] = s .. "|T" .. ns.COIN_SILVER .. ic end
	if (cu > 0 or #parts == 0) and not (short and (g > 0 or s >= 10)) then parts[#parts + 1] = cu .. "|T" .. ns.COIN_COPPER .. ic end
	local txt = table.concat(parts, " ")
	local sign = ""
	if signed then sign = neg and "|cffff5a4a-|r" or "|cff40bf40+|r" elseif neg then sign = "-" end
	return (approx and "~" or "") .. sign .. txt
end
function ns.CoinIcon(size)
	size = size or 0
	return "|T" .. ns.COIN_GOLD .. ":" .. size .. ":" .. size .. ":0:0|t"
end

-------------------------------------------------------------------------------
-- Datos de recetas
-------------------------------------------------------------------------------
ns.SpellSkill = {}      -- [hechizo] = línea de habilidad
ns.ProductRecipes = {}  -- [objeto] = { hechizos que lo crean }
ns.ReagentUses = {}     -- [objeto] = número de recetas que lo usan

function ns.BuildIndex()
	wipe(ns.SpellSkill); wipe(ns.ProductRecipes); wipe(ns.ReagentUses)
	for skill, list in pairs(ns.Recipes or {}) do
		for spell, r in pairs(list) do
			ns.SpellSkill[spell] = skill
			local prod = r[5]
			if prod and prod > 0 then
				local t = ns.ProductRecipes[prod] or {}
				t[#t + 1] = spell
				ns.ProductRecipes[prod] = t
			end
			local rg = r[9]
			for i = 1, #rg, 2 do
				ns.ReagentUses[rg[i]] = (ns.ReagentUses[rg[i]] or 0) + 1
			end
		end
	end
end

-- Devuelve una vista legible de la receta, con los datos capturados en el juego aplicados encima.
function ns.GetRecipe(spell)
	local skill = ns.SpellSkill[spell]
	if not skill then return nil end
	local r = ns.Recipes[skill][spell]
	local t = ns.db and ns.db.trainer[spell]
	local src = ns.Sources and ns.Sources[spell]
	local req, est = r[1], r[4] == 1
	if src and src.r and src.r > 0 then req, est = src.r, false end
	if t and t.req then req, est = t.req, false end
	local reagents = {}
	local rg = r[9]
	for i = 1, #rg, 2 do
		reagents[#reagents + 1] = { id = rg[i], count = rg[i + 1] }
	end
	return {
		spell = spell, skill = skill,
		req = req, estimated = est,
		yellow = r[2], grey = r[3], green = math.floor((r[2] + r[3]) / 2),
		product = r[5] > 0 and r[5] or nil, qty = r[6],
		recipeItem = r[7] > 0 and r[7] or nil,
		season = bit.band(r[8], 1) ~= 0,
		forever = bit.band(r[8], 2) ~= 0,
		auto = bit.band(r[8], 4) ~= 0,
		trainerCost = (t and t.cost) or (src and src.c) or nil,
		sources = src,
		category = r[10] or 0,
		trainerNpc = t and t.npc or nil,
		trainerZone = t and t.zone or nil,
		reagents = reagents,
	}
end

-- Color de dificultad y probabilidad de ganar un punto (fórmula clásica)
function ns.Difficulty(rec, skill)
	if not rec or not skill then return "unknown", nil end
	if skill < rec.req then return "red", 0 end
	if skill < rec.yellow then return "orange", 1 end
	if skill >= rec.grey then return "grey", 0 end
	local chance = (rec.grey - skill) / (rec.grey - rec.yellow)
	if skill < rec.green then return "yellow", chance end
	return "green", chance
end

-- Para textos (nombres de recetas): lo que ya no sube punto va en blanco, no en gris
function ns.TextChanceColor(color, chance, mode)
	if color == "grey" then return 0.9, 0.9, 0.9 end   -- blanco un 10 % más tenue
	return ns.ChanceColor(color, chance, mode)
end

function ns.ChanceColor(color, chance, mode)
	if mode == "grad" and chance and color ~= "red" then
		if chance <= 0 then return unpack(ns.COLORS.grey) end
		if chance >= 1 then return unpack(ns.COLORS.orange) end
		-- verde (0) → amarillo (0,5) → naranja (1)
		local a, b, t
		if chance < 0.5 then a, b, t = ns.COLORS.green, ns.COLORS.yellow, chance / 0.5
		else a, b, t = ns.COLORS.yellow, ns.COLORS.orange, (chance - 0.5) / 0.5 end
		return a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t
	end
	return unpack(ns.COLORS[color] or ns.COLORS.unknown)
end

-------------------------------------------------------------------------------
-- Profesiones del personaje
-------------------------------------------------------------------------------
-- Clave del personaje: solo el nombre. El nombre del reino de Forever cambia (vacío / «CAMWOW …»),
-- incluso dentro de una sesión, y partía los datos del mismo personaje en dos.
function ns.CharKey()
	local n = UnitName("player") or "?"
	return n .. "-"
end

-- Junta las entradas antiguas «Nombre-Reino» de cada personaje en «Nombre-», quedándose con lo más reciente
local function newer(a, b, field) return ((a and a[field]) or 0) >= ((b and b[field]) or 0) end
function ns.MergeChars(chars)
	local groups = {}
	for key in pairs(chars) do
		local short = key:match("^(.-)%-") or key
		groups[short] = groups[short] or {}
		table.insert(groups[short], key)
	end
	for short, keys in pairs(groups) do
		local canon = short .. "-"
		if #keys > 1 or keys[1] ~= canon then
			local m = { prof = {}, known = {} }
			local best = {}
			for _, k in ipairs(keys) do
				local c = chars[k]
				for id in pairs(c.known or {}) do m.known[id] = true end
				for sk, v in pairs(c.prof or {}) do
					local cur = m.prof[sk]
					if not cur or (v.rank or 0) > (cur.rank or 0) then m.prof[sk] = v end
				end
				if c.bank and (not best.bank or newer(c, best.bank, "bankTime")) then best.bank = c end
				if c.mail and (not best.mail or newer(c, best.mail, "mailTime")) then best.mail = c end
				if not best.seen or newer(c, best.seen, "seen") then best.seen = c end
			end
			if best.bank then m.bank, m.bankTime, m.bankVer = best.bank.bank, best.bank.bankTime, best.bank.bankVer end
			if best.mail then m.mail, m.mailTime = best.mail.mail, best.mail.mailTime end
			local s = best.seen or {}
			m.bags, m.name, m.class, m.guid, m.seen = s.bags, s.name, s.class, s.guid, s.seen
			for _, k in ipairs(keys) do
				local c = chars[k]
				m.bags = m.bags or c.bags
				m.name, m.class, m.guid = m.name or c.name, m.class or c.class, m.guid or c.guid
				chars[k] = nil
			end
			chars[canon] = m
		end
	end
end

function ns.Char()
	local key = ns.CharKey()
	local c = ns.db.chars[key]
	if not c then
		c = { prof = {}, known = {} }
		ns.db.chars[key] = c
	end
	return c
end

-- Recetas de Season of Discovery: fuera de todo (libro, guía, usos) salvo con la opción activada
function ns.HideSeason(rec)
	return rec and rec.season and not (ns.P and ns.P.recipes and ns.P.recipes.showSeason) or false
end

function ns.ProfessionName(skill)
	local n = ns.SafeCall(C_TradeSkillUI and C_TradeSkillUI.GetTradeSkillDisplayName, skill)
	if n and n ~= "" then return n end
	return L["PROF_" .. skill] or tostring(skill)
end

-- Lee el rango de las profesiones aprendidas (funciona sin la ventana abierta)
function ns.ScanProfessions()
	local c = ns.Char()
	local found = {}
	if GetProfessions and GetProfessionInfo then
		local list = { ns.SafeCall(GetProfessions) }
		for i = 1, 6 do
			local idx = list[i]
			if idx then
				local name, _, rank, maxRank, _, _, skillLine = ns.SafeCall(GetProfessionInfo, idx)
				-- Forever puede dar su línea «hija» (p. ej. 2947 Desuello): se pasa a la clásica (393)
				skillLine = skillLine and (ns.PARENT_SKILL[skillLine] or skillLine)
				if skillLine and (ns.Recipes[skillLine] or skillLine == 182 or skillLine == 393 or skillLine == 356) then
					found[skillLine] = { rank = rank or 0, max = maxRank or 0, name = name }
				end
			end
		end
	end
	if not next(found) and GetNumSkillLines and GetSkillLineInfo then
		local byName = {}
		for _, s in ipairs(ns.ALL_PROFESSIONS) do byName[ns.ProfessionName(s)] = s end
		for i = 1, (ns.SafeCall(GetNumSkillLines) or 0) do
			local name, header, _, rank, _, _, maxRank = ns.SafeCall(GetSkillLineInfo, i)
			if name and not header and byName[name] then
				found[byName[name]] = { rank = rank or 0, max = maxRank or 0, name = name }
			end
		end
	end
	-- (1.22) Venenos (pícaro): no sale entre las profesiones; su nivel se lee aparte
	local isRogue = select(2, ns.SafeCall(UnitClass, "player")) == "ROGUE"
	if isRogue then
		local pi = ns.SafeCall(C_TradeSkillUI and C_TradeSkillUI.GetProfessionInfoBySkillLineID, 40)
		local rank = pi and tonumber(ns.Plain(pi.skillLevel))
		if rank and rank > 0 then
			found[40] = { rank = rank, max = tonumber(ns.Plain(pi.maxSkillLevel)) or 300, name = ns.ProfessionName(40) }
		elseif c.prof[40] or (IsPlayerSpell and ns.SafeCall(IsPlayerSpell, 2842)) then
			found[40] = c.prof[40] or { rank = 1, max = 300, name = ns.ProfessionName(40) }
		end
	end
	if next(found) then
		for s in pairs(c.prof) do if not found[s] then c.prof[s] = nil end end
		for s, v in pairs(found) do c.prof[s] = v end
	end
	return c.prof
end

function ns.SkillOf(skill)
	local p = ns.Char().prof[skill]
	return p and p.rank or nil, p and p.max or nil
end

function ns.IsKnown(spell)
	if ns.Char().known[spell] then return true end
	local k = ns.SafeCall(IsPlayerSpell, spell)
	if k then ns.Char().known[spell] = true end
	return k and true or false
end

-------------------------------------------------------------------------------
-- Ventana de profesión abierta: rango vivo, recetas válidas y aprendidas
-------------------------------------------------------------------------------
-- (local fix) Someone else's profession in the game's window: a profession link clicked in chat, or the
-- guild's crafters. It is not yours: MasterCrafter leaves the window to the game and records nothing from it
-- (it used to hide the window, open its own book instead and count the other player's recipes as yours).
function ns.ViewingOther()
	local ts = C_TradeSkillUI
	if not ts then return false end
	if ns.Plain(ns.SafeCall(ts.IsTradeSkillLinked)) then return true end
	if ns.Plain(ns.SafeCall(ts.IsTradeSkillGuild)) then return true end
	return false
end

function ns.OpenProfession()
	if ns.ViewingOther() then return nil end   -- (local fix) not your profession
	local info = ns.SafeCall(C_TradeSkillUI and C_TradeSkillUI.GetBaseProfessionInfo)
	if not info then return nil end
	local skill = ns.Plain(info.professionID)
	skill = skill and (ns.PARENT_SKILL[skill] or skill)
	if not skill or not ns.Recipes[skill] then return nil end
	return skill, ns.Plain(info.skillLevel), ns.Plain(info.maxSkillLevel)
end

function ns.CaptureProfessionWindow()
	local skill, rank, maxRank = ns.OpenProfession()
	if not skill then return end
	local c = ns.Char()
	c.prof[skill] = c.prof[skill] or {}
	if rank then c.prof[skill].rank = rank end
	if maxRank then c.prof[skill].max = maxRank end
	local ids = ns.SafeCall(C_TradeSkillUI.GetAllRecipeIDs)
	-- (local fix) while the window switches profession its recipes may still be the previous one's
	local changing = ns.Plain(ns.SafeCall(C_TradeSkillUI.IsDataSourceChanging))
	if type(ids) == "table" and #ids > 0 and not changing then
		local valid = ns.db.valid[skill] or {}
		for _, id in ipairs(ids) do
			id = ns.Plain(id)
			if id then
				valid[id] = true
				local ri = ns.SafeCall(C_TradeSkillUI.GetRecipeInfo, id)
				local learned = ri and ns.Plain(ri.learned)
				if learned then c.known[id] = true
				-- (local fix) your own window says you don't know it: a recipe recorded from someone else's
				-- linked profession before ns.ViewingOther, gone
				elseif learned == false then c.known[id] = nil end
			end
		end
		ns.db.valid[skill] = valid
	end
	ns.Fire("DATA")
end

-------------------------------------------------------------------------------
-- Captura en instructor: requisito y coste reales
-------------------------------------------------------------------------------
local nameIndex
local function spellByName(name, skill)
	if not nameIndex then
		nameIndex = {}
		for spell, sk in pairs(ns.SpellSkill) do
			local n = ns.SafeCall(C_Spell and C_Spell.GetSpellName, spell) or ns.SafeCall(GetSpellInfo, spell)
			if n then
				nameIndex[n] = nameIndex[n] or {}
				table.insert(nameIndex[n], spell)
			end
		end
	end
	local list = nameIndex[name]
	if not list then return nil end
	if skill then
		for _, s in ipairs(list) do if ns.SpellSkill[s] == skill then return s end end
	end
	return list[1]
end
ns.SpellByName = spellByName
function ns.ResetNameIndex() nameIndex = nil end

function ns.CaptureTrainer()
	if not GetNumTrainerServices then return 0 end
	local n = ns.SafeCall(GetNumTrainerServices) or 0
	local npc = ns.Plain(UnitName("npc"))
	local zone = GetRealZoneText and GetRealZoneText() or nil
	local got = 0
	for i = 1, n do
		local name = ns.SafeCall(GetTrainerServiceInfo, i)
		name = ns.Plain(name)
		if name then
			local skillName, skillLevel = ns.SafeCall(GetTrainerServiceSkillReq, i)
			local skill
			if skillName then
				for _, s in ipairs(ns.PROFESSIONS) do
					if ns.ProfessionName(s) == skillName then skill = s break end
				end
			end
			local spell = spellByName(name, skill)
			if spell then
				local cost = ns.SafeCall(GetTrainerServiceCost, i)
				local t = ns.db.trainer[spell] or {}
				if skillLevel and skillLevel > 0 then t.req = skillLevel end
				if cost then t.cost = cost end
				t.npc, t.zone = npc or t.npc, zone or t.zone
				ns.db.trainer[spell] = t
				if npc and skill then
					local seen = ns.db.trainersSeen[skill] or {}
					seen[npc] = { zone = zone, fac = ns.Plain(UnitFactionGroup and UnitFactionGroup("npc")) }
					ns.db.trainersSeen[skill] = seen
				end
				got = got + 1
			end
		end
	end
	if got > 0 then ns.Fire("DATA") end
	return got
end

-------------------------------------------------------------------------------
-- PNJ: nombre por id (consulta al juego, en caché) y posición capturada al visitarlos
-------------------------------------------------------------------------------
function ns.NpcIdFromGUID(guid)
	guid = ns.Plain(guid)
	if type(guid) ~= "string" then return nil end
	local kind, _, _, _, _, id = strsplit("-", guid)
	if kind == "Creature" or kind == "Vehicle" then return tonumber(id) end
	return nil
end

function ns.NpcName(id)
	if not id or id == 0 then return nil end
	local loc = GetLocale and GetLocale() or "enUS"
	ns.db.npcNames[loc] = ns.db.npcNames[loc] or {}
	local cache = ns.db.npcNames[loc]
	if cache[id] then return cache[id] end
	if C_TooltipInfo and C_TooltipInfo.GetHyperlink then
		local data = ns.SafeCall(C_TooltipInfo.GetHyperlink, "unit:Creature-0-0-0-0-" .. id .. "-0000000000")
		local line = data and data.lines and data.lines[1]
		local name = line and ns.Plain(line.leftText)
		if name and name ~= "" and not name:find("^%?") then
			cache[id] = name
			return name
		end
	end
	return nil
end

function ns.CaptureNpcPosition()
	local id = ns.NpcIdFromGUID(ns.SafeCall(UnitGUID, "npc"))
	if not id or not C_Map or not C_Map.GetBestMapForUnit then return end
	local map = ns.SafeCall(C_Map.GetBestMapForUnit, "player")
	local pos = map and ns.SafeCall(C_Map.GetPlayerMapPosition, map, "player")
	if pos and pos.GetXY then
		local x, y = pos:GetXY()
		x, y = ns.Plain(x), ns.Plain(y)
		if x and y and x > 0 and y > 0 then
			ns.db.npcPos[id] = { map, math.floor(x * 10000 + 0.5) / 10000, math.floor(y * 10000 + 0.5) / 10000 }
		end
	end
	local name = ns.Plain(UnitName("npc"))
	if name then
		local loc = GetLocale and GetLocale() or "enUS"
		ns.db.npcNames[loc] = ns.db.npcNames[loc] or {}
		ns.db.npcNames[loc][id] = name
		if ns.db.npcPos[id] then ns.db.npcPosByName[name] = ns.db.npcPos[id] end
	end
end

-- Marca en el mapa (OpenMap, mapa del juego, TomTom) con pulso. Prioridad: posición capturada del PNJ
-- por id o por nombre; coordenadas conocidas (map, x, y en 0..1); si no hay, abre el mapa de la zona.
function ns.ShowOnMap(npc, area, title, map, x, y)
	local pos = (npc and ns.db.npcPos[npc]) or (title and ns.db.npcPosByName[title])
	if pos then map, x, y = pos[1], pos[2], pos[3] end
	if map and x and y and ns.MapPin then
		ns.MapPin.Set(map, x, y, title)
		ns.Print(string.format(L.MSG_MAP_PIN, title or "?"))
		return true
	end
	local zone = map or (area and ns.AreaMap and ns.AreaMap[area])
	if zone and ns.MapPin then
		ns.MapPin.ShowZone(zone)
		ns.Print(string.format(L.MSG_MAP_ZONE, title or "?"))
		return false
	end
	ns.Print(L.MSG_MAP_NONE)
	return false
end

-- (1.17.4) Favor de los mercaderes (divisa 3402 de Forever): su icono, para poner junto a los costes
ns.FAVOR_CURRENCY = 3402
function ns.FavorIcon(size)
	size = size or 12
	local info = ns.SafeCall(C_CurrencyInfo and C_CurrencyInfo.GetCurrencyInfo, ns.FAVOR_CURRENCY)
	local icon = info and ns.Plain(info.iconFileID) or "Interface\\ICONS\\Racial_Dwarf_FindTreasure"
	return "|T" .. icon .. ":" .. size .. ":" .. size .. ":0:0:64:64:5:59:5:59|t"
end
-- (1.17.4) desplegar / plegar: los botones + y − del juego (los símbolos ▶ ▼ no están en la fuente)
function ns.FoldIcon(open, size)
	size = size or 14
	return "|TInterface\\Buttons\\UI-" .. (open and "Minus" or "Plus") .. "Button-Up:" .. size .. ":" .. size .. "|t"
end

function ns.AreaName(area)
	if not area or area <= 0 then return nil end
	return ns.SafeCall(C_Map and C_Map.GetAreaInfo, area)
end

-------------------------------------------------------------------------------
-- Captura en vendedor: qué reactivos vende y a cuánto
-------------------------------------------------------------------------------
function ns.CaptureMerchant()
	local n = ns.SafeCall(GetMerchantNumItems) or 0
	local got = 0
	for i = 1, n do
		local id = ns.SafeCall(GetMerchantItemID, i)
		if id and ns.ReagentUses[id] then
			local price, qty
			if C_MerchantFrame and C_MerchantFrame.GetItemInfo then
				local info = ns.SafeCall(C_MerchantFrame.GetItemInfo, i)
				if info then price, qty = info.price, info.stackCount end
			end
			if not price and GetMerchantItemInfo then
				local _, _, p, q = ns.SafeCall(GetMerchantItemInfo, i)
				price, qty = p, q
			end
			if price and price > 0 then
				ns.db.vendor[id] = price / math.max(1, qty or 1)
				got = got + 1
			end
		end
	end
	if got > 0 then ns.Fire("DATA") end
	return got
end

-------------------------------------------------------------------------------
-- Mensajería interna mínima
-------------------------------------------------------------------------------
local listeners = {}
-- (1.21.2) hacer algo una sola vez dentro de un rato aunque se pida muchas veces (escaneos, precios…)
local laterPending = {}
function ns.Later(key, delay, fn)
	if not C_Timer then fn() return end
	if laterPending[key] then return end
	laterPending[key] = true
	C_Timer.After(delay or 0.3, function() laterPending[key] = nil fn() end)
end

function ns.On(evt, f)
	listeners[evt] = listeners[evt] or {}
	table.insert(listeners[evt], f)
end
function ns.Fire(evt, ...)
	for _, f in ipairs(listeners[evt] or {}) do
		local ok, err = pcall(f, ...)
		if not ok and ns.debug then ns.Print(err) end
	end
end

-------------------------------------------------------------------------------
-- Ajustes y perfiles
-------------------------------------------------------------------------------
ns.DEFAULTS = {
	general = {
		skin = "NOCHE",         -- NOCHE | AUTO | ELLESMERE | CLASSIC | FORJA | GRAFITO (POLAR pasa a NOCHE)
		font = "AUTO",          -- AUTO (la de la skin) | GAME | NARROW | B:<propia> | LSM:<nombre>
		titleFont = "SAME",     -- letra del título de las ventanas (SAME = la del texto)
		minimap = true, minimapAngle = 200,
		scale = 100,       -- % de escala de las ventanas (afecta también a la letra)
		fontDelta = 0,     -- puntos de letra añadidos (solo letra)
		openWithProfession = true,
		replaceProfessions = true,
		showForeverMark = true,
		barTexture = "AUTO",
		profColors = true,
		tooltipRecipes = true,
		tooltipMode = "COMPACT",   -- (1.22.3) COMPACT: una línea por cosa (Mayús, detalle) · FULL: todo
		shopToast = true,
		saleToast = true, saleSound = "KACHING", saleVolume = 60, saleDuration = 8, saleScale = 100,   -- (1.20) aviso de venta en subasta       -- (1.17.18) aviso al añadir algo a la lista de la compra
		cdAlertMOONCLOTH = true, cdAlertTRANSMUTE = true, cdAlertSALT = true,
		cdFormat = "LEFT",      -- (1.21.2) cooldowns: LEFT (lo que falta) | DATE (día y hora)   -- avisos de cooldowns largos  -- tooltip de los objetos: recetas en las que se usa (5; Mayús, todas)      -- cada profesión con su color en las barras de progreso    -- AUTO (la de cada barra) | nombre de una textura de LibSharedMedia
	},
	recipes = {
		filter = "LEARNED",     -- LEARNED | TRAINER | ALL
		sort = "DIFFICULTY",    -- DIFFICULTY | CHANCE | PROFIT | NAME
		showSeason = false,
		showGrey = true,
		showEstimateMark = true,
		showCostPerPoint = true,
		haveMats = false,
		skillUp = false,
		reqMin = nil, reqMax = nil,   -- Aprendidas: puntos requeridos entre estos (vacío = sin límite)        -- Aprendidas: solo las que aún te suben punto (no grises)       -- Aprendidas: solo las que puedes hacer con lo que llevas  -- aceptar solo «¿Reemplazar el encantamiento existente?»
	},
	shopping = {
		byMaterial = false,     -- ventana de la lista: ver por material
		useBank = true,         -- lo del banco cuenta como tuyo (y avisa antes de comprarlo)
		bankWarn = true,        -- (1.21.2) avisar antes de comprar o crear algo que ya tienes en el banco o un alter
		altsOtherFaction = false, -- (1.21.2) contar también los alters de la otra facción
	},
	guide = {
		mode = "CHEAP",         -- CHEAP | CRAFTS
		margin = false,         -- false = lo justo · true = con margen
		target = {},            -- [profesión] = habilidad objetivo
	},
	prices = {
		source = "BOTH",        -- BOTH | OWN | EXTERNAL
		ahCut = true,
		useVendorSale = true,
		matVendor = "VENDOR",   -- materiales que vende un vendedor: VENDOR (su precio) | AH (subasta si la hay)
		enchantMargin = 33,     -- encantamientos: % sobre los materiales en subasta
		maxAgeDays = 14,
		depth = 25,             -- unidades más baratas que entran en el precio medio
		autoScan = true,        -- (local fix) a scan by itself when the auction house opens, once a day
		scanMode = "BATCH",     -- (1.22.4) BATCH: por lotes, precio mínimo · DETAIL: uno a uno, media de las más baratas
	},
	castbar = {
		enabled = true,
		when = "CRAFT",         -- CRAFT | ALWAYS
		style = "ELLESMERE",    -- ELLESMERE | CLASSIC | MINIMAL
		colorMode = "BAND",     -- BAND | GRAD | FIXED | CLASS
		showPercent = true,
		alwaysShow = false,
		width = 220, height = 20,
		point = "CENTER", x = 0, y = -180,
		showIcon = true, iconRight = false, iconSize = 0, iconX = 0, iconY = 0, iconDivider = false,
		texture = "FLAT",
		fillR = 0.898, fillG = 0.729, fillB = 0.267, fillOpacity = 100,
		gradient = false, gradR = 0.2, gradG = 0.2, gradB = 0.8, gradDir = "HORIZONTAL",
		showSpark = true,
		borderSize = 1, borderR = 0, borderG = 0, borderB = 0, borderA = 1,
		bgR = 0, bgG = 0, bgB = 0, bgA = 0.7,
		showSpellText = true, spellTextSide = "LEFT", spellTextSize = 11, spellTextX = 0, spellTextY = 0,
		spellTextR = 1, spellTextG = 1, spellTextB = 1, fitSpellName = false, showSpellRank = false,
		showTimer = true, timerSide = "RIGHT", timerSize = 11, timerX = 0, timerY = 0,
		timerR = 1, timerG = 1, timerB = 1, showTotalDuration = false,
		channelOverride = false, channelR = 0.3, channelG = 0.8, channelB = 0.3,
		uninterruptibleOverride = false, uninterruptibleR = 0.5, uninterruptibleG = 0.5, uninterruptibleB = 0.5,
		fullCraftTime = false, mergeCrafts = false,
		gamepadHide = false,
		dockBook = true,        -- con el libro abierto, la barra va dentro (abajo a la derecha, 40 % del ancho)
		locked = true,
	},
}

local STORE = { "trainer", "vendor", "prices", "valid", "chars", "tracked", "npcPos", "npcNames", "npcPosByName", "trainersSeen", "shopping", "shopItems", "shopCrates", "shopWrits" }

function ns.InitDB()
	ns.freshInstall = MasterCrafterForeverDB == nil   -- (1.19) primera vez: tutorial en lugar de novedades
	MasterCrafterForeverDB = MasterCrafterForeverDB or {}
	local db = MasterCrafterForeverDB
	for _, k in ipairs(STORE) do db[k] = db[k] or {} end
	db.profiles = db.profiles or {}
	db.profileOf = db.profileOf or {}
	ns.db = db
	ns.MergeChars(db.chars or {})
	-- perfil: también con la clave antigua «Nombre-Reino»
	local me = ns.CharKey()
	if not db.profileOf[me] then
		for k, v in pairs(db.profileOf) do
			if (k:match("^(.-)%-") or k) .. "-" == me then db.profileOf[me] = v break end
		end
	end
	ns.SetProfile(db.profileOf[me] or "Default")
end

function ns.SetProfile(name)
	local db = ns.db
	db.profiles[name] = copyDefaults(ns.DEFAULTS, db.profiles[name] or {})
	-- hasta la 1.3 la escala se guardaba como factor (1); ahora es un porcentaje
	local g = db.profiles[name].general
	if g.skin == "POLAR" then g.skin = "NOCHE" end   -- 1.5: Noche sustituye a Polar
	-- 1.6.2: fuera Morpheus, Skurri y Cinzel Decorative
	local gone = { MORPHEUS = true, SKURRI = true, ["LSM:Morpheus"] = true, ["LSM:Skurri"] = true, ["LSM:Cinzel Decorative"] = true }
	if gone[g.font or ""] then g.font = "AUTO" end
	-- 1.7.1: las letras libres van dentro del addon
	local own = { ["LSM:Poppins"] = "B:POPPINS", ["LSM:Ubuntu"] = "B:UBUNTU", ["LSM:Changa"] = "B:CHANGA", ["LSM:Russo One"] = "B:RUSSO",
		["LSM:Fira Sans Medium"] = "B:FIRASANS" }
	if own[g.font or ""] then g.font = own[g.font] end
	if own[g.titleFont or ""] then g.titleFont = own[g.titleFont] end
	if gone[g.titleFont or ""] then g.titleFont = "SAME" end
	-- 1.9.8: Expressway ya no viene con EllesmereUI: pasa a Ubuntu (propia del addon, la de la skin Ellesmere)
	local exp = { EXPRESSWAY = true, ["LSM:Expressway"] = true }
	if exp[g.font or ""] then g.font = "B:UBUNTU" end
	if exp[g.titleFont or ""] then g.titleFont = "B:UBUNTU" end
	if type(g.scale) ~= "number" or g.scale < 10 then g.scale = math.floor(((tonumber(g.scale) or 1) * 100) + 0.5) end
	if g.scale < 50 or g.scale > 150 then g.scale = 100 end
	db.profileOf[ns.CharKey()] = name
	ns.profileName = name
	ns.P = db.profiles[name]
	ns.Fire("SETTINGS")
end

function ns.ResetSection(section)
	wipe(ns.P[section])
	copyDefaults(ns.DEFAULTS[section], ns.P[section])
	ns.Fire("SETTINGS")
end

function ns.CopyProfile(from)
	local src = ns.db.profiles[from]
	if not src or from == ns.profileName then return end
	local function deep(t)
		local o = {}
		for k, v in pairs(t) do o[k] = type(v) == "table" and deep(v) or v end
		return o
	end
	ns.db.profiles[ns.profileName] = copyDefaults(ns.DEFAULTS, deep(src))
	ns.P = ns.db.profiles[ns.profileName]
	ns.Fire("SETTINGS")
end

function ns.DeleteProfile(name)
	if name == "Default" or name == ns.profileName then return end
	ns.db.profiles[name] = nil
	for k, v in pairs(ns.db.profileOf) do if v == name then ns.db.profileOf[k] = "Default" end end
end

-- Aspecto efectivo
function ns.HasEllesmere()
	local f = C_AddOns and C_AddOns.IsAddOnLoaded or IsAddOnLoaded
	return f and (f("EllesmereUI") and true) or false
end

function ns.Skin()
	local s = ns.P and ns.P.general.skin or "AUTO"
	if s == "AUTO" then return ns.HasEllesmere() and "ELLESMERE" or "CLASSIC" end
	return s
end

-------------------------------------------------------------------------------
-- Eventos
-------------------------------------------------------------------------------
local ev = CreateFrame("Frame")
ns.eventFrame = ev
ev:RegisterEvent("ADDON_LOADED")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function(_, e, ...)
	if e == "ADDON_LOADED" then
		if ... == ADDON then
			ns.InitDB()
			ns.BuildIndex()
		end
	elseif e == "PLAYER_LOGIN" then
		ns.ScanProfessions()
		for _, x in ipairs({ "SKILL_LINES_CHANGED", "TRADE_SKILL_SHOW", "TRADE_SKILL_LIST_UPDATE", "TRADE_SKILL_DATA_SOURCE_CHANGED",
			"TRADE_SKILL_CLOSE", "TRAINER_SHOW", "TRAINER_UPDATE", "MERCHANT_SHOW", "NEW_RECIPE_LEARNED",
			"LEARNED_SPELL_IN_TAB", "BAG_UPDATE_DELAYED", "GET_ITEM_INFO_RECEIVED", "ITEM_DATA_LOAD_RESULT", "QUEST_DATA_LOAD_RESULT" }) do
			pcall(ev.RegisterEvent, ev, x)
		end
		ns.Fire("LOGIN")
	elseif e == "SKILL_LINES_CHANGED" then
		ns.ScanProfessions()
		ns.Fire("DATA")
	elseif e == "TRADE_SKILL_SHOW" or e == "TRADE_SKILL_LIST_UPDATE" or e == "TRADE_SKILL_DATA_SOURCE_CHANGED" then
		ns.CaptureProfessionWindow()
		if e == "TRADE_SKILL_SHOW" then ns.Fire("PROFESSION_SHOW") else ns.Fire("PROFESSION_UPDATE") end
	elseif e == "TRADE_SKILL_CLOSE" then
		ns.Fire("PROFESSION_CLOSE")
	elseif e == "TRAINER_SHOW" or e == "TRAINER_UPDATE" then
		if e == "TRAINER_SHOW" then ns.CaptureNpcPosition() end
		ns.CaptureTrainer()
	elseif e == "MERCHANT_SHOW" then
		ns.CaptureNpcPosition()
		ns.CaptureMerchant()
	elseif e == "NEW_RECIPE_LEARNED" then
		local id = ns.Plain(...)
		if id then ns.Char().known[id] = true end
		ns.Fire("DATA")
	elseif e == "LEARNED_SPELL_IN_TAB" then
		ns.Fire("DATA")
	elseif e == "BAG_UPDATE_DELAYED" then
		ns.Fire("BAGS")
	elseif e == "GET_ITEM_INFO_RECEIVED" or e == "ITEM_DATA_LOAD_RESULT" or e == "QUEST_DATA_LOAD_RESULT" then
		-- (1.19.1) el juego avisa de cada objeto que carga (a veces cientos seguidos): se agrupan en un
		-- solo aviso cada 0,3 s, así las listas se redibujan una vez y no se congela el PC
		if C_Timer then
			if not ns.itemInfoPending then
				ns.itemInfoPending = true
				C_Timer.After(0.3, function() ns.itemInfoPending = nil ns.Fire("ITEMINFO") end)
			end
		else
			ns.Fire("ITEMINFO", ...)
		end
	end
end)

-------------------------------------------------------------------------------
-- Comandos
-------------------------------------------------------------------------------
SLASH_MASTERCRAFTERFOREVER1 = "/mcf"
SLASH_MASTERCRAFTERFOREVER2 = "/mastercrafter"
SLASH_MASTERCRAFTERFOREVER3 = "/craftonomics"
SLASH_MASTERCRAFTERFOREVER4 = "/cfn"
SlashCmdList.MASTERCRAFTERFOREVER = function(msg)
	msg = (msg or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
	if msg == "opciones" or msg == "options" or msg == "config" then
		if ns.Options then ns.Options.Toggle() end
	elseif msg == "lista" or msg == "list" or msg == "shop" then
		ns.ShoppingWindow.Toggle()
	elseif msg == "novedades" or msg == "news" or msg == "nuevo" then
		ns.News.Show()
	elseif msg == "debug" then
		ns.debug = not ns.debug
		ns.Print("debug " .. tostring(ns.debug))
	elseif msg == "help" or msg == "ayuda" then
		ns.Print(L.MSG_HELP)
	else
		if ns.Book then ns.Book.Toggle() end
	end
end

function MasterCrafterForever_OnAddonCompartmentClick(_, button)
	if button == "RightButton" then
		if ns.Options then ns.Options.Toggle() end
	elseif ns.Book then
		ns.Book.Toggle()
	end
end
