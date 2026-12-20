-- MasterCrafter Forever · lista de la compra pequeña: sale junto a la subasta o al vendedor (debajo
-- del panel de escaneo si está) y se puede mover; se abre sola al comerciar. Recetas con su martillo (se enciende cuando tienes todo lo
-- de dentro; lleva a la receta), materiales desplegables como en la grande; en la subasta un clic busca
-- el material y en el vendedor se compra lo que falta. El botón de las dos flechas cambia a la grande.
local ADDON, ns = ...
local L, W = ns.L, ns.W
local M = {}
ns.MiniShop = M

local WIDTH = 360
local ROW_H = 22
local MAX_LINES = 18
local ICON_BIG = "Interface\\Buttons\\UI-Panel-BiggerButton-Up"
local ICON_SMALL = "Interface\\Buttons\\UI-Panel-SmallerButton-Up"
local HAMMER = "Interface\\ICONS\\Trade_BlackSmithing"

local f
local open = {}            -- recetas desplegadas
local auto = false         -- la abrió el comercio (se cierra al acabar)

local function S() return ns.Shopping end
local function trading() return ns.Prices.IsAHOpen() or (S().MerchantOpen and S().MerchantOpen()) end

-- ¿Tienes todo lo de dentro (materiales directos y los de lo que fabricas tú)?
function M.Ready(p)
	if not p or not p.mats then return false end
	if p.ready ~= nil then return p.ready end
	for _, m in ipairs(p.mats) do if (m.buy or 0) > 0 then return false end end
	return true
end

local function line(parent)
	local r = CreateFrame("Button", nil, parent)
	r:SetHeight(ROW_H)
	r.hl = r:CreateTexture(nil, "BACKGROUND")
	r.hl:SetAllPoints()
	r.hl:SetTexture(W.WHITE)
	r.hl:SetVertexColor(1, 1, 1, 0.05)
	r.hl:Hide()
	r.arrow = W.Text(r, 11, 1, 0.82, 0)
	r.arrow:SetPoint("LEFT", 4, 0)
	r.icon = r:CreateTexture(nil, "ARTWORK")
	r.icon:SetSize(16, 16)
	r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	r.name = W.Text(r, 12)
	r.right = W.Text(r, 11)
	r.right:SetJustifyH("RIGHT")
	-- receta: martillo
	r.hammer = CreateFrame("Button", nil, r, "BackdropTemplate")
	r.hammer:SetSize(20, 20)
	r.hammer.tex = r.hammer:CreateTexture(nil, "ARTWORK")
	r.hammer.tex:SetPoint("TOPLEFT", 2, -2)
	r.hammer.tex:SetPoint("BOTTOMRIGHT", -2, 2)
	r.hammer.tex:SetTexture(HAMMER)
	r.hammer.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	r.hammer:SetScript("OnClick", function(self)
		local row = self:GetParent()
		if row.p and self.ready then ns.Book.Select(row.p.spell) end
	end)
	r.hammer:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText(self.ready and L.MINI_HAMMER_READY or L.MINI_HAMMER_WAIT, 1, 1, 1, 1, true)
		GameTooltip:Show()
	end)
	r.hammer:SetScript("OnLeave", function() GameTooltip:Hide() end)
	-- (local fix) the click also opens the recipe's profession in the game, so Create crafts at once
	if ns.Book and ns.Book.OpenOver then
		r.hammer.openOver = ns.Book.OpenOver(r.hammer, function() return r.hammer.ready and r.p and r.p.spell end)
	end
	-- (1.17.13) × : quitar de la lista (receta, objeto o cajón)
	r.del = W.Button(r, "×", 18, 18, function(self)
		local p = self:GetParent().p
		if not p then return end
		local name = ns.ShoppingWindow.ProjectName(p)
		if p.writ then S().SetWrit(p.wq, 0)
		elseif p.crate then S().SetCrate(p.item, 0)
		elseif p.item then S().SetItem(p.item, 0)
		elseif p.spell then S().Set(p.spell, 0) end
		open[p.key] = nil
		ns.Print(string.format(L.SHOPW_REMOVED, name))
	end)
	r.del.tip = L.SHOPW_REMOVE_TIP
	-- material en el vendedor: cantidad + comprar
	r.buy = W.Button(r, L.SHOP_BUY, 58, 18, function(self)
		local row = self:GetParent()
		if row.m then S().BuyFromMerchant(row.m.id, tonumber(row.qty:GetText()) or 0) end
	end)
	r.qty = W.Edit(r, 34, 18)
	r.qty:SetNumeric(true)
	r.qty:SetJustifyH("CENTER")
	r.qty:SetScript("OnEnterPressed", function(eb)
		local row = eb:GetParent()
		if row.m then S().BuyFromMerchant(row.m.id, tonumber(eb:GetText()) or 0) end
		eb:ClearFocus()
	end)
	r:SetScript("OnEnter", function(self)
		self.hl:Show()
		local id = self.m and self.m.id or (self.p and (self.p.item or self.p.rec.product))
		if id then
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			pcall(GameTooltip.SetItemByID, GameTooltip, id)
			if self.m then
				S().AddVendorTip(id)
				ns.Bank.AddTooltipLines(id)
				if ns.Prices.IsAHOpen() then GameTooltip:AddLine(L.SHOP_SEARCH_TIP, 0.6, 0.6, 0.6) end
			end
			GameTooltip:Show()
		end
	end)
	r:SetScript("OnLeave", function(self) self.hl:Hide() GameTooltip:Hide() end)
	r:SetScript("OnClick", function(self)
		if self.p then
			open[self.p.key] = not open[self.p.key]
			M.Refresh()
		elseif self.m and ns.Prices.IsAHOpen() then
			local id = self.m.id
			ns.Bank.ConfirmBuy(id, self.m.buy or 0, function() S().SearchAH(id) end)
		end
	end)
	return r
