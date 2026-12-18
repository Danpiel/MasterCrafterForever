-- MasterCrafter Forever · Inicio: tus profesiones (moderna o como la ventana del juego), estadísticas
-- (lo que has creado y su beneficio estimado, puntos subidos, recetas aprendidas), próximos pasos de la
-- guía y lo ganado por profesión. También lleva el registro de lo que creas (por personaje).
local ADDON, ns = ...
local L, W = ns.L, ns.W
local H = {}
ns.Home = H

local DAY = 86400
local KEEP_DAYS = 35
local function today() return math.floor((time and time() or 0) / DAY) end

-------------------------------------------------------------------------------
-- Registro: cada creación de una receta suma 1 y su beneficio estimado (venta − materiales)
-------------------------------------------------------------------------------
local function stats()
	local c = ns.Char()
	c.stats = c.stats or { n = 0, profit = 0, bySkill = {}, days = {} }
	local s = c.stats
	s.bySkill = s.bySkill or {}
	s.days = s.days or {}
	s.daySkill = s.daySkill or {}   -- (1.13.1) [día] = { [profesión] = { n, profit } } para el periodo de «Ganado»
	return s
end
H.Stats = stats

local function prune(t)
	local d0 = today() - KEEP_DAYS
	for d in pairs(t) do if d < d0 then t[d] = nil end end
end

function H.Record(spell)
	local rec = spell and ns.GetRecipe(spell)
	if not rec then return end
	local bd = ns.Prices.Breakdown(rec)
	local profit = bd and bd.profit or 0
	local s = stats()
	s.n = s.n + 1
	s.profit = s.profit + profit
	local sk = s.bySkill[rec.skill] or { n = 0, profit = 0 }
	sk.n, sk.profit = sk.n + 1, sk.profit + profit
	s.bySkill[rec.skill] = sk
	local d = today()
	local day = s.days[d] or { n = 0, profit = 0 }
	day.n, day.profit = day.n + 1, day.profit + profit
	s.days[d] = day
	s.daySkill[d] = s.daySkill[d] or {}
	local ds = s.daySkill[d][rec.skill] or { n = 0, profit = 0 }
	ds.n, ds.profit = ds.n + 1, ds.profit + profit
	s.daySkill[d][rec.skill] = ds
	prune(s.days)
	prune(s.daySkill)
	if H.IsShown() then H.Refresh() end
end

-- Ganado por profesión en un periodo: TODAY, D3, D7 o FOREVER (todo lo contado)
function H.EarnBySkill(period)
	local s = stats()
	if not period or period == "FOREVER" then return s.bySkill end
	local days = period == "TODAY" and 1 or (period == "D3" and 3 or 7)
	local out = {}
	for d = today() - days + 1, today() do
		for skill, v in pairs(s.daySkill[d] or {}) do
			local o = out[skill] or { n = 0, profit = 0 }
			o.n, o.profit = o.n + v.n, o.profit + v.profit
			out[skill] = o
		end
	end
	return out
end

-- Lo de los últimos 7 días (hoy incluido)
function H.Week()
	local s = stats()
	local n, p = 0, 0
	for d = today() - 6, today() do
		local x = s.days[d]
		if x then n, p = n + x.n, p + x.profit end
	end
	return n, p
end

-- Puntos subidos: suma de rangos al empezar cada día; los de 7 días = ahora − el primer día de la ventana
local function rankSum()
	local sum = 0
	for _, p in pairs(ns.Char().prof or {}) do sum = sum + (p.rank or 0) end
	return sum
end
function H.SnapRanks()
	local c = ns.Char()
	c.rankDays = c.rankDays or {}
	if c.rankDays[today()] == nil then c.rankDays[today()] = rankSum() end
	prune(c.rankDays)
end
function H.PointsWeek()
	local c = ns.Char()
	local days = c.rankDays or {}
	local base
	for d = today() - 6, today() do
		if days[d] then base = days[d] break end
	end
	return math.max(0, rankSum() - (base or rankSum()))
end

-- Recetas aprendidas de tus profesiones / las que hay
function H.RecipeCount()
	local c = ns.Char()
	local known, total = 0, 0
	for skill in pairs(c.prof or {}) do
		for spell in pairs(ns.Recipes[skill] or {}) do
			local rec = ns.GetRecipe(spell)
			if rec and not ns.HideSeason(rec) then
				total = total + 1
				if c.known[spell] then known = known + 1 end
			end
		end
	end
	return known, total
end

