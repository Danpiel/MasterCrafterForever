-- MasterCrafter Forever · el libro: ventana única con lista por secciones (como el juego) y detalle
local ADDON, ns = ...
local L, W = ns.L, ns.W
local Book = {}
ns.Book = Book

local ROW_H, ROWS = 24, 19
local WIDTH, HEIGHT, LIST_W = 900, 640, 380
local TOP = -124 -- arriba de la lista y del detalle (alineados)
local Y_ICONS, Y_BAR, Y_FILTER = -50, -54, -92 -- cabecera de la profesión, buscador, filtros
local TAB_SIZE, TAB_GAP, TAB_Y = 36, 4, -40 -- pestañas (secciones y profesiones), en vertical a la derecha
local SECTION_GAP = 10
local COLOR_ORDER = { orange = 1, yellow = 2, green = 3, grey = 4, red = 5, unknown = 6 }

local f -- ventana
local state = { skill = nil, selected = nil, offset = 0, search = "", collapsed = {}, page = nil }
local list = {}

-------------------------------------------------------------------------------
-- Utilidades
-------------------------------------------------------------------------------
-- Icono de la receta: el del objeto creado o, si no crea nada (encantamientos), el de la profesión
local function recipeIcon(rec)
	if rec.product then return W.ItemIcon(rec.product) end
	return ns.PROF_ICON[rec.skill] or 134400
end
Book.RecipeIcon = recipeIcon

-- Shift-clic: enlace al chat (receta o objeto), como en las ventanas del juego
function Book.InsertLink(link)
	if not link then return false end
	local insert = (ChatFrameUtil and ChatFrameUtil.InsertLink) or ChatEdit_InsertLink
	if insert and ns.SafeCall(insert, link) then return true end
	local eb = ChatEdit_GetActiveWindow and ChatEdit_GetActiveWindow()
	if not eb and ChatFrame_OpenChat then
		ChatFrame_OpenChat(link)
		return true
	end
	if eb then eb:Insert(link) return true end
	return false
end

-- (1.22.3) enlace de la profesión al chat: la del juego tiene que estar abierta (la API solo da la abierta)
function Book.LinkProfession(skill)
	local open = ns.OpenProfession()
	if not skill or open ~= skill then
		ns.Print(L.LINK_PROF_OPEN)
		return false
	end
	local link = ns.SafeCall(C_TradeSkillUI and C_TradeSkillUI.GetTradeSkillListLink)
	if type(link) ~= "string" or link == "" then
		ns.Print(L.LINK_PROF_NONE)
		return false
	end
	return Book.InsertLink(link)
end

function Book.ItemLink(id)
	if not id then return nil end
	local link = ns.SafeCall(C_Item and C_Item.GetItemLinkByID, id)
	if link then return link end
	local _, l = ns.SafeCall(C_Item and C_Item.GetItemInfo or GetItemInfo, id)
	return l
end

function Book.RecipeLink(rec)
	local link = ns.SafeCall(C_TradeSkillUI and C_TradeSkillUI.GetRecipeLink, rec.spell)
	if not link then link = ns.SafeCall(C_Spell and C_Spell.GetSpellLink, rec.spell) or ns.SafeCall(GetSpellLink, rec.spell) end
	if not link and rec.product then link = Book.ItemLink(rec.product) end
	return link
end

-- Tooltip de una receta en el idioma del cliente: el del hechizo de la receta; si el juego no da
-- nada, el del objeto fabricado. Debajo, la probabilidad y el margen de MasterCrafter.
function Book.RecipeTooltip(owner, rec, e)
	GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
	local ok = false
	if GameTooltip.SetRecipeResultItem and ns.IsKnown(rec.spell) then
		ok = pcall(GameTooltip.SetRecipeResultItem, GameTooltip, rec.spell) and (GameTooltip:NumLines() or 0) > 0
	end
	if not ok and GameTooltip.SetSpellByID then
		ok = pcall(GameTooltip.SetSpellByID, GameTooltip, rec.spell) and (GameTooltip:NumLines() or 0) > 0
	end
	if not ok and rec.product then
		ok = pcall(GameTooltip.SetItemByID, GameTooltip, rec.product) and (GameTooltip:NumLines() or 0) > 0
	end
	if not ok then GameTooltip:SetText(W.SpellName(rec.spell), 1, 0.82, 0) end
	if e and e.chance then
		GameTooltip:AddLine(" ")
		GameTooltip:AddDoubleLine(L.CHANCE_LABEL, math.floor(e.chance * 100 + 0.5) .. "%", 0.6, 0.6, 0.6, ns.ChanceColor(e.color, e.chance))
	end
	GameTooltip:AddLine(L.SHIFT_LINK, 0.5, 0.5, 0.5)
	if rec.product and ns.SafeCall(C_Item and C_Item.IsDressableItemByID, rec.product) ~= false then
		local _, _, _, equip = ns.SafeCall(C_Item and C_Item.GetItemInfoInstant, rec.product)
		if equip and equip ~= "" and equip ~= "INVTYPE_NON_EQUIP_IGNORE" then GameTooltip:AddLine(L.CTRL_TRYON, 0.5, 0.5, 0.5) end
	end
	GameTooltip:Show()
end

local function chatLinkClick()
	return IsModifiedClick and IsModifiedClick("CHATLINK") or (IsShiftKeyDown and IsShiftKeyDown())
end
Book.ChatLinkClick = chatLinkClick

-- Ctrl-clic: probarse el objeto en el probador, como en el juego (también con recetas sin aprender)
local function dressUpClick()
	if not (IsControlKeyDown and IsControlKeyDown()) then return false end
	return not IsModifiedClick or IsModifiedClick("DRESSUP") and true or false
end
function Book.TryOn(itemID)
	if not itemID then return false end
	local link = Book.ItemLink(itemID)
	if not link then return false end
	if DressUpItemLink then return DressUpItemLink(link) ~= false end
	if DressUpLink then return DressUpLink(link) ~= false end
	return false
end

-- flechas de entrada/salida de zona del mapa (atlas del cliente), teñidas
function Book.SetTrendArrow(tex, up)
	tex:SetTexCoord(0, 1, 0, 1)
	if not pcall(tex.SetAtlas, tex, up and "poi-door-arrow-up" or "poi-door-arrow-down", false) or not tex:GetAtlas() then
		tex:SetTexture(up and "Interface\\ICONS\\misc_arrowlup" or "Interface\\ICONS\\misc_arrowdown")
	end
	if up then tex:SetVertexColor(0.25, 0.95, 0.3) else tex:SetVertexColor(1, 0.25, 0.2) end
end

-- Moneda en la esquina superior izquierda del icono para las recetas trackeadas
local function trackCoin(parent, icon, size)
	local t = parent:CreateTexture(nil, "OVERLAY", nil, 7)
	t:SetTexture(ns.COIN_GOLD)
	t:SetSize(size, size)
	t:SetPoint("TOPLEFT", icon, "TOPLEFT", -math.floor(size / 3), math.floor(size / 3))
	t:Hide()
	return t
end

function ns.CategoryName(cat)
	if not cat or cat == 0 then return L.CAT_OTHER end
	local loc = GetLocale and GetLocale() or "enUS"
	ns.db.catNames = ns.db.catNames or {}
	ns.db.catNames[loc] = ns.db.catNames[loc] or {}
	local cache = ns.db.catNames[loc]
	if cache[cat] then return cache[cat] end
	local info = ns.SafeCall(C_TradeSkillUI and C_TradeSkillUI.GetCategoryInfo, cat)
	local name = info and ns.Plain(info.name)
	if name and name ~= "" then cache[cat] = name return name end
	local c = ns.Categories and ns.Categories[cat]
	return c and c[2] or L.CAT_OTHER
end

local function catOrder(cat)
	local c = ns.Categories and ns.Categories[cat]
	return c and c[1] or 99999
end

local function currentSkill()
	if state.skill then return state.skill end
	local open = ns.OpenProfession()
	if open then return open end
	local prof = ns.Char().prof
	for _, s in ipairs(ns.ALL_PROFESSIONS) do if prof[s] then return s end end
	return ns.PROFESSIONS[1]
end
Book.CurrentSkill = currentSkill

local function filterValue()
	local v = ns.P.recipes.filter
	-- (1.7) sin Guía: quien la tuviera elegida vuelve a Aprendidas
	if v ~= "LEARNED" and v ~= "UNLEARNED" then v = "LEARNED" ns.P.recipes.filter = v end
	return v
end

-------------------------------------------------------------------------------
-- Construcción de la lista (con cabeceras de sección)
-------------------------------------------------------------------------------
local function passesFilter(rec, known)
	local cfg = ns.P.recipes
	local valid = ns.db.valid[rec.skill]
	if valid and next(valid) and not valid[rec.spell] and not known then return false end
	if ns.HideSeason(rec) then return false end
	if filterValue() == "LEARNED" then
		if known and cfg.haveMats and not Book.HaveMats(rec) then return false end
		if known and (cfg.reqMin or cfg.reqMax) then
			local req = rec.req or 0
			if (cfg.reqMin and req < cfg.reqMin) or (cfg.reqMax and req > cfg.reqMax) then return false end
		end
		if known and cfg.skillUp then
			local rank = ns.SkillOf(rec.skill)
			if rank and ns.Difficulty(rec, rank) == "grey" then return false end
		end
		return known
	end
	return not known
end

-- Cuántas puedes crear con lo que llevas en las bolsas
function Book.CanMake(rec)
	local n = math.huge
	for _, r in ipairs(rec.reagents or {}) do
		n = math.min(n, math.floor((W.Count(r.id) or 0) / math.max(1, r.count or 1)))
	end
	return n == math.huge and 0 or n
end

-- ¿Tienes en las bolsas todo lo necesario para hacerla al menos una vez?
function Book.HaveMats(rec)
	for _, r in ipairs(rec.reagents or {}) do
		if (W.Count(r.id) or 0) < (r.count or 1) then return false end
	end
	return true
end

local function sorter(sort)
	return function(a, b)
		if sort == "NAME" then return a.name < b.name end
		if sort == "CHANCE" then
			local ca, cb = a.chance or -1, b.chance or -1
			if ca ~= cb then return ca > cb end
		elseif sort == "PROFIT" then
			local pa, pb = a.profit or -math.huge, b.profit or -math.huge
			if pa ~= pb then return pa > pb end
		else
			local oa, ob = COLOR_ORDER[a.color] or 9, COLOR_ORDER[b.color] or 9
			if oa ~= ob then return oa < ob end
			if a.rec.yellow ~= b.rec.yellow then return a.rec.yellow > b.rec.yellow end
		end
		return a.name < b.name
	end
end

