-- MasterCrafter Forever · lista de compra: materiales de las recetas que quieres crear,
-- buscables en la subasta (el jugador decide si compra) y comprables por cantidad en los vendedores.
local ADDON, ns = ...
local L, W = ns.L, ns.W
local S = {}
ns.Shopping = S

local ROW_H = 20

-------------------------------------------------------------------------------
-- Datos: db.shopping = { [hechizo] = cantidad a crear }
-------------------------------------------------------------------------------
local function list() return ns.db.shopping end

function S.Quantity(spell) return list()[spell] end

-------------------------------------------------------------------------------
-- (1.17.18) Aviso al añadir algo a la lista: una tarjetita arriba en el centro que se desvanece sola
-------------------------------------------------------------------------------
local toast
local function buildToast()
	toast = CreateFrame("Frame", "MasterCrafterForeverShopToast", UIParent, "BackdropTemplate")
	toast:SetSize(300, 52)
	toast:SetPoint("TOP", UIParent, "TOP", 0, -170)
	toast:SetFrameStrata("DIALOG")
	toast:EnableMouse(false)
	toast.icon = toast:CreateTexture(nil, "ARTWORK")
	toast.icon:SetSize(32, 32)
	toast.icon:SetPoint("LEFT", 10, 0)
	toast.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	toast.bag = toast:CreateTexture(nil, "OVERLAY")
	toast.bag:SetSize(16, 16)
	toast.bag:SetPoint("BOTTOMRIGHT", toast.icon, "BOTTOMRIGHT", 5, -5)
	toast.bag:SetTexture("Interface\\ICONS\\INV_Misc_Bag_10")
	toast.bag:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	toast.title = W.Text(toast, 11, 1, 0.82, 0)
	toast.title:SetPoint("TOPLEFT", toast.icon, "TOPRIGHT", 10, -1)
	toast.text = W.Text(toast, 13)
	toast.text:SetPoint("TOPLEFT", toast.title, "BOTTOMLEFT", 0, -3)
	-- (1.17.20) cuánto has añadido y cuánto hay ya en la lista
	toast.qty = W.Text(toast, 12, 0.25, 0.86, 0.35)
	toast.qty:SetPoint("TOPLEFT", toast.text, "BOTTOMLEFT", 0, -3)
	toast:Hide()
	toast:SetScript("OnUpdate", function(self, el)
		self.t = (self.t or 0) + (el or 0)
		if self.t > 2.5 then
			local a = 1 - (self.t - 2.5) / 0.6
			if a <= 0 then self:Hide() return end
			self:SetAlpha(a)
		end
	end)
end
function S.Toast(icon, text, qty)
	if ns.P and ns.P.general and ns.P.general.shopToast == false then return end
	if not toast then buildToast() end
	W.Backdrop(toast)
	toast:SetScale(W.Scale())
	toast.icon:SetTexture(icon or 134400)
	toast.title:SetText(L.SHOP_TOAST)
	toast.text:SetText(text or "")
	toast.qty:SetText(qty or "")
	toast:SetHeight(qty and 64 or 52)
	toast:SetWidth(math.max(240, math.max(toast.text:GetStringWidth() or 200, toast.qty:GetStringWidth() or 0) + 70))
	toast.t = 0
	toast:SetAlpha(1)
	toast:Show()
	-- (1.17.19) sonido de la mochila por el canal general (se oye aunque los efectos estén bajos)
	local snd = (SOUNDKIT and SOUNDKIT.IG_BACKPACK_OPEN) or 862
	if PlaySound then pcall(PlaySound, snd, "Master") end
end
S.ToastFrame = function() return toast end

-- silent: cambios hechos desde la propia lista (sus + / −), sin aviso
function S.Set(spell, qty, silent)
	qty = math.floor(tonumber(qty) or 0)
	local old = list()[spell] or 0
	if qty <= 0 then list()[spell] = nil else list()[spell] = qty end
	if not silent and qty > old then
		local rec = ns.GetRecipe(spell)
		S.Toast(rec and ns.Book.RecipeIcon(rec), W.SpellName(spell), string.format(L.SHOP_TOAST_QTY, qty - old, qty))
	end
	ns.Fire("SHOPPING")
end

function S.Clear()
	wipe(list())
	wipe(ns.db.shopItems or {})
	wipe(ns.db.shopCrates or {})
	wipe(ns.db.shopWrits or {})
	ns.Fire("SHOPPING")
end