end

local function build()
	f = CreateFrame("Frame", "MasterCrafterForeverMiniShop", UIParent, "BackdropTemplate")
	f:SetSize(WIDTH, 120)
	f:SetFrameStrata("MEDIUM")   -- (1.19) por debajo de las bolsas
	f:SetClampedToScreen(true)
	f:EnableMouse(true)
	f:SetMovable(true)
	f:RegisterForDrag("LeftButton")
	f:SetScript("OnDragStart", function(self) self.moving = true self:StartMoving() end)
	f:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		self.moving = nil
		M.SavePos()
	end)
	f.title = W.Text(f, 13, 1, 0.82, 0)
	f.title:SetPoint("TOPLEFT", 12, -10)
	f.close = W.Button(f, "×", 20, 18, function() M.Hide(true) end)
	f.close:SetPoint("TOPRIGHT", -8, -8)
	-- dos flechas: a la lista grande
	f.big = W.IconButton(f, ICON_BIG, 16, function() M.Hide(true) ns.ShoppingWindow.Show() end, L.MINI_TO_BIG)
	f.big.icon:SetTexCoord(0, 1, 0, 1)
	f.big:SetPoint("RIGHT", f.close, "LEFT", -4, 0)
	-- (1.18.4) vaciar la lista: el primer clic pide confirmar (en rojo), el segundo la vacía
	f.clear = W.Button(f, L.SHOP_CLEAR, 84, 18, function(self)
		if self.confirmUntil and GetTime() < self.confirmUntil then
			self.confirmUntil = nil
			self:SetLabel(L.SHOP_CLEAR)
			wipe(open)
			S().Clear()
			ns.Print(L.SHOP_CLEARED)
		else
			self.confirmUntil = GetTime() + 4
			self:SetLabel("|cffff3b30" .. L.SHOP_CONFIRM .. "|r")
			if C_Timer then C_Timer.After(4, function()
				if self.confirmUntil and GetTime() >= self.confirmUntil then self.confirmUntil = nil self:SetLabel(L.SHOP_CLEAR) end
			end) end
		end
	end)
	f.clear.tip = L.SHOP_CLEAR_TIP
	f.clear:SetPoint("RIGHT", f.big, "LEFT", -6, 0)
	f.lines = {}
	f.foot = W.Text(f, 11, 0.6, 0.58, 0.52)
	f.foot:SetPoint("BOTTOMLEFT", 12, 10)
	f.foot:SetPoint("RIGHT", -12, 0)
	f.empty = W.Text(f, 11, 0.6, 0.58, 0.52)
	f.empty:SetPoint("TOPLEFT", 12, -40)
	f.empty:SetText(L.SHOPW_EMPTY)
	f:Hide()
	-- (1.22.9) si se cierra sin que lo pida MasterCrafter (otro addon, el juego…), se apunta quién fue
	f:HookScript("OnHide", function()
		if M.ownHide then return end
		local who = (debugstack and debugstack(2, 6, 0)) or "?"
		ns.db.miniHideLog = { t = time(), stack = who }
		if ns.debug then ns.Print("[mini] cerrada desde fuera: " .. who) end
	end)
