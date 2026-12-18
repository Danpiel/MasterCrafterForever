-- MasterCrafter Forever · (1.22.14) Lista de recetas: todas las recetas de todas las profesiones (sepas o no
-- la profesión), con buscador y filtro por profesión. Cada receta: añadir sus materiales a la lista de la
-- compra con la cantidad que quieras, o escanear en la subasta sus materiales y su producto.
local ADDON, ns = ...
local L, W = ns.L, ns.W
local R = {}
ns.RecipeList = R

local ROW_H, ROWS, MAXROWS, MATS = 24, 15, 60, 6
local MUTED = { 0.6, 0.58, 0.52 }
local ui
local state = { skill = "ALL", search = "", offset = 0 }

-- todas las recetas (una vez), ordenadas por profesión y habilidad
local all
function R.All()
	if all then return all end
	all = {}
	for skill, spells in pairs(ns.Recipes or {}) do
		for spell in pairs(spells) do
			local rec = ns.GetRecipe(spell)
			if rec and rec.reagents and #rec.reagents > 0 then
				all[#all + 1] = { rec = rec, skill = rec.skill or skill }
			end
		end
	end
	local order = {}
	for i, s in ipairs(ns.ALL_PROFESSIONS or {}) do order[s] = i end
	table.sort(all, function(a, b)
		if a.skill ~= b.skill then return (order[a.skill] or 99) < (order[b.skill] or 99) end
		local ra, rb = a.rec.req or 0, b.rec.req or 0
		if ra ~= rb then return ra < rb end
		return a.rec.spell < b.rec.spell
	end)
	return all
end

local function lower(s) return (s and string.lower(s)) or "" end

-- recetas que se ven con el filtro y el buscador
function R.Filtered()
	local out, q = {}, lower(state.search)
	for _, e in ipairs(R.All()) do
		if state.skill == "ALL" or e.skill == state.skill then
			local ok = q == ""
			if not ok then
				local name = lower(W.SpellName(e.rec.spell))
				ok = name:find(q, 1, true) ~= nil
				if not ok and e.rec.product then ok = lower(W.ItemName(e.rec.product)):find(q, 1, true) ~= nil end
				if not ok then
					for _, r in ipairs(e.rec.reagents) do
						if lower(W.ItemName(r.id)):find(q, 1, true) then ok = true break end
					end
				end
			end
			if ok then out[#out + 1] = e end
		end
	end
	return out
end

-- escanear en la subasta los materiales y el producto de una receta
function R.Scan(rec)
	if not ns.Prices.IsAHOpen() then ns.Print(L.MSG_OPEN_AH) return false end
	ns.Prices.ScanRecipe(rec)
	return true
end

-- escanear los materiales de toda la lista de la compra
function R.ScanShopping()
	if not ns.Prices.IsAHOpen() then ns.Print(L.MSG_OPEN_AH) return false end
	local ids = {}
	for _, n in ipairs(ns.Shopping.Needs() or {}) do if n.id then ids[#ids + 1] = n.id end end
	if #ids == 0 then ns.Print(L.SHOPW_EMPTY) return false end
	ns.Prices.QueueItems(ids)
	ns.Prices.Start()
	return true
end

local function row(parent, i)
	local r = CreateFrame("Button", nil, parent)
	r:SetHeight(ROW_H)
	r:SetPoint("TOPLEFT", 6, -30 - (i - 1) * ROW_H)
	r:SetPoint("RIGHT", parent, "RIGHT", -16, 0)
	r.hl = r:CreateTexture(nil, "BACKGROUND")
	r.hl:SetAllPoints()
	r.hl:SetTexture(W.WHITE)
	r.hl:SetVertexColor(1, 1, 1, 0.05)
	r.hl:Hide()
	r.icon = r:CreateTexture(nil, "ARTWORK")
	r.icon:SetSize(20, 20)
	r.icon:SetPoint("LEFT", 2, 0)
	r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	r.scan = W.IconButton(r, "Interface\\ICONS\\INV_Misc_Spyglass_02", 14, function(self) if self:GetParent().rec then R.Scan(self:GetParent().rec) end end, L.RL_SCAN_TIP)
	r.scan:SetPoint("RIGHT", 0, 0)
	r.add = W.Button(r, L.RL_ADD, 76, 20, function(self) if self:GetParent().rec then ns.Shopping.AskQuantity(self:GetParent().rec) end end)
	r.add.tip = L.RL_ADD_TIP
	r.add:SetPoint("RIGHT", r.scan, "LEFT", -4, 0)
	r.inList = W.Text(r, 11, 0.25, 0.86, 0.35)
	r.inList:SetPoint("RIGHT", r.add, "LEFT", -8, 0)
	r.inList:SetWidth(44)
	r.inList:SetJustifyH("RIGHT")
	r.cost = W.Text(r, 11, 1, 1, 1)
	r.cost:SetPoint("RIGHT", r.inList, "LEFT", -6, 0)
	r.cost:SetWidth(96)
	r.cost:SetJustifyH("RIGHT")
	r.req = W.Text(r, 11, MUTED[1], MUTED[2], MUTED[3])
	r.req:SetPoint("RIGHT", r.cost, "LEFT", -6, 0)
	r.req:SetWidth(30)
	r.req:SetJustifyH("RIGHT")
	r.prof = r:CreateTexture(nil, "ARTWORK")
	r.prof:SetSize(16, 16)
	r.prof:SetPoint("RIGHT", r.req, "LEFT", -4, 0)
	r.prof:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	-- materiales: icono + cantidad, en línea
	r.mats = CreateFrame("Frame", nil, r)
	r.mats:SetSize(MATS * 42, ROW_H)
	r.mats:SetPoint("RIGHT", r.prof, "LEFT", -14, 0)
	r.mat = {}
	for k = 1, MATS do
		local m = {}
		m.icon = r.mats:CreateTexture(nil, "ARTWORK")
		m.icon:SetSize(16, 16)
		m.icon:SetPoint("LEFT", (k - 1) * 42, 0)
		m.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
		m.n = W.Text(r.mats, 10, 0.85, 0.83, 0.76)
		m.n:SetPoint("LEFT", m.icon, "RIGHT", 2, 0)
		r.mat[k] = m
	end
	r.name = W.Text(r, 12)
	r.name:SetPoint("LEFT", r.icon, "RIGHT", 8, 0)
	r.name:SetPoint("RIGHT", r.mats, "LEFT", -8, 0)
	r.name:SetJustifyH("LEFT")
	r.name:SetWordWrap(false)
	r:SetScript("OnEnter", function(self)
		self.hl:Show()
		if not self.rec then return end
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		if self.rec.product and GameTooltip.SetItemByID then GameTooltip:SetItemByID(self.rec.product)
		elseif GameTooltip.SetSpellByID then GameTooltip:SetSpellByID(self.rec.spell) end
		GameTooltip:AddLine(" ")
		GameTooltip:AddLine(L.RL_REAGENTS, 1, 0.82, 0)
		for _, rg in ipairs(self.rec.reagents) do
			local p = ns.Prices.BuyPrice and ns.Prices.BuyPrice(rg.id) or ns.Prices.AH(rg.id)
			GameTooltip:AddDoubleLine("|T" .. W.ItemIcon(rg.id) .. ":12:12|t " .. (W.ItemName(rg.id) or ("#" .. rg.id)) .. " ×" .. (rg.count or 1),
				p and ns.Coins(p * (rg.count or 1), false, true, true) or "?", 1, 1, 1, 1, 1, 1)
		end
		GameTooltip:Show()
	end)
	r:SetScript("OnLeave", function(self) self.hl:Hide() GameTooltip:Hide() end)
	-- clic: llevar a la receta en el libro (Mayús + clic: enlace al chat)
	r:SetScript("OnClick", function(self)
		if not self.rec then return end
		if IsShiftKeyDown and IsShiftKeyDown() and ns.Book.InsertLink then
			ns.Book.InsertLink(ns.Book.RecipeLink and ns.Book.RecipeLink(self.rec))
			return
		end
		if ns.Book.Select then ns.Book.Select(self.rec.spell) end
	end)
	return r
end

-- filas que caben en el alto visible
function R.Visible()
	local h = ui and ui.list and ui.list.GetHeight and ui.list:GetHeight() or 0
	if type(h) ~= "number" or h <= 0 then return ROWS end
	return math.max(1, math.min(MAXROWS, math.floor((h - 36) / ROW_H)))
end

local function build(parent)
	ui = CreateFrame("Frame", nil, parent, "BackdropTemplate")
	ui:SetPoint("TOPLEFT", 18, -52)
	ui:SetPoint("BOTTOMRIGHT", -18, 36)
	ui.title = W.Text(ui, 15, 1, 0.82, 0)
	ui.title:SetPoint("TOPLEFT", 4, -2)
	ui.title:SetText(L.PAGE_RECIPES)
	ui.prof = W.Dropdown(ui, 170, function()
		local o = { { value = "ALL", label = L.RL_ALL } }
		for _, s in ipairs(ns.ALL_PROFESSIONS) do
			if ns.Recipes[s] and next(ns.Recipes[s]) then o[#o + 1] = { value = s, label = ns.ProfessionName(s) } end
		end
		return o
	end, function() return state.skill end, function(v) state.skill = v state.offset = 0 R.Refresh() end)
	ui.prof:SetPoint("LEFT", ui.title, "RIGHT", 16, 0)
	ui.search = W.Edit(ui, 180, 20)
	ui.search:SetPoint("LEFT", ui.prof, "RIGHT", 10, 0)
	ui.search:SetScript("OnTextChanged", function(self)
		state.search = self:GetText() or ""
		state.offset = 0
		R.Refresh()
	end)
	ui.search:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
	ui.searchHint = W.Text(ui.search, 11, MUTED[1], MUTED[2], MUTED[3])
	ui.searchHint:SetPoint("LEFT", 8, 0)
	ui.searchHint:SetText(L.RL_SEARCH)
	ui.scanShop = W.Button(ui, L.RL_SCAN_SHOP, 200, 22, function() R.ScanShopping() end)
	ui.scanShop.tip = L.RL_SCAN_SHOP_TIP
	ui.scanShop:SetPoint("TOPRIGHT", 0, 0)
	ui.list = CreateFrame("Frame", nil, ui, "BackdropTemplate")
	ui.list:SetPoint("TOPLEFT", 0, -30)
	ui.list:SetPoint("BOTTOMRIGHT", 0, 0)
	-- cabecera de columnas
	ui.hName = W.Text(ui.list, 11, MUTED[1], MUTED[2], MUTED[3])
	ui.hName:SetPoint("TOPLEFT", 36, -9)
	ui.hName:SetText(L.RL_COL_RECIPE)
	ui.rows = {}
	for i = 1, ROWS do ui.rows[i] = row(ui.list, i) end
	ui.hMats = W.Text(ui.list, 11, MUTED[1], MUTED[2], MUTED[3])
	ui.hMats:SetPoint("LEFT", ui.rows[1].mats, "LEFT", 0, 0)
	ui.hMats:SetPoint("TOP", ui.list, "TOP", 0, -9)
	ui.hMats:SetText(L.RL_REAGENTS)
	-- tantas filas como quepan en el alto de la ventana
	ui.list:SetScript("OnSizeChanged", function() if R.IsShown() then R.Refresh() end end)
	ui.hCost = W.Text(ui.list, 11, MUTED[1], MUTED[2], MUTED[3])
	ui.hCost:SetPoint("RIGHT", ui.rows[1].cost, "RIGHT", 0, 0)
	ui.hCost:SetPoint("TOP", ui.list, "TOP", 0, -9)
	ui.hCost:SetText(L.RL_COL_COST)
	ui.hReq = W.Text(ui.list, 11, MUTED[1], MUTED[2], MUTED[3])
	ui.hReq:SetPoint("RIGHT", ui.rows[1].req, "RIGHT", 0, 0)
	ui.hReq:SetPoint("TOP", ui.list, "TOP", 0, -9)
	ui.hReq:SetText(L.RL_COL_SKILL)
	ui.count = W.Text(ui, 11, MUTED[1], MUTED[2], MUTED[3])
	ui.count:SetPoint("TOPLEFT", ui, "BOTTOMLEFT", 4, -8)
	ui.list:EnableMouseWheel(true)
	ui.list:SetScript("OnMouseWheel", function(_, d)
		local max = math.max(0, #(ui.data or {}) - R.Visible())
		state.offset = math.max(0, math.min(max, state.offset - d * 3))
		R.RefreshRows()
	end)
	if W.ScrollBar then
		ui.bar = W.ScrollBar(ui.list, function() return state.offset, math.max(0, #(ui.data or {}) - R.Visible()), R.Visible() end,
			function(v) state.offset = math.floor(v + 0.5) R.RefreshRows() end)
		ui.bar:SetPoint("TOPRIGHT", -4, -30)
		ui.bar:SetPoint("BOTTOMRIGHT", -4, 6)
	end
end

function R.RefreshRows()
	if not ui then return end
	local data, vis = ui.data or {}, R.Visible()
	for i = #ui.rows + 1, vis do ui.rows[i] = row(ui.list, i) end
	for i = 1, #ui.rows do
		local r, e = ui.rows[i], i <= vis and data[state.offset + i] or nil
		r.rec = e and e.rec or nil
		if e then
			local rec = e.rec
			r.icon:SetTexture(ns.Book.RecipeIcon and ns.Book.RecipeIcon(rec) or 134400)
			local q = rec.product and ns.Items and ns.Items[rec.product] and ns.Items[rec.product][4]
			local col = q and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
			r.name:SetText(W.SpellName(rec.spell) or ("#" .. rec.spell))
			if col then r.name:SetTextColor(col.r, col.g, col.b) else r.name:SetTextColor(0.91, 0.89, 0.82) end
			r.prof:SetTexture(ns.PROF_ICON[e.skill] or 134400)
			r.req:SetText(rec.req and tostring(rec.req) or "")
			local b = ns.Prices.Breakdown(rec)
			r.cost:SetText(b and b.costBest and ns.Coins(b.costBest, false, true, true) or "|cff8a8a8a?|r")
			local n = ns.Shopping.Quantity(rec.spell)
			r.inList:SetText(n and ("×" .. n) or "")
			r.add:Reskin() r.scan:Reskin()
			for k = 1, MATS do
				local m, rg = r.mat[k], rec.reagents[k]
				if rg then
					m.icon:SetTexture(W.ItemIcon(rg.id))
					m.n:SetText(k == MATS and #rec.reagents > MATS and "…" or tostring(rg.count or 1))
					m.icon:Show() m.n:Show()
				else
					m.icon:Hide() m.n:Hide()
				end
			end
			r:Show()
		else
			r:Hide()
		end
	end
	if ui.bar and ui.bar.Update then ui.bar:Update() end
end

function R.Refresh()
	if not ui or not ui:IsShown() then return end
	W.Backdrop(ui.list, "inset")
	ui.prof:Refresh()
	ui.prof:Reskin()
	ui.search:Reskin()
	ui.scanShop:Reskin()
	ui.searchHint:SetShown((ui.search:GetText() or "") == "" and not ui.search:HasFocus())
	ui.data = R.Filtered()
	local max = math.max(0, #ui.data - R.Visible())
	if state.offset > max then state.offset = max end
	ui.count:SetText(string.format(L.RL_COUNT, #ui.data))
	R.RefreshRows()
end

function R.Show(parent)
	if not ui then build(parent) end
	ui:Show()
	R.Refresh()
end
function R.Hide() if ui then ui:Hide() end end
function R.IsShown() return ui and ui:IsShown() or false end
R._ui = function() return ui end
R._state = state

for _, e in ipairs({ "PRICES", "SCAN_DONE", "SHOPPING", "ITEMINFO", "SETTINGS", "DATA" }) do
	ns.On(e, function() if R.IsShown() then ns.Later("reclist", 0.3, function() if R.IsShown() then R.RefreshRows() end end) end end)
end