-- (1.16) Objetos sueltos (libranzas y entregables): db.shopItems = { [objeto] = cantidad a comprar }
local function items() ns.db.shopItems = ns.db.shopItems or {} return ns.db.shopItems end
S.Items = items
function S.ItemQuantity(id) return items()[id] end
function S.SetItem(id, qty, silent)
	qty = math.floor(tonumber(qty) or 0)
	local old = items()[id] or 0
	if qty <= 0 then items()[id] = nil else items()[id] = qty end
	if not silent and qty > old then
		S.Toast(W.ItemIcon(id), W.ItemNameOr(id), string.format(L.SHOP_TOAST_QTY, qty - old, qty))
	end
	ns.Fire("SHOPPING")
end
function S.AddItem(id, n) if id then S.SetItem(id, (items()[id] or 0) + (n or 1)) end end

-- (1.17.11) Cajones saqueados: db.shopCrates = { [cajón] = { n = cuántos, b = objeto del lote elegido } }.
-- En la lista sale el cajón con todos sus lotes debajo (se compra uno); para los totales cuenta el elegido
-- (o el más barato).
local function crates() ns.db.shopCrates = ns.db.shopCrates or {} return ns.db.shopCrates end
S.Crates = crates
function S.AddCrate(id, bundleItem)
	if not id then return end
	local e = crates()[id] or { n = 0 }
	e.n = e.n + 1
	if bundleItem then e.b = bundleItem end
	crates()[id] = e
	S.Toast(W.ItemIcon(id), W.ItemNameOr(id), string.format(L.SHOP_TOAST_QTY, 1, e.n) .. " · " .. L.SHOP_TOAST_BUNDLES)
	ns.Fire("SHOPPING")
end
function S.SetCrate(id, n)
	n = math.floor(tonumber(n) or 0)
	if n <= 0 then crates()[id] = nil else (crates()[id] or {}).n = n crates()[id] = crates()[id] or { n = n } end
	ns.Fire("SHOPPING")
end
function S.CrateQuantity(id) return crates()[id] and crates()[id].n end
-- lote que cuenta: el elegido si sigue en el cajón; si no, el más barato
function S.CrateBundle(id, e)
	local c = ns.Crates and ns.Crates[id]
	if not c then return nil end
	if e and e.b then for _, b in ipairs(c.b) do if b[1] == e.b then return b end end end
	if ns.WritView and ns.WritView.CheapestBundle then return (ns.WritView.CheapestBundle(c)) end
	return c.b[1]
end
-- los cajones que estaban en la lista como objetos sueltos (1.17.x) pasan a ser cajones, y sus
-- materiales sueltos (lote × cajones) se quitan
function S.MigrateCrates()
	if not ns.Crates then return end
	local it = items()
	for id, q in pairs(it) do
		local c = ns.Crates[id]
		if c then
			local e = crates()[id] or { n = 0 }
			e.n = e.n + q
			for _, b in ipairs(c.b) do
				if it[b[1]] and it[b[1]] % b[2] == 0 and it[b[1]] / b[2] <= q then
					e.b = e.b or b[1]
					it[b[1]] = it[b[1]] - b[2] * math.min(q, it[b[1]] / b[2])
					if it[b[1]] <= 0 then it[b[1]] = nil end
				end
			end
			crates()[id] = e
			it[id] = nil
		end
	end
end
-- (1.18.3) Libranzas: db.shopWrits = { [misión] = { n = cuántas } }. En la lista sale la libranza y, debajo,
-- el objeto que pide (si lo fabricas con una receta de la lista, ese objeto no se cuenta para comprar).
local function writs() ns.db.shopWrits = ns.db.shopWrits or {} return ns.db.shopWrits end
S.Writs = writs
function S.AddWrit(q)
	local w = q and ns.Writs and ns.Writs[q]
	if not w then return end
	local e = writs()[q] or { n = 0 }
	e.n = e.n + 1
	writs()[q] = e
	local d = w.d and w.d[1]
	local wn = W.ItemName(w.w)
	wn = L.WRIT_W .. ": " .. (wn and (wn:match("^[^:]+:%s*(.+)$") or wn) or "…")
	S.Toast("Interface\\ICONS\\INV_Misc_Note_02", wn, string.format(L.SHOP_TOAST_QTY, 1, e.n) ..
		(d and (" · " .. (W.ItemNameOr(d[1])) .. " ×" .. d[2]) or ""))
	ns.Fire("SHOPPING")
end
function S.SetWrit(q, n)
	n = math.floor(tonumber(n) or 0)
	if n <= 0 then writs()[q] = nil else writs()[q] = writs()[q] or {} writs()[q].n = n end
	ns.Fire("SHOPPING")
end
function S.WritQuantity(q) return writs()[q] and writs()[q].n end
-- ¿lo fabricas con una receta que ya está en la lista?
function S.CraftPlanned(id)
	for spell in pairs(list()) do
		local rec = ns.GetRecipe(spell)
		if rec and rec.product == id then return true end
	end
	return false
