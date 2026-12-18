-- MasterCrafter Forever · Alters: tus personajes con sus profesiones y, para cada uno, sus recetas
-- aprendidas (buscador, detalle con componentes y enlaces al chat de la receta, el objeto y los componentes).
-- No muestra bolsas ni bancos. Los datos salen de lo que cada personaje guardó al abrir su profesión.
local ADDON, ns = ...
local L, W = ns.L, ns.W
local A = {}
ns.Alts = A

local MUTED = { 0.58, 0.62, 0.7 }
local ROWS, ROW_H = 16, 22
local ui
local state = { key = nil, skill = nil, search = "", offset = 0, selected = nil }

-- Personajes guardados (uno por nombre), el tuyo primero
function A.Chars()
	local out = {}
	local me = ns.CharKey()
	for key, c in pairs(ns.db.chars or {}) do
		if not c.stale and next(c.prof or {}) ~= nil or key == me then
			out[#out + 1] = { key = key, c = c, me = key == me }
		end
	end
	table.sort(out, function(a, b)
		if a.me ~= b.me then return a.me end
		return (a.c.name or a.key) < (b.c.name or b.key)
	end)
	return out
end

local function ago(t)
	if not t or not time then return "" end
	local d = math.max(0, time() - t)
	if d < 120 then return L.ALTS_NOW end
	if d < 3600 then return string.format(L.ALTS_MIN, math.floor(d / 60)) end
	if d < 86400 then return string.format(L.ALTS_HOURS, math.floor(d / 3600)) end
	return string.format(L.ALTS_DAYS, math.floor(d / 86400))
end

-- Recetas aprendidas de un personaje en una profesión, ordenadas por habilidad y nombre
function A.Recipes(c, skill, search)
	local out = {}
	search = search and search ~= "" and search:lower() or nil
	for spell in pairs(ns.Recipes[skill] or {}) do
		if c.known and c.known[spell] then
			local rec = ns.GetRecipe(spell)
			if rec and not ns.HideSeason(rec) then
				local name = W.SpellName(spell)
				local pn = rec.product and W.ItemName(rec.product) or ""
				if not search or name:lower():find(search, 1, true) or (pn or ""):lower():find(search, 1, true) then
					out[#out + 1] = { rec = rec, name = name }
				end
			end
		end
	end
	table.sort(out, function(a, b)
		if (a.rec.req or 0) ~= (b.rec.req or 0) then return (a.rec.req or 0) > (b.rec.req or 0) end
		return a.name < b.name
	end)
	return out
end

-------------------------------------------------------------------------------
-- Materiales de fabricación que tiene cada personaje (bolsa, banco y buzón)
-------------------------------------------------------------------------------
local reagentSet
local function isReagent(id)
	if not reagentSet then
		reagentSet = {}
		for skill in pairs(ns.Recipes or {}) do
			for spell in pairs(ns.Recipes[skill]) do
				local rec = ns.GetRecipe(spell)
				for _, r in ipairs(rec and rec.reagents or {}) do reagentSet[r.id] = true end
			end
		end
	end
	return reagentSet[id] or false
end
-- { {id, total, bags, bank, mail}, ... } de más a menos
function A.Materials(c)
	local t = {}
	local function add(src, field)
		for id, n in pairs(src or {}) do
			if type(n) == "number" and n > 0 and isReagent(id) then
				local e = t[id] or { id = id, total = 0, bags = 0, bank = 0, mail = 0 }
				e[field] = e[field] + n
				e.total = e.total + n
				t[id] = e
			end
		end
	end
	add(c.bags, "bags")
	add((c.bankVer == ns.Bank.BANK_VER) and c.bank or nil, "bank")
	add(c.mail, "mail")
	local out = {}
	for _, e in pairs(t) do out[#out + 1] = e end
	table.sort(out, function(a, b) if a.total ~= b.total then return a.total > b.total end return a.id < b.id end)
	return out
end

-------------------------------------------------------------------------------
-- Enlaces al chat
-------------------------------------------------------------------------------
function A.LinkRecipe(rec) if rec then ns.Book.InsertLink(ns.Book.RecipeLink(rec)) end end
function A.LinkItem(id) if id then ns.Book.InsertLink(ns.Book.ItemLink(id)) end end
function A.LinkReagents(rec)
	if not rec then return end
	local parts = {}
	for _, r in ipairs(rec.reagents or {}) do
		local link = ns.Book.ItemLink(r.id) or W.ItemName(r.id) or ("#" .. r.id)
		parts[#parts + 1] = r.count .. "x " .. link
	end
	if #parts > 0 then ns.Book.InsertLink(table.concat(parts, ", ")) end
end

-------------------------------------------------------------------------------
-- Interfaz
-------------------------------------------------------------------------------
local function card(parent)
	local c = CreateFrame("Frame", nil, parent, "BackdropTemplate")
	W.Backdrop(c, "inset")
	return c
end

local MAT_SIZE, MAT_COLS, MAT_ROWS = 22, 12, 2
local function altCard(parent)
	local c = card(parent)
	c:SetHeight(150)
	c.top = c:CreateTexture(nil, "ARTWORK")
	c.top:SetTexture(W.WHITE)
	c.top:SetHeight(2)
	c.top:SetPoint("TOPLEFT", 6, -1)
	c.top:SetPoint("TOPRIGHT", -6, -1)
	-- icono de la clase pegado al nombre, del alto de la letra
	c.cls = c:CreateTexture(nil, "ARTWORK")
	c.cls:SetSize(16, 16)
	c.cls:SetPoint("TOPLEFT", 14, -13)
	c.cls:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	c.name = W.Text(c, 15, 1, 1, 1)
	c.name:SetPoint("LEFT", c.cls, "RIGHT", 6, 0)
	c.name:SetPoint("RIGHT", c, "RIGHT", -14, 0)
	c.info = W.Text(c, 11, MUTED[1], MUTED[2], MUTED[3])
	c.info:SetPoint("TOPLEFT", c.cls, "BOTTOMLEFT", 0, -4)
	c.info:SetPoint("RIGHT", -14, 0)
	c.rows = {}
	c.empty = W.Text(c, 11, MUTED[1], MUTED[2], MUTED[3])
	c.empty:SetPoint("TOPLEFT", 14, -56)
	c.empty:SetText(L.ALTS_NO_PROFS)
	c.open = W.Link(c, L.ALTS_RECIPES, 12, function(self)
		if c.key then A.Open(c.key) end
	end)
	c.open:SetPoint("BOTTOMLEFT", 14, 14)
	-- materiales (bolsa, banco y buzón)
	c.matTitle = W.Text(c, 11, MUTED[1], MUTED[2], MUTED[3])
	c.matTitle:SetText(L.ALTS_MATS)
	c.mats = {}
	for k = 1, MAT_COLS * MAT_ROWS do
		local b = CreateFrame("Button", nil, c)
		b:SetSize(MAT_SIZE, MAT_SIZE)
		b.icon = b:CreateTexture(nil, "ARTWORK")
		b.icon:SetAllPoints()
		b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
		b.count = W.Text(b, 10, 1, 1, 1)
		b.count:SetPoint("BOTTOMRIGHT", 1, 0)
		b.count:SetJustifyH("RIGHT")
		b:SetScript("OnEnter", function(self)
			if not self.e then return end
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			pcall(GameTooltip.SetItemByID, GameTooltip, self.e.id)
			local parts = {}
			if self.e.bags > 0 then parts[#parts + 1] = string.format(L.ALT_BAGS, self.e.bags) end
			if self.e.bank > 0 then parts[#parts + 1] = string.format(L.ALT_BANK, self.e.bank) end
			if self.e.mail > 0 then parts[#parts + 1] = string.format(L.ALT_MAIL, self.e.mail) end
			GameTooltip:AddLine(table.concat(parts, " · "), 0.75, 0.62, 1)
			GameTooltip:Show()
		end)
		b:SetScript("OnLeave", function() GameTooltip:Hide() end)
		b:SetScript("OnClick", function(self)
			if self.e and IsModifiedClick and IsModifiedClick("CHATLINK") then A.LinkItem(self.e.id) end
		end)
		b:Hide()
		c.mats[k] = b
	end
	c.matMore = W.Text(c, 10, MUTED[1], MUTED[2], MUTED[3])
	c.matNone = W.Text(c, 11, MUTED[1], MUTED[2], MUTED[3])
	c.matNone:SetText(L.ALTS_NO_MATS)
	-- cooldowns largos (Tela lunar, transmutar, Salero): cuándo vuelven a estar disponibles
	-- (1.15.7) cartelito resaltado (dorado; verde si alguno está listo), más pequeño que el de Inicio
	c.cdb = CreateFrame("Frame", nil, c, "BackdropTemplate")
	c.cdb:SetPoint("BOTTOMLEFT", c.open, "TOPLEFT", 0, 6)
	c.cdb:SetPoint("RIGHT", c, "RIGHT", -14, 0)
	c.cd = W.Text(c.cdb, 11, 1, 0.82, 0)
	c.cd:SetPoint("TOPLEFT", 8, -5)
	c.cd:SetPoint("RIGHT", c.cdb, "RIGHT", -8, 0)
	c.cd:SetWordWrap(true)
	c.cd:SetJustifyH("LEFT")
	c.cdb:Hide()
	return c
end

local function recipeRow(parent)
	local r = CreateFrame("Button", nil, parent)
	r:SetHeight(ROW_H)
	r:RegisterForClicks("LeftButtonUp")
	r.hl = r:CreateTexture(nil, "BACKGROUND")
	r.hl:SetAllPoints()
	r.hl:SetTexture(W.WHITE)
	r.hl:Hide()
	r.icon = r:CreateTexture(nil, "ARTWORK")
	r.icon:SetSize(16, 16)
	r.icon:SetPoint("LEFT", 4, 0)
	r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	r.name = W.Text(r, 12)
	r.name:SetPoint("LEFT", r.icon, "RIGHT", 6, 0)
	r.name:SetPoint("RIGHT", -30, 0)
	r.req = W.Text(r, 10, MUTED[1], MUTED[2], MUTED[3])
	r.req:SetPoint("RIGHT", -4, 0)
	r.req:SetJustifyH("RIGHT")
	r:SetScript("OnClick", function(self)
		if not self.rec then return end
		if IsModifiedClick and IsModifiedClick("CHATLINK") then A.LinkRecipe(self.rec) return end
		state.selected = self.rec.spell
		A.Refresh()
	end)
	r:SetScript("OnEnter", function(self)
		if self.rec ~= nil and state.selected ~= self.rec.spell then self.hl:Show() self.hl:SetVertexColor(1, 1, 1, 0.05) end
		if self.rec and ns.Book.RecipeTooltip then ns.Book.RecipeTooltip(self, self.rec) end
	end)
	r:SetScript("OnLeave", function(self) if not self.sel then self.hl:Hide() end GameTooltip:Hide() end)
	return r
end

local function reagentRow(parent)
	local r = CreateFrame("Button", nil, parent)
	r:SetHeight(20)
	r.icon = r:CreateTexture(nil, "ARTWORK")
	r.icon:SetSize(16, 16)
	r.icon:SetPoint("LEFT", 0, 0)
	r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	r.name = W.Text(r, 12)
	r.name:SetPoint("LEFT", r.icon, "RIGHT", 6, 0)
	r.have = W.Text(r, 11, MUTED[1], MUTED[2], MUTED[3])
	r.have:SetPoint("RIGHT", 0, 0)
	r.have:SetJustifyH("RIGHT")
	r.name:SetPoint("RIGHT", r.have, "LEFT", -6, 0)
	r:SetScript("OnClick", function(self)
		if self.itemID and IsModifiedClick and IsModifiedClick("CHATLINK") then A.LinkItem(self.itemID) end
	end)
	r:SetScript("OnEnter", function(self)
		if not self.itemID then return end
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		pcall(GameTooltip.SetItemByID, GameTooltip, self.itemID)
		GameTooltip:Show()
	end)
	r:SetScript("OnLeave", function() GameTooltip:Hide() end)
	return r
end

local function build(parent)
	ui = CreateFrame("Frame", nil, parent)
	ui:SetPoint("TOPLEFT", 18, -52)
	ui:SetPoint("BOTTOMRIGHT", -18, 36)
	-- vista 1: tarjetas
	ui.grid = CreateFrame("Frame", nil, ui)
	ui.grid:SetAllPoints()
	ui.grid.cards = {}
	ui.grid.hint = W.Text(ui.grid, 11, MUTED[1], MUTED[2], MUTED[3])
	ui.grid.hint:SetPoint("BOTTOMLEFT", 2, 0)
	ui.grid.hint:SetPoint("RIGHT", 0, 0)
	ui.grid.hint:SetJustifyH("CENTER")
	ui.grid.hint:SetWordWrap(true)
	ui.grid.hint:SetText(L.ALTS_HINT)
	-- vista 2: recetas de un personaje
	local v = CreateFrame("Frame", nil, ui)
	v:SetAllPoints()
	ui.view = v
	v.back = W.Link(v, "‹ " .. L.ALTS_TITLE, 13, function() state.key = nil A.Refresh() end)
	v.back:SetPoint("TOPLEFT", 0, 0)
	v.title = W.Text(v, 15, 1, 1, 1)
	v.title:SetPoint("LEFT", v.back, "RIGHT", 10, 0)
	v.sub = W.Text(v, 11, MUTED[1], MUTED[2], MUTED[3])
	v.sub:SetPoint("LEFT", v.title, "RIGHT", 10, 0)
	v.tabs = {}
	v.list = card(v)
	v.list:SetPoint("TOPLEFT", 0, -58)
	v.list:SetPoint("BOTTOMLEFT", 0, 0)
	v.list:SetWidth(360)
	v.search = W.Edit(v.list, 340, 20)
	v.search:SetPoint("TOPLEFT", 10, -8)
	v.search.ph = W.Text(v.search, 11, 0.5, 0.5, 0.5)
	v.search.ph:SetPoint("LEFT", 6, 0)
	v.search.ph:SetText(L.SEARCH)
	v.search:SetScript("OnTextChanged", function(self)
		state.search = self:GetText() or ""
		self.ph:SetShown(state.search == "")
		state.offset = 0
		A.Refresh()
	end)
	v.rows = {}
	for i = 1, ROWS do
		local r = recipeRow(v.list)
		r:SetPoint("TOPLEFT", 8, -34 - (i - 1) * ROW_H)
		r:SetPoint("RIGHT", v.list, "RIGHT", -16, 0)
		v.rows[i] = r
	end
	v.list:EnableMouseWheel(true)
	v.list:SetScript("OnMouseWheel", function(_, d)
		state.offset = math.max(0, math.min((v.total or 0) - ROWS, state.offset - d * 3))
		A.Refresh()
	end)
	v.scroll = W.ScrollBar(v.list, function() return state.offset, math.max(0, (v.total or 0) - ROWS), ROWS end,
		function(val) state.offset = math.floor(val + 0.5) A.Refresh() end)
	v.scroll:SetPoint("TOPRIGHT", -4, -34)
	v.scroll:SetPoint("BOTTOMRIGHT", -4, 8)
	v.count = W.Text(v.list, 10, MUTED[1], MUTED[2], MUTED[3])
	v.count:SetPoint("BOTTOMLEFT", 10, 6)
	-- detalle
	local d = card(v)
	v.detail = d
	d:SetPoint("TOPLEFT", v.list, "TOPRIGHT", 8, 0)
	d:SetPoint("BOTTOMRIGHT", v, "BOTTOMRIGHT", 0, 0)
	d.icon = CreateFrame("Button", nil, d)
	d.icon:SetSize(38, 38)
	d.icon:SetPoint("TOPLEFT", 12, -12)
	d.icon.tex = d.icon:CreateTexture(nil, "ARTWORK")
	d.icon.tex:SetAllPoints()
	d.icon.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	d.icon:SetScript("OnEnter", function(self)
		if d.rec and d.rec.product then
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			pcall(GameTooltip.SetItemByID, GameTooltip, d.rec.product)
			GameTooltip:Show()
		end
	end)
	d.icon:SetScript("OnLeave", function() GameTooltip:Hide() end)
	d.icon:SetScript("OnClick", function()
		if d.rec and IsModifiedClick and IsModifiedClick("CHATLINK") then A.LinkItem(d.rec.product) end
	end)
	d.name = W.Text(d, 16, 1, 1, 1)
	d.name:SetPoint("TOPLEFT", d.icon, "TOPRIGHT", 10, -2)
	d.name:SetPoint("RIGHT", -12, 0)
	d.info = W.Text(d, 10, MUTED[1], MUTED[2], MUTED[3])
	d.info:SetPoint("TOPLEFT", d.name, "BOTTOMLEFT", 0, -4)
	d.info:SetPoint("RIGHT", -12, 0)
	d.matsTitle = W.Text(d, 11, MUTED[1], MUTED[2], MUTED[3])
	d.matsTitle:SetPoint("TOPLEFT", 12, -64)
	d.matsTitle:SetText(L.ALTS_REAGENTS)
	d.mats = {}
	for i = 1, 8 do
		local r = reagentRow(d)
		r:SetPoint("TOPLEFT", 12, -80 - (i - 1) * 21)
		r:SetPoint("RIGHT", d, "RIGHT", -12, 0)
		d.mats[i] = r
	end
	d.linkRecipe = W.Button(d, L.ALTS_LINK_RECIPE, 120, 22, function() A.LinkRecipe(d.rec) end)
	d.linkItem = W.Button(d, L.ALTS_LINK_ITEM, 120, 22, function() if d.rec then A.LinkItem(d.rec.product) end end)
	d.linkMats = W.Button(d, L.ALTS_LINK_MATS, 130, 22, function() A.LinkReagents(d.rec) end)
	d.linkRecipe:SetPoint("BOTTOMLEFT", 12, 30)
	d.linkItem:SetPoint("LEFT", d.linkRecipe, "RIGHT", 6, 0)
	d.linkMats:SetPoint("LEFT", d.linkItem, "RIGHT", 6, 0)
	d.note = W.Text(d, 10, MUTED[1], MUTED[2], MUTED[3])
	d.note:SetPoint("BOTTOMLEFT", 12, 10)
	d.note:SetPoint("RIGHT", -12, 0)
	d.note:SetText(L.ALTS_SHIFT_TIP)
	d.empty = W.Text(d, 11, MUTED[1], MUTED[2], MUTED[3])
	d.empty:SetPoint("CENTER")
	d.empty:SetText(L.ALTS_PICK)
end

local function profRow(parent)
	local r = CreateFrame("Frame", nil, parent)
	r:SetHeight(20)
	r.icon = r:CreateTexture(nil, "ARTWORK")
	r.icon:SetSize(16, 16)
	r.icon:SetPoint("LEFT")
	r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	r.name = W.Text(r, 12)
	r.name:SetPoint("LEFT", r.icon, "RIGHT", 6, 0)
	r.num = W.Text(r, 11, MUTED[1], MUTED[2], MUTED[3])
	r.num:SetPoint("RIGHT")
	r.num:SetJustifyH("RIGHT")
	r.num:SetWidth(54)
	r.bar = CreateFrame("StatusBar", nil, r)
	r.bar:SetStatusBarTexture(W.WHITE)
	r.bar:SetMinMaxValues(0, 1)
	r.bar:SetSize(70, 6)
	r.bar:SetPoint("RIGHT", r.num, "LEFT", -8, 0)
	r.name:SetPoint("RIGHT", r.bar, "LEFT", -8, 0)
	r.bar.bg = r.bar:CreateTexture(nil, "BACKGROUND")
	r.bar.bg:SetAllPoints()
	r.bar.bg:SetTexture(W.WHITE)
	r.bar.bg:SetVertexColor(0, 0, 0, 0.45)
	return r
end

local function refreshGrid(force)
	local g = ui.grid
	local chars = A.Chars()
	local w, h = ui:GetWidth(), ui:GetHeight()
	if not w or w <= 0 then w = 864 end
	if not h or h <= 0 then h = 552 end
	local GAP = 16
	local shown = math.min(#chars, 6)
	local cols = shown <= 1 and 1 or 2
	local rowsN = math.max(1, math.ceil(shown / cols))
	local cw = math.min(410, (w - (cols - 1) * GAP) / cols)
	-- todas las tarjetas igual de altas (la que tenga más profesiones manda)
	local maxN = 1
	for i = 1, shown do
		local n = 0
		for _, skill in ipairs(ns.ALL_PROFESSIONS) do if chars[i].c.prof and chars[i].c.prof[skill] then n = n + 1 end end
		maxN = math.max(maxN, math.min(4, n))
	end
	-- materiales: filas de iconos que caben (como mucho 2)
	local maxM = 0
	for i = 1, shown do maxM = math.max(maxM, #A.Materials(chars[i].c)) end
	local cols0 = math.max(1, math.floor((cw - 28 + 4) / (MAT_SIZE + 4)))
	local matRows = math.max(1, math.min(MAT_ROWS, math.ceil(maxM / cols0)))
	local maxCD = 0
	for i = 1, shown do maxCD = math.max(maxCD, ns.Cooldowns and #ns.Cooldowns.Lines(chars[i].c) or 0) end
	local ch = 56 + maxN * 24 + 8 + 18 + matRows * (MAT_SIZE + 4) + 36 + (maxCD > 0 and (maxCD * 16 + 14) or 0)
	local hintH = 22
	local totalW = cols * cw + (cols - 1) * GAP
	local totalH = rowsN * ch + (rowsN - 1) * GAP
	local x0 = math.max(0, (w - totalW) / 2)
	local y0 = math.max(0, (h - hintH - totalH) / 2)
	local r, gg, b = W.Accent()
	for i, e in ipairs(chars) do
		if i > shown then break end
		local c = g.cards[i] or altCard(g)
		g.cards[i] = c
		W.Backdrop(c, "inset")
		c.open:Reskin()
		c.key = e.key
		c:ClearAllPoints()
		c:SetPoint("TOPLEFT", x0 + ((i - 1) % cols) * (cw + GAP), -(y0 + math.floor((i - 1) / cols) * (ch + GAP)))
		c:SetWidth(cw)
		local cc = e.c
		local clsName = cc.class and (cc.class:sub(1, 1) .. cc.class:sub(2):lower()) or nil
		if clsName then c.cls:SetTexture("Interface\\Icons\\ClassIcon_" .. clsName) c.cls:Show() else c.cls:Hide() end
		local col = cc.class and ((C_ClassColor and C_ClassColor.GetClassColor and C_ClassColor.GetClassColor(cc.class)) or (RAID_CLASS_COLORS and RAID_CLASS_COLORS[cc.class]))
		local cr, cg, cb = 1, 1, 1
		if col and col.r then cr, cg, cb = col.r, col.g, col.b end
		c.top:SetVertexColor(cr, cg, cb, 0.9)
		c.name:SetText(cc.name or (e.key:match("^(.-)%-") or e.key))
		c.name:SetTextColor(cr, cg, cb)
		local bits = {}
		if cc.level then bits[#bits + 1] = string.format(L.ALTS_LEVEL, cc.level) end
		if cc.classLoc then bits[#bits + 1] = cc.classLoc end
		bits[#bits + 1] = e.me and L.ALTS_YOU or ago(cc.seen)
		c.info:SetText(table.concat(bits, " · "))
		local n = 0
		for _, skill in ipairs(ns.ALL_PROFESSIONS) do
			local p = cc.prof and cc.prof[skill]
			if p and n < 4 then
				n = n + 1
				local row = c.rows[n] or profRow(c)
				c.rows[n] = row
				row:ClearAllPoints()
				row:SetPoint("TOPLEFT", 14, -56 - (n - 1) * 24)
				row:SetPoint("RIGHT", c, "RIGHT", -14, 0)
				row.icon:SetTexture(ns.PROF_ICON[skill])
				row.name:SetText(ns.ProfessionName(skill))
				row.num:SetText((p.rank or 0) .. "/" .. (p.max or "?"))
				row.bar:SetValue((p.max and p.max > 0) and (p.rank or 0) / p.max or 0)
				row.bar:SetStatusBarColor(r, gg, b)
				row:Show()
			end
		end
		for j = n + 1, #c.rows do c.rows[j]:Hide() end
		-- materiales
		local my = -56 - math.max(1, maxN) * 24 - 8
		c.matTitle:ClearAllPoints()
		c.matTitle:SetPoint("TOPLEFT", 14, my)
		local mats = A.Materials(cc)
		local per = math.max(1, math.floor((cw - 28 + 4) / (MAT_SIZE + 4)))
		local cap = per * matRows
		for k, b in ipairs(c.mats) do
			local m = (k <= cap) and mats[k] or nil
			if m then
				b.e = m
				b.icon:SetTexture(W.ItemIcon(m.id))
				b.count:SetText(m.total > 999 and (math.floor(m.total / 1000) .. "k") or tostring(m.total))
				b:ClearAllPoints()
				b:SetPoint("TOPLEFT", 14 + ((k - 1) % per) * (MAT_SIZE + 4), my - 18 - math.floor((k - 1) / per) * (MAT_SIZE + 4))
				b:Show()
			else
				b.e = nil
				b:Hide()
			end
		end
		c.matMore:ClearAllPoints()
		c.matMore:SetPoint("LEFT", c.matTitle, "RIGHT", 8, 0)
		c.matMore:SetText(#mats > cap and string.format(L.MORE_FMT, #mats - cap) or "")
		c.matNone:ClearAllPoints()
		c.matNone:SetPoint("TOPLEFT", 14, my - 20)
		c.matNone:SetShown(#mats == 0)
		local cdl = ns.Cooldowns and ns.Cooldowns.Lines(cc, true) or {}
		if #cdl > 0 then
			local ready = false
			for _, e in ipairs(ns.Cooldowns.Entries(cc)) do if e.verified and e.ready and e.ready <= (time and time() or 0) then ready = true end end
			W.Backdrop(c.cdb, "inset")
			if ready then c.cdb:SetBackdropColor(0.06, 0.16, 0.08, 1) c.cdb:SetBackdropBorderColor(0.3, 0.82, 0.48, 1)
			else c.cdb:SetBackdropColor(0.13, 0.10, 0.05, 1) c.cdb:SetBackdropBorderColor(1, 0.82, 0, 1) end
			c.cd:SetText(table.concat(cdl, "\n"))
			c.cd:SetTextColor(1, 0.82, 0)
			c.cdb:SetHeight(#cdl * 16 + 10)
			c.cdb:Show()
		else
			c.cd:SetText("")
			c.cdb:Hide()
		end
		c:SetHeight(ch)
		c.empty:SetShown(n == 0)
		c.open:SetShown(n > 0)
		c:Show()
	end
	for i = shown + 1, #g.cards do g.cards[i]:Hide() end
end

local function refreshView()
	local v = ui.view
	local e
	for _, x in ipairs(A.Chars()) do if x.key == state.key then e = x break end end
	if not e then state.key = nil return false end
	local c = e.c
	v.back:Reskin() v.search:Reskin()
	for _, fr in ipairs({ v.list, v.detail }) do W.Backdrop(fr, "inset") end
	local col = c.class and ((C_ClassColor and C_ClassColor.GetClassColor and C_ClassColor.GetClassColor(c.class)) or (RAID_CLASS_COLORS and RAID_CLASS_COLORS[c.class]))
	v.title:SetText(c.name or (e.key:match("^(.-)%-") or e.key))
	if col and col.r then v.title:SetTextColor(col.r, col.g, col.b) else v.title:SetTextColor(1, 1, 1) end
	-- fichas de sus profesiones (las que tienen recetas)
	local skills = {}
	for _, skill in ipairs(ns.ALL_PROFESSIONS) do
		if c.prof and c.prof[skill] and ns.Recipes[skill] and next(ns.Recipes[skill]) then skills[#skills + 1] = skill end
	end
	if not state.skill or not (c.prof and c.prof[state.skill]) then state.skill = skills[1] end
	local x = 0
	for i, skill in ipairs(skills) do
		local b = v.tabs[i]
		if not b then
			b = W.Button(v, "", 120, 22, function(self)
				state.skill = self.skill state.offset = 0 state.selected = nil A.Refresh()
			end)
			v.tabs[i] = b
		end
		b.skill = skill
		local p = c.prof[skill]
		b:SetLabel(ns.ProfessionName(skill) .. " " .. (p.rank or 0))
		b:SetWidth((b.text:GetStringWidth() or 80) + 20)
		b.highlight = skill == state.skill
		b:Reskin()
		b:ClearAllPoints()
		b:SetPoint("TOPLEFT", x, -28)
		b:Show()
		x = x + b:GetWidth() + 6
	end
	for i = #skills + 1, #v.tabs do v.tabs[i]:Hide() end
	local rank = state.skill and c.prof[state.skill] and c.prof[state.skill].rank or 0
	local list = state.skill and A.Recipes(c, state.skill, state.search) or {}
	v.total = #list
	v.sub:SetText(state.skill and string.format(L.ALTS_SUB, ns.ProfessionName(state.skill), rank, #list) or L.ALTS_NO_PROFS)
	if state.offset > math.max(0, #list - ROWS) then state.offset = math.max(0, #list - ROWS) end
	if state.selected then
		local found = false
		for _, it in ipairs(list) do if it.rec.spell == state.selected then found = true break end end
		if not found then state.selected = nil end
	end
	if not state.selected and list[1] then state.selected = list[1].rec.spell end
	local r, g, b = W.Accent()
	for i = 1, ROWS do
		local row = v.rows[i]
		local it = list[state.offset + i]
		if it then
			row.rec = it.rec
			row.icon:SetTexture(ns.Book.RecipeIcon(it.rec))
			local color = ns.Difficulty(it.rec, rank)
			local cr, cg, cb = ns.TextChanceColor(color)
			row.name:SetText(it.name)
			row.name:SetTextColor(cr, cg, cb)
			row.req:SetText(tostring(it.rec.req or ""))
			row.sel = it.rec.spell == state.selected
			row.hl:SetShown(row.sel)
			if row.sel then row.hl:SetVertexColor(r, g, b, 0.18) end
			row:Show()
		else
			row.rec = nil
			row:Hide()
		end
	end
	v.count:SetText(string.format(L.COUNT_FMT, #list))
	-- detalle
	local d = v.detail
	local rec = state.selected and ns.GetRecipe(state.selected)
	d.rec = rec
	for _, w in ipairs({ d.icon, d.name, d.info, d.matsTitle, d.linkRecipe, d.linkItem, d.linkMats, d.note }) do w:SetShown(rec ~= nil) end
	d.empty:SetShown(rec == nil)
	for _, m in ipairs(d.mats) do m:Hide() end
	if rec then
		d.icon.tex:SetTexture(ns.Book.RecipeIcon(rec))
		local color = ns.Difficulty(rec, rank)
		d.name:SetText(W.SpellName(rec.spell))
		d.name:SetTextColor(ns.TextChanceColor(color))
		d.info:SetText(string.format(L.ALTS_DETAIL_INFO, ns.ProfessionName(rec.skill), rec.req or 0, c.name or e.key))
		for i, rg in ipairs(rec.reagents or {}) do
			local m = d.mats[i]
			if not m then break end
			m.itemID = rg.id
			m.icon:SetTexture(W.ItemIcon(rg.id))
			m.name:SetText(rg.count .. " × " .. (W.ItemName(rg.id) or ("#" .. rg.id)))
			m.have:SetText(string.format(L.ALTS_YOU_HAVE, ns.Bank and ns.Bank.Owned(rg.id) or (W.Count(rg.id) or 0)))
			m:Show()
		end
		d.linkItem:SetShown(rec.product ~= nil)
		for _, bt in ipairs({ d.linkRecipe, d.linkItem, d.linkMats }) do bt:Reskin() end
	end
	return true
end

function A.Refresh(force)
	if not ui or not ui:IsShown() then return end
	local inView = state.key ~= nil and refreshView()
	ui.grid:SetShown(not inView)
	ui.view:SetShown(inView and true or false)
	if not inView then refreshGrid(force) end
end

function A.Open(key)
	state.key, state.skill, state.offset, state.selected, state.search = key, nil, 0, nil, ""
	if ui then ui.view.search:SetText("") end
	A.Refresh()
end

function A.Show(parent)
	if not ui then build(parent) end
	ui:Show()
	A.Refresh()
end
function A.Hide() if ui then ui:Hide() end end
function A.IsShown() return ui and ui:IsShown() or false end
A.UI = function() return ui end
A.State = state

ns.On("SETTINGS", function() if A.IsShown() then A.Refresh() end end)
ns.On("ITEMINFO", function() if A.IsShown() then A.Refresh() end end)
