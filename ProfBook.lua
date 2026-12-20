-- MasterCrafter Forever · Resumen de profesiones con el formato del del juego (la pestaña de los
-- martillos): las dos profesiones principales arriba, cada una con su barra y sus habilidades, y las
-- secundarias (Cocina, Pesca, Primeros auxilios) en tres cuadros abajo. Clic en una profesión: su libro.
-- Desencantar y Pesca se lanzan con botones seguros sueltos en la pantalla (no dentro de la ventana,
-- para que siga usable en combate); en combate se esconden.
local ADDON, ns = ...
local L, W = ns.L, ns.W
local P = {}
ns.ProfBook = P

local SECONDARY = { 185, 356, 129 }          -- Cocina, Pesca, Primeros auxilios
local IS_SECONDARY = { [185] = true, [356] = true, [129] = true }
local CAST = { [333] = 13262, [356] = 7620 } -- Desencantar (Encantamiento) y Pesca
local MUTED = { 0.6, 0.58, 0.52 }
local ui

local function rankName(m) return ns.Home and ns.Home.RankName(m) or "" end

-- Barra con la textura de esa profesión del juego (si ya se copió) y el texto «Nombre r/m» dentro
local function profBar(parent)
	local b = CreateFrame("StatusBar", nil, parent)
	b:SetMinMaxValues(0, 1)
	b:SetHeight(18)
	b:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
	b.bg = b:CreateTexture(nil, "BACKGROUND")
	b.bg:SetAllPoints()
	b.bg:SetTexture(W.WHITE)
	b.edge = CreateFrame("Frame", nil, parent, "BackdropTemplate")
	b.edge:SetPoint("TOPLEFT", b, "TOPLEFT", -1, 1)
	b.edge:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 1, -1)
	b.edge:SetBackdrop({ edgeFile = W.WHITE, edgeSize = 1 })
	b.over = CreateFrame("Frame", nil, b)
	b.over:SetAllPoints()
	b.text = W.Text(b.over, 11, 1, 1, 1)
	b.text:SetPoint("CENTER")
	b.text:SetJustifyH("CENTER")
	W.Outlined(b.text)
	function b:Fill(skill, r, m)
		self:SetStatusBarTexture(W.BarTexture("Interface\\TargetingFrame\\UI-StatusBar"))
		local ar, ag, ab = W.Accent()
		if ns.Skin() == "CLASSIC" then ar, ag, ab = 0.0, 0.55, 0.15 end
		self:SetStatusBarColor(W.ProfBarColor(skill, ar, ag, ab))
		local art = nil   -- barra propia, sin texturas del juego
		W.SetBarArt(self, art, (r and m and m > 0) and r / m or 0)
		self.edge:SetShown(not W.SetBarLook(self, nil))
		local er, eg, eb = 0.42, 0.35, 0.2
		if ns.Skin() ~= "CLASSIC" then er, eg, eb = W.Accent() end
		self.edge:SetBackdropBorderColor(er, eg, eb, 0.7)
		self.text:SetText(r and (ns.ProfessionName(skill) .. " " .. r .. "/" .. m) or "")
	end
	return b
end

-- Línea «icono · nombre · rango» (clic: abrir esa profesión o su fabricación)
local function abilityLine(parent)
	local l = CreateFrame("Button", nil, parent)
	l:SetHeight(36)
	l.icon = l:CreateTexture(nil, "ARTWORK")
	l.icon:SetSize(32, 32)
	l.icon:SetPoint("LEFT")
	l.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	l.frame = CreateFrame("Frame", nil, l, "BackdropTemplate")
	l.frame:SetPoint("TOPLEFT", l.icon, "TOPLEFT", -2, 2)
	l.frame:SetPoint("BOTTOMRIGHT", l.icon, "BOTTOMRIGHT", 2, -2)
	l.frame:SetBackdrop({ edgeFile = W.WHITE, edgeSize = 1 })
	l.name = W.Text(l, 13, 1, 0.82, 0)
	l.name:SetPoint("TOPLEFT", l.icon, "TOPRIGHT", 8, -2)
	l.rank = W.Text(l, 11, 0.85, 0.85, 0.85)
	l.rank:SetPoint("TOPLEFT", l.name, "BOTTOMLEFT", 0, -1)
	l.hl = l:CreateTexture(nil, "HIGHLIGHT")
	l.hl:SetTexture("Interface\\Buttons\\ButtonHilight-Square")
	l.hl:SetBlendMode("ADD")
	l.hl:SetAllPoints(l.icon)
	l:SetScript("OnClick", function(self) if self.onClick then self.onClick() end end)
	l:SetScript("OnEnter", function(self)
		if not self.tip then return end
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText(self.tip, 1, 1, 1, 1, true)
		GameTooltip:Show()
	end)
	l:SetScript("OnLeave", function() GameTooltip:Hide() end)
	l:SetWidth(220)
	return l