local ev = CreateFrame("Frame")
H.eventFrame = ev
pcall(ev.RegisterUnitEvent, ev, "UNIT_SPELLCAST_SUCCEEDED", "player")
ev:SetScript("OnEvent", function(_, _, _, _, spellID)
	spellID = ns.Plain(spellID)
	if spellID and ns.SpellSkill[spellID] then H.Record(spellID) end
end)
ns.On("LOGIN", function() H.SnapRanks() end)
ns.On("DATA", function() H.SnapRanks() if H.IsShown() then H.Refresh() end end)

-------------------------------------------------------------------------------
-- Interfaz
-------------------------------------------------------------------------------
local ui
local MUTED = { 0.58, 0.62, 0.7 }

-- Rango por el tope: 75 Aprendiz, 150 Oficial, 225 Experto, 300 Artesano
function H.RankName(max)
	if not max then return "" end
	if max >= 300 then return L.RANK_4 elseif max >= 225 then return L.RANK_3 elseif max >= 150 then return L.RANK_2 end
	return L.RANK_1
end

local function card(parent)
	local c = CreateFrame("Frame", nil, parent, "BackdropTemplate")
	W.Backdrop(c, "inset")
	c.title = W.Text(c, 11, MUTED[1], MUTED[2], MUTED[3])
	c.title:SetPoint("TOPLEFT", 14, -12)
	return c
end

-- Tarjeta de estadística: icono, título pequeño, cifra grande y una línea debajo
local function statCard(parent, icon)
	local c = card(parent)
	c:SetHeight(64)
	c.icon = c:CreateTexture(nil, "ARTWORK")
	c.icon:SetSize(36, 36)
	c.icon:SetPoint("LEFT", 12, 0)
	c.icon:SetTexture(icon)
	c.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	c.title:ClearAllPoints()
	c.title:SetPoint("TOPLEFT", c.icon, "TOPRIGHT", 12, 2)
	c.value = W.Text(c, 17, 1, 1, 1)
	c.value:SetPoint("TOPLEFT", c.title, "BOTTOMLEFT", 0, -3)
	c.sub = W.Text(c, 10, MUTED[1], MUTED[2], MUTED[3])
	c.sub:SetPoint("TOPLEFT", c.value, "BOTTOMLEFT", 0, -2)
	return c
end

-- Barra fina (moderna) o barra del juego (clásica)
local function bar(parent, classic)
	local b = CreateFrame("StatusBar", nil, parent, "BackdropTemplate")
	b:SetMinMaxValues(0, 1)
	b.bg = b:CreateTexture(nil, "BACKGROUND")
	b.bg:SetAllPoints()
	b.text = W.Text(b, 10, 1, 1, 1)
	b.text:SetPoint("CENTER")
	b.text:SetJustifyH("CENTER")
	function b:Style(cl)
		if cl then
			self:SetStatusBarTexture(W.BarTexture("Interface\\TargetingFrame\\UI-StatusBar"))
			self.bg:SetTexture(W.WHITE)
			self.bg:SetVertexColor(0.05, 0.05, 0.05, 0.85)
			self:SetStatusBarColor(0.0, 0.55, 0.15)
		else
			self:SetStatusBarTexture(W.BarTexture(W.WHITE))
			self.bg:SetTexture(W.WHITE)
			self.bg:SetVertexColor(0, 0, 0, 0.45)
			local r, g, bl = W.Accent()
			self:SetStatusBarColor(r, g, bl)
		end
		self.text:SetShown(cl and true or false)
	end
	b:Style(classic)
	return b
end