function Book.BuildList()
	wipe(list)
	local skill = currentSkill()
	local rank = ns.SkillOf(skill)
	local cfg = ns.P.recipes
	local search = state.search ~= "" and state.search:lower() or nil
	local groups, order = {}, {}
	local total = 0
	for spell in pairs(ns.Recipes[skill] or {}) do
		local rec = ns.GetRecipe(spell)
		local known = ns.IsKnown(spell)
		if passesFilter(rec, known) then
			local name = W.SpellName(spell)
			local ok = true
			if search then
				local pn = rec.product and W.ItemName(rec.product) or ""
				ok = name:lower():find(search, 1, true) or (pn and pn:lower():find(search, 1, true))
			end
			local color, chance = ns.Difficulty(rec, rank or 0)
			if not rank then color, chance = "unknown", nil end
			if ok and (cfg.showGrey or color ~= "grey" or not known) then
				local b = ns.Prices.Breakdown(rec)
				local cat = rec.category or 0
				if not groups[cat] then groups[cat] = {} order[#order + 1] = cat end
				table.insert(groups[cat], { rec = rec, name = name, known = known, color = color, chance = chance, profit = b.profit })
				total = total + 1
			end
		end
	end
	table.sort(order, function(a, b)
		local oa, ob = catOrder(a), catOrder(b)
		if oa ~= ob then return oa < ob end
		return ns.CategoryName(a) < ns.CategoryName(b)
	end)
	local srt = sorter("DIFFICULTY")
	-- sin aprender: siempre de la habilidad requerida más baja a la más alta
	if filterValue() == "UNLEARNED" then
		srt = function(a, b)
			if a.rec.req ~= b.rec.req then return a.rec.req < b.rec.req end
			if a.rec.yellow ~= b.rec.yellow then return a.rec.yellow < b.rec.yellow end
			return a.name < b.name
		end
	end
	for _, cat in ipairs(order) do
		local g = groups[cat]
		table.sort(g, srt)
		list[#list + 1] = { header = true, cat = cat, name = ns.CategoryName(cat), count = #g }
		if not state.collapsed[cat] then
			for _, e in ipairs(g) do list[#list + 1] = e end
		end
	end
	list.total = total
	return list
end

-------------------------------------------------------------------------------
-- Filas
-------------------------------------------------------------------------------
local function rowColor(e)
	local r, g, b = ns.TextChanceColor(e.color, e.chance, ns.DEFAULTS.castbar.colorMode == "GRAD" and "grad" or nil)
	if not e.known then r, g, b = r * 0.6 + 0.15, g * 0.6 + 0.15, b * 0.6 + 0.15 end
	return r, g, b
end

local function createRow(parent, i)
	local row = CreateFrame("Button", nil, parent)
	row:SetHeight(ROW_H)
	row:SetPoint("TOPLEFT", 4, -4 - (i - 1) * ROW_H)
	row:SetPoint("TOPRIGHT", -14, -4 - (i - 1) * ROW_H)
	row.hl = row:CreateTexture(nil, "BACKGROUND")
	row.hl:SetAllPoints()
	row.hl:SetTexture(W.WHITE)
	row.hl:SetVertexColor(1, 0.82, 0, 0.12)
	row.hl:Hide()
	row.icon = row:CreateTexture(nil, "ARTWORK")
	row.icon:SetSize(16, 16)
	row.icon:SetPoint("LEFT", 2, 0)
	row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	row.track = trackCoin(row, row.icon, 10)
	-- tendencia del margen al final: la flecha de entrada/salida de zona de los mapas, verde arriba o roja abajo
	row.coin = row:CreateTexture(nil, "ARTWORK")
	row.coin:SetSize(12, 12)
	row.coin:SetPoint("RIGHT", -4, 0)
	row.profit = W.Text(row, 11)
	row.profit:SetPoint("RIGHT", row.coin, "LEFT", -4, 0)
	row.profit:SetJustifyH("RIGHT")
	row.pct = W.Text(row, 12)
	row.pct:SetPoint("RIGHT", row.profit, "LEFT", -8, 0)
	row.pct:SetJustifyH("RIGHT")
	row.name = W.Text(row, 12)
	row.name:SetPoint("LEFT", row.icon, "RIGHT", 5, 0)
	row.name:SetPoint("RIGHT", row.pct, "LEFT", -22, 0)
	-- «(N)» en blanco junto al nombre: cuántas puedes crear con lo de las bolsas (aprendidas)
	row.can = W.Text(row, 12, 1, 1, 1)
	row.can:Hide()
	row.mark = W.ForeverMark(row, 13)
	-- icono de origen (solo en Sin aprender): sustituye a la moneda y el margen
	row.src = CreateFrame("Button", nil, row)
	row.src:SetSize(18, 18)
	row.src:SetPoint("RIGHT", row, "RIGHT", -2, 0)
	row.src.tex = row.src:CreateTexture(nil, "ARTWORK")
	row.src.tex:SetAllPoints()
	row.src:SetScript("OnEnter", function(self)
		if not self.info then return end
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		if self.info.item and pcall(GameTooltip.SetItemByID, GameTooltip, self.info.item) and (GameTooltip:NumLines() or 0) > 0 then
			GameTooltip:AddLine(" ")
			GameTooltip:AddLine(self.info.tip or "", 0.8, 0.8, 0.8, true)
		else
			GameTooltip:SetText(self.info.tip or "", 1, 1, 1, 1, true)
		end
		if self.info.journal then GameTooltip:AddLine(L.JOURNAL_TIP_SHORT, 0.6, 0.6, 0.6)
		elseif self.info.npc or self.info.area or self.info.mapID then GameTooltip:AddLine(L.MAP_TIP_SHORT, 0.6, 0.6, 0.6) end
		GameTooltip:Show()
	end)
	row.src:SetScript("OnLeave", function() GameTooltip:Hide() end)
	row.src:SetScript("OnClick", function(self)
		local i = self.info
		if i and i.journal then ns.Journal.Open(i.journal)
		elseif i and (i.npc or i.area or i.mapID) then ns.ShowOnMap(i.npc, i.area, i.title, i.mapID, i.x, i.y)
		elseif self:GetParent().entry then
			state.selected = self:GetParent().entry.rec.spell
			Book.Refresh()
		end
	end)
	row.src:Hide()
	-- cabecera de sección
	row.head = W.Text(row, 12, 1, 0.82, 0)
	row.head:SetPoint("LEFT", 4, 0)
	row.headLine = row:CreateTexture(nil, "BACKGROUND")
	row.headLine:SetTexture(W.WHITE)
	row.headLine:SetHeight(1)
	row.headLine:SetPoint("BOTTOMLEFT", 2, 1)
	row.headLine:SetPoint("BOTTOMRIGHT", -2, 1)
	row:SetScript("OnClick", function(self)
		local e = self.entry
		if not e then return end
		if e.header then
			state.collapsed[e.cat] = not state.collapsed[e.cat]
		elseif dressUpClick() and e.rec.product then
			Book.TryOn(e.rec.product)
			return
		elseif chatLinkClick() and Book.InsertLink(Book.RecipeLink(e.rec)) then
			return
		else
			state.selected = e.rec.spell
		end
		Book.Refresh()
	end)
	row:SetScript("OnEnter", function(self)
		local e = self.entry
		if not e or e.header then return end
		Book.RecipeTooltip(self, e.rec, e)
	end)
	row:SetScript("OnLeave", function() GameTooltip:Hide() end)
	return row
end

local function fillRow(row, e)
	row.entry = e
	if not e then row:Hide() return end
	row:Show()
	local isHead = e.header and true or false
	for _, k in ipairs({ "icon", "profit", "coin", "pct", "name" }) do row[k]:SetShown(not isHead) end
	row.head:SetShown(isHead)
	row.headLine:SetShown(isHead)
	if isHead then
		row.mark:Hide() row.track:Hide() row.hl:Hide() row.src:Hide() row.can:Hide()
		row.head:SetText(e.name .. "  " .. ns.MC() .. "(" .. e.count .. ")|r")
		row.headLine:SetVertexColor(1, 0.82, 0, 0.25)
		return
	end
	local rec = e.rec
	row.icon:SetTexture(recipeIcon(rec))
	row.track:SetShown(ns.db.tracked[rec.spell] and true or false)
	row.name:SetText(e.name)
	local r, g, b = rowColor(e)
	row.name:SetTextColor(r, g, b)
	-- % del mismo color que el nombre
	if e.chance then row.pct:SetText(math.floor(e.chance * 100 + 0.5) .. "%") else row.pct:SetText("–") end
	row.pct:SetTextColor(r, g, b)
	-- moneda de oro + ~margen aproximado
	local unlearned = not e.known
	local info = unlearned and Book.SourceIcon(rec) or nil
	row.src.info = info
	row.src:SetShown(unlearned and info ~= nil)
	if info then
		if info.tex then
			row.src.tex:SetTexture(info.tex)
			row.src.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
		else
			row.src.tex:SetTexCoord(0, 1, 0, 1)
			if not pcall(row.src.tex.SetAtlas, row.src.tex, info.atlas, false) then row.src.tex:SetTexture(134400) end
		end
	end
	if unlearned then
		row.profit:SetText("")
		row.coin:Hide()
	else
		-- margen aproximado (venta en subasta, o al vendedor si se liga al recoger) y flecha
		-- ganancia: + amarillo y cifras en verde · pérdida: cifras en gris, sin signo (la flecha roja ya lo dice)
		if e.profit then
			-- ~ siempre: los precios de subasta cambian, la cifra es aproximada
			if e.profit >= 0 then
				row.profit:SetText("|cffffd100~+|r|cff40bf40" .. ns.Coins(e.profit, false, false, true) .. "|r")
			else
				row.profit:SetText("" .. ns.MC() .. "~" .. ns.Coins(-e.profit, false, false, true) .. "|r")
			end
		else
			row.profit:SetText("" .. ns.MC() .. "~?|r")
		end
		if not e.profit or e.profit == 0 then
			row.coin:Hide()
		else
			Book.SetTrendArrow(row.coin, e.profit > 0)
			row.coin:Show()
		end
	end
	-- cuántas puedes crear: el nombre se acorta para dejarle sitio
	local can = (e.known and filterValue() == "LEARNED") and Book.CanMake(rec) or 0
	local cw = 0
	if can > 0 then
		row.can:SetText("(" .. can .. ")")
		cw = (row.can:GetStringWidth() or 20) + 4
	end
	row.name:ClearAllPoints()
	row.name:SetPoint("LEFT", row.icon, "RIGHT", 5, 0)
	row.name:SetPoint("RIGHT", row.pct, "LEFT", -22 - cw, 0)
	local w = math.min(row.name:GetStringWidth() or 0, (row.name:GetWidth() or 200))
	row.can:SetShown(can > 0)
	if can > 0 then
		row.can:ClearAllPoints()
		row.can:SetPoint("LEFT", row.name, "LEFT", w + 4, 0)
	end
	local showMark = rec.forever and ns.P.general.showForeverMark
	row.mark:SetShown(showMark)
	if showMark then
		row.mark:ClearAllPoints()
		row.mark:SetPoint("LEFT", row.name, "LEFT", w + 4 + cw, 0)
	end
	row.hl:SetShown(state.selected == rec.spell)
end

-------------------------------------------------------------------------------
-- Dónde se aprende (WhatsTraining + AtlasLoot + capturas propias)
-------------------------------------------------------------------------------
local function factionName(id)
	local data = ns.SafeCall(C_Reputation and C_Reputation.GetFactionDataByID, id)
	if data and data.name then return data.name end
	local n = ns.SafeCall(GetFactionInfoByID, id)
	return n or ("#" .. id)
end

local function questTitle(id)
	local t = ns.SafeCall(C_QuestLog and C_QuestLog.GetTitleForQuestID, id)
	if t and t ~= "" then return t end
	if C_QuestLog and C_QuestLog.RequestLoadQuestByID then ns.SafeCall(C_QuestLog.RequestLoadQuestByID, id) end
	return L.QUEST .. " #" .. id
end

-- Devuelve { common = {líneas}, A = {líneas Alianza}, H = {líneas Horda} }
function Book.Sources(rec)
	local out = { common = {}, A = {}, H = {} }
	local s = rec.sources
	local function line(text, npc, area, title, map, x, y, journal)
		return { text = text, npc = npc, area = area, title = title, mapID = map, x = x, y = y, journal = journal,
			map = (npc or area or map or journal) and true or false }
	end
	local function both(l) table.insert(out.A, l) table.insert(out.H, l) end
	local function common(l) table.insert(out.common, l) end
	local function byFaction(fac, l)
		if fac == "A" then table.insert(out.A, l)
		elseif fac == "H" then table.insert(out.H, l)
		else both(l) end
	end
	if rec.recipeItem or (s and s.i) then
		local id = rec.recipeItem or s.i
		local iname = W.ItemName(id) or (L.RECIPE_ITEM .. " #" .. id)
		common(line("|cffffd100" .. L.TAUGHT_BY .. "|r " .. iname .. ((s and s.b) and (" " .. ns.MC() .. "(" .. L.BOUND .. ")|r") or "")))
	end
	if rec.auto then common(line("|cffffd100" .. L.AUTO_LEARN .. "|r")) end
	local taught = ns.TaughtBy and ns.TaughtBy[rec.spell]
	if not s and not taught then
		if #out.common == 0 then common(line(L.SRC_UNKNOWN)) end
		return out
	end
	s = s or {}
	local kinds = s.s or ""
	if kinds:find("T") or taught then
		-- (1.22) venenos: con el instructor de pícaros
		local t = "|cffffd100" .. (s.rogue and L.TRAINER_ROGUE or L.TRAINER) .. "|r · " .. string.format(L.REQ_SKILL, rec.req)
		if rec.trainerCost then t = t .. " · " .. ns.Coins(rec.trainerCost) end
		if s.l then t = t .. " · " .. string.format(L.REQ_LEVEL, s.l) end
		both(line(t))
		-- qué instructores la enseñan (los que la enseñan de verdad en Forever, según Wowhead)
		for _, tr in ipairs(Book.TrainersFor(rec.skill, rec.spell)) do
			local zone = tr.zoneName or "?"
			local exact = (ns.db.npcPosByName[tr.name] and " |cff40bf40•|r") or ""
			byFaction(tr.fac, line("   " .. tr.name .. " — " .. zone .. exact, tr.npc, nil, tr.name, tr.map, tr.x, tr.y))
		end
	end
	if s.v then
		for _, v in ipairs(s.v) do
			local name = ns.NpcName(v[1]) or (L.NPC .. " #" .. v[1])
			local zone = ns.AreaName(v[2]) or "?"
			local exact = ns.db.npcPos[v[1]] and " |cff40bf40•|r" or ""
			byFaction(v[3], line("|cffffd100" .. L.SOLD_BY .. "|r " .. name .. " — " .. zone .. exact, v[1], v[2], name))
		end
	end
	if s.q then
		for _, q in ipairs(s.q) do
			local zone = ns.AreaName(q[2]) or "?"
			local lvl = (q[4] and q[4] > 0) and (" (" .. string.format(L.REQ_LEVEL, q[4]) .. ")") or ""
			byFaction(q[3], line("|cffffd100" .. L.FROM_QUEST .. "|r " .. questTitle(q[1]) .. " — " .. zone .. lvl, nil, q[2], zone))
		end
	end
	if s.p then
		local label = _G["FACTION_STANDING_LABEL" .. s.p[2]] or tostring(s.p[2])
		common(line("|cffffd100" .. L.REPUTATION .. "|r " .. factionName(s.p[1]) .. " — " .. label))
	end
	if s.m then common(line("|cffffd100" .. L.MERCHANT_FAVOR .. "|r " .. s.m .. " " .. ns.FavorIcon(12))) end
	if kinds:find("D") then
		local item = rec.recipeItem or s.i
		local st = ns.AtlasDrops.Ensure()
		local drops = item and ns.AtlasDrops.For(item)
		local jItem = (item and ns.Journal.Has(item)) and item or nil
		if drops then
			for _, d in ipairs(drops) do
				local t = "|cffffd100" .. L.SRC_DROP .. "|r " .. (d.instance or "?") .. (d.boss and (" — " .. d.boss) or "")
				if d.rate then t = t .. " " .. ns.MC() .. "(" .. d.rate .. "%)|r" end
				common(line(t, nil, nil, nil, nil, nil, nil, jItem))
			end
		elseif jItem then
			common(line("|cffffd100" .. L.SRC_DROP .. "|r " .. (ns.Journal.Text(item) or L.SRC_WORLD_DROP), nil, nil, nil, nil, nil, nil, jItem))
		elseif st == "ready" then
			common(line("|cffffd100" .. L.SRC_DROP .. "|r " .. L.SRC_WORLD_DROP))
		elseif st == "loading" then
			common(line("|cffffd100" .. L.SRC_DROP .. "|r " .. L.SRC_DROP_LOADING))
		else
			common(line("|cffffd100" .. L.SRC_DROP .. "|r " .. L.SRC_DROP_NOATLAS))
		end
	end
	if kinds:find("O") then common(line("|cffffd100" .. L.SRC_OBJECT .. "|r")) end
	if kinds:find("C") then common(line("|cffffd100" .. L.SRC_CRAFTED .. "|r")) end
	if #out.common == 0 and #out.A == 0 and #out.H == 0 then common(line(L.SRC_UNKNOWN)) end
	return out
end

-- Instructores de una profesión: { name, fac (A/H/""), map, x, y (0..1), zoneName }
-- Con receta: solo los que la enseñan (Data/TrainerTeach.lua, de Wowhead WoW Forever).
function Book.TrainersFromIds(ids)
	local out = {}
	for _, id in ipairs(ids or {}) do
		local t = ns.TrainerNPC and ns.TrainerNPC[id]
		if t then
			local name, area, fac, x, y = t[1], t[2], t[3], t[4], t[5]
			local map = ns.AreaMap and ns.AreaMap[area]
			out[#out + 1] = { name = (ns.NpcName and ns.NpcName(id)) or name, npc = id, fac = fac, map = map, area = area,
				x = (map and x) and x / 100 or nil, y = (map and y) and y / 100 or nil, zoneName = ns.AreaName(area) or "?" }
		end
	end
	table.sort(out, function(a, b) if a.fac ~= b.fac then return (a.fac or "") < (b.fac or "") end return a.name < b.name end)
	return out
end

-- Instructores que enseñan un rango (2 Oficial, 3 Experto, 4 Artesano) de una profesión; nil si no hay datos
function Book.RankTrainers(skill, rank)
	local r = ns.RankTrainers and ns.RankTrainers[skill]
	if not r then return nil end
	return Book.TrainersFromIds(r[rank])
end

function Book.TrainersFor(skill, spell)
	local out, seen = {}, {}
	local taught = spell and ns.TaughtBy and ns.TaughtBy[spell]
	if taught then
		for _, id in ipairs(taught) do
			local t = ns.TrainerNPC and ns.TrainerNPC[id]
			if t then
				local name, area, fac, x, y = t[1], t[2], t[3], t[4], t[5]
				local map = ns.AreaMap and ns.AreaMap[area]
				out[#out + 1] = { name = ns.NpcName and ns.NpcName(id) or name, npc = id, fac = fac, map = map,
					x = (map and x) and x / 100 or nil, y = (map and y) and y / 100 or nil,
					zoneName = ns.AreaName(area) or t[6] or "?" }
			end
		end
		table.sort(out, function(a, b) if a.fac ~= b.fac then return (a.fac or "") < (b.fac or "") end return a.name < b.name end)
		return out
	end
	-- con los datos de Wowhead cargados, una receta sin instructores no lista los de toda la profesión
	if spell and ns.TaughtBy and next(ns.TaughtBy) then return out end
	for _, t in ipairs((ns.Trainers and ns.Trainers[skill]) or {}) do
		local name, place, zone, fac, map, x, y = t[1], t[2], t[3], t[4], t[5], t[6], t[7]
		local info = map and map > 0 and ns.SafeCall(C_Map and C_Map.GetMapInfo, map)
		out[#out + 1] = { name = name, fac = fac, map = (map and map > 0) and map or nil,
			x = x and x / 100 or nil, y = y and y / 100 or nil, zoneName = (info and info.name) or zone }
		seen[name] = true
	end
	for name, v in pairs(ns.db.trainersSeen[skill] or {}) do
		if not seen[name] then
			local fac = v.fac == "Alliance" and "A" or v.fac == "Horde" and "H" or ""
			out[#out + 1] = { name = name, fac = fac, zoneName = v.zone }
		end
	end
	return out
end

-- Icono de dónde se consigue una receta sin aprender (para la lista):
-- cabeza según la facción del vendedor, instructor, mazmorra (AtlasLoot), misión, reputación o subasta (botín del mundo)
local HEAD = { A = "raceicon-human-male", H = "raceicon-orc-male", [""] = "raceicon-goblin-male" }
function Book.SourceIcon(rec)
	local s = rec.sources
	local kinds = s and s.s or ""
	local mine = UnitFactionGroup and UnitFactionGroup("player")
	mine = mine == "Alliance" and "A" or mine == "Horde" and "H" or nil
	if s and s.v and #s.v > 0 then
		local pick
		for _, v in ipairs(s.v) do if v[3] == "" or v[3] == mine then pick = v break end end
		pick = pick or s.v[1]
		local name = ns.NpcName(pick[1]) or (L.NPC .. " #" .. pick[1])
		return { atlas = HEAD[pick[3] or ""], tip = L.SOLD_BY .. " " .. name .. " — " .. (ns.AreaName(pick[2]) or "?"),
			npc = pick[1], area = pick[2], title = name }
	end
	if kinds:find("T") then
		local best
		for _, t in ipairs(Book.TrainersFor(rec.skill)) do
			if (t.fac == "" or t.fac == mine) and (t.x or ns.db.npcPosByName[t.name]) then best = t break end
		end
		return { atlas = "profession", tip = L.TRAINER .. (best and (": " .. best.name .. " — " .. (best.zoneName or "?")) or ""),
			title = best and best.name, mapID = best and best.map, x = best and best.x, y = best and best.y }
	end
	if kinds:find("D") then
		local item = rec.recipeItem or (s and s.i)
		local st = ns.AtlasDrops.Ensure()
		local drops = item and ns.AtlasDrops.For(item)
		local jItem = (item and ns.Journal.Has(item)) and item or nil
		if drops then
			local d = drops[1]
			return { atlas = "dungeon", tip = L.SRC_DROP .. " " .. (d.instance or "?") .. (d.boss and (" — " .. d.boss) or ""), journal = jItem }
		end
		if jItem then
			return { atlas = "dungeon", tip = L.SRC_DROP .. " " .. (ns.Journal.Text(item) or "?"), journal = jItem }
		end
		if item then
			return { tex = W.ItemIcon(item) ~= 134400 and W.ItemIcon(item) or 134939, tip = L.TAUGHT_BY .. " " .. (W.ItemName(item) or L.RECIPE_ITEM) .. "\n" .. L.SRC_DROP .. " " .. (st == "ready" and L.SRC_WORLD_DROP or L.SRC_DROP_NOATLAS), item = item }
		end
		return { atlas = "auctioneer", tip = L.SRC_DROP .. " " .. (st == "ready" and L.SRC_WORLD_DROP or L.SRC_DROP_NOATLAS) }
	end
	if kinds:find("Q") and s.q and s.q[1] then
		return { atlas = "questnormal", tip = L.FROM_QUEST, area = s.q[1][2], title = ns.AreaName(s.q[1][2]) }
	end
	if s and s.p then return { atlas = "ParagonReputation_Bag", tip = L.REPUTATION } end
	if rec.recipeItem then
		local ic = W.ItemIcon(rec.recipeItem)
		return { tex = ic ~= 134400 and ic or 134939, tip = L.TAUGHT_BY .. " " .. (W.ItemName(rec.recipeItem) or L.RECIPE_ITEM), item = rec.recipeItem }
	end
	return nil
end

-- Compatibilidad con pruebas antiguas: todas las líneas en una lista
function Book.SourceLines(rec)
	local s = Book.Sources(rec)
	local all = {}
	for _, k in ipairs({ "common", "A", "H" }) do
		for _, l in ipairs(s[k]) do
			if k ~= "common" then l = { text = (k == "A" and L.FACTION_A or L.FACTION_H) .. ": " .. l.text, npc = l.npc, area = l.area, map = l.map } end
			all[#all + 1] = l
		end
	end
	return all
end

-------------------------------------------------------------------------------
-- Detalle (con desplazamiento)
-------------------------------------------------------------------------------
local function buildDetail(parent)
	local d = CreateFrame("Frame", nil, parent, "BackdropTemplate")
	d.sf = CreateFrame("ScrollFrame", nil, d)
	d.sf:SetPoint("TOPLEFT", 1, -1)
	d.sf:SetPoint("BOTTOMRIGHT", -1, 1)
	d.c = CreateFrame("Frame", nil, d.sf)
	d.c:SetSize(400, 10)
	d.sf:SetScrollChild(d.c)
	d.sf:EnableMouseWheel(true)
	d.sf:SetScript("OnMouseWheel", function(self, delta)
		local max = math.max(0, d.c:GetHeight() - self:GetHeight())
		self:SetVerticalScroll(math.max(0, math.min(max, self:GetVerticalScroll() - delta * 30)))
	end)
	d.sbar = W.ScrollFor(d.sf, d.c, d)
	local c = d.c
	d.icon = c:CreateTexture(nil, "ARTWORK")
	d.icon:SetSize(36, 36)
	d.icon:SetPoint("TOPLEFT", 12, -12)
	d.trackCoin = trackCoin(c, d.icon, 15)
	-- tooltip del objeto fabricado (o del hechizo si no crea objeto) al pasar por el icono
	d.iconHit = CreateFrame("Button", nil, c)
	d.iconHit:SetSize(36, 36)
	d.iconHit:SetPoint("TOPLEFT", c, "TOPLEFT", 12, -12)
	d.iconHit:SetFrameLevel((c:GetFrameLevel() or 1) + 20)
	d.iconHit:EnableMouse(true)
	d.iconHit:RegisterForClicks("AnyUp")
	d.iconHit:SetScript("OnEnter", function(self)
		local rec = d.rec
		if not rec then return end
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		if rec.product then
			pcall(GameTooltip.SetItemByID, GameTooltip, rec.product)
		else
			pcall(GameTooltip.SetSpellByID, GameTooltip, rec.spell)
		end
		GameTooltip:Show()
	end)
	d.iconHit:SetScript("OnLeave", function() GameTooltip:Hide() end)
	d.iconHit:SetScript("OnMouseUp", function()
		local rec = d.rec
		if rec and rec.product and dressUpClick() then
			Book.TryOn(rec.product)
		elseif rec and chatLinkClick() then
			Book.InsertLink(rec.product and Book.ItemLink(rec.product) or Book.RecipeLink(rec))
		end
	end)
	d.name = W.Text(c, 15, 1, 0.82, 0)
	d.name:SetPoint("TOPLEFT", d.icon, "TOPRIGHT", 10, -1)
	d.name:SetPoint("RIGHT", c, "RIGHT", -110, 0)
	d.mark = W.ForeverMark(c, 16)
	d.sub = W.Text(c, 11, 0.6, 0.58, 0.52)
	d.sub:SetPoint("TOPLEFT", d.name, "BOTTOMLEFT", 0, -4)
	d.sub:SetPoint("RIGHT", c, "RIGHT", -110, 0)
	d.chance = W.Text(c, 20)
	d.chance:SetPoint("TOPRIGHT", -14, -12)
	d.chance:SetJustifyH("RIGHT")
	d.chanceLbl = W.Text(c, 10, 0.6, 0.58, 0.52)
	d.chanceLbl:SetPoint("TOPRIGHT", d.chance, "BOTTOMRIGHT", 0, -2)
	d.chanceLbl:SetJustifyH("RIGHT")
	d.chanceLbl:SetText(L.CHANCE_LABEL)
	d.bar = W.ThresholdBar(c)
	d.bar:SetPoint("TOPLEFT", 14, -64)
	d.bar:SetPoint("TOPRIGHT", -14, -64)

	d.reagHdr = W.Text(c, 12, 1, 0.82, 0)
	d.reagHdr:SetText(L.REAGENTS)
	d.reagCols = W.Text(c, 10, 0.6, 0.58, 0.52)
	d.reagCols:SetJustifyH("RIGHT")
	d.reagCols:SetText(L.REAGENT_COLS)
	d.lines = {}
	for i = 1, 8 do
		local ln = CreateFrame("Frame", nil, c)
		ln:SetHeight(18)
		ln.icon = ln:CreateTexture(nil, "ARTWORK")
		ln.icon:SetSize(16, 16)
		ln.icon:SetPoint("LEFT")
		-- icono del banco a la izquierda del objeto: lo tienes en el banco o lo tiene un alter (tooltip: cuánto y quién)
		ln.bankIcon = ln:CreateTexture(nil, "ARTWORK")
		ln.bankIcon:SetSize(12, 12)
		ln.bankIcon:SetPoint("RIGHT", ln.icon, "LEFT", -1, 0)
		if not ln.bankIcon:SetTexture("Interface\\Minimap\\Tracking\\Banker") then ln.bankIcon:SetTexture("Interface\\Icons\\INV_Misc_Bag_10") end
		ln.bankIcon:Hide()
		ln.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
		ln.src = W.Text(ln, 11, 0.6, 0.58, 0.52)
		ln.src:SetPoint("RIGHT")
		ln.src:SetWidth(64)
		ln.src:SetJustifyH("RIGHT")
		ln.price = W.Text(ln, 11)
		ln.price:SetPoint("RIGHT", ln.src, "LEFT", -6, 0)
		ln.price:SetWidth(96)
		ln.price:SetJustifyH("RIGHT")
		ln.bag = W.Text(ln, 11)
		ln.bag:SetPoint("RIGHT", ln.price, "LEFT", -6, 0)
		ln.bag:SetWidth(38)
		ln.bag:SetJustifyH("RIGHT")
		ln.name = W.Text(ln, 12)
		ln.name:SetPoint("LEFT", ln.icon, "RIGHT", 6, 0)
		ln.name:SetPoint("RIGHT", ln.bag, "LEFT", -6, 0)
		ln:EnableMouse(true)
		ln:SetScript("OnEnter", function(self)
			if self.itemID then
				GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
				pcall(GameTooltip.SetItemByID, GameTooltip, self.itemID)
				if ns.Bank then ns.Bank.AddTooltipLines(self.itemID) end
				ns.Shopping.AddVendorTip(self.itemID)
				if self.vendPrice and not self.craft then
					GameTooltip:AddLine(" ")
					GameTooltip:AddDoubleLine(L.SRC_VENDOR, ns.Coins(self.vendPrice), 0.6, 0.6, 0.6, 1, 1, 1)
					GameTooltip:AddDoubleLine(L.SRC_AH, self.ahPrice and ns.Coins(self.ahPrice) or "?", 0.6, 0.6, 0.6, 1, 1, 1)
				end
				if self.craft then
					GameTooltip:AddLine(" ")
					GameTooltip:AddDoubleLine(L.SRC_AH, self.ahPrice and ns.Coins(self.ahPrice) or "?", 0.6, 0.6, 0.6, 1, 1, 1)
					GameTooltip:AddDoubleLine(L.CRAFT_IT_YOURSELF, ns.Coins(self.craft), 0.6, 0.6, 0.6, 1, 1, 1)
					GameTooltip:AddLine(L.CRAFT_TOGGLE_TIP, 0.25, 0.75, 0.25, true)
				end
				local sp = Book.KnownRecipeFor(self.itemID)
				if sp then GameTooltip:AddLine(string.format(L.OPEN_ITS_RECIPE, W.SpellName(sp)), 0.4, 0.8, 1, true) end
				GameTooltip:Show()
			end
		end)
		ln:SetScript("OnLeave", function() GameTooltip:Hide() end)
		ln:SetScript("OnMouseUp", function(self, button)
			if self.itemID and chatLinkClick() then Book.InsertLink(Book.ItemLink(self.itemID))
			elseif self.itemID and self.craft and button == "RightButton" then
				ns.Prices.SetCraftPref(self.itemID, self.src:GetText() ~= L.SRC_CRAFT)
			elseif self.itemID and button == "LeftButton" then
				-- ingrediente que sabes fabricar: abre su receta en Aprendidas
				local spell = Book.KnownRecipeFor(self.itemID)
				if spell then Book.Select(spell) end
			end
		end)
		ln:Hide()
		d.lines[i] = ln
		-- (local fix) a reagent you know how to craft: the click also opens its profession in the game
		ln.openOver = Book.OpenOver(ln, function()
			if IsModifierKeyDown and IsModifierKeyDown() then return nil end   -- Shift + click: chat link
			return ln.recipeFor
		end)
	end
	d.age = W.Text(c, 10, 0.6, 0.58, 0.52)

	d.track = W.Button(c, L.TRACK, 230, 24, function()
		local rec = d.rec
		if not rec then return end
		if ns.Prices.IsAHOpen() then
			ns.Prices.Track(rec.spell, true)
			ns.Prices.ScanRecipe(rec)
		else
			local on = ns.Prices.Track(rec.spell)
			ns.Print(on and L.MSG_TRACKED or L.MSG_UNTRACKED)
		end
		Book.Refresh()
	end)
	-- selector de cantidad para Crear: [−] [n] [+]
	d.qtyBox = W.Edit(c, 44, 24)
	d.qtyBox:SetNumeric(true)
	d.qtyBox:SetJustifyH("CENTER")
	d.qtyBox:SetText("1")
	local function qtyGet() return math.max(1, tonumber(d.qtyBox:GetText()) or 1) end
	d.qtyBox:SetScript("OnEnterPressed", function(self) self:SetText(tostring(qtyGet())) self:ClearFocus() end)
	d.qtyMinus = W.Button(c, "-", 24, 24, function() d.qtyBox:SetText(tostring(math.max(1, qtyGet() - 1))) end)
	d.qtyPlus = W.Button(c, "+", 24, 24, function() d.qtyBox:SetText(tostring(qtyGet() + 1)) end)
	d.qtyBox.tip = L.CRAFT_QTY_TIP
	d.craft = W.Button(c, L.CRAFT, 80, 24, function() Book.Craft(d.rec, qtyGet()) end)
	d.qtyGet = qtyGet
	Book.detailRef = d
	d.craftAll = W.Button(c, L.CRAFT_ALL, 100, 24, function() Book.Craft(d.rec, d.canMake or 1) end)
	-- encantamiento: objeto a encantar (como el juego) y aceptar el reemplazo
	d.enchSlot = W.Button(c, "", 260, 26, function(self) if d.rec then ns.Enchant.OpenMenu(self, d.rec, function() Book.Refresh() end) end end)
	d.enchSlot.text:ClearAllPoints()
	d.enchSlot.text:SetPoint("LEFT", 32, 0)
	d.enchSlot.text:SetPoint("RIGHT", -8, 0)
	d.enchSlot.text:SetJustifyH("LEFT")
	d.enchSlot.icon = d.enchSlot:CreateTexture(nil, "ARTWORK")
	d.enchSlot.icon:SetSize(20, 20)
	d.enchSlot.icon:SetPoint("LEFT", 6, 0)
	d.enchSlot.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	d.enchSlot.tip = L.ENCH_SLOT_TIP
	d.enchLab = W.Text(c, 11, 0.73, 0.65, 0.49)
	d.enchLab:SetText(L.ENCH_TARGET)
	d.enchHint = W.Text(c, 11, 0.6, 0.58, 0.52)
	d.enchHint:SetWordWrap(true)
	-- con objeto elegido, Encantar lleva encima un botón seguro (lanzar + «/use ranura», como una macro)
	d.secCraft = ns.Enchant.SecureOver(d.craft, function() return d.rec end)
	-- (1.9.10) con la profesión cerrada, Crear / Crear todo la abren (botón seguro: «/cast Profesión»)
	local function openMacro()
		local rec = d.rec
		if not rec or not d.known or not ns.OpenMacro then return nil end
		if ns.OpenProfession() == rec.skill and Book.ProfessionWindowOpen() then return nil end
		return ns.OpenMacro(rec.skill)
	end
	-- (local fix) while the game opens it, MasterCrafter stays on this profession and this recipe
	local function expectCraft() if d.rec then Book.Expect(d.rec.skill, d.rec.spell) end end
	d.openCraft = ns.Enchant.MacroOver(d.craft, openMacro, expectCraft)
	d.openCraftAll = ns.Enchant.MacroOver(d.craftAll, openMacro, expectCraft)
	d.shop = W.Button(c, L.SHOP_ADD, 300, 24, function() if d.rec then ns.Shopping.AskQuantity(d.rec) end end)
	d.shop.tip = L.SHOP_ADD_TIP
	-- «Tienes X en tu lista de la compra. Retirar: [n] [Retirar]»
	d.remLab = W.Text(c, 12, 0.85, 0.85, 0.85)
	d.remBox = W.Edit(c, 44, 22)
	d.remBox:SetNumeric(true)
	d.remBox:SetJustifyH("CENTER")
	d.remBox:SetText("1")
	d.remBtn = W.Button(c, L.SHOP_REMOVE, 80, 22, function()
		if not d.rec then return end
		local n = ns.Shopping.Remove(d.rec.spell, tonumber(d.remBox:GetText()) or 0)
		if n > 0 then ns.Print(string.format(L.MSG_SHOP_REMOVED, n, W.SpellName(d.rec.spell))) end
		d.remBox:ClearFocus()
	end)
	d.remBtn.tip = L.SHOP_REMOVE_TIP
	d.remBox:SetScript("OnEnterPressed", function() d.remBtn:Click() end)

	-- factura: materiales (subasta, vendedor), comisión; raya; venta y margen de ganancia
	d.money = {}
	local labels = { L.INV_MAT_AH, L.INV_MAT_VENDOR, L.INV_AH_CUT, L.INV_SALE_AH, L.INV_MARGIN }
	for i = 1, 5 do
		local big = i == 5
		local lab = W.Text(c, big and 12 or 11, big and 1 or 0.6, big and 0.82 or 0.58, big and 0 or 0.52)
		local val = W.Text(c, big and 13 or 12)
		val:SetJustifyH("RIGHT")
		lab:SetText(labels[i])
		d.money[i] = { lab = lab, val = val }
	end
	d.money[6] = { lab = W.Text(c, 11, 0.6, 0.58, 0.52), val = W.Text(c, 12) }
	d.money[6].val:SetJustifyH("RIGHT")
	d.money[6].lab:SetText(L.INV_MAT_CRAFT)
	-- cartel ornamentado de encantamiento (precio recomendado con margen)
	d.ench = CreateFrame("Frame", nil, c, "BackdropTemplate")
	d.ench:SetHeight(58)
	d.ench.icon = d.ench:CreateTexture(nil, "ARTWORK")
	d.ench.icon:SetSize(34, 34)
	d.ench.icon:SetPoint("LEFT", 12, 0)
	d.ench.icon:SetTexture("Interface\\ICONS\\Trade_Engraving")
	d.ench.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	d.ench.text = W.Text(d.ench, 12, 1, 0.82, 0)
	d.ench.text:SetPoint("LEFT", d.ench.icon, "RIGHT", 10, 0)
	d.ench.text:SetPoint("RIGHT", d.ench, "RIGHT", -14, 0)
	d.ench.text:SetWordWrap(true)
	d.ench.orn = {}
	for i, pt in ipairs({ "TOPLEFT", "TOPRIGHT", "BOTTOMLEFT", "BOTTOMRIGHT" }) do
		local t = d.ench:CreateTexture(nil, "OVERLAY")
		t:SetSize(10, 10)
		t:SetPoint("CENTER", d.ench, pt, 0, 0)
		t:SetTexture(W.WHITE)
		t:SetVertexColor(1, 0.82, 0, 1)
		t:SetRotation(math.pi / 4)
		d.ench.orn[i] = t
	end
	d.ench:Hide()
	-- (1.15.1) cartel del cooldown largo (Tela lunar, transmutar): cuándo se desbloquea
	d.cdb = CreateFrame("Frame", nil, c, "BackdropTemplate")
	d.cdb:SetHeight(50)
	d.cdb.icon = d.cdb:CreateTexture(nil, "ARTWORK")
	d.cdb.icon:SetSize(30, 30)
	d.cdb.icon:SetPoint("LEFT", 12, 0)
	d.cdb.icon:SetTexture("Interface\\ICONS\\INV_Misc_PocketWatch_01")
	d.cdb.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	d.cdb.text = W.Text(d.cdb, 12, 1, 0.82, 0)
	d.cdb.text:SetPoint("LEFT", d.cdb.icon, "RIGHT", 10, 0)
	d.cdb.text:SetPoint("RIGHT", d.cdb, "RIGHT", -14, 0)
	d.cdb.text:SetWordWrap(true)
	d.cdb:Hide()
	d.enchNote = W.Text(c, 11, 0.85, 0.85, 0.85)
	d.enchNote:SetWordWrap(true)
	d.enchNote:Hide()
	d.invLine = c:CreateTexture(nil, "ARTWORK")
	d.invLine:SetTexture(W.WHITE)
	d.invLine:SetVertexColor(1, 0.82, 0, 0.35)
	d.invLine:SetHeight(1)
	-- bloque «Materiales a comprar» (si la receta está en la lista de compra)
	d.buyLine = c:CreateTexture(nil, "ARTWORK")
	d.buyLine:SetTexture(W.WHITE)
	d.buyLine:SetVertexColor(1, 0.82, 0, 0.35)
	d.buyLine:SetHeight(1)
	d.buyTitle = W.Text(c, 12, 1, 0.82, 0)
	d.buyCols = {}
	for i, key in ipairs({ "BUY_COL_QTY", "BUY_COL_UNIT", "BUY_COL_TOTAL" }) do
		local t = W.Text(c, 10, 0.6, 0.58, 0.52)
		t:SetJustifyH("RIGHT")
		t:SetText(L[key])
		d.buyCols[i] = t
	end
	d.buyRows = {}
	d.buySumLine = c:CreateTexture(nil, "ARTWORK")
	d.buySumLine:SetTexture(W.WHITE)
	d.buySumLine:SetVertexColor(1, 1, 1, 0.15)
	d.buySumLine:SetHeight(1)
	d.buySumLab = W.Text(c, 12, 1, 0.82, 0)
	d.buySumLab:SetText(L.BUY_SUM)
	d.buySumVal = W.Text(c, 13)
	d.buySumVal:SetJustifyH("RIGHT")

	d.srcHdr = W.Text(c, 12, 1, 0.82, 0)
	d.srcHdr:SetText(L.WHERE_LEARN)
	d.srcPool = {}
	d.empty = W.Text(d, 12, 0.6, 0.58, 0.52)
	d.empty:SetPoint("CENTER")
	d.empty:SetText(L.SELECT_RECIPE)
	return d
end

local function srcLine(d, i)
	local ln = d.srcPool[i]
	if ln then return ln end
	ln = CreateFrame("Frame", nil, d.c)
	ln:SetHeight(19)
	ln.map = W.Button(ln, L.MAP, 46, 18, function(self)
		local p = self:GetParent()
		if p.journal then ns.Journal.Open(p.journal)
		else ns.ShowOnMap(p.npc, p.area, p.title, p.mapID, p.x, p.y) end
	end)
	ln.map:SetPoint("RIGHT")
	ln.map.tip = L.MAP_TIP
	ln.text = W.Text(ln, 11)
	ln.text:SetPoint("LEFT")
	ln.text:SetPoint("RIGHT", ln.map, "LEFT", -6, 0)
	d.srcPool[i] = ln
	return ln
end

local function place(widget, d, x, y, right)
	widget:ClearAllPoints()
	widget:SetPoint("TOPLEFT", d.c, "TOPLEFT", x, y)
	if right then widget:SetPoint("TOPRIGHT", d.c, "TOPRIGHT", -14, y) end
end

local function fillDetail(d)
	local spell = state.selected
	local rec = spell and ns.GetRecipe(spell)
	d.rec = rec
	d.c:SetWidth(math.max(200, (d:GetWidth() or 420) - 2))
	local show = rec ~= nil
	d.sf:SetShown(show)
	d.empty:SetShown(not show)
	for _, ln in ipairs(d.lines) do ln:Hide() end
	for _, ln in ipairs(d.srcPool) do ln:Hide() end
	d.mark:Hide()
	d.trackCoin:Hide()
	if not rec then return end

	local rank = ns.SkillOf(rec.skill)
	local color, chance = ns.Difficulty(rec, rank or 0)
	if not rank then color, chance = "unknown", nil end
	local known = ns.IsKnown(spell)
	local r, g, b = ns.TextChanceColor(color, chance, ns.DEFAULTS.castbar.colorMode == "GRAD" and "grad" or nil)
	d.icon:SetTexture(recipeIcon(rec))
	d.trackCoin:SetShown(ns.db.tracked[spell] and true or false)
	local nm = W.SpellName(spell)
	if rec.qty and rec.qty > 1 then nm = nm .. " ×" .. rec.qty end
	d.name:SetText(nm)
	if rec.forever and ns.P.general.showForeverMark then
		d.mark:Show()
		d.mark:ClearAllPoints()
		d.mark:SetPoint("LEFT", d.name, "LEFT", math.min(d.name:GetStringWidth() or 0, d.name:GetWidth() or 300) + 5, 0)
	end
	local parts = { ns.ProfessionName(rec.skill), known and L.LEARNED or string.format(L.REQ_SKILL, rec.req) }
	if ns.CategoryName and rec.category then parts[#parts + 1] = ns.CategoryName(rec.category) end
	d.sub:SetText(table.concat(parts, " · "))
	d.chance:SetText(chance and (math.floor(chance * 100 + 0.5) .. "%") or "–")
	d.chance:SetTextColor(r, g, b)
	d.bar:Set(rec, rank)

	-- materiales
	local y = -96
	place(d.reagHdr, d, 14, y)
	d.reagCols:ClearAllPoints()
	d.reagCols:SetPoint("TOPRIGHT", d.c, "TOPRIGHT", -14, y - 2)
	y = y - 18
	local bd = ns.Prices.Breakdown(rec)
	local canMake, newest = math.huge, nil
	for i, line in ipairs(bd.lines) do
		local ln = d.lines[i]
		if not ln then break end
		place(ln, d, 14, y, true)
		ln:Show()
		ln.itemID = line.id
		ln.recipeFor = Book.KnownRecipeFor(line.id)   -- (local fix) for its secure button (Book.OpenOver)
		ln.icon:SetTexture(W.ItemIcon(line.id))
		ln.bankIcon:SetShown(ns.Bank and (ns.Bank.Stored(line.id) > 0 or #ns.Bank.Alts(line.id) > 0) or false)
		-- de vendedor: también el precio de la subasta, como referencia
		local ahRef = (line.src == "VENDOR" and line.ah) and ("  " .. ns.MC() .. "" .. L.SRC_AH .. " " .. ns.Coins(line.ah, false, false, true) .. "|r") or ""
		ln.name:SetText(line.count .. " × " .. ns.Shopping.CoinMark(line.id) .. (W.ItemName(line.id) or ("#" .. line.id)) .. ahRef)
		local have = W.Count(line.id)
		canMake = math.min(canMake, math.floor(have / line.count))
		ln.bag:SetText((have < line.count and "|cffff5a4a" or "") .. have .. "/" .. line.count .. (have < line.count and "|r" or ""))
		ln.price:SetText(line.best and ns.Coins(line.best) or "" .. ns.MC() .. "?|r")
		ln.src:SetText(line.src == "VENDOR" and L.SRC_VENDOR or line.src == "AH" and L.SRC_AH or line.src == "CRAFT" and L.SRC_CRAFT or "—")
		ln.craft, ln.ahPrice, ln.vendPrice = line.craft, line.ah, line.vendor
		local _, t = ns.Prices.Own(line.id)
		if t and (not newest or t > newest) then newest = t end
		y = y - 19
	end
	d.canMake = canMake ~= math.huge and canMake or 0
	y = y - 4
	place(d.age, d, 14, y)
	if newest then
		local h = math.floor((time() - newest) / 3600)
		d.age:SetText(h < 1 and L.SEEN_NOW or string.format(L.SEEN_AGO, h < 48 and (h .. " h") or (math.floor(h / 24) .. " d")))
	else
		d.age:SetText(L.NO_PRICES)
	end
	y = y - 18
	-- botones
	place(d.track, d, 14, y)
	local tracked = ns.db.tracked[spell]
	d.track:SetLabel(ns.Prices.IsAHOpen() and L.TRACK_SCAN or (tracked and L.UNTRACK or L.TRACK))
	d.track.tip = L.TRACK_TIP
	-- fila de fabricar, aparte: [−] [n] [+]  Crear  Crear todo (N)
	if d.qtyFor ~= spell then d.qtyBox:SetText("1") d.qtyFor = spell end
	local isEnch = ns.Prices.IsEnchant(rec)
	-- encantamiento: solo «Encantar» (uno cada vez, como el juego); sin cantidad ni «Crear todo»
	for _, w in ipairs({ d.qtyMinus, d.qtyBox, d.qtyPlus, d.craftAll }) do w:SetShown(known and not isEnch) end
	d.craft:SetShown(known)
	for _, w in ipairs({ d.enchSlot, d.enchLab, d.enchHint }) do w:SetShown(known and isEnch) end
	d.secCraft:Sync(spell, known and isEnch)
	d.known = known
	d.craft:SetLabel(isEnch and L.ENCH_DO or L.CRAFT)
	if known and isEnch then
		-- objeto a encantar: elegido de la lista, o ninguno y se elige con el cursor al encantar
		y = y - 30
		place(d.enchLab, d, 14, y - 6)
		d.enchSlot:ClearAllPoints()
		d.enchSlot:SetPoint("LEFT", d.enchLab, "RIGHT", 8, 0)
		local t = ns.Enchant.Chosen(spell)
		d.enchSlot.icon:SetTexture(t and t.icon or "Interface\\PaperDoll\\UI-Backpack-EmptySlot")
		d.enchSlot:SetLabel(t and (t.link or t.name) or ("" .. ns.MC() .. "" .. L.ENCH_PICK .. "|r"))
		d.enchSlot:Reskin()
		y = y - 24
		place(d.enchHint, d, 14, y)
		d.enchHint:SetPoint("RIGHT", d.c, "RIGHT", -14, 0)
		d.enchHint:SetText(t and string.format(L.ENCH_HINT_TARGET, t.name or "?") or L.ENCH_HINT_CURSOR)
		y = y - math.max(16, d.enchHint:GetStringHeight() or 16) + 6
	end
	if known and isEnch then
		y = y - 30
		place(d.craft, d, 14, y)
	elseif known then
		y = y - 30
		place(d.qtyMinus, d, 14, y)
		d.qtyBox:ClearAllPoints()
		d.qtyBox:SetPoint("LEFT", d.qtyMinus, "RIGHT", 3, 0)
		d.qtyPlus:ClearAllPoints()
		d.qtyPlus:SetPoint("LEFT", d.qtyBox, "RIGHT", 3, 0)
		d.craft:ClearAllPoints()
		d.craft:SetPoint("LEFT", d.qtyPlus, "RIGHT", 8, 0)
		d.craftAll:ClearAllPoints()
		d.craftAll:SetPoint("LEFT", d.craft, "RIGHT", 6, 0)
		d.craftAll:SetLabel(L.CRAFT_ALL .. (d.canMake > 0 and (" (" .. d.canMake .. ")") or ""))
		d.qtyBox:Reskin()
	end
	-- (local fix) the open-profession buttons go over Create once it is in its place for this recipe
	-- (before, the first recipe shown had none: Create had no place yet, and they stayed hidden)
	if d.openCraft then d.openCraft:Sync() d.openCraftAll:Sync() end
	y = y - 34
	-- factura
	local function money(i, value, signed)
		local m = d.money[i]
		m.lab:Show() m.val:Show()
		place(m.lab, d, 14, y)
		m.val:ClearAllPoints()
		m.val:SetPoint("TOPRIGHT", d.c, "TOPRIGHT", -14, y)
		if value == nil then m.val:SetText("" .. ns.MC() .. "?|r")
		elseif signed then
			if value >= 0 then m.val:SetText("|cff40bf40" .. string.format(L.INV_WIN, "|r" .. ns.Coins(value)))
			else m.val:SetText("|cffff5a4a" .. string.format(L.INV_LOSE, "|r" .. ns.Coins(-value))) end
		else m.val:SetText(ns.Coins(value)) end
		y = y - (i == 5 and 20 or 18)
	end
	d.money[6].lab:Hide() d.money[6].val:Hide()
	d.ench:SetShown(bd.enchant and true or false)
	d.enchNote:Hide()
	-- (1.21.2) herramientas y lugares que pide la receta (Yesquero y pedernal, yunque, fuego…)
	d.reqTxt = d.reqTxt or W.Text(d.c, 12)
	d.reqTxt:SetWordWrap(true)
	local reqs = Book.Requirements(rec)
	if #reqs > 0 then
		local parts = {}
		for _, q in ipairs(reqs) do parts[#parts + 1] = (q.met and "|cff40bf40" or "|cffff5a4a") .. q.name .. "|r" end
		d.reqTxt:SetText(L.REQUIRES_TOOLS .. " " .. table.concat(parts, ", "))
		d.reqTxt:ClearAllPoints()
		d.reqTxt:SetPoint("TOPLEFT", d.c, "TOPLEFT", 14, y)
		d.reqTxt:SetPoint("RIGHT", d.c, "RIGHT", -14, 0)
		d.reqTxt:Show()
		y = y - 22
	else
		d.reqTxt:Hide()
	end
	local cdText, cdState = ns.Cooldowns and ns.Cooldowns.BannerText(rec.spell)
	d.cdb:SetShown(cdText ~= nil)
	if cdText then
		W.Backdrop(d.cdb, "inset")
		if cdState == "ready" then
			d.cdb:SetBackdropColor(0.06, 0.16, 0.08, 1) d.cdb:SetBackdropBorderColor(0.3, 0.82, 0.48, 1)
			d.cdb.text:SetTextColor(0.3, 0.9, 0.5)
		else
			d.cdb:SetBackdropColor(0.13, 0.10, 0.05, 1) d.cdb:SetBackdropBorderColor(1, 0.82, 0, 1)
			d.cdb.text:SetTextColor(1, 0.82, 0)
		end
		d.cdb.text:SetText(cdText)
		d.cdb:ClearAllPoints()
		d.cdb:SetPoint("TOPLEFT", d.c, "TOPLEFT", 14, y)
		d.cdb:SetPoint("TOPRIGHT", d.c, "TOPRIGHT", -14, y)
		y = y - 58
	end
	if bd.enchant then
		W.Backdrop(d.ench, "inset")
		d.ench:SetBackdropColor(0.13, 0.10, 0.05, 1)
		d.ench:SetBackdropBorderColor(1, 0.82, 0, 1)
		d.ench.text:SetText(string.format(L.ENCH_BANNER, math.floor(ns.Prices.EnchantMargin() * 100 + 0.5)))
		d.ench:ClearAllPoints()
		d.ench:SetPoint("TOPLEFT", d.c, "TOPLEFT", 14, y)
		d.ench:SetPoint("TOPRIGHT", d.c, "TOPRIGHT", -14, y)
		y = y - 66
	end
	money(1, bd.missingBest and nil or bd.matAH)
	money(2, bd.missingBest and nil or bd.matVendor)
	if bd.matCraft and bd.matCraft > 0 then money(6, bd.missingBest and nil or bd.matCraft) end
	d.money[3].lab:SetText(string.format(L.INV_AH_CUT, ns.P.prices.ahCut and 5 or 0))
	d.money[3].lab:SetShown(not bd.enchant)
	d.money[3].val:SetShown(not bd.enchant)
	if not bd.enchant then money(3, bd.saleCut or (bd.saleSource == nil and nil or 0)) end
	y = y - 4
	d.invLine:ClearAllPoints()
	d.invLine:SetPoint("TOPLEFT", d.c, "TOPLEFT", 14, y)
	d.invLine:SetPoint("TOPRIGHT", d.c, "TOPRIGHT", -14, y)
	d.invLine:Show()
	y = y - 8
	d.money[4].lab:SetText(bd.saleSource == "ENCHANT" and L.INV_SALE_ENCH or bd.saleSource == "VENDOR" and L.INV_SALE_VENDOR or L.INV_SALE_AH)
	money(4, bd.saleGross)
	money(5, bd.profit, true)
	if bd.enchant then
		local pct = math.floor(ns.Prices.EnchantMargin() * 100 + 0.5)
		d.enchNote:SetText("|cffffd100" .. L.ENCH_RECOMMEND .. "|r " .. string.format(L.ENCH_RECOMMEND2, pct))
		d.enchNote:ClearAllPoints()
		d.enchNote:SetPoint("TOPLEFT", d.c, "TOPLEFT", 14, y - 2)
		d.enchNote:SetPoint("RIGHT", d.c, "RIGHT", -14, 0)
		d.enchNote:Show()
		y = y - 34
	end

	-- lista de compra: más abajo, separada de los botones de fabricar
	y = y - 12
	place(d.shop, d, 14, y)
	local inList = ns.Shopping.Quantity(spell)
	d.shop:SetLabel(inList and string.format(L.SHOP_IN_LIST, inList) or L.SHOP_ADD)
	d.shop:Reskin()
	y = y - 26
	local hasList = (inList or 0) > 0
	for _, w in ipairs({ d.remLab, d.remBox, d.remBtn }) do w:SetShown(hasList) end
	if hasList then
		d.remLab:ClearAllPoints()
		d.remLab:SetPoint("TOPLEFT", d.c, "TOPLEFT", 14, y - 4)
		d.remLab:SetText(string.format(L.SHOP_HAVE_LIST, inList))
		d.remBox:ClearAllPoints()
		d.remBox:SetPoint("LEFT", d.remLab, "RIGHT", 8, 0)
		local cur = tonumber(d.remBox:GetText()) or 1
		if d.remFor ~= spell or cur > inList then d.remBox:SetText(tostring(inList)) d.remFor = spell end
		d.remBtn:ClearAllPoints()
		d.remBtn:SetPoint("LEFT", d.remBox, "RIGHT", 6, 0)
		d.remBox:Reskin() d.remBtn:Reskin()
		y = y - 28
	end

	-- materiales a comprar: solo si la receta está en la lista de compra
	local qty = ns.Shopping.Quantity(spell)
	for _, r in ipairs(d.buyRows) do r:Hide() end
	local showBuy = qty and qty > 0
	for _, w in ipairs({ d.buyLine, d.buyTitle, d.buySumLine, d.buySumLab, d.buySumVal }) do w:SetShown(showBuy) end
	for _, t in ipairs(d.buyCols) do t:SetShown(showBuy) end
	if showBuy then
		y = y - 14
		d.buyLine:ClearAllPoints()
		d.buyLine:SetPoint("TOPLEFT", d.c, "TOPLEFT", 14, y)
		d.buyLine:SetPoint("TOPRIGHT", d.c, "TOPRIGHT", -14, y)
		y = y - 10
		place(d.buyTitle, d, 14, y)
		d.buyTitle:SetText(string.format(L.BUY_TITLE, qty))
		y = y - 18
		-- cabecera de columnas (derecha a izquierda: total, precio/u, cantidad)
		local colX = { -14 - 90 - 8 - 80 - 8, -14 - 90 - 8, -14 }
		local colW = { 40, 80, 90 }
		for i, t in ipairs(d.buyCols) do
			t:ClearAllPoints()
			t:SetPoint("TOPRIGHT", d.c, "TOPRIGHT", colX[i], y)
			t:SetWidth(colW[i])
		end
		y = y - 14
		local function buyRow(n)
			local r = d.buyRows[n]
			if r then return r end
			r = CreateFrame("Frame", nil, d.c)
			r:SetHeight(18)
			r.icon = r:CreateTexture(nil, "ARTWORK")
			r.icon:SetSize(14, 14)
			r.icon:SetPoint("LEFT")
			r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
			r.total = W.Text(r, 11)
			r.total:SetPoint("RIGHT")
			r.total:SetWidth(90)
			r.total:SetJustifyH("RIGHT")
			r.unit = W.Text(r, 11, 0.8, 0.8, 0.8)
			r.unit:SetPoint("RIGHT", r.total, "LEFT", -8, 0)
			r.unit:SetWidth(80)
			r.unit:SetJustifyH("RIGHT")
			r.qty = W.Text(r, 11)
			r.qty:SetPoint("RIGHT", r.unit, "LEFT", -8, 0)
			r.qty:SetWidth(40)
			r.qty:SetJustifyH("RIGHT")
			r.name = W.Text(r, 11)
			r.name:SetPoint("LEFT", r.icon, "RIGHT", 5, 0)
			r.name:SetPoint("RIGHT", r.qty, "LEFT", -6, 0)
			r:EnableMouse(true)
			r:SetScript("OnEnter", function(self)
				if not self.itemID then return end
				GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
				pcall(GameTooltip.SetItemByID, GameTooltip, self.itemID)
				ns.Shopping.AddVendorTip(self.itemID)
				if ns.Bank then ns.Bank.AddTooltipLines(self.itemID) end
				GameTooltip:Show()
			end)
			r:SetScript("OnLeave", function() GameTooltip:Hide() end)
			d.buyRows[n] = r
			return r
		end
		local sum, unknown, n = 0, false, 0
		for _, line in ipairs(bd.lines) do
			local need = line.count * qty
			local buy = math.max(0, need - W.Count(line.id))
			if buy > 0 then
				n = n + 1
				local r = buyRow(n)
				place(r, d, 14, y, true)
				r.icon:SetTexture(W.ItemIcon(line.id))
				r.itemID = line.id
				r.name:SetText(ns.Shopping.CoinMark(line.id) .. (W.ItemName(line.id) or ("#" .. line.id)))
				r.qty:SetText(tostring(buy))
				if line.best then
					r.unit:SetText(ns.Coins(line.best, false, true))
					r.total:SetText(ns.Coins(line.best * buy, false, true))
					sum = sum + line.best * buy
				else
					r.unit:SetText("" .. ns.MC() .. "?|r")
					r.total:SetText("" .. ns.MC() .. "?|r")
					unknown = true
				end
				r:Show()
				y = y - 18
			end
		end
		if n == 0 then
			n = 1
			local r = buyRow(1)
			place(r, d, 14, y, true)
			r.icon:SetTexture(nil)
			r.name:SetText("|cff40bf40" .. L.BUY_NONE .. "|r")
			r.qty:SetText("") r.unit:SetText("") r.total:SetText("")
			r:Show()
			y = y - 18
		end
		y = y - 4
		d.buySumLine:ClearAllPoints()
		d.buySumLine:SetPoint("TOPLEFT", d.c, "TOPLEFT", 14, y)
		d.buySumLine:SetPoint("TOPRIGHT", d.c, "TOPRIGHT", -14, y)
		y = y - 6
		place(d.buySumLab, d, 14, y)
		d.buySumVal:ClearAllPoints()
		d.buySumVal:SetPoint("TOPRIGHT", d.c, "TOPRIGHT", -14, y)
		d.buySumVal:SetText(ns.Coins(sum, false, true) .. (unknown and " " .. ns.MC() .. "+?|r" or ""))
		y = y - 20
	end

	-- quién la enseña (solo sin aprender)
	d.srcHdr:SetShown(not known)
	if not known then
		y = y - 10
		place(d.srcHdr, d, 14, y)
		y = y - 20
		local src = Book.Sources(rec)
		local n = 0
		local function put(text, l)
			n = n + 1
			local ln = srcLine(d, n)
			place(ln, d, 14, y, true)
			ln.text:SetText(text)
			ln.npc, ln.area, ln.title = l and l.npc, l and l.area, l and l.title
			ln.mapID, ln.x, ln.y, ln.journal = l and l.mapID, l and l.x, l and l.y, l and l.journal
			ln.map:SetLabel(ln.journal and L.LOCATE or L.MAP)
			ln.map:SetWidth(ln.journal and 86 or 46)
			ln.map.tip = ln.journal and L.LOCATE_TIP or L.MAP_TIP
			ln.map:SetShown(l and l.map or false)
			ln.map:Reskin()
			ln:Show()
			y = y - 20
		end
		for _, l in ipairs(src.common) do put(l.text, l) end
		for _, fac in ipairs({ "A", "H" }) do
			if #src[fac] > 0 then
				y = y - 4
				put(fac == "A" and ("|cff4a90ff" .. L.FACTION_A .. "|r") or ("|cffe0453a" .. L.FACTION_H .. "|r"))
				for _, l in ipairs(src[fac]) do put("   " .. l.text, l) end
			end
		end
	end
	d.c:SetHeight(-y + 12)
	if d.lastSpell ~= spell then d.sf:SetVerticalScroll(0) d.lastSpell = spell end
end

-------------------------------------------------------------------------------
-- Cabecera: menú K + profesiones
-------------------------------------------------------------------------------
-- En Forever la K abre la propia ventana de profesiones del juego en su página "libro".
-- Si MasterCrafter la tenía escondida, se vuelve a mostrar y se pasa a esa página; al elegir
-- allí una profesión, MasterCrafter se abre de nuevo con ella.
local function toggleProfessionBook()
	if InCombatLockdown and InCombatLockdown() then return end
	local pf = _G.ProfessionsFrame
	-- lo mismo que el botón Profesiones del micromenú (tecla K): abre el libro de profesiones
	if ToggleProfessionsBook and (_G.ProfessionsBookFrame or not Book.hidden) then
		local mb = _G.ProfessionMicroButton
		if mb and mb.Click and mb:IsShown() then ns.SafeCall(mb.Click, mb, "LeftButton")
		else ns.SafeCall(ToggleProfessionsBook) end
		local pb = _G.ProfessionsBookFrame
		if pb and pb:IsShown() and pb.Raise then pb:Raise() end
		return
	end
	if Book.hidden then
		Book.RestoreGameWindow()
		Book.keepProfession = true
		if f then f:Hide() end
		Book.keepProfession = false
		if pf and pf.SelectBookPage then
			ns.SafeCall(pf.SelectBookPage, pf)
			return
		end
	end
	if f and f:IsShown() then f:Hide() end
	if pf and pf:IsShown() and pf.SelectBookPage then
		ns.SafeCall(pf.SelectBookPage, pf)
	elseif ToggleProfessionsBook then
		ns.SafeCall(ToggleProfessionsBook)
	elseif ToggleSpellBook then
		ns.SafeCall(ToggleSpellBook, BOOKTYPE_PROFESSION or "professions")
	end
end
Book.ToggleProfessionBook = toggleProfessionBook

local function iconButton(parent, onClick, onEnter)
	local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
	b:SetSize(28, 28)
	b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	b.tex = b:CreateTexture(nil, "ARTWORK")
	b.tex:SetPoint("TOPLEFT", 2, -2)
	b.tex:SetPoint("BOTTOMRIGHT", -2, 2)
	b.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	-- brillo interior amarillo de la pestaña elegida (como las del juego)
	b.glow = b:CreateTexture(nil, "OVERLAY")
	b.glow:SetTexture("Interface\\Buttons\\CheckButtonHilight")
	b.glow:SetBlendMode("ADD")
	b.glow:SetPoint("TOPLEFT", b.tex, "TOPLEFT", -2, 2)
	b.glow:SetPoint("BOTTOMRIGHT", b.tex, "BOTTOMRIGHT", 2, -2)
	b.glow:Hide()
	b.hl = b:CreateTexture(nil, "HIGHLIGHT")
	b.hl:SetTexture("Interface\\Buttons\\ButtonHilight-Square")
	b.hl:SetBlendMode("ADD")
	b.hl:SetAllPoints(b.tex)
	b:SetScript("OnClick", onClick)
	b:SetScript("OnEnter", onEnter)
	b:SetScript("OnLeave", function() GameTooltip:Hide() end)
	return b
end

-- Pestaña lateral con el aspecto de la skin: marco (dorado en la clásica, el de la skin en las demás),
-- icono dentro y, la elegida, borde del acento y brillo amarillo
local function styleTab(b, active)
	b:SetFrameStrata("HIGH")   -- por encima de lo que haya junto a la ventana: un clic basta
	b.tex:ClearAllPoints()
	b.tex:SetPoint("TOPLEFT", 5, -5)
	b.tex:SetPoint("BOTTOMRIGHT", -5, 5)
	W.Backdrop(b, "button")
	if ns.Skin() == "CLASSIC" then
		b:SetBackdropColor(0.08, 0.06, 0.04, 1)
		b:SetBackdropBorderColor(active and 1 or 0.75, active and 0.82 or 0.6, active and 0.2 or 0.3, 1)
	elseif active then
		b:SetBackdropBorderColor(W.Accent())
	end
	b.glow:SetShown(active and true or false)
end

local function profTabs(parent)
	parent.tabs = parent.tabs or {}
	for _, t in ipairs(parent.tabs) do t:Hide() end
	-- (1.10) secciones en el lateral: Inicio arriba del todo; Guía, Alters y Contabilidad tras las profesiones
	local function sectionTab(key, icon, page, tip)
		local b = parent[key]
		if not b then
			b = iconButton(parent, function() state.page = page Book.Refresh() end, function(self)
				GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
				GameTooltip:SetText(tip)
				GameTooltip:Show()
			end)
			b.tex:SetTexture(icon)
			b.page = page
			parent[key] = b
		end
		if key == "homeTab" then b.tex:SetTexCoord(0, 1, 0, 1) else b.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92) end
		styleTab(b, state.page == page)
		b:ClearAllPoints()
		b:SetSize(TAB_SIZE, TAB_SIZE)
		return b
	end
	local home = sectionTab("homeTab", "Interface\\AddOns\\MasterCrafterForever\\Media\\icon", "HOME", L.PAGE_HOME)
	home:SetPoint("TOPLEFT", parent, "TOPRIGHT", -1, TAB_Y)
	home:Show()
	local kY = TAB_Y - TAB_SIZE - SECTION_GAP
	-- después, el menú de profesiones del juego (tecla K)
	if not parent.kbtn then
		parent.kbtn = iconButton(parent, function() state.page = "PROFBOOK" Book.Refresh() end, function(self)
			GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
			GameTooltip:SetText(L.PROF_BOOK)
			GameTooltip:Show()
		end)
		-- el mismo icono (martillo y llave) que la pestaña de resumen de profesiones del juego en Forever
		if not parent.kbtn.tex:SetTexture("Interface\\ICONS\\INV_SideTab_Professions_c60") then
			parent.kbtn.tex:SetTexture(133741)
		end
	end
	styleTab(parent.kbtn, state.page == "PROFBOOK")
	parent.kbtn:ClearAllPoints()
	parent.kbtn:SetSize(TAB_SIZE, TAB_SIZE)
	parent.kbtn:SetPoint("TOPLEFT", parent, "TOPRIGHT", -1, kY)
	parent.kbtn:Show()
	local y = kY - TAB_SIZE - TAB_GAP
	local prof = ns.Char().prof
	-- pestañas: cada profesión y, tras las de recolección, su fabricación (Fundición, Jardinería, Curtido,
	-- Cebo y aparejos) como en la ventana de profesiones del juego
	local shown = {}
	local function add(s)
		shown[#shown + 1] = { skill = s }
		if ns.CRAFT_SPELL[s] and ns.Recipes[s] and next(ns.Recipes[s]) then shown[#shown + 1] = { skill = s, craft = true } end
	end
	for _, s in ipairs(ns.ALL_PROFESSIONS) do if prof[s] then add(s) end end
	if state.skill and not prof[state.skill] then add(state.skill) end
	local cur = currentSkill()
	for i, e in ipairs(shown) do
		local s = e.skill
		local b = parent.tabs[i]
		if not b then
			b = iconButton(parent, function(self)
					state.skill = self.skill state.selected = nil state.offset = 0 state.page = "BOOK"
					if ns.CRAFT_SPELL[self.skill] then ns.SetGatherView(self.skill, self.craft and "CRAFT" or "GATHER") end
					Book.Refresh()
				end,
				function(self)
					GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
					local r, m = ns.SkillOf(self.skill)
					local name = self.craft and W.SpellName(ns.CRAFT_SPELL[self.skill]) or ns.ProfessionName(self.skill)
					GameTooltip:SetText(name .. (r and (" " .. r .. "/" .. m) or ""))
					if self.craft then GameTooltip:AddLine(ns.ProfessionName(self.skill), 0.6, 0.6, 0.6) end
					GameTooltip:Show()
				end)
			parent.tabs[i] = b
			-- (1.22.2) con «sustituir la ventana del juego», la pestaña abre también esa profesión en el juego
			-- (botón seguro «/cast Profesión»): así Crear funciona al momento al cambiar de profesión
			if ns.Enchant and ns.Enchant.MacroOver then
				b.openOver = ns.Enchant.MacroOver(b, function() return Book.TabOpenMacro(b) end, function()
					Book.Expect(b.skill)
					local f2 = b:GetScript("OnClick")
					if f2 then f2(b, "LeftButton") end
				end)
			end
		end
		b.skill, b.craft = s, e.craft
		local icon = e.craft and ns.SafeCall(C_Spell and C_Spell.GetSpellTexture, ns.CRAFT_SPELL[s])
		b.tex:SetTexture(icon or ns.PROF_ICON[s])
		local active = s == cur and (not ns.CRAFT_SPELL[s] or ((ns.GatherViewMode(s) == "CRAFT") == (e.craft and true or false)))
		styleTab(b, active and state.page == "BOOK")
		b:ClearAllPoints()
		if ns.CRAFT_SPELL[s] and not e.craft and i > 1 and not ns.CRAFT_SPELL[shown[i - 1].skill] then y = y - 8 end
		b:SetSize(TAB_SIZE, TAB_SIZE)
		b:SetPoint("TOPLEFT", parent, "TOPRIGHT", -1, y)
		b:Show()
		y = y - TAB_SIZE - TAB_GAP
	end
	y = y - SECTION_GAP + TAB_GAP
	for _, sec in ipairs({
		{ "guideTab", "Interface\\ICONS\\INV_Misc_Map_01", "GUIDE", L.PAGE_GUIDE },
		-- (1.22.14) todas las recetas de todas las profesiones
		{ "recipesTab", "Interface\\ICONS\\INV_Scroll_04", "RECIPES", L.PAGE_RECIPES },
		{ "altsTab", "Interface\\ICONS\\INV_Misc_GroupNeedMore", "ALTS", L.PAGE_ALTS },
		{ "accTab", "Interface\\ICONS\\INV_Misc_Coin_16", "ACC", L.F_ACCOUNTING },
		-- (1.16) libranzas del artesano: con el icono de una libranza
		{ "writTab", "Interface\\ICONS\\INV_Misc_Note_02", "WRITS", L.PAGE_WRITS },
	}) do
		local b = sectionTab(sec[1], sec[2], sec[3], sec[4])
		b:SetPoint("TOPLEFT", parent, "TOPRIGHT", -1, y)
		b:Show()
		y = y - TAB_SIZE - TAB_GAP
	end
	return 0
end

-------------------------------------------------------------------------------
-- Ventana
-------------------------------------------------------------------------------
local function create()
	f = W.Window("MasterCrafterForeverBook", WIDTH, HEIGHT, "MasterCrafter Forever")
	Book.frame = f
	-- cabecera limpia: iconos con su nombre al pasar el ratón (Opciones, Lista de la compra, Novedades)
	f.opts = W.IconButton(f, "Interface\\ICONS\\INV_Misc_Gear_01", 18, function() ns.Options.Toggle() end, L.OPTIONS)
	f.opts:SetPoint("RIGHT", f.close, "LEFT", -10, 0)
	f.newsBtn = W.IconButton(f, "Interface\\ICONS\\INV_Misc_Note_06", 18, function() ns.News.Toggle() end, L.NEWS_BTN .. "\n|cffbbbbbb" .. L.NEWS_BTN_TIP .. "|r")
	f.newsBtn:SetPoint("RIGHT", f.opts, "LEFT", -4, 0)
	f.blizz = W.IconButton(f, "Interface\\FriendsFrame\\Battlenet-Battleneticon", 18, function() Book.UseBlizzard() end,
		L.BLIZZ_TITLE .. "\n|cffbbbbbb" .. L.BLIZZ_TIP .. "|r")
	f.blizz:SetPoint("RIGHT", f.newsBtn, "LEFT", -4, 0)
	f.blizz.icon:SetTexCoord(0, 1, 0, 1)   -- el logo de Battle.net entero
	-- páginas: Inicio · Profesiones · Alters
	f.pages = W.Chips(f, {
		{ value = "HOME", label = L.PAGE_HOME },
		{ value = "BOOK", label = L.PAGE_BOOK },
		{ value = "ALTS", label = L.PAGE_ALTS, tip = L.PAGE_ALTS_TIP },
		{ value = "ACC", label = L.F_ACCOUNTING, tip = L.F_ACCOUNTING_TIP },
	}, function() return Book.Page() end, function(v) Book.SetPage(v) end)
	f.pages:SetPoint("LEFT", f.title, "RIGHT", 18, 0)
	f.pages:Hide()   -- (1.10) las páginas van en el lateral derecho
	-- Lista de la compra: botón con texto e icono, arriba
	f.shopBtn = W.Button(f, L.SHOPW_TITLE, 140, 20, function() ns.ShoppingWindow.Toggle() end)
	f.shopBtn.tip = L.SHOPW_OPEN_TIP
	f.shopBtn.icon = f.shopBtn:CreateTexture(nil, "ARTWORK")
	f.shopBtn.icon:SetSize(14, 14)
	f.shopBtn.icon:SetTexture("Interface\\ICONS\\INV_Misc_Bag_10")
	f.shopBtn.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	f.shopBtn.icon:SetPoint("RIGHT", f.shopBtn.text, "LEFT", -5, 0)
	local function shopText(dy)
		f.shopBtn.text:ClearAllPoints()
		f.shopBtn.text:SetPoint("CENTER", 10 + (dy and 1 or 0), dy or 0)
	end
	shopText()
	f.shopBtn:SetScript("OnMouseDown", function() shopText(-1) end)
	f.shopBtn:SetScript("OnMouseUp", function() shopText() end)
	f.shopBtn:SetWidth((f.shopBtn.text:GetStringWidth() or 100) + 40)
	f.shopBtn:SetPoint("LEFT", f.title, "RIGHT", 18, 0)

	f.other = W.Dropdown(f, 140, function()
		local o = {}
		for _, s in ipairs(ns.ALL_PROFESSIONS) do o[#o + 1] = { value = s, label = ns.ProfessionName(s) } end
		return o
	end, currentSkill, function(v) state.skill = v state.selected = nil state.offset = 0 Book.Refresh() end)
	-- sin flecha: solo el nombre de la profesión, centrado
	f.other.arrow:Hide()
	f.other.text:ClearAllPoints()
	f.other.text:SetPoint("LEFT", 8, 0)
	f.other.text:SetPoint("RIGHT", -8, 0)
	f.other.text:SetJustifyH("CENTER")
	f.skillText = W.Text(f, 13, 1, 0.82, 0)
	-- profesión actual: icono, nombre con su rango y barra de puntos / tope (como la del juego)
	f.curIcon = CreateFrame("Button", nil, f)
	f.curIcon:SetSize(36, 36)
	f.curIcon:SetPoint("TOPLEFT", 18, -46)
	f.curIcon.tex = f.curIcon:CreateTexture(nil, "ARTWORK")
	f.curIcon.tex:SetAllPoints()
	f.curIcon.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	f.curTitle = CreateFrame("Button", nil, f)
	f.curTitle:SetSize(260, 18)
	f.curTitle:SetPoint("TOPLEFT", f.curIcon, "TOPRIGHT", 10, 1)
	f.curTitle.text = W.Text(f.curTitle, 15, 1, 0.82, 0)
	f.curTitle.text:SetPoint("LEFT")
	f.curTitle.rank = W.Text(f.curTitle, 11, 0.6, 0.58, 0.52)
	f.curTitle.rank:SetPoint("LEFT", f.curTitle.text, "RIGHT", 8, 0)
	f.curTitle.tip = L.PROF_PICK_TIP
	local function openMenu() local fn = f.other:GetScript("OnClick") if fn then fn(f.other) end end
	for _, w in ipairs({ f.curIcon, f.curTitle }) do
		w:SetScript("OnClick", openMenu)
		w:SetScript("OnEnter", function(self)
			GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
			GameTooltip:SetText(L.PROF_PICK_TIP, 1, 1, 1, 1, true)
			GameTooltip:Show()
		end)
		w:SetScript("OnLeave", function() GameTooltip:Hide() end)
	end
	f.curBar = CreateFrame("StatusBar", nil, f, "BackdropTemplate")
	f.curBar:SetSize(300, 15)
	-- (1.11.3) botón cuadrado de la guía de esa profesión, a la derecha de la barra (del tamaño del icono)
	f.curGuide = CreateFrame("Button", nil, f, "BackdropTemplate")
	f.curGuide:SetSize(36, 36)
	f.curGuide.tex = f.curGuide:CreateTexture(nil, "ARTWORK")
	f.curGuide.tex:SetPoint("TOPLEFT", 3, -3)
	f.curGuide.tex:SetPoint("BOTTOMRIGHT", -3, 3)
	f.curGuide.tex:SetTexture("Interface\\ICONS\\INV_Misc_Map_01")
	f.curGuide.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	f.curGuide.hl = f.curGuide:CreateTexture(nil, "HIGHLIGHT")
	f.curGuide.hl:SetTexture("Interface\\Buttons\\ButtonHilight-Square")
	f.curGuide.hl:SetBlendMode("ADD")
	f.curGuide.hl:SetAllPoints(f.curGuide.tex)
	f.curGuide:SetScript("OnClick", function()
		local sk = currentSkill()
		if ns.GuideView and sk then ns.GuideView.SetSkill(sk) end
		Book.SetPage("GUIDE")
	end)
	f.curGuide:SetScript("OnEnter", function(self)
		local sk = currentSkill()
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText(string.format(L.GUIDE_OF, sk and ns.ProfessionName(sk) or ""))
		GameTooltip:Show()
	end)
	f.curGuide:SetScript("OnLeave", function() GameTooltip:Hide() end)
	-- (1.22.3) enlazar la profesión en el chat (comercio, etc.), como el botón del juego
	f.curLink = CreateFrame("Button", nil, f, "BackdropTemplate")
	f.curLink:SetSize(36, 36)
	f.curLink.tex = f.curLink:CreateTexture(nil, "ARTWORK")
	f.curLink.tex:SetPoint("TOPLEFT", 3, -3)
	f.curLink.tex:SetPoint("BOTTOMRIGHT", -3, 3)
	f.curLink.tex:SetTexture("Interface\\ICONS\\INV_Letter_15")
	f.curLink.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	f.curLink.hl = f.curLink:CreateTexture(nil, "HIGHLIGHT")
	f.curLink.hl:SetTexture("Interface\\Buttons\\ButtonHilight-Square")
	f.curLink.hl:SetBlendMode("ADD")
	f.curLink.hl:SetAllPoints(f.curLink.tex)
	f.curLink:SetScript("OnClick", function() Book.LinkProfession(currentSkill()) end)
	f.curLink:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText(L.LINK_PROF, 1, 1, 1)
		GameTooltip:AddLine(L.LINK_PROF_TIP, 0.75, 0.75, 0.75, true)
		GameTooltip:Show()
	end)
	f.curLink:SetScript("OnLeave", function() GameTooltip:Hide() end)
	f.curBar:SetPoint("BOTTOMLEFT", f.curIcon, "BOTTOMRIGHT", 10, 1)
	f.curBar:SetMinMaxValues(0, 1)
	f.curBar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
	f.curBar.bg = f.curBar:CreateTexture(nil, "BACKGROUND")
	f.curBar.bg:SetAllPoints()
	f.curBar.bg:SetTexture(W.WHITE)
	f.curBar.bg:SetVertexColor(0, 0, 0, 0.7)
	-- marco fino detrás de la barra (no encima: si no, la tapa) y el texto en una capa por encima de todo
	f.curBar.border = CreateFrame("Frame", nil, f, "BackdropTemplate")
	f.curBar.border:SetPoint("TOPLEFT", f.curBar, "TOPLEFT", -1, 1)
	f.curBar.border:SetPoint("BOTTOMRIGHT", f.curBar, "BOTTOMRIGHT", 1, -1)
	f.curBar.border:SetFrameLevel(math.max(0, f.curBar:GetFrameLevel() - 1))
	f.curBar.border:SetBackdrop({ edgeFile = W.WHITE, edgeSize = 1 })
	f.curBar.over = CreateFrame("Frame", nil, f.curBar)
	f.curBar.over:SetAllPoints()
	f.curBar.over:SetFrameLevel(f.curBar:GetFrameLevel() + 3)
	f.curBar.text = W.Text(f.curBar.over, 11, 1, 1, 1)
	f.curBar.text:SetPoint("CENTER", 0, 0)
	f.curBar.text:SetJustifyH("CENTER")
	W.Outlined(f.curBar.text)

	f.search = W.Edit(f, 190, 22)
	f.search:SetPoint("TOPRIGHT", -16, Y_BAR)
	f.search.ph = W.Text(f.search, 11, 0.5, 0.5, 0.5)
	f.search.ph:SetPoint("LEFT", 6, 0)
	f.search.ph:SetText(L.SEARCH)
	f.search:SetScript("OnTextChanged", function(self)
		state.search = self:GetText() or ""
		self.ph:SetShown(state.search == "")
		state.offset = 0
		Book.Refresh()
	end)

	f.filter = W.Chips(f, {
		{ value = "LEARNED", label = L.F_LEARNED },
		{ value = "UNLEARNED", label = L.F_UNLEARNED, tip = L.F_UNLEARNED_TIP },
	}, filterValue, function(v) ns.P.recipes.filter = v state.offset = 0 state.selected = nil Book.Refresh() end)
	-- Contabilidad: al final de la fila, después de «Tengo materiales»
	f.accounting = W.Button(f, L.F_ACCOUNTING, 110, 20, function()
		ns.P.recipes.filter = "ACCOUNTING" state.offset = 0 Book.Refresh()
	end)
	f.accounting.tip = L.F_ACCOUNTING_TIP
	f.accounting:SetWidth((f.accounting.text:GetStringWidth() or 90) + 18)
	f.accPanel = CreateFrame("Frame", nil, f, "BackdropTemplate")
	f.accPanel:SetPoint("TOPLEFT", 16, TOP)
	f.accPanel:SetPoint("BOTTOMRIGHT", -16, 40)
	f.accPanel.text = W.Text(f.accPanel, 13)
	f.accPanel.text:SetPoint("CENTER")
	f.accPanel.text:SetJustifyH("CENTER")
	f.accPanel.text:SetText(L.ACC_SOON)
	f.accPanel:Hide()
	f.filter:SetPoint("TOPLEFT", 16, Y_FILTER)
	f.mine = W.Chips(f, {
		{ value = "NODES", label = L.GT_NODES, tip = L.GT_NODES_TIP },
		{ value = "SMELT", label = L.GT_SMELT, tip = L.GT_SMELT_TIP },
	}, function() return ns.GatherViewMode(186) == "CRAFT" and "SMELT" or "NODES" end,
		function(v) ns.SetGatherView(186, v == "SMELT" and "CRAFT" or "GATHER") state.offset = 0 Book.Refresh() end)
	f.mine:SetPoint("TOPLEFT", 16, Y_FILTER)
	f.sort = W.Dropdown(f, 150, {
		{ value = "DIFFICULTY", label = L.S_DIFFICULTY },
		{ value = "CHANCE", label = L.S_CHANCE },
		{ value = "PROFIT", label = L.S_PROFIT },
		{ value = "NAME", label = L.S_NAME },
	}, function() return ns.P.recipes.sort end, function(v) ns.P.recipes.sort = v Book.Refresh() end)

	-- filtro «Tengo materiales» (solo en Aprendidas): se enciende y se apaga
	f.haveMats = W.Button(f, L.F_HAVE_MATS, 120, 20, function()
		ns.P.recipes.haveMats = not ns.P.recipes.haveMats
		state.offset = 0
		Book.Refresh()
	end)
	f.haveMats.text:SetText(L.F_HAVE_MATS)
	f.haveMats:SetWidth(math.max(90, (f.haveMats.text:GetStringWidth() or 100) + 18))
	f.haveMats.tip = L.F_HAVE_MATS_TIP
	-- filtro «Sube punto» (solo en Aprendidas): las que aún te dan punto
	f.skillUp = W.Button(f, L.F_SKILLUP, 120, 20, function()
		ns.P.recipes.skillUp = not ns.P.recipes.skillUp
		state.offset = 0
		Book.Refresh()
	end)
	f.skillUp.text:SetText(L.F_SKILLUP)
	f.skillUp:SetWidth(math.max(80, (f.skillUp.text:GetStringWidth() or 90) + 18))
	f.skillUp.tip = L.F_SKILLUP_TIP
	-- filtro de puntos requeridos (solo en Aprendidas): «Puntos [50] – [100]», se escribe a mano
	f.req = CreateFrame("Frame", nil, f)
	f.req:SetSize(130, 20)
	f.req.label = W.Text(f.req, 11)
	f.req.label:SetPoint("LEFT")
	f.req.label:SetText(L.F_REQ)
	local function reqBox(key)
		local e = W.Edit(f.req, 38, 20)
		e:SetNumeric(true)
		e:SetMaxLetters(3)
		e:SetJustifyH("CENTER")
		e:SetScript("OnTextChanged", function(self, user)
			if not user then return end
			local v = tonumber(self:GetText() or "")
			if ns.P.recipes[key] ~= v then
				ns.P.recipes[key] = v
				state.offset = 0
				Book.Refresh()
			end
		end)
		e:SetScript("OnEnter", function(self)
			GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
			GameTooltip:SetText(L.F_REQ_TIP, 1, 1, 1, 1, true)
			GameTooltip:Show()
		end)
		e:SetScript("OnLeave", function() GameTooltip:Hide() end)
		return e
	end
	f.req.min = reqBox("reqMin")
	f.req.min:SetPoint("LEFT", f.req.label, "RIGHT", 6, 0)
	f.req.dash = W.Text(f.req, 11)
	f.req.dash:SetPoint("LEFT", f.req.min, "RIGHT", 4, 0)
	f.req.dash:SetText("–")
	f.req.max = reqBox("reqMax")
	f.req.max:SetPoint("LEFT", f.req.dash, "RIGHT", 4, 0)
	function f.req:Sync()
		for key, e in pairs({ reqMin = self.min, reqMax = self.max }) do
			local v = ns.P.recipes[key]
			if not e:HasFocus() then e:SetText(v and tostring(v) or "") end
			e:Reskin()
		end
		self:SetWidth((self.label:GetStringWidth() or 40) + 6 + 38 + 4 + 8 + 4 + 38)
	end
	f.scanAll = W.Button(f, L.SCAN_LEARNED, 270, 20, function() ns.Prices.ScanLearned() Book.Refresh() end)
	f.scanAll.tip = L.SCAN_LEARNED_TIP
	f.scanAll:SetWidth(math.max(110, (f.scanAll.text:GetStringWidth() or 100) + 22))

	f.listBox = CreateFrame("Frame", nil, f, "BackdropTemplate")
	f.listBox:SetPoint("TOPLEFT", 16, TOP)
	f.listBox:SetSize(LIST_W, ROWS * ROW_H + 8)
	f.listBox:EnableMouseWheel(true)
	f.listBox:SetScript("OnMouseWheel", function(_, delta)
		state.offset = math.max(0, math.min(math.max(0, #list - ROWS), state.offset - delta * 3))
		Book.RefreshList()
	end)
	f.rows = {}
	for i = 1, ROWS do f.rows[i] = createRow(f.listBox, i) end
	f.thumb = f.listBox:CreateTexture(nil, "OVERLAY")
	f.thumb:SetTexture(W.WHITE)
	f.thumb:SetWidth(4)
	f.thumb:SetAlpha(0)   -- sustituida por la barra arrastrable
	f.sbar = W.ScrollBar(f.listBox, function() return state.offset, math.max(0, #list - ROWS), ROWS end,
		function(v) local o = math.floor(v + 0.5) if o ~= state.offset then state.offset = o Book.RefreshList() end end)
	f.sbar:SetPoint("TOPRIGHT", -2, -4)
	f.sbar:SetPoint("BOTTOMRIGHT", -2, 4)
	f.count = W.Text(f, 11, 0.6, 0.58, 0.52)
	f.count:SetPoint("TOPLEFT", f.listBox, "BOTTOMLEFT", 2, -6)

	-- el detalle empieza a la misma altura que la lista
	f.detail = buildDetail(f)
	f.detail:SetPoint("TOPLEFT", f.listBox, "TOPRIGHT", 10, 0)
	f.detail:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -14, 30)

	f.status = W.Text(f, 11, 0.6, 0.58, 0.52)
	f.status:SetPoint("BOTTOMRIGHT", -16, 12)
	f.status:SetJustifyH("RIGHT")

	function f:Reskin2()
		self:Reskin()
		W.Backdrop(self.listBox, "inset")
		W.Backdrop(self.detail, "inset")
		self.opts:Reskin(); self.haveMats:Reskin(); self.skillUp:Reskin(); self.shopBtn:Reskin(); self.newsBtn:Reskin(); self.blizz:Reskin(); self.search:Reskin(); self.other:Reskin(); self.sort:Reskin()
		self.pages:Hide()
		self.shopBtn:SetWidth((self.shopBtn.text:GetStringWidth() or 100) + 40)
		self.filter:Refresh()
		self.mine:Refresh()
		self.thumb:SetVertexColor(W.Accent())
	end
	f:HookScript("OnShow", function() ns.ScanProfessions() Book.Refresh() if ns.CastBar then ns.CastBar.Dock() end end)
	f:HookScript("OnHide", function() Book.OnWindowHide() if ns.CastBar then ns.CastBar.Dock() end end)
	f:Reskin2()
end

function Book.RefreshList()
	if not f then return end
	for i = 1, ROWS do fillRow(f.rows[i], list[state.offset + i]) end
	local total = #list
	if total > ROWS then
		f.thumb:Show()
		local h = f.listBox:GetHeight() - 8
		local th = math.max(20, h * ROWS / total)
		f.thumb:SetHeight(th)
		f.thumb:ClearAllPoints()
		f.thumb:SetPoint("TOPRIGHT", f.listBox, "TOPRIGHT", -4, -4 - (h - th) * state.offset / (total - ROWS))
	else
		f.thumb:Hide()
	end
	f.count:SetText(string.format(L.COUNT_FMT, list.total or 0))
end

local function firstRecipe()
	for _, e in ipairs(list) do if not e.header then return e.rec.spell end end
end

-- Cabecera de la profesión actual
function Book.RefreshHeader(skill, r, m)
	local isCraftView = ns.CRAFT_SPELL[skill] and ns.GatherViewMode(skill) == "CRAFT"
	local icon = isCraftView and ns.SafeCall(C_Spell and C_Spell.GetSpellTexture, ns.CRAFT_SPELL[skill]) or ns.PROF_ICON[skill]
	f.curIcon.tex:SetTexture(icon)
	local name = isCraftView and W.SpellName(ns.CRAFT_SPELL[skill]) or ns.ProfessionName(skill)
	f.curTitle.text:SetText(name)
	f.curTitle.rank:SetText(m and (ns.Home and ns.Home.RankName(m) or "") or L.NOT_LEARNED)
	f.curTitle:SetWidth(math.max(80, (f.curTitle.text:GetStringWidth() or 100) + (f.curTitle.rank:GetStringWidth() or 60) + 12))
	f.curBar:SetValue((r and m and m > 0) and r / m or 0)
	-- la textura de la barra de esa profesión en la ventana del juego (se copia al abrirla); si aún no, una genérica
	local art = nil   -- barra propia, sin texturas del juego
	f.curBar:SetStatusBarTexture(W.BarTexture("Interface\\TargetingFrame\\UI-StatusBar"))
	local ar, ag, ab = W.Accent()
	if ns.Skin() == "CLASSIC" then ar, ag, ab = 0.0, 0.55, 0.15 end
	f.curBar:SetStatusBarColor(W.ProfBarColor(skill, ar, ag, ab))
	W.SetBarArt(f.curBar, art, (r and m and m > 0) and r / m or 0)
	-- la barra original del juego, si ya se copió del libro de profesiones (sin nuestro borde)
	local look = W.SetBarLook(f.curBar, nil)
	f.curBar.hasLook = look
	local br, bgc, bb = W.Accent()
	if ns.Skin() == "CLASSIC" then br, bgc, bb = 0.75, 0.6, 0.3 end
	f.curBar.border:SetBackdropBorderColor(br, bgc, bb, 0.8)
	f.curBar.text:SetText(r and (ns.ProfessionName(skill) .. " " .. r .. " / " .. m) or L.NOT_LEARNED)
	for _, w in ipairs({ f.curIcon, f.curTitle, f.curBar, f.curBar.border }) do w:Show() end
	f.curBar.border:SetShown(not look)
	f.curGuide:ClearAllPoints()
	f.curGuide:SetPoint("BOTTOMLEFT", f.curBar, "BOTTOMRIGHT", 10, -1)
	W.Backdrop(f.curGuide, "button")
	f.curGuide:Show()
	f.curLink:ClearAllPoints()
	f.curLink:SetPoint("LEFT", f.curGuide, "RIGHT", 6, 0)
	W.Backdrop(f.curLink, "button")
	f.curLink:SetShown(r ~= nil)
end

-- Página del libro: Inicio, Profesiones (recetas, guía, recolección) o Alters
function Book.Page() return state.page or "HOME" end

-- (1.10) Página de la Guía: vuelve en la próxima versión, con una guía para cada profesión
do
	local gp
	Book.GuidePage = {
		Show = function(parent)
			if not gp then
				gp = CreateFrame("Frame", nil, parent, "BackdropTemplate")
				gp:SetPoint("TOPLEFT", 16, -60)
				gp:SetPoint("BOTTOMRIGHT", -16, 40)
				gp.icon = gp:CreateTexture(nil, "ARTWORK")
				gp.icon:SetSize(64, 64)
				gp.icon:SetPoint("CENTER", 0, 50)
				gp.icon:SetTexture("Interface\\ICONS\\INV_Misc_Map_01")
				gp.title = W.Text(gp, 18)
				gp.title:SetPoint("TOP", gp.icon, "BOTTOM", 0, -14)
				gp.title:SetJustifyH("CENTER")
				gp.text = W.Text(gp, 12, 0.6, 0.58, 0.52)
				gp.text:SetPoint("TOP", gp.title, "BOTTOM", 0, -8)
				gp.text:SetWidth(460)
				gp.text:SetWordWrap(true)
				gp.text:SetJustifyH("CENTER")
			end
			W.Backdrop(gp, "inset")
			gp.title:SetText(L.PAGE_GUIDE)
			gp.text:SetText(L.GUIDE_SOON)
			gp:Show()
		end,
		Hide = function() if gp then gp:Hide() end end,
		IsShown = function() return gp and gp:IsShown() or false end,
	}
end
function Book.SetPage(p)
	state.page = p
	Book.Refresh()
end
function Book.CurrentSkill() return currentSkill() end

local function bookWidgets()
	-- (las pestañas de profesión de la derecha se ven en todas las páginas)
	local t = { f.other, f.skillText, f.search, f.mine, f.filter, f.haveMats, f.skillUp, f.req, f.scanAll, f.listBox, f.detail, f.count, f.sort,
		f.accounting, f.accPanel, f.curIcon, f.curTitle, f.curBar, f.curBar and f.curBar.border, f.curGuide, f.curLink }
	return t
end

function Book.Refresh()
	if not f or not f:IsShown() then return end
	f.pages:Hide()
	profTabs(f)   -- pestañas de profesión a la derecha, en todas las páginas
	local page = Book.Page()
	if page ~= "BOOK" then
		for _, w in ipairs(bookWidgets()) do if w then w:Hide() end end
		ns.Gather.Hide()
		if f.accPanel then f.accPanel:Hide() end
		-- una sola página a la vista: Inicio, Alters, Contabilidad o el resumen de profesiones
		local pages = { HOME = ns.Home, ALTS = ns.Alts, ACC = ns.Accounting, PROFBOOK = ns.ProfBook, GUIDE = Book.GuidePage, WRITS = ns.WritView, RECIPES = ns.RecipeList }
		for k, mod in pairs(pages) do if mod and k ~= page then mod.Hide() end end
		local mod = pages[page] or ns.Home
		if mod == ns.Accounting then mod.Show(f, -86) else mod.Show(f) end
		return
	end
	if ns.Home then ns.Home.Hide() end
	if ns.Alts then ns.Alts.Hide() end
	if ns.ProfBook then ns.ProfBook.Hide() end
	if ns.WritView then ns.WritView.Hide() end
	if ns.RecipeList then ns.RecipeList.Hide() end
	Book.GuidePage.Hide()
	f.search:Show()
	f.other:Hide() f.skillText:Hide()   -- el menú de profesiones se abre desde el nombre
	f.other:ClearAllPoints()
	f.other:SetPoint("TOPLEFT", f.curTitle, "BOTTOMLEFT", 0, -2)
	f.other:Refresh()
	local skill = currentSkill()
	local r, m = ns.SkillOf(skill)
	Book.RefreshHeader(skill, r, m)
	-- minería: ficha Vetas (recolección) o Fundición (recetas)
	f.mine:SetShown(skill == 186)
	f.mine:Refresh()
	f.filter:ClearAllPoints()
	if skill == 186 then f.filter:SetPoint("LEFT", f.mine, "RIGHT", 16, 0) else f.filter:SetPoint("TOPLEFT", 16, Y_FILTER) end
	-- recolección: lista de lo que se recoge y su detalle, sin factura ni recetas
	if ns.Gather.IsView(skill) then
		f.listBox:Hide() f.detail:Hide() f.count:Hide() f.sort:Hide() f.scanAll:Hide() f.filter:Hide() f.haveMats:Hide() f.skillUp:Hide() f.req:Hide()
		f.accounting:Hide() f.accPanel:Hide()
		if ns.Accounting then ns.Accounting.Hide() end
		ns.Gather.Show(f, skill, TOP)
		return
	end
	ns.Gather.Hide()
	f.filter:Show() f.scanAll:SetShown(skill ~= 186)
	-- fila: Aprendidas · Recetas sin aprender · Tengo materiales · Contabilidad
	f.listBox:Show()
	f.detail:Show()
	f.count:Show()
	f.sort:Hide()
	f.haveMats:ClearAllPoints()
	f.haveMats:SetPoint("TOPLEFT", f.filter, "TOPRIGHT", 10, 0)
	-- «Tengo materiales» solo filtra las aprendidas
	f.haveMats:SetShown(filterValue() == "LEARNED")
	f.haveMats.highlight = ns.P.recipes.haveMats and true or false
	f.haveMats:Reskin()
	f.skillUp:ClearAllPoints()
	f.skillUp:SetPoint("LEFT", f.haveMats, "RIGHT", 8, 0)
	f.skillUp:SetShown(filterValue() == "LEARNED")
	f.skillUp.highlight = ns.P.recipes.skillUp and true or false
	f.skillUp:Reskin()
	f.req:ClearAllPoints()
	f.req:SetPoint("LEFT", f.skillUp, "RIGHT", 12, 0)
	f.req:SetShown(filterValue() == "LEARNED")
	f.req:Sync()
	f.accounting:Hide()
	f.accPanel:Hide()
	if ns.Accounting then ns.Accounting.Hide() end
	f.scanAll:ClearAllPoints()
	f.scanAll:SetPoint("TOPRIGHT", f, "TOPRIGHT", -16, Y_FILTER)
	f.scanAll:Reskin()
	f.filter:Refresh()
	Book.BuildList()
	if state.offset > math.max(0, #list - ROWS) then state.offset = math.max(0, #list - ROWS) end
	local sel = state.selected
	if sel then
		local found = false
		for _, e in ipairs(list) do if not e.header and e.rec.spell == sel then found = true break end end
		if not found and ns.SpellSkill[sel] ~= skill then state.selected = nil end
	end
	if not state.selected then state.selected = firstRecipe() end
	Book.RefreshList()
	fillDetail(f.detail)
	local scanning, left = ns.Prices.IsScanning()
	if scanning then f.status:SetText(string.format(L.SCANNING, left + 1))
	elseif ns.Prices.IsAHOpen() then f.status:SetText(L.AH_OPEN)
	else f.status:SetText("") end
end

function Book.SearchText() return state.search end

-- Receta aprendida que fabrica este objeto (si hay varias, la de menor requisito)
function Book.KnownRecipeFor(itemID)
	local best, req
	for _, spell in ipairs(ns.ProductRecipes[itemID] or {}) do
		if ns.IsKnown(spell) then
			local r = ns.GetRecipe(spell)
			if r and not ns.HideSeason(r) and (not req or r.req < req) then best, req = spell, r.req end
		end
	end
	return best
end
function Book.InList(spell) for _, e in ipairs(list) do if not e.header and e.rec.spell == spell then return true end end return false end

function Book.Toggle()
	if not f then create() end
	if f:IsShown() then f:Hide() else
		ns.useBlizzard = nil f:Show()
		if ns.News and ns.News.MaybeTutorial then ns.News.MaybeTutorial() end
	end
end

-- Interfaz clásica del juego: la ventana de profesiones de Blizzard (o su libro) en lugar de la nuestra
-- hasta que vuelvas con el botón «MasterCrafter» que lleva dentro (o abras MasterCrafter)
function Book.UseBlizzard()
	if InCombatLockdown and InCombatLockdown() then return end
	ns.useBlizzard = true
	local skill = state.page == "BOOK" and currentSkill() or nil
	if Book.hidden then Book.RestoreGameWindow() end
	Book.keepProfession = true
	if f then f:Hide() end
	Book.keepProfession = false
	local pf = _G.ProfessionsFrame
	if skill and ns.OpenProfession() == skill and pf and pf:IsShown() and (pf:GetAlpha() or 1) > 0 then return end
	-- abrir una profesión desde un addon está protegido en Forever: se abre el libro (tecla K)
	Book.OpenClassicBook()
	-- si no se ha abierto nada (micromenú oculto, libro sin cargar...), otra vía
	if C_Timer then C_Timer.After(0.25, function()
		if ns.useBlizzard and not Book.ClassicShown() then
			local mb = _G.ProfessionMicroButton
			if mb and mb.Click then ns.SafeCall(mb.Click, mb, "LeftButton") end
		end
	end) end
end

-- ¿Está a la vista alguna ventana de profesiones del juego?
function Book.ClassicShown()
	for _, fr in ipairs({ _G.ProfessionsBookFrame, _G.ProfessionsFrame, _G.TradeSkillFrame }) do
		if type(fr) == "table" and fr.IsShown and fr:IsShown() and (fr:GetAlpha() or 1) > 0 then return true end
	end
	return false
end

-- Abre el libro de profesiones del juego (tecla K) sin pasar por el micromenú
function Book.OpenClassicBook()
	local pb = _G.ProfessionsBookFrame
	if pb and pb:IsShown() then if pb.Raise then pb:Raise() end return end
	if ToggleProfessionsBook then ns.SafeCall(ToggleProfessionsBook)
	elseif ToggleSpellBook then ns.SafeCall(ToggleSpellBook, BOOKTYPE_PROFESSION or "professions") end
	pb = _G.ProfessionsBookFrame
	if pb and not pb:IsShown() and ShowUIPanel then ns.SafeCall(ShowUIPanel, pb) end
end
function Book.UseMasterCrafter()
	ns.useBlizzard = nil
	local skill = ns.OpenProfession()
	local pb = _G.ProfessionsBookFrame
	if pb and pb:IsShown() and HideUIPanel then HideUIPanel(pb) end
	Book.Show(skill, skill and "BOOK" or nil)
	if skill then Book.HideGameWindow() end
end

-- (local fix) K (or the Professions micro button) opens MasterCrafter. With «Replace the game's profession
-- window» on, the game's professions book closes as soon as it opens and MasterCrafter opens instead, as
-- its «MasterCrafter» button does; K again closes MasterCrafter. The book stays when the classic interface
-- was chosen (ns.useBlizzard) and in combat (it is protected then).
function Book.RedirectBook()
	if ns.useBlizzard or not (ns.P and ns.P.general.replaceProfessions) then return false end
	return not (InCombatLockdown and InCombatLockdown())
end
function Book.OnClassicBookShow(pb)
	if not Book.RedirectBook() then return end
	-- the game is still showing it: closed on the next frame, invisible until then
	pb:SetAlpha(0)
	C_Timer.After(0, function()
		pb:SetAlpha(1)
		if not pb:IsShown() or not Book.RedirectBook() then return end
		if f and f:IsShown() then
			if HideUIPanel then HideUIPanel(pb) else pb:Hide() end
			f:Hide()
		else
			Book.UseMasterCrafter()
		end
	end)
end

-- (local fix) In WoW Forever K opens the game's own profession window on its «book» page (every
-- profession), not the book above. That page closes the same way and MasterCrafter opens instead; K again
-- closes MasterCrafter. A profession opened meanwhile (its page, not the book) is left to MasterCrafter's
-- usual path, which keeps the window open but hidden.
local function onBookPage(pf)
	if pf.BookPage and pf.BookPage.IsShown then return pf.BookPage:IsShown() end
	return not ns.OpenProfession() and not ns.ViewingOther()   -- (local fix) a linked profession is no book
end
function Book.OnGameBookShow(pf)
	if not Book.RedirectBook() then return end
	pf:SetAlpha(0)
	C_Timer.After(0, function()
		if Book.hidden then return end   -- a profession's window now, kept hidden by MasterCrafter
		pf:SetAlpha(1)
		if not pf:IsShown() or not onBookPage(pf) or not Book.RedirectBook() then return end
		local open = f and f:IsShown()
		if HideUIPanel then HideUIPanel(pf) else pf:Hide() end
		if open then f:Hide() else Book.Show(nil) end
	end)
end

-- Botón «MasterCrafter» dentro de las ventanas de profesiones del juego
local function addBackButton(frame)
	if not frame or frame.mcfBack or not frame.CreateFontString then return end
	local b = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
	b:SetSize(120, 22)
	b:SetText("MasterCrafter")
	b:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -28, -1)
	b:SetFrameLevel((frame:GetFrameLevel() or 1) + 20)
	b:SetScript("OnClick", function() Book.UseMasterCrafter() end)
	b:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
		GameTooltip:SetText(L.BACK_TIP, 1, 1, 1, 1, true)
		GameTooltip:Show()
	end)
	b:SetScript("OnLeave", function() GameTooltip:Hide() end)
	frame.mcfBack = b
end
Book.AddBackButton = addBackButton

-- (local fix) MasterCrafter asked the game to open a profession (its tab, or Create while another one was
-- open). The game's first notices sometimes still name the old profession: for a few seconds they don't
-- take MasterCrafter back to it, and the recipe chosen for Create stays chosen.
function Book.Expect(skill, spell)
	Book.want = skill and { skill = skill, spell = spell, t = GetTime and GetTime() or 0 } or nil
end
local function wanted()
	local w = Book.want
	if w and GetTime and GetTime() - w.t < 3 then return w end
	Book.want = nil
end
-- the profession the game reports, if MasterCrafter should follow it (nil: still the old one)
function Book.Following(skill)
	local w = wanted()
	if skill and w and skill ~= w.skill then return nil end
	return skill
end
-- the recipe to show when MasterCrafter moves to this profession (nil: the first one)
function Book.WantedRecipe(skill)
	local w = wanted()
	return w and w.skill == skill and w.spell or nil
end

-- (local fix) The game opens a profession only from the player's click on a secure button («/cast Alchemy»).
-- Whatever takes you to a recipe to craft it (the cooldown alert, a reagent you can make, the shopping
-- list, the guides, the writs) carries one over it: the same left click opens the recipe's profession in
-- the game, so Create crafts at once instead of asking to be pressed again. The macro to open the
-- profession of a known recipe, or nil when it is open already:
function Book.OpenMacroFor(spell)
	local skill = spell and ns.SpellSkill[spell]
	if not skill or not ns.OpenMacro or not ns.IsKnown(spell) then return nil end
	if ns.OpenProfession() == skill and Book.ProfessionWindowOpen() then return nil end
	return ns.OpenMacro(skill)
end
-- getSpell() gives the recipe the button leads to (nil: nothing to open). after(button) runs after the
-- click; without it, the button's own OnClick (or OnMouseUp) does; false: nothing (Create, which can
-- only craft once the profession is open).
function Book.OpenOver(btn, getSpell, after)
	if not (ns.Enchant and ns.Enchant.MacroOver) then return nil end
	local function spell()
		if btn.IsEnabled and not btn:IsEnabled() then return nil end
		return getSpell()
	end
	local s = ns.Enchant.MacroOver(btn, function() return Book.OpenMacroFor(spell()) end, function(button)
		local sp = spell()
		if sp then Book.Expect(ns.SpellSkill[sp], sp) end
		if after == false then return end
		if after then after(button) return end
		local own = btn:GetScript("OnClick")
		if own then own(btn, button) return end
		own = btn:GetScript("OnMouseUp")
		if own then own(btn, button) end
	end)
	-- only the left click opens the profession; the others (and Shift + click) go to the button as before
	s:SetAttribute("type", nil)
	s:SetAttribute("type1", "macro")
	return s
end

function Book.Show(skill, page)
	if not f then create() end
	if skill and skill ~= state.skill then state.skill = skill state.selected = Book.WantedRecipe(skill) state.offset = 0 end
	if page then state.page = page elseif skill then state.page = "BOOK" end
	f:Show()
	Book.Refresh()
	if ns.News and ns.News.MaybeTutorial then ns.News.MaybeTutorial() end
end

function Book.Select(spell)
	state.selected = spell
	state.skill = ns.SpellSkill[spell] or state.skill
	if ns.CRAFT_SPELL[state.skill] then ns.SetGatherView(state.skill, "CRAFT") end
	local known = ns.IsKnown(spell)
	ns.P.recipes.filter = known and "LEARNED" or "UNLEARNED"
	Book.Show(nil, "BOOK")
end

-------------------------------------------------------------------------------
-- Fabricar
-------------------------------------------------------------------------------
-- (1.21.2) Lo que pide una receta además de los materiales: herramientas (Yesquero y pedernal, martillo…)
-- y lugares (yunque, fuego para cocinar). El juego lo dice con la profesión abierta; si no, lo que sabemos.
local KNOWN_TOOLS = { [818] = { 4471 }, [1229737] = { 4471 } }   -- Fuego (clásico y de Forever): Yesquero y pedernal
function Book.Requirements(rec)
	local out = {}
	if not rec then return out end
	local list = ns.SafeCall(C_TradeSkillUI and C_TradeSkillUI.GetRecipeRequirements, rec.spell)
	if type(list) == "table" and #list > 0 then
		for _, q in ipairs(list) do
			local name = ns.Plain(q.name)
			if name and name ~= "" then out[#out + 1] = { name = name, met = ns.Plain(q.met) and true or false } end
		end
		return out
	end
	for _, id in ipairs(KNOWN_TOOLS[rec.spell] or {}) do
		out[#out + 1] = { name = W.ItemName(id) or ("#" .. id), met = (W.Count(id) or 0) > 0, item = id }
	end
	return out
end

-- (1.22.2) macro de una pestaña de profesión: abre esa profesión en el juego si no es la que está abierta
-- (solo las que tienen recetas; la vista de recolección no lo necesita)
function Book.TabOpenMacro(b)
	if not b or not b.skill or not ns.P.general.replaceProfessions or ns.useBlizzard then return nil end
	if ns.CRAFT_SPELL[b.skill] and not b.craft then return nil end
	if not ns.Recipes[b.skill] then return nil end
	if not (ns.Char().prof or {})[b.skill] then return nil end
	if ns.OpenProfession() == b.skill and Book.ProfessionWindowOpen() then return nil end
	return ns.OpenMacro and ns.OpenMacro(b.skill)
end

function Book.Craft(rec, n, confirmed)
	if not rec then return end
	-- (1.21.2) falta una herramienta o un lugar: se dice cuál (antes no pasaba nada)
	for _, q in ipairs(Book.Requirements(rec)) do
		if not q.met then ns.Print(string.format(L.MSG_MISSING_TOOL, q.name)) return end
	end
	n = math.max(1, n or 1)
	if InCombatLockdown and InCombatLockdown() then return end
	local open = ns.OpenProfession()
	if open ~= rec.skill then
		ns.Print(L.MSG_OPEN_PROFESSION)
		-- (1.21.2) que el próximo clic abra la profesión (el botón seguro se pone encima ya)
		local d = Book.detailRef
		if d and d.openCraft then d.openCraft:Sync() d.openCraftAll:Sync() end
		return
	end
	if ns.Prices.IsEnchant(rec) and ns.Enchant then
		local how = ns.Enchant.Craft(rec)
		if how == "CURSOR" then ns.Print(L.ENCH_HINT_CURSOR2)
		end
		return
	end
	-- antes de crear: aviso si ya lo tienes en el banco (o un alter) o si los materiales están en el banco
	-- ConfirmCraft crea él mismo (al momento si no hay nada que avisar, o al aceptar el aviso):
	-- aquí no se vuelve a crear (antes se lanzaba dos veces y el juego cortaba la cola)
	if ns.Bank and not confirmed then
		ns.Bank.ConfirmCraft(rec, n, function() Book.Craft(rec, n, true) end)
		return
	end
	ns.pendingCraft = { spell = rec.spell, count = n }
	ns.craftQueue = { spell = rec.spell, left = n, t = GetTime and GetTime() or 0 }
	-- primero, el creador del propio juego (su ventana sigue escondida); si no se puede, directo
	if Book.NativeCraft(rec, n) then ns.craftQueue.native = true return end
	ns.SafeCall(C_TradeSkillUI.CraftRecipe, rec.spell, n)
end

-- Fabricar con la ventana de profesiones del juego (escondida): elegir la receta, poner la cantidad y
-- pulsar su botón Crear dentro del mismo clic del jugador. Así la cola la lleva el propio juego.
local function dbgc(...) if ns.debug then ns.Print("[crear] " .. string.format(...)) end end
local nativeCraft
-- ¿Está abierta de verdad la ventana de la profesión del juego (aunque esté escondida por MasterCrafter)?
function Book.ProfessionWindowOpen()
	local pf = _G.ProfessionsFrame or _G.TradeSkillFrame
	if pf and pf.IsShown and pf:IsShown() then return true end
	return false
end

function Book.NativeCraft(rec, n)
	local ok, res = pcall(nativeCraft, rec, n)
	if not ok then dbgc("error: %s", tostring(res)) end
	return ok and res or false
end
nativeCraft = function(rec, n)
	local pf = _G.ProfessionsFrame
	local cp = type(pf) == "table" and pf.CraftingPage
	if type(cp) ~= "table" or not pf:IsShown() then dbgc("sin ventana del juego") return false end
	local info = ns.SafeCall(C_TradeSkillUI.GetRecipeInfo, rec.spell)
	if not info then dbgc("sin info de receta") return false end
	local list = cp.RecipeList
	local form = cp.SchematicForm
	local function chosen()
		local cur = type(form) == "table" and form.GetRecipeInfo and ns.SafeCall(form.GetRecipeInfo, form)
		return cur and ns.Plain(cur.recipeID) == rec.spell, cur
	end
	-- 1) como un clic en la lista del juego (si la receta está a la vista: sin filtros ni búsqueda)
	if type(list) == "table" and list.SelectRecipe then pcall(list.SelectRecipe, list, info, false) end
	-- 2) el aviso que manda la lista al elegir una receta (la página de fabricar lo escucha)
	if not chosen() and EventRegistry and EventRegistry.TriggerEvent then
		pcall(EventRegistry.TriggerEvent, EventRegistry, "ProfessionsRecipeListMixin.Event.OnRecipeSelected", info, list)
	end
	-- 3) la página o el formulario directamente
	if not chosen() and cp.SelectRecipe then pcall(cp.SelectRecipe, cp, info) end
	if not chosen() and type(form) == "table" and form.Init then
		pcall(form.Init, form, info)
		if cp.ValidateControls then pcall(cp.ValidateControls, cp) end
	end
	local ok, cur = chosen()
	if not ok then dbgc("no se pudo elegir la receta (%s)", tostring(cur and cur.recipeID)) return false end
	-- la cantidad: el selector del juego recorta al máximo que calculó antes de elegir la receta,
	-- así que se abre el margen antes de poner el valor (el juego para solo si faltan materiales)
	local box = cp.CreateMultipleInputBox
	if box then
		if box.SetMinMaxValues then pcall(box.SetMinMaxValues, box, 1, math.max(n, 999)) end
		if box.SetValue then pcall(box.SetValue, box, n) end
	end
	local got = box and box.GetValue and ns.SafeCall(box.GetValue, box)
	local btn = cp.CreateButton
	if not btn or not btn.Click or (btn.IsEnabled and not btn:IsEnabled()) then dbgc("botón Crear del juego no disponible") return false end
	-- si el selector no admite la cantidad pedida, «Crear todo» del juego
	local all = cp.CreateAllButton
	if n > 1 and got and got ~= n and all and all.Click and not (all.IsEnabled and not all:IsEnabled()) then
		dbgc("selector=%s, uso Crear todo del juego", tostring(got))
		all:Click()
		return true
	end
	btn:Click()
	dbgc("creador del juego: %d (selector %s)", n, tostring(got))
	return true
end

-- Cola de creación: el contador baja con cada objeto creado. Si el juego no sigue solo con el
-- siguiente, se avisa de cuántos quedan (pulsar Crear de nuevo continúa con el contador ya rebajado).
function Book.OnCrafted(spell)
	local q = ns.craftQueue
	if not q or q.spell ~= spell then return end
	q.left = q.left - 1
	q.t = GetTime and GetTime() or 0
	local d = Book.detailRef
	if d and d.rec and d.rec.spell == spell and d.qtyBox then
		d.qtyBox:SetText(tostring(math.max(1, q.left)))
	end
	if q.left <= 0 then ns.craftQueue = nil end
end
do
	local qev = CreateFrame("Frame")
	Book.queueFrame = qev
	pcall(qev.RegisterUnitEvent, qev, "UNIT_SPELLCAST_SUCCEEDED", "player")
	-- /mcf debug: por qué se corta una cola
	for _, e in ipairs({ "UNIT_SPELLCAST_INTERRUPTED", "UNIT_SPELLCAST_FAILED", "UNIT_SPELLCAST_STOP" }) do
		pcall(qev.RegisterUnitEvent, qev, e, "player")
	end
	for _, e in ipairs({ "UPDATE_TRADESKILL_CAST_STOPPED", "UPDATE_TRADESKILL_CAST_COMPLETE", "TRADE_SKILL_CLOSE" }) do
		pcall(qev.RegisterEvent, qev, e)
	end
	qev:SetScript("OnEvent", function(_, e, a1, _, spellID)
		if ns.debug and ns.craftQueue then
			local ts = C_TradeSkillUI
			local rr = ts and (ns.SafeCall(ts.GetRemainingRecasts) or ns.SafeCall(ts.GetRecipeRepeatCount))
			ns.Print(string.format("[cola] %s quedan=%s recasts=%s", e, tostring(ns.craftQueue.left), tostring(ns.Plain(rr))))
		end
		if e == "UNIT_SPELLCAST_SUCCEEDED" then Book.OnCrafted(ns.Plain(spellID)) end
	end)
end

-------------------------------------------------------------------------------
-- Sustituir la ventana de profesiones: la del juego sigue abierta (mantiene la sesión
-- para poder fabricar) pero invisible, sin ratón y fuera de la pantalla.
-------------------------------------------------------------------------------
-- (local fix) ProfessionsFrame is protected in WoW Forever: in combat an addon may change its alpha, but
-- moving it, clamping it or touching its mouse is blocked (ADDON_ACTION_BLOCKED). So Book.hidden and the
-- alpha change at once, and Book.PlaceGameWindow does the rest, after the fight if there is one.
local function offscreen(pf)
	if InCombatLockdown and InCombatLockdown() then Book.placePending = true return end
	pf:ClearAllPoints()
	pf:SetPoint("TOPRIGHT", UIParent, "BOTTOMLEFT", -4000, -4000)
end

-- Puts the game's window where Book.hidden says: off the screen without a mouse, or back in its place.
-- orig.away: it is off the screen now (it may stay there for a while after Book.hidden turns false).
function Book.PlaceGameWindow()
	local o = Book.orig
	if not o then return end
	if InCombatLockdown and InCombatLockdown() then Book.placePending = true return end
	Book.placePending = nil
	local pf = o.frame
	if Book.hidden then
		o.away = true
		if pf.SetClampedToScreen then pf:SetClampedToScreen(false) end
		pf:EnableMouse(false)
		offscreen(pf)
	elseif o.away then
		o.away = nil
		pf:EnableMouse(true)
		if pf.SetClampedToScreen and o.clamped ~= nil then pf:SetClampedToScreen(o.clamped) end
		-- (reopened during the fight, the game has already placed it: it stays there)
		local _, _, _, x = pf:GetPoint(1)
		if x == nil or x < -3000 then
			pf:ClearAllPoints()
			for _, p in ipairs(o.points) do pf:SetPoint(unpack(p)) end
		end
	end
end
do
	local cf = CreateFrame("Frame")
	cf:RegisterEvent("PLAYER_REGEN_ENABLED")
	cf:SetScript("OnEvent", function() if Book.placePending then Book.PlaceGameWindow() end end)
end

function Book.HideGameWindow()
	local pf = _G.ProfessionsFrame or _G.TradeSkillFrame
	if not pf or not pf:IsShown() then return false end
	-- (still away from before a fight: the place to go back to is already known)
	if not Book.hidden and not (Book.orig and Book.orig.away) then
		local pts = {}
		for i = 1, (pf:GetNumPoints() or 0) do pts[i] = { pf:GetPoint(i) } end
		Book.orig = { frame = pf, points = pts, clamped = pf.IsClampedToScreen and pf:IsClampedToScreen() }
		if not Book.hookedPanels and hooksecurefunc and _G.UpdateUIPanelPositions then
			Book.hookedPanels = true
			hooksecurefunc("UpdateUIPanelPositions", function()
				if Book.hidden and Book.orig and Book.orig.frame:IsShown() then offscreen(Book.orig.frame) end
			end)
		end
	end
	-- (1.16.5) BlizzMove y otros addons que mueven ventanas la devolvían a su sitio guardado: quedaba
	-- invisible pero se podía hacer clic (y salían los tooltips) detrás de MasterCrafter. Mientras está
	-- escondida, cada vez que alguien la coloca vuelve fuera de la pantalla.
	if not Book.hookedSetPoint and hooksecurefunc and pf.SetPoint then
		Book.hookedSetPoint = pf
		local busy
		hooksecurefunc(pf, "SetPoint", function(self)
			if busy or not Book.hidden or not Book.orig or Book.orig.frame ~= self then return end
			busy = true
			offscreen(self)
			busy = false
		end)
	end
	Book.hidden = true
	pf:SetAlpha(0)
	Book.PlaceGameWindow()
	return true
end

function Book.RestoreGameWindow()
	local o = Book.orig
	if not Book.hidden or not o then Book.hidden = false return end
	Book.hidden = false
	o.frame:SetAlpha(1)
	Book.PlaceGameWindow()
end

-- (local fix) Someone else's profession (a link clicked in chat, the guild's crafters) now in the game's
-- window: the game shows it. Opened over yours, the window comes back and MasterCrafter, which was standing
-- in for it, closes without closing it. True when it is someone else's.
function Book.StepAside()
	if not ns.ViewingOther() then return false end
	if Book.hidden then
		Book.RestoreGameWindow()
		if f and f:IsShown() then Book.keepProfession = true f:Hide() Book.keepProfession = nil end
	end
	return true
end

function Book.OnWindowHide()
	-- cerrar MasterCrafter cierra también la profesión que sustituye
	if Book.keepProfession then return end
	if Book.hidden and Book.orig then
		local pf = Book.orig.frame
		if pf and pf:IsShown() then
			if HideUIPanel then HideUIPanel(pf) else pf:Hide() end
		end
	end
end

-------------------------------------------------------------------------------
-- Enlaces con el resto del addon
-------------------------------------------------------------------------------
for _, e in ipairs({ "SHOPPING", "DATA", "PRICES", "BAGS", "TRACKED", "SCAN_STEP", "SCAN_DONE", "AH_SHOW", "AH_CLOSE", "ITEMINFO" }) do
	ns.On(e, function()
		if f and f:IsShown() then
			if e == "ITEMINFO" or e == "PRICES" or e == "SCAN_STEP" then
				if not Book.pending then
					Book.pending = true
					C_Timer.After(0.3, function() Book.pending = false Book.Refresh() end)
				end
			else
				Book.Refresh()
			end
		end
	end)
end
ns.On("SETTINGS", function() if f then f:Reskin2() Book.Refresh() end end)
-- Profesión elegida desde la página "libro" de la ventana del juego (no siempre llega TRADE_SKILL_SHOW)
-- (1.22.2) Si la profesión abierta en el juego cambia (la abres desde el libro, el icono, una pestaña…),
-- MasterCrafter pasa a esa profesión. Se mira en cada aviso del juego y otra vez un poco después,
-- porque a veces avisa antes de tener los datos de la nueva.
function Book.FollowGame()
	local cur = ns.OpenProfession()
	if not cur or not Book.ProfessionWindowOpen() then return end
	if not Book.Following(cur) then return end
	if cur == Book.lastOpen then return end
	Book.lastOpen = cur
	if not (f and f:IsShown()) or not ns.P.general.replaceProfessions or ns.useBlizzard then return end
	if state.skill ~= cur then
		state.skill, state.selected, state.offset = cur, Book.WantedRecipe(cur), 0
		if ns.CRAFT_SPELL[cur] then ns.SetGatherView(cur, "CRAFT") end
		state.page = "BOOK"
		Book.Refresh()
	end
end
for _, ev2 in ipairs({ "PROFESSION_SHOW", "PROFESSION_UPDATE" }) do
	ns.On(ev2, function()
		Book.FollowGame()
		if C_Timer then
			C_Timer.After(0.3, Book.FollowGame)
			C_Timer.After(1, Book.FollowGame)
		end
	end)
end
ns.On("PROFESSION_CLOSE", function() Book.lastOpen = nil end)

ns.On("PROFESSION_UPDATE", function()
	if Book.StepAside() then return end   -- (local fix) a link opened over your profession's hidden window
	if not ns.P.general.replaceProfessions or Book.hidden then return end
	local pf = _G.ProfessionsFrame
	if not pf or not pf:IsShown() then return end
	if pf.BookPage and pf.BookPage:IsShown() then return end
	if ns.OpenProfession() then ns.Fire("PROFESSION_SHOW") end
end)

-- Textura de la barra de rango de la ventana de fabricar del juego (la de cada profesión): se guarda
-- para usarla en la cabecera
-- Barras del libro de profesiones del juego (tecla K): cada una con su textura fija. Se copian al
-- abrir ese libro, emparejando cada barra con su profesión por el texto «Profesión r/m» que lleva.
local function texOf(t)
	if type(t) ~= "table" then return nil end
	local a = t.GetAtlas and ns.SafeCall(t.GetAtlas, t)
	if a and a ~= "" then return a, true end
	local f = t.GetTexture and ns.SafeCall(t.GetTexture, t)
	if f then return f, false end
end
local function barText(sb)
	for _, r in ipairs({ ns.SafeCall(sb.GetRegions, sb) }) do
		if type(r) == "table" and r.GetObjectType and ns.SafeCall(r.GetObjectType, r) == "FontString" then
			local t = ns.SafeCall(r.GetText, r)
			if t and t ~= "" then return t end
		end
	end
	for _, k in ipairs({ "rankText", "RankText", "text", "Text" }) do
		local r = sb[k]
		if type(r) == "table" and r.GetText then local t = ns.SafeCall(r.GetText, r) if t and t ~= "" then return t end end
	end
end
function Book.CaptureBookBars()
	local n = 0
	-- el aspecto completo de la barra del juego (igual para todas las profesiones)
	for _, name in ipairs({ "PrimaryProfession1", "PrimaryProfession2", "SecondaryProfession1" }) do
		local fr = _G[name]
		local sb = type(fr) == "table" and (fr.statusBar or fr.StatusBar or fr.rankBar)
		local ok, look = pcall(W.SnapshotBar, sb)
		if not ok then look = nil end
		if look then ns.db.barLook = look n = n + 1 break end
	end
	for _, name in ipairs({ "PrimaryProfession1", "PrimaryProfession2", "SecondaryProfession1", "SecondaryProfession2",
		"SecondaryProfession3", "SecondaryProfession4" }) do
		local fr = _G[name]
		local sb = type(fr) == "table" and (fr.statusBar or fr.StatusBar or fr.rankBar)
		if type(sb) == "table" and sb.GetStatusBarTexture then
			local txt = barText(sb) or ""
			for _, skill in ipairs(ns.ALL_PROFESSIONS) do
				local pn = ns.ProfessionName(skill)
				if pn and pn ~= "" and txt:find(pn, 1, true) then
					local fill, isAtlas = texOf(sb:GetStatusBarTexture())
					if fill then
						local bg, bgAtlas = texOf(sb.Background or sb.bg or sb.BG)
						ns.db.barArt = ns.db.barArt or {}
						ns.db.barArt[skill] = { fill = fill, atlas = isAtlas, bg = bg, bgAtlas = bgAtlas, src = "book" }
						n = n + 1
					end
					break
				end
			end
		end
	end
	if n > 0 and f and f:IsShown() then Book.Refresh() end
	return n
end
local function hookBook()
	local pb = _G.ProfessionsBookFrame
	if not pb or pb.mcfBars then return end
	pb.mcfBars = true
	pb:HookScript("OnShow", function() if C_Timer then C_Timer.After(0.3, Book.CaptureBookBars) else Book.CaptureBookBars() end end)
	pb:HookScript("OnShow", function(self) Book.OnClassicBookShow(self) end)
	if pb:IsShown() then Book.CaptureBookBars() end
end
Book.HookBookBars = hookBook

function Book.CaptureBarArt(skill)
	if not skill then return end
	-- la de la ventana de fabricar es animada (varios fotogramas): solo si aún no hay la del libro
	local old = ns.db.barArt and ns.db.barArt[skill]
	if old and old.src == "book" then return end
	do return end
	local pf = _G.ProfessionsFrame
	local cp = type(pf) == "table" and pf.CraftingPage
	local rb = type(cp) == "table" and cp.RankBar
	if type(rb) ~= "table" then return end
	local fill = rb.Fill or rb.Bar or (rb.GetStatusBarTexture and rb:GetStatusBarTexture())
	if type(fill) == "table" and fill.GetTexture == nil and fill.GetStatusBarTexture then fill = fill:GetStatusBarTexture() end
	if type(fill) ~= "table" then return end
	local art = {}
	local a = fill.GetAtlas and ns.SafeCall(fill.GetAtlas, fill)
	if a and a ~= "" then art.fill, art.atlas = a, true
	else
		local t = fill.GetTexture and ns.SafeCall(fill.GetTexture, fill)
		if t then art.fill = t end
	end
	local bg = rb.Background or rb.BG
	if type(bg) == "table" then
		local ba = bg.GetAtlas and ns.SafeCall(bg.GetAtlas, bg)
		if ba and ba ~= "" then art.bg, art.bgAtlas = ba, true
		else art.bg = bg.GetTexture and ns.SafeCall(bg.GetTexture, bg) or nil end
	end
	if art.fill then
		ns.db.barArt = ns.db.barArt or {}
		ns.db.barArt[skill] = art
		if f and f:IsShown() then Book.Refresh() end
	end
end

-- La ventana de profesiones del juego se esconde en cuanto se muestra (no un instante después)
local hookedPF
local function hookGameWindow()
	local pf = _G.ProfessionsFrame
	if hookedPF or not pf or not pf.HookScript then return end
	hookedPF = true
	addBackButton(pf)
	pf:HookScript("OnShow", function(self) Book.OnGameWindowShow(self) end)
	-- al cerrarse, vuelve a su sitio (la próxima vez que se abra con K, se ve)
	pf:HookScript("OnHide", function() if Book.hidden then Book.RestoreGameWindow() end end)
end
-- (1.9.10) la tecla K abre esta misma ventana en su página «libro»: esa no se esconde (antes se
-- quedaba invisible: sonaba al abrirse pero no se veía)
function Book.IsBookPage(pf)
	return (pf.BookPage and pf.BookPage.IsShown and pf.BookPage:IsShown())
		or (not ns.OpenProfession() and not ns.ViewingOther())   -- (local fix) a linked profession is no book
end
function Book.OnGameWindowShow(self)
	local isBook = Book.IsBookPage
	if Book.StepAside() then return end   -- (local fix) someone else's profession: the game shows it
	do
		if isBook(self) then
			if Book.hidden then Book.RestoreGameWindow() end
			Book.OnGameBookShow(self)   -- (local fix)
			return
		end
		if ns.P.general.replaceProfessions and not Book.keepProfession and not ns.useBlizzard then
			Book.HideGameWindow()
			local sk = ns.OpenProfession()
			if sk and C_Timer then C_Timer.After(0.3, function() Book.CaptureBarArt(sk) end) end
			-- por si la página «libro» se elige justo después de mostrarse
			if C_Timer then C_Timer.After(0, function()
				if self:IsShown() and Book.hidden and self.BookPage and self.BookPage.IsShown and self.BookPage:IsShown() then
					Book.RestoreGameWindow()
				end
			end) end
		end
	end
end
Book.HookGameWindow = hookGameWindow
do
	local lf = CreateFrame("Frame")
	lf:RegisterEvent("ADDON_LOADED")
	lf:SetScript("OnEvent", function(_, _, name)
		if name == "Blizzard_Professions" then hookGameWindow() end
		if name == "Blizzard_ProfessionsBook" then addBackButton(_G.ProfessionsBookFrame) hookBook() end
	end)
end

-- (local fix) also the game's profession window: when another addon loaded it before MasterCrafter, its
-- ADDON_LOADED came too early and K was not caught until a profession had been opened
ns.On("LOGIN", function() hookBook() hookGameWindow() end)

ns.On("PROFESSION_SHOW", function()
	if Book.StepAside() then return end   -- (local fix) someone else's profession: the game shows it
	local skill = ns.OpenProfession()
	-- (1.21.2) el juego a veces avisa antes de cambiar de profesión: se vuelve a mirar al momento
	if C_Timer then
		C_Timer.After(0.4, function()
			local s2 = ns.OpenProfession()
			-- (1.21.2) profesión que MasterCrafter no lleva (p. ej. Venenos del pícaro): se devuelve al juego
			if not s2 and Book.hidden and Book.ProfessionWindowOpen() then
				Book.RestoreGameWindow()
				if f and f:IsShown() then Book.keepProfession = true f:Hide() Book.keepProfession = nil end
				return
			end
			if s2 and Book.Following(s2) and s2 ~= state.skill and f and f:IsShown() and ns.P.general.replaceProfessions and not ns.useBlizzard then
				state.skill, state.selected, state.offset = s2, Book.WantedRecipe(s2), 0
				state.page = "BOOK"
				Book.Refresh()
			end
		end)
	end
	if not skill then return end
	hookGameWindow()
	if C_Timer then C_Timer.After(0.3, function() Book.CaptureBarArt(ns.OpenProfession()) end) end
	if ns.useBlizzard then return end   -- elegiste la interfaz clásica
	if ns.P.general.replaceProfessions then
		Book.Show(Book.Following(skill))
		Book.HideGameWindow()
		-- por si la ventana del juego se abre justo después del evento: se vuelve a esconder
		local function try(n)
			if not Book.HideGameWindow() and n > 0 then C_Timer.After(0.1, function() try(n - 1) end) end
		end
		C_Timer.After(0, function() try(10) end)
		return
	end
	if not ns.P.general.openWithProfession then return end
	Book.Show(skill)
	local pf = _G.ProfessionsFrame or _G.TradeSkillFrame
	if pf and pf:IsShown() then
		f:ClearAllPoints()
		f:SetPoint("TOPLEFT", pf, "TOPRIGHT", 4, 0)
	end
end)
ns.On("PROFESSION_CLOSE", function()
	if Book.hidden then
		Book.RestoreGameWindow()
		if f and f:IsShown() then f:Hide() end
		return
	end
	if f and ns.P.general.openWithProfession and f:IsShown() then
		local pf = _G.ProfessionsFrame or _G.TradeSkillFrame
		local _, rel = f:GetPoint(1)
		if rel == pf then f:Hide() end
	end
end)
ns.On("AH_SHOW", function()
	if next(ns.db.tracked) then ns.Print(L.MSG_TRACKED_AH) end
end)