end

-- (1.15.12) Sitio por defecto: pegada a la subasta o al vendedor; en la subasta, debajo del panel de
-- escaneo si está abierto. Si la mueves, se guarda lo que la has movido respecto a ese sitio
-- (uno para la subasta y otro para el vendedor), así siempre sale junto a la ventana.
local function anchor()
	local ahf = (_G.AuctionHouseFrame and _G.AuctionHouseFrame:IsShown() and _G.AuctionHouseFrame)
		or (_G.AuctionFrame and _G.AuctionFrame:IsShown() and _G.AuctionFrame)
	if ahf then
		local panel = _G.MasterCrafterForeverAHPanel
		-- (1.22.7) su propio desplazamiento: el de «junto a la subasta» la metía encima de los botones del panel
		if panel and panel:IsShown() then return "ahpanel", panel, "BOTTOMLEFT", 0, -6 end
		return "ah", ahf, "TOPRIGHT", 6, 0
	end
	local mf = _G.MerchantFrame and _G.MerchantFrame:IsShown() and _G.MerchantFrame
	if mf then return "vendor", mf, "TOPRIGHT", 6, 0 end
end
M.Anchor = anchor

-- punto del ancla en las coordenadas de la lista (las escalas pueden ser distintas)
local function anchorXY(base, point)
	local k = (base:GetEffectiveScale() or 1) / (f:GetEffectiveScale() or 1)
	local x = point == "BOTTOMLEFT" and base:GetLeft() or base:GetRight()
	local y = point == "BOTTOMLEFT" and base:GetBottom() or base:GetTop()
	if not x or not y then return nil end
	return x * k, y * k
end

local function place()
	if f.moving then return end
	f:ClearAllPoints()
	local key, base, point, dx, dy = anchor()
	if key then
		local o = ns.db.miniOfs and ns.db.miniOfs[key] or {}
		f:SetPoint("TOPLEFT", base, point, dx + (o.x or 0), dy + (o.y or 0))
		-- (1.22.8) por encima del panel de escaneo si la pones sobre él
		if key == "ahpanel" and base.GetFrameLevel then
			f:SetFrameLevel(math.max(f:GetFrameLevel() or 0, (base:GetFrameLevel() or 0) + 20))
		end
		return
	end
	-- sin subasta ni vendedor: donde se quedó al cerrarlos (o donde la dejaste)
	local pos = M.free or ns.db.miniPos
	if pos then f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", pos.x, pos.y) else f:SetPoint("CENTER", 320, 0) end
end
M.Place = function() if f and f:IsShown() then place() end end

function M.SavePos()
	local x, y = f:GetLeft(), f:GetTop()
	if not x or not y then return end
	local key, base, point, dx, dy = anchor()
	if key then
		local ax, ay = anchorXY(base, point)
		if ax then
			ns.db.miniOfs = ns.db.miniOfs or {}
			ns.db.miniOfs[key] = { x = x - ax - dx, y = y - ay - dy }
		end
	else
		ns.db.miniPos = { x = x, y = y }
		M.free = { x = x, y = y }
	end
	place()