-- Una fila de profesión: icono, nombre, rango, barra y nivel; clic abre su libro
local function profRow(parent)
	local r = CreateFrame("Button", nil, parent)
	r.icon = r:CreateTexture(nil, "ARTWORK")
	r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	r.name = W.Text(r, 12)
	r.rank = W.Text(r, 11, MUTED[1], MUTED[2], MUTED[3])
	r.bar = bar(r)
	r.num = W.Text(r, 11, MUTED[1], MUTED[2], MUTED[3])
	r.num:SetJustifyH("RIGHT")
	r.hl = r:CreateTexture(nil, "BACKGROUND")
	r.hl:SetAllPoints()
	r.hl:SetTexture(W.WHITE)
	r.hl:SetVertexColor(1, 1, 1, 0.05)
	r.hl:Hide()
	r:SetScript("OnEnter", function(self) self.hl:Show() end)
	r:SetScript("OnLeave", function(self) self.hl:Hide() end)
	r:SetScript("OnClick", function(self) if self.skill then H.OpenProfession(self.skill) end end)
	function r:Layout(classic)
		self.icon:ClearAllPoints() self.name:ClearAllPoints() self.rank:ClearAllPoints()
		self.bar:ClearAllPoints() self.num:ClearAllPoints()
		self.bar:Style(classic)
		if classic then
			-- como la ventana de profesiones del juego: icono grande, nombre dorado y barra con la cifra dentro
			self:SetHeight(44)
			self.icon:SetSize(36, 36)
			self.icon:SetPoint("LEFT", 4, 0)
			self.name:SetPoint("TOPLEFT", self.icon, "TOPRIGHT", 10, -1)
			self.name:SetTextColor(1, 0.82, 0)
			self.rank:SetPoint("LEFT", self.name, "RIGHT", 6, 0)
			self.bar:SetPoint("BOTTOMLEFT", self.icon, "BOTTOMRIGHT", 10, 1)
			self.bar:SetPoint("RIGHT", self, "RIGHT", -6, 0)
			self.bar:SetHeight(14)
			self.num:Hide()
		else
			self:SetHeight(30)
			self.icon:SetSize(22, 22)
			self.icon:SetPoint("LEFT", 2, 0)
			self.name:SetPoint("LEFT", self.icon, "RIGHT", 8, 0)
			self.name:SetTextColor(0.91, 0.89, 0.82)
			self.rank:SetPoint("LEFT", self.name, "RIGHT", 6, 0)
			self.num:SetPoint("RIGHT", -4, 0)
			self.num:SetWidth(60)
			self.num:Show()
			self.bar:SetPoint("RIGHT", self.num, "LEFT", -6, 0)
			self.bar:SetSize(120, 6)
		end
	end
	return r
end

-- Línea de «próximo paso»
local function stepRow(parent)
	local r = CreateFrame("Button", nil, parent)
	r:SetHeight(34)
	r.icon = r:CreateTexture(nil, "ARTWORK")
	r.icon:SetSize(22, 22)
	r.icon:SetPoint("LEFT", 2, 0)
	r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	r.text = W.Text(r, 12)
	r.text:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 8, 1)
	r.text:SetPoint("RIGHT", -4, 0)
	r.sub = W.Text(r, 10, MUTED[1], MUTED[2], MUTED[3])
	r.sub:SetPoint("TOPLEFT", r.text, "BOTTOMLEFT", 0, -2)
	r.sub:SetPoint("RIGHT", -4, 0)
	r.hl = r:CreateTexture(nil, "BACKGROUND")
	r.hl:SetAllPoints()
	r.hl:SetTexture(W.WHITE)
	r.hl:SetVertexColor(1, 1, 1, 0.05)
	r.hl:Hide()
	r:SetScript("OnEnter", function(self) self.hl:Show() end)
	r:SetScript("OnLeave", function(self) self.hl:Hide() end)
	r:SetScript("OnClick", function(self) if self.spell then ns.Book.Select(self.spell) end end)
	return r
end

