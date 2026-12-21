-- MasterCrafter Forever · Libranzas del artesano (1.16): la facción de comercio de tu bando
-- (Autoridad Comercial de Azeroth / Suministros y Logística de Durotar) con su barra de reputación.
-- Izquierda: todas las libranzas con el precio en subasta de la libranza y del entregable, dónde se
-- entregan (zona + botón de mapa) y botón para añadir las dos cosas a la lista de la compra; abajo,
-- escanear libranzas en la subasta. Derecha: los entregables que fabricas tú (por profesión) con su
-- margen, y las recompensas de la facción para tus profesiones (o la que elijas).
local ADDON, ns = ...
local L, W = ns.L, ns.W
local V = {}
ns.WritView = V

local MUTED = { 0.58, 0.62, 0.7 }
local ROW_H, CRAFT_H, REW_H = 40, 24, 22
local ICON_MAP = "Interface\\ICONS\\INV_Misc_Map_01"
local ICON_CART = "Interface\\ICONS\\INV_Misc_Bag_10"
local ICON_BOOK = "Interface\\ICONS\\INV_Misc_Book_09"
local ICON_REWARDS = "Interface\\ICONS\\INV_Misc_Ribbon_01"   -- (1.17) botón «Recompensas»
local RANK_REP = { 75, 125, 200 }
V.ICON = "Interface\\ICONS\\INV_Misc_Note_02"   -- icono de las libranzas del artesano (pestaña y cabecera)

local ui
local state = { search = "", rewards = "MINE" }

-------------------------------------------------------------------------------
-- Datos
-------------------------------------------------------------------------------
local function side()
	local s = ns.SafeCall(UnitFactionGroup, "player")
	return s == "Horde" and "Horde" or "Alliance"
end
function V.FactionID() return (ns.WRIT_FACTION or {})[side()] or 2586 end

-- nombre, nivel (1..8), valor dentro del nivel, tamaño del nivel
function V.Reputation()
	local id = V.FactionID()
	local fallback = side() == "Horde" and L.WRIT_FAC_H or L.WRIT_FAC_A
	local d = ns.SafeCall(C_Reputation and C_Reputation.GetFactionDataByID, id)
	if type(d) == "table" and d.name then
		local st = tonumber(ns.Plain(d.reaction)) or 4
		local cur = tonumber(ns.Plain(d.currentStanding)) or 0
		local lo = tonumber(ns.Plain(d.currentReactionThreshold)) or 0
		local hi = tonumber(ns.Plain(d.nextReactionThreshold)) or lo
		return d.name, st, math.max(0, cur - lo), math.max(0, hi - lo)
	end
	if GetFactionInfoByID then
		local ok, name, _, st, lo, hi, val = pcall(GetFactionInfoByID, id)
		if ok and name then return name, st or 4, (val or 0) - (lo or 0), (hi or 0) - (lo or 0) end
	end
	return fallback, nil, 0, 0
end
local function standingName(st) return st and (_G["FACTION_STANDING_LABEL" .. st] or tostring(st)) or "?" end

local function shortName(id)
	local n = W.ItemName(id)
	if not n then return nil end
	return n:match("^[^:]+:%s*(.+)$") or n
end

local function unitPrice(id) return ns.Prices.AH(id) or ns.Prices.BuyPrice(id) end
-- (1.16.6) Coste total: la libranza + lo que pide (nil si falta algún precio)
function V.Total(w)
	local t = unitPrice(w.w)
	if not t then return nil end
	for _, d in ipairs(w.d or {}) do
		local p = unitPrice(d[1])
		if not p then return nil end
		t = t + p * (d[2] or 1)
	end
	return t
end

