-- MasterCrafter Forever · ventana «Lista de la compra»: un bloque por receta (proyecto) con
-- cantidad editable, materiales, coste y ganancia; vista por material; totales de inversión y ganancia.
local ADDON, ns = ...
local L, W = ns.L, ns.W
local S = ns.Shopping
local SW = {}
ns.ShoppingWindow = SW

local WIDTH, HEIGHT = 700, 600
local HEAD_H, ROW_H = 40, 19
local ARROW = "Interface\\ChatFrame\\ChatFrameExpandArrow"
local ICON_VENDOR = "Interface\\ICONS\\INV_Misc_Bag_07"

local f
local open = {}        -- [hechizo] = desplegado
local pools = { heads = {}, rows = {} }

local GOLD, GREEN, RED = "|cffffd100", "|cff40bf40", "|cffff5a4a"

-- margen con el formato de la lista: ganancia «~+» amarilla y cifras verdes; pérdida en rojo con «−»
-- (antes iba en gris sin signo y, con el texto claro de las skins nuevas, parecía una ganancia)
local function margin(v)
	if v == nil then return ns.MC() .. "?|r" end
	if v >= 0 then return GOLD .. "~+|r" .. GREEN .. ns.Coins(v) .. "|r" end
	return RED .. "~−" .. ns.Coins(-v) .. "|r"
end
SW.Margin = margin

-------------------------------------------------------------------------------
-- Cálculos
-------------------------------------------------------------------------------
-- Precio de compra de un material (subasta o vendedor, el más barato) y su origen
local function buyPrice(id) return ns.Prices.BuyPrice(id) end
SW.BuyPrice = buyPrice

local function matEntry(id, need, crafted, sub)
	local have = ns.Bank.Owned(id)
	local c = crafted[id] or 0
	local price, src = buyPrice(id)
	local craftCost = ns.Prices.CraftCost(id)
	return { id = id, need = need, have = have, bank = ns.Bank.Enabled() and ns.Bank.Count(id) or 0, mail = ns.Bank.Enabled() and ns.Bank.Mail(id) or 0, crafted = c, buy = math.max(0, need - have - c), price = price, src = src,
		craftable = craftCost ~= nil, craftCost = craftCost, crafting = ns.Prices.UseCraft(id) ~= nil, sub = sub }
end