local function build(parent)
	ui = CreateFrame("Frame", nil, parent)
	ui:SetPoint("TOPLEFT", 18, -52)
	ui:SetPoint("BOTTOMRIGHT", -18, 36)
	-- estadísticas
	ui.stats = {}
	local icons = { "Interface\\ICONS\\INV_Misc_Coin_02", "Interface\\ICONS\\Trade_BlackSmithing",
		"Interface\\ICONS\\Spell_Holy_SurgeOfLight", "Interface\\ICONS\\INV_Misc_Book_09" }
	for i = 1, 4 do ui.stats[i] = statCard(ui, icons[i]) end
	-- tus profesiones
	ui.profs = card(ui)
	ui.profs.rows = {}
	-- próximos pasos
	-- (1.12.5) debajo de tus profesiones: el próximo paso de la guía de tus dos profesiones principales
	ui.guide = card(ui)
	ui.guide.rows = {}
	ui.next = card(ui)
	ui.next.rows = {}
	ui.next.more = W.Link(ui.next, L.HOME_OPEN_BOOK, 12, function() ns.Book.Show(nil, "BOOK") end)
	ui.next.more:SetPoint("TOPRIGHT", -14, -10)
	ui.next.empty = W.Text(ui.next, 11, MUTED[1], MUTED[2], MUTED[3])
	ui.next.empty:SetPoint("TOPLEFT", 14, -36)
	ui.next.empty:SetText(L.HOME_TOP_EMPTY)
	-- (1.16) objetos que fabricas tú y que piden las libranzas, con su margen
	ui.writs = card(ui)
	ui.writs.rows = {}
	ui.writs.more = W.Link(ui.writs, L.HOME_WRITS_OPEN, 12, function() ns.Book.Show(nil, "WRITS") end)
	ui.writs.more:SetPoint("TOPRIGHT", -14, -10)
	ui.writs.empty = W.Text(ui.writs, 11, MUTED[1], MUTED[2], MUTED[3])
	ui.writs.empty:SetPoint("TOPLEFT", 14, -34)
	ui.writs.empty:SetPoint("RIGHT", -14, 0)
	ui.writs.empty:SetWordWrap(true)
	ui.writs.empty:SetText(L.WRIT_CRAFT_EMPTY)
	-- ganado por profesión
	ui.earn = card(ui)
	ui.earn.rows = {}
	ui.earn.empty = W.Text(ui.earn, 11, MUTED[1], MUTED[2], MUTED[3])
	ui.earn.empty:SetPoint("TOPLEFT", 14, -60)
	ui.earn.empty:SetPoint("RIGHT", -14, 0)
	ui.earn.empty:SetWordWrap(true)
	ui.earn.empty:SetText(L.HOME_EARN_EMPTY)
	-- periodo: hoy, 3 días, 7 días o FOREVER
	ui.earn.period = W.Chips(ui.earn, {
		{ value = "TODAY", label = L.ACC_TODAY },
		{ value = "D3", label = L.HOME_D3 },
		{ value = "D7", label = L.ACC_WEEK },
		{ value = "FOREVER", label = "FOREVER" },
	}, function() return ns.P.general.homeEarnPeriod or "FOREVER" end, function(v) ns.P.general.homeEarnPeriod = v H.Refresh() end)
	ui.earn.period:SetPoint("TOPLEFT", 10, -28)   -- (1.16.4) debajo del título: antes se le montaba encima
	ui.view = W.Link(ui.profs, "", 12, function()
		ns.P.general.homeClassic = not ns.P.general.homeClassic
		H.Refresh()
	end)
	ui.view:SetPoint("TOPRIGHT", -14, -10)
	ui.view.tip = L.HOME_VIEW_TIP
	-- (1.19) «Cómo usar MasterCrafter»: abre el tutorial
	ui.howto = W.Button(ui, L.TUT_BTN, 200, 22, function() if ns.News then ns.News.ShowTutorial() end end)
	ui.howto:SetPoint("TOPLEFT", ui, "BOTTOMLEFT", 0, -8)
	ui.howto.icon = ui.howto:CreateTexture(nil, "ARTWORK")
	ui.howto.icon:SetSize(14, 14)
	ui.howto.icon:SetTexture("Interface\\ICONS\\INV_Misc_Book_09")
	ui.howto.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	ui.howto.icon:SetPoint("RIGHT", ui.howto.text, "LEFT", -6, 0)
	ui.howto:SetWidth((ui.howto.text:GetStringWidth() or 160) + 44)
	ui.howto.text:ClearAllPoints()
	ui.howto.text:SetPoint("CENTER", 10, 0)
end

local function layout()
	local w = ui:GetWidth()
	if not w or w <= 0 then w = 772 end
	local gap = 12
	local sw = (w - 3 * gap) / 4
	for i, c in ipairs(ui.stats) do
		c:ClearAllPoints()
		c:SetPoint("TOPLEFT", (i - 1) * (sw + gap), 0)
		c:SetWidth(sw)
	end
	local lw = math.floor(w * 0.53)
	ui.profs:ClearAllPoints()
	ui.profs:SetPoint("TOPLEFT", 0, -76)
	ui.profs:SetWidth(lw)
	ui.guide:ClearAllPoints()
	ui.guide:SetPoint("TOPLEFT", ui.profs, "BOTTOMLEFT", 0, -gap)
	ui.guide:SetPoint("BOTTOMLEFT", 0, 0)
	ui.guide:SetWidth(lw)
	ui.next:ClearAllPoints()
	ui.next:SetPoint("TOPLEFT", ui.profs, "TOPRIGHT", gap, 0)
	ui.next:SetPoint("RIGHT", ui, "RIGHT", 0, 0)
	ui.next:SetHeight(152)
	ui.writs:ClearAllPoints()
	ui.writs:SetPoint("TOPLEFT", ui.next, "BOTTOMLEFT", 0, -gap)
	ui.writs:SetPoint("RIGHT", ui, "RIGHT", 0, 0)
	ui.writs:SetHeight(146)
	ui.earn:ClearAllPoints()
	ui.earn:SetPoint("TOPLEFT", ui.writs, "BOTTOMLEFT", 0, -gap)
	ui.earn:SetPoint("BOTTOMRIGHT", ui, "BOTTOMRIGHT", 0, 0)
end

local function money(v, signed)
	if not v then return "" .. ns.MC() .. "?|r" end
	return ns.Coins(math.floor(v + 0.5), signed, true, true)
