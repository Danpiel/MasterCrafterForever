-- MasterCrafter Forever · botón del minimapa y panel de recetas trackeadas junto a la subasta
local ADDON, ns = ...
local L, W = ns.L, ns.W
local M = {}
ns.Minimap = M

local btn
local function place()
	local a = math.rad(ns.P.general.minimapAngle or 200)
	local r = (Minimap:GetWidth() / 2) + 6
	btn:ClearAllPoints()
	btn:SetPoint("CENTER", Minimap, "CENTER", math.cos(a) * r, math.sin(a) * r)
end

local function create()
	btn = CreateFrame("Button", "MasterCrafterForeverMinimapButton", Minimap)
	btn:SetSize(31, 31)
	btn:SetFrameStrata("MEDIUM")
	btn:SetFrameLevel(8)
	btn:RegisterForClicks("LeftButtonUp", "RightButtonUp", "MiddleButtonUp")
	btn:RegisterForDrag("LeftButton")
	btn.icon = btn:CreateTexture(nil, "ARTWORK")
	btn.icon:SetSize(20, 20)
	btn.icon:SetPoint("CENTER")
	btn.icon:SetTexture("Interface\\AddOns\\" .. ADDON .. "\\Media\\icon")
	btn.border = btn:CreateTexture(nil, "OVERLAY")
	btn.border:SetSize(53, 53)
	btn.border:SetPoint("TOPLEFT")
	btn.border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
	btn:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
	btn:SetScript("OnClick", function(_, b)
		if b == "RightButton" then ns.Options.Toggle()
		elseif b == "MiddleButton" or (IsShiftKeyDown and IsShiftKeyDown()) then ns.ShoppingWindow.Toggle()
		else ns.Book.Toggle() end
	end)
	btn:SetScript("OnDragStart", function(self)
		self:SetScript("OnUpdate", function()
			local mx, my = Minimap:GetCenter()
			local cx, cy = GetCursorPosition()
			local s = Minimap:GetEffectiveScale()
			ns.P.general.minimapAngle = math.deg(math.atan2(cy / s - my, cx / s - mx))
			place()
		end)
	end)
	btn:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
	btn:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_LEFT")
		GameTooltip:SetText("MasterCrafter Forever")
		GameTooltip:AddLine(L.MINIMAP_TIP, 1, 1, 1)
		GameTooltip:Show()
	end)
	btn:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

function M.Update()
	if not btn then create() end
	btn:SetShown(ns.P.general.minimap)
	place()
end

ns.On("LOGIN", M.Update)
ns.On("SETTINGS", function() if btn then M.Update() end end)