-- Un proyecto: materiales (los que fabricas tú, desglosados), coste de lo que falta, venta y ganancia
function SW.Project(spell, qty)
	local rec = ns.GetRecipe(spell)
	if not rec then return nil end
	local bd = ns.Prices.Breakdown(rec)
	local p = { spell = spell, rec = rec, qty = qty, bd = bd, mats = {}, buy = 0, unknown = false }
	local need, crafted = S.RecipeNeeds(rec, qty)
	S.ExpandCrafts(need, crafted)
	local direct = {}
	for _, r in ipairs(rec.reagents) do
		direct[r.id] = true
		p.mats[#p.mats + 1] = matEntry(r.id, need[r.id], crafted, false)
	end
	local extra = {}
	for id, n in pairs(need) do if not direct[id] then extra[#extra + 1] = matEntry(id, n, crafted, true) end end
	table.sort(extra, function(a, b) return (W.ItemName(a.id) or "") < (W.ItemName(b.id) or "") end)
	for _, m in ipairs(extra) do p.mats[#p.mats + 1] = m end
	for _, m in ipairs(p.mats) do
		if m.buy > 0 then
			if m.price then p.buy = p.buy + m.buy * m.price else p.unknown = true end
		end
	end
	p.cost = bd.costBest and bd.costBest * qty or nil
	p.sale = bd.sale and bd.sale * qty or nil
	p.profit = bd.profit and bd.profit * qty or nil
	return p
end

-- (1.16) Un objeto suelto de la lista (libranza, entregable): se compra (o se fabrica si lo haces tú)
function SW.ItemProject(id, qty)
	local p = { item = id, key = "i" .. id, qty = qty, mats = {}, buy = 0, unknown = false, bd = {} }
	local need, crafted = { [id] = qty }, {}
	S.ExpandCrafts(need, crafted)
	p.mats[1] = matEntry(id, qty, crafted, false)
	for mid, n in pairs(need) do if mid ~= id then p.mats[#p.mats + 1] = matEntry(mid, n, crafted, true) end end
	for _, m in ipairs(p.mats) do
		if m.buy > 0 then
			if m.price then p.buy = p.buy + m.buy * m.price else p.unknown = true end
		end
	end
	p.cost = p.buy
	return p
end
-- (1.17.11) Un cajón saqueado: el cajón y, debajo, todos sus lotes (se compra solo uno)
function SW.CrateProject(id, e)
	local c = ns.Crates and ns.Crates[id]
	if not c then return nil end
	local p = { item = id, crate = true, key = "c" .. id, qty = e.n, mats = {}, buy = 0, unknown = false, bd = {}, noteAfter = 1 }
	local chosen = S.CrateBundle(id, e)
	p.mats[1] = matEntry(id, e.n, {}, false)
	local anyDone = false
	for _, b in ipairs(c.b) do
		local m = matEntry(b[1], b[2] * e.n, {}, true)
		m.alt, m.chosen = true, chosen and b[1] == chosen[1]
		if m.buy == 0 then anyDone = true end
		p.mats[#p.mats + 1] = m
	end
	for _, m in ipairs(p.mats) do
		if m.buy > 0 and (not m.alt or m.chosen) then
			if m.price then p.buy = p.buy + m.buy * m.price else p.unknown = true end
		end
	end
	p.ready = p.mats[1].buy == 0 and anyDone
	p.cost = p.buy
	return p
end

-- (1.18.3) Una libranza: la libranza y, debajo, el objeto que pide
function SW.WritProject(q, e)
	local w = ns.Writs and ns.Writs[q]
	if not w then return nil end
	local p = { item = w.w, writ = true, wq = q, key = "w" .. q, icon = "Interface\\ICONS\\INV_Misc_Note_02", qty = e.n, mats = {}, buy = 0, unknown = false, bd = {} }
	p.mats[1] = matEntry(w.w, e.n, {}, false)
	for _, d in ipairs(w.d or {}) do
		local m = matEntry(d[1], d[2] * e.n, {}, true)
		m.planned = S.CraftPlanned(d[1])
		p.mats[#p.mats + 1] = m
	end
	for _, m in ipairs(p.mats) do
		if m.buy > 0 and not m.planned then
			if m.price then p.buy = p.buy + m.buy * m.price else p.unknown = true end
		end
	end
	p.cost = p.buy
	return p
end

local function pname(p)
	if p.writ then
		-- (1.18.6) libranza: «Libranza: objeto que pide» (en vez de «Libranza del artesano: …»)
		local n = W.ItemName(p.item)
		n = n and (n:match("^[^:]+:%s*(.+)$") or n) or "…"
		return L.WRIT_W .. ": " .. n
	end
	return p.item and (W.ItemNameOr(p.item)) or W.SpellName(p.spell)
end
SW.ProjectName = pname

-- Lista ordenada de proyectos (por nombre) y totales; la inversión cuenta las bolsas una sola vez
function SW.Totals()
	local projects = {}
	for spell, qty in pairs(ns.db.shopping) do
		local p = SW.Project(spell, qty)
		if p then p.key = spell projects[#projects + 1] = p end
	end
	for id, qty in pairs(S.Items()) do projects[#projects + 1] = SW.ItemProject(id, qty) end
	for id, e in pairs(S.Crates()) do
		local cp = SW.CrateProject(id, e)
		if cp then projects[#projects + 1] = cp end
	end
	for q, e in pairs(S.Writs()) do
		local wp = SW.WritProject(q, e)
		if wp then projects[#projects + 1] = wp end
	end
	table.sort(projects, function(a, b)
		if (a.item and 1 or 0) ~= (b.item and 1 or 0) then return not a.item end
		return pname(a) < pname(b)
	end)
	local t = { invest = 0, sale = 0, profit = 0, unknown = false, projects = projects }
	for _, p in ipairs(projects) do
		if not p.item then
			if p.sale then t.sale = t.sale + p.sale else t.unknown = true end
			if p.profit then t.profit = t.profit + p.profit else t.unknown = true end
		end
	end
	t.mats = {}
	for _, e in ipairs(S.Needs()) do
		local m = matEntry(e.id, e.need, { [e.id] = e.crafted }, false)
		t.mats[#t.mats + 1] = m
		if m.buy > 0 then
			if m.price then t.invest = t.invest + m.buy * m.price else t.unknown = true end
		end
	end
	return t
end

-------------------------------------------------------------------------------
-- Piezas reutilizables
-------------------------------------------------------------------------------
local function setSource(r, src, price, id)
	local s = src == "AH" and L.SRC_AH or src == "VENDOR" and L.SRC_VENDOR or "—"
	local extra = ""
	-- lo vende un vendedor: los dos precios (vendedor y subasta)
	if src == "VENDOR" and id then
		local ah = ns.Prices.AH(id)
		extra = " · " .. L.SRC_AH .. " " .. (ah and ns.Coins(ah, false, false, true) or "?")
	end
	r.name2:SetText(ns.MC() .. s .. (price and (" · " .. ns.Coins(price, false, false, true)) or "") .. extra .. "|r")
end

local function matRow(parent)
	local r = CreateFrame("Button", nil, parent)
	r:SetHeight(ROW_H)
	r.hl = r:CreateTexture(nil, "BACKGROUND")
	r.hl:SetAllPoints()
	r.hl:SetTexture(W.WHITE)
	r.hl:SetVertexColor(1, 0.82, 0, 0.08)
	r.hl:Hide()
	r.icon = r:CreateTexture(nil, "ARTWORK")
	r.icon:SetSize(16, 16)
	r.icon:SetPoint("LEFT", 2, 0)
	r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	r.total = W.Text(r, 11)
	r.total:SetPoint("RIGHT", -4, 0)
	r.total:SetWidth(90)
	r.total:SetJustifyH("RIGHT")
	r.buy = W.Text(r, 11)
	r.buy:SetPoint("RIGHT", r.total, "LEFT", -6, 0)
	r.buy:SetWidth(54)
	r.buy:SetJustifyH("RIGHT")
	r.have = W.Text(r, 11)
	r.have:SetPoint("RIGHT", r.buy, "LEFT", -6, 0)
	r.have:SetWidth(54)
	r.have:SetJustifyH("RIGHT")
	r.need = W.Text(r, 11)
	r.need:SetPoint("RIGHT", r.have, "LEFT", -6, 0)
	r.need:SetWidth(54)
	r.need:SetJustifyH("RIGHT")
	r.toggle = W.Button(r, L.SHOPW_CRAFTING, 92, 16, function(self)
		local row = self:GetParent()
		if row.itemID then ns.Prices.SetCraftPref(row.itemID, not row.crafting) end
	end)
	r.toggle:SetPoint("RIGHT", r.need, "LEFT", -6, 0)
	r.toggle.tip = L.SHOPW_TOGGLE_TIP
	r.name = W.Text(r, 11)
	r.name:SetPoint("LEFT", r.icon, "RIGHT", 6, 0)
	r.name2 = W.Text(r, 10)
	r.name2:SetPoint("LEFT", r.name, "RIGHT", 6, 0)
	r.name2:SetPoint("RIGHT", r.toggle, "LEFT", -6, 0)
	r:SetScript("OnClick", function(self)
		if not self.itemID then return end
		if IsModifiedClick and IsModifiedClick("CHATLINK") and ns.Book.InsertLink then
			ns.Book.InsertLink(ns.Book.ItemLink and ns.Book.ItemLink(self.itemID))
		elseif ns.Prices.IsAHOpen() then
			S.SearchAH(self.itemID)
		end
	end)
	r:SetScript("OnEnter", function(self)
		self.hl:Show()
		if self.itemID then
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			pcall(GameTooltip.SetItemByID, GameTooltip, self.itemID)
			S.AddVendorTip(self.itemID)
			ns.Bank.AddTooltipLines(self.itemID)
			GameTooltip:AddLine(L.SHOP_SEARCH_TIP, 0.6, 0.6, 0.6)
			GameTooltip:Show()
		end
	end)
	r:SetScript("OnLeave", function(self) self.hl:Hide() GameTooltip:Hide() end)
	return r
end

local function fillMat(r, m)
	r.itemID = m.id
	r.icon:SetTexture(W.ItemIcon(m.id))
	local nm = S.CoinMark(m.id) .. (W.ItemNameOr(m.id))
	r.name:SetText(nm)
	r.name:SetTextColor(m.buy > 0 and 0.91 or 0.5, m.buy > 0 and 0.89 or 0.5, m.buy > 0 and 0.82 or 0.5)
	r.crafting = m.crafting
	r.toggle:SetShown(m.craftable and true or false)
	if m.craftable then
		r.toggle:SetLabel(m.crafting and L.SHOPW_CRAFTING or L.SHOPW_BUYING)
		r.toggle:Reskin()
		local parts = {}
		if m.crafted > 0 then parts[#parts + 1] = GREEN .. string.format(L.SHOPW_YOU_CRAFT, m.crafted) .. "|r" end
		parts[#parts + 1] = L.SRC_AH .. " " .. (ns.Prices.AH(m.id) and ns.Coins(ns.Prices.AH(m.id), false, false, true) or "?")
		parts[#parts + 1] = L.SRC_CRAFT .. " " .. ns.Coins(m.craftCost, false, false, true)
		r.name2:SetText(ns.MC() .. table.concat(parts, " · ") .. "|r")
	else
		setSource(r, m.src, m.price, m.id)
	end
	if m.sub then r.name:SetText(ns.MC() .. "· |r" .. nm) end
	-- lo que tienes en el banco cuenta primero (y se avisa antes de comprarlo)
	if (m.bank or 0) > 0 then r.name2:SetText((r.name2:GetText() or "") .. "  |cff6fa8ff" .. string.format(L.BANK_IN, m.bank) .. "|r") end
	if (m.mail or 0) > 0 then r.name2:SetText((r.name2:GetText() or "") .. "  |cff6fa8ff" .. string.format(L.MAIL_IN, m.mail) .. "|r") end
	local alts = 0
	for _, a in ipairs(ns.Bank.Alts(m.id)) do alts = alts + a.bags + a.bank + a.mail end
	if alts > 0 then r.name2:SetText((r.name2:GetText() or "") .. "  |cffc09fff" .. string.format(L.ALT_TAG, alts) .. "|r") end
	r.need:SetText(tostring(m.need))
	r.have:SetText((m.have >= m.need and GREEN or RED) .. m.have .. "|r")
	r.buy:SetText(m.buy > 0 and tostring(m.buy) or "|TInterface\\RaidFrame\\ReadyCheck-Ready:12:12|t")
	if m.buy == 0 then r.total:SetText(ns.MC() .. "—|r")
	elseif m.price then r.total:SetText(ns.Coins(m.buy * m.price, false, true))
	else r.total:SetText(ns.MC() .. "?|r") end
end

local function colHeader(parent)
	local h = CreateFrame("Frame", nil, parent)
	h:SetHeight(14)
	local function t(txt, w, anchor, x)
		local s = W.Text(h, 10, 0.6, 0.58, 0.52)
		s:SetText(txt)
		if w then s:SetWidth(w) s:SetJustifyH("RIGHT") end
		s:SetPoint(unpack(anchor))
		return s
	end
	h.total = t(L.SHOPW_COL_TOTAL, 90, { "RIGHT", h, "RIGHT", -4, 0 })
	h.buy = t(L.SHOPW_COL_BUY, 54, { "RIGHT", h.total, "LEFT", -6, 0 })
	h.have = t(L.SHOPW_COL_HAVE, 54, { "RIGHT", h.buy, "LEFT", -6, 0 })
	h.need = t(L.SHOPW_COL_NEED, 54, { "RIGHT", h.have, "LEFT", -6, 0 })
	h.name = t(L.SHOPW_COL_MAT, nil, { "LEFT", h, "LEFT", 24, 0 })
	return h
end

local function projectHead(parent)
	local h = CreateFrame("Frame", nil, parent, "BackdropTemplate")
	h:SetHeight(HEAD_H)
	h.toggle = CreateFrame("Button", nil, h)
	h.toggle:SetSize(16, 16)
	h.toggle:SetPoint("TOPLEFT", 6, -12)
	h.arrow = h.toggle:CreateTexture(nil, "ARTWORK")
	h.arrow:SetAllPoints()
	h.arrow:SetTexture(ARROW)
	h.toggle:SetScript("OnClick", function() if h.key then open[h.key] = not open[h.key] SW.Refresh() end end)
	h.icon = h:CreateTexture(nil, "ARTWORK")
	h.icon:SetSize(28, 28)
	h.icon:SetPoint("TOPLEFT", 26, -6)
	h.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	h.iconHit = CreateFrame("Button", nil, h)
	h.iconHit:SetAllPoints(h.icon)
	h.iconHit:SetScript("OnClick", function() if h.key then open[h.key] = not open[h.key] SW.Refresh() end end)
	h.del = W.Button(h, "×", 22, 22, function()
		if h.writ then
			open[h.key] = nil
			S.SetWrit(h.wq, 0)
			ns.Print(string.format(L.SHOPW_REMOVED, W.ItemNameOr(h.item)))
		elseif h.crate then
			open[h.key] = nil
			S.SetCrate(h.item, 0)
			ns.Print(string.format(L.SHOPW_REMOVED, W.ItemNameOr(h.item)))
		elseif h.item then
			open[h.key] = nil
			S.SetItem(h.item, 0)
			ns.Print(string.format(L.SHOPW_REMOVED, W.ItemNameOr(h.item)))
		elseif h.spell then
			local name = W.SpellName(h.spell)
			open[h.spell] = nil
			S.Set(h.spell, 0)
			ns.Print(string.format(L.SHOPW_REMOVED, name))
		end
	end)
	h.del:SetPoint("RIGHT", -6, 0)
	h.del.tip = L.SHOPW_REMOVE_TIP
	h.profit = W.Text(h, 11)
	h.profit:SetPoint("RIGHT", h.del, "LEFT", -8, -6)
	h.profit:SetWidth(100)
	h.profit:SetJustifyH("RIGHT")
	h.profitLab = W.Text(h, 10, 0.6, 0.58, 0.52)
	h.profitLab:SetPoint("BOTTOMRIGHT", h.profit, "TOPRIGHT", 0, 2)
	h.profitLab:SetText(L.SHOPW_PROFIT)
	h.buyVal = W.Text(h, 11)
	h.buyVal:SetPoint("RIGHT", h.profit, "LEFT", -8, 0)
	h.buyVal:SetWidth(92)
	h.buyVal:SetJustifyH("RIGHT")
	h.buyLab = W.Text(h, 10, 0.6, 0.58, 0.52)
	h.buyLab:SetPoint("BOTTOMRIGHT", h.buyVal, "TOPRIGHT", 0, 2)
	h.buyLab:SetText(L.SHOPW_TO_BUY)
	h.plus = W.Button(h, "+", 22, 22)
	h.plus:SetPoint("RIGHT", h.buyVal, "LEFT", -12, 6)
	h.qty = W.Edit(h, 40, 22)
	h.qty:SetNumeric(true)
	h.qty:SetJustifyH("CENTER")
	h.qty:SetPoint("RIGHT", h.plus, "LEFT", -3, 0)
	h.minus = W.Button(h, "-", 22, 22)
	h.minus:SetPoint("RIGHT", h.qty, "LEFT", -3, 0)
	local function cur()
		if h.writ then return S.WritQuantity(h.wq) end
		if h.crate then return S.CrateQuantity(h.item) end
		if h.item then return S.ItemQuantity(h.item) end
		return h.spell and S.Quantity(h.spell)
	end
	local function commit(v)
		v = math.max(1, math.floor(tonumber(v) or 1))
		if h.writ then S.SetWrit(h.wq, v) elseif h.crate then S.SetCrate(h.item, v) elseif h.item then S.SetItem(h.item, v, true) elseif h.spell then S.Set(h.spell, v, true) end
	end
	h.plus:SetScript("OnClick", function() commit((cur() or 1) + 1) end)
	h.minus:SetScript("OnClick", function() commit((cur() or 1) - 1) end)
	h.qty:SetScript("OnEnterPressed", function(self) commit(self:GetText()) self:ClearFocus() end)
	h.qty:SetScript("OnEditFocusLost", function(self)
		if (h.item or h.spell) and tonumber(self:GetText()) ~= cur() then commit(self:GetText()) end
	end)
	h.qty.tip = L.SHOPW_QTY_TIP
	h.name = CreateFrame("Button", nil, h)
	h.name:SetPoint("TOPLEFT", h.icon, "TOPRIGHT", 8, 0)
	h.name:SetPoint("RIGHT", h.minus, "LEFT", -8, 0)
	h.name:SetHeight(16)
	h.name.text = W.Text(h.name, 13)
	h.name.text:SetPoint("LEFT")
	h.name.text:SetPoint("RIGHT")
	h.name:SetScript("OnClick", function() if h.key then open[h.key] = not open[h.key] SW.Refresh() end end)
	h.sub = W.Text(h, 10, 0.6, 0.58, 0.52)
	h.sub:SetPoint("TOPLEFT", h.name, "BOTTOMLEFT", 0, -2)
	h.sub:SetPoint("RIGHT", h.minus, "LEFT", -8, 0)
	-- pie del proyecto desplegado
	h.costLab = W.Text(parent, 11, 0.6, 0.58, 0.52)
	h.costLab:SetText(L.SHOPW_COST_ALL)
	h.costVal = W.Text(parent, 11)
	h.costVal:SetJustifyH("RIGHT")
	h.openBtn = W.Button(parent, L.GUIDE_OPEN, 130, 20, function() if h.spell then ns.Book.Select(h.spell) end end)
	h.craftBtn = W.Button(parent, L.CRAFT, 110, 20, function()
		if h.spell and h.rec then ns.Book.Craft(h.rec, S.Quantity(h.spell) or 1) end
	end)
	-- (local fix) with the recipe's profession closed in the game, «Open recipe» opens it too, and Create
	-- opens it (crafting with the next click) instead of only asking to press Create again, for good
	if ns.Book.OpenOver then
		local function spell() return h.spell and not h.item and h.spell or nil end
		h.openOver = ns.Book.OpenOver(h.openBtn, spell)
		h.craftOver = ns.Book.OpenOver(h.craftBtn, spell, false)
	end
	h.cols = colHeader(parent)
	return h
end

-------------------------------------------------------------------------------
-- Ventana
-------------------------------------------------------------------------------
local function create()
	-- por encima de todo (también de los paneles pegados a la subasta, el vendedor y el banco)
	f = W.Window("MasterCrafterForeverShopping", WIDTH, HEIGHT, L.SHOPW_TITLE, "DIALOG")
	SW.frame = f
	f:SetResizable(true)
	if f.SetResizeBounds then f:SetResizeBounds(520, 360, 1100, 1000) end
	f.count = W.Text(f, 11, 0.6, 0.58, 0.52)
	f.count:SetPoint("LEFT", f.title, "RIGHT", 8, 0)
	-- dos flechas: a la lista pequeña
	f.mini = W.IconButton(f, "Interface\\Buttons\\UI-Panel-SmallerButton-Up", 16, function()
		f:Hide()
		if ns.MiniShop then ns.MiniShop.Show() end
	end, L.MINI_TO_SMALL)
	f.mini.icon:SetTexCoord(0, 1, 0, 1)
	f.mini:SetPoint("RIGHT", f.close, "LEFT", -4, 0)
	f.age = W.Text(f, 10, 0.6, 0.58, 0.52)
	f.age:SetPoint("RIGHT", f.mini, "LEFT", -8, 0)
	f.age:SetJustifyH("RIGHT")
	f.hint = W.Text(f, 10, 0.6, 0.58, 0.52)
	f.hint:SetPoint("TOPLEFT", 14, -42)
	f.hint:SetText(L.SHOPW_FARM_LABEL)
	f.byMat = W.Check(f, L.SHOPW_BY_MAT, function() return ns.P.shopping and ns.P.shopping.byMaterial end,
		function(v) ns.P.shopping = ns.P.shopping or {} ns.P.shopping.byMaterial = v and true or false SW.Refresh() end)
	f.byMat:SetPoint("TOPRIGHT", -150, -38)
	-- Todo / Flores / Menas / Desuello: toda la lista, o solo lo que puedes recoger tú con esa profesión
	f.farm = {}
	local farmDefs = { { "ALL", L.SHOPW_FARM_ALL }, { "HERB", L.SHOPW_FARM_HERB, 182 }, { "ORE", L.SHOPW_FARM_ORE, 186 }, { "SKIN", L.SHOPW_FARM_SKIN, 393 } }
	for i = #farmDefs, 1, -1 do
		local d = farmDefs[i]
		local b = W.Button(f, d[2], d[1] == "ALL" and 56 or 74, 20, function()
			if d[1] == "ALL" then SW.farm = nil else SW.farm = (SW.farm ~= d[1]) and d[1] or nil end
			SW.Refresh()
		end)
		b.kind, b.skill = d[1], d[3]
		b.tip = d[3] and string.format(L.SHOPW_FARM_TIP, ns.ProfessionName(d[3])) or L.SHOPW_FARM_ALL_TIP
		if i == #farmDefs then b:SetPoint("RIGHT", f.byMat, "LEFT", -12, 0) else b:SetPoint("RIGHT", f.farm[i + 1], "LEFT", -4, 0) end
		f.farm[i] = b
	end
	f.hint:ClearAllPoints()
	f.hint:SetPoint("RIGHT", f.farm[1], "LEFT", -8, 0)

	f.box = CreateFrame("Frame", nil, f, "BackdropTemplate")
	f.box:SetPoint("TOPLEFT", 14, -62)
	f.box:SetPoint("BOTTOMRIGHT", -14, 130)
	f.sf = CreateFrame("ScrollFrame", nil, f.box)
	f.sf:SetPoint("TOPLEFT", 1, -1)
	f.sf:SetPoint("BOTTOMRIGHT", -1, 1)
	f.c = CreateFrame("Frame", nil, f.sf)
	f.c:SetSize(WIDTH - 32, 10)
	f.sf:SetScrollChild(f.c)
	f.sf:EnableMouseWheel(true)
	f.sf:SetScript("OnMouseWheel", function(self, delta)
		local max = math.max(0, f.c:GetHeight() - self:GetHeight())
		self:SetVerticalScroll(math.max(0, math.min(max, self:GetVerticalScroll() - delta * 30)))
	end)
	f.sbar = W.ScrollFor(f.sf, f.c, f.box)
	f.empty = W.Text(f.c, 12, 0.6, 0.58, 0.52)
	f.empty:SetPoint("TOP", 0, -40)
	f.empty:SetWidth(WIDTH - 80)
	f.empty:SetJustifyH("CENTER")
	f.empty:SetText(L.SHOPW_EMPTY)
	f.matCols = colHeader(f.c)

	-- totales
	f.tot = {}
	local labels = { L.SHOPW_T_INVEST, L.SHOPW_T_SALE, L.SHOPW_T_PROFIT }
	for i = 1, 3 do
		local b = CreateFrame("Frame", nil, f, "BackdropTemplate")
		b:SetHeight(46)
		b.lab = W.Text(b, 10, 0.6, 0.58, 0.52)
		b.lab:SetPoint("TOPLEFT", 10, -7)
		b.lab:SetText(labels[i])
		b.val = W.Text(b, 15)
		b.val:SetPoint("TOPLEFT", 10, -22)
		f.tot[i] = b
	end
	f.note = W.Text(f, 10, 0.6, 0.58, 0.52)
	f.note:SetPoint("BOTTOMLEFT", 14, 44)
	f.note:SetPoint("RIGHT", f, "RIGHT", -14, 0)
	f.note:SetText(L.SHOPW_BAGS_NOTE .. " " .. L.SHOPW_NOTE)
	f.note:SetWordWrap(true)
	f.scan = W.Button(f, L.SHOPW_SCAN, 220, 22, function() SW.ScanList() end)
	f.scan:SetPoint("BOTTOMLEFT", 14, 14)
	f.scan.tip = L.SHOPW_SCAN_TIP
	f.clear = W.Button(f, L.SHOP_CLEAR, 130, 22, function()
		if S.IsEmpty() then return end
		if f.confirmUntil and GetTime() < f.confirmUntil then
			f.confirmUntil = nil
			wipe(open)
			S.Clear()
		else
			f.confirmUntil = GetTime() + 4
			f.clear:SetLabel(RED .. L.SHOPW_CLEAR_CONFIRM .. "|r")
			C_Timer.After(4, function() if f.confirmUntil and GetTime() >= f.confirmUntil - 0.05 then f.confirmUntil = nil SW.Refresh() end end)
		end
	end)
	f.clear:SetPoint("BOTTOMRIGHT", -14, 14)
	f.grip = CreateFrame("Button", nil, f)
	f.grip:SetSize(14, 14)
	f.grip:SetPoint("BOTTOMRIGHT", -2, 2)
	f.grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
	f.grip:SetScript("OnMouseDown", function() f:StartSizing("BOTTOMRIGHT") end)
	f.grip:SetScript("OnMouseUp", function() f:StopMovingOrSizing() SW.Refresh() end)
	f:HookScript("OnShow", function() SW.Refresh() end)
	f:HookScript("OnSizeChanged", function() if f:IsShown() then SW.Refresh() end end)
end

function SW.ScanList()
	if not ns.Prices.IsAHOpen() then ns.Print(L.MSG_OPEN_AH) return false end
	local ids, seen = {}, {}
	for spell in pairs(ns.db.shopping) do
		local rec = ns.GetRecipe(spell)
		if rec then
			for _, r in ipairs(rec.reagents) do
				if not seen[r.id] then seen[r.id] = true ids[#ids + 1] = r.id end
			end
			if rec.product and not seen[rec.product] then seen[rec.product] = true ids[#ids + 1] = rec.product end
		end
	end
	for id in pairs(S.Items()) do if not seen[id] then seen[id] = true ids[#ids + 1] = id end end
	for id in pairs(S.Crates()) do
		if not seen[id] then seen[id] = true ids[#ids + 1] = id end
		for _, b in ipairs((ns.Crates and ns.Crates[id] or {}).b or {}) do
			if not seen[b[1]] then seen[b[1]] = true ids[#ids + 1] = b[1] end
		end
	end
	if #ids == 0 then return false end
	ns.Prices.QueueItems(ids)
	ns.Prices.Start()
	return true
end

local function layoutTotals()
	local w = (f:GetWidth() or WIDTH) - 28
	local bw = math.floor((w - 16) / 3)
	for i, b in ipairs(f.tot) do
		b:ClearAllPoints()
		b:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 14 + (i - 1) * (bw + 8), 72)
		b:SetWidth(bw)
	end
end

function SW.Refresh()
	if not f or not f:IsShown() then return end
	f:Reskin()
	W.Backdrop(f.box, "inset")
	for i, b in ipairs(f.tot) do
		W.Backdrop(b, "inset")
		if i == 3 then b:SetBackdropBorderColor(0.42, 0.35, 0.2, 1) end
	end
	f.scan:Reskin()
	for _, b in ipairs(f.farm) do
		b.highlight = (b.kind == "ALL" and SW.farm == nil) or (SW.farm == b.kind)
		b:Reskin()
	end
	if not f.confirmUntil then f.clear:SetLabel(L.SHOP_CLEAR) end
	f.clear:Reskin()
	if f.byMat.Refresh then f.byMat:Refresh() end
	layoutTotals()
	local cw = math.max(300, (f.box:GetWidth() or (WIDTH - 28)) - 2)
	f.c:SetWidth(cw)
	f.empty:SetWidth(cw - 40)

	local t = SW.Totals()
	f.totals = t
	local n = #t.projects
	f.count:SetText(n > 0 and string.format(L.SHOPW_COUNT, n) or "")
	local newest
	for _, m in ipairs(t.mats) do
		local _, when = ns.Prices.Own(m.id)
		if type(when) == "number" and (not newest or when > newest) then newest = when end
	end
	if newest and time then
		local hh = math.floor((time() - newest) / 3600)
		f.age:SetText(hh < 1 and L.SEEN_NOW or string.format(L.SEEN_AGO, hh < 48 and (hh .. " h") or (math.floor(hh / 24) .. " d")))
	else
		f.age:SetText("")
	end
	local unk = t.unknown and (" " .. ns.MC() .. "+?|r") or ""
	f.tot[1].val:SetText(ns.Coins(t.invest) .. unk)
	f.tot[2].val:SetText("~" .. ns.Coins(t.sale) .. unk)
	f.tot[3].val:SetText(margin(t.profit) .. unk)
	local loss = t.profit and t.profit < 0
	f.tot[3].lab:SetText(loss and L.SHOPW_T_LOSS or L.SHOPW_T_PROFIT)
	if loss then f.tot[3]:SetBackdropBorderColor(0.8, 0.25, 0.2, 1) else f.tot[3]:SetBackdropBorderColor(0.42, 0.35, 0.2, 1) end

	for _, h in ipairs(pools.heads) do
		h:Hide() h.cols:Hide() h.costLab:Hide() h.costVal:Hide() h.openBtn:Hide() h.craftBtn:Hide()
	end
	for _, r in ipairs(pools.rows) do r:Hide() end
	pools.notes = pools.notes or {}
	for _, nt in ipairs(pools.notes) do nt:Hide() end
	local noteN = 0
	f.matCols:Hide()
	f.empty:SetShown(n == 0)
	f.empty:SetText(L.SHOPW_EMPTY)

	local y, rowN = -6, 0
	local function nextRow()
		rowN = rowN + 1
		local r = pools.rows[rowN]
		if not r then r = matRow(f.c) pools.rows[rowN] = r end
		return r
	end
	local function placeRow(r, indent)
		r:ClearAllPoints()
		r:SetPoint("TOPLEFT", f.c, "TOPLEFT", 8 + indent, y)
		r:SetPoint("TOPRIGHT", f.c, "TOPRIGHT", -8, y)
		r:Show()
		y = y - ROW_H
	end

	local byMat = ns.P.shopping and ns.P.shopping.byMaterial
	if n > 0 and SW.farm then
		-- solo lo que te falta y puedes recoger tú, de menos a más habilidad
		local skill = ({ HERB = 182, ORE = 186, SKIN = 393 })[SW.farm]
		local rank = ns.SkillOf(skill)
		local G = ns.Gather
		local rows = {}
		for _, m in ipairs(SW.FarmList(SW.farm, t.mats)) do rows[#rows + 1] = m end
		f.matCols:ClearAllPoints()
		f.matCols:SetPoint("TOPLEFT", f.c, "TOPLEFT", 8, y)
		f.matCols:SetPoint("TOPRIGHT", f.c, "TOPRIGHT", -8, y)
		f.matCols:Show()
		y = y - 16
		for _, m in ipairs(rows) do
			local r = nextRow()
			fillMat(r, m)
			local c = G.Color(m.req, rank)
			r.name:SetTextColor(c[1], c[2], c[3])
			local z = G.Zones(m.id)[1]
			local zn = z and (ns.AreaName(z.area) or (ns.ZoneNames and ns.ZoneNames[z.area]))
			r.name2:SetText(ns.MC() .. string.format(L.GT_REQ, m.req) .. (zn and (" · " .. zn .. (z.min and (" (" .. z.min .. "–" .. z.max .. ")") or "")) or "") .. "|r")
			placeRow(r, 0)
		end
		if #rows == 0 then
			f.matCols:Hide()
			f.empty:SetText(rank and string.format(L.SHOPW_FARM_NONE, ns.ProfessionName(skill)) or string.format(L.SHOPW_FARM_NOPROF, ns.ProfessionName(skill)))
			f.empty:Show()
		end
	elseif n > 0 and byMat then
		f.matCols:ClearAllPoints()
		f.matCols:SetPoint("TOPLEFT", f.c, "TOPLEFT", 8, y)
		f.matCols:SetPoint("TOPRIGHT", f.c, "TOPRIGHT", -8, y)
		f.matCols:Show()
		y = y - 16
		for _, m in ipairs(t.mats) do
			local r = nextRow()
			fillMat(r, m)
			placeRow(r, 0)
		end
	elseif n > 0 then
		for i, p in ipairs(t.projects) do
			local h = pools.heads[i]
			if not h then h = projectHead(f.c) pools.heads[i] = h end
			h.spell, h.rec, h.item, h.key, h.crate, h.writ, h.wq = p.spell, p.rec, p.item, p.key, p.crate, p.writ, p.wq
			W.Backdrop(h, "inset")
			for _, b in ipairs({ h.plus, h.minus, h.del, h.openBtn, h.craftBtn }) do b:Reskin() end
			h.qty:Reskin()
			h:ClearAllPoints()
			h:SetPoint("TOPLEFT", f.c, "TOPLEFT", 6, y)
			h:SetPoint("TOPRIGHT", f.c, "TOPRIGHT", -6, y)
			h:Show()
			local isOpen = open[p.key] and true or false
			h.arrow:SetRotation(isOpen and (-math.pi / 2) or 0)
			if p.item then
				-- (1.16) objeto suelto: libranza o entregable
				h.icon:SetTexture(p.icon or W.ItemIcon(p.item))
				h.name.text:SetText(pname(p))
				h.name.text:SetTextColor(1, 0.82, 0)
				local pr = ns.Prices.BuyPrice(p.item)
				h.sub:SetText(ns.MC() .. L.WRIT_SHOP_ITEM .. (pr and (" · " .. ns.Coins(pr, false, true, true)) or "") .. "|r")
			else
			h.icon:SetTexture(ns.Book.RecipeIcon(p.rec))
			local rank = ns.SkillOf(p.rec.skill) or 0
			local col, chance = ns.Difficulty(p.rec, rank)
			local r_, g_, b_ = ns.TextChanceColor(col, chance)
			h.name.text:SetText(W.SpellName(p.spell))
			h.name.text:SetTextColor(r_ or 1, g_ or 0.82, b_ or 0)
			local src = p.bd.saleSource == "VENDOR" and L.SRC_VENDOR or p.bd.saleSource == "ENCHANT" and L.SHOPW_ENCH_SRC or L.SRC_AH
			h.sub:SetText(p.bd.saleGross and string.format(L.SHOPW_SALE_EACH, ns.Coins(p.bd.saleGross, false, true, true), src) or (ns.MC() .. L.NO_PRICES .. "|r"))
			end
			if not h.qty:HasFocus() then h.qty:SetText(tostring(p.qty)) end
			h.buyVal:SetText(p.buy > 0 and (ns.Coins(p.buy, false, true) .. (p.unknown and (" " .. ns.MC() .. "+?|r") or "")) or (GREEN .. L.SHOPW_NOTHING .. "|r"))
			h.profit:SetText(p.item and "" or margin(p.profit))
			h.profitLab:SetText(p.item and "" or ((p.profit and p.profit < 0) and L.SHOPW_LOSS or L.SHOPW_PROFIT))
			y = y - HEAD_H
			if isOpen then
				y = y - 4
				h.cols:ClearAllPoints()
				h.cols:SetPoint("TOPLEFT", f.c, "TOPLEFT", 26, y)
				h.cols:SetPoint("TOPRIGHT", f.c, "TOPRIGHT", -8, y)
				h.cols:Show()
				y = y - 16
				for mi, m in ipairs(p.mats) do
					local r = nextRow()
					fillMat(r, m)
					placeRow(r, m.sub and 32 or 18)
					if p.noteAfter == mi then
						-- (1.17.11) cajón: de los lotes de debajo se compra solo uno
						noteN = noteN + 1
						local nt = pools.notes[noteN] or W.Text(f.c, 11, 1, 0.82, 0)
						pools.notes[noteN] = nt
						nt:ClearAllPoints()
						nt:SetPoint("TOPLEFT", f.c, "TOPLEFT", 40, y - 2)
						nt:SetText(L.CRATE_NOTE)
						nt:Show()
						y = y - ROW_H
					end
				end
				y = y - 4
				h.costLab:ClearAllPoints()
				h.costLab:SetPoint("TOPLEFT", f.c, "TOPLEFT", 28, y)
				h.costVal:ClearAllPoints()
				h.costVal:SetPoint("TOPRIGHT", f.c, "TOPRIGHT", -12, y)
				h.costVal:SetText(p.cost and ns.Coins(p.cost, false, true) or (ns.MC() .. "?|r"))
				h.costLab:Show() h.costVal:Show()
				y = y - 18
				h.openBtn:ClearAllPoints()
				h.openBtn:SetPoint("TOPLEFT", f.c, "TOPLEFT", 28, y)
				h.craftBtn:ClearAllPoints()
				h.craftBtn:SetPoint("LEFT", h.openBtn, "RIGHT", 6, 0)
				h.craftBtn:SetLabel(L.CRAFT .. " ×" .. p.qty)
				h.craftBtn:SetShown(not p.item and ns.IsKnown(p.spell))
				h.openBtn:SetShown(not p.item)
				y = y - 26
			end
			y = y - 6
		end
	end
	f.c:SetHeight(math.max(10, -y + 6))
	local max = math.max(0, f.c:GetHeight() - (f.sf:GetHeight() or 0))
	if (f.sf:GetVerticalScroll() or 0) > max then f.sf:SetVerticalScroll(max) end
end

-- Materiales de la lista (que aún te faltan) que puedes recoger con esa profesión
function SW.FarmList(kind, mats)
	local skill = ({ HERB = 182, ORE = 186, SKIN = 393 })[kind]
	local rank = ns.SkillOf(skill)
	local out = {}
	if not rank then return out end
	for _, m in ipairs(mats or SW.Totals().mats) do
		local e = ns.Gather.Entry(skill, m.id)
		if e and rank >= e.req and m.buy > 0 then
			m.req = e.req
			out[#out + 1] = m
		end
	end
	table.sort(out, function(a, b) if a.req ~= b.req then return a.req < b.req end return a.id < b.id end)
	return out
end

function SW.Show()
	if ns.MiniShop and ns.MiniShop.IsShown() then ns.MiniShop.Hide() end
	if not f then create() end
	f:Show()
	f:Raise()
	SW.Refresh()
end

function SW.Hide() if f then f:Hide() end end
function SW.IsShown() return f and f:IsShown() or false end

-- texto de origen de un material en la lista (para pruebas)
function SW.RowText(id)
	for _, r in ipairs(pools.rows) do
		if r:IsShown() and r.itemID == id then return r.name2:GetText() end
	end
end

function SW.Toggle()
	if f and f:IsShown() then f:Hide() else SW.Show() end
end

function SW.Open(spell) if spell then open[spell] = true end SW.Show() end
function SW.IsOpen(spell) return open[spell] and true or false end

for _, e in ipairs({ "SHOPPING", "BAGS", "SCAN_DONE", "SETTINGS", "DATA" }) do
	ns.On(e, function() SW.Refresh() end)
end
-- (1.21.2) durante un escaneo llegan precios sin parar: se redibuja como mucho cada medio segundo
for _, e in ipairs({ "PRICES", "ITEMINFO", "SCAN_STEP" }) do
	ns.On(e, function() if SW.IsShown() then ns.Later("sw", 0.5, SW.Refresh) end end)
end