end
-- libranzas que estaban sueltas en la lista (1.16–1.18.2): pasan a libranza y se quita su objeto suelto
function S.MigrateWrits()
	if not ns.Writs then return end
	local byItem = {}
	for q, w in pairs(ns.Writs) do byItem[w.w] = q end
	local it = items()
	for id, n in pairs(it) do
		local q = byItem[id]
		if q then
			local e = writs()[q] or { n = 0 }
			e.n = e.n + n
			writs()[q] = e
			it[id] = nil
			for _, d in ipairs(ns.Writs[q].d or {}) do
				if it[d[1]] then
					it[d[1]] = it[d[1]] - d[2] * n
					if it[d[1]] <= 0 then it[d[1]] = nil end
				end
			end
		end
	end
	-- (1.18.5) objetos de libranza que entraron sueltos con Alt + clic: pasan a su libranza (una vez)
	if not ns.db.migWritDeliv then
		ns.db.migWritDeliv = true
		local byDeliv = {}
		for q, w in pairs(ns.Writs) do for _, d in ipairs(w.d or {}) do byDeliv[d[1]] = { q = q, n = d[2] } end end
		for id, n in pairs(it) do
			local b = byDeliv[id]
			if b and n % b.n == 0 then
				local e = writs()[b.q] or { n = 0 }
				e.n = e.n + n / b.n
				writs()[b.q] = e
				it[id] = nil
			end
		end
	end
end
ns.On("LOGIN", function() S.MigrateCrates() S.MigrateWrits() end)

-- Materiales de una receta × cantidad, con los componentes que fabricas tú desglosados
-- en sus materiales (solo lo que te falta de ellos). Devuelve { [id] = necesidad }, { [id] = a fabricar }
function S.RecipeNeeds(rec, qty, need, crafted)
	need, crafted = need or {}, crafted or {}
	for _, r in ipairs(rec.reagents) do need[r.id] = (need[r.id] or 0) + r.count * qty end
	return need, crafted
end

local function expandCrafts(need, crafted, parents)
	for _ = 1, 2 do
		local add = {}
		for id, n in pairs(need) do
			local spell = ns.Prices.UseCraft(id)
			local have = ns.Bank.Owned(id)
			local missing = n - have - (crafted[id] or 0)
			if spell and missing > 0 then
				local sub = ns.GetRecipe(spell)
				local crafts = math.ceil(missing / math.max(1, sub.qty or 1))
				crafted[id] = (crafted[id] or 0) + crafts * math.max(1, sub.qty or 1)
				for _, r in ipairs(sub.reagents) do
					add[r.id] = (add[r.id] or 0) + r.count * crafts
					if parents and not parents[r.id] then parents[r.id] = id end   -- p. ej. paño de lana ← madeja
				end
			end
		end
		if not next(add) then break end
		for id, n in pairs(add) do need[id] = (need[id] or 0) + n end
	end
	return need, crafted
end
S.ExpandCrafts = expandCrafts