end

function M.Refresh()
	if not f or not f:IsShown() then return end
	W.Backdrop(f)
	f:SetScale(W.Scale())
	place()
	f.close:Reskin() f.big:Reskin()
	if not f.clear.confirmUntil then f.clear:SetLabel(L.SHOP_CLEAR) end
	f.clear:Reskin()
	local t = ns.ShoppingWindow.Totals()
	f.title:SetText(L.SHOPW_TITLE .. "  " .. ns.MC() .. string.format(L.SHOPW_COUNT, #t.projects) .. "|r")
	local atVendor = S().MerchantOpen and S().MerchantOpen()
	local n = 0
	local function nextLine()
		n = n + 1
		local r = f.lines[n] or line(f)
		f.lines[n] = r
		r:ClearAllPoints()
		r:SetPoint("TOPLEFT", 8, -36 - (n - 1) * ROW_H)
		r:SetPoint("RIGHT", f, "RIGHT", -8, 0)
		r.p, r.m = nil, nil
		r.hammer:Hide() r.buy:Hide() r.qty:Hide() r.del:Hide()
		r.arrow:SetText("")
		r:Show()
		return r
	end
	for _, p in ipairs(t.projects) do
		if n >= MAX_LINES then break end
		local r = nextLine()
		r.p = p
		r.arrow:SetText(ns.FoldIcon(open[p.key], 12))
		r.icon:ClearAllPoints()
		r.icon:SetPoint("LEFT", 18, 0)
		r.icon:SetTexture(p.icon or (p.item and W.ItemIcon(p.item)) or ns.Book.RecipeIcon(p.rec))
		r.name:ClearAllPoints()
		r.name:SetPoint("LEFT", r.icon, "RIGHT", 6, 0)
		r.name:SetPoint("RIGHT", r.right, "LEFT", -6, 0)
		r.name:SetText(ns.ShoppingWindow.ProjectName(p))
		r.right:ClearAllPoints()
		r.right:SetPoint("RIGHT", r.hammer, "LEFT", -6, 0)
		r.right:SetText("×" .. p.qty)
		r.hammer:ClearAllPoints()
		r.del:ClearAllPoints()
		r.del:SetPoint("RIGHT", -2, 0)
		r.del:Show()
		r.del:Reskin()
		r.hammer:SetPoint("RIGHT", r.del, "LEFT", -4, 0)
		r.hammer:SetShown(not p.item)
		local ready = M.Ready(p)
		r.hammer.ready = ready
		W.Backdrop(r.hammer, "button")
		if ready then r.hammer:SetBackdropBorderColor(W.Accent()) end
		r.hammer.tex:SetDesaturated(not ready)
		r.hammer.tex:SetAlpha(ready and 1 or 0.45)
		if open[p.key] then
			for mi, m in ipairs(p.mats) do
				if n >= MAX_LINES then break end
				if p.noteAfter and mi == p.noteAfter + 1 then
					-- (1.17.11) cajón: de los lotes de debajo se compra solo uno
					local nl = nextLine()
					nl.icon:SetTexture(nil)
					nl.name:ClearAllPoints()
					nl.name:SetPoint("LEFT", 34, 0)
					nl.name:SetPoint("RIGHT", -6, 0)
					nl.name:SetText("|cffffd100" .. L.CRATE_NOTE .. "|r")
					nl.right:SetText("")
					if n >= MAX_LINES then break end
				end
				local mr = nextLine()
				mr.m = m
				local indent = m.sub and 46 or 34
				mr.icon:ClearAllPoints()
				mr.icon:SetPoint("LEFT", indent, 0)
				mr.icon:SetTexture(W.ItemIcon(m.id))
				local idx = atVendor and S().MerchantIndexOf and S().MerchantIndexOf(m.id)
				mr.right:ClearAllPoints()
				if idx and (m.buy or 0) > 0 then
					mr.buy:ClearAllPoints()
					mr.buy:SetPoint("RIGHT", -2, 0)
					mr.qty:ClearAllPoints()
					mr.qty:SetPoint("RIGHT", mr.buy, "LEFT", -4, 0)
					if not mr.qty:HasFocus() then mr.qty:SetText(tostring(m.buy)) end
					mr.buy:Show() mr.qty:Show() mr.buy:Reskin() mr.qty:Reskin()
					mr.right:SetPoint("RIGHT", mr.qty, "LEFT", -6, 0)
				else
					mr.right:SetPoint("RIGHT", -6, 0)
				end
				mr.name:ClearAllPoints()
				mr.name:SetPoint("LEFT", mr.icon, "RIGHT", 6, 0)
				mr.name:SetPoint("RIGHT", mr.right, "LEFT", -6, 0)
				mr.name:SetText(S().CoinMark(m.id) .. (W.ItemNameOr(m.id)))
				local have = (m.have or 0) + (m.crafted or 0)
				mr.right:SetText(((m.buy or 0) > 0 and "|cffff5a4a" or "|cff40bf40") .. math.min(have, m.need) .. "/" .. m.need .. "|r")
			end
		end
	end
	for i = n + 1, #f.lines do f.lines[i]:Hide() end
	f.empty:SetShown(#t.projects == 0)
	f.foot:SetText(string.format(L.MINI_FOOT, ns.Coins(t.invest or 0, false, true)) .. (t.unknown and " +?" or ""))
	f:SetHeight(36 + math.max(1, n) * ROW_H + 30)
end

function M.Show(isAuto)
	if not f then build() end
	auto = isAuto and true or false
	place()
	f:Show()
	M.Refresh()
end
-- byUser: el jugador la cerró (no vuelve a abrirse sola en este comercio)
function M.Hide(byUser)
	M.ownHide = true
	if f then f:Hide() end
	M.ownHide = nil
	if byUser and trading() then M.dismissed = true end
end
function M.IsShown() return f and f:IsShown() or false end
local hooked
local function hookPanel()
	local panel = _G.MasterCrafterForeverAHPanel
	if hooked or not panel then return end
	hooked = true
	panel:HookScript("OnShow", function() M.Place() end)
	panel:HookScript("OnHide", function() M.Place() end)
end
function M.Frame() return f end

-- Se abre sola al comerciar (si hay lista y no está escondida con el botón de la subasta) y se cierra al acabar
function M.OnTrade()
	hookPanel()
	if trading() then
		M.free = nil   -- vuelve a pegarse a la subasta o al vendedor
		-- el botón de MasterCrafter de la subasta la esconde y la vuelve a mostrar
		if ns.db.ahPanelHidden then if M.IsShown() then M.Hide() end return end
		if not S().IsEmpty() and not ns.db.ahPanelHidden and not M.dismissed and not (ns.ShoppingWindow.IsShown and ns.ShoppingWindow.IsShown()) then
			if not M.IsShown() then M.Show(true) else M.Refresh() end
		end
	else
		-- (1.18.2) al cerrar la subasta o el vendedor la lista se queda abierta donde estaba; la cierras tú
		local function close()
			if trading() then return end
			M.dismissed = nil
			if f and f:IsShown() then
				local x, y = f:GetLeft(), f:GetTop()
				if x and y then M.free = { x = x, y = y } end
				auto = false
				place()
			end
		end
		if C_Timer then C_Timer.After(0.3, close) else close() end
	end
end

for _, e in ipairs({ "AH_SHOW", "AH_CLOSE" }) do ns.On(e, function() M.OnTrade() end) end
for _, e in ipairs({ "SHOPPING", "BAGS", "SCAN_DONE" }) do
	ns.On(e, function() if M.IsShown() then M.Refresh() end end)
end
for _, e in ipairs({ "SCAN_STEP", "ITEMINFO", "PRICES" }) do
	ns.On(e, function() if M.IsShown() then ns.Later("mini", 0.5, function() if M.IsShown() then M.Refresh() end end) end end)
end
ns.On("SETTINGS", function() if M.IsShown() then M.Refresh() end end)