end

-- Botón seguro suelto encima de una línea, para lanzar Desencantar o Pesca
local overs = {}
local function secureOver(line)
	local s = CreateFrame("Button", nil, UIParent, "SecureActionButtonTemplate")
	s:RegisterForClicks("AnyUp", "AnyDown")
	s:SetAttribute("type", "spell")
	s.line = line
	s:SetScript("OnEnter", function() local fn = line:GetScript("OnEnter") if fn then fn(line) end end)
	s:SetScript("OnLeave", function() GameTooltip:Hide() end)
	s:Hide()
	function s:Sync(spell)
		if InCombatLockdown and InCombatLockdown() then return end
		if spell ~= nil then self.spell = spell end
		local ln = self.line
		if not self.spell or not ln:IsVisible() or not ln.icon:GetLeft() then self:Hide() return end
		local name = W.SpellName(self.spell)
		self:SetAttribute("spell", name)
		local sc = (ln:GetEffectiveScale() or 1) / (UIParent:GetEffectiveScale() or 1)
		self:ClearAllPoints()
		self:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", ln.icon:GetLeft() * sc, ln.icon:GetBottom() * sc)
		self:SetSize(ln.icon:GetWidth() * sc, ln.icon:GetHeight() * sc)
		local top = ln:GetParent()
		while top and top:GetParent() and top:GetParent() ~= UIParent do top = top:GetParent() end
		-- (local fix) above the window's strata, so raising the window does not climb over it (Enchant.lua, E.Layer)
		if top then ns.Enchant.Layer(self, ln, top) end
		self:Show()
	end
	overs[#overs + 1] = s
	return s
end
local cev = CreateFrame("Frame")
pcall(cev.RegisterEvent, cev, "PLAYER_REGEN_DISABLED")
pcall(cev.RegisterEvent, cev, "PLAYER_REGEN_ENABLED")
cev:SetScript("OnEvent", function(_, e)
	for _, s in ipairs(overs) do
		if e == "PLAYER_REGEN_DISABLED" then s:Hide() elseif P.IsShown() then s:Sync() end
	end
end)
P.combatFrame = cev
P.Overs = overs

-- Cuadro de una profesión: principal (ancho, barra a la derecha) o secundaria (estrecho, barra arriba)
local function section(parent, wide)
	local s = CreateFrame("Frame", nil, parent, "BackdropTemplate")
	s.head = W.Text(s, 14, 1, 0.82, 0)
	s.bar = profBar(s)
	s.lines = {}
	for i = 1, 3 do
		s.lines[i] = abilityLine(s)
		s.lines[i].sec = secureOver(s.lines[i])
	end
	s.empty = W.Text(s, 12, MUTED[1], MUTED[2], MUTED[3])
	s.empty:SetPoint("CENTER")
	s.empty:SetText(L.PB_NONE)
	s.wide = wide
	return s
end

local function build(parent)
	ui = CreateFrame("Frame", nil, parent)
	ui:SetPoint("TOPLEFT", 18, -52)
	ui:SetPoint("BOTTOMRIGHT", -18, 36)
	ui.prim = { section(ui, true), section(ui, true) }
	ui.sec = { section(ui, false), section(ui, false), section(ui, false) }
	ui:SetScript("OnHide", function()
		if InCombatLockdown and InCombatLockdown() then return end
		for _, s in ipairs(overs) do s:Hide() end
	end)
end

local function openProf(skill, craft)
	return function()
		if craft and ns.SetGatherView then ns.SetGatherView(skill, "CRAFT") end
		ns.Book.Show(skill, "BOOK")
	end
end

-- Rellena un cuadro con una profesión (o «sin aprender»)
local function fillSection(s, skill, p)
	W.Backdrop(s, "inset")
	for _, l in ipairs(s.lines) do l:Hide() l.sec.spell = nil end
	if not skill or not p then
		s.head:SetText("") s.bar:Hide() s.bar.edge:Hide() s.empty:Show()
		return
	end
	s.empty:Hide()
	s.head:SetText(ns.ProfessionName(skill))
	s.bar:Show() s.bar.edge:Show()
	s.bar:Fill(skill, p.rank, p.max)
	local lines = {}
	lines[#lines + 1] = { icon = ns.PROF_ICON[skill], name = ns.ProfessionName(skill), rank = rankName(p.max), onClick = openProf(skill), tip = L.PB_OPEN, cast = (skill == 356) and CAST[356] or nil }
	if ns.CRAFT_SPELL and ns.CRAFT_SPELL[skill] and ns.Recipes[skill] and next(ns.Recipes[skill]) then
		local sp = ns.CRAFT_SPELL[skill]
		lines[#lines + 1] = { icon = ns.SafeCall(C_Spell and C_Spell.GetSpellTexture, sp), name = W.SpellName(sp), onClick = openProf(skill, true), tip = L.PB_OPEN }
	end
	if skill == 333 then
		local sp = CAST[333]
		lines[#lines + 1] = { icon = ns.SafeCall(C_Spell and C_Spell.GetSpellTexture, sp) or "Interface\\ICONS\\INV_Enchant_Disenchant", name = W.SpellName(sp), tip = L.PB_CAST, cast = sp }
	end
	local er, eg, eb = 0.75, 0.6, 0.3
	if ns.Skin() ~= "CLASSIC" then er, eg, eb = W.Accent() end
	for i, d in ipairs(lines) do
		local l = s.lines[i]
		if not l then break end
		l.icon:SetTexture(d.icon)
		l.name:SetText(d.name or "")
		l.rank:SetText(d.rank or "")
		l.onClick, l.tip = d.onClick, d.tip
		l.frame:SetBackdropBorderColor(er, eg, eb, 0.8)
		l:Show()
		l.sec.spell = d.cast
	end
end

local function layout()
	local w, h = ui:GetWidth(), ui:GetHeight()
	if not w or w <= 0 then w = 864 end
	if not h or h <= 0 then h = 552 end
	local gap = 10
	local ph = math.floor((h - 2 * gap) * 0.3)
	for i, s in ipairs(ui.prim) do
		s:ClearAllPoints()
		s:SetPoint("TOPLEFT", 0, -(i - 1) * (ph + gap))
		s:SetSize(w, ph)
		s.head:ClearAllPoints()
		s.head:SetPoint("TOPLEFT", 16, -12)
		s.bar:ClearAllPoints()
		s.bar:SetPoint("TOPLEFT", s, "TOPLEFT", math.floor(w * 0.36), -46)
		s.bar:SetPoint("RIGHT", s, "RIGHT", -24, 0)
		for k, l in ipairs(s.lines) do
			l:ClearAllPoints()
			l:SetPoint("TOPLEFT", 16, -36 - (k - 1) * 40)
		end
	end
	local sh = h - 2 * (ph + gap)
	local sw = (w - 2 * gap) / 3
	for i, s in ipairs(ui.sec) do
		s:ClearAllPoints()
		s:SetPoint("TOPLEFT", (i - 1) * (sw + gap), -2 * (ph + gap))
		s:SetSize(sw, sh)
		s.head:ClearAllPoints()
		s.head:SetPoint("TOP", 0, -14)
		s.head:SetJustifyH("CENTER")
		s.bar:ClearAllPoints()
		s.bar:SetPoint("TOPLEFT", 16, -42)
		s.bar:SetPoint("RIGHT", s, "RIGHT", -16, 0)
		for k, l in ipairs(s.lines) do
			l:ClearAllPoints()
			l:SetPoint("BOTTOMLEFT", 16, 14 + (3 - k) * 40)
		end
	end
end

function P.Refresh()
	if not ui or not ui:IsShown() then return end
	layout()
	local c = ns.Char()
	local prim = {}
	for _, skill in ipairs(ns.ALL_PROFESSIONS) do
		if c.prof[skill] and not IS_SECONDARY[skill] then prim[#prim + 1] = skill end
	end
	for i, s in ipairs(ui.prim) do fillSection(s, prim[i], prim[i] and c.prof[prim[i]]) end
	for i, s in ipairs(ui.sec) do
		local sk = SECONDARY[i]
		fillSection(s, sk, c.prof[sk])
		if not c.prof[sk] then s.head:SetText(ns.ProfessionName(sk)) end
	end
	-- botones seguros (solo fuera de combate)
	if not (InCombatLockdown and InCombatLockdown()) then
		for _, s in ipairs(overs) do s:Sync() end
	end
end

function P.Show(parent)
	if not ui then build(parent) end
	ui:Show()
	P.Refresh()
	if C_Timer then C_Timer.After(0, function() if P.IsShown() and not (InCombatLockdown and InCombatLockdown()) then for _, s in ipairs(overs) do s:Sync() end end end) end
end
function P.Hide() if ui then ui:Hide() end end
function P.IsShown() return ui and ui:IsShown() or false end
P.UI = function() return ui end

ns.On("SETTINGS", function() if P.IsShown() then P.Refresh() end end)
ns.On("DATA", function() if P.IsShown() then P.Refresh() end end)