-- Materiales agregados: { {id, need, have, missing, crafted}, ... } ordenados (faltantes primero, luego por nombre)
function S.Needs()
	local need, crafted = {}, {}
	for spell, qty in pairs(list()) do
		local rec = ns.GetRecipe(spell)
		if rec then S.RecipeNeeds(rec, qty, need, crafted) end
	end
	for id, qty in pairs(items()) do need[id] = (need[id] or 0) + qty end
	for id, e in pairs(crates()) do
		need[id] = (need[id] or 0) + e.n
		local b = S.CrateBundle(id, e)
		if b then need[b[1]] = (need[b[1]] or 0) + b[2] * e.n end
	end
	for q, e in pairs(writs()) do
		local w = ns.Writs and ns.Writs[q]
		if w then
			need[w.w] = (need[w.w] or 0) + e.n
			for _, d in ipairs(w.d or {}) do
				if not S.CraftPlanned(d[1]) then need[d[1]] = (need[d[1]] or 0) + d[2] * e.n end
			end
		end
	end
	local parents = {}
	expandCrafts(need, crafted, parents)
	local byId = {}
	for id, n in pairs(need) do
		local have = ns.Bank.Owned(id)
		local c = crafted[id] or 0
		byId[id] = { id = id, need = n, have = have, bank = ns.Bank.Enabled() and ns.Bank.Count(id) or 0, mail = ns.Bank.Enabled() and ns.Bank.Mail(id) or 0, crafted = c,
			missing = math.max(0, n - have - c), children = {} }
	end
	-- árbol: lo que sale de fabricar otro material va debajo de él (madeja de lana → paño de lana)
	local roots = {}
	for id, e in pairs(byId) do
		local p = parents[id]
		if p and byId[p] and p ~= id and (byId[p].crafted or 0) > 0 then
			e.parent = p
			table.insert(byId[p].children, e)
		else
			roots[#roots + 1] = e
		end
	end
	local function cmp(a, b)
		if (a.missing > 0) ~= (b.missing > 0) then return a.missing > 0 end
		local na, nb = W.ItemName(a.id) or tostring(a.id), W.ItemName(b.id) or tostring(b.id)
		return na < nb
	end
	table.sort(roots, cmp)
	local out = {}
	local function walk(e, depth)
		e.depth = depth
		out[#out + 1] = e
		table.sort(e.children, cmp)
		for i, ch in ipairs(e.children) do ch.firstChild = (i == 1) walk(ch, depth + 1) end
	end
	for _, e in ipairs(roots) do walk(e, 0) end
	return out
end

function S.IsEmpty() return next(list()) == nil and next(items()) == nil and next(crates()) == nil and next(writs()) == nil end

-------------------------------------------------------------------------------
-- Diálogo: ¿cuántas quieres crear?
-------------------------------------------------------------------------------
local dialog
local function buildDialog()
	dialog = CreateFrame("Frame", "MasterCrafterForeverShopDialog", UIParent, "BackdropTemplate")
	dialog:SetSize(320, 150)
	dialog:SetPoint("CENTER", 0, 120)
	dialog:SetFrameStrata("DIALOG")
	dialog:EnableMouse(true)
	dialog:SetMovable(true)
	dialog:RegisterForDrag("LeftButton")
	dialog:SetScript("OnDragStart", dialog.StartMoving)
	dialog:SetScript("OnDragStop", dialog.StopMovingOrSizing)
	dialog:Hide()
	tinsert(UISpecialFrames, "MasterCrafterForeverShopDialog")
	dialog.title = W.Text(dialog, 13, 1, 0.82, 0)
	dialog.title:SetPoint("TOP", 0, -14)
	dialog.title:SetJustifyH("CENTER")
	dialog.recipe = W.Text(dialog, 12)
	dialog.recipe:SetPoint("TOP", dialog.title, "BOTTOM", 0, -6)
	dialog.recipe:SetJustifyH("CENTER")
	dialog.recipe:SetWidth(290)
	dialog.minus = W.Button(dialog, "−", 26, 22, function() dialog:Step(-1) end)
	dialog.edit = W.Edit(dialog, 70, 22)
	dialog.edit:SetNumeric(true)
	dialog.edit:SetJustifyH("CENTER")
	dialog.plus = W.Button(dialog, "+", 26, 22, function() dialog:Step(1) end)
	dialog.edit:SetPoint("TOP", dialog.recipe, "BOTTOM", 0, -12)
	dialog.minus:SetPoint("RIGHT", dialog.edit, "LEFT", -6, 0)
	dialog.plus:SetPoint("LEFT", dialog.edit, "RIGHT", 6, 0)
	dialog.ok = W.Button(dialog, L.SHOP_QTY_ADD, 120, 24, function() dialog:Accept() end)
	dialog.cancel = W.Button(dialog, L.CANCEL, 120, 24, function() dialog:Hide() end)
	dialog.ok:SetPoint("BOTTOMRIGHT", dialog, "BOTTOM", -4, 14)
	dialog.cancel:SetPoint("BOTTOMLEFT", dialog, "BOTTOM", 4, 14)
	dialog.edit:SetScript("OnEnterPressed", function() dialog:Accept() end)
	function dialog:Step(d)
		local v = math.max(1, (tonumber(self.edit:GetText()) or 1) + d)
		self.edit:SetText(tostring(v))
	end
	function dialog:Accept()
		local v = tonumber(self.edit:GetText()) or 0
		if self.rec and v > 0 then
			S.Set(self.rec.spell, v)
			ns.Print(string.format(L.MSG_SHOP_ADDED, W.SpellName(self.rec.spell), v))
		end
		self:Hide()
	end
end

function S.AskQuantity(rec)
	if not rec then return end
	if not dialog then buildDialog() end
	W.Backdrop(dialog)
	for _, b in ipairs({ dialog.minus, dialog.plus, dialog.ok, dialog.cancel }) do b:Reskin() end
	dialog.edit:Reskin()
	dialog:SetScale(W.Scale())
	dialog.rec = rec
	dialog.title:SetText(L.SHOP_QTY_TITLE)
	dialog.recipe:SetText(W.SpellName(rec.spell))
	dialog.edit:SetText(tostring(S.Quantity(rec.spell) or 1))
	dialog:Show()
	dialog:Raise()
	dialog.edit:SetFocus()
	dialog.edit:HighlightText()
end

-------------------------------------------------------------------------------
-- Lo vende un vendedor: moneda junto al nombre y, en el tooltip, dónde sale mejor
-------------------------------------------------------------------------------
S.COIN = "|TInterface\\MoneyFrame\\UI-GoldIcon:12:12|t"
function S.SoldByVendor(id) return id and ns.Prices.Vendor(id) ~= nil or false end
-- va delante del nombre (los nombres largos se cortan por el final)
function S.CoinMark(id) return S.SoldByVendor(id) and (S.COIN .. " ") or "" end
-- texto, r, g, b (amarillo: mejor en el vendedor; rosa: más barato en la subasta)
function S.VendorAdvice(id)
	local vend = id and ns.Prices.Vendor(id)
	if not vend then return nil end
	local ah = ns.Prices.AH(id)
	if ah and ah < vend then return S.COIN .. " " .. L.SHOP_AH_CHEAPER, 1, 0.5, 0.8 end
	return S.COIN .. " " .. L.SHOP_VENDOR_BETTER, 1, 0.82, 0
end
function S.AddVendorTip(id)
	local t, r, g, b = S.VendorAdvice(id)
	if t then GameTooltip:AddLine(t, r, g, b, true) end
end

-------------------------------------------------------------------------------
-- Filas reutilizables
-------------------------------------------------------------------------------
local function makeRow(parent, withBuy)
	local r = CreateFrame("Button", nil, parent)
	r:SetHeight(ROW_H)
	r.hl = r:CreateTexture(nil, "BACKGROUND")
	r.hl:SetAllPoints()
	r.hl:SetTexture(W.WHITE)
	r.hl:SetVertexColor(1, 0.82, 0, 0.10)
	r.hl:Hide()
	r.icon = r:CreateTexture(nil, "ARTWORK")
	r.icon:SetSize(16, 16)
	r.icon:SetPoint("LEFT", 2, 0)
	r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	r.count = W.Text(r, 11)
	r.count:SetJustifyH("RIGHT")
	-- icono del banco (lo tienes allí) a la derecha de la cantidad
	r.bankIcon = r:CreateTexture(nil, "ARTWORK")
	r.bankIcon:SetSize(14, 14)
	if not r.bankIcon:SetTexture("Interface\\Minimap\\Tracking\\Banker") then r.bankIcon:SetTexture("Interface\\Icons\\INV_Misc_Bag_10") end
	r.bankIcon:Hide()
	-- línea en ángulo (90º) del icono del material del que sale hasta este
	r.lineV = r:CreateTexture(nil, "BORDER")
	r.lineV:SetTexture(W.WHITE)
	r.lineV:SetVertexColor(0.85, 0.7, 0.35, 0.8)
	r.lineV:SetWidth(1)
	r.lineH = r:CreateTexture(nil, "BORDER")
	r.lineH:SetTexture(W.WHITE)
	r.lineH:SetVertexColor(0.85, 0.7, 0.35, 0.8)
	r.lineH:SetHeight(1)
	r.lineV:Hide() r.lineH:Hide()
	if withBuy then
		r.buy = W.Button(r, L.SHOP_BUY, 64, 18)
		r.buy:SetPoint("RIGHT", -2, 0)
		r.qty = W.Edit(r, 40, 18)
		r.qty:SetNumeric(true)
		r.qty:SetJustifyH("CENTER")
		r.qty:SetPoint("RIGHT", r.buy, "LEFT", -4, 0)
		r.price = W.Text(r, 11)
		r.price:SetJustifyH("RIGHT")
		r.price:SetPoint("RIGHT", r.qty, "LEFT", -6, 0)
		r.price:SetWidth(70)
		r.bankIcon:SetPoint("RIGHT", r.price, "LEFT", -4, 0)
	else
		r.bankIcon:SetPoint("RIGHT", -4, 0)
	end
	r.count:SetPoint("RIGHT", r.bankIcon, "LEFT", -3, 0)
	r.count:SetWidth(54)
	r.name = W.Text(r, 12)
	r.name:SetPoint("LEFT", r.icon, "RIGHT", 6, 0)
	r.name:SetPoint("RIGHT", r.count, "LEFT", -6, 0)
	r:SetScript("OnEnter", function(self)
		self.hl:Show()
		if self.itemID then
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			pcall(GameTooltip.SetItemByID, GameTooltip, self.itemID)
			S.AddVendorTip(self.itemID)
			if self.hint then GameTooltip:AddLine(self.hint, 0.6, 0.6, 0.6) end
			GameTooltip:Show()
		end
	end)
	r:SetScript("OnLeave", function(self) self.hl:Hide() GameTooltip:Hide() end)
	return r
end

local INDENT = 18
local function fillRow(r, e)
	r.itemID, r.missing = e.id, e.missing
	r.icon:SetTexture(W.ItemIcon(e.id))
	local d = e.depth or 0
	r.icon:ClearAllPoints()
	r.icon:SetPoint("LEFT", 2 + d * INDENT, 0)
	r.bankIcon:SetShown((e.bank or 0) + (e.mail or 0) > 0)
	-- línea: baja del icono del material padre (o del hermano anterior) y gira a la derecha hasta este icono
	if d > 0 then
		local x = 2 + (d - 1) * INDENT + 8
		local top = e.firstChild and 2 or ROW_H / 2
		r.lineV:ClearAllPoints()
		r.lineV:SetPoint("TOPLEFT", r, "TOPLEFT", x, top)
		r.lineV:SetPoint("BOTTOMLEFT", r, "LEFT", x, 0)
		r.lineH:ClearAllPoints()
		r.lineH:SetPoint("LEFT", r, "LEFT", x, 0)
		r.lineH:SetPoint("RIGHT", r.icon, "LEFT", -1, 0)
		r.lineV:Show() r.lineH:Show()
	else
		r.lineV:Hide() r.lineH:Hide()
	end
	r.name:SetText(S.CoinMark(e.id) .. (W.ItemNameOr(e.id)))
	if e.missing > 0 then
		r.count:SetText("|cffff5a4a" .. e.have .. "/" .. e.need .. "|r")
		r.name:SetTextColor(0.91, 0.89, 0.82)
	else
		r.count:SetText("|cff40bf40" .. e.have .. "/" .. e.need .. "|r")
		r.name:SetTextColor(0.5, 0.5, 0.5)
	end
end

-------------------------------------------------------------------------------
-- Subasta: lista; clic en un ingrediente lo busca (la compra la hace el jugador)
-------------------------------------------------------------------------------
function S.SearchAH(itemID)
	local name = W.ItemName(itemID)
	local ahf = _G.AuctionHouseFrame
	if ahf and ahf:IsShown() and C_AuctionHouse and C_AuctionHouse.MakeItemKey then
		-- (1.22.10) siempre como si lo buscaras tú: pestaña Comprar, su nombre en el buscador y buscar;
		-- al llegar los resultados se abre ese objeto y su precio se actualiza (Prices: pendingPick)
		local bar = ahf.SearchBar
		if type(bar) == "table" and type(bar.SearchBox) == "table" and name then
			if ahf.SetDisplayMode and AuctionHouseFrameDisplayMode and AuctionHouseFrameDisplayMode.Buy then
				pcall(ahf.SetDisplayMode, ahf, AuctionHouseFrameDisplayMode.Buy)
			end
			bar.SearchBox:SetText(name)
			ns.Prices.pendingPick = { id = itemID, t = GetTime() }
			if bar.StartSearch then pcall(bar.StartSearch, bar) end
			return true
		end
		local key = C_AuctionHouse.MakeItemKey(itemID)
		if ahf.SelectBrowseResult and pcall(ahf.SelectBrowseResult, ahf, { itemKey = key }) then return true end
	end
	local af = _G.AuctionFrame
	if af and af:IsShown() and _G.BrowseName and name then
		_G.BrowseName:SetText(name)
		if AuctionFrameBrowse_Search then pcall(AuctionFrameBrowse_Search) end
		return true
	end
	return false
end

local ah
local function buildAH()
	ah = CreateFrame("Frame", "MasterCrafterForeverShopAH", UIParent, "BackdropTemplate")
	ah:SetSize(310, 80)
	ah:SetFrameStrata("MEDIUM")
	ah.title = W.Text(ah, 12, 1, 0.82, 0)
	ah.title:SetPoint("TOPLEFT", 12, -10)
	ah.title:SetText(L.SHOP_LIST)
	ah.clear = W.Button(ah, L.SHOP_CLEAR, 90, 18, function() S.Clear() end)
	ah.clear:SetPoint("TOPRIGHT", -10, -8)
	ah.openWin = W.Button(ah, L.SHOPW_OPEN, 70, 18, function() ns.ShoppingWindow.Show() end)
	ah.openWin:SetPoint("RIGHT", ah.clear, "LEFT", -4, 0)
	ah.openWin.tip = L.SHOPW_OPEN_TIP
	ah.rows = {}
	ah:Hide()
end

function S.RefreshAH()
	if not ah then buildAH() end
	-- (1.7.3) sustituido por la lista de la compra pequeña (MiniShop), ventana propia
	ah:Hide()
	if ns.MiniShop then ns.MiniShop.OnTrade() end
	do return end
	local open = ns.Prices.IsAHOpen()
	-- el botón de MasterCrafter junto al buscador de la subasta muestra u oculta los dos paneles
	if not open or S.IsEmpty() or ns.db.ahPanelHidden then ah:Hide() return end
	W.Backdrop(ah)
	ah:SetScale(W.Scale())
	ah.clear:Reskin()
	ah.openWin:Reskin()
	local needs = S.Needs()
	for i, e in ipairs(needs) do
		local r = ah.rows[i]
		if not r then
			r = makeRow(ah, false)
			r:SetScript("OnClick", function(self)
				local id = self.itemID
				if id then ns.Bank.ConfirmBuy(id, self.missing or 0, function() S.SearchAH(id) end) end
			end)
			ah.rows[i] = r
		end
		r:ClearAllPoints()
		r:SetPoint("TOPLEFT", 8, -32 - (i - 1) * ROW_H)
		r:SetPoint("TOPRIGHT", -8, -32 - (i - 1) * ROW_H)
		r.hint = L.SHOP_SEARCH_TIP
		fillRow(r, e)
		r:Show()
		if i >= 16 then break end
	end
	for j = math.min(#needs, 16) + 1, #ah.rows do ah.rows[j]:Hide() end
	ah:SetHeight(42 + math.min(#needs, 16) * ROW_H)
	ah:ClearAllPoints()
	local panel = _G.MasterCrafterForeverAHPanel
	if panel and panel:IsShown() then
		ah:SetPoint("TOPLEFT", panel, "BOTTOMLEFT", 0, -4)
	else
		local f = _G.AuctionHouseFrame or _G.AuctionFrame
		if f and f:IsShown() then ah:SetPoint("TOPLEFT", f, "TOPRIGHT", 4, 0) else ah:SetPoint("CENTER", 300, 0) end
	end
	ah:Show()
end

-------------------------------------------------------------------------------
-- Vendedor: lo de la lista que vende este vendedor, comprable por cantidad
-------------------------------------------------------------------------------
local merchantOpen = false
local vend

local function merchantIndexOf(itemID)
	local n = ns.SafeCall(GetMerchantNumItems) or 0
	for i = 1, n do
		if ns.SafeCall(GetMerchantItemID, i) == itemID then return i end
	end
	return nil
end

local function merchantInfo(i)
	if C_MerchantFrame and C_MerchantFrame.GetItemInfo then
		local info = ns.SafeCall(C_MerchantFrame.GetItemInfo, i)
		if info then return info.price, math.max(1, info.stackCount or 1), info.numAvailable end
	end
	local _, _, price, qty, avail = ns.SafeCall(GetMerchantItemInfo, i)
	return price, math.max(1, qty or 1), avail
end

-- Compra 'qty' unidades del objeto en el vendedor abierto (por lotes si hace falta)
function S.BuyFromMerchant(itemID, qty, confirmed)
	qty = math.floor(tonumber(qty) or 0)
	if qty <= 0 or not merchantOpen then return false end
	-- ¿lo tienes en el banco? pregunta antes de comprar
	if not confirmed and ns.Bank.Enabled() and (ns.Bank.Stored(itemID) > 0 or #ns.Bank.Alts(itemID) > 0) then
		ns.Bank.ConfirmBuy(itemID, qty, function() S.BuyFromMerchant(itemID, qty, true) end)
		return false
	end
	local idx = merchantIndexOf(itemID)
	if not idx then return false end
	local price, stack = merchantInfo(idx)
	local unit = (price or 0) / stack
	if GetMoney and unit * qty > GetMoney() then
		ns.Print(L.MSG_NO_MONEY)
		return false
	end
	local maxStack = ns.SafeCall(GetMerchantItemMaxStack, idx) or qty
	if maxStack < 1 then maxStack = qty end
	local left = qty
	while left > 0 do
		local n = math.min(left, maxStack)
		ns.SafeCall(BuyMerchantItem, idx, n)
		left = left - n
	end
	return true
end

local function buildVendor()
	vend = CreateFrame("Frame", "MasterCrafterForeverShopVendor", UIParent, "BackdropTemplate")
	vend:SetSize(380, 80)
	vend:SetFrameStrata("MEDIUM")
	vend.title = W.Text(vend, 12, 1, 0.82, 0)
	vend.title:SetPoint("TOPLEFT", 12, -10)
	vend.title:SetText(L.SHOP_VENDOR_TITLE)
	vend.empty = W.Text(vend, 11, 0.6, 0.58, 0.52)
	vend.empty:SetPoint("TOPLEFT", 12, -34)
	vend.empty:SetText(L.SHOP_NOTHING_HERE)
	vend.rows = {}
	vend:Hide()
end

-- (1.9.3) el vendedor sigue abierto mientras su ventana se vea, aunque llegue un MERCHANT_CLOSED suelto
function S.MerchantOpen()
	if merchantOpen then return true end
	local mf = _G.MerchantFrame
	return (mf and mf.IsShown and mf:IsShown()) and true or false
end
S.MerchantIndexOf = function(id) return merchantIndexOf(id) end
S.MerchantInfo = function(i) return merchantInfo(i) end

function S.RefreshVendor()
	if not vend then buildVendor() end
	-- (1.7.3) sustituido por la lista de la compra pequeña (MiniShop)
	vend:Hide()
	if ns.MiniShop then ns.MiniShop.OnTrade() end
	do return end
	if not merchantOpen or S.IsEmpty() then vend:Hide() return end
	W.Backdrop(vend)
	vend:SetScale(W.Scale())
	local shown = 0
	for _, e in ipairs(S.Needs()) do
		local idx = merchantIndexOf(e.id)
		if idx then
			shown = shown + 1
			local r = vend.rows[shown]
			if not r then
				r = makeRow(vend, true)
				r.buy:SetScript("OnClick", function(btn)
					local row = btn:GetParent()
					S.BuyFromMerchant(row.itemID, tonumber(row.qty:GetText()) or 0)
				end)
				r.qty:SetScript("OnEnterPressed", function(eb)
					local row = eb:GetParent()
					S.BuyFromMerchant(row.itemID, tonumber(eb:GetText()) or 0)
					eb:ClearFocus()
				end)
				vend.rows[shown] = r
			end
			r:ClearAllPoints()
			r:SetPoint("TOPLEFT", 8, -32 - (shown - 1) * ROW_H)
			r:SetPoint("TOPRIGHT", -8, -32 - (shown - 1) * ROW_H)
			fillRow(r, e)
			local price, stack = merchantInfo(idx)
			r.price:SetText(price and ns.Coins(price / stack) or "")
			if not r.qty:HasFocus() then r.qty:SetText(tostring(e.missing > 0 and e.missing or 0)) end
			r.buy:Reskin()
			r.qty:Reskin()
			r.hint = nil
			r:Show()
		end
	end
	for j = shown + 1, #vend.rows do vend.rows[j]:Hide() end
	vend.empty:SetShown(shown == 0)
	vend:SetHeight(44 + math.max(1, shown) * ROW_H)
	vend:ClearAllPoints()
	local mf = _G.MerchantFrame
	if mf and mf:IsShown() then vend:SetPoint("TOPLEFT", mf, "TOPRIGHT", 4, 0) else vend:SetPoint("CENTER", 300, 0) end
	vend:Show()
end

-------------------------------------------------------------------------------
-- Eventos
-------------------------------------------------------------------------------
local ev = CreateFrame("Frame")
S.eventFrame = ev
for _, e in ipairs({ "MERCHANT_SHOW", "MERCHANT_CLOSED", "MERCHANT_UPDATE" }) do pcall(ev.RegisterEvent, ev, e) end
ev:SetScript("OnEvent", function(_, e)
	if e == "MERCHANT_SHOW" then merchantOpen = true
	elseif e == "MERCHANT_CLOSED" then
		merchantOpen = false
		-- al comprar, a veces llega un cierre que no lo es: se comprueba un momento después
		if C_Timer then C_Timer.After(0.3, function() S.RefreshVendor() end) return end
	end
	S.RefreshVendor()
end)

for _, e in ipairs({ "SHOPPING", "BAGS", "AH_SHOW", "AH_CLOSE", "SCAN_DONE", "TRACKED" }) do
	ns.On(e, function()
		S.RefreshAH()
		S.RefreshVendor()
	end)
end
for _, e in ipairs({ "SCAN_STEP", "ITEMINFO" }) do
	ns.On(e, function() ns.Later("shopah", 0.5, function() S.RefreshAH() S.RefreshVendor() end) end)
end

-------------------------------------------------------------------------------
-- (1.3.39) Ya no se pregunta al crear: retirar de la lista se hace en el libro, con su cantidad
-------------------------------------------------------------------------------
function S.Remove(spell, n)
	local have = list()[spell] or 0
	n = math.max(0, math.min(have, math.floor(tonumber(n) or 0)))
	if n <= 0 then return 0 end
	S.Set(spell, have - n)
	return n
end

