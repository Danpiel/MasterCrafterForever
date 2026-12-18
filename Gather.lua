-- MasterCrafter Forever · profesiones de recolección (herboristería, minería-vetas, desuello y pesca):
-- lista de lo que se recoge ordenada por habilidad con los colores del juego, y detalle con qué es,
-- cuándo sube, dónde encontrarlo (zonas por nivel), a cuánto se vende y en qué se usa.
local ADDON, ns = ...
local L, W = ns.L, ns.W
local G = {}
ns.Gather = G

G.SKILLS = { 182, 186, 393, 356 }            -- herboristería, minería, desuello, pesca
G.ONLY = { [182] = true, [393] = true, [356] = true } -- solo recolección (minería también funde)
G.KIND_OF = { [182] = "HERB", [186] = "ORE", [393] = "SKIN" }

local ROW_H, ROWS = 22, 19
local LIST_W = 340
local WHITE_C = { 1, 1, 1 }
local MUTED = { 0.6, 0.58, 0.52 }

-------------------------------------------------------------------------------
-- Datos
-------------------------------------------------------------------------------
-- ¿Se ve la lista de recolección para esta profesión? Minería: solo en la ficha «Vetas».
function G.IsView(skill)
	-- las de recolección tienen también su fabricación (Fundición, Jardinería, Curtido, Cebo y aparejos)
	if ns.CRAFT_SPELL[skill] and ns.Recipes[skill] then return ns.GatherViewMode(skill) ~= "CRAFT" end
	if G.ONLY[skill] then return true end
	return false
end

function G.Entry(skill, id)
	local d = ns.GatherData and ns.GatherData[skill]
	local e = d and d[id]
	if not e then return nil end
	return { id = id, skill = skill, req = e[1], kind = e[2], lvlMin = e[3], lvlMax = e[4] }
end

-- Profesión de recolección que consigue este objeto (la primera que lo tenga)
function G.SkillFor(id)
	for _, s in ipairs(G.SKILLS) do
		if ns.GatherData and ns.GatherData[s] and ns.GatherData[s][id] then return s end
	end
end

-- Color según el umbral del juego: rojo (no puedes), naranja (+25), amarillo (+50), verde (+100) y blanco (ya no sube)
function G.Color(req, rank)
	if not rank then return ns.COLORS.unknown, "unknown" end
	if rank < req then return ns.COLORS.red, "red" end
	if rank < req + 25 then return ns.COLORS.orange, "orange" end
	if rank < req + 50 then return ns.COLORS.yellow, "yellow" end
	if rank < req + 100 then return ns.COLORS.green, "green" end
	return WHITE_C, "white"
end

function G.CanGather(id)
	local s = G.SkillFor(id)
	if not s then return false end
	local rank = ns.SkillOf(s)
	local e = G.Entry(s, id)
	return rank ~= nil and e ~= nil and rank >= e.req, s, e
end