-------------------------------------------------------------------------------
-- Panel de la subasta: recetas trackeadas y botón de escaneo
-------------------------------------------------------------------------------
local panel
local function buildPanel()
	panel = CreateFrame("Frame", "MasterCrafterForeverAHPanel", UIParent, "BackdropTemplate")
	panel:SetSize(310, 140)
	panel:SetFrameStrata("MEDIUM")   -- (1.19) por debajo de las bolsas
	panel.logo = panel:CreateTexture(nil, "ARTWORK")
	panel.logo:SetSize(16, 16)
	panel.logo:SetPoint("TOPLEFT", 10, -10)
	panel.logo:SetTexture("Interface\\AddOns\\" .. ADDON .. "\\Media\\icon")
	panel.title = W.Text(panel, 12, 1, 0.82, 0)
	panel.title:SetPoint("LEFT", panel.logo, "RIGHT", 6, 0)
	panel.title:SetText(L.AH_PANEL_TITLE)
	-- ✕: lo cierra (y se queda cerrado); se reabre con el botón junto al filtro de la subasta
	panel.close = W.Button(panel, "×", 22, 20, function() M.SetPanelHidden(true) end)
	panel.close:SetPoint("TOPRIGHT", -8, -7)
	panel.close.tip = L.AH_PANEL_CLOSE_TIP
	panel.lines = {}
	panel.scan = W.Button(panel, L.SCAN_TRACKED, 290, 22, function()
		ns.Prices.ScanTracked()
		M.RefreshPanel()
	end)
	panel.scan:SetPoint("BOTTOM", 0, 10)
	panel.scanAll = W.Button(panel, L.SCAN_LEARNED, 290, 22, function()
		ns.Prices.ScanLearned()
		M.RefreshPanel()
	end)
	panel.scanAll.tip = L.SCAN_LEARNED_TIP
	panel.scanAll:SetPoint("BOTTOM", panel.scan, "TOP", 0, 6)
	-- (1.16.3) escanear las libranzas del artesano y lo que piden
	panel.scanWrits = W.Button(panel, L.WRIT_SCAN, 290, 22, function()
		if ns.WritView then ns.WritView.Scan() end
		M.RefreshPanel()
	end)
	panel.scanWrits.tip = L.WRIT_SCAN_TIP
	panel.scanWrits:SetPoint("BOTTOM", panel.scanAll, "TOP", 0, 6)
	-- (1.17.2) escanear los cajones saqueados y sus lotes
	panel.scanCrates = W.Button(panel, L.CRATES_SCAN, 290, 22, function()
		if ns.WritView then ns.WritView.ScanCrates() end
		M.RefreshPanel()
	end)
	panel.scanCrates.tip = L.CRATES_SCAN_TIP
	panel.scanCrates:SetPoint("BOTTOM", panel.scanWrits, "TOP", 0, 6)
	-- (1.18.1) volver a abrir la lista de la compra pequeña (si la cerraste con su ×)
	panel.openShop = W.Button(panel, L.SHOP_OPEN_LIST, 290, 22, function()
		local MS = ns.MiniShop
		if not MS then return end
		MS.dismissed = nil
		if MS.IsShown() then MS.Refresh() else MS.Show(true) end
	end)
	panel.openShop.tip = L.SHOP_OPEN_LIST_TIP
	panel.openShop:SetPoint("BOTTOM", panel.scanCrates, "TOP", 0, 6)
	-- retirar todas las recetas trackeadas (dos clics: el primero pide confirmación)
	panel.untrackAll = W.Button(panel, L.UNTRACK_ALL, 290, 22, function(self)
		if self.confirmUntil and GetTime() < self.confirmUntil then
			self.confirmUntil = nil
			for spell in pairs(ns.db.tracked) do ns.db.tracked[spell] = nil end
			ns.Fire("TRACKED")
		else
			self.confirmUntil = GetTime() + 4
			self:SetLabel("|cffff5a4a" .. L.SHOPW_CLEAR_CONFIRM .. "|r")
			if C_Timer then C_Timer.After(4, function() self.confirmUntil = nil M.RefreshPanel() end) end
		end
	end)
	-- barra de cuenta atrás del escaneo: se vacía según avanza
	panel.bar = CreateFrame("StatusBar", nil, panel, "BackdropTemplate")
	panel.bar:SetSize(290, 14)
	panel.bar:SetPoint("BOTTOM", panel.openShop, "TOP", 0, 8)
	panel.bar:SetStatusBarTexture(W.WHITE)
	panel.bar:SetMinMaxValues(0, 1)
	panel.bar.text = W.Text(panel.bar, 10, 1, 1, 1)
	panel.bar.text:SetPoint("CENTER")
	panel.bar.text:SetJustifyH("CENTER")
	panel.bar:Hide()
	panel.bar:SetScript("OnUpdate", function(self, el)
		self.t = (self.t or 0) + el
		if self.t < 0.25 then return end
		self.t = 0
		M.RefreshProgress()
	end)
	panel.status = W.Text(panel, 10, 0.6, 0.58, 0.52)
	panel.status:SetPoint("BOTTOMLEFT", panel.bar, "TOPLEFT", 0, 4)
end

local function fmtTime(s)
	s = math.max(0, math.floor(s + 0.5))
	if s >= 60 then return string.format("%d:%02d", math.floor(s / 60), s % 60) end
	return s .. " s"
end

function M.RefreshProgress()
	if not panel then return end
	local scanning = ns.Prices.IsScanning()
	local done, total, remaining, eta = ns.Prices.Progress()
	if not scanning or total <= 0 or remaining <= 0 then
		panel.bar:Hide()
		return
	end
	panel.bar:Show()
	W.Backdrop(panel.bar, "inset")
	panel.bar:SetStatusBarColor(W.Accent())
	panel.bar:SetValue(remaining / total)
	panel.bar.text:SetText(string.format(L.SCAN_PROGRESS, remaining, total, fmtTime(eta)))
end

-- Botoncito junto al filtro de la subasta: abre / cierra el panel de recetas trackeadas
local toggle
local function buildToggle()
	local ahf = _G.AuctionHouseFrame
	local bar = ahf and ahf.SearchBar
	if toggle or type(bar) ~= "table" then return end
	local toggle = CreateFrame("Button", "MasterCrafterForeverAHToggle", bar, "BackdropTemplate")
	toggle:SetSize(28, 28)
	if type(bar.SearchBox) == "table" then
		toggle:SetPoint("LEFT", bar.SearchBox, "RIGHT", 8, 0)
	elseif type(bar.FilterButton) == "table" then
		toggle:SetPoint("RIGHT", bar.FilterButton, "LEFT", -8, 0)
	else
		toggle:SetPoint("TOPRIGHT", ahf, "TOPRIGHT", -40, -30)
	end
	toggle.icon = toggle:CreateTexture(nil, "ARTWORK")
	toggle.icon:SetPoint("TOPLEFT", 4, -4)
	toggle.icon:SetPoint("BOTTOMRIGHT", -4, 4)
	toggle.icon:SetTexture("Interface\\AddOns\\" .. ADDON .. "\\Media\\icon")
	toggle:SetScript("OnClick", function() M.SetPanelHidden(not ns.db.ahPanelHidden) end)
	toggle:SetScript("OnEnter", function(self)
		self:SetBackdropBorderColor(W.Accent())
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:SetText("MasterCrafter Forever", 1, 0.82, 0)
		GameTooltip:AddLine(L.AH_TOGGLE_TIP, 1, 1, 1, true)
		GameTooltip:Show()
	end)
	toggle:SetScript("OnLeave", function() M.RefreshToggle() GameTooltip:Hide() end)
	M.toggle = toggle
	_G.MasterCrafterForeverAHToggle = toggle
	return toggle
