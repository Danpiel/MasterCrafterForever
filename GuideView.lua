-- MasterCrafter Forever · página de la Guía (pestaña del mapa): guías de subida de la comunidad, paso a
-- paso, con el paso actual marcado, materiales (los que tienes / los que hacen falta), cómo se aprende
-- cada receta y, si el paso tiene alternativas, «Saltar este paso y tomar alternativa».
local ADDON, ns = ...
local L, W = ns.L, ns.W
local GV = {}
ns.GuideView = GV

local CARD_H, GAP = 96, 8
local MUTED = { 0.6, 0.58, 0.52 }
local ui
local chosenSkill

local function guides() return ns.Guides or {} end
local function rankName(m) return ns.Home and ns.Home.RankName and ns.Home.RankName(m) or tostring(m) end

function GV.Skills()
	local out = {}
	for _, s in ipairs(ns.ALL_PROFESSIONS) do if guides()[s] then out[#out + 1] = s end end
	return out
end

-- (1.13) Una sola guía por profesión: si hay varias fuentes, la más completa hace de base y las recetas
-- de las demás que caen en cada tramo pasan a ser alternativas (con sus fabricaciones repartidas)
local merged = {}
local function mergeGuides(list)
	local base = list[1]
	for _, g in ipairs(list) do
		local a, b = g.steps[#g.steps].to, base.steps[#base.steps].to
		if a > b or (a == b and #g.steps > #base.steps) then base = g end
	end
	local out = { source = {}, author = {}, url = base.url, steps = {} }
	local srcSeen = {}
	for _, g in ipairs(list) do
		if not srcSeen[g.source] then srcSeen[g.source] = true table.insert(out.source, g.source) end
	end
	out.source = table.concat(out.source, " · ")
	out.author = (#list > 1) and out.source or (base.author or "?")
	for _, st in ipairs(base.steps) do
		local ns2 = { from = st.from, to = st.to, info = st.info, zones = st.zones, text = st.text, items = st.items, icon = st.icon }
		if st.opts then
			ns2.opts = {}
			local seen = {}
			for _, o in ipairs(st.opts) do
				table.insert(ns2.opts, { o[1], o[2], note = st.note, args = st.args, src = base.source })
				seen[o[1]] = true
			end
			for _, g in ipairs(list) do
				if g ~= base then
					for _, ost in ipairs(g.steps) do
						local lo, hi = math.max(st.from, ost.from), math.min(st.to, ost.to)
						if ost.opts and hi > lo then
							for _, o in ipairs(ost.opts) do
								if not seen[o[1]] then
									seen[o[1]] = true
									local n = math.max(1, math.floor(o[2] * (hi - lo) / math.max(1, ost.to - ost.from) + 0.5))
									table.insert(ns2.opts, { o[1], n, note = ost.note, args = ost.args, src = g.source })
								end
							end
						end
					end
				end
			end
		else
			ns2.note, ns2.args = st.note, st.args
		end
		table.insert(out.steps, ns2)
	end
	return out
end
-- (1.15.10) Alternativas automáticas: en cada paso, otras recetas de la profesión que también dan
-- puntos en todo el tramo (se pueden hacer desde el principio y no se vuelven grises antes del final)
local AUTO_MAX = 5
local function addAutoAlternatives(skill, g)
	local pool = {}
	for spell in pairs(ns.Recipes[skill] or {}) do
		local rec = ns.GetRecipe(spell)
		local learnable = ns.IsKnown(spell) or (rec and (rec.auto or (rec.sources and rec.sources.s and rec.sources.s:find("T"))))
		if rec and learnable and not rec.season and not (ns.HideSeason and ns.HideSeason(rec)) and rec.reagents and #rec.reagents > 0 then
			pool[#pool + 1] = rec
		end
	end
	for _, st in ipairs(g.steps) do
		if st.opts then
			local seen = {}
			for _, o in ipairs(st.opts) do seen[o[1]] = true end
			local cands = {}
			for _, rec in ipairs(pool) do
				if not seen[rec.spell] and (rec.req or 0) <= st.from and (rec.grey or 0) > st.to then cands[#cands + 1] = rec end
			end
			-- las más cercanas al tramo primero (dan punto más a menudo)
			table.sort(cands, function(x, y)
				if (x.yellow or 0) ~= (y.yellow or 0) then return (x.yellow or 0) > (y.yellow or 0) end
				return x.spell < y.spell
			end)
			local n = math.max(1, math.floor((st.to - st.from) * 1.3 + 0.5))
			for i = 1, math.min(AUTO_MAX, #cands) do
				table.insert(st.opts, { cands[i].spell, n, auto = true })
			end
		end
	end
	return g
end

-- (1.21.2) Cuántas veces hay que crear una receta para ir de «desde» a «hasta», con la probabilidad de
-- subir punto en cada nivel (naranja siempre, amarilla y verde cada vez menos). nil si se vuelve gris antes.
function GV.ExpectedCrafts(rec, from, to)
	if not rec or not from or not to or to <= from then return 0 end
	local total = 0
	for lvl = from, to - 1 do
		local _, chance = ns.Difficulty(rec, lvl)
		if not chance or chance <= 0 then return nil end
		total = total + 1 / chance
	end
	return math.ceil(total)
end
-- Revisa cada paso: quita las opciones que se vuelven grises antes del final del tramo (si queda otra)
-- y sube la cantidad si la de la guía no llega al final del tramo
local function fixCounts(g)
	for _, st in ipairs(g.steps) do
		if st.opts and st.from and st.to then
			local keep = {}
			for _, o in ipairs(st.opts) do
				local rec = ns.GetRecipe(o[1])
				local need = rec and GV.ExpectedCrafts(rec, math.max(st.from, rec.req or st.from), st.to)
				if need then
					o[2] = math.max(o[2] or 1, need)
					keep[#keep + 1] = o
				elseif not rec then
					keep[#keep + 1] = o
				else
					o.short = rec.grey   -- se vuelve gris antes de «hasta»
				end
			end
			if #keep == 0 then
				-- ninguna llega: se dejan, con la cantidad hasta que se vuelven grises
				for _, o in ipairs(st.opts) do keep[#keep + 1] = o end
			end
			st.opts = keep
		end
	end
	return g
end
GV.FixCounts = fixCounts

function GV.Guide(skill)
	local g = guides()[skill]
	if not g then return nil end
	if not merged[skill] then
		merged[skill] = fixCounts(addAutoAlternatives(skill, mergeGuides(g[1] and g or { g })))
	end
	return merged[skill]
end

-- Opción más barata de un paso (coste de sus materiales a precio de compra); sin precios, la primera
local function optCost(o)
	local rec = ns.GetRecipe(o[1])
	if not rec then return nil end
	local total = 0
	for _, r in ipairs(rec.reagents or {}) do
		local p = ns.Prices.BuyPrice(r.id)
		if not p then return nil end
		total = total + p * (r.count or 1) * o[2]
	end
	return total
end
function GV.Cheapest(st)
	local best, bestC = 1, nil
	for i, o in ipairs(st.opts or {}) do
		local c = optCost(o)
		if c and (not bestC or c < bestC) then best, bestC = i, c end
	end
	return best
end

-- Alternativa elegida en cada paso (si no has elegido, la más barata)
local function altOf(skill, i)
	local t = ns.db.guideAlt and ns.db.guideAlt[skill]
	if t and t[i] then return t[i] end
	local g = GV.Guide(skill)
	return (g and g.steps[i] and g.steps[i].opts) and GV.Cheapest(g.steps[i]) or 1
end
function GV.Option(skill, i)
	local g = GV.Guide(skill)
	local st = g and g.steps[i]
	if not st or not st.opts then return nil end
	local k = altOf(skill, i)
	if k > #st.opts then k = 1 end
	return st.opts[k], k, #st.opts
end
function GV.TakeAlternative(skill, i)
	local g = GV.Guide(skill)
	local st = g and g.steps[i]
	if not st or not st.opts or #st.opts < 2 then return end
	ns.db.guideAlt = ns.db.guideAlt or {}
	ns.db.guideAlt[skill] = ns.db.guideAlt[skill] or {}
	local k = altOf(skill, i) + 1
	if k > #st.opts then k = 1 end
	ns.db.guideAlt[skill][i] = k
	GV.Refresh()
end

function GV.SetSkill(s) chosenSkill = s if ui then ui.selFor = nil ui.scrollFor = nil ui.listFor = nil end GV.Refresh() end
-- Profesión que se ve: la elegida aquí, la de la ventana o la primera con guía
function GV.Skill()
	local list = GV.Skills()
	local want = chosenSkill or (ns.Book and ns.Book.CurrentSkill and ns.Book.CurrentSkill())
	for _, s in ipairs(list) do if s == want then return s end end
	for _, s in ipairs(list) do if ns.Char().prof[s] then return s end end
	return list[1]
end

local function learnText(rec)
	if ns.IsKnown(rec.spell) or rec.auto then return "|cff4cd17a" .. L.GUIDE_KNOWN .. "|r" end
	local s = rec.sources and rec.sources.s or ""
	if s:find("T") then return ns.MC() .. L.GUIDE_LEARN_T .. "|r" end
	if s:find("V") then return ns.MC() .. L.GUIDE_LEARN_V .. "|r" end
	return ns.MC() .. L.GUIDE_LEARN_O .. "|r"
end

-- Dónde se aprende o se consigue la receta (lo de tu facción y lo común) y si puede estar en subasta
local function recipeItemOf(rec) return rec.recipeItem or (rec.sources and rec.sources.i) end
function GV.WhereText(rec)
	if not rec or ns.IsKnown(rec.spell) or rec.auto then return "" end
	local out = {}
	local ok, src = pcall(ns.Book.Sources, rec)
	if ok and src then
		local fac = (UnitFactionGroup and UnitFactionGroup("player")) == "Horde" and "H" or "A"
		for _, k in ipairs({ "common", fac }) do
			for _, l in ipairs(src[k] or {}) do
				if #out < 5 then out[#out + 1] = (l.text or ""):gsub("^%s+", "") end
			end
		end
	end
	local item = recipeItemOf(rec)
	local bound = rec.sources and rec.sources.b
	if item and not bound then
		local p = ns.Prices.AH(item)
		out[#out + 1] = "|cff4cd17a" .. L.GUIDE_BOE .. (p and (" · " .. ns.Coins(p)) or "") .. "|r"
	end
	return table.concat(out, "\n")
end

local function tipItem(owner, id)
	GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
	pcall(GameTooltip.SetItemByID, GameTooltip, id)
	GameTooltip:Show()
end

local function card(parent)
	local c = CreateFrame("Frame", nil, parent, "BackdropTemplate")
	c:SetHeight(CARD_H)
	c.range = W.Text(c, 15)
	c.range:SetPoint("TOPLEFT", 12, -12)
	c.range:SetWidth(78)
	c.state = W.Text(c, 10, MUTED[1], MUTED[2], MUTED[3])
	c.state:SetPoint("TOPLEFT", c.range, "BOTTOMLEFT", 0, -4)
	c.icon = c:CreateTexture(nil, "ARTWORK")
	c.icon:SetSize(30, 30)
	c.icon:SetPoint("TOPLEFT", 96, -10)
	c.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	c.name = W.Text(c, 13)
	c.name:SetPoint("TOPLEFT", c.icon, "TOPRIGHT", 8, -1)
	c.learn = W.Text(c, 10)
	c.learn:SetPoint("TOPLEFT", c.name, "BOTTOMLEFT", 0, -4)
	-- tooltip de la receta al pasar por su icono o su nombre
	c.hit = CreateFrame("Button", nil, c)
	c.hit:SetPoint("TOPLEFT", c.icon, "TOPLEFT")
	c.hit:SetSize(300, 30)
	c.hit:SetScript("OnEnter", function(self)
		local rec = c.spell and ns.GetRecipe(c.spell)
		if not rec then return end
		local item = recipeItemOf(rec)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		if item and not ns.IsKnown(rec.spell) then pcall(GameTooltip.SetItemByID, GameTooltip, item)
		elseif rec.product then pcall(GameTooltip.SetItemByID, GameTooltip, rec.product)
		else pcall(GameTooltip.SetSpellByID, GameTooltip, rec.spell) end
		GameTooltip:Show()
	end)
	c.hit:SetScript("OnLeave", function() GameTooltip:Hide() end)
	c.where = W.Text(c, 10)
	c.where:SetPoint("TOPLEFT", c.learn, "BOTTOMLEFT", 0, -4)
	c.where:SetPoint("RIGHT", c, "RIGHT", -200, 0)
	c.where:SetWordWrap(true)
	c.where:SetJustifyV("TOP")
	-- materiales: cada uno con su tooltip
	c.matBtns = {}
	c.note = W.Text(c, 10, MUTED[1], MUTED[2], MUTED[3])
	c.note:SetPoint("RIGHT", c, "RIGHT", -200, 0)
	c.note:SetWordWrap(true)
	c.view = W.Button(c, L.GUIDE_VIEW, 88, 20, function(self) if c.spell then ns.Book.Select(c.spell) end end)
	c.view:SetPoint("TOPRIGHT", -12, -10)
	-- (local fix) the click also opens the recipe's profession in the game, so Create crafts at once
	if ns.Book.OpenOver then c.view.openOver = ns.Book.OpenOver(c.view, function() return c.spell end) end
	c.shop = W.Button(c, L.GUIDE_SHOP, 88, 20, function()
		if c.spell and ns.Shopping then ns.Shopping.Set(c.spell, c.n or 1) ns.Print(string.format(L.GUIDE_SHOP_DONE, c.n or 1, W.SpellName(c.spell) or "?")) end
	end)
	c.shop.tip = L.GUIDE_SHOP_TIP
	c.shop:SetPoint("RIGHT", c.view, "LEFT", -6, 0)
	c.alt = W.Button(c, L.GUIDE_ALT, 182, 20, function() if c.idx then GV.TakeAlternative(c.skill, c.idx) end end)
	c.alt.tip = L.GUIDE_ALT_TIP
	c.alt:SetPoint("TOPRIGHT", c.view, "BOTTOMRIGHT", 0, -8)
	c.accent = c:CreateTexture(nil, "ARTWORK")
	c.accent:SetTexture(W.WHITE)
	c.accent:SetWidth(3)
	c.accent:SetPoint("TOPLEFT", 1, -6)
	c.accent:SetPoint("BOTTOMLEFT", 1, 6)
	return c
end

-- Pasos intermedios: subir de rango en el instructor (sin él no se pasa del tope) y pasos sin receta
-- de la propia guía (desencantar, ir a una mazmorra…)
local TRAIN = {
	{ cap = 0, nxt = 75, at = 1, level = 1 },          -- Aprendiz: aprender la profesión
	{ cap = 75, nxt = 150, at = 50, level = 10 },
	{ cap = 150, nxt = 225, at = 125, level = 20 },
	{ cap = 225, nxt = 300, at = 200, level = 35 },
}
GV.TRAIN = TRAIN
-- Diferencias por profesión (Forever): Cocina pide nivel 1 para Oficial y Experto; Pesca, 225 para Artesano
-- Dónde se aprende cada rango en Forever (instructores que enseñan Experto y Artesano; comprobado en
-- las fichas de profesión de Wowhead Forever, 11/2026). where = clave de texto (GUIDE_WHERE_*) o nombres.
local TRAIN_OVERRIDE = {
	[185] = { [75] = { level = 1 }, [150] = { level = 1, where = "COOKBOOK" }, [225] = { at = 225, where = "CLAMLETTE" } },
	[356] = { [150] = { where = "HEMING" }, [225] = { at = 225, where = "PAGLE" } },
	[171] = { [150] = { where = "Ainethil (Darnassus), Linzy Pernonegro (Dalaran), Doctor Herbert Halsey (Entrañas)" },
		[225] = { where = "Kylanna Vientosusurro (Feralas), Rogvar (Pantano de las Penas), Maestro micólogo Shurome (Santuario Esmeralda)" } },
	[202] = { [150] = { where = "Muello Saltarín (Forjaz), Lilliam Chispeje (Ventormenta), Franklin Lloyd (Entrañas), Roxxik (Orgrimmar)" },
		[225] = { where = "Buzzek Giracorchete (Gadgetzan, Tanaris), Kaylaena Susurro Primaveral (Monte Hyjal)" } },
	[164] = { [150] = { where = "Therum Forjahonda (Ventormenta), Clarise Nudárbol (Bosque del Ocaso), James Van Brunt (Entrañas), Karn Pezuñapétrea (Cima del Trueno), Traugh (Los Baldíos)" },
		[225] = { where = "Bengus Forjahonda (Forjaz), Saru Furiacerada (Orgrimmar)" } },
	[165] = { [150] = { where = "Fimble Bueneje (Forjaz), Aayndia Vientofloral (Vallefresno), Mole (Tuercespina), Arthur Moore (Entrañas), Karolek (Orgrimmar)" },
		[225] = { where = "Telonis (Darnassus), Una (Cima del Trueno)" } },
	[197] = { [150] = { where = "Sellandus (Ventormenta), Jormund Petrocejas (Forjaz), Me'lynn (Darnassus), Charles Valor (Alterac), Grarnik Cortefino (Tuercespina), Rhiannon Davis (Entrañas), Magar (Orgrimmar), Mahani (Los Baldíos), Tepa (Cima del Trueno)" },
		[225] = { where = "Georgio Bolero (Ventormenta), Josef Gregorian (Entrañas)" } },
	-- Encantamiento Experto: Kitta Vientofuego o Hgarth; Artesano: solo Annora, dentro de Uldaman (desde 225)
	[333] = { [150] = { where = "Kitta Vientofuego (Torre de Azora, Elwynn), Hgarth (Refugio Roca del Sol, Sierra Espolón)" },
		[225] = { at = 225, where = "ANNORA" } },
	-- Recolección: cualquier instructor fuera de las zonas de inicio enseña todos los rangos
	[186] = { [75] = { where = "GATHER_TRAINER" }, [150] = { where = "GATHER_TRAINER" }, [225] = { where = "GATHER_TRAINER" } },
	[393] = { [75] = { where = "GATHER_TRAINER" }, [150] = { where = "GATHER_TRAINER" }, [225] = { where = "GATHER_TRAINER" } },
	[182] = { [75] = { where = "GATHER_TRAINER" }, [150] = { where = "GATHER_TRAINER" }, [225] = { where = "GATHER_TRAINER" } },
	-- Primeros auxilios (datos de Classic, sin confirmar en Forever)
	[129] = { [150] = { where = "FA_BOOK" }, [225] = { where = "FA_TRIAGE" } },
}
-- (1.22) profesiones sin rangos de instructor (Venenos: el tope sube con tu nivel)
local NO_RANKS = { [40] = true }
function GV.TrainFor(skill)
	local out = {}
	if NO_RANKS[skill] then return out end
	for i, t in ipairs(TRAIN) do
		local o = TRAIN_OVERRIDE[skill] and TRAIN_OVERRIDE[skill][t.cap] or {}
		out[i] = { cap = t.cap, nxt = t.nxt, at = o.at or t.at, level = o.level or t.level,
			where = o.where and (L["GUIDE_WHERE_" .. o.where] or o.where) }
	end
	return out
end
-- Rango del instructor que te falta para este paso (solo si te falta): como una receta por aprender
function GV.RankNeed(skill, st, maxR)
	if not st or not st.to then return nil end
	for _, t in ipairs(GV.TrainFor(skill)) do
		if t.cap > 0 and st.to > t.cap and (maxR or 75) < t.nxt then return t end
	end
end
function GV.RankNeedText(skill, st, maxR)
	local t = GV.RankNeed(skill, st, maxR)
	if not t then return nil end
	if t.where then return "|cffff9a4d" .. string.format(L.GUIDE_RANK_NEED_AT, rankName(t.nxt), t.where, t.at, t.level) .. "|r" end
	return "|cffff9a4d" .. string.format(L.GUIDE_RANK_NEED, rankName(t.nxt), t.at, t.level) .. "|r"
end
function GV.Display(g, skill, maxR)
	local TRAIN = GV.TrainFor(skill)
	local out, ti = {}, 1
	for i, st in ipairs(g.steps) do
		while TRAIN[ti] and st.to > TRAIN[ti].cap do
			out[#out + 1] = { kind = "TRAIN", t = TRAIN[ti] }
			ti = ti + 1
		end
		if st.info then out[#out + 1] = { kind = "INFO", st = st, idx = i } else out[#out + 1] = { idx = i, st = st } end
	end
	return out
end

local RECIPE_BITS = { "view", "shop", "alt", "hit", "where" }
function GV.InfoCard(c, e, skill, rank, maxR, y)
	for _, k in ipairs(RECIPE_BITS) do c[k]:Hide() end
	for _, b in ipairs(c.matBtns) do b:Hide() end
	c.skill, c.idx, c.spell = skill, nil, nil
	W.Backdrop(c, "inset")
	c:ClearAllPoints()
	c:SetPoint("TOPLEFT", 0, -y)
	c:SetPoint("RIGHT", c:GetParent(), "RIGHT", 0, 0)
	local done, current
	if e.kind == "TRAIN" then
		local t = e.t
		c.range:SetText(t.at .. "+")
		c.icon:SetTexture("Interface\\ICONS\\INV_Misc_Book_11")
		local rn = ns.Home and ns.Home.RankName and ns.Home.RankName(t.nxt) or tostring(t.nxt)
		c.name:SetText(string.format(L.GUIDE_TRAIN_T, rn))
		c.learn:SetText(ns.MC() .. string.format(L.GUIDE_TRAIN_D, t.at, t.level, t.cap, t.nxt) .. "|r")
		done = maxR and maxR >= t.nxt
		current = not done and rank and rank >= t.at
	else
		local st = e.st
		c.range:SetText(st.from .. "–" .. st.to)
		local tex = st.icon and (type(st.icon) == "number" and ns.SafeCall(C_Spell and C_Spell.GetSpellTexture, st.icon) or st.icon)
		c.icon:SetTexture(tex or 134400)
		if st.zones then
			c.icon:SetTexture(ns.PROF_ICON[skill] or 134400)
			c.name:SetText(st.zones)
			c.learn:SetText(ns.MC() .. (st.text or "") .. "|r")
		else
			c.name:SetText(L["GUIDE_INFO_" .. st.info] or st.info)
			local d = L["GUIDE_INFO_" .. st.info .. "_D"]
			c.learn:SetText(d and (ns.MC() .. string.format(d, unpack(st.args or {})) .. "|r") or "")
		end
		done = rank and rank >= st.to
		current = rank and rank >= st.from and rank < st.to
	end
	c.learn:SetWidth(math.max(200, (c:GetWidth() or 700) - 120))
	c.learn:SetWordWrap(true)
	c.state:SetText(done and L.GUIDE_DONE or (current and ("|cfff2c641" .. L.GUIDE_NOW .. "|r") or ""))
	c:SetAlpha(done and 0.55 or 1)
	local ar, ag, ab = W.Accent()
	c.accent:SetVertexColor(ar, ag, ab, 1)
	c.accent:SetShown(current and true or false)
	c.note:SetText("")
	c.h = math.max(64, 10 + 30 + (c.learn:GetStringHeight() or 12) + 6)
	c:SetHeight(c.h)
	c:Show()
	return y + c.h + GAP
end

-------------------------------------------------------------------------------
-- (1.12) Interfaz: ruta de 1 a 300 arriba, el paso elegido en grande (por defecto, en el que estás),
-- siguiente rango y lo que viene después; «Todos los pasos» abre la lista completa
-------------------------------------------------------------------------------
local function entryState(e, rank, maxR)
	if e.kind == "TRAIN" then
		if maxR and maxR >= e.t.nxt then return "done" end
		if rank and rank >= e.t.at then return "now" end
		return "todo"
	end
	local st = e.st
	if rank and rank >= st.to then return "done" end
	if rank and rank >= st.from then return "now" end
	return "todo"
end
GV.EntryState = entryState


-- Lo que muestra una entrada: icono, título, subtítulo, receta
function GV.EntryInfo(skill, e)
	if e.kind == "TRAIN" then
		local t = e.t
		return { icon = "Interface\\ICONS\\INV_Misc_Book_11", title = string.format(L.GUIDE_TRAIN_T, rankName(t.nxt)),
			sub = string.format(L.GUIDE_TRAIN_SUB, t.at, t.level, t.nxt), note = string.format(L.GUIDE_TRAIN_D, t.at, t.level, t.cap, t.nxt),
			from = t.at }
	end
	local st = e.st
	if e.kind == "INFO" and st.zones then
		return { icon = st.icon or ns.PROF_ICON[skill] or 134400, title = st.zones, sub = string.format(L.GUIDE_ZONE_SUB, st.from, st.to),
			note = st.text or "", items = st.items, from = st.from, to = st.to }
	end
	if e.kind == "INFO" then
		local tex = st.icon and (type(st.icon) == "number" and ns.SafeCall(C_Spell and C_Spell.GetSpellTexture, st.icon) or st.icon)
		local d = L["GUIDE_INFO_" .. st.info .. "_D"]
		return { icon = tex or 134400, title = L["GUIDE_INFO_" .. st.info] or st.info, sub = st.from .. "–" .. st.to,
			note = d and string.format(d, unpack(st.args or {})) or "", from = st.from, to = st.to }
	end
	local opt, k, nOpts = GV.Option(skill, e.idx)
	local spell, n = opt[1], opt[2]
	local rec = ns.GetRecipe(spell)
	local noteKey, noteArgs = opt.note or st.note, opt.note and opt.args or st.args
	local nt = noteKey and L["GUIDE_NOTE_" .. noteKey]
	return { icon = rec and ns.Book.RecipeIcon and ns.Book.RecipeIcon(rec) or 134400, title = W.SpellName(spell) or ("#" .. spell),
		sub = string.format(L.GUIDE_STEP_SUB, n, st.from, st.to) .. (nOpts > 1 and ("  ·  " .. string.format(L.GUIDE_ALT_OF, k, nOpts)) or ""),
		note = nt and string.format(nt, unpack(noteArgs or {})) or "", rec = rec, spell = spell, n = n, k = k, nOpts = nOpts,
		from = st.from, to = st.to }
end

-- Coste de lo que te falta para un paso (a precio de compra) y si lo tienes todo
function GV.StepCost(info)
	local cost, missing, unknown = 0, false, false
	for _, r in ipairs(info.rec and info.rec.reagents or {}) do
		local need = (r.count or 1) * (info.n or 1)
		local lack = math.max(0, need - (W.Count(r.id) or 0))
		if lack > 0 then
			missing = true
			local p = ns.Prices.BuyPrice(r.id)
			if p then cost = cost + p * lack else unknown = true end
		end
	end
	return cost, missing, unknown
end
-- Coste aproximado de lo que queda de guía (desde este paso hasta el final, lo que aún no has hecho)
function GV.CostToEnd(skill, display, from, rank)
	local total, unknown = 0, false
	for i = from or 1, #display do
		local e = display[i]
		if not e.kind and not (rank and rank >= e.st.to) then
			local info = GV.EntryInfo(skill, e)
			local c, _, u = GV.StepCost(info)
			total = total + c
			unknown = unknown or u
		end
	end
	return total, unknown
end

local function panel(parent, title)
	local p = CreateFrame("Frame", nil, parent, "BackdropTemplate")
	p.title = W.Text(p, 10, MUTED[1], MUTED[2], MUTED[3])
	p.title:SetPoint("TOPLEFT", 12, -10)
	p.title:SetText(title)
	return p
end

local function matRow(parent)
	local b = CreateFrame("Button", nil, parent)
	b:SetHeight(20)
	b.icon = b:CreateTexture(nil, "ARTWORK")
	b.icon:SetSize(18, 18)
	b.icon:SetPoint("LEFT")
	b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	b.val = W.Text(b, 11)
	b.val:SetPoint("RIGHT")
	b.val:SetJustifyH("RIGHT")
	b.text = W.Text(b, 11)
	b.text:SetPoint("LEFT", b.icon, "RIGHT", 6, 0)
	b.text:SetPoint("RIGHT", b.val, "LEFT", -6, 0)
	b:SetScript("OnEnter", function(self) if self.id then tipItem(self, self.id) end end)
	b:SetScript("OnLeave", function() GameTooltip:Hide() end)
	return b
end

local function build(parent)
	ui = CreateFrame("Frame", nil, parent)
	ui:SetPoint("TOPLEFT", 16, -56)
	ui:SetPoint("BOTTOMRIGHT", -16, 36)
	ui.mode = "FOCUS"
	-- cabecera: guía (desplegable con iconos) y quién la ha hecho
	ui.picker = W.Dropdown(ui, 200, function()
		local opts = {}
		for _, sk in ipairs(GV.Skills()) do
			opts[#opts + 1] = { value = sk, label = "|T" .. (ns.PROF_ICON[sk] or 134400) .. ":14:14|t " .. ns.ProfessionName(sk) }
		end
		return opts
	end, function() return GV.Skill() end, function(v) chosenSkill = v ui.sel = nil ui.scrollFor = nil GV.Refresh() end)
	ui.picker:SetPoint("TOPLEFT", 0, 0)
	ui.credit = W.Text(ui, 10, MUTED[1], MUTED[2], MUTED[3])
	ui.credit:SetPoint("RIGHT", ui, "TOPRIGHT", -2, -10)
	ui.credit:SetJustifyH("RIGHT")
	-- ruta
	ui.route = CreateFrame("Frame", nil, ui, "BackdropTemplate")
	ui.route:SetPoint("TOPLEFT", 0, -30)
	ui.route:SetPoint("RIGHT", ui, "RIGHT", 0, 0)
	ui.route:SetHeight(96)
	local r = ui.route
	r.name = W.Text(r, 16)
	r.name:SetPoint("TOPLEFT", 14, -10)
	r.rank = W.Text(r, 11, MUTED[1], MUTED[2], MUTED[3])
	r.rank:SetPoint("LEFT", r.name, "RIGHT", 10, -1)
	r.val = W.Text(r, 14)
	r.val:SetPoint("LEFT", r.rank, "RIGHT", 10, 0)
	r.steps = W.Text(r, 11, MUTED[1], MUTED[2], MUTED[3])
	r.steps:SetPoint("TOPRIGHT", -14, -12)
	r.bg = r:CreateTexture(nil, "ARTWORK")
	r.bg:SetTexture(W.WHITE)
	r.bg:SetHeight(10)
	r.fill = r:CreateTexture(nil, "ARTWORK", nil, 2)
	r.fill:SetTexture(W.WHITE)
	r.fill:SetHeight(10)
	r.marks, r.labels, r.icons, r.ticks = {}, {}, {}, {}
	r.cur = CreateFrame("Frame", nil, r, "BackdropTemplate")
	r.cur:SetSize(28, 16)
	r.cur.text = W.Text(r.cur, 11, 1, 1, 1)
	r.cur.text:SetPoint("CENTER")
	r.limit = W.Text(r, 10, 1, 0.42, 0.35)
	-- paso elegido
	ui.focus = CreateFrame("Frame", nil, ui, "BackdropTemplate")
	local fc = ui.focus
	fc:SetPoint("TOPLEFT", ui.route, "BOTTOMLEFT", 0, -8)
	fc:SetPoint("RIGHT", ui, "RIGHT", 0, 0)
	fc:SetHeight(250)
	fc.icon = fc:CreateTexture(nil, "ARTWORK")
	fc.icon:SetSize(54, 54)
	fc.icon:SetPoint("TOPLEFT", 16, -16)
	fc.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	fc.hit = CreateFrame("Button", nil, fc)
	fc.hit:SetAllPoints(fc.icon)
	fc.hit:SetScript("OnEnter", function(self)
		local rec = fc.spell and ns.GetRecipe(fc.spell)
		if not rec then return end
		local item = recipeItemOf(rec)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		if item and not ns.IsKnown(rec.spell) then pcall(GameTooltip.SetItemByID, GameTooltip, item)
		elseif rec.product then pcall(GameTooltip.SetItemByID, GameTooltip, rec.product)
		else pcall(GameTooltip.SetSpellByID, GameTooltip, rec.spell) end
		GameTooltip:Show()
	end)
	fc.hit:SetScript("OnLeave", function() GameTooltip:Hide() end)
	fc.badge = CreateFrame("Frame", nil, fc, "BackdropTemplate")
	fc.badge:SetHeight(18)
	fc.badge:SetPoint("TOPLEFT", fc.icon, "TOPRIGHT", 14, 0)
	fc.badge.text = W.Text(fc.badge, 10, 1, 1, 1)
	fc.badge.text:SetPoint("CENTER")
	fc.pos = W.Text(fc, 10, MUTED[1], MUTED[2], MUTED[3])
	fc.pos:SetPoint("LEFT", fc.badge, "RIGHT", 10, 0)
	fc.prev = W.Button(fc, "<", 22, 18, function() GV.Move(-1) end)
	fc.prev:SetPoint("LEFT", fc.pos, "RIGHT", 8, 0)
	fc.prev.tip = L.GUIDE_PREV
	fc.next = W.Button(fc, ">", 22, 18, function() GV.Move(1) end)
	fc.next:SetPoint("LEFT", fc.prev, "RIGHT", 4, 0)
	fc.next.tip = L.GUIDE_NEXT
	fc.title = W.Text(fc, 20)
	fc.title:SetPoint("TOPLEFT", fc.badge, "BOTTOMLEFT", 0, -6)
	fc.title:SetPoint("RIGHT", fc, "RIGHT", -250, 0)
	fc.sub = W.Text(fc, 11, MUTED[1], MUTED[2], MUTED[3])
	fc.sub:SetPoint("TOPLEFT", fc.title, "BOTTOMLEFT", 0, -4)
	fc.sub:SetPoint("RIGHT", fc, "RIGHT", -250, 0)
	-- (1.13.8) botón «Siguiente paso», debajo de la descripción del paso
	fc.go = W.Button(fc, L.GUIDE_NEXT_BTN, 150, 24, function() GV.Move(1) end)
	fc.go:SetPoint("TOPLEFT", fc.sub, "BOTTOMLEFT", 0, -8)
	fc.main = W.Button(fc, L.GUIDE_VIEW, 220, 34, function() if fc.spell then ns.Book.Select(fc.spell) end end)
	fc.main:SetPoint("TOPRIGHT", -16, -16)
	-- (local fix) the click also opens the recipe's profession in the game, so Create crafts at once
	if ns.Book.OpenOver then fc.main.openOver = ns.Book.OpenOver(fc.main, function() return fc.spell end) end
	fc.shop = W.Button(fc, L.GUIDE_SHOP, 107, 22, function()
		if fc.spell and ns.Shopping then ns.Shopping.Set(fc.spell, fc.n or 1) ns.Print(string.format(L.GUIDE_SHOP_DONE, fc.n or 1, W.SpellName(fc.spell) or "?")) end
	end)
	fc.shop.tip = L.GUIDE_SHOP_TIP
	fc.shop:SetPoint("TOPLEFT", fc.main, "BOTTOMLEFT", 0, -6)
	fc.alt = W.Button(fc, L.GUIDE_ALT_SHORT, 107, 22, function() if fc.idx then GV.TakeAlternative(fc.skill, fc.idx) end end)
	fc.alt.tip = L.GUIDE_ALT_TIP
	-- (1.15.9) «Alternativa x/N» va donde estaba «Siguiente paso» (para eso ya están las flechas de arriba)
	fc.alt:SetPoint("TOPLEFT", fc.sub, "BOTTOMLEFT", 0, -8)
	fc.mats = panel(fc, L.GUIDE_P_MATS)
	fc.mats.rows = {}
	fc.mats.empty = W.Text(fc.mats, 11, MUTED[1], MUTED[2], MUTED[3])
	fc.mats.empty:SetPoint("TOPLEFT", 12, -30)
	fc.where = panel(fc, L.GUIDE_P_WHERE)
	fc.where.text = W.Text(fc.where, 11)
	fc.where.text:SetPoint("TOPLEFT", 12, -30)
	fc.where.text:SetPoint("RIGHT", -12, 0)
	fc.where.text:SetWordWrap(true)
	fc.where.text:SetJustifyV("TOP")
	fc.cost = panel(fc, L.GUIDE_P_COST)
	fc.cost.value = W.Text(fc.cost, 18)
	fc.cost.value:SetPoint("TOPLEFT", 12, -30)
	fc.cost.text = W.Text(fc.cost, 11, MUTED[1], MUTED[2], MUTED[3])
	fc.cost.text:SetPoint("TOPLEFT", fc.cost.value, "BOTTOMLEFT", 0, -8)
	fc.cost.text:SetPoint("RIGHT", -12, 0)
	fc.cost.text:SetWordWrap(true)
	fc.cost.text:SetJustifyV("TOP")
	fc.notes = panel(fc, L.GUIDE_P_NOTES)
	fc.notes.text = W.Text(fc.notes, 11)
	fc.notes.text:SetPoint("TOPLEFT", 12, -30)
	fc.notes.text:SetPoint("RIGHT", -12, 0)
	fc.notes.text:SetWordWrap(true)
	fc.notes.text:SetJustifyV("TOP")
	-- abajo: siguiente rango y lo que viene después
	ui.nextRank = panel(ui, L.GUIDE_P_NEXTRANK)
	ui.nextRank.main = W.Text(ui.nextRank, 13)
	ui.nextRank.main:SetPoint("TOPLEFT", 12, -28)
	ui.nextRank.sub = W.Text(ui.nextRank, 11, MUTED[1], MUTED[2], MUTED[3])
	ui.nextRank.sub:SetPoint("TOPLEFT", ui.nextRank.main, "BOTTOMLEFT", 0, -4)
	ui.nextRank.sub:SetPoint("RIGHT", -12, 0)
	ui.after = panel(ui, L.GUIDE_P_AFTER)
	ui.after.icon = ui.after:CreateTexture(nil, "ARTWORK")
	ui.after.icon:SetSize(30, 30)
	ui.after.icon:SetPoint("TOPLEFT", 12, -28)
	ui.after.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	ui.after.main = W.Text(ui.after, 13)
	ui.after.main:SetPoint("TOPLEFT", ui.after.icon, "TOPRIGHT", 10, 0)
	ui.after.main:SetPoint("RIGHT", -12, 0)
	ui.after.sub = W.Text(ui.after, 11, MUTED[1], MUTED[2], MUTED[3])
	ui.after.sub:SetPoint("TOPLEFT", ui.after.main, "BOTTOMLEFT", 0, -4)
	ui.after.hit = CreateFrame("Button", nil, ui.after)
	ui.after.hit:SetAllPoints()
	ui.after.hit:SetScript("OnClick", function() GV.Move(1) end)
	-- pie
	ui.allBtn = W.Button(ui, "", 160, 24, function()
		ui.mode = (ui.mode == "LIST") and "FOCUS" or "LIST"
		ui.scrollFor = nil
		GV.Refresh()
	end)
	ui.allBtn:SetPoint("BOTTOMLEFT", 0, 0)
	ui.shopBtn = W.Button(ui, L.SHOPW_TITLE, 150, 24, function() if ns.ShoppingWindow then ns.ShoppingWindow.Toggle() end end)
	ui.shopBtn:SetPoint("LEFT", ui.allBtn, "RIGHT", 8, 0)
	ui.hint = W.Text(ui, 10, MUTED[1], MUTED[2], MUTED[3])
	ui.hint:SetPoint("BOTTOMRIGHT", -2, 6)
	ui.hint:SetJustifyH("RIGHT")
	ui.hint:SetText(L.GUIDE_HINT)
	-- todos los pasos (lista)
	ui.sf = CreateFrame("ScrollFrame", nil, ui)
	ui.sf:SetPoint("TOPLEFT", ui.route, "BOTTOMLEFT", 0, -8)
	ui.sf:SetPoint("BOTTOMRIGHT", -14, 32)
	ui.c = CreateFrame("Frame", nil, ui.sf)
	ui.c:SetSize(700, 10)
	ui.sf:SetScrollChild(ui.c)
	ui.sf:EnableMouseWheel(true)
	ui.sf:SetScript("OnMouseWheel", function(self, delta)
		local max = math.max(0, ui.c:GetHeight() - self:GetHeight())
		self:SetVerticalScroll(math.max(0, math.min(max, self:GetVerticalScroll() - delta * 40)))
	end)
	ui.sbar = W.ScrollFor(ui.sf, ui.c, ui)
	ui.cards = {}
	ui.empty = W.Text(ui, 12, MUTED[1], MUTED[2], MUTED[3])
	ui.empty:SetPoint("CENTER")
	ui.empty:SetWidth(460)
	ui.empty:SetWordWrap(true)
	ui.empty:SetJustifyH("CENTER")
	ui.empty:SetText(L.GUIDE_NONE)
end

-- Mover el paso elegido
function GV.Move(d)
	if not ui or not ui.display then return end
	ui.sel = math.max(1, math.min(#ui.display, (ui.sel or 1) + d))
	ui.mode = "FOCUS"
	GV.Refresh()
end
function GV.Select(i) if ui then ui.sel = i ui.mode = "FOCUS" GV.Refresh() end end

local function drawRoute(skill, display, rank, maxR)
	local r = ui.route
	W.Backdrop(r, "inset")
	local w = r:GetWidth() or 0
	if w <= 0 then w = 868 end
	local x0, barW = 24, w - 48
	local function X(v) return x0 + (math.max(1, math.min(300, v)) - 1) / 299 * barW end
	local ar, ag, ab = W.Accent()
	r.name:SetText(ns.ProfessionName(skill))
	r.rank:SetText(maxR and rankName(maxR) or L.NOT_LEARNED)
	r.val:SetText(rank and ("|cff" .. string.format("%02x%02x%02x", math.floor(ar * 255), math.floor(ag * 255), math.floor(ab * 255)) .. rank .. " / " .. (maxR or 300) .. "|r") or "")
	local n = 0
	for _, e in ipairs(display) do if not e.kind or e.kind == "INFO" then n = n + 1 end end
	r.steps:SetText(string.format(L.GUIDE_N_STEPS, n))
	local by = -60
	r.bg:ClearAllPoints()
	r.bg:SetPoint("TOPLEFT", x0, by)
	r.bg:SetWidth(barW)
	r.bg:SetVertexColor(1, 1, 1, 0.08)
	r.fill:ClearAllPoints()
	r.fill:SetPoint("TOPLEFT", x0, by)
	r.fill:SetWidth(math.max(0.01, rank and (X(rank) - x0) or 0.01))
	r.fill:SetVertexColor(ar, ag, ab, 0.9)
	r.fill:SetShown(rank ~= nil)
	-- separaciones de los pasos
	local ti = 0
	for _, e in ipairs(display) do
		if not e.kind or e.kind == "INFO" then
			ti = ti + 1
			local t = r.ticks[ti] or r:CreateTexture(nil, "ARTWORK", nil, 3)
			r.ticks[ti] = t
			t:SetTexture(W.WHITE)
			t:SetSize(1, 10)
			t:ClearAllPoints()
			t:SetPoint("TOPLEFT", X(e.st.from), by)
			t:SetVertexColor(0, 0, 0, 0.5)
			t:Show()
		end
	end
	for i = ti + 1, #r.ticks do r.ticks[i]:Hide() end
	-- rangos: raya y nombre debajo; números en los extremos
	local caps = { 75, 150, 225 }
	for i, cap in ipairs(caps) do
		local m = r.marks[i] or r:CreateTexture(nil, "ARTWORK", nil, 4)
		r.marks[i] = m
		m:SetTexture(W.WHITE)
		m:SetSize(2, 16)
		m:ClearAllPoints()
		m:SetPoint("TOPLEFT", X(cap) - 1, by + 3)
		m:SetVertexColor(1, 1, 1, 0.35)
		local lb = r.labels[i] or W.Text(r, 10)
		r.labels[i] = lb
		lb:ClearAllPoints()
		lb:SetPoint("TOP", r, "TOPLEFT", X(cap), by - 14)
		lb:SetText(rankName(({ [75] = 150, [150] = 225, [225] = 300 })[cap]) .. "  " .. ns.MC() .. cap .. "|r")
		lb:SetTextColor(ar, ag, ab)
	end
	-- iconos de los pasos encima de la barra (sin pisarse): pasa el ratón para verlo, clic para abrirlo
	local lastX, k = -100, 0
	for di, e in ipairs(display) do
		if not e.kind or e.kind == "INFO" then
			local x = X(e.st.from)
			if x - lastX >= 22 then
				k = k + 1
				local b = r.icons[k]
				if not b then
					b = CreateFrame("Button", nil, r)
					b:SetSize(20, 20)
					b.tex = b:CreateTexture(nil, "ARTWORK")
					b.tex:SetAllPoints()
					b.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
					b.hl = b:CreateTexture(nil, "HIGHLIGHT")
					b.hl:SetTexture("Interface\\Buttons\\ButtonHilight-Square")
					b.hl:SetBlendMode("ADD")
					b.hl:SetAllPoints()
					b:SetScript("OnEnter", function(self)
						local info = GV.EntryInfo(GV.Skill(), self.entry)
						GameTooltip:SetOwner(self, "ANCHOR_TOP")
						GameTooltip:SetText(info.title)
						GameTooltip:AddLine(info.sub, 0.8, 0.8, 0.8)
						GameTooltip:Show()
					end)
					b:SetScript("OnLeave", function() GameTooltip:Hide() end)
					b:SetScript("OnClick", function(self) GV.Select(self.di) end)
					r.icons[k] = b
				end
				local info = GV.EntryInfo(skill, e)
				b.entry, b.di = e, di
				b.tex:SetTexture(info.icon)
				b.tex:SetDesaturated(entryState(e, rank, maxR) == "done")
				b:ClearAllPoints()
				b:SetPoint("BOTTOM", r, "TOPLEFT", x + 10, by + 4)
				b:SetAlpha(di == ui.sel and 1 or 0.85)
				b:Show()
				lastX = x
			end
		end
	end
	for i = k + 1, #r.icons do r.icons[i]:Hide() end
	-- tu punto y tu límite
	if rank then
		W.Backdrop(r.cur, "button")
		r.cur:SetBackdropColor(ar, ag, ab, 1)
		r.cur:SetBackdropBorderColor(ar, ag, ab, 1)
		r.cur.text:SetText(rank)
		r.cur:SetWidth((r.cur.text:GetStringWidth() or 16) + 10)
		r.cur:ClearAllPoints()
		r.cur:SetPoint("TOP", r, "TOPLEFT", X(rank), by + 18)
		r.cur:SetFrameLevel(r:GetFrameLevel() + 5)
		r.cur:Show()
	else r.cur:Hide() end
	if maxR and maxR < 300 then
		r.limit:ClearAllPoints()
		r.limit:SetPoint("TOP", r, "TOPLEFT", X(maxR), by - 26)
		r.limit:SetText(string.format(L.GUIDE_LIMIT, maxR))
		r.limit:Show()
	else r.limit:Hide() end
end

local BADGE = { now = { 0.36, 0.63, 1 }, done = { 0.3, 0.7, 0.4 }, todo = { 0.35, 0.37, 0.42 } }
local function drawFocus(skill, display, rank, maxR)
	local fc = ui.focus
	local e = display[ui.sel] or display[1]
	local info = GV.EntryInfo(skill, e)
	local state = entryState(e, rank, maxR)
	local ar, ag, ab = W.Accent()
	W.Backdrop(fc, "inset")
	if state == "now" then fc:SetBackdropBorderColor(ar, ag, ab, 1) end
	fc.icon:SetTexture(info.icon)
	fc.spell, fc.n, fc.idx, fc.skill = info.spell, info.n, e.idx, skill
	local bc = BADGE[state]
	if state == "now" then bc = { ar, ag, ab } end
	W.Backdrop(fc.badge, "button")
	fc.badge:SetBackdropColor(bc[1], bc[2], bc[3], 1)
	fc.badge:SetBackdropBorderColor(bc[1], bc[2], bc[3], 1)
	fc.badge.text:SetText(state == "now" and L.GUIDE_NOW or (state == "done" and L.GUIDE_DONE_UP or L.GUIDE_TODO))
	fc.badge:SetWidth((fc.badge.text:GetStringWidth() or 40) + 16)
	fc.pos:SetText(string.format(L.GUIDE_POS, ui.sel, #display))
	fc.prev:Reskin() fc.next:Reskin()
	fc.go:Hide()
	fc.title:SetText(info.title)
	fc.title:SetTextColor(ar, ag, ab)
	fc.sub:SetText(info.sub or "")
	local isRec = info.spell ~= nil
	fc.main:SetShown(isRec) fc.shop:SetShown(isRec)
	fc.alt:SetShown(isRec and (info.nOpts or 1) > 1)
	if isRec then
		fc.main.highlight = true
		fc.main:Reskin() fc.shop:Reskin()
		if fc.alt:IsShown() then fc.alt:SetLabel(string.format(L.GUIDE_ALT_SHORT_N, info.k, info.nOpts)) fc.alt:Reskin() end
		fc.shop:ClearAllPoints()
		fc.shop:SetPoint("TOPRIGHT", fc.main, "BOTTOMRIGHT", 0, -6)
		if fc.alt:IsShown() then fc.alt:SetWidth((fc.alt.text:GetStringWidth() or 110) + 28) end
	end
	-- tres paneles: materiales, dónde aprenderla, notas
	local w = fc:GetWidth() or 0
	if w <= 0 then w = 868 end
	local pw = (w - 32 - 10) / 2
	local top = -132
	fc.notes:Hide()
	for i, p in ipairs({ fc.mats, fc.cost }) do
		W.Backdrop(p, "inset")
		p:ClearAllPoints()
		p:SetPoint("TOPLEFT", fc, "TOPLEFT", 16 + (i - 1) * (pw + 10), top)
		p:SetSize(pw, 128)
	end
	W.Backdrop(fc.where, "inset")
	fc.where:ClearAllPoints()
	fc.where:SetPoint("TOPLEFT", fc.mats, "BOTTOMLEFT", 0, -10)
	fc.where:SetPoint("BOTTOMRIGHT", fc, "BOTTOMRIGHT", -16, 14)
	local reag = info.rec and info.rec.reagents or {}
	if info.items then
		reag = {}
		for _, id in ipairs(info.items) do reag[#reag + 1] = { id = id, gather = true } end
	end
	for j = 1, math.max(#reag, #fc.mats.rows) do
		local b = fc.mats.rows[j]
		local rg = reag[j]
		if rg and not b then b = matRow(fc.mats) fc.mats.rows[j] = b end
		if b then
			if rg and j <= 5 then
				local need = (rg.count or 1) * (info.n or 1)
				local have = W.Count(rg.id) or 0
				b.id = rg.id
				b.icon:SetTexture(W.ItemIcon(rg.id) or 134400)
				b.text:SetText(W.ItemName(rg.id) or ("#" .. rg.id))
				if rg.gather then b.val:SetText(ns.MC() .. "×" .. have .. "|r")
				else b.val:SetText((have >= need and "|cff4cd17a" or "|cffe8e2d0") .. have .. "/" .. need .. "|r") end
				b:ClearAllPoints()
				b:SetPoint("TOPLEFT", 12, -28 - (j - 1) * 22)
				b:SetPoint("RIGHT", fc.mats, "RIGHT", -12, 0)
				b:Show()
			else b:Hide() end
		end
	end
	fc.mats.empty:SetText(#reag == 0 and "—" or "")
	local need = e.st and GV.RankNeedText(skill, e.st, maxR)
	-- (1.13.5) instructores, vendedores… cada uno en su línea con botón «Mapa», como en «Sin aprender»
	fc.where.lines = fc.where.lines or {}
	for _, ln in ipairs(fc.where.lines) do ln:Hide() end
	local nl = 0
	local function addLine(src)
		nl = nl + 1
		local ln = fc.where.lines[nl]
		if not ln then
			ln = CreateFrame("Frame", nil, fc.where)
			ln:SetHeight(19)
			ln.map = W.Button(ln, L.MAP, 46, 18, function(self)
				local p = self:GetParent()
				if p.journal and ns.Journal then ns.Journal.Open(p.journal)
				else ns.ShowOnMap(p.npc, p.area, p.title, p.mapID, p.x, p.y) end
			end)
			ln.map:SetPoint("RIGHT")
			ln.map.tip = L.MAP_TIP
			ln.text = W.Text(ln, 11)
			ln.text:SetPoint("LEFT")
			ln.text:SetPoint("RIGHT", ln.map, "LEFT", -6, 0)
			fc.where.lines[nl] = ln
		end
		ln.npc, ln.area, ln.title, ln.mapID, ln.x, ln.y, ln.journal = src.npc, src.area, src.title, src.mapID, src.x, src.y, src.journal
		ln.text:SetText((src.text or ""):gsub("^%s+", ""))
		ln.map:SetShown(src.map and true or false)
		ln.map:Reskin()
		ln:ClearAllPoints()
		ln:SetPoint("TOPLEFT", fc.where, "TOPLEFT", 12, -28 - (nl - 1) * 21)
		ln:SetPoint("RIGHT", fc.where, "RIGHT", -12, 0)
		ln:Show()
	end
	if isRec and not (ns.IsKnown(info.rec.spell) or info.rec.auto) then
		local ok, src = pcall(ns.Book.Sources, info.rec)
		if ok and src then
			local fac = (UnitFactionGroup and UnitFactionGroup("player")) == "Horde" and "H" or "A"
			for _, k in ipairs({ "common", fac }) do
				for _, l in ipairs(src[k] or {}) do if nl < 5 then addLine(l) end end
			end
		end
	end
	fc.where.text:ClearAllPoints()
	fc.where.text:SetPoint("TOPLEFT", fc.where, "TOPLEFT", 12, -30 - nl * 21)
	fc.where.text:SetPoint("RIGHT", fc.where, "RIGHT", -12, 0)
	if isRec then
		local extra = {}
		if need then extra[#extra + 1] = need end
		if nl == 0 then extra[#extra + 1] = learnText(info.rec) end
		local item = recipeItemOf(info.rec)
		if item and not (info.rec.sources and info.rec.sources.b) and not ns.IsKnown(info.rec.spell) then
			local p = ns.Prices.AH(item)
			extra[#extra + 1] = "|cff4cd17a" .. L.GUIDE_BOE .. (p and (" · " .. ns.Coins(p)) or "") .. "|r"
		end
		fc.where.text:SetText(table.concat(extra, "\n\n"))
	elseif e.kind == "TRAIN" then
		-- rango que solo enseña un instructor concreto (p. ej. Encantamiento Artesano: Annora, en Uldaman)
		if e.t.where then fc.where.text:SetText("|cfff2c641" .. string.format(L.GUIDE_TRAIN_ONLY, e.t.where) .. "|r")
		else fc.where.text:SetText(string.format(L.GUIDE_TRAIN_WHERE, ns.ProfessionName(skill))) end
	else
		fc.where.text:SetText(need or "—")
	end
	-- las notas del paso, debajo de dónde aprenderla
	if info.note and info.note ~= "" then
		local cur = fc.where.text:GetText() or ""
		fc.where.text:SetText((cur ~= "" and cur ~= "—") and (cur .. "\n\n" .. ns.MC() .. info.note .. "|r") or (ns.MC() .. info.note .. "|r"))
	end
	-- coste: lo que te falta para este paso y lo que queda hasta el final
	if isRec then
		local c, missing, unk = GV.StepCost(info)
		fc.cost.value:SetText(ns.Coins(math.floor(c + 0.5)) .. (unk and " +?" or ""))
		local tail, tu = GV.CostToEnd(skill, display, ui.sel, rank)
		local last = display[#display] and display[#display].st and display[#display].st.to or 300
		fc.cost.text:SetText((missing and L.GUIDE_COST_BUY or ("|cff4cd17a" .. L.GUIDE_COST_HAVE .. "|r")) .. "\n\n" ..
			string.format(L.GUIDE_COST_END, last, ns.Coins(math.floor(tail + 0.5), false, true) .. (tu and " +?" or "")))
	else
		fc.cost.value:SetText("—")
		fc.cost.text:SetText("")
	end
	-- abajo
	local nr = ui.nextRank
	W.Backdrop(nr, "inset")
	local nextT
	for _, t in ipairs(GV.TrainFor(skill)) do if not (maxR and maxR >= t.nxt) then nextT = t break end end
	local blocked = nextT and rank and maxR and rank >= maxR and maxR < 300
	if blocked then
		nr:SetBackdropColor(0.42, 0.08, 0.07, 0.95)
		nr:SetBackdropBorderColor(1, 0.35, 0.3, 1)
		nr.title:SetText(string.format(L.GUIDE_P_BLOCKED, maxR))
		nr.title:SetTextColor(1, 0.5, 0.45)
	else
		nr.title:SetText(L.GUIDE_P_NEXTRANK)
		nr.title:SetTextColor(MUTED[1], MUTED[2], MUTED[3])
	end
	if blocked then
		-- tope de habilidad: qué hacer para pasarlo
		nr.main:SetText(string.format(L.GUIDE_NR_GO, rankName(nextT.nxt)))
		if nextT.where then nr.sub:SetText(string.format(L.GUIDE_NR_GO_AT, nextT.where, nextT.level, nextT.nxt))
		else nr.sub:SetText(string.format(L.GUIDE_NR_GO_SUB, ns.ProfessionName(skill), nextT.level, nextT.nxt)) end
	elseif nextT then
		nr.main:SetText(string.format(L.GUIDE_NR_MAIN, rankName(nextT.nxt), nextT.at))
		local status
		if rank and rank >= nextT.at then status = "|cff4cd17a" .. L.GUIDE_NR_READY .. "|r"
		elseif rank then status = string.format(L.GUIDE_NR_LEFT, nextT.at - rank)
		else status = "" end
		nr.sub:SetText((nextT.where and (nextT.where .. "  ·  ") or "") .. string.format(L.GUIDE_NR_SUB, nextT.level, nextT.nxt) .. (status ~= "" and ("  ·  " .. status) or ""))
	else
		nr.main:SetText(L.GUIDE_NR_MAX)
		nr.sub:SetText("")
	end
	local af = ui.after
	W.Backdrop(af, "inset")
	local ne = display[(ui.sel or 1) + 1]
	if ne then
		local ni = GV.EntryInfo(skill, ne)
		af.icon:SetTexture(ni.icon)
		af.main:SetText(ni.title)
		af.sub:SetText(ni.sub or "")
		af.icon:Show()
	else
		af.icon:Hide()
		af.main:SetText(L.GUIDE_END)
		af.sub:SetText("")
	end
end

-------------------------------------------------------------------------------
-- (1.13.1) Diseño: círculo de progreso arriba, ruta vertical de pasos a la izquierda, detalle a la
-- derecha y, si estás en tu tope, un cartel amarillo
-------------------------------------------------------------------------------
local CIRCLE = "Interface\\CHARACTERFRAME\\TempPortraitAlphaMask"
local LIST_W, ROW_H = 236, 38
local function buildA()
	-- círculo que se rellena con tu habilidad (de 0 a 300)
	ui.ring = CreateFrame("Frame", nil, ui)
	ui.ring:SetSize(52, 52)
	ui.ring:SetPoint("TOPLEFT", 0, -32)
	ui.ring.base = ui.ring:CreateTexture(nil, "BACKGROUND")
	ui.ring.base:SetAllPoints()
	ui.ring.base:SetTexture(CIRCLE)
	ui.ring.cd = CreateFrame("Cooldown", nil, ui.ring, "CooldownFrameTemplate")
	ui.ring.cd:SetAllPoints()
	pcall(ui.ring.cd.SetSwipeTexture, ui.ring.cd, CIRCLE)
	pcall(ui.ring.cd.SetDrawEdge, ui.ring.cd, false)
	pcall(ui.ring.cd.SetDrawBling, ui.ring.cd, false)
	pcall(ui.ring.cd.SetHideCountdownNumbers, ui.ring.cd, true)
	ui.ring.top = CreateFrame("Frame", nil, ui.ring)
	ui.ring.top:SetAllPoints()
	ui.ring.top:SetFrameLevel(ui.ring:GetFrameLevel() + 5)
	ui.ring.hole = ui.ring.top:CreateTexture(nil, "ARTWORK")
	ui.ring.hole:SetPoint("CENTER")
	ui.ring.hole:SetSize(38, 38)
	ui.ring.hole:SetTexture(CIRCLE)
	ui.ring.text = W.Text(ui.ring.top, 13)
	ui.ring.text:SetPoint("CENTER")
	ui.ring.text:SetJustifyH("CENTER")
	ui.head = W.Text(ui, 16)
	ui.head:SetPoint("TOPLEFT", ui.ring, "TOPRIGHT", 12, -6)
	ui.headSub = W.Text(ui, 11, MUTED[1], MUTED[2], MUTED[3])
	ui.headSub:SetPoint("TOPLEFT", ui.head, "BOTTOMLEFT", 0, -4)
	-- lista de pasos
	ui.list = CreateFrame("Frame", nil, ui, "BackdropTemplate")
	ui.list:SetPoint("TOPLEFT", 0, -94)
	ui.list:SetWidth(LIST_W)
	ui.lsf = CreateFrame("ScrollFrame", nil, ui.list)
	ui.lsf:SetPoint("TOPLEFT", 4, -4)
	ui.lsf:SetPoint("BOTTOMRIGHT", -4, 4)
	ui.lc = CreateFrame("Frame", nil, ui.lsf)
	ui.lc:SetSize(LIST_W - 8, 10)
	ui.lsf:SetScrollChild(ui.lc)
	ui.lsf:EnableMouseWheel(true)
	ui.lsf:SetScript("OnMouseWheel", function(self, delta)
		local max = math.max(0, ui.lc:GetHeight() - self:GetHeight())
		self:SetVerticalScroll(math.max(0, math.min(max, self:GetVerticalScroll() - delta * ROW_H)))
	end)
	ui.rows = {}
	-- cartel del tope (amarillo, letras negras)
	ui.banner = CreateFrame("Frame", nil, ui, "BackdropTemplate")
	ui.banner:SetHeight(28)
	ui.banner:SetPoint("BOTTOMLEFT", 0, 0)
	ui.banner:SetPoint("BOTTOMRIGHT", 0, 0)
	ui.banner.text = W.Text(ui.banner, 12, 0.08, 0.07, 0.05)
	ui.banner.text:SetPoint("LEFT", 12, 0)
	ui.banner.text:SetPoint("RIGHT", -12, 0)
	ui.banner.text.mcfOwnColor = true
end

local function stepRow()
	local r = CreateFrame("Button", nil, ui.lc)
	r:SetHeight(ROW_H - 4)
	r.bg = r:CreateTexture(nil, "BACKGROUND")
	r.bg:SetAllPoints()
	r.bg:SetTexture(W.WHITE)
	r.bar = r:CreateTexture(nil, "ARTWORK")
	r.bar:SetTexture(W.WHITE)
	r.bar:SetWidth(3)
	r.bar:SetPoint("TOPLEFT")
	r.bar:SetPoint("BOTTOMLEFT")
	r.icon = r:CreateTexture(nil, "ARTWORK")
	r.icon:SetSize(24, 24)
	r.icon:SetPoint("LEFT", 8, 0)
	r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	r.name = W.Text(r, 12)
	r.name:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 8, 1)
	r.name:SetPoint("RIGHT", -4, 0)
	r.sub = W.Text(r, 10, MUTED[1], MUTED[2], MUTED[3])
	r.sub:SetPoint("TOPLEFT", r.name, "BOTTOMLEFT", 0, -2)
	r.sub:SetPoint("RIGHT", -4, 0)
	r.hl = r:CreateTexture(nil, "HIGHLIGHT")
	r.hl:SetAllPoints()
	r.hl:SetTexture(W.WHITE)
	r.hl:SetVertexColor(1, 1, 1, 0.06)
	r:SetScript("OnClick", function(self) GV.Select(self.di) end)
	return r
end

local function drawA(skill, display, rank, maxR)
	if not ui.ring then buildA() end
	local ar, ag, ab = W.Accent()
	-- círculo
	local frac = rank and math.min(1, rank / 300) or 0
	ui.ring.base:SetVertexColor(ar, ag, ab, 1)
	ui.ring.hole:SetVertexColor(0.09, 0.1, 0.13, 1)
	pcall(ui.ring.cd.SetSwipeColor, ui.ring.cd, 0.2, 0.22, 0.28, 1)
	if GetTime then
		pcall(ui.ring.cd.SetCooldown, ui.ring.cd, GetTime() - frac * 1000, 1000)
		pcall(ui.ring.cd.Pause, ui.ring.cd)
	end
	ui.ring.text:SetText(rank and tostring(rank) or "—")
	ui.head:SetText(ns.ProfessionName(skill) .. "  " .. ns.MC() .. (maxR and rankName(maxR) or L.NOT_LEARNED) .. "|r")
	local left = 0
	for _, e in ipairs(display) do if entryState(e, rank, maxR) ~= "done" then left = left + 1 end end
	ui.headSub:SetText(string.format(L.GUIDE_HEAD_SUB, math.floor(frac * 100 + 0.5), left))
	-- cartel del tope
	local nextT
	for _, t in ipairs(GV.TrainFor(skill)) do if not (maxR and maxR >= t.nxt) then nextT = t break end end
	local blocked = nextT and rank and maxR and rank >= maxR and maxR < 300
	ui.banner:SetShown(blocked and true or false)
	if blocked then
		W.Backdrop(ui.banner, "button")
		ui.banner:SetBackdropColor(0.98, 0.82, 0.25, 1)
		ui.banner:SetBackdropBorderColor(0.98, 0.82, 0.25, 1)
		local where = nextT.where or string.format(L.GUIDE_ANY_TRAINER, ns.ProfessionName(skill))
		ui.banner.text:SetText(string.format(L.GUIDE_BANNER, maxR, rankName(nextT.nxt), where))
		ui.banner.text:SetTextColor(0.08, 0.07, 0.05)
	end
	local bottom = blocked and 36 or 0
	-- lista de pasos (ruta vertical)
	W.Backdrop(ui.list, "inset")
	ui.list:ClearAllPoints()
	ui.list:SetPoint("TOPLEFT", 0, -94)
	ui.list:SetPoint("BOTTOMLEFT", 0, bottom)
	ui.list:SetWidth(LIST_W)
	ui.lc:SetWidth(LIST_W - 8)
	local y = 0
	for di, e in ipairs(display) do
		local r = ui.rows[di] or stepRow()
		ui.rows[di] = r
		local info = GV.EntryInfo(skill, e)
		local state = entryState(e, rank, maxR)
		r.di = di
		r:ClearAllPoints()
		r:SetPoint("TOPLEFT", 0, -y)
		r:SetPoint("RIGHT", ui.lc, "RIGHT", 0, 0)
		r.icon:SetTexture(info.icon)
		r.name:SetText(info.title)
		local sub = e.kind == "TRAIN" and (info.sub or "") or ((e.st and (e.st.from .. "–" .. e.st.to) or "") ..
			(state == "done" and ("  ·  " .. L.GUIDE_DONE) or (state == "now" and ("  ·  " .. L.GUIDE_NOW_LOW) or "")))
		r.sub:SetText(sub)
		local sel = di == ui.sel
		if e.kind == "TRAIN" then
			r.bg:SetVertexColor(0.98, 0.82, 0.25, sel and 1 or 0.85)   -- amarillo: subir el tope en el instructor
		elseif sel then r.bg:SetVertexColor(ar, ag, ab, 0.18)
		else r.bg:SetVertexColor(1, 1, 1, 0) end
		r.bar:SetVertexColor(ar, ag, ab, 1)
		r.bar:SetShown(sel)
		if e.kind == "TRAIN" then
			r.name:SetTextColor(0.08, 0.07, 0.05)
			r.sub:SetTextColor(0.22, 0.2, 0.14)
		else
			r.name:SetTextColor(state == "now" and ar or 0.92, state == "now" and ag or 0.92, state == "now" and ab or 0.94)
			r.sub:SetTextColor(MUTED[1], MUTED[2], MUTED[3])
		end
		r:SetAlpha(state == "done" and 0.5 or 1)
		r:Show()
		y = y + ROW_H
	end
	for i = #display + 1, #ui.rows do ui.rows[i]:Hide() end
	ui.lc:SetHeight(math.max(10, y))
	if ui.listFor ~= skill then
		ui.listFor = skill
		local view = ui.lsf:GetHeight() or 0
		local target = ((ui.sel or 1) - 2) * ROW_H
		ui.lsf:SetVerticalScroll(math.max(0, math.min(math.max(0, y - view), target)))
	end
	-- detalle a la derecha
	ui.focus:ClearAllPoints()
	ui.focus:SetPoint("TOPLEFT", ui.list, "TOPRIGHT", 10, 0)
	ui.focus:SetPoint("BOTTOMRIGHT", ui, "BOTTOMRIGHT", 0, bottom)
	ui.focus:Show()
	drawFocus(skill, display, rank, maxR)
	for _, b in ipairs({ ui.route, ui.nextRank, ui.after, ui.allBtn, ui.shopBtn, ui.hint, ui.sf, ui.sbar }) do b:Hide() end
	ui.ring:Show() ui.head:Show() ui.headSub:Show() ui.list:Show()
end

function GV.Refresh()
	if not ui or not ui:IsShown() then return end
	local skill = GV.Skill()
	local g = skill and GV.Guide(skill)
	ui.empty:SetShown(not g)
	for _, c in ipairs(ui.cards) do c:Hide() end
	local blocks = { ui.route, ui.focus, ui.nextRank, ui.after, ui.allBtn, ui.shopBtn, ui.hint, ui.sf, ui.sbar, ui.credit }
	if not g then
		for _, b in ipairs(blocks) do b:Hide() end
		if ui.ring then for _, b in ipairs({ ui.ring, ui.head, ui.headSub, ui.list, ui.banner }) do b:Hide() end end
		ui.picker:Hide()
		return
	end
	ui.picker:Show()
	ui.picker:Refresh()
	if ui.picker.Reskin then ui.picker:Reskin() end
	-- (1.13.4) sin nombres de las fuentes en la interfaz
	ui.credit:SetText("")
	ui.credit:Hide()
	local rank, maxR = ns.SkillOf(skill)
	local display = GV.Display(g, skill, maxR)
	ui.display = display
	-- paso elegido: al cambiar de guía o abrirla, en el que estás (sin la profesión, el primero)
	if ui.selFor ~= skill or not ui.sel or ui.sel > #display then
		ui.selFor = skill
		ui.sel = 1
		if rank then for i, e in ipairs(display) do if entryState(e, rank, maxR) == "now" then ui.sel = i break end end end
	end
	do drawA(skill, display, rank, maxR) return end
	ui.route:Show()
	drawRoute(skill, display, rank, maxR)
	local list = ui.mode == "LIST"
	ui.allBtn:Show()
	ui.allBtn:SetLabel(list and L.GUIDE_BACK or string.format(L.GUIDE_ALL, #display))
	ui.allBtn:SetWidth((ui.allBtn.text:GetStringWidth() or 120) + 24)
	ui.allBtn:Reskin()
	ui.shopBtn:Hide()
	ui.hint:Show()
	for _, b in ipairs({ ui.focus, ui.nextRank, ui.after }) do b:SetShown(not list) end
	ui.sf:SetShown(list)
	ui.sbar:SetShown(list)
	if not list then
		local w = ui:GetWidth() or 0
		if w <= 0 then w = 868 end
		local hw = (w - 10) / 2
		ui.nextRank:ClearAllPoints()
		ui.nextRank:SetPoint("TOPLEFT", ui.focus, "BOTTOMLEFT", 0, -8)
		ui.nextRank:SetSize(hw, 78)
		ui.after:ClearAllPoints()
		ui.after:SetPoint("TOPLEFT", ui.nextRank, "TOPRIGHT", 10, 0)
		ui.after:SetPoint("RIGHT", ui, "RIGHT", 0, 0)
		ui.after:SetHeight(78)
		drawFocus(skill, display, rank, maxR)
		return
	end
	-- lista con todos los pasos
	local w = ui.sf:GetWidth() or 0
	if w <= 0 then w = 820 end
	ui.c:SetWidth(w)
	local y = 0
	local curY
	for ci, e in ipairs(display) do
		local c = ui.cards[ci] or card(ui.c)
		ui.cards[ci] = c
		if e.kind then
			local y0 = y
			y = GV.InfoCard(c, e, skill, rank, maxR, y)
			if not curY and c.accent:IsShown() then curY = y0 end
		else
		local i, st = e.idx, e.st
		for _, k in ipairs(RECIPE_BITS) do if k ~= "alt" then c[k]:Show() end end
		c.learn:SetWidth(0)
		c.learn:SetWordWrap(false)
		local opt, k, nOpts = GV.Option(skill, i)
		local spell, n = opt[1], opt[2]
		local rec = ns.GetRecipe(spell)
		c.skill, c.idx, c.spell, c.n = skill, i, spell, n
		W.Backdrop(c, "inset")
		c:ClearAllPoints()
		c:SetPoint("TOPLEFT", 0, -y)
		c:SetPoint("RIGHT", ui.c, "RIGHT", 0, 0)
		c.range:SetText(st.from .. "–" .. st.to)
		local done = rank and rank >= st.to
		local current = rank and rank >= st.from and rank < st.to
		c.state:SetText(done and L.GUIDE_DONE or (current and ("|cfff2c641" .. L.GUIDE_NOW .. "|r") or ""))
		c:SetAlpha(done and 0.55 or 1)
		local ar, ag, ab = W.Accent()
		c.accent:SetVertexColor(ar, ag, ab, 1)
		c.accent:SetShown(current and true or false)
		c.icon:SetTexture(rec and ns.Book.RecipeIcon and ns.Book.RecipeIcon(rec) or 134400)
		c.name:SetText((W.SpellName(spell) or ("#" .. spell)) .. "  " .. ns.MC() .. "×" .. n .. "|r")
		c.learn:SetText(rec and learnText(rec) or "")
		local wt = GV.WhereText(rec)
		local need = GV.RankNeedText(skill, st, maxR)
		if need then wt = need .. (wt ~= "" and ("\n" .. wt) or "") end
		c.where:SetText(wt)
		local wh = (wt ~= "" and (c.where:GetStringHeight() or 12) + 4) or 0
		local maxW = math.max(200, (w or 820) - 96 - 212)
		local x, row, top = 0, 0, 10 + 30 + 4 + wh + 6
		local reag = rec and rec.reagents or {}
		for j = 1, math.max(#reag, #c.matBtns) do
			local b = c.matBtns[j]
			local r = reag[j]
			if r and not b then
				b = CreateFrame("Button", nil, c)
				b:SetHeight(18)
				b.icon = b:CreateTexture(nil, "ARTWORK")
				b.icon:SetSize(16, 16)
				b.icon:SetPoint("LEFT")
				b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
				b.text = W.Text(b, 11)
				b.text:SetPoint("LEFT", b.icon, "RIGHT", 4, 0)
				b:SetScript("OnEnter", function(self) if self.id then tipItem(self, self.id) end end)
				b:SetScript("OnLeave", function() GameTooltip:Hide() end)
				c.matBtns[j] = b
			end
			if b then
				if r then
					local need = (r.count or 1) * n
					local have = W.Count(r.id) or 0
					local col = have >= need and "|cff4cd17a" or "|cffe8e2d0"
					b.id = r.id
					b.icon:SetTexture(W.ItemIcon(r.id) or 134400)
					b.text:SetText((W.ItemName(r.id) or ("#" .. r.id)) .. " " .. col .. have .. "/" .. need .. "|r")
					local bw = (b.text:GetStringWidth() or 80) + 22
					b:SetWidth(bw)
					if x > 0 and x + bw > maxW then x, row = 0, row + 1 end
					b:ClearAllPoints()
					b:SetPoint("TOPLEFT", c, "TOPLEFT", 96 + x, -(top + row * 20))
					x = x + bw + 14
					b:Show()
				else b:Hide() end
			end
		end
		local matsH = (#reag > 0) and ((row + 1) * 20) or 0
		local nt = st.note and L["GUIDE_NOTE_" .. st.note]
		c.note:SetText(nt and string.format(nt, unpack(st.args or {})) or "")
		c.note:ClearAllPoints()
		c.note:SetPoint("TOPLEFT", c, "TOPLEFT", 96, -(top + matsH + 4))
		c.note:SetPoint("RIGHT", c, "RIGHT", -200, 0)
		local noteH = (c.note:GetText() or "") ~= "" and ((c.note:GetStringHeight() or 12) + 6) or 0
		c.h = math.max(CARD_H, top + matsH + noteH + 12)
		c:SetHeight(c.h)
		c.view:Reskin() c.shop:Reskin()
		if nOpts > 1 then
			c.alt:SetLabel(string.format(L.GUIDE_ALT_N, k, nOpts))
			c.alt:Reskin()
			c.alt:Show()
		else
			c.alt:Hide()
		end
		c:Show()
		if not curY and current then curY = y end
		y = y + (c.h or CARD_H) + GAP
		end
	end
	ui.c:SetHeight(math.max(10, y))
	if ui.scrollFor ~= skill then
		ui.scrollFor = skill
		local view = ui.sf:GetHeight() or 0
		local max = math.max(0, y - view)
		ui.sf:SetVerticalScroll(math.max(0, math.min(max, (rank and curY) or 0)))
	end
end

function GV.Show(parent)
	if not ui then build(parent) end
	if not ui:IsShown() then ui.scrollFor = nil ui.selFor = nil ui.listFor = nil end
	ui:Show()
	GV.Refresh()
end
function GV.Hide() if ui then ui:Hide() end end
function GV.IsShown() return ui and ui:IsShown() or false end
GV.UI = function() return ui end

-- la página de la pestaña del mapa
if ns.Book then
	ns.Book.GuidePage = { Show = GV.Show, Hide = GV.Hide, IsShown = GV.IsShown }
end
for _, e in ipairs({ "BAGS", "DATA", "SETTINGS", "SHOPPING" }) do
	ns.On(e, function() if GV.IsShown() then GV.Refresh() end end)
end