end

-- Recetas aprendidas más rentables (beneficio estimado por unidad), de todas tus profesiones
local topCache
function H.TopRecipes(n)
	if not topCache then
		topCache = {}
		local c = ns.Char()
		for skill in pairs(c.prof or {}) do
			for spell in pairs(ns.Recipes[skill] or {}) do
				if c.known[spell] then
					local rec = ns.GetRecipe(spell)
					if rec and not ns.HideSeason(rec) then
						local bd = ns.Prices.Breakdown(rec)
						if bd and bd.profit and bd.profit > 0 then topCache[#topCache + 1] = { rec = rec, profit = bd.profit } end
					end
				end
			end
		end
		table.sort(topCache, function(a, b) return a.profit > b.profit end)
	end
	local out = {}
	for i = 1, math.min(n or 4, #topCache) do out[i] = topCache[i] end
	return out
end
for _, e in ipairs({ "DATA", "PRICES", "SCAN_DONE" }) do ns.On(e, function() topCache = nil end) end

-- Próximo paso de la guía de una profesión: la entrada en la que estás (o la siguiente por hacer)
local SECONDARY = { [185] = true, [129] = true, [356] = true }
function H.NextGuideStep(skill)
	local GV = ns.GuideView
	local g = GV and GV.Guide(skill)
	if not GV or not g then return nil end
	local rank, maxR = ns.SkillOf(skill)
	local display = GV.Display(g, skill, maxR)
	for _, e in ipairs(display) do
		local st = GV.EntryState(e, rank, maxR)
		if st == "now" or st == "todo" then return GV.EntryInfo(skill, e), e, e.st and GV.RankNeedText(skill, e.st, maxR) or nil end
	end
	return false
end
function H.RefreshGuide()
	local gc = ui.guide
	gc.title:SetText(L.HOME_GUIDE)
	local c = ns.Char()
	local list = {}
	for _, skill in ipairs(ns.ALL_PROFESSIONS) do
		if c.prof[skill] and not SECONDARY[skill] and #list < 2 then list[#list + 1] = skill end
	end
	for i = 1, math.max(2, #gc.rows) do
		local r = gc.rows[i]
		local skill = list[i]
		if skill and not r then
			r = stepRow(gc)
			r:SetHeight(46)
			r.prof = W.Text(r, 10, MUTED[1], MUTED[2], MUTED[3])
			r.prof:ClearAllPoints()
			r.prof:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 8, 1)
			r.text:ClearAllPoints()
			r.text:SetPoint("TOPLEFT", r.prof, "BOTTOMLEFT", 0, -2)
			r.text:SetPoint("RIGHT", -4, 0)
			r.icon:SetSize(30, 30)
			r:SetScript("OnClick", function(self)
				if ns.GuideView and self.skill then ns.GuideView.SetSkill(self.skill) end
				ns.Book.SetPage("GUIDE")
			end)
			gc.rows[i] = r
		end
		if r then
			if skill then
				r.skill = skill
				r:ClearAllPoints()
				r:SetPoint("TOPLEFT", 14, -34 - (i - 1) * 52)
				r:SetPoint("RIGHT", gc, "RIGHT", -14, 0)
				r.prof:SetText("|T" .. (ns.PROF_ICON[skill] or 134400) .. ":12:12|t " .. ns.ProfessionName(skill))
				local info, _, need = H.NextGuideStep(skill)
				if info then
					r.icon:SetTexture(info.icon)
					r.text:SetText(info.title)
					r.sub:SetText(need or info.sub or "")
				elseif info == false then
					r.icon:SetTexture(ns.PROF_ICON[skill])
					r.text:SetText("|cff4cd17a" .. L.HOME_GUIDE_DONE .. "|r")
					r.sub:SetText("")
				else
					r.icon:SetTexture(ns.PROF_ICON[skill])
					r.text:SetText(ns.MC() .. L.HOME_GUIDE_NONE .. "|r")
					r.sub:SetText("")
				end
				r:Show()
			else r:Hide() end
		end
	end
	gc.empty = gc.empty or W.Text(gc, 11, MUTED[1], MUTED[2], MUTED[3])
	gc.empty:ClearAllPoints()
	gc.empty:SetPoint("TOPLEFT", 14, -36)
	gc.empty:SetText(L.HOME_GUIDE_EMPTY)
	gc.empty:SetShown(#list == 0)
end

function H.Refresh()
	if not ui or not ui:IsShown() then return end
	layout()
	local r, g, b = W.Accent()
	local classicSkin = ns.Skin() == "CLASSIC"
	for _, c in ipairs({ ui.profs, ui.next, ui.earn, ui.writs, unpack(ui.stats) }) do W.Backdrop(c, "inset") end
	if ui.howto then ui.howto:Reskin() end
	ui.next.more:Reskin() ui.view:Reskin()
	local tr, tg, tb = W.RoleColor("head")
	-- estadísticas
	local s = stats()
	local wn, wp = H.Week()
	local known, total = H.RecipeCount()
	local st = ui.stats
	st[1].title:SetText(L.HOME_S_PROFIT)
	st[1].value:SetText(money(s.profit, true))
	st[1].sub:SetText(string.format(L.HOME_S_WEEK, money(wp, true)))
	st[2].title:SetText(L.HOME_S_CRAFTED)
	st[2].value:SetText(tostring(s.n))
	st[2].sub:SetText(string.format(L.HOME_S_WEEK, tostring(wn)))
	st[3].title:SetText(L.HOME_S_POINTS)
	st[3].value:SetText("+" .. H.PointsWeek())
	st[3].sub:SetText(L.HOME_S_7DAYS)
	st[4].title:SetText(L.HOME_S_RECIPES)
	st[4].value:SetText(tostring(known))
	st[4].sub:SetText(string.format(L.HOME_S_OF, total))
	-- tus profesiones
	local classic = ns.P.general.homeClassic and true or false
	ui.profs.title:SetText(L.HOME_PROFS)
	ui.view:SetLabel(classic and L.HOME_VIEW_MODERN or L.HOME_VIEW_CLASSIC)
	local c = ns.Char()
	local y = -36
	local n = 0
	for _, skill in ipairs(ns.ALL_PROFESSIONS) do
		local p = c.prof[skill]
		if p then
			n = n + 1
			local row = ui.profs.rows[n] or profRow(ui.profs)
			ui.profs.rows[n] = row
			row:Layout(classic)
			row.skill = skill
			row:ClearAllPoints()
			row:SetPoint("TOPLEFT", 14, y)
			row:SetPoint("RIGHT", ui.profs, "RIGHT", -14, 0)
			row.icon:SetTexture(ns.PROF_ICON[skill])
			row.name:SetText(ns.ProfessionName(skill))
			row.rank:SetText(H.RankName(p.max))
			local frac = (p.max and p.max > 0) and (p.rank or 0) / p.max or 0
			row.bar:SetValue(frac)
			if classic then row.bar:SetStatusBarColor(W.ProfBarColor(skill, 0.0, 0.55, 0.15))
			else row.bar:SetStatusBarColor(W.ProfBarColor(skill, r, g, b)) end
			row.bar.text:SetText((p.rank or 0) .. " / " .. (p.max or "?"))
			row.num:SetText((p.rank or 0) .. " / " .. (p.max or "?"))
			row:Show()
			y = y - row:GetHeight() - (classic and 4 or 2)
		end
	end
	for i = n + 1, #ui.profs.rows do ui.profs.rows[i]:Hide() end
	-- (1.15.2) cooldowns largos de este personaje: cartel resaltado, como el de la receta
	local cdl = ns.Cooldowns and ns.Cooldowns.Lines(c, true) or {}
	local cb = ui.profs.cdb
	if not cb then
		cb = CreateFrame("Frame", nil, ui.profs, "BackdropTemplate")
		cb.icon = cb:CreateTexture(nil, "ARTWORK")
		cb.icon:SetSize(30, 30)
		cb.icon:SetPoint("LEFT", 12, 0)
		cb.icon:SetTexture("Interface\\ICONS\\INV_Misc_PocketWatch_01")
		cb.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
		cb.text = W.Text(cb, 12, 1, 0.82, 0)
		cb.text:SetPoint("LEFT", cb.icon, "RIGHT", 10, 0)
		cb.text:SetPoint("RIGHT", cb, "RIGHT", -12, 0)
		cb.text:SetWordWrap(true)
		ui.profs.cdb = cb
	end
	if #cdl > 0 then
		local ready = false
		for _, g in ipairs(ns.Cooldowns.GROUPS) do
			local e = c.cd and c.cd[g.key]
			if e and e.verified and e.ready and e.ready <= (time and time() or 0) then ready = true end
		end
		W.Backdrop(cb, "inset")
		if ready then
			cb:SetBackdropColor(0.06, 0.16, 0.08, 1) cb:SetBackdropBorderColor(0.3, 0.82, 0.48, 1)
		else
			cb:SetBackdropColor(0.13, 0.10, 0.05, 1) cb:SetBackdropBorderColor(1, 0.82, 0, 1)
		end
		-- icono del objeto (el primero) y cada línea con el suyo
		local ents = ns.Cooldowns.Entries(c)
		cb.icon:SetTexture(ents[1] and ns.Cooldowns.Icon(ents[1]) or "Interface\\ICONS\\INV_Misc_PocketWatch_01")
		cb.text:SetText(table.concat(cdl, "\n"))
		cb.text:SetTextColor(1, 0.82, 0)
		local h = math.max(46, #cdl * 16 + 20)
		cb:ClearAllPoints()
		cb:SetPoint("TOPLEFT", ui.profs, "TOPLEFT", 14, y - 6)
		cb:SetPoint("RIGHT", ui.profs, "RIGHT", -14, 0)
		cb:SetHeight(h)
		cb:Show()
		y = y - 12 - h
	else
		cb:Hide()
	end
	if ui.profs.cd then ui.profs.cd:SetText("") end
	-- (1.15.8) cooldowns de tus alters: cartelito pequeño (dorado; verde si alguno está listo)
	local al, alist = {}, {}
	if ns.Cooldowns and ns.Cooldowns.AltLines then al, alist = ns.Cooldowns.AltLines(4) end
	local ab = ui.profs.altb
	if not ab then
		ab = CreateFrame("Frame", nil, ui.profs, "BackdropTemplate")
		ab.title = W.Text(ab, 10, 0.6, 0.58, 0.52)
		ab.title:SetPoint("TOPLEFT", 8, -5)
		ab.text = W.Text(ab, 11, 1, 0.82, 0)
		ab.text:SetPoint("TOPLEFT", ab.title, "BOTTOMLEFT", 0, -3)
		ab.text:SetPoint("RIGHT", ab, "RIGHT", -8, 0)
		ab.text:SetWordWrap(true)
		ui.profs.altb = ab
	end
	if #al > 0 then
		local ready = false
		for _, x in ipairs(alist) do if (x.e.ready or 0) <= (time and time() or 0) then ready = true end end
		W.Backdrop(ab, "inset")
		if ready then ab:SetBackdropColor(0.06, 0.16, 0.08, 1) ab:SetBackdropBorderColor(0.3, 0.82, 0.48, 1)
		else ab:SetBackdropColor(0.13, 0.10, 0.05, 1) ab:SetBackdropBorderColor(1, 0.82, 0, 1) end
		ab.title:SetText(L.CD_ALTS_TITLE)
		ab.text:SetText(table.concat(al, "\n"))
		ab.text:SetTextColor(1, 0.82, 0)
		local h = #al * 17 + 26
		ab:ClearAllPoints()
		ab:SetPoint("TOPLEFT", ui.profs, "TOPLEFT", 14, y - 6)
		ab:SetPoint("RIGHT", ui.profs, "RIGHT", -14, 0)
		ab:SetHeight(h)
		ab:Show()
		y = y - 12 - h
	else
		ab:Hide()
	end
	ui.profs:SetHeight(math.max(80, -y + 10))
	H.RefreshGuide()
	-- recetas más rentables
	ui.next.title:SetText(L.HOME_TOP)
	local k = 0
	for _, e in ipairs(H.TopRecipes(3)) do
		k = k + 1
		local row = ui.next.rows[k] or stepRow(ui.next)
		ui.next.rows[k] = row
		row.spell = e.rec.spell
		row:ClearAllPoints()
		row:SetPoint("TOPLEFT", 14, -34 - (k - 1) * 38)
		row:SetPoint("RIGHT", ui.next, "RIGHT", -14, 0)
		row.icon:SetTexture(ns.Book.RecipeIcon(e.rec))
		row.text:SetText(W.SpellName(e.rec.spell))
		local can = ns.Book.CanMake and ns.Book.CanMake(e.rec) or 0
		row.sub:SetText(string.format(L.HOME_TOP_SUB, ns.ProfessionName(e.rec.skill), ns.Coins(math.floor(e.profit + 0.5), true, true, true), can))
		row:Show()
	end
	for i2 = k + 1, #ui.next.rows do ui.next.rows[i2]:Hide() end
	ui.next.empty:SetShown(k == 0)
	-- (1.16) fabricables para libranzas: los de más margen
	ui.writs.title:SetText(L.HOME_WRITS)
	local wl = ns.WritView and ns.WritView.Craftables(true) or {}
	table.sort(wl, function(a2, b2) return (a2.profit or -1e12) > (b2.profit or -1e12) end)
	local wn = 0
	for _, e in ipairs(wl) do
		if wn >= 5 then break end
		wn = wn + 1
		local row = ui.writs.rows[wn]
		if not row then
			row = CreateFrame("Button", nil, ui.writs)
			row:SetHeight(20)
			row.icon = row:CreateTexture(nil, "ARTWORK")
			row.icon:SetSize(16, 16)
			row.icon:SetPoint("LEFT")
			row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
			row.val = W.Text(row, 12)
			row.val:SetPoint("RIGHT")
			row.val:SetJustifyH("RIGHT")
			row.name = W.Text(row, 12)
			row.name:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
			row.name:SetPoint("RIGHT", row.val, "LEFT", -6, 0)
			row.name:SetWordWrap(false)
			row:SetScript("OnClick", function(self) if self.spell then ns.Book.Select(self.spell) ns.Book.SetPage("BOOK") end end)
			ui.writs.rows[wn] = row
		end
		row.spell = e.spell
		row:ClearAllPoints()
		row:SetPoint("TOPLEFT", 14, -34 - (wn - 1) * 21)
		row:SetPoint("RIGHT", ui.writs, "RIGHT", -14, 0)
		row.icon:SetTexture(W.ItemIcon(e.item))
		row.name:SetText((W.ItemName(e.item) or W.SpellName(e.spell)) .. "  " .. ns.MC() .. ns.ProfessionName(e.skill) .. "|r")
		row.val:SetText(ns.ShoppingWindow.Margin(e.profit))
		row:Show()
	end
	for i2 = wn + 1, #ui.writs.rows do ui.writs.rows[i2]:Hide() end
	ui.writs.empty:SetShown(wn == 0)
	-- ganado por profesión
	ui.earn.title:SetText(L.HOME_EARN)
	local list = {}
	local best = 0
	ui.earn.period:Refresh()
	for skill, v in pairs(H.EarnBySkill(ns.P.general.homeEarnPeriod or "FOREVER")) do
		if v.n > 0 then list[#list + 1] = { skill = skill, v = v } best = math.max(best, math.abs(v.profit)) end
	end
	table.sort(list, function(a2, b2) return a2.v.profit > b2.v.profit end)
	local maxEarn = math.max(1, math.floor(((ui.earn:GetHeight() or 150) - 64) / 22))
	for i, e in ipairs(list) do
		if i > math.min(5, maxEarn) then break end
		local row = ui.earn.rows[i]
		if not row then
			row = CreateFrame("Frame", nil, ui.earn)
			row:SetHeight(18)
			row.name = W.Text(row, 12)
			row.name:SetPoint("LEFT")
			row.val = W.Text(row, 12)
			row.val:SetPoint("RIGHT")
			row.val:SetJustifyH("RIGHT")
			row.bar = bar(row)
			row.bar:SetSize(90, 6)
			row.bar:SetPoint("RIGHT", row.val, "LEFT", -8, 0)
			ui.earn.rows[i] = row
		end
		row:ClearAllPoints()
		row:SetPoint("TOPLEFT", 14, -58 - (i - 1) * 22)
		row:SetPoint("RIGHT", ui.earn, "RIGHT", -14, 0)
		row.name:SetText(ns.ProfessionName(e.skill) .. "  " .. ns.MC() .. "×" .. e.v.n .. "|r")
		row.val:SetText(money(e.v.profit, true))
		row.bar:Style(false)
		row.bar:SetStatusBarColor(1, 0.82, 0)
		row.bar:SetValue(best > 0 and math.abs(e.v.profit) / best or 0)
		row:Show()
	end
	for i = #list + 1, #ui.earn.rows do ui.earn.rows[i]:Hide() end
	for i = math.min(5, maxEarn) + 1, #ui.earn.rows do ui.earn.rows[i]:Hide() end
	ui.earn.empty:SetShown(#list == 0)
	if classicSkin then
		for _, cc in ipairs({ ui.profs, ui.next, ui.earn, ui.writs }) do cc.title:SetTextColor(1, 0.82, 0) end
	else
		for _, cc in ipairs({ ui.profs, ui.next, ui.earn, ui.writs }) do cc.title:SetTextColor(MUTED[1], MUTED[2], MUTED[3]) end
	end
	for _, c2 in ipairs(ui.stats) do c2.value.mcfSTC(c2.value, tr, tg, tb) end
end

function H.Show(parent)
	if not ui then build(parent) end
	H.SnapRanks()
	ui:Show()
	H.Refresh()
end
function H.Hide() if ui then ui:Hide() end end
function H.IsShown() return ui and ui:IsShown() or false end
H.UI = function() return ui end

function H.OpenProfession(skill)
	ns.Book.Show(skill, "BOOK")
end
ns.On("SETTINGS", function() if H.IsShown() then H.Refresh() end end)