end

function M.RefreshToggle()
	if not toggle then return end
	W.Backdrop(toggle, "inset")
	if not ns.db.ahPanelHidden then toggle:SetBackdropBorderColor(W.Accent()) end
	toggle.icon:SetDesaturated(ns.db.ahPanelHidden and true or false)
end

function M.SetPanelHidden(v)
	ns.db.ahPanelHidden = v and true or nil
	M.RefreshPanel()
	if ns.Shopping and ns.Shopping.RefreshAH then ns.Shopping.RefreshAH() end
end

function M.RefreshPanel()
	if not panel then return end
	local ah = _G.AuctionHouseFrame or _G.AuctionFrame
	if ns.Prices.IsAHOpen() and not toggle then toggle = buildToggle() end
	M.RefreshToggle()
	if not ns.Prices.IsAHOpen() or ns.db.ahPanelHidden then panel:Hide() return end
	W.Backdrop(panel)
	panel:SetScale(W.Scale())
	panel.scan:Reskin()
	panel.scanAll:Reskin()
	panel.scanWrits:Reskin()
	panel.scanCrates:Reskin()
	panel.openShop:Reskin()
	panel.close:Reskin()
	local any = next(ns.db.tracked) ~= nil
	panel.scan:SetShown(any)
	panel.untrackAll:SetShown(any)
	if not panel.untrackAll.confirmUntil then panel.untrackAll:SetLabel(L.UNTRACK_ALL) end
	panel.untrackAll:Reskin()
	-- abajo del todo «Retirar todas»; encima, los escaneos
	panel.untrackAll:ClearAllPoints()
	panel.untrackAll:SetPoint("BOTTOM", 0, 10)
	panel.scan:ClearAllPoints()
	if any then panel.scan:SetPoint("BOTTOM", panel.untrackAll, "TOP", 0, 6) else panel.scan:SetPoint("BOTTOM", 0, 10) end
	panel.scanAll:ClearAllPoints()
	if any then panel.scanAll:SetPoint("BOTTOM", panel.scan, "TOP", 0, 6) else panel.scanAll:SetPoint("BOTTOM", 0, 10) end
	panel.scanWrits:ClearAllPoints()
	panel.scanWrits:SetPoint("BOTTOM", panel.scanAll, "TOP", 0, 6)
	panel.scanCrates:ClearAllPoints()
	panel.scanCrates:SetPoint("BOTTOM", panel.scanWrits, "TOP", 0, 6)
	panel.openShop:ClearAllPoints()
	panel.openShop:SetPoint("BOTTOM", panel.scanCrates, "TOP", 0, 6)
	local i = 0
	-- una fila por receta, con su botón × (al lado de la subasta) para retirarla
	for spell in pairs(ns.db.tracked) do
		i = i + 1
		local ln = panel.lines[i]
		if not ln then
			ln = CreateFrame("Frame", nil, panel)
			ln:SetHeight(20)
			ln.x = W.Button(ln, "×", 18, 18, function(self) if self:GetParent().spell then ns.Prices.Track(self:GetParent().spell, false) end end)
			ln.x:SetPoint("LEFT", 0, 0)
			ln.x.tip = L.UNTRACK_ONE
			ln.text = W.Text(ln, 11)
			ln.text:SetPoint("LEFT", ln.x, "RIGHT", 6, 0)
			ln.text:SetPoint("RIGHT", ln, "RIGHT", 0, 0)
			panel.lines[i] = ln
		end
		ln.spell = spell
		ln:ClearAllPoints()
		ln:SetPoint("TOPLEFT", 10, -32 - (i - 1) * 20)
		ln:SetPoint("RIGHT", -12, 0)
		local rec = ns.GetRecipe(spell)
		local b = rec and ns.Prices.Breakdown(rec)
		ln.text:SetText(W.SpellName(spell) .. "  " .. (b and b.profit and ns.Coins(b.profit, true, true, true) or ""))
		ln.x:Reskin()
		ln:Show()
		if i >= 10 then break end
	end
	for j = i + 1, #panel.lines do panel.lines[j]:Hide() end
	panel:SetHeight(214 + i * 20 + (any and 28 or 0))
	panel.status:SetText("")
	M.RefreshProgress()
	panel:ClearAllPoints()
	if ah and ah:IsShown() then
		panel:SetPoint("TOPLEFT", ah, "TOPRIGHT", 4, 0)
	else
		panel:SetPoint("CENTER", UIParent, "CENTER", 300, 100)
	end
	panel:Show()
end

for _, e in ipairs({ "AH_SHOW", "AH_CLOSE", "TRACKED", "PRICES", "SCAN_STEP", "SCAN_DONE" }) do
	ns.On(e, function()
		if not panel then buildPanel() end
		M.RefreshPanel()
	end)
end
