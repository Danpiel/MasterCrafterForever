-- MasterCrafter Forever · ventana de novedades: carrusel de láminas que sale al entrar con una
-- versión nueva; «No volver a mostrar» la silencia hasta las siguientes novedades. /mcf novedades la reabre.
local ADDON, ns = ...
local L, W = ns.L, ns.W
local N = {}
ns.News = N

N.ID = "1.18"           -- cambia solo cuando hay novedades nuevas que enseñar
local WIDTH, HEIGHT = 580, 430
local CW = WIDTH - 44      -- ancho útil de la lámina
local ROW_H = 26
local ICON = "Interface\\ICONS\\"
local GOLD, GREEN, ORANGE, MUTED = { 1, 0.82, 0 }, { 0.25, 0.86, 0.35 }, { 1, 0.54, 0.36 }, { 0.6, 0.56, 0.45 }

local f
local cur = 1
local dontShow = false

local function margin() return math.floor(ns.Prices.EnchantMargin() * 100 + 0.5) end

-- Láminas. Cada elemento: grid (rejilla de 2 columnas), rows (filas icono · texto · nota), banner, bar, note.
-- (1.19) Tutorial para quien abre MasterCrafter por primera vez (y desde Inicio, «Cómo usar MasterCrafter»)
local function tutorial()
	local list = {
		{ title = L.TUT1_T, body = L.TUT1_B, rows = {
			{ icon = "Interface\\AddOns\\MasterCrafterForever\\Media\\icon", left = L.TUT1_RA, color = GOLD },
			{ icon = ICON .. "Trade_BlackSmithing", left = L.TUT1_RB },
			{ icon = ICON .. "INV_Misc_Map_01", left = L.TUT1_RC, color = GREEN } } },
		{ title = L.TUT2_T, body = L.TUT2_B, rows = {
			{ icon = ICON .. "INV_Misc_Book_09", left = L.TUT2_RA, color = GOLD },
			{ icon = ICON .. "Trade_Engraving", left = L.TUT2_RB },
			{ icon = ICON .. "INV_Misc_Note_06", left = L.TUT2_RC, color = GREEN } } },
		{ title = L.TUT3_T, body = L.TUT3_B, rows = {
			{ icon = ICON .. "INV_Misc_Coin_02", left = L.TUT3_RA, color = GOLD },
			{ icon = ICON .. "INV_Misc_Bag_07", left = L.TUT3_RB },
			{ icon = ICON .. "INV_Misc_Note_01", left = L.TUT3_RC, color = GREEN } } },
		{ title = L.TUT4_T, body = L.TUT4_B, rows = {
			{ icon = ICON .. "INV_Misc_Bag_10", left = L.TUT4_RA, color = GOLD },
			{ icon = ICON .. "INV_Misc_Coin_16", left = L.TUT4_RB },
			{ icon = ICON .. "INV_Letter_15", left = L.TUT4_RC, color = GREEN } } },
		{ title = L.TUT5_T, body = L.TUT5_B, rows = {
			{ icon = ICON .. "INV_Misc_Map_01", left = L.TUT5_RA, color = GOLD },
			{ icon = ICON .. "INV_Misc_Map02", left = L.TUT5_RB },
			{ icon = "Interface\\AddOns\\MasterCrafterForever\\Media\\icon", left = L.TUT5_RC, color = GREEN } } },
		{ title = L.TUT6_T, body = L.TUT6_B, rows = {
			{ icon = ICON .. "INV_Misc_Note_02", left = L.TUT6_RA, color = GOLD },
			{ icon = ICON .. "INV_Crate_07", left = L.TUT6_RB },
			{ icon = ICON .. "INV_Misc_Ribbon_01", left = L.TUT6_RC, color = GREEN } } },
		{ title = L.TUT7_T, body = L.TUT7_B, rows = {
			{ icon = ICON .. "INV_Fabric_Moonrag_01", left = L.TUT7_RA, color = GOLD },
			{ icon = ICON .. "INV_Misc_Note_06", left = L.TUT7_RB },
			{ icon = ICON .. "INV_Misc_Gear_01", left = L.TUT7_RC, color = GREEN } } },
	}
	local out = {}
	for i, s in ipairs(list) do
		out[i] = { kick = string.format(L.TUT_K, i, #list), title = s.title, body = s.body, items = { { kind = "rows", rows = s.rows } } }
	end
	return out
end

local function slides()
	return {
		-- (1.18) vuelve el nombre MasterCrafter Forever (Craftonomics ya existía en CurseForge)
		{ kick = L.NREN_K, title = L.NREN_T, body = L.NREN_B, items = {
			{ kind = "rows", rows = {
				{ icon = "Interface\\AddOns\\MasterCrafterForever\\Media\\icon", left = L.NREN_RA, color = GOLD },
				{ icon = ICON .. "INV_Misc_Note_01", left = L.NREN_RB },
				{ icon = ICON .. "INV_ValentinesCandy", left = L.NREN_RC, color = GREEN },
			} },
		} },
		-- (1.17) cajones saqueados
		{ kick = L.N117_K, title = L.N117_T, body = L.N117_B, items = {
			{ kind = "rows", rows = {
				{ icon = ICON .. "INV_Crate_07", left = L.N117_RA, color = GOLD },
				{ icon = ICON .. "INV_Misc_Bag_10", left = L.N117_RB },
				{ icon = ICON .. "INV_Misc_Ribbon_01", left = L.N117_RC, color = GREEN },
			} },
		} },
		-- (1.16) libranzas del artesano
		{ kick = L.N116_K, title = L.N116_T, body = L.N116_B, items = {
			{ kind = "rows", rows = {
				{ icon = ICON .. "INV_Misc_Map_01", left = L.N116_RA, color = GOLD },
				{ icon = ICON .. "INV_Misc_Bag_10", left = L.N116_RB },
				{ icon = ICON .. "INV_Misc_Book_09", left = L.N116_RC, color = GREEN },
			} },
		} },
		-- (1.15) aviso de cooldowns largos
		{ kick = L.N115_K, title = L.N115_T, body = L.N115_B, items = {
			{ kind = "rows", rows = {
				{ icon = ICON .. "INV_Fabric_Moonrag_01", left = L.N115_RA, color = GOLD },
				{ icon = ICON .. "INV_Misc_Note_01", left = L.N115_RB },
				{ icon = ICON .. "INV_Misc_Gear_01", left = L.N115_RC, color = GREEN },
			} },
		} },
		-- (1.13) vuelve la guía: agradecimiento y novedades
		{ kick = L.N113_K1, title = L.N113_T1, body = L.N113_B1, items = {
			{ kind = "grid", cells = {
				{ ICON .. "INV_Misc_Map_01", L.N113_G1 },
				{ ICON .. "INV_Misc_Coin_16", L.N113_G2 },
				{ ICON .. "INV_Misc_Note_06", L.N113_G3 },
				{ ICON .. "INV_Misc_Book_09", L.N113_G4 },
				{ ICON .. "INV_Misc_Gear_01", L.N113_G5 },
				{ ICON .. "INV_Letter_15", L.N113_G6 },
			} },
		} },
		{ kick = L.N113_G1, title = L.N113_T2, body = L.N113_B2, items = {
			{ kind = "rows", rows = {
				{ icon = ICON .. "INV_Misc_Map_01", left = L.N113_R2A },
				{ icon = ICON .. "INV_Misc_Coin_02", left = L.N113_R2B, color = GOLD },
				{ icon = ICON .. "INV_Misc_Book_11", left = L.N113_R2C, color = GREEN },
			} },
		} },
		{ kick = L.N113_G1, title = L.N113_T3, body = L.N113_B3, items = {
			{ kind = "rows", rows = {
				{ icon = ICON .. "INV_Misc_Note_01", left = L.N113_R3A },
				{ icon = ICON .. "INV_Misc_Bag_10", left = L.N113_R3B },
				{ icon = ICON .. "INV_Misc_Book_09", left = L.N113_R3C, color = GREEN },
			} },
		} },
		{ kick = L.N113_G2, title = L.N113_T4, body = L.N113_B4, items = {
			{ kind = "rows", rows = {
				{ icon = ICON .. "INV_Misc_Bag_08", left = L.N113_R4A },
				{ icon = ICON .. "INV_Enchant_Disenchant", left = L.N113_R4B },
				{ icon = ICON .. "INV_Misc_Coin_16", left = L.N113_R4C, color = GOLD },
			} },
		} },
		{ kick = L.N113_G3, title = L.N113_T5, body = L.N113_B5, items = {
			{ kind = "rows", rows = {
				{ icon = ICON .. "INV_Misc_Note_06", left = L.N113_R5A },
				{ icon = ICON .. "Trade_BlackSmithing", left = L.N113_R5B, color = GREEN },
				{ icon = ICON .. "INV_Misc_Gem_Sapphire_02", left = L.N113_R5C },
			} },
		} },
		{ kick = L.N113_G5, title = L.N113_T6, body = L.N113_B6, items = {
			{ kind = "rows", rows = {
				{ icon = ICON .. "INV_Misc_Gear_01", left = L.N113_R6A },
				{ icon = ICON .. "INV_Enchant_Disenchant", left = L.N113_R6B, color = GREEN },
				{ icon = ICON .. "INV_Letter_15", left = L.N113_R6C, color = GOLD },
			} },
		} },
		-- ¿me invitas a un cafelito?
		{ kick = L.N113_K7, title = L.N113_T7, body = L.N113_B7, items = {
			{ kind = "rows", rows = {
				{ icon = ICON .. "INV_Drink_04", left = L.N113_R7A },
				{ icon = ICON .. "INV_Misc_Coin_01", left = L.N113_R7B, color = GOLD },
				{ icon = ICON .. "INV_ValentinesCandy", left = L.N113_R7C, color = GREEN },
			} },
		} },
	}
end
N.Slides = slides

-------------------------------------------------------------------------------
-- Construcción
-------------------------------------------------------------------------------
local function iconTex(parent, size)
	local t = parent:CreateTexture(nil, "ARTWORK")
	t:SetSize(size, size)
	t:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	return t
end

local function ornaments(fr, size)
	fr.orn = {}
	for i, pt in ipairs({ "TOPLEFT", "TOPRIGHT", "BOTTOMLEFT", "BOTTOMRIGHT" }) do
		local t = fr:CreateTexture(nil, "OVERLAY")
		t:SetSize(size, size)
		t:SetPoint("CENTER", fr, pt, 0, 0)
		t:SetTexture(W.WHITE)
		t:SetVertexColor(1, 0.82, 0, 1)
		t:SetRotation(math.pi / 4)
		fr.orn[i] = t
	end
end

local function goldBorder(fr)
	W.Backdrop(fr, "inset")
	fr:SetBackdropBorderColor(1, 0.82, 0, 1)
end

local build = {}

function build.grid(parent, it)
	local box = CreateFrame("Frame", nil, parent)
	local rows = math.ceil(#it.cells / 2)
	box:SetSize(CW, rows * 34)
	box.cells = {}
	for i, c in ipairs(it.cells) do
		local cell = CreateFrame("Frame", nil, box, "BackdropTemplate")
		cell:SetSize((CW - 8) / 2, 30)
		cell:SetPoint("TOPLEFT", ((i - 1) % 2) * ((CW - 8) / 2 + 8), -math.floor((i - 1) / 2) * 34)
		W.Backdrop(cell, "inset")
		cell.icon = iconTex(cell, 22)
		cell.icon:SetPoint("LEFT", 5, 0)
		cell.icon:SetTexture(c[1])
		cell.text = W.Text(cell, 12)
		cell.text:SetPoint("LEFT", cell.icon, "RIGHT", 8, 0)
		cell.text:SetPoint("RIGHT", -6, 0)
		cell.text:SetText(c[2])
		box.cells[i] = cell
	end
	return box
end

function build.rows(parent, it)
	local box = CreateFrame("Frame", nil, parent, "BackdropTemplate")
	W.Backdrop(box, "inset")
	box:SetSize(CW, #it.rows * ROW_H + 10)
	box.rows = {}
	for i, r in ipairs(it.rows) do
		local row = CreateFrame("Frame", nil, box)
		row:SetSize(CW - 16, ROW_H)
		row:SetPoint("TOPLEFT", 8, -5 - (i - 1) * ROW_H)
		row.spec = r
		row.icon = iconTex(row, 20)
		row.icon:SetPoint("LEFT", 0, 0)
		row.icon:SetTexture(r.icon or W.ItemIcon(r.item))
		row.right = W.Text(row, 11)
		row.right:SetPoint("RIGHT", 0, 0)
		row.right:SetJustifyH("RIGHT")
		if r.toggle then
			row.btn = W.Button(row, L.SHOPW_CRAFTING, 110, 20, function(b)
				b.buying = not b.buying
				b:SetLabel(b.buying and L.SHOPW_BUYING or L.SHOPW_CRAFTING)
			end)
			row.btn:SetPoint("RIGHT", 0, 0)
			row.btn.tip = L.SHOPW_TOGGLE_TIP
		end
		row.left = W.Text(row, 12)
		row.left:SetPoint("LEFT", row.icon, "RIGHT", 8, 0)
		row.left:SetPoint("RIGHT", row.btn or row.right, "LEFT", -8, 0)
		box.rows[i] = row
	end
	return box
end

function build.banner(parent, it)
	local b = CreateFrame("Frame", nil, parent, "BackdropTemplate")
	b:SetSize(CW, 50)
	goldBorder(b)
	b.icon = iconTex(b, 30)
	b.icon:SetPoint("LEFT", 10, 0)
	b.icon:SetTexture(ICON .. "Trade_Engraving")
	b.text = W.Text(b, 12, 1, 0.82, 0)
	b.text:SetPoint("LEFT", b.icon, "RIGHT", 10, 0)
	b.text:SetPoint("RIGHT", -12, 0)
	b.text:SetWordWrap(true)
	b.text:SetText(it.text)
	ornaments(b, 8)
	return b
end

function build.bar(parent)
	local b = CreateFrame("Frame", nil, parent)
	b:SetSize(CW, 10)
	b.seg = {}
	local parts, x = { { "orange", 3 }, { "yellow", 4 }, { "green", 3 }, { "grey", 2 } }, 0
	for i, p in ipairs(parts) do
		local t = b:CreateTexture(nil, "ARTWORK")
		t:SetTexture(W.WHITE)
		t:SetVertexColor(unpack(ns.COLORS[p[1]]))
		local w = CW * p[2] / 12
		t:SetSize(w, 10)
		t:SetPoint("LEFT", x, 0)
		x = x + w
		b.seg[i] = t
	end
	return b
end

function build.totals(parent, it)
	local box = CreateFrame("Frame", nil, parent)
	box:SetSize(CW, 32)
	box.cells = {}
	local w = (CW - 16) / 3
	for i, lab in ipairs(it.labels) do
		local c = CreateFrame("Frame", nil, box, "BackdropTemplate")
		c:SetSize(w, 32)
		c:SetPoint("LEFT", (i - 1) * (w + 8), 0)
		W.Backdrop(c, "inset")
		c.text = W.Text(c, 12, i == 3 and 0.25 or 0.91, i == 3 and 0.86 or 0.89, i == 3 and 0.35 or 0.82)
		c.text:SetPoint("CENTER")
		c.text:SetText(lab)
		box.cells[i] = c
	end
	return box
end

function build.note(parent, it)
	local t = W.Text(parent, 11, unpack(MUTED))
	t:SetWidth(CW)
	t:SetWordWrap(true)
	t:SetText(it.text)
	return t
end

local function buildSlide(i, s, n)
	local p = CreateFrame("Frame", nil, f)
	p:SetPoint("TOPLEFT", 22, -46)
	p:SetPoint("BOTTOMRIGHT", -22, 58)
	p.kick = W.Text(p, 11, unpack(MUTED))
	p.kick:SetPoint("TOPLEFT", 0, 0)
	p.kick:SetText(string.format(L.NEWS_STEP, s.kick, i, n))
	p.title = W.Text(p, 17, 1, 0.82, 0)
	p.title:SetPoint("TOPLEFT", p.kick, "BOTTOMLEFT", 0, -4)
	p.title:SetText(s.title)
	local prev = p.title
	if s.body then
		p.body = W.Text(p, 12, 0.85, 0.8, 0.7)
		p.body:SetPoint("TOPLEFT", p.title, "BOTTOMLEFT", 0, -8)
		p.body:SetWidth(CW)
		p.body:SetWordWrap(true)
		p.body:SetText(s.body)
		prev = p.body
	end
	p.items = {}
	for k, it in ipairs(s.items) do
		local e = build[it.kind](p, it)
		e:SetPoint("TOPLEFT", prev, "BOTTOMLEFT", 0, k == 1 and -12 or -10)
		p.items[k] = e
		prev = e
	end
	p:Hide()
	return p
end

-- nombres e iconos de objetos (llegan tarde la primera vez)
local function refreshItems()
	if not f then return end
	for _, p in ipairs(f.slides) do
		for _, e in ipairs(p.items) do
			for _, row in ipairs(e.rows or {}) do
				local r = row.spec
				if r.item then
					local name = W.ItemName(r.item) or ""
					row.left:SetText(r.leftFmt and string.format(r.leftFmt, name) or name)
					row.icon:SetTexture(W.ItemIcon(r.item))
				else
					row.left:SetText(r.left or "")
				end
				row.right:SetText(r.right or "")
				local c = r.color or MUTED
				row.right:SetTextColor(c[1], c[2], c[3])
			end
		end
	end
end

local function create()
	f = W.Window("MasterCrafterForeverNews", WIDTH, HEIGHT, L.NEWS_TITLE, "DIALOG")
	N.frame = f
	f.ver = W.Text(f, 11, unpack(MUTED))
	f.ver:SetPoint("LEFT", f.title, "RIGHT", 8, 0)
	f.ver:SetText(N.ID)
	ornaments(f, 12)

	f.sets = {}
	f.slides, f.dots = {}, {}

	-- pie: no volver a mostrar · puntos · anterior / siguiente
	f.dont = W.Check(f, L.NEWS_DONT_SHOW, function() return dontShow end, function(v) dontShow = v and true or false end, L.NEWS_DONT_SHOW_TIP)
	f.dont:SetPoint("BOTTOMLEFT", 20, 20)
	f.next = W.Button(f, L.NEWS_NEXT, 110, 22, function()
		if cur >= #f.slides then f:Hide() else N.Go(cur + 1) end
	end)
	f.next:SetPoint("BOTTOMRIGHT", -18, 16)
	f.prev = W.Button(f, L.NEWS_PREV, 100, 22, function() N.Go(cur - 1) end)
	f.prev:SetPoint("RIGHT", f.next, "LEFT", -6, 0)
	f:EnableMouseWheel(true)
	f:SetScript("OnMouseWheel", function(_, delta) N.Go(cur - delta) end)
	f:HookScript("OnHide", function()
		if N.kind == "TUT" then ns.db.tutorialSeen = true return end
		if dontShow then ns.db.newsSeen = N.ID end
		ns.db.skinsSeen = N.SKINS_ID   -- las skins ya van en estas tarjetas
	end)
	local reskin = f.Reskin
	function f:Reskin()
		reskin(self)
		self.dont:Refresh(); self.next:Reskin(); self.prev:Reskin()
	end
	ns.On("ITEMINFO", function() if f:IsShown() then refreshItems() end end)
end

-- (1.19) dos juegos de láminas en la misma ventana: novedades (NEWS) y tutorial (TUT)
N.kind = "NEWS"
local function useSet(k)
	if not f then create() end
	N.kind = k
	if not f.sets[k] then
		local list = k == "TUT" and tutorial() or slides()
		local set = { slides = {}, dots = {} }
		for i, s in ipairs(list) do set.slides[i] = buildSlide(i, s, #list) end
		local n = #list
		for i = 1, n do
			local d = CreateFrame("Button", nil, f)
			d:SetSize(10, 10)
			d:SetPoint("BOTTOM", f, "BOTTOM", (i - (n + 1) / 2) * 16, 46)
			d.tex = d:CreateTexture(nil, "ARTWORK")
			d.tex:SetAllPoints()
			d.tex:SetTexture(W.WHITE)
			d.tex:SetRotation(math.pi / 4)
			d:SetScript("OnClick", function() N.Go(i) end)
			set.dots[i] = d
		end
		f.sets[k] = set
	end
	for key, set in pairs(f.sets) do
		if key ~= k then
			for _, p in ipairs(set.slides) do p:Hide() end
			for _, d in ipairs(set.dots) do d:Hide() end
		end
	end
	f.slides, f.dots = f.sets[k].slides, f.sets[k].dots
	for _, d in ipairs(f.dots) do d:Show() end
	f.title:SetText(k == "TUT" and L.TUT_TITLE or L.NEWS_TITLE)
	f.ver:SetText(k == "TUT" and "" or N.ID)
	f.dont:SetShown(k ~= "TUT")
end

function N.Go(i)
	if not f then create() end
	cur = math.max(1, math.min(#f.slides, i))
	for k, p in ipairs(f.slides) do p:SetShown(k == cur) end
	for k, d in ipairs(f.dots) do
		if k == cur then d.tex:SetVertexColor(1, 0.82, 0, 1) else d.tex:SetVertexColor(0.35, 0.28, 0.14, 1) end
	end
	f.prev:SetShown(cur > 1)
	f.next:SetLabel(cur == #f.slides and L.NEWS_DONE or L.NEWS_NEXT)
end

function N.Current() return cur end

function N.Show()
	useSet("NEWS")
	dontShow = ns.db.newsSeen == N.ID
	f.dont:Refresh()
	refreshItems()
	N.Go(1)
	f:Show()
end

function N.Hide() if f then f:Hide() end end

-- (1.19) tutorial: desde Inicio, y solo la primera vez que alguien abre MasterCrafter
function N.ShowTutorial()
	useSet("TUT")
	refreshItems()
	N.Go(1)
	f:Show()
end
function N.MaybeTutorial()
	if ns.db and not ns.db.tutorialSeen and not (f and f:IsShown()) then
		if C_Timer then C_Timer.After(0.3, function() if not ns.db.tutorialSeen then N.ShowTutorial() end end) else N.ShowTutorial() end
	end
end
function N.Toggle() if f and f:IsShown() then f:Hide() else N.Show() end end
function N.ShouldShow() return ns.db and ns.db.newsSeen ~= N.ID end

-------------------------------------------------------------------------------
-- Aviso de skins nuevas (1.4): sale una vez; cada ejemplo se aplica con un clic
-------------------------------------------------------------------------------
N.SKINS_ID = "1.5"
local sk
function N.ShowSkins()
	if not sk then
		sk = W.Window("MasterCrafterForeverNewSkins", 420, 250, L.NEWSKINS_TITLE, "DIALOG")
		sk.body = W.Text(sk, 12)
		sk.body:SetPoint("TOPLEFT", 18, -50)
		sk.body:SetPoint("RIGHT", -18, 0)
		sk.body:SetWordWrap(true)
		sk.body:SetText(L.NEWSKINS_BODY)
		sk.cards = W.SkinCards(sk, {
			{ value = "NOCHE", label = L.SKIN_NOCHE, tip = L.SKIN_NOCHE_TIP },
			{ value = "FORJA", label = L.SKIN_FORJA, tip = L.SKIN_FORJA_TIP },
			{ value = "GRAFITO", label = L.SKIN_GRAFITO, tip = L.SKIN_GRAFITO_TIP },
		}, function() return ns.P.general.skin end, function(v) ns.P.general.skin = v ns.Fire("SETTINGS") end, 3, 120)
		sk.cards:SetPoint("TOP", 0, -92)
		sk.ok = W.Button(sk, L.NEWS_DONE, 110, 24, function() sk:Hide() end)
		sk.ok:SetPoint("BOTTOMRIGHT", -16, 14)
		sk.opts = W.Button(sk, L.NEWSKINS_MORE, 150, 24, function() sk:Hide() if ns.Options and ns.Options.Open then ns.Options.Open("general") end end)
		sk.opts:SetPoint("RIGHT", sk.ok, "LEFT", -8, 0)
		sk:HookScript("OnHide", function() ns.db.skinsSeen = N.SKINS_ID end)
		ns.On("SETTINGS", function()
			if sk:IsShown() then sk:Reskin() sk.ok:Reskin() sk.opts:Reskin() sk.cards:Refresh() end
		end)
	end
	sk:Reskin() sk.ok:Reskin() sk.opts:Reskin() sk.cards:Refresh()
	sk:Show()
	sk:Raise()
end
function N.ShouldShowSkins() return ns.db and ns.db.skinsSeen ~= N.SKINS_ID end

-- al entrar: unos segundos después, si hay novedades sin silenciar y no estás en combate
ns.On("LOGIN", function()
	-- (1.19) instalación nueva: en vez de las novedades, el tutorial al abrir MasterCrafter por primera vez;
	-- quien ya lo usaba no lo ve solo (lo tiene en Inicio)
	if ns.freshInstall then
		ns.freshInstall = nil
		ns.db.newsSeen, ns.db.skinsSeen = N.ID, N.SKINS_ID
	elseif ns.db.tutorialSeen == nil then
		ns.db.tutorialSeen = true
	end
	C_Timer.After(4, function()
		if InCombatLockdown() then return end
		if N.ShouldShow() then N.Show()
		elseif N.ShouldShowSkins() then N.ShowSkins() end
	end)
end)