function G.List(skill, search)
	local out = {}
	search = search and search:lower() or ""
	for id, e in pairs(ns.GatherData and ns.GatherData[skill] or {}) do
		local name = W.ItemName(id)
		if search == "" or (name and name:lower():find(search, 1, true)) then
			out[#out + 1] = { id = id, req = e[1], kind = e[2], name = name or ("#" .. id) }
		end
	end
	table.sort(out, function(a, b)
		if a.req ~= b.req then return a.req < b.req end
		return a.name < b.name
	end)
	return out
end

-- Zonas ordenadas por nivel (la de menor nivel primero)
function G.Zones(id)
	local z = ns.GatherZones and ns.GatherZones[id]
	local out = {}
	if not z then return out end
	for i = 1, #z, 2 do
		local area = z[i]
		local lv = ns.ZoneLevels and ns.ZoneLevels[area]
		out[#out + 1] = { area = area, share = z[i + 1], min = lv and lv[1], max = lv and lv[2] }
	end
	table.sort(out, function(a, b)
		local am, bm = a.min or 999, b.min or 999
		if am ~= bm then return am < bm end
		return (a.share or 0) > (b.share or 0)
	end)
	return out
end

-- En qué recetas se usa: { {skill, n, {hechizos}} } ordenado por número de recetas
local usesCache
function G.Uses(id)
	if not usesCache then
		usesCache = {}
		for skill, list in pairs(ns.Recipes or {}) do
			for spell, r in pairs(list) do
				local rg = (ns.P.recipes.showSeason or bit.band(r[8], 1) == 0) and r[9] or {}
				for i = 1, #rg, 2 do
					local item = rg[i]
					usesCache[item] = usesCache[item] or {}
					local t = usesCache[item][skill] or {}
					t[#t + 1] = { spell = spell, req = r[1] }
					usesCache[item][skill] = t
				end
			end
		end
	end
	local out = {}
	for skill, spells in pairs(usesCache[id] or {}) do
		table.sort(spells, function(a, b) if a.req ~= b.req then return a.req < b.req end return a.spell < b.spell end)
		out[#out + 1] = { skill = skill, n = #spells, spells = spells }
	end
	table.sort(out, function(a, b) if a.n ~= b.n then return a.n > b.n end return a.skill < b.skill end)
	return out
end

-- la opción de recetas de temporada cambia los usos
ns.On("SETTINGS", function() usesCache = nil end)

-------------------------------------------------------------------------------
-- Interfaz
-------------------------------------------------------------------------------
local p            -- panel dentro del libro
local state = { selected = {}, offset = 0 }
local list = {}

local function rowClick(self)
	if IsModifiedClick and IsModifiedClick("CHATLINK") and self.id then
		ns.Book.InsertLink(ns.Book.ItemLink(self.id))
		return
	end
	state.selected[p.skill] = self.id
	G.Refresh()
end

local function createRow(parent, i)
	local r = CreateFrame("Button", nil, parent)
	r:SetHeight(ROW_H)
	r:SetPoint("TOPLEFT", 4, -4 - (i - 1) * ROW_H)
	r:SetPoint("RIGHT", parent, "RIGHT", -10, 0)
	r.hl = r:CreateTexture(nil, "BACKGROUND")
	r.hl:SetAllPoints()
	r.hl:SetTexture(W.WHITE)
	r.hl:SetVertexColor(1, 0.82, 0, 0.12)
	r.icon = r:CreateTexture(nil, "ARTWORK")
	r.icon:SetSize(18, 18)
	r.icon:SetPoint("LEFT", 4, 0)
	r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	r.req = W.Text(r, 11, unpack(MUTED))
	r.req:SetPoint("RIGHT", -6, 0)
	r.req:SetJustifyH("RIGHT")
	r.name = W.Text(r, 12)
	r.name:SetPoint("LEFT", r.icon, "RIGHT", 6, 0)
	r.name:SetPoint("RIGHT", r.req, "LEFT", -6, 0)
	r:SetScript("OnClick", rowClick)
	r:SetScript("OnEnter", function(self)
		if not self.id then return end
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		if GameTooltip.SetItemByID then GameTooltip:SetItemByID(self.id) else GameTooltip:SetText(self.name:GetText() or "") end
		GameTooltip:Show()
	end)
	r:SetScript("OnLeave", function() GameTooltip:Hide() end)
	return r
end

local function section(parent, text)
	local t = W.Text(parent, 11, 0.73, 0.65, 0.49)
	t:SetText(text)
	return t
end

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
	d.icon:SetSize(40, 40)
	d.icon:SetPoint("TOPLEFT", 12, -12)
	d.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	d.iconHit = CreateFrame("Button", nil, c)
	d.iconHit:SetAllPoints(d.icon)
	d.iconHit:SetScript("OnEnter", function(self)
		if not d.id then return end
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		if GameTooltip.SetItemByID then GameTooltip:SetItemByID(d.id) end
		GameTooltip:Show()
	end)
	d.iconHit:SetScript("OnLeave", function() GameTooltip:Hide() end)
	d.iconHit:SetScript("OnClick", function()
		if d.id and IsModifiedClick and IsModifiedClick("CHATLINK") then ns.Book.InsertLink(ns.Book.ItemLink(d.id)) end
	end)
	d.name = W.Text(c, 16, 1, 0.82, 0)
	d.name:SetPoint("TOPLEFT", d.icon, "TOPRIGHT", 10, -2)
	d.kind = W.Text(c, 11, unpack(MUTED))
	d.kind:SetPoint("TOPLEFT", d.name, "BOTTOMLEFT", 0, -4)
	d.req = W.Text(c, 12)
	d.req:SetPoint("TOPRIGHT", c, "TOPRIGHT", -12, -14)
	d.req:SetJustifyH("RIGHT")
	d.desc = W.Text(c, 12, 0.85, 0.8, 0.7)
	d.desc:SetWordWrap(true)
	d.desc:SetPoint("TOPLEFT", d.icon, "BOTTOMLEFT", 0, -10)
	d.desc:SetPoint("RIGHT", c, "RIGHT", -12, 0)

	-- cuándo sube habilidad
	d.barBox = CreateFrame("Frame", nil, c, "BackdropTemplate")
	d.barBox:SetHeight(52)
	d.barTitle = section(d.barBox, L.GT_WHEN)
	d.barTitle:SetPoint("TOPLEFT", 8, -6)
	d.bar = CreateFrame("Frame", nil, d.barBox)
	d.bar:SetHeight(8)
	d.bar:SetPoint("TOPLEFT", 8, -24)
	d.bar:SetPoint("RIGHT", d.barBox, "RIGHT", -8, 0)
	d.seg, d.lab = {}, {}
	local cols = { ns.COLORS.orange, ns.COLORS.yellow, ns.COLORS.green, { 0.85, 0.85, 0.85 } }
	for i = 1, 4 do
		local t = d.bar:CreateTexture(nil, "ARTWORK")
		t:SetTexture(W.WHITE)
		t:SetVertexColor(cols[i][1], cols[i][2], cols[i][3])
		d.seg[i] = t
		d.lab[i] = W.Text(d.bar, 10, unpack(MUTED))
	end
	d.mark = d.bar:CreateTexture(nil, "OVERLAY")
	d.mark:SetTexture(W.WHITE)
	d.mark:SetSize(2, 16)

	d.extra = W.Text(c, 11, 0.85, 0.8, 0.7)   -- nivel de las bestias (desuello)
	d.price = W.Text(c, 12)
	-- dónde encontrarlo
	d.locBox = CreateFrame("Frame", nil, c, "BackdropTemplate")
	d.locTitle = section(d.locBox, L.GT_WHERE)
	d.locTitle:SetPoint("TOPLEFT", 8, -6)
	d.locRows = {}
	-- en qué se usa
	d.useBox = CreateFrame("Frame", nil, c, "BackdropTemplate")
	d.useTitle = section(d.useBox, L.GT_USES)
	d.useTitle:SetPoint("TOPLEFT", 8, -6)
	d.useRows = {}
	return d
end

local function locRow(d, i)
	local r = d.locRows[i]
	if r then return r end
	r = CreateFrame("Button", nil, d.locBox)
	r:SetHeight(18)
	r.pin = r:CreateTexture(nil, "ARTWORK")
	r.pin:SetSize(12, 12)
	r.pin:SetPoint("LEFT", 0, 0)
	if not pcall(r.pin.SetAtlas, r.pin, "Waypoint-MapPin-Untracked", false) or not r.pin:GetAtlas() then
		r.pin:SetTexture("Interface\\Minimap\\Tracking\\None")
	end
	r.lv = W.Text(r, 11, unpack(MUTED))
	r.lv:SetPoint("RIGHT", 0, 0)
	r.lv:SetJustifyH("RIGHT")
	r.text = W.Text(r, 12)
	r.text:SetPoint("LEFT", r.pin, "RIGHT", 6, 0)
	r.text:SetPoint("RIGHT", r.lv, "LEFT", -6, 0)
	r:SetScript("OnClick", function(self) if self.area then ns.ShowOnMap(nil, self.area, self.zone) end end)
	r:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText(L.GT_MAP_TIP, 1, 1, 1, 1, true)
		GameTooltip:Show()
	end)
	r:SetScript("OnLeave", function() GameTooltip:Hide() end)
	d.locRows[i] = r
	return r
end

local function useRow(d, i)
	local r = d.useRows[i]
	if r then return r end
	r = CreateFrame("Button", nil, d.useBox)
	r:SetHeight(18)
	r.icon = r:CreateTexture(nil, "ARTWORK")
	r.icon:SetSize(14, 14)
	r.icon:SetPoint("LEFT", 0, 0)
	r.right = W.Text(r, 11, unpack(MUTED))
	r.right:SetPoint("RIGHT", 0, 0)
	r.right:SetJustifyH("RIGHT")
	r.text = W.Text(r, 12)
	r.text:SetPoint("LEFT", r.icon, "RIGHT", 6, 0)
	r.text:SetPoint("RIGHT", r.right, "LEFT", -6, 0)
	r:SetScript("OnClick", function(self)
		if self.spell then ns.Book.Select(self.spell)
		elseif self.skill then ns.Book.Show(self.skill) end
	end)
	r:SetScript("OnEnter", function(self)
		if not self.spell then return end
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		local rec = ns.GetRecipe(self.spell)
		if rec and ns.Book.RecipeTooltip then ns.Book.RecipeTooltip(self, rec) else GameTooltip:SetText(W.SpellName(self.spell)) end
		GameTooltip:Show()
	end)
	r:SetScript("OnLeave", function() GameTooltip:Hide() end)
	d.useRows[i] = r
	return r
end

local function fillDetail(d, skill, id)
	local e = id and G.Entry(skill, id)
	d.id = id
	d.c:SetWidth(math.max(300, (d:GetWidth() or 420) - 2))
	if not e then
		d.c:Hide()
		return
	end
	d.c:Show()
	local rank = ns.SkillOf(skill)
	local col = G.Color(e.req, rank)
	d.icon:SetTexture(W.ItemIcon(id))
	d.name:SetText(W.ItemName(id) or ("#" .. id))
	local q = ns.Items and ns.Items[id] and ns.Items[id][4]
	local qc = q and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
	if qc then d.name:SetTextColor(qc.r, qc.g, qc.b) else d.name:SetTextColor(1, 0.82, 0) end
	d.kind:SetText((L["GT_K_" .. e.kind] or e.kind) .. " · " .. ns.ProfessionName(skill))
	d.req:SetText(string.format(L.GT_REQ, e.req))
	d.req:SetTextColor(col[1], col[2], col[3])
	d.desc:SetText(L["GT_D_" .. e.kind] or "")

	local y = -12 - 40 - 10 - math.max(14, d.desc:GetStringHeight() or 14) - 10
	-- barra de umbrales
	d.barBox:ClearAllPoints()
	d.barBox:SetPoint("TOPLEFT", d.c, "TOPLEFT", 12, y)
	d.barBox:SetPoint("RIGHT", d.c, "RIGHT", -12, 0)
	W.Backdrop(d.barBox, "inset")
	local w = (d.c:GetWidth() or 400) - 24 - 16
	local span = 110
	local edges = { 0, 25, 50, 100, 110 }
	for i = 1, 4 do
		local x0, x1 = edges[i] / span * w, edges[i + 1] / span * w
		d.seg[i]:ClearAllPoints()
		d.seg[i]:SetPoint("TOPLEFT", d.bar, "TOPLEFT", x0, 0)
		d.seg[i]:SetSize(math.max(1, x1 - x0), 8)
		d.lab[i]:ClearAllPoints()
		d.lab[i]:SetPoint("TOP", d.bar, "TOPLEFT", x0, -10)
		d.lab[i]:SetText(e.req + edges[i])
	end
	if rank and rank >= e.req then
		d.mark:Show()
		d.mark:ClearAllPoints()
		d.mark:SetPoint("CENTER", d.bar, "LEFT", math.min(span, rank - e.req) / span * w, 0)
	else
		d.mark:Hide()
	end
	y = y - 52 - 10

	-- bestias (desuello) y precio de venta
	if e.lvlMin then
		d.extra:SetText(string.format(L.GT_BEASTS, e.lvlMin, e.lvlMax or e.lvlMin))
		d.extra:ClearAllPoints()
		d.extra:SetPoint("TOPLEFT", d.c, "TOPLEFT", 14, y)
		d.extra:Show()
		y = y - 18
	else
		d.extra:Hide()
	end
	local ah = ns.Prices.AH(id)
	d.price:SetText(ah and string.format(L.GT_SELLS, ns.Coins(ah, false, true)) or ("" .. ns.MC() .. "" .. L.GT_NO_PRICE .. "|r"))
	d.price:ClearAllPoints()
	d.price:SetPoint("TOPLEFT", d.c, "TOPLEFT", 14, y)
	y = y - 24

	-- zonas
	local zones = G.Zones(id)
	d.locBox:ClearAllPoints()
	d.locBox:SetPoint("TOPLEFT", d.c, "TOPLEFT", 12, y)
	d.locBox:SetPoint("RIGHT", d.c, "RIGHT", -12, 0)
	W.Backdrop(d.locBox, "inset")
	local n = 0
	for _, z in ipairs(zones) do
		n = n + 1
		local r = locRow(d, n)
		r.area = z.area
		r.zone = ns.AreaName(z.area) or (ns.ZoneNames and ns.ZoneNames[z.area]) or ("#" .. z.area)
		r.text:SetText(r.zone)
		r.lv:SetText(z.min and (z.min == z.max and z.min or (z.min .. "–" .. z.max)) or "")
		local zc = (rank and z.min) and G.Color(e.req, rank) or nil
		r:ClearAllPoints()
		r:SetPoint("TOPLEFT", d.locBox, "TOPLEFT", 10, -22 - (n - 1) * 18)
		r:SetPoint("RIGHT", d.locBox, "RIGHT", -10, 0)
		r:Show()
	end
	for j = n + 1, #d.locRows do d.locRows[j]:Hide() end
	if n == 0 then
		local r = locRow(d, 1)
		r.area = nil
		r.text:SetText("" .. ns.MC() .. "" .. L.GT_NO_ZONES .. "|r")
		r.lv:SetText("")
		r:ClearAllPoints()
		r:SetPoint("TOPLEFT", d.locBox, "TOPLEFT", 10, -22)
		r:SetPoint("RIGHT", d.locBox, "RIGHT", -10, 0)
		r:Show()
		n = 1
	end
	d.locBox:SetHeight(28 + n * 18)
	y = y - (28 + n * 18) - 10

	-- usos
	local uses = G.Uses(id)
	d.useBox:ClearAllPoints()
	d.useBox:SetPoint("TOPLEFT", d.c, "TOPLEFT", 12, y)
	d.useBox:SetPoint("RIGHT", d.c, "RIGHT", -12, 0)
	W.Backdrop(d.useBox, "inset")
	local m = 0
	for _, u in ipairs(uses) do
		m = m + 1
		local r = useRow(d, m)
		r.spell, r.skill = nil, u.skill
		r.icon:SetTexture(ns.PROF_ICON[u.skill] or 134400)
		r.text:SetText("|cffffd100" .. ns.ProfessionName(u.skill) .. "|r")
		r.right:SetText(string.format(L.GT_N_RECIPES, u.n))
		r:ClearAllPoints()
		r:SetPoint("TOPLEFT", d.useBox, "TOPLEFT", 10, -22 - (m - 1) * 18)
		r:SetPoint("RIGHT", d.useBox, "RIGHT", -10, 0)
		r:Show()
		for k = 1, math.min(4, #u.spells) do
			m = m + 1
			local s = u.spells[k]
			local rr = useRow(d, m)
			rr.spell, rr.skill = s.spell, nil
			rr.icon:SetTexture(nil)
			local rec = ns.GetRecipe(s.spell)
			local known = ns.IsKnown(s.spell)
			rr.text:SetText((known and "" or "" .. ns.MC() .. "") .. "   " .. W.SpellName(s.spell) .. (known and "" or "|r"))
			rr.right:SetText(rec and rec.req or "")
			rr:ClearAllPoints()
			rr:SetPoint("TOPLEFT", d.useBox, "TOPLEFT", 10, -22 - (m - 1) * 18)
			rr:SetPoint("RIGHT", d.useBox, "RIGHT", -10, 0)
			rr:Show()
		end
		if #u.spells > 4 then
			m = m + 1
			local rr = useRow(d, m)
			rr.spell, rr.skill = nil, u.skill
			rr.icon:SetTexture(nil)
			rr.text:SetText("" .. ns.MC() .. "   " .. string.format(L.MORE_FMT, #u.spells - 4) .. "|r")
			rr.right:SetText("")
			rr:ClearAllPoints()
			rr:SetPoint("TOPLEFT", d.useBox, "TOPLEFT", 10, -22 - (m - 1) * 18)
			rr:SetPoint("RIGHT", d.useBox, "RIGHT", -10, 0)
			rr:Show()
		end
	end
	if m == 0 then
		m = 1
		local r = useRow(d, 1)
		r.spell, r.skill = nil, nil
		r.icon:SetTexture(nil)
		r.text:SetText("" .. ns.MC() .. "" .. L.GT_NO_USES .. "|r")
		r.right:SetText("")
		r:ClearAllPoints()
		r:SetPoint("TOPLEFT", d.useBox, "TOPLEFT", 10, -22)
		r:SetPoint("RIGHT", d.useBox, "RIGHT", -10, 0)
		r:Show()
	end
	for j = m + 1, #d.useRows do d.useRows[j]:Hide() end
	d.useBox:SetHeight(28 + m * 18)
	y = y - (28 + m * 18) - 12
	d.c:SetHeight(-y)
	local max = math.max(0, d.c:GetHeight() - (d.sf:GetHeight() or 0))
	if (d.sf:GetVerticalScroll() or 0) > max then d.sf:SetVerticalScroll(max) end
end

local function create(book)
	p = CreateFrame("Frame", nil, book)
	G.panel = p
	p.listBox = CreateFrame("Frame", nil, p, "BackdropTemplate")
	p.listBox:SetSize(LIST_W, ROWS * ROW_H + 8)
	p.listBox:EnableMouseWheel(true)
	p.listBox:SetScript("OnMouseWheel", function(_, delta)
		state.offset = math.max(0, math.min(math.max(0, #list - ROWS), state.offset - delta * 3))
		G.RefreshList()
	end)
	p.rows = {}
	for i = 1, ROWS do p.rows[i] = createRow(p.listBox, i) end
	p.thumb = p.listBox:CreateTexture(nil, "OVERLAY")
	p.thumb:SetTexture(W.WHITE)
	p.thumb:SetWidth(4)
	p.thumb:SetAlpha(0)   -- sustituida por la barra arrastrable
	p.sbar = W.ScrollBar(p.listBox, function() return state.offset, math.max(0, #list - ROWS), ROWS end,
		function(v) local o = math.floor(v + 0.5) if o ~= state.offset then state.offset = o G.RefreshList() end end)
	p.sbar:SetPoint("TOPRIGHT", -2, -4)
	p.sbar:SetPoint("BOTTOMRIGHT", -2, 4)
	p.count = W.Text(p, 11, unpack(MUTED))
	p.count:SetPoint("TOPLEFT", p.listBox, "BOTTOMLEFT", 2, -6)
	p.legend = W.Text(p, 11)
	p.legend:SetPoint("TOPRIGHT", p, "BOTTOMRIGHT", -2, 22)
	p.legend:SetJustifyH("RIGHT")
	p.badge = CreateFrame("Frame", nil, p, "BackdropTemplate")
	p.badge:SetSize(110, 20)
	p.badge.text = W.Text(p.badge, 11, 0.37, 0.86, 0.42)
	p.badge.text:SetPoint("CENTER")
	p.badge.text:SetJustifyH("CENTER")
	p.badge.text:SetText(L.GT_BADGE)
	p.detail = buildDetail(p)
	p.detail:SetPoint("TOPLEFT", p.listBox, "TOPRIGHT", 10, 0)
	p.detail:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", 0, 30)
	ns.On("ITEMINFO", function() if p:IsShown() then G.Refresh() end end)
	ns.On("PRICES", function() if p:IsShown() then G.Refresh() end end)
end

function G.RefreshList()
	if not p then return end
	local rank = ns.SkillOf(p.skill)
	for i = 1, ROWS do
		local r, e = p.rows[i], list[state.offset + i]
		if e then
			r.id = e.id
			r.icon:SetTexture(W.ItemIcon(e.id))
			r.name:SetText(W.ItemName(e.id) or ("#" .. e.id))
			local c = G.Color(e.req, rank)
			r.name:SetTextColor(c[1], c[2], c[3])
			r.req:SetText(e.req)
			r.hl:SetShown(state.selected[p.skill] == e.id)
			r:Show()
		else
			r.id = nil
			r:Hide()
		end
	end
	local total = #list
	if total > ROWS then
		p.thumb:Show()
		local h = p.listBox:GetHeight() - 8
		local th = math.max(20, h * ROWS / total)
		p.thumb:SetHeight(th)
		p.thumb:ClearAllPoints()
		p.thumb:SetPoint("TOPRIGHT", p.listBox, "TOPRIGHT", -4, -4 - (h - th) * state.offset / (total - ROWS))
		p.thumb:SetVertexColor(W.Accent())
	else
		p.thumb:Hide()
	end
	p.count:SetText(string.format(L.GT_COUNT, total))
end

function G.Refresh()
	if not p or not p:IsShown() then return end
	local skill = p.skill
	list = G.List(skill, ns.Book.SearchText and ns.Book.SearchText() or "")
	if state.offset > math.max(0, #list - ROWS) then state.offset = math.max(0, #list - ROWS) end
	local sel = state.selected[skill]
	local found = false
	for _, e in ipairs(list) do if e.id == sel then found = true break end end
	if not found then
		-- por defecto: lo primero que aún te sube; si no, lo primero de la lista
		local rank = ns.SkillOf(skill)
		sel = list[1] and list[1].id
		for _, e in ipairs(list) do
			local _, key = G.Color(e.req, rank)
			if key == "orange" or key == "yellow" then sel = e.id break end
		end
		state.selected[skill] = sel
	end
	W.Backdrop(p.listBox, "inset")
	W.Backdrop(p.detail, "inset")
	W.Backdrop(p.badge, "inset")
	p.badge:SetBackdropBorderColor(0.16, 0.42, 0.19, 1)
	G.RefreshList()
	fillDetail(p.detail, skill, sel)
	p.legend:SetText(L.GT_LEGEND)
end

-- Muestra la vista dentro del libro (en lugar de la lista de recetas y el detalle)
function G.Show(book, skill, top)
	if not p then create(book) end
	if p.skill ~= skill then state.offset = 0 end
	p.skill = skill
	p:ClearAllPoints()
	p:SetPoint("TOPLEFT", book, "TOPLEFT", 14, top)
	p:SetPoint("BOTTOMRIGHT", book, "BOTTOMRIGHT", -14, 0)
	p.listBox:ClearAllPoints()
	p.listBox:SetPoint("TOPLEFT", 0, 0)
	p.badge:ClearAllPoints()
	p.badge:SetPoint("BOTTOMRIGHT", p, "TOPRIGHT", 0, 6)
	p:Show()
	G.Refresh()
end

function G.Hide() if p then p:Hide() end end
function G.Select(id) if p then state.selected[p.skill] = id G.Refresh() end end
function G.Selected() return p and state.selected[p.skill] end