-- Orden: DEFAULT (rango y nombre) · REP_DESC / REP_ASC (reputación) · COST_ASC / COST_DESC (coste total)
function V.SortMode() return ns.P.general.writSort or "DEFAULT" end
local sorted
local function writList()
	if not sorted then
		sorted = {}
		for q, w in pairs(ns.Writs or {}) do w.q = q sorted[#sorted + 1] = w end
	end
	local mode = V.SortMode()
	local cost = {}
	if mode == "COST_ASC" or mode == "COST_DESC" then
		for _, w in ipairs(sorted) do cost[w] = V.Total(w) end
	end
	local function byName(a, b)
		local na, nb = shortName(a.w) or "", shortName(b.w) or ""
		if na ~= nb then return na < nb end
		return a.q < b.q
	end
	table.sort(sorted, function(a, b)
		if mode == "REP_DESC" or mode == "REP_ASC" then
			local ra, rb = a.rep or RANK_REP[a.r] or 0, b.rep or RANK_REP[b.r] or 0
			if ra ~= rb then if mode == "REP_DESC" then return ra > rb end return ra < rb end
			return byName(a, b)
		elseif mode == "COST_ASC" or mode == "COST_DESC" then
			local ca, cb = cost[a], cost[b]
			if (ca == nil) ~= (cb == nil) then return ca ~= nil end   -- sin precio, al final
			if ca and ca ~= cb then if mode == "COST_ASC" then return ca < cb end return ca > cb end
			return byName(a, b)
		end
		if a.r ~= b.r then return a.r < b.r end
		return byName(a, b)
	end)
	return sorted
end
V.List = writList

function V.ZoneName(w)
	if not w.m then return nil end
	local info = ns.SafeCall(C_Map and C_Map.GetMapInfo, w.m)
	return info and info.name or nil
end

-- Entregables que fabricas tú: { {skill, spell, rec, item, n, profit, writ}, ... } por profesión y nombre
function V.Craftables(onlyKnown)
	local out, seen = {}, {}
	for _, w in ipairs(writList()) do
		for _, d in ipairs(w.d or {}) do
			for _, spell in ipairs(ns.ProductRecipes[d[1]] or {}) do
				if not seen[spell] and (not onlyKnown or ns.IsKnown(spell)) then
					local rec = ns.GetRecipe(spell)
					if rec and not ns.HideSeason(rec) then
						seen[spell] = true
						local bd = ns.Prices.Breakdown(rec)
						out[#out + 1] = { skill = rec.skill, spell = spell, rec = rec, item = d[1], n = d[2], profit = bd and bd.profit, writ = w }
					end
				end
			end
		end
	end
	table.sort(out, function(a, b)
		if a.skill ~= b.skill then return ns.ProfessionName(a.skill) < ns.ProfessionName(b.skill) end
		return W.SpellName(a.spell) < W.SpellName(b.spell)
	end)
	return out
end

-- Recompensas de la facción: { [profesión] = { {spell, rec, standing, favor}, ... } }
local rewards
function V.Rewards()
	if not rewards then
		rewards = {}
		for spell, s in pairs(ns.Sources or {}) do
			if s.p and (s.p[1] == 2586 or s.p[1] == 2587) then
				local skill = ns.SpellSkill[spell]
				local rec = skill and ns.GetRecipe(spell)
				if rec then
					rewards[skill] = rewards[skill] or {}
					table.insert(rewards[skill], { spell = spell, rec = rec, standing = s.p[2], favor = s.m, item = s.i })
				end
			end
		end
		for _, t in pairs(rewards) do
			table.sort(t, function(a, b)
				if a.standing ~= b.standing then return a.standing < b.standing end
				return (a.rec.req or 0) < (b.rec.req or 0)
			end)
		end
	end
	return rewards
end

function V.AllIDs()
	local ids, seen = {}, {}
	local function add(id) if id and not seen[id] then seen[id] = true ids[#ids + 1] = id end end
	for _, w in ipairs(writList()) do
		add(w.w)
		for _, d in ipairs(w.d or {}) do add(d[1]) end
	end
	-- (1.17) cajones saqueados y sus lotes
	for id, c in pairs(ns.Crates or {}) do
		add(id)
		for _, b in ipairs(c.b) do add(b[1]) end
	end
	return ids
end

function V.ScanCrates()
	if not ns.Prices.IsAHOpen() then ns.Print(L.MSG_OPEN_AH) return false end
	local ids, seen = {}, {}
	for id, c in pairs(ns.Crates or {}) do
		if not seen[id] then seen[id] = true ids[#ids + 1] = id end
		for _, b in ipairs(c.b) do if not seen[b[1]] then seen[b[1]] = true ids[#ids + 1] = b[1] end end
	end
	ns.Prices.QueueItems(ids)
	ns.Prices.Start()
	return true
end

function V.Scan()
	if not ns.Prices.IsAHOpen() then ns.Print(L.MSG_OPEN_AH) return false end
	ns.Prices.QueueItems(V.AllIDs())
	ns.Prices.Start()
	return true
end

-- (1.17.12) Mayús + clic: enlace del objeto al chat
local function shiftLink(id)
	if not id then return false end
	if (IsModifiedClick and IsModifiedClick("CHATLINK")) or (IsShiftKeyDown and IsShiftKeyDown()) then
		ns.Book.InsertLink(ns.Book.ItemLink(id))
		return true
	end
	return false
end
V.ShiftLink = shiftLink

local function price(id)
	local p = ns.Prices.AH(id) or ns.Prices.BuyPrice(id)
	return p and ns.Coins(p, false, true, true) or (ns.MC() .. "?|r")
end

-------------------------------------------------------------------------------
-- Piezas
-------------------------------------------------------------------------------
local function card(parent)
	local c = CreateFrame("Frame", nil, parent, "BackdropTemplate")
	W.Backdrop(c, "inset")
	c.title = W.Text(c, 12, MUTED[1], MUTED[2], MUTED[3])
	c.title:SetPoint("TOPLEFT", 12, -9)
	return c
end

-- caja con desplazamiento
local function scroller(parent)
	local sf = CreateFrame("ScrollFrame", nil, parent)
	local c = CreateFrame("Frame", nil, sf)
	c:SetSize(10, 10)
	sf:SetScrollChild(c)
	sf:EnableMouseWheel(true)
	sf:SetScript("OnMouseWheel", function(self, delta)
		local max = math.max(0, c:GetHeight() - (self:GetHeight() or 0))
		self:SetVerticalScroll(math.max(0, math.min(max, (self:GetVerticalScroll() or 0) - delta * 40)))
	end)
	sf:SetScript("OnSizeChanged", function(self, w) c:SetWidth(math.max(10, (w or 10) - 12)) end)
	sf.child = c
	sf.bar = W.ScrollFor(sf, c, parent)
	return sf
end
local function fitScroll(sf, h)
	sf.child:SetHeight(math.max(10, h))
	local max = math.max(0, h - (sf:GetHeight() or 0))
	if (sf:GetVerticalScroll() or 0) > max then sf:SetVerticalScroll(max) end
end

-- botón de mapa (1.16.9: sin la X roja)
local function mapButton(parent, onClick)
	local b = W.IconButton(parent, ICON_MAP, 18, onClick, L.WRIT_MAP_TIP)
	return b
end

local function writRow(parent)
	local r = CreateFrame("Frame", nil, parent)
	r:SetHeight(ROW_H)
	r:EnableMouse(true)
	r.hl = r:CreateTexture(nil, "BACKGROUND")
	r.hl:SetAllPoints()
	r.hl:SetTexture(W.WHITE)
	r.hl:SetVertexColor(1, 1, 1, 0.04)
	r.hl:Hide()
	r.icon = r:CreateTexture(nil, "ARTWORK")
	r.icon:SetSize(28, 28)
	r.icon:SetPoint("LEFT", 4, 0)
	r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	r.cart = W.IconButton(r, ICON_CART, 18, function(self)
		local w = self:GetParent().w
		if not w then return end
		ns.Shopping.AddWrit(w.q)   -- (1.18.3) la libranza con su objeto debajo
		ns.Print(string.format(L.WRIT_ADDED, shortName(w.w) or ("#" .. w.w)))
	end, L.WRIT_CART_TIP)
	r.cart:SetPoint("RIGHT", -2, 0)
	r.map = mapButton(r, function(self)
		local w = self:GetParent().w
		if w and w.m then ns.ShowOnMap(w.npc, nil, w.nn and (ns.NpcName(w.npc) or w.nn) or nil, w.m, w.x, w.y) end
	end)
	r.map:SetPoint("RIGHT", r.cart, "LEFT", -2, 0)
	r.zone = W.Text(r, 11, MUTED[1], MUTED[2], MUTED[3])
	r.zone:SetPoint("RIGHT", r.map, "LEFT", -4, 0)
	r.zone:SetJustifyH("RIGHT")
	r.zone:SetWidth(1)   -- (1.16.8) sin el nombre de la zona: basta el botón de mapa (y el tooltip)
	r.zone:SetWordWrap(false)
	r.name = W.Text(r, 12)
	-- reputación que da: «+200 rep.» en verde y pequeño, junto al nombre
	r.rep = W.Text(r, 10, 0.25, 0.86, 0.35)
	r.rep:SetPoint("TOP", r.icon, "TOP", 0, -2)
	r.rep:SetPoint("RIGHT", r.zone, "LEFT", -6, 0)
	r.rep:SetJustifyH("RIGHT")
	r.name:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 8, -1)
	r.name:SetPoint("RIGHT", r.rep, "LEFT", -6, 0)
	r.name:SetWordWrap(false)
	r.sub = W.Text(r, 10, MUTED[1], MUTED[2], MUTED[3])
	r.sub:SetPoint("BOTTOMLEFT", r.icon, "BOTTOMRIGHT", 8, 1)
	r.sub:SetPoint("RIGHT", r.zone, "LEFT", -6, 0)
	r.sub:SetWordWrap(false)
	r:SetScript("OnEnter", function(self)
		self.hl:Show()
		if not self.w then return end
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		pcall(GameTooltip.SetItemByID, GameTooltip, self.w.w)
		GameTooltip:AddLine(" ")
		for _, d in ipairs(self.w.d or {}) do
			GameTooltip:AddDoubleLine((W.ItemName(d[1]) or ("#" .. d[1])) .. " ×" .. d[2], price(d[1]), 1, 1, 1, 1, 1, 1)
		end
		local tot = V.Total(self.w)
		GameTooltip:AddDoubleLine(L.WRIT_TOTAL, tot and ns.Coins(tot, false, true, true) or "?", 1, 0.82, 0, 1, 1, 1)
		if self.w.nn then GameTooltip:AddLine(string.format(L.WRIT_TURNIN, ns.NpcName(self.w.npc) or self.w.nn, V.ZoneName(self.w) or "?"), 0.6, 0.8, 1, true) end
		GameTooltip:Show()
	end)
	r:SetScript("OnLeave", function(self) self.hl:Hide() GameTooltip:Hide() end)
	r:SetScript("OnMouseUp", function(self) if self.w then shiftLink(self.w.w) end end)
	return r
end

local function craftRow(parent)
	local r = CreateFrame("Frame", nil, parent)
	r:SetHeight(CRAFT_H)
	r:EnableMouse(true)
	r.icon = r:CreateTexture(nil, "ARTWORK")
	r.icon:SetSize(18, 18)
	r.icon:SetPoint("LEFT", 4, 0)
	r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	r.book = W.IconButton(r, ICON_BOOK, 16, function(self)
		local e = self:GetParent().e
		if e then ns.Book.Select(e.spell) ns.Book.SetPage("BOOK") end
	end, L.WRIT_RECIPE_TIP)
	-- (local fix) the click also opens the recipe's profession in the game, so Create crafts at once
	if ns.Book.OpenOver then r.book.openOver = ns.Book.OpenOver(r.book, function() return r.e and r.e.spell end) end
	r.book:SetPoint("RIGHT", -2, 0)
	r.cart = W.IconButton(r, ICON_CART, 16, function(self)
		local e = self:GetParent().e
		if not e then return end
		local per = math.max(1, e.rec.qty or 1)
		ns.Shopping.Set(e.spell, (ns.Shopping.Quantity(e.spell) or 0) + math.ceil(e.n / per))
		ns.Print(string.format(L.WRIT_ADDED, W.SpellName(e.spell)))
	end, L.WRIT_CRAFT_CART_TIP)
	r.cart:SetPoint("RIGHT", r.book, "LEFT", -2, 0)
	-- (1.16.2) la libranza que pide este objeto, a la lista de la compra (junto a la bolsa)
	r.writ = W.IconButton(r, V.ICON, 16, function(self)
		local e = self:GetParent().e
		if not (e and e.writ) then return end
		ns.Shopping.AddWrit(e.writ.q)
		ns.Print(string.format(L.WRIT_ADDED, shortName(e.writ.w) or W.ItemName(e.writ.w) or ("#" .. e.writ.w)))
	end, L.WRIT_WRIT_CART_TIP)
	r.writ:SetPoint("RIGHT", r.cart, "LEFT", -2, 0)
	r.margin = W.Text(r, 11)
	r.margin:SetPoint("RIGHT", r.writ, "LEFT", -6, 0)
	r.margin:SetJustifyH("RIGHT")
	r.margin:SetWidth(84)
	r.name = W.Text(r, 12)
	r.name:SetPoint("LEFT", r.icon, "RIGHT", 6, 0)
	r.name:SetPoint("RIGHT", r.margin, "LEFT", -6, 0)
	r.name:SetWordWrap(false)
	r:SetScript("OnEnter", function(self)
		if not self.e then return end
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		pcall(GameTooltip.SetItemByID, GameTooltip, self.e.item)
		GameTooltip:AddLine(" ")
		GameTooltip:AddLine(L.WRIT_MARGIN_TIP, 0.6, 0.6, 0.6, true)
		GameTooltip:Show()
	end)
	r:SetScript("OnLeave", function() GameTooltip:Hide() end)
	r:SetScript("OnMouseUp", function(self) if self.e then shiftLink(self.e.item) end end)
	return r
end

local function header(parent)
	local h = W.Text(parent, 12, 1, 0.82, 0)
	return h
end

local function rewardRow(parent)
	local r = CreateFrame("Button", nil, parent)
	r:SetHeight(REW_H)
	-- (1.16.7) dos iconos, cada uno con su tooltip: la receta (lo que vende la facción) y el objeto que fabrica
	local function iconBtn(kind)
		local b = CreateFrame("Button", nil, r)
		b:SetSize(16, 16)
		b.tex = b:CreateTexture(nil, "ARTWORK")
		b.tex:SetAllPoints()
		b.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
		b:SetScript("OnClick", function() r:Click() end)
		b:SetScript("OnEnter", function(self)
			local e = r.e
			if not e then return end
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			if kind == "RECIPE" then
				if e.item then pcall(GameTooltip.SetItemByID, GameTooltip, e.item) else pcall(GameTooltip.SetSpellByID, GameTooltip, e.spell) end
				GameTooltip:AddLine(" ")
				GameTooltip:AddLine(L.WRIT_REWARD_TIP, 0.6, 0.6, 0.6, true)
			elseif e.rec.product then
				pcall(GameTooltip.SetItemByID, GameTooltip, e.rec.product)
			else
				pcall(GameTooltip.SetSpellByID, GameTooltip, e.spell)
			end
			GameTooltip:Show()
		end)
		b:SetScript("OnLeave", function() GameTooltip:Hide() end)
		return b
	end
	r.recipe = iconBtn("RECIPE")
	r.recipe:SetPoint("LEFT", 4, 0)
	r.prod = iconBtn("ITEM")
	r.prod:SetPoint("LEFT", r.recipe, "RIGHT", 3, 0)
	r.icon = r.prod.tex
	r.right = W.Text(r, 11)
	r.right:SetPoint("RIGHT", -4, 0)
	r.right:SetJustifyH("RIGHT")
	r.name = W.Text(r, 12)
	r.name:SetPoint("LEFT", r.prod, "RIGHT", 6, 0)
	r.name:SetPoint("RIGHT", r.right, "LEFT", -6, 0)
	r.name:SetWordWrap(false)
	r:SetScript("OnClick", function(self) if self.e then ns.Book.Select(self.e.spell) ns.Book.SetPage("BOOK") end end)
	r:SetScript("OnEnter", function(self)
		if not self.e then return end
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		-- (1.16.10) el nombre enseña el objeto que se fabrica (la receta, en su icono)
		if self.e.rec.product then pcall(GameTooltip.SetItemByID, GameTooltip, self.e.rec.product)
		else pcall(GameTooltip.SetSpellByID, GameTooltip, self.e.spell) end
		GameTooltip:Show()
	end)
	r:SetScript("OnLeave", function() GameTooltip:Hide() end)
	return r
end

-------------------------------------------------------------------------------
-- Página
-------------------------------------------------------------------------------
local function build(parent)
	ui = CreateFrame("Frame", nil, parent)
	ui:SetPoint("TOPLEFT", 18, -52)
	ui:SetPoint("BOTTOMRIGHT", -18, 36)
	-- cabecera: facción y reputación
	ui.facIcon = ui:CreateTexture(nil, "ARTWORK")
	ui.facIcon:SetSize(32, 32)
	ui.facIcon:SetPoint("TOPLEFT", 0, 0)
	ui.facIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	ui.facName = W.Text(ui, 15, 1, 0.82, 0)
	ui.facName:SetPoint("LEFT", ui.facIcon, "RIGHT", 10, 0)
	ui.rep = CreateFrame("StatusBar", nil, ui, "BackdropTemplate")
	ui.rep:SetHeight(16)
	ui.rep:SetPoint("LEFT", ui.facName, "RIGHT", 14, 0)
	-- (1.17) botón «Recompensas» a la derecha de la barra: abre su propia ventana
	ui.rewBtn = W.Button(ui, L.WRIT_REWARDS_BTN, 150, 24, function() V.ToggleRewards() end)
	ui.rewBtn:SetPoint("RIGHT", ui, "RIGHT", 0, 0)
	ui.rewBtn:SetPoint("TOP", ui.facIcon, "TOP", 0, -4)
	ui.rewBtn.tip = L.WRIT_REWARDS_BTN_TIP
	ui.rewBtn.icon = ui.rewBtn:CreateTexture(nil, "ARTWORK")
	ui.rewBtn.icon:SetSize(16, 16)
	ui.rewBtn.icon:SetTexture(ICON_REWARDS)
	ui.rewBtn.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	ui.rewBtn.icon:SetPoint("LEFT", 8, 0)
	ui.rewBtn.text:ClearAllPoints()
	ui.rewBtn.text:SetPoint("LEFT", ui.rewBtn.icon, "RIGHT", 6, 0)
	ui.rep:SetPoint("RIGHT", ui.rewBtn, "LEFT", -12, 0)
	ui.rep:SetPoint("TOP", ui.facIcon, "TOP", 0, -8)
	ui.rep:SetMinMaxValues(0, 1)
	ui.rep.bg = ui.rep:CreateTexture(nil, "BACKGROUND")
	ui.rep.bg:SetAllPoints()
	ui.rep.bg:SetTexture(W.WHITE)
	ui.rep.bg:SetVertexColor(0, 0, 0, 0.45)
	ui.rep.text = W.Text(ui.rep, 11, 1, 1, 1)
	ui.rep.text:SetPoint("CENTER")
	if W.Outlined then W.Outlined(ui.rep.text) end

	-- izquierda: libranzas
	ui.left = card(ui)
	ui.left:SetPoint("TOPLEFT", 0, -44)
	ui.left:SetPoint("BOTTOMLEFT", 0, 0)
	ui.left:SetWidth(452)
	ui.search = W.Edit(ui.left, 130, 20)
	ui.search:SetPoint("TOPRIGHT", -10, -6)
	-- (1.16.6) ordenar: reputación o coste total (libranza + entregable)
	ui.sort = W.Dropdown(ui.left, 140, {
		{ value = "DEFAULT", label = L.WRIT_SORT_DEFAULT },
		{ value = "REP_DESC", label = L.WRIT_SORT_REP_DESC },
		{ value = "REP_ASC", label = L.WRIT_SORT_REP_ASC },
		{ value = "COST_ASC", label = L.WRIT_SORT_COST_ASC },
		{ value = "COST_DESC", label = L.WRIT_SORT_COST_DESC },
	}, function() return V.SortMode() end, function(v) ns.P.general.writSort = v V.Refresh() end)
	ui.sort:SetPoint("RIGHT", ui.search, "LEFT", -6, 0)
	ui.sort.tip = L.WRIT_SORT_TIP
	ui.search.ph = W.Text(ui.search, 11, 0.5, 0.5, 0.5)
	ui.search.ph:SetPoint("LEFT", 6, 0)
	ui.search.ph:SetText(L.SEARCH)
	ui.search:SetScript("OnTextChanged", function(self)
		state.search = (self:GetText() or ""):lower()
		self.ph:SetShown(state.search == "")
		V.Refresh()
	end)
	ui.scan = W.Button(ui.left, L.WRIT_SCAN, 220, 22, function() V.Scan() end)
	ui.scan:SetPoint("BOTTOMRIGHT", -10, 8)   -- (local fix) on the right: the filter below goes on the left
	ui.scan.tip = L.WRIT_SCAN_TIP
	-- (local fix) filter «On the auction house»: only the writs the last scan found for sale (a day at most)
	ui.onAH = W.Button(ui.left, L.WRIT_ON_AH, 150, 22, function()
		ns.P.general.writOnAH = not ns.P.general.writOnAH
		V.Refresh()
	end)
	ui.onAH.text:SetText(L.WRIT_ON_AH)
	ui.onAH:SetWidth(math.max(110, (ui.onAH.text:GetStringWidth() or 120) + 18))
	ui.onAH:SetPoint("BOTTOMLEFT", 10, 8)
	ui.onAH.tip = L.WRIT_ON_AH_TIP
	ui.list = scroller(ui.left)
	ui.list:SetPoint("TOPLEFT", 6, -32)
	ui.list:SetPoint("BOTTOMRIGHT", -6, 38)
	ui.rows = {}
	ui.empty = W.Text(ui.left, 12, MUTED[1], MUTED[2], MUTED[3])   -- (local fix) the filter left nothing
	ui.empty:SetPoint("TOPLEFT", ui.list, "TOPLEFT", 16, -16)
	ui.empty:SetPoint("RIGHT", ui.list, "RIGHT", -16, 0)
	ui.empty:SetWordWrap(true)
	ui.empty:SetText(L.WRIT_ON_AH_NONE)
	ui.empty:Hide()

	-- derecha arriba: lo que fabricas tú
	ui.craft = card(ui)
	ui.craft:SetPoint("TOPLEFT", ui.left, "TOPRIGHT", 12, 0)
	ui.craft:SetPoint("RIGHT", ui, "RIGHT", 0, 0)
	ui.craft:SetHeight(250)
	ui.craft.list = scroller(ui.craft)
	ui.craft.list:SetPoint("TOPLEFT", 6, -30)
	ui.craft.list:SetPoint("BOTTOMRIGHT", -6, 6)
	ui.craft.rows, ui.craft.heads = {}, {}
	ui.craft.empty = W.Text(ui.craft, 11, MUTED[1], MUTED[2], MUTED[3])
	ui.craft.empty:SetPoint("TOPLEFT", 14, -36)
	ui.craft.empty:SetPoint("RIGHT", -14, 0)
	ui.craft.empty:SetWordWrap(true)
	ui.craft.empty:SetText(L.WRIT_CRAFT_EMPTY)

	-- (1.17) derecha abajo: cajones saqueados de la facción y los lotes que los llenan
	ui.crates = card(ui)
	ui.crates:SetPoint("TOPLEFT", ui.craft, "BOTTOMLEFT", 0, -12)
	ui.crates:SetPoint("BOTTOMRIGHT", ui, "BOTTOMRIGHT", 0, 0)
	-- (1.17.1) escanear solo los cajones y sus lotes
	ui.crates.scan = W.Button(ui.crates, L.CRATES_SCAN, 130, 20, function() V.ScanCrates() end)
	ui.crates.scan:SetPoint("TOPRIGHT", -8, -5)
	ui.crates.scan.tip = L.CRATES_SCAN_TIP
	ui.crates.list = scroller(ui.crates)
	ui.crates.list:SetPoint("TOPLEFT", 6, -50)
	ui.crates.list:SetPoint("BOTTOMRIGHT", -6, 6)
	-- (1.17.10) cabecera de tabla: «Cajón y materiales | Favor | Precio total»; clic en una columna ordena
	local th = CreateFrame("Frame", nil, ui.crates)
	th:SetHeight(18)
	th:SetPoint("BOTTOMLEFT", ui.crates.list, "TOPLEFT", 0, 2)
	th:SetPoint("BOTTOMRIGHT", ui.crates.list, "TOPRIGHT", -12, 2)
	th.line = th:CreateTexture(nil, "ARTWORK")
	th.line:SetTexture(W.WHITE)
	th.line:SetHeight(1)
	th.line:SetPoint("BOTTOMLEFT")
	th.line:SetPoint("BOTTOMRIGHT")
	th.line:SetVertexColor(1, 1, 1, 0.12)
	local function col(label, onClick)
		local b = CreateFrame("Button", nil, th)
		b:SetHeight(18)
		b.text = W.Text(b, 11, MUTED[1], MUTED[2], MUTED[3])
		b.text:SetAllPoints()
		b.label = label
		b:SetScript("OnClick", function() onClick() V.Refresh() end)
		b:SetScript("OnEnter", function(self) self.text:SetTextColor(1, 0.82, 0) end)
		b:SetScript("OnLeave", function() V.Refresh() end)
		return b
	end
	local function setSort(v) ns.P.general.crateSort = v end
	th.name = col(L.CRATE_COL_NAME, function() setSort("QUALITY") end)
	th.price = col(L.CRATE_COL_PRICE, function() setSort(V.CrateSort() == "PRICE_ASC" and "PRICE_DESC" or "PRICE_ASC") end)
	th.favor = col(L.CRATE_COL_FAVOR, function() setSort(V.CrateSort() == "FAVOR" and "FAVOR_ASC" or "FAVOR") end)
	-- mismas columnas que las filas: bolsa (24) · precio (90) · favor (46)
	th.price:SetPoint("RIGHT", th, "RIGHT", -30, 0)
	th.price:SetWidth(90)
	th.price.text:SetJustifyH("RIGHT")
	th.favor:SetPoint("RIGHT", th.price, "LEFT", -8, 0)
	th.favor:SetWidth(60)
	th.favor.text:SetJustifyH("RIGHT")
	th.name:SetPoint("LEFT", th, "LEFT", 18, 0)
	th.name:SetPoint("RIGHT", th.favor, "LEFT", -6, 0)
	th.name.text:SetJustifyH("LEFT")
	ui.crates.th = th
	ui.crates.heads, ui.crates.rows = {}, {}
end

-------------------------------------------------------------------------------
-- (1.17) Cajones saqueados
-------------------------------------------------------------------------------
local QCOL = { [1] = "|cffffffff", [2] = "|cff1eff00", [3] = "|cff0070dd", [4] = "|cffa335ee" }
local function crateName(id)
	local n = W.ItemName(id)
	return n and (n:match("^[^:]+:%s*(.+)$") or n) or ("#" .. id)
end
-- coste de un lote (nil si falta el precio)
function V.BundleCost(b)
	local p = unitPrice(b[1])
	return p and p * b[2] or nil
end
-- cajones ordenados por calidad (mejor primero), luego nivel y nombre
-- (1.17.5) coste de llenar un cajón: el cajón + su lote más barato (nil si falta algún precio)
-- (1.17.6) el lote más caro (material × cantidad), con los precios que haya
function V.PriciestBundle(c)
	local best, bc
	for _, b in ipairs(c.b) do
		local v = V.BundleCost(b)
		if v and (not bc or v > bc) then best, bc = b, v end
	end
	return best, bc
end
-- (1.17.6) precio del cajón: el cajón + su lote más caro (lo peor que te puede costar llenarlo)
function V.CrateTotal(id, c)
	local cp = unitPrice(id)
	local _, bc = V.PriciestBundle(c)
	if not cp or not bc then return nil end
	return cp + bc
end
-- Orden: QUALITY (calidad, nivel) · PRICE_ASC / PRICE_DESC (coste total) · FAVOR (recompensa de favor, mayor primero)
function V.CrateSort() return ns.P.general.crateSort or "QUALITY" end
function V.CrateList()
	local out = {}
	for id, c in pairs(ns.Crates or {}) do
		local tot = V.CrateTotal(id, c)
		out[#out + 1] = { id = id, c = c, total = tot, favor = c.f, bags = W.Count(id) or 0 }
	end
	local mode = V.CrateSort()
	local key = (mode == "PRICE_ASC" or mode == "PRICE_DESC") and "total" or (mode == "FAVOR" or mode == "FAVOR_ASC") and "favor" or nil
	table.sort(out, function(a, b)
		-- (1.17.17) los que llevas en las bolsas, arriba de todo
		if (a.bags > 0) ~= (b.bags > 0) then return a.bags > 0 end
		if key then
			local va, vb = a[key], b[key]
			if (va == nil) ~= (vb == nil) then return va ~= nil end   -- sin precio, al final
			if va and va ~= vb then if mode == "PRICE_DESC" or mode == "FAVOR" then return va > vb end return va < vb end
		end
		if a.c.q ~= b.c.q then return a.c.q > b.c.q end
		if (a.c.t or 0) ~= (b.c.t or 0) then return (a.c.t or 0) < (b.c.t or 0) end
		return crateName(a.id) < crateName(b.id)
	end)
	return out
end
-- el lote más barato de un cajón (o el primero si no hay precios)
function V.CheapestBundle(c)
	local best, bc
	for _, b in ipairs(c.b) do
		local v = V.BundleCost(b)
		if v and (not bc or v < bc) then best, bc = b, v end
	end
	return best or c.b[1], bc
end
function V.AddCrate(id, b)
	if not id or not b then return end
	-- (1.17.11) el cajón entra en la lista con sus lotes debajo; el elegido es el que cuenta
	ns.Shopping.AddCrate(id, b[1])
	ns.Print(string.format(L.WRIT_ADDED, crateName(id)))
end

local function crateHead(parent)
	local r = CreateFrame("Button", nil, parent)
	r:SetHeight(24)
	r.arrow = W.Text(r, 11, 1, 0.82, 0)
	r.arrow:SetPoint("LEFT", 4, 0)
	r.icon = r:CreateTexture(nil, "ARTWORK")
	r.icon:SetSize(18, 18)
	r.icon:SetPoint("LEFT", 18, 0)
	r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	r.cart = W.IconButton(r, ICON_CART, 16, function(self)
		local h = self:GetParent()
		if h.id then V.AddCrate(h.id, (V.CheapestBundle(h.c))) end
	end, L.CRATE_CART_TIP)
	r.cart:SetPoint("RIGHT", -2, 0)
	r.price = W.Text(r, 11)
	r.price:SetPoint("RIGHT", r.cart, "LEFT", -6, 0)
	r.price:SetJustifyH("RIGHT")
	r.price:SetWidth(90)
	-- (1.17.5) favor de los mercaderes que da lleno
	r.favor = W.Text(r, 11)
	r.favor:SetPoint("RIGHT", r.price, "LEFT", -8, 0)
	r.favor:SetJustifyH("RIGHT")
	r.favor:SetWidth(46)
	r.name = W.Text(r, 12)
	r.name:SetPoint("LEFT", r.icon, "RIGHT", 6, 0)
	r.name:SetPoint("RIGHT", r.favor, "LEFT", -6, 0)
	r.name:SetWordWrap(false)
	r:SetScript("OnClick", function(self)
		if shiftLink(self.id) then return end
		if self.id then state.openCrate = state.openCrate or {} state.openCrate[self.id] = not state.openCrate[self.id] V.Refresh() end
	end)
	r:SetScript("OnEnter", function(self)
		if not self.id then return end
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		pcall(GameTooltip.SetItemByID, GameTooltip, self.id)
		GameTooltip:AddLine(" ")
		local cp = unitPrice(self.id)
		local b, bc = V.PriciestBundle(self.c)
		GameTooltip:AddDoubleLine(L.CRATE_PRICE, cp and ns.Coins(cp, false, true, true) or "?", 1, 0.82, 0, 1, 1, 1)
		if b then GameTooltip:AddDoubleLine(string.format(L.CRATE_PRICIEST, W.ItemName(b[1]) or ("#" .. b[1]), b[2]), bc and ns.Coins(bc, false, true, true) or "?", 1, 0.82, 0, 1, 1, 1) end
		local tot = V.CrateTotal(self.id, self.c)
		GameTooltip:AddDoubleLine(L.WRIT_TOTAL, tot and ns.Coins(tot, false, true, true) or "?", 1, 0.82, 0, 1, 1, 1)
		GameTooltip:AddLine(" ")
		GameTooltip:AddLine(L.CRATE_TIP, 0.6, 0.6, 0.6, true)
		GameTooltip:Show()
	end)
	r:SetScript("OnLeave", function() GameTooltip:Hide() end)
	return r
end

local function bundleRow(parent)
	local r = CreateFrame("Frame", nil, parent)
	r:SetHeight(20)
	r:EnableMouse(true)
	r.icon = r:CreateTexture(nil, "ARTWORK")
	r.icon:SetSize(16, 16)
	r.icon:SetPoint("LEFT", 40, 0)
	r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	r.cart = W.IconButton(r, ICON_CART, 14, function(self)
		local b = self:GetParent()
		if b.b then V.AddCrate(b.id, b.b)
		elseif b.id then   -- (1.17.7) fila «cajón vacío»
			ns.Shopping.AddItem(b.id, 1)
			ns.Print(string.format(L.WRIT_ADDED, W.ItemName(b.id) or ("#" .. b.id)))
		end
	end, L.CRATE_BUNDLE_CART_TIP)
	r.cart:SetPoint("RIGHT", -2, 0)
	r.price = W.Text(r, 11)
	r.price:SetPoint("RIGHT", r.cart, "LEFT", -6, 0)
	r.price:SetJustifyH("RIGHT")
	r.price:SetWidth(90)
	r.name = W.Text(r, 11)
	r.name:SetPoint("LEFT", r.icon, "RIGHT", 6, 0)
	r.name:SetPoint("RIGHT", r.price, "LEFT", -6, 0)
	r.name:SetWordWrap(false)
	r:SetScript("OnEnter", function(self)
		local id = self.b and self.b[1] or self.id
		if not id then return end
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		pcall(GameTooltip.SetItemByID, GameTooltip, id)
		GameTooltip:Show()
	end)
	r:SetScript("OnLeave", function() GameTooltip:Hide() end)
	r:SetScript("OnMouseUp", function(self) shiftLink(self.b and self.b[1] or self.id) end)
	return r
end

local function refreshCrates()
	local c = ui.crates
	c.title:SetText(L.CRATES)
	c.scan:Reskin()
	-- columna activa en dorado con su flecha (arriba = de menor a mayor)
	local mode = V.CrateSort()
	local UP = "|TInterface\\Buttons\\Arrow-Up-Up:12:12|t"
	local DOWN = "|TInterface\\Buttons\\Arrow-Down-Up:12:12|t"
	local active = { name = mode == "QUALITY" and "", price = (mode == "PRICE_ASC" and UP) or (mode == "PRICE_DESC" and DOWN),
		favor = (mode == "FAVOR" and DOWN) or (mode == "FAVOR_ASC" and UP) }
	for k, b in pairs({ name = c.th.name, price = c.th.price, favor = c.th.favor }) do
		local a = active[k]
		if a then b.text:SetTextColor(1, 0.82, 0) else b.text:SetTextColor(MUTED[1], MUTED[2], MUTED[3]) end
		b.text:SetText(k == "name" and b.label or ((a and a ~= "" and (a .. " ") or "") .. b.label))
	end
	state.openCrate = state.openCrate or {}
	local y, h, n = 0, 0, 0
	for _, e in ipairs(V.CrateList()) do
		h = h + 1
		local r = c.heads[h] or crateHead(c.list.child)
		c.heads[h] = r
		r.id, r.c = e.id, e.c
		r:ClearAllPoints()
		r:SetPoint("TOPLEFT", 0, -y)
		r:SetPoint("RIGHT", c.list.child, "RIGHT", 0, 0)
		local open = state.openCrate[e.id]
		r.arrow:SetText(ns.FoldIcon(open, 13))
		r.icon:SetTexture(W.ItemIcon(e.id))
		r.name:SetText((QCOL[e.c.q] or "") .. crateName(e.id) .. "|r  " .. ns.MC() .. string.format(L.REQ_LEVEL, e.c.l) .. "|r" ..
			(e.bags > 0 and ("  |cff40bf40" .. string.format(L.CRATE_IN_BAGS, e.bags) .. "|r") or ""))
		r.favor:SetText(e.c.f and ("|cffffffff+" .. e.c.f .. "|r " .. ns.FavorIcon(12)) or "")
		r.price:SetText(e.total and ns.Coins(e.total, false, true, true) or (ns.MC() .. "?|r"))
		r.cart:Reskin()
		r:Show()
		y = y + 24
		if open then
			local cheap = V.CheapestBundle(e.c)
			-- (1.17.7) primera línea del desglose: el cajón vacío, con su precio
			n = n + 1
			local cr = c.rows[n] or bundleRow(c.list.child)
			c.rows[n] = cr
			cr.id, cr.b = e.id, nil
			cr:ClearAllPoints()
			cr:SetPoint("TOPLEFT", 0, -y)
			cr:SetPoint("RIGHT", c.list.child, "RIGHT", 0, 0)
			cr.icon:SetTexture(W.ItemIcon(e.id))
			cr.name:SetText("|cffffd100" .. L.CRATE_ALONE .. "|r")
			local cpa = unitPrice(e.id)
			cr.price:SetText(cpa and ns.Coins(cpa, false, true, true) or (ns.MC() .. "?|r"))
			cr.cart.tip = L.CRATE_ALONE_CART_TIP
			cr.cart:Reskin()
			cr:Show()
			y = y + 20
			for _, b in ipairs(e.c.b) do
				n = n + 1
				local br = c.rows[n] or bundleRow(c.list.child)
				c.rows[n] = br
				br.id, br.b = e.id, b
				br:ClearAllPoints()
				br:SetPoint("TOPLEFT", 0, -y)
				br:SetPoint("RIGHT", c.list.child, "RIGHT", 0, 0)
				br.icon:SetTexture(W.ItemIcon(b[1]))
				br.name:SetText((W.ItemName(b[1]) or ("#" .. b[1])) .. " |cffbbbbbb×" .. b[2] .. "|r")
				local v = V.BundleCost(b)
				br.price:SetText(v and ((b == cheap and "|cff40bf40" or "") .. ns.Coins(v, false, true, true) .. (b == cheap and "|r" or "")) or (ns.MC() .. "?|r"))
				br.cart.tip = L.CRATE_BUNDLE_CART_TIP
				br.cart:Reskin()
				br:Show()
				y = y + 20
			end
			y = y + 4
		end
	end
	for i = h + 1, #c.heads do c.heads[i]:Hide() end
	for i = n + 1, #c.rows do c.rows[i]:Hide() end
	fitScroll(c.list, y)
end

-------------------------------------------------------------------------------
-- (1.17) Ventana de recompensas: por profesiones (primero las principales, luego las secundarias)
-------------------------------------------------------------------------------
local SECONDARY = { [185] = true, [129] = true, [356] = true }
local RW_W, RW_H, SIDE_W, CARD_H = 740, 580, 190, 70
local rw

-- (1.17.3) ficha de una recompensa: objeto grande, receta pequeña, favor, reputación y si la tienes
local function rewardCard(parent)
	local c = CreateFrame("Button", nil, parent, "BackdropTemplate")
	c:SetHeight(CARD_H)
	c.item = CreateFrame("Button", nil, c)
	c.item:SetSize(40, 40)
	c.item:SetPoint("TOPLEFT", 10, -10)
	c.item.tex = c.item:CreateTexture(nil, "ARTWORK")
	c.item.tex:SetAllPoints()
	c.item.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	c.name = W.Text(c, 13)
	c.name:SetPoint("TOPLEFT", c.item, "TOPRIGHT", 10, -1)
	c.name:SetPoint("RIGHT", c, "RIGHT", -10, 0)
	c.name:SetWordWrap(false)
	c.recipe = CreateFrame("Button", nil, c)
	c.recipe:SetSize(14, 14)
	c.recipe:SetPoint("TOPLEFT", c.name, "BOTTOMLEFT", 0, -4)
	c.recipe.tex = c.recipe:CreateTexture(nil, "ARTWORK")
	c.recipe.tex:SetAllPoints()
	c.recipe.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	c.sub = W.Text(c, 11, MUTED[1], MUTED[2], MUTED[3])
	c.sub:SetPoint("LEFT", c.recipe, "RIGHT", 5, 0)
	c.sub:SetPoint("RIGHT", c, "RIGHT", -10, 0)
	c.sub:SetWordWrap(false)
	c.pill = CreateFrame("Frame", nil, c, "BackdropTemplate")
	c.pill:SetHeight(16)
	c.pill:SetPoint("TOPLEFT", c.recipe, "BOTTOMLEFT", 0, -5)
	c.pill.text = W.Text(c.pill, 10)
	c.pill.text:SetPoint("CENTER")
	c.known = W.Text(c, 11, 0.25, 0.86, 0.35)
	c.known:SetPoint("LEFT", c.pill, "RIGHT", 8, 0)
	local function open() if c.e then ns.Book.Select(c.e.spell) ns.Book.SetPage("BOOK") end end
	-- (1.17.12) Mayús + clic: enlace al chat (el objeto en la ficha y su icono; la receta en el icono pequeño)
	local function linkOf(kind)
		local e = c.e
		if not e then return nil end
		if kind == "RECIPE" then
			return e.item and ns.Book.ItemLink(e.item) or ns.Book.RecipeLink(e.rec)
		end
		return e.rec.product and ns.Book.ItemLink(e.rec.product) or ns.Book.RecipeLink(e.rec)
	end
	local function click(kind)
		return function()
			if IsModifiedClick and IsModifiedClick("CHATLINK") or (IsShiftKeyDown and IsShiftKeyDown()) then
				ns.Book.InsertLink(linkOf(kind))
				return
			end
			open()
		end
	end
	c:SetScript("OnClick", click("ITEM"))
	c.item:SetScript("OnClick", click("ITEM"))
	c.recipe:SetScript("OnClick", click("RECIPE"))
	-- el objeto (o el encantamiento) en el icono grande y en la ficha; la receta en el icono pequeño
	local function itemTip(self)
		local e = c.e
		if not e then return end
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		if e.rec.product then pcall(GameTooltip.SetItemByID, GameTooltip, e.rec.product)
		else pcall(GameTooltip.SetSpellByID, GameTooltip, e.spell) end
		GameTooltip:Show()
	end
	c:SetScript("OnEnter", function(self) self:SetBackdropBorderColor(W.Accent()) itemTip(self) end)
	c:SetScript("OnLeave", function(self) self:Reskin() GameTooltip:Hide() end)
	c.item:SetScript("OnEnter", itemTip)
	c.item:SetScript("OnLeave", function() GameTooltip:Hide() end)
	c.recipe:SetScript("OnEnter", function(self)
		local e = c.e
		if not e then return end
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		if e.item then pcall(GameTooltip.SetItemByID, GameTooltip, e.item) else pcall(GameTooltip.SetSpellByID, GameTooltip, e.spell) end
		GameTooltip:AddLine(" ")
		GameTooltip:AddLine(L.WRIT_REWARD_TIP, 0.6, 0.6, 0.6, true)
		GameTooltip:Show()
	end)
	c.recipe:SetScript("OnLeave", function() GameTooltip:Hide() end)
	function c:Reskin()
		W.Backdrop(self, "inset")
		if self.locked then self:SetBackdropBorderColor(0.35, 0.3, 0.22, 1) end
	end
	return c
end

-- profesión en la barra lateral: icono, nombre y «aprendidas / total»
local function sideRow(parent)
	local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
	b:SetHeight(26)
	b.icon = b:CreateTexture(nil, "ARTWORK")
	b.icon:SetSize(18, 18)
	b.icon:SetPoint("LEFT", 6, 0)
	b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	b.count = W.Text(b, 11, MUTED[1], MUTED[2], MUTED[3])
	b.count:SetPoint("RIGHT", -8, 0)
	b.name = W.Text(b, 12)
	b.name:SetPoint("LEFT", b.icon, "RIGHT", 6, 0)
	b.name:SetPoint("RIGHT", b.count, "LEFT", -4, 0)
	b.name:SetWordWrap(false)
	b:SetScript("OnClick", function(self) state.rewSel = self.skill V.RefreshRewards() end)
	return b
end

local function buildRewards()
	rw = W.Window("MasterCrafterForeverWritRewards", RW_W, RW_H, L.WRIT_REWARDS)
	-- izquierda: profesiones (principales, secundarias, otras)
	rw.side = CreateFrame("Frame", nil, rw, "BackdropTemplate")
	rw.side:SetPoint("TOPLEFT", 12, -50)
	rw.side:SetPoint("BOTTOMLEFT", 12, 12)
	rw.side:SetWidth(SIDE_W)
	rw.side.rows, rw.side.heads = {}, {}
	-- derecha: profesión elegida y sus fichas
	rw.title2 = W.Text(rw, 15, 1, 0.82, 0)
	rw.title2:SetPoint("TOPLEFT", rw.side, "TOPRIGHT", 14, -4)
	rw.standing = W.Text(rw, 12, MUTED[1], MUTED[2], MUTED[3])
	rw.standing:SetPoint("TOPRIGHT", -16, -54)
	rw.box = CreateFrame("Frame", nil, rw)
	rw.box:SetPoint("TOPLEFT", rw.side, "TOPRIGHT", 10, -28)
	rw.box:SetPoint("BOTTOMRIGHT", -12, 12)
	rw.list = scroller(rw.box)
	rw.list:SetAllPoints()
	rw.cards = {}
	rw.empty = W.Text(rw.box, 12, MUTED[1], MUTED[2], MUTED[3])
	rw.empty:SetPoint("TOPLEFT", 6, -10)
	rw.empty:SetPoint("RIGHT", -10, 0)
	rw.empty:SetWordWrap(true)
	rw:SetScript("OnShow", function() V.RefreshRewards() end)
end
function V.ToggleRewards()
	if not rw then buildRewards() end
	if rw:IsShown() then rw:Hide() else rw:Show() V.RefreshRewards() end
end
function V.RewardsFrame() return rw end

local function refreshHeader()
	ui.facIcon:SetTexture(V.ICON)
	local name, st, cur, max = V.Reputation()
	ui.facName:SetText(name)
	ui.rep:SetStatusBarTexture(W.BarTexture and W.BarTexture() or W.WHITE)
	W.Backdrop(ui.rep, "inset")
	local color = FACTION_BAR_COLORS and st and FACTION_BAR_COLORS[st]
	if color then ui.rep:SetStatusBarColor(color.r, color.g, color.b) else ui.rep:SetStatusBarColor(0, 0.6, 0.1) end
	ui.rep:SetValue(max > 0 and math.min(1, cur / max) or (st == 8 and 1 or 0))
	ui.rep.text:SetText(standingName(st) .. (max > 0 and ("  " .. cur .. " / " .. max) or ""))
end

local function refreshWrits()
	ui.left.title:SetText(L.WRIT_LIST)
	local y, n = 0, 0
	local q = state.search
	local onAH = ns.P.general.writOnAH   -- (local fix)
	for _, w in ipairs(writList()) do
		local sn = shortName(w.w) or ""
		local dn = w.d and w.d[1] and (W.ItemName(w.d[1][1]) or "") or ""
		local zn = V.ZoneName(w) or ""
		if (not onAH or ns.Prices.OnAH(w.w))
			and (q == "" or sn:lower():find(q, 1, true) or dn:lower():find(q, 1, true) or zn:lower():find(q, 1, true)) then
			n = n + 1
			local r = ui.rows[n] or writRow(ui.list.child)
			ui.rows[n] = r
			r.w = w
			r:ClearAllPoints()
			r:SetPoint("TOPLEFT", 0, -y)
			r:SetPoint("RIGHT", ui.list.child, "RIGHT", 0, 0)
			r.icon:SetTexture(W.ItemIcon(w.d and w.d[1] and w.d[1][1] or w.w))
			local d = w.d and w.d[1]
			local cnt = d and d[2] > 1 and (" |cffbbbbbb×" .. d[2] .. "|r") or ""
			r.name:SetText((sn ~= "" and sn or (dn ~= "" and dn or ("#" .. w.q))) .. cnt)
			r.rep:SetText(string.format(L.WRIT_REP, w.rep or RANK_REP[w.r] or 0))
			r.rep:SetTextColor(0.25, 0.86, 0.35)
			local parts = { L.WRIT_W .. " " .. price(w.w) }
			if d then parts[#parts + 1] = L.WRIT_D .. " " .. price(d[1]) .. (d[2] > 1 and (" ×" .. d[2]) or "") end
			local total = V.Total(w)
			parts[#parts + 1] = "|cffffd100" .. L.WRIT_TOTAL .. "|r " .. (total and ns.Coins(total, false, true, true) or (ns.MC() .. "?|r"))
			r.sub:SetText(table.concat(parts, "  ·  "))
			r.zone:SetText("")
			r.map:SetShown(w.m ~= nil)
			r.map:Reskin() r.cart:Reskin()
			r:Show()
			y = y + ROW_H
		end
	end
	for i = n + 1, #ui.rows do ui.rows[i]:Hide() end
	fitScroll(ui.list, y)
	ui.empty:SetShown(onAH and n == 0 or false)
	ui.onAH.highlight = onAH and true or false
	ui.onAH:Reskin()
	ui.scan:Reskin()
	ui.search:Reskin()
	ui.sort:Refresh() ui.sort:Reskin()
end

local function refreshCraft()
	ui.craft.title:SetText(L.WRIT_CRAFTABLE)
	local list = V.Craftables(true)
	local y, n, h, last = 0, 0, 0, nil
	for _, hd in ipairs(ui.craft.heads) do hd:Hide() end
	for _, e in ipairs(list) do
		if e.skill ~= last then
			last = e.skill
			h = h + 1
			local hd = ui.craft.heads[h] or header(ui.craft.list.child)
			ui.craft.heads[h] = hd
			hd:ClearAllPoints()
			hd:SetPoint("TOPLEFT", 4, -y - 6)
			hd:SetText(ns.ProfessionName(e.skill))
			hd:Show()
			y = y + 24
		end
		n = n + 1
		local r = ui.craft.rows[n] or craftRow(ui.craft.list.child)
		ui.craft.rows[n] = r
		r.e = e
		r:ClearAllPoints()
		r:SetPoint("TOPLEFT", 0, -y)
		r:SetPoint("RIGHT", ui.craft.list.child, "RIGHT", 0, 0)
		r.icon:SetTexture(W.ItemIcon(e.item))
		r.name:SetText((W.ItemName(e.item) or W.SpellName(e.spell)) .. (e.n > 1 and (" |cffbbbbbb×" .. e.n .. "|r") or ""))
		r.margin:SetText(ns.ShoppingWindow.Margin(e.profit))
		r.cart:Reskin() r.book:Reskin() r.writ:Reskin()
		r.writ:SetShown(e.writ ~= nil)
		r:Show()
		y = y + CRAFT_H
	end
	for i = n + 1, #ui.craft.rows do ui.craft.rows[i]:Hide() end
	ui.craft.empty:SetShown(n == 0)
	fitScroll(ui.craft.list, y)
end

local function myStanding()
	local _, st = V.Reputation()
	return st or 4
end

-- grupos de la barra lateral: tus principales, tus secundarias y las demás
function V.RewardGroups()
	local all, mine = V.Rewards(), ns.Char().prof or {}
	local g = { P = {}, S = {}, O = {} }
	for skill in pairs(all) do
		local k = not mine[skill] and "O" or (SECONDARY[skill] and "S" or "P")
		g[k][#g[k] + 1] = skill
	end
	for _, t in pairs(g) do
		table.sort(t, function(a, b)
			if (SECONDARY[a] or false) ~= (SECONDARY[b] or false) then return not SECONDARY[a] end
			return ns.ProfessionName(a) < ns.ProfessionName(b)
		end)
	end
	return g
end

function V.RefreshRewards()
	if not rw or not rw:IsShown() then return end
	rw:Reskin()
	W.Backdrop(rw.side, "inset")
	local all = V.Rewards()
	local groups = V.RewardGroups()
	if not state.rewSel or not all[state.rewSel] then
		state.rewSel = groups.P[1] or groups.S[1] or groups.O[1]
	end
	-- barra lateral
	local y, n, h = 8, 0, 0
	for _, hd in ipairs(rw.side.heads) do hd:Hide() end
	for _, key in ipairs({ "P", "S", "O" }) do
		if #groups[key] > 0 then
			h = h + 1
			local hd = rw.side.heads[h] or W.Text(rw.side, 10, MUTED[1], MUTED[2], MUTED[3])
			rw.side.heads[h] = hd
			hd:ClearAllPoints()
			hd:SetPoint("TOPLEFT", 10, -y)
			hd:SetText(key == "P" and L.WRIT_PRIMARY or key == "S" and L.WRIT_SECONDARY or L.WRIT_OTHER_PROFS)
			hd:Show()
			y = y + 16
			for _, skill in ipairs(groups[key]) do
				n = n + 1
				local b = rw.side.rows[n] or sideRow(rw.side)
				rw.side.rows[n] = b
				b.skill = skill
				b:ClearAllPoints()
				b:SetPoint("TOPLEFT", 4, -y)
				b:SetPoint("RIGHT", rw.side, "RIGHT", -4, 0)
				b.icon:SetTexture(ns.PROF_ICON[skill])
				b.name:SetText(ns.ProfessionName(skill))
				local k = 0
				for _, e in ipairs(all[skill]) do if ns.IsKnown(e.spell) then k = k + 1 end end
				b.count:SetText(k .. "/" .. #all[skill])
				W.Backdrop(b, "inset")
				if skill == state.rewSel then b:SetBackdropBorderColor(1, 0.82, 0, 1)
				else b:SetBackdropColor(0, 0, 0, 0) b:SetBackdropBorderColor(0, 0, 0, 0) end
				b:Show()
				y = y + 28
			end
			y = y + 8
		end
	end
	for i = n + 1, #rw.side.rows do rw.side.rows[i]:Hide() end
	-- fichas de la profesión elegida
	local _, stNow = V.Reputation()
	rw.standing:SetText(string.format(L.WRIT_REW_STANDING, standingName(stNow)))
	rw.title2:SetText(state.rewSel and ns.ProfessionName(state.rewSel) or "")
	local list = state.rewSel and all[state.rewSel] or {}
	local st = myStanding()
	-- ancho de las fichas: el de la caja (al abrirse por primera vez aún no tiene tamaño)
	local avail = (rw.box:GetWidth() or 0) - 14
	if avail < 300 then avail = RW_W - SIDE_W - 48 end
	local cw = math.floor((avail - 8) / 2)
	for i, e in ipairs(list) do
		local c = rw.cards[i] or rewardCard(rw.list.child)
		rw.cards[i] = c
		c.e = e
		local col, row = (i - 1) % 2, math.floor((i - 1) / 2)
		c:ClearAllPoints()
		c:SetPoint("TOPLEFT", col * (cw + 8), -row * (CARD_H + 8))
		c:SetWidth(cw)
		c.item.tex:SetTexture(e.rec.product and W.ItemIcon(e.rec.product) or ns.Book.RecipeIcon(e.rec))
		c.recipe.tex:SetTexture(e.item and W.ItemIcon(e.item) or ns.Book.RecipeIcon(e.rec))
		c.name:SetText(e.rec.product and (W.ItemName(e.rec.product) or W.SpellName(e.spell)) or W.SpellName(e.spell))
		c.sub:SetText(L.WRIT_RECIPE_WORD .. (e.favor and (" · |cffffffff" .. e.favor .. "|r " .. ns.FavorIcon(13)) or ""))
		local ok = st >= (e.standing or 4)
		c.locked = not ok
		W.Backdrop(c.pill, "inset")
		if ok then
			c.pill:SetBackdropColor(0.06, 0.18, 0.08, 1) c.pill:SetBackdropBorderColor(0.18, 0.48, 0.18, 1)
			c.pill.text:SetTextColor(0.25, 0.86, 0.35)
		else
			c.pill:SetBackdropColor(0.2, 0.07, 0.05, 1) c.pill:SetBackdropBorderColor(0.54, 0.23, 0.19, 1)
			c.pill.text:SetTextColor(1, 0.42, 0.35)
		end
		c.pill.text:SetText(standingName(e.standing))
		c.pill:SetWidth((c.pill.text:GetStringWidth() or 60) + 16)
		c.known:SetText(ns.IsKnown(e.spell) and ("✓ " .. L.WRIT_KNOWN) or "")
		c:SetAlpha(ok and 1 or 0.55)
		c:Reskin()
		c:Show()
	end
	for i = #list + 1, #rw.cards do rw.cards[i]:Hide() end
	rw.empty:SetShown(#list == 0)
	rw.empty:SetText(L.WRIT_REW_NONE)
	fitScroll(rw.list, math.ceil(#list / 2) * (CARD_H + 8))
end

function V.Refresh()
	if not ui or not ui:IsShown() then return end
	for _, c in ipairs({ ui.left, ui.craft, ui.crates }) do W.Backdrop(c, "inset") end
	ui.rewBtn:Reskin()
	refreshHeader()
	refreshWrits()
	refreshCraft()
	refreshCrates()
	V.RefreshRewards()
end

function V.Show(parent)
	if not ui then build(parent) end
	ui:Show()
	V.Refresh()
end
function V.Hide() if ui then ui:Hide() end end
function V.IsShown() return ui and ui:IsShown() or false end
V._ui = function() return ui end

local pending
local function later()
	if pending then return end
	pending = true
	C_Timer.After(0.3, function() pending = nil V.Refresh() end)
end
for _, e in ipairs({ "PRICES", "SCAN_DONE", "SCAN_STEP", "ITEMINFO", "SHOPPING", "DATA", "SETTINGS", "BAGS" }) do
	ns.On(e, function() if V.IsShown() then later() end end)
end
local ev = CreateFrame("Frame")
ev:RegisterEvent("UPDATE_FACTION")
ev:SetScript("OnEvent", function() if V.IsShown() then later() end end)
