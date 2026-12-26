-- MasterCrafter Forever · ventana de opciones (pestañas arriba, Avanzado plegable, vista previa en vivo)
local ADDON, ns = ...
local L, W = ns.L, ns.W
local O = {}
ns.Options = O

local WIDTH, HEIGHT = 560, 640
local TABS = { "general", "recipes", "prices", "profiles" }
local f, current
local pages = {}

-------------------------------------------------------------------------------
-- Página con desplazamiento y colocación secuencial
-------------------------------------------------------------------------------
local function newPage(parent)
	local sf = CreateFrame("ScrollFrame", nil, parent)
	sf:SetPoint("TOPLEFT", 16, -78)
	sf:SetPoint("BOTTOMRIGHT", -16, 48)
	local child = CreateFrame("Frame", nil, sf)
	child:SetSize(WIDTH - 40, 10)
	sf:SetScrollChild(child)
	sf:EnableMouseWheel(true)
	sf:SetScript("OnMouseWheel", function(self, d)
		local max = math.max(0, child:GetHeight() - self:GetHeight())
		self:SetVerticalScroll(math.max(0, math.min(max, self:GetVerticalScroll() - d * 30)))
	end)
	local page = { sf = sf, c = child, y = 0, widgets = {}, adv = {} }
	page.sbar = W.ScrollFor(sf, child, parent)
	page.sbar:ClearAllPoints()
	page.sbar:SetPoint("TOPLEFT", sf, "TOPRIGHT", 4, 0)
	page.sbar:SetPoint("BOTTOMLEFT", sf, "BOTTOMRIGHT", 4, 0)
	sf:Hide()

	function page:Place(w, h, indent, advanced)
		w:ClearAllPoints()
		w:SetPoint("TOPLEFT", self.c, "TOPLEFT", indent or 0, -self.y)
		self.y = self.y + (h or 24)
		self.c:SetHeight(self.y + 10)
		self.widgets[#self.widgets + 1] = w
		if advanced then self.adv[#self.adv + 1] = w end
		return w
	end
	function page:Header(text, advanced)
		local fs = W.Text(self.c, 13, 1, 0.82, 0)
		fs:SetText(text)
		self.y = self.y + 6
		return self:Place(fs, 22, 0, advanced)
	end
	function page:Note(text, advanced)
		local fs = W.Text(self.c, 11, 0.6, 0.58, 0.52)
		fs:SetWidth(WIDTH - 60)
		fs:SetWordWrap(true)
		fs:SetText(text)
		return self:Place(fs, math.max(16, (fs:GetStringHeight() or 14) + 6), 0, advanced)
	end
	function page:Check(label, sec, key, tip, advanced, after)
		local c = W.Check(self.c, label, function() return ns.P[sec][key] end,
			function(v) ns.P[sec][key] = v ns.Fire("SETTINGS") if after then after(v) end end, tip)
		return self:Place(c, 24, 2, advanced)
	end
	function page:Chips(label, sec, key, options, advanced)
		local row = CreateFrame("Frame", nil, self.c)
		row:SetSize(WIDTH - 50, 22)
		row.label = W.Text(row, 12)
		row.label:SetPoint("LEFT")
		row.label:SetText(label)
		row.chips = W.Chips(row, options, function() return ns.P[sec][key] end,
			function(v) ns.P[sec][key] = v ns.Fire("SETTINGS") end, WIDTH - 50 - 170)
		row.chips:SetPoint("TOPLEFT", 170, -1)
		row.label:ClearAllPoints()
		row.label:SetPoint("TOPLEFT", 0, -4)
		row:SetHeight(math.max(22, row.chips:GetHeight()))
		function row:Refresh() self.chips:Refresh() end
		return self:Place(row, row:GetHeight() + 6, 0, advanced)
	end
	function page:SkinCards(label, sec, key, options, advanced)
		local row = CreateFrame("Frame", nil, self.c)
		row.label = W.Text(row, 12)
		row.label:SetPoint("TOPLEFT", 0, -2)
		row.label:SetText(label)
		row.cards = W.SkinCards(row, options, function() return ns.P[sec][key] end,
			function(v) ns.P[sec][key] = v ns.Fire("SETTINGS") end, 3, 118)
		row.cards:SetPoint("TOPLEFT", 0, -20)
		row:SetSize(WIDTH - 50, row.cards:GetHeight() + 22)
		function row:Refresh() self.cards:Refresh() end
		return self:Place(row, row:GetHeight() + 8, 0, advanced)
	end
	function page:Slider(label, sec, key, min, max, step, fmt, advanced)
		local s = W.Slider(self.c, label, min, max, step, function() return ns.P[sec][key] end,
			function(v) ns.P[sec][key] = v ns.Fire("SETTINGS") end, fmt)
		self.y = self.y + 16
		return self:Place(s, 28, 28, advanced)
	end
	function page:Color(label, sec, prefix, advanced, alpha)
		local row = CreateFrame("Frame", nil, self.c)
		row:SetSize(WIDTH - 50, 22)
		row.label = W.Text(row, 12)
		row.label:SetPoint("LEFT", 26, 0)
		row.label:SetText(label)
		local p = ns.P[sec]
		row.sw = W.Swatch(row, function()
			p = ns.P[sec]
			return p[prefix .. "R"], p[prefix .. "G"], p[prefix .. "B"], alpha and p[prefix .. "A"] or nil
		end, function(r, g, b, a)
			p = ns.P[sec]
			p[prefix .. "R"], p[prefix .. "G"], p[prefix .. "B"] = r, g, b
			if alpha and a then p[prefix .. "A"] = a end
			ns.Fire("SETTINGS")
		end)
		row.sw:SetPoint("LEFT", 2, 0)
		function row:Refresh() self.sw:Refresh() end
		return self:Place(row, 26, 0, advanced)
	end
	function page:Dropdown(label, sec, key, options, advanced)
		local row = CreateFrame("Frame", nil, self.c)
		row:SetSize(WIDTH - 50, 22)
		row.label = W.Text(row, 12)
		row.label:SetPoint("LEFT")
		row.label:SetText(label)
		row.dd = W.Dropdown(row, 170, options, function() return ns.P[sec][key] end,
			function(v) ns.P[sec][key] = v ns.Fire("SETTINGS") end)
		row.dd:SetPoint("LEFT", 170, 0)
		function row:Refresh() self.dd:Refresh() end
		return self:Place(row, 28, 0, advanced)
	end
	function page:Button(label, w, onClick, advanced)
		local b = W.Button(self.c, label, w or 180, 22, onClick)
		return self:Place(b, 30, 2, advanced)
	end
	function page:Refresh()
		for _, w in ipairs(self.widgets) do
			if w.Refresh then w:Refresh() end
			if w.Reskin then w:Reskin() end
		end
		-- recoloca ocultando lo avanzado si está plegado
		local y = 0
		local hide = {}
		if not self.showAdv then for _, w in ipairs(self.adv) do hide[w] = true end end
		for _, w in ipairs(self.widgets) do
			if hide[w] then
				w:Hide()
			else
				w:Show()
				local _, _, _, x = w:GetPoint(1)
				w:ClearAllPoints()
				if w.GetObjectType and w:GetObjectType() == "Slider" then y = y + 16 end
				w:SetPoint("TOPLEFT", self.c, "TOPLEFT", x or 0, -y)
				local h = w.mcfH or 24
				y = y + h
			end
		end
		self.c:SetHeight(y + 10)
	end
	return page
end

-- guarda la altura de cada widget al colocarlo para poder recolocar
local function remember(page)
	local prev = 0
	for i, w in ipairs(page.widgets) do
		local _, _, _, _, y = w:GetPoint(1)
		y = -(y or 0)
		local nextY = page.widgets[i + 1] and select(5, page.widgets[i + 1]:GetPoint(1))
		if nextY then
			local h = (-nextY) - y
			if page.widgets[i + 1].GetObjectType and page.widgets[i + 1]:GetObjectType() == "Slider" then h = h - 16 end
			w.mcfH = h
		else
			w.mcfH = page.y - y
		end
		prev = y
	end
end

-------------------------------------------------------------------------------
-- Contenido
-------------------------------------------------------------------------------
local function buildGeneral(p)
	p:Header(L.H_LOOK)
	p:SkinCards(L.O_SKIN, "general", "skin", {
		{ value = "NOCHE", label = L.SKIN_NOCHE, tip = L.SKIN_NOCHE_TIP },
		{ value = "FORJA", label = L.SKIN_FORJA, tip = L.SKIN_FORJA_TIP },
		{ value = "GRAFITO", label = L.SKIN_GRAFITO, tip = L.SKIN_GRAFITO_TIP },
		{ value = "ELLESMERE", label = "Ellesmere" },
		{ value = "CLASSIC", label = L.SKIN_CLASSIC },
		{ value = "AUTO", label = L.SKIN_AUTO, tip = L.SKIN_AUTO_TIP },
	})
	p:Check(L.O_FOREVER_MARK, "general", "showForeverMark", L.O_FOREVER_MARK_TIP)
	p:Check(L.O_TT_RECIPES, "general", "tooltipRecipes", L.O_TT_RECIPES_TIP)
	p:Dropdown(L.O_TT_MODE, "general", "tooltipMode", {
		{ value = "COMPACT", label = L.TT_MODE_COMPACT }, { value = "FULL", label = L.TT_MODE_FULL },
	})
	p:Check(L.O_SHOP_TOAST, "general", "shopToast", L.O_SHOP_TOAST_TIP)
	-- (1.20) aviso de venta en la subasta
	p:Header(L.H_SALE)
	p:Check(L.O_SALE, "general", "saleToast", L.O_SALE_TIP)
	p:Dropdown(L.O_SALE_SOUND, "general", "saleSound", {
		{ value = "KACHING", label = L.SND_KACHING }, { value = "AUCTION", label = L.SND_AUCTION },
		{ value = "COINS", label = L.SND_COINS }, { value = "NONE", label = L.SND_NONE },
	})
	p:Slider(L.O_SALE_VOLUME, "general", "saleVolume", 0, 100, 5, "%d%%")
	p:Slider(L.O_SALE_DURATION, "general", "saleDuration", 3, 30, 1, "%d s")
	p:Slider(L.O_SALE_SCALE, "general", "saleScale", 50, 200, 5, "%d%%")
	p:Button(L.O_SALE_TEST, 200, function() if ns.SaleToast then ns.SaleToast.Show(14047, W.ItemName(14047) or "Runecloth", 4250) end end)
	p:Header(L.H_CD_ALERTS)
	p:Check(L.O_CD_MOONCLOTH, "general", "cdAlertMOONCLOTH", L.O_CD_TIP)
	p:Check(L.O_CD_TRANSMUTE, "general", "cdAlertTRANSMUTE", L.O_CD_TIP)
	p:Check(L.O_CD_SALT, "general", "cdAlertSALT", L.O_CD_TIP)
	p:Dropdown(L.O_CD_FORMAT, "general", "cdFormat", {
		{ value = "LEFT", label = L.CD_FMT_LEFT }, { value = "DATE", label = L.CD_FMT_DATE },
	})
	p:Header(L.H_FONTS)
	p:Dropdown(L.O_FONT_FACE, "general", "font", function() return W.FontList() end)
	p:Dropdown(L.O_TITLE_FONT, "general", "titleFont", function()
		local o = { { value = "SAME", label = L.FONT_SAME } }
		for _, x in ipairs(W.FontList()) do if x.value ~= "AUTO" then o[#o + 1] = x end end
		return o
	end)
	p:Slider(L.O_FONT, "general", "fontDelta", -3, 6, 1, "%+d")
	p:Note(L.FONTS_NOTE)
	p:Header(L.H_BARTEX)
	p:Dropdown(L.O_BARTEX, "general", "barTexture", function() return W.BarTextureList() end)
	p:Check(L.O_PROFCOLORS, "general", "profColors", L.O_PROFCOLORS_TIP)
	p:Note(L.BARTEX_NOTE)
	p:Header(L.H_SIZE)
	p:Slider(L.O_SCALE, "general", "scale", 50, 150, 5, "%d%%")
	p:Note(L.SIZE_NOTE)
	p:Header(L.H_BEHAVIOUR)
	p:Check(L.O_REPLACE_PROF, "general", "replaceProfessions", L.O_REPLACE_PROF_TIP, false, function(v)
		if not v and ns.Book.hidden then ns.Book.RestoreGameWindow() end
	end)
	p:Check(L.O_OPEN_WITH_PROF, "general", "openWithProfession", L.O_OPEN_WITH_PROF_TIP)
	p:Check(L.O_MINIMAP, "general", "minimap", nil, false, function() if ns.Minimap then ns.Minimap.Update() end end)
	p:Header(L.H_DATA)
	p:Note(L.DATA_NOTE)
end

local function buildRecipes(p)
	p:Header(L.H_LIST)
	p:Chips(L.O_FILTER, "recipes", "filter", {
		{ value = "LEARNED", label = L.F_LEARNED }, { value = "UNLEARNED", label = L.F_UNLEARNED },
	})
	p:Dropdown(L.O_SORT, "recipes", "sort", {
		{ value = "DIFFICULTY", label = L.S_DIFFICULTY }, { value = "CHANCE", label = L.S_CHANCE },
		{ value = "PROFIT", label = L.S_PROFIT }, { value = "NAME", label = L.S_NAME },
	})
	p:Check(L.O_SHOW_GREY, "recipes", "showGrey")
	p:Check(L.O_SHOW_SEASON, "recipes", "showSeason", L.O_SHOW_SEASON_TIP)
	p:Check(L.O_USE_BANK, "shopping", "useBank", L.O_USE_BANK_TIP)
	p:Check(L.O_BANK_WARN, "shopping", "bankWarn", L.O_BANK_WARN_TIP)
	p:Check(L.O_ALTS_OTHER_FAC, "shopping", "altsOtherFaction", L.O_ALTS_OTHER_FAC_TIP)
	p:Header(L.H_DETAIL)
	p:Note(L.ESTIMATE_NOTE)
end

local function buildPrices(p)
	p:Header(L.H_SOURCES)
	p:Chips(L.O_SOURCE, "prices", "source", {
		{ value = "BOTH", label = L.SRC_BOTH, tip = L.SRC_BOTH_TIP },
		{ value = "OWN", label = L.SRC_OWN },
		{ value = "EXTERNAL", label = L.SRC_EXTERNAL },
	})
	p.ext = p:Note("")
	p:Check(L.O_AUTO_SCAN, "prices", "autoScan", L.O_AUTO_SCAN_TIP)   -- (local fix)
	p:Header(L.H_CALC)
	p:Check(L.O_AH_CUT, "prices", "ahCut")
	p:Check(L.O_VENDOR_SALE, "prices", "useVendorSale", L.O_VENDOR_SALE_TIP)
	p:Chips(L.O_MAT_VENDOR, "prices", "matVendor", {
		{ value = "VENDOR", label = L.O_MAT_VENDOR_V, tip = L.O_MAT_VENDOR_V_TIP },
		{ value = "AH", label = L.O_MAT_VENDOR_AH, tip = L.O_MAT_VENDOR_AH_TIP },
	})
	p:Slider(L.O_MAX_AGE, "prices", "maxAgeDays", 1, 60, 1, "%d d")
	p:Slider(L.O_DEPTH, "prices", "depth", 1, 200, 1, "%d")
	p:Dropdown(L.O_SCAN_MODE, "prices", "scanMode", {
		{ value = "BATCH", label = L.SCAN_MODE_BATCH }, { value = "DETAIL", label = L.SCAN_MODE_DETAIL },
	})
	p:Header(L.H_STORED)
	p:Button(L.O_CLEAR_PRICES, 200, function() wipe(ns.db.prices) ns.Fire("PRICES") ns.Print(L.MSG_PRICES_CLEARED) end)
	p:Button(L.O_CLEAR_TRACKED, 200, function() wipe(ns.db.tracked) ns.Fire("TRACKED") end)
end

local function profileOptions()
	local o = {}
	local names = {}
	for n in pairs(ns.db.profiles) do names[#names + 1] = n end
	table.sort(names)
	for _, n in ipairs(names) do o[#o + 1] = { value = n, label = n } end
	return o
end

local function buildProfiles(p)
	p:Header(L.H_PROFILE)
	local cur = W.Dropdown(p.c, 200, profileOptions, function() return ns.profileName end, function(v) ns.SetProfile(v) O.RefreshAll() end)
	p:Place(cur, 30, 2)
	p:Note(L.PROFILE_NOTE)
	p:Header(L.H_NEW_PROFILE)
	local edit = W.Edit(p.c, 200, 20)
	p:Place(edit, 28, 2)
	p:Button(L.O_CREATE_PROFILE, 200, function()
		local n = (edit:GetText() or ""):gsub("^%s+", ""):gsub("%s+$", "")
		if n ~= "" then ns.SetProfile(n) edit:SetText("") O.RefreshAll() end
	end)
	p:Header(L.H_COPY)
	local src = { v = nil }
	local dd = W.Dropdown(p.c, 200, profileOptions, function() return src.v end, function(v) src.v = v end)
	p:Place(dd, 30, 2)
	p:Button(L.O_COPY_PROFILE, 200, function() if src.v then ns.CopyProfile(src.v) O.RefreshAll() end end)
	p:Button(L.O_DELETE_PROFILE, 200, function() if src.v then ns.DeleteProfile(src.v) src.v = nil O.RefreshAll() end end)
	p:Header(L.H_RESET)
	p:Button(L.O_RESET_ALL, 200, function()
		for _, s in ipairs({ "general", "recipes", "prices", "castbar" }) do ns.ResetSection(s) end
		O.RefreshAll()
	end)
end

local BUILDERS = { general = buildGeneral, recipes = buildRecipes, prices = buildPrices, profiles = buildProfiles }

-------------------------------------------------------------------------------
-- Ventana
-------------------------------------------------------------------------------
function O.Select(key)
	for k, pg in pairs(pages) do
		if k ~= key and pg.sf:IsShown() then
			pg.sf:Hide()
			if pg.onHide then pg.onHide() end
		end
	end
	current = key
	local pg = pages[key]
	pg.sf:Show()
	pg:Refresh()
	if pg.onShow then pg.onShow() end
	for i, b in ipairs(f.tabs) do
		b.on = (TABS[i] == key)
		b:Reskin()
	end
	f.reset:SetShown(key ~= "profiles")
	O.UpdateExternal()
end

function O.UpdateExternal()
	local pg = pages.prices
	if not pg or not pg.ext then return end
	local list = {}
	if Auctionator and Auctionator.API then list[#list + 1] = "Auctionator" end
	if TSM_API then list[#list + 1] = "TradeSkillMaster" end
	pg.ext:SetText(#list > 0 and string.format(L.EXT_FOUND, table.concat(list, ", ")) or L.EXT_NONE)
end

function O.RefreshAll()
	if not f then return end
	f:Reskin()
	f.reset:Reskin()
	if current then pages[current]:Refresh() end
	for _, b in ipairs(f.tabs) do b:Reskin() end
end

local function create()
	f = W.Window("MasterCrafterForeverOptions", WIDTH, HEIGHT, "MasterCrafter Forever · " .. L.OPTIONS, "DIALOG")
	f.tabs = {}
	local x = 16
	for i, key in ipairs(TABS) do
		local b = CreateFrame("Button", nil, f)
		b.text = W.Text(b, 12)
		b.text:SetPoint("CENTER")
		b.text:SetText(L["TAB_" .. key:upper()])
		b:SetSize((b.text:GetStringWidth() or 60) + 20, 26)
		b:SetPoint("TOPLEFT", x, -44)
		x = x + b:GetWidth() + 2
		b.line = b:CreateTexture(nil, "OVERLAY")
		b.line:SetTexture(W.WHITE)
		b.line:SetHeight(2)
		b.line:SetPoint("BOTTOMLEFT")
		b.line:SetPoint("BOTTOMRIGHT")
		function b:Reskin()
			local font, size = W.Font(12)
			W.SafeFont(self.text, font, size, "")
			local r, g, bl = W.Accent()
			if self.on then self.text:SetTextColor(r, g, bl) self.line:Show() self.line:SetVertexColor(r, g, bl)
			else self.text:SetTextColor(0.6, 0.58, 0.52) self.line:Hide() end
		end
		b:SetScript("OnClick", function() O.Select(key) end)
		f.tabs[i] = b
		pages[key] = newPage(f)
		BUILDERS[key](pages[key])
		remember(pages[key])
	end
	f.sep = f:CreateTexture(nil, "ARTWORK")
	f.sep:SetTexture(W.WHITE)
	f.sep:SetVertexColor(1, 1, 1, 0.08)
	f.sep:SetHeight(1)
	f.sep:SetPoint("TOPLEFT", 16, -71)
	f.sep:SetPoint("TOPRIGHT", -16, -71)
	f.reset = W.Button(f, L.RESET_SECTION, 160, 22, function()
		if current and current ~= "profiles" then ns.ResetSection(current) O.RefreshAll() end
	end)
	f.reset:SetPoint("BOTTOMLEFT", 16, 14)
	f.ver = W.Text(f, 11, 0.6, 0.58, 0.52)
	f.ver:SetPoint("BOTTOMRIGHT", -18, 18)
	f.ver:SetText("v" .. ns.VERSION .. "  ·  " .. L.PROFILE .. ": " .. (ns.profileName or "Default"))
	f:HookScript("OnHide", function() local pg = current and pages[current] if pg and pg.onHide then pg.onHide() end end)
	f:HookScript("OnShow", function()
		f.ver:SetText("v" .. ns.VERSION .. "  ·  " .. L.PROFILE .. ": " .. (ns.profileName or "Default"))
		O.Select(current or "general")
	end)
end

function O.Toggle()
	if not f then create() end
	if f:IsShown() then f:Hide() else f:Show() end
end

function O.Open(tab)
	if not f then create() end
	f:Show()
	if tab then O.Select(tab) end
end

ns.On("SETTINGS", function()
	W.RefreshFonts()
	if f and f:IsShown() then O.RefreshAll() end
end)

-- Panel nativo de Ajustes > AddOns: solo un botón que abre la ventana
ns.On("LOGIN", function()
	if not (Settings and Settings.RegisterCanvasLayoutCategory) then return end
	local panel = CreateFrame("Frame")
	local b = W.Button(panel, L.OPEN_OPTIONS, 220, 26, function()
		if SettingsPanel and SettingsPanel:IsShown() then HideUIPanel(SettingsPanel) end
		O.Open()
	end)
	b:SetPoint("TOPLEFT", 20, -20)
	local b2 = W.Button(panel, L.OPEN_BOOK, 220, 26, function()
		if SettingsPanel and SettingsPanel:IsShown() then HideUIPanel(SettingsPanel) end
		ns.Book.Show()
	end)
	b2:SetPoint("TOPLEFT", 20, -54)
	local cat = Settings.RegisterCanvasLayoutCategory(panel, "MasterCrafter Forever")
	Settings.RegisterAddOnCategory(cat)
end)
