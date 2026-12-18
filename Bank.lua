-- MasterCrafter Forever · banco: guarda lo que tienes en el banco (por personaje) al abrirlo, lo cuenta
-- como tuyo en la lista de la compra y avisa antes de comprar algo que ya tienes en el banco.
local ADDON, ns = ...
local L, W = ns.L, ns.W
local B = {}
ns.Bank = B

local open = false

-- Versión de las lecturas del banco: hasta la 1.3.35 la bolsa de componentes (casilla 5) se leía
-- como si fuera del banco, así que esas lecturas no valen y se esperan a la próxima vez que lo abras.
-- (1.16.5) Con el motor 12.x las pestañas del banco (CharacterBankTab_N) tienen los mismos números que
-- las bolsas antiguas del banco (BankBag_N): se leían dos veces y salía el doble. Esas lecturas no valen.
local BANK_VER = 3
B.BANK_VER = BANK_VER

-- Última bolsa del personaje: con el motor actual hay bolsa de componentes (casilla 5)
local function lastPlayerBag()
	local BI = Enum and Enum.BagIndex
	return (BI and BI.ReagentBag) or NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4
end
B.LastPlayerBag = lastPlayerBag

local function bankBags()
	local BI = Enum and Enum.BagIndex
	local bags = { (BI and BI.Bank) or BANK_CONTAINER or -1 }
	if BI and BI.BankBag_1 then
		for i = 1, (NUM_BANKBAGSLOTS or 7) do
			local b = BI["BankBag_" .. i]
			if b then bags[#bags + 1] = b end
		end
	else
		local first = lastPlayerBag() + 1
		for i = first, first + (NUM_BANKBAGSLOTS or 7) - 1 do bags[#bags + 1] = i end
	end
	if REAGENTBANK_CONTAINER then bags[#bags + 1] = REAGENTBANK_CONTAINER end
	-- motor 12.x: pestañas del banco del personaje
	if BI then
		for i = 1, 6 do
			local t = BI["CharacterBankTab_" .. i]
			if t then bags[#bags + 1] = t end
		end
	end
	-- cada bolsa una sola vez
	local out, seen = {}, {}
	for _, b in ipairs(bags) do
		if not seen[b] then seen[b] = true out[#out + 1] = b end
	end
	return out
end
B.BankBags = bankBags

-- Lee el banco abierto y lo guarda: { [objeto] = cantidad }
function B.Scan()
	if not open then return false end
	local counts, slots = {}, 0
	for _, bag in ipairs(bankBags()) do
		local n = ns.SafeCall(C_Container and C_Container.GetContainerNumSlots, bag) or 0
		slots = slots + n
		for slot = 1, n do
			local info = ns.SafeCall(C_Container.GetContainerItemInfo, bag, slot)
			local id = info and ns.Plain(info.itemID)
			local c = info and ns.Plain(info.stackCount)
			if id and c then counts[id] = (counts[id] or 0) + c end
		end
	end
	if slots == 0 then return false end   -- aún sin datos del banco: no borramos lo guardado
	local ch = ns.Char()
	ch.bank, ch.bankTime, ch.bankVer = counts, time and time() or nil, BANK_VER
	ns.Fire("BAGS")
	return true
end

function B.IsOpen() return open end
function B.Enabled() return not (ns.P and ns.P.shopping and ns.P.shopping.useBank == false) end

-- Lo que hay de un objeto en el banco (lo último visto al abrirlo)
function B.Count(id)
	local ch = ns.Char()
	local b = ch.bankVer == BANK_VER and ch.bank
	return (b and b[id]) or 0
end

-- Lo que hay de un objeto en tu buzón (lo último visto al abrirlo, más lo que te hayan enviado tus alters)
function B.Mail(id)
	local m = ns.Char().mail
	return (m and m[id]) or 0
end

-- Fuera de la bolsa: banco + buzón
function B.Stored(id) return B.Count(id) + B.Mail(id) end

-- Lo que tienes: bolsas + banco + buzón (si la opción está activa). Banco y buzón van primero en la lista de la compra.
function B.Owned(id)
	return (W.Count(id) or 0) + (B.Enabled() and B.Stored(id) or 0)
end

function B.Seen() return ns.Char().bankTime end

-- Bolsas de este personaje (para que los demás sepan lo que lleva)
function B.ScanBags()
	local counts = {}
	for bag = 0, lastPlayerBag() do
		local n = ns.SafeCall(C_Container and C_Container.GetContainerNumSlots, bag) or 0
		for slot = 1, n do
			local info = ns.SafeCall(C_Container.GetContainerItemInfo, bag, slot)
			local id = info and ns.Plain(info.itemID)
			local c = info and ns.Plain(info.stackCount)
			if id and c then counts[id] = (counts[id] or 0) + c end
		end
	end
	ns.Char().bags = counts
end

-- Este personaje: nombre completo (Forever: «Nombre Apellido»), clase y GUID. Las entradas antiguas
-- del mismo personaje (con otra clave, p. ej. si cambia el nombre del reino) dejan de contar como alter.
function B.RecordMe()
	local c = ns.Char()
	local ok, n, sur = pcall(UnitName, "player")
	if ok and n and not ns.issecret(n) then
		if sur and not ns.issecret(sur) and sur ~= "" then n = n .. " " .. sur end
		c.name = n
	end
	local okC, clsLoc, cls = pcall(UnitClass, "player")
	if okC and cls and not ns.issecret(cls) then c.class = cls end
	if okC and clsLoc and not ns.issecret(clsLoc) then c.classLoc = clsLoc end
	local okL, lvl = pcall(UnitLevel, "player")
	lvl = okL and ns.Plain(lvl)
	if type(lvl) == "number" and lvl > 0 then c.level = lvl end
	c.seen = time and time() or nil
	local okG, g = pcall(UnitGUID, "player")
	if okG and g and not ns.issecret(g) then c.guid = g end
	local me, short = ns.CharKey(), ns.CharKey():match("^(.-)%-") or ns.CharKey()
	for key, o in pairs(ns.db.chars or {}) do
		if key ~= me and ((c.guid and o.guid == c.guid) or (not o.guid and (key:match("^(.-)%-") or key) == short)) then
			o.bags, o.bank, o.mail, o.stale = nil, nil, nil, true
		end
	end
end

-- «Nombre Apellido» en el color de su clase
function B.AltName(key, c)
	local n = c.name or key:match("^(.-)%-") or key
	local col = c.class and ((C_ClassColor and C_ClassColor.GetClassColor and C_ClassColor.GetClassColor(c.class)) or (RAID_CLASS_COLORS and RAID_CLASS_COLORS[c.class]))
	if col and col.r then
		return string.format("|cff%02x%02x%02x%s|r", math.floor(col.r * 255 + 0.5), math.floor(col.g * 255 + 0.5), math.floor(col.b * 255 + 0.5), n)
	end
	return n
end

-- Tus otros personajes (mismo reino) que tienen el objeto: { {name, bags, bank}, ... }
function B.Alts(id)
	-- El nombre del reino de Forever cambia a veces (vacío / «CAMWOW …»), así que el mismo personaje
	-- puede tener dos claves: se agrupa por nombre, nunca sale el propio personaje y de cada alter
	-- se usa su entrada más reciente.
	local me = ns.CharKey()
	local myShort = me:match("^(.-)%-") or me
	local myGuid = ns.Char().guid
	-- (1.21.2) los alters de la otra facción no cuentan (no se les puede enviar nada), si así lo eliges
	local myFac = ns.Char().faction
	local sameOnly = not (ns.P and ns.P.shopping and ns.P.shopping.altsOtherFaction)
	local best = {}
	for key, c in pairs(ns.db.chars or {}) do
		local short = key:match("^(.-)%-") or key
		local otherFac = sameOnly and myFac and c.faction and c.faction ~= myFac
		if key ~= me and short ~= myShort and not c.stale and not (myGuid and c.guid == myGuid) and not otherFac then
			local b = best[short]
			local score = (c.seen or 0) * 2 + (c.bankTime or 0)
			if not b or score > b.score then best[short] = { key = key, c = c, score = score } end
		end
	end
	local out = {}
	for _, e in pairs(best) do
		local c = e.c
		local bags = c.bags and c.bags[id] or 0
		local bank = (c.bankVer == BANK_VER and c.bank and c.bank[id]) or 0
		local mail = c.mail and c.mail[id] or 0
		if bags + bank + mail > 0 then
			out[#out + 1] = { name = B.AltName(e.key, c), sort = c.name or e.key, bags = bags, bank = bank, mail = mail }
		end
	end
	table.sort(out, function(a, b) return a.sort < b.sort end)
	return out
end

-- «Tu alter X tiene N en la bolsa / en el banco», una línea por personaje
function B.AltLines(id)
	local lines = {}
	for _, a in ipairs(B.Alts(id)) do
		local parts = {}
		if a.bags > 0 then parts[#parts + 1] = string.format(L.ALT_BAGS, a.bags) end
		if a.bank > 0 then parts[#parts + 1] = string.format(L.ALT_BANK, a.bank) end
		if a.mail > 0 then parts[#parts + 1] = string.format(L.ALT_MAIL, a.mail) end
		lines[#lines + 1] = string.format(L.ALT_HAS, a.name, table.concat(parts, L.ALT_AND))
	end
	return lines
end

-------------------------------------------------------------------------------
-- Aviso antes de comprar algo que tienes en el banco
-------------------------------------------------------------------------------
local pending
local function ensureDialog()
	if not StaticPopupDialogs or StaticPopupDialogs.MCF_BANK_CONFIRM then return end
	StaticPopupDialogs.MCF_BANK_CONFIRM = {
		text = "%s",
		button1 = L.BANK_BUY_ANYWAY,
		button2 = CANCEL or L.CANCEL,
		OnAccept = function() local f = pending pending = nil if f then f() end end,
		OnCancel = function() pending = nil end,
		timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
	}
end

-- Si tienes el objeto en el banco, pregunta antes; si no, sigue sin más. Devuelve true si preguntó.
-- (1.21.2) avisos de «ya lo tienes en el banco / un alter» (se pueden quitar en Opciones)
function B.Warn() return B.Enabled() and not (ns.P and ns.P.shopping and ns.P.shopping.bankWarn == false) end
function B.ConfirmBuy(id, qty, doIt)
	if not B.Warn() then doIt() return false end
	local n = B.Enabled() and B.Count(id) or 0
	local nm = B.Enabled() and B.Mail(id) or 0
	local alts = B.Enabled() and B.AltLines(id) or {}
	if n <= 0 and nm <= 0 and #alts == 0 then doIt() return false end
	ensureDialog()
	local name = W.ItemName(id) or ("#" .. id)
	local parts = {}
	if n > 0 then parts[#parts + 1] = string.format(L.BANK_HAVE, n, name) end
	if nm > 0 then parts[#parts + 1] = string.format(L.MAIL_HAVE, nm, name) end
	for _, l in ipairs(alts) do parts[#parts + 1] = l end
	parts[#parts + 1] = string.format(L.BANK_ASK, qty or 0, name)
	local text = table.concat(parts, "\n")
	if StaticPopup_Show and StaticPopupDialogs and StaticPopupDialogs.MCF_BANK_CONFIRM then
		pending = doIt
		StaticPopup_Show("MCF_BANK_CONFIRM", text)
	else
		ns.Print(text)
	end
	B.lastWarn = text
	return true
end

-- Antes de crear: ¿ya tienes el objeto en el banco (o tus alters)? ¿te faltan materiales en la bolsa que están en el banco?
local pendingCraft
function B.ConfirmCraft(rec, n, doIt)
	if not B.Warn() or not rec then doIt() return false end
	n = math.max(1, n or 1)
	local parts = {}
	local prod = rec.product
	if prod then
		local name = W.ItemName(prod) or ("#" .. prod)
		local inBank = B.Count(prod)
		if inBank > 0 then parts[#parts + 1] = string.format(L.BANK_HAVE, inBank, name) end
		local inMail = B.Mail(prod)
		if inMail > 0 then parts[#parts + 1] = string.format(L.MAIL_HAVE, inMail, name) end
		for _, l in ipairs(B.AltLines(prod)) do parts[#parts + 1] = l end
	end
	for _, r in ipairs(rec.reagents or {}) do
		local inBags = W.Count(r.id) or 0
		local want = r.count * n
		local inBank = B.Count(r.id)
		if inBags < want and inBank > 0 then
			parts[#parts + 1] = string.format(L.BANK_MATS_IN_BANK, want - inBags, W.ItemName(r.id) or ("#" .. r.id), inBank)
		end
		local inMail = B.Mail(r.id)
		if inBags < want and inMail > 0 then
			parts[#parts + 1] = string.format(L.MAIL_MATS_IN_MAIL, want - inBags, W.ItemName(r.id) or ("#" .. r.id), inMail)
		end
	end
	if #parts == 0 then doIt() return false end
	parts[#parts + 1] = string.format(L.BANK_CRAFT_ASK, n, W.SpellName(rec.spell))
	local text = table.concat(parts, "\n")
	if StaticPopupDialogs and not StaticPopupDialogs.MCF_CRAFT_CONFIRM then
		StaticPopupDialogs.MCF_CRAFT_CONFIRM = {
			text = "%s", button1 = L.BANK_CRAFT_ANYWAY, button2 = CANCEL or L.CANCEL,
			OnAccept = function() local f = pendingCraft pendingCraft = nil if f then f() end end,
			OnCancel = function() pendingCraft = nil end,
			timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
		}
	end
	if StaticPopup_Show and StaticPopupDialogs then
		pendingCraft = doIt
		StaticPopup_Show("MCF_CRAFT_CONFIRM", text)
	else
		ns.Print(text)
	end
	B.lastWarn = text
	return true
end

-- Subasta: al abrir la compra de un objeto que tienes en el banco, avisa (una vez por objeto y visita)
local warned = {}
local function warnAH(id)
	id = ns.Plain(id)
	if not id or warned[id] or not B.Warn() then return end
	local alts = B.AltLines(id)
	if B.Stored(id) <= 0 and #alts == 0 then return end
	if ns.Prices.IsScanning and ns.Prices.IsScanning() then return end
	warned[id] = true
	local name = W.ItemName(id) or ("#" .. id)
	local parts = {}
	if B.Count(id) > 0 then parts[#parts + 1] = string.format(L.BANK_WARN_AH, B.Count(id), name) end
	for _, l in ipairs(alts) do parts[#parts + 1] = l .. " (" .. name .. ")" end
	local text = table.concat(parts, " · ")
	ns.Print(text)
	if RaidNotice_AddMessage and RaidWarningFrame and ChatTypeInfo then
		pcall(RaidNotice_AddMessage, RaidWarningFrame, text, ChatTypeInfo.RAID_WARNING or { r = 1, g = 0.82, b = 0 })
	end
	B.lastWarn = text
end
B.WarnAH = warnAH

local ev = CreateFrame("Frame")
B.eventFrame = ev
for _, e in ipairs({ "BANKFRAME_OPENED", "BANKFRAME_CLOSED", "PLAYERBANKSLOTS_CHANGED", "PLAYERBANKBAGSLOTS_CHANGED",
	"PLAYERREAGENTBANKSLOTS_CHANGED", "BAG_UPDATE_DELAYED", "COMMODITY_SEARCH_RESULTS_UPDATED", "ITEM_SEARCH_RESULTS_UPDATED",
	"AUCTION_HOUSE_CLOSED" }) do
	pcall(ev.RegisterEvent, ev, e)
end
ev:SetScript("OnEvent", function(_, e, arg)
	if e == "BANKFRAME_OPENED" then
		open = true
		B.Scan()
	elseif e == "BANKFRAME_CLOSED" then
		B.Scan()   -- última lectura antes de cerrar (lo que hayas sacado o metido)
		open = false
	elseif e == "COMMODITY_SEARCH_RESULTS_UPDATED" then
		warnAH(arg)
	elseif e == "ITEM_SEARCH_RESULTS_UPDATED" then
		warnAH(type(arg) == "table" and arg.itemID or nil)
	elseif e == "AUCTION_HOUSE_CLOSED" then
		wipe(warned)
	else
		if e == "BAG_UPDATE_DELAYED" then B.ScanBags() end
		if open then B.Scan() end
	end
end)

-------------------------------------------------------------------------------
-- Al abrir el banco: lista de la compra con «Traspasar X de [objeto] del banco a la bolsa»
-------------------------------------------------------------------------------
local function emptyBagSlot()
	for bag = 0, (NUM_BAG_SLOTS or 4) do
		local n = ns.SafeCall(C_Container and C_Container.GetContainerNumSlots, bag) or 0
		for slot = 1, n do
			if not ns.SafeCall(C_Container.GetContainerItemInfo, bag, slot) then return bag, slot end
		end
	end
end

-- Pasa n unidades del objeto del banco a las bolsas (pilas enteras de golpe; la última, dividida)
function B.Move(id, n)
	if not open or InCombatLockdown and InCombatLockdown() then return 0 end
	local left = math.floor(n or 0)
	local moved = 0
	for _, bag in ipairs(bankBags()) do
		local slots = ns.SafeCall(C_Container.GetContainerNumSlots, bag) or 0
		for slot = 1, slots do
			if left <= 0 then break end
			local info = ns.SafeCall(C_Container.GetContainerItemInfo, bag, slot)
			if info and ns.Plain(info.itemID) == id and not info.isLocked then
				local c = ns.Plain(info.stackCount) or 0
				if c <= left then
					ns.SafeCall(C_Container.UseContainerItem, bag, slot)
					left, moved = left - c, moved + c
				else
					local db, ds = emptyBagSlot()
					if not db then ns.Print(L.BANK_BAGS_FULL) return moved end
					ns.SafeCall(C_Container.SplitContainerItem, bag, slot, left)
					ns.SafeCall(C_Container.PickupContainerItem, db, ds)
					moved, left = moved + left, 0
				end
			end
		end
	end
	if moved > 0 then ns.Print(string.format(L.BANK_MOVED, moved, W.ItemName(id) or ("#" .. id))) end
	return moved
end

-- Lo que conviene sacar del banco: lo que falta en las bolsas para la lista y está en el banco
function B.ToMove()
	local out = {}
	if not ns.Shopping or ns.Shopping.IsEmpty() then return out end
	for _, e in ipairs(ns.Shopping.Needs()) do
		local inBags = W.Count(e.id) or 0
		local want = math.max(0, e.need - (e.crafted or 0) - inBags)
		local n = math.min(want, B.Count(e.id))
		if n > 0 then out[#out + 1] = { id = e.id, n = n, bank = B.Count(e.id), need = e.need, bags = inBags } end
	end
	return out
end

local panel
local ROW = 26
local function buildPanel()
	panel = CreateFrame("Frame", "MasterCrafterForeverBankPanel", UIParent, "BackdropTemplate")
	panel:SetSize(430, 80)
	panel:SetFrameStrata("MEDIUM")   -- (1.19) por debajo de las bolsas
	panel.logo = panel:CreateTexture(nil, "ARTWORK")
	panel.logo:SetSize(16, 16)
	panel.logo:SetPoint("TOPLEFT", 10, -10)
	panel.logo:SetTexture("Interface\\AddOns\\" .. ADDON .. "\\Media\\icon")
	panel.title = W.Text(panel, 12, 1, 0.82, 0)
	panel.title:SetPoint("LEFT", panel.logo, "RIGHT", 6, 0)
	panel.title:SetText(L.BANK_PANEL_TITLE)
	panel.close = W.Button(panel, "×", 22, 20, function() panel:Hide() end)
	panel.close:SetPoint("TOPRIGHT", -8, -7)
	panel.openList = W.Button(panel, L.SHOPW_OPEN, 70, 20, function() ns.ShoppingWindow.Show() end)
	panel.openList:SetPoint("RIGHT", panel.close, "LEFT", -6, 0)
	panel.openList.tip = L.SHOPW_OPEN_TIP
	panel.empty = W.Text(panel, 11, 0.6, 0.58, 0.52)
	panel.empty:SetPoint("TOPLEFT", 12, -36)
	panel.empty:SetText(L.BANK_NOTHING)
	panel.rows = {}
	panel:Hide()
end

local function row(i)
	local r = panel.rows[i]
	if r then return r end
	r = W.Button(panel, "", 406, ROW - 4, function(self)
		if self.id then B.Move(self.id, self.n) end
	end)
	r.text:ClearAllPoints()
	r.text:SetPoint("LEFT", 28, 0)
	r.text:SetPoint("RIGHT", -8, 0)
	r.text:SetJustifyH("LEFT")
	r.icon = r:CreateTexture(nil, "ARTWORK")
	r.icon:SetSize(18, 18)
	r.icon:SetPoint("LEFT", 5, 0)
	r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	panel.rows[i] = r
	return r
end

function B.RefreshPanel()
	if not open or not ns.Shopping or ns.Shopping.IsEmpty() then if panel then panel:Hide() end return end
	if not panel then buildPanel() end
	W.Backdrop(panel)
	panel:SetScale(W.Scale())
	panel.close:Reskin() panel.openList:Reskin()
	local list = B.ToMove()
	for i, m in ipairs(list) do
		local r = row(i)
		r.id, r.n = m.id, m.n
		r.icon:SetTexture(W.ItemIcon(m.id))
		r:SetLabel(string.format(L.BANK_MOVE, m.n, W.ItemName(m.id) or ("#" .. m.id)))
		r.tip = string.format(L.BANK_MOVE_TIP, m.bank, m.bags, m.need)
		r:Reskin()
		r:ClearAllPoints()
		r:SetPoint("TOPLEFT", 12, -34 - (i - 1) * ROW)
		r:Show()
	end
	for j = #list + 1, #panel.rows do panel.rows[j]:Hide() end
	panel.empty:SetShown(#list == 0)
	panel:SetHeight(44 + math.max(1, #list) * ROW)
	panel:ClearAllPoints()
	local bf = _G.BankFrame
	if bf and bf:IsShown() then panel:SetPoint("TOPLEFT", bf, "TOPRIGHT", 4, 0) else panel:SetPoint("CENTER", UIParent, "CENTER", 300, 0) end
	panel:Show()
end

local pev = CreateFrame("Frame")
B.panelFrame = pev
for _, e in ipairs({ "BANKFRAME_OPENED", "BANKFRAME_CLOSED" }) do pcall(pev.RegisterEvent, pev, e) end
pev:SetScript("OnEvent", function(_, e)
	if e == "BANKFRAME_CLOSED" then if panel then panel:Hide() end return end
	if C_Timer then C_Timer.After(0.2, B.RefreshPanel) else B.RefreshPanel() end
end)
for _, e in ipairs({ "BAGS", "SHOPPING" }) do ns.On(e, function() if open then B.RefreshPanel() end end) end
ns.On("LOGIN", function() B.RecordMe() B.ScanBags() end)

-------------------------------------------------------------------------------
-- Buzón: lo que tienes en el correo (al abrirlo) y lo que envías a tus alters
-------------------------------------------------------------------------------
local mailOpen = false
function B.ScanMail()
	if not mailOpen or not GetInboxNumItems then return false end
	local num = ns.SafeCall(GetInboxNumItems) or 0
	local counts = {}
	for i = 1, num do
		for a = 1, (ATTACHMENTS_MAX_RECEIVE or 16) do
			local _, id, _, c = ns.SafeCall(GetInboxItem, i, a)
			id, c = ns.Plain(id), ns.Plain(c)
			if id and c and c > 0 then counts[id] = (counts[id] or 0) + c end
		end
	end
	local ch = ns.Char()
	ch.mail, ch.mailTime = counts, time and time() or nil
	ns.Fire("BAGS")
	return true
end

-- Entrada guardada de un personaje tuyo por su nombre (sin apellido ni reino), la más reciente
function B.FindChar(name)
	if type(name) ~= "string" then return nil end
	local short = name:match("^([^%s%-]+)")
	if not short then return nil end
	short = short:lower()
	local best, bestKey
	for key, c in pairs(ns.db.chars or {}) do
		if not c.stale and (key:match("^(.-)%-") or key):lower() == short then
			if not best or (c.seen or 0) > (best.seen or 0) then best, bestKey = c, key end
		end
	end
	return best, bestKey
end

-- Al enviar un correo a un alter tuyo, lo adjunto pasa a su buzón
local sending
function B.OnSendMail(recipient)
	sending = nil
	local c, key = B.FindChar(recipient)
	if not c or key == ns.CharKey() then return end
	local items = {}
	for i = 1, (ATTACHMENTS_MAX_SEND or 12) do
		local _, id, _, n = ns.SafeCall(GetSendMailItem, i)
		id, n = ns.Plain(id), ns.Plain(n)
		if id and n and n > 0 then items[id] = (items[id] or 0) + n end
	end
	if next(items) then sending = { c = c, items = items } end
end
function B.OnMailSent()
	if not sending then return end
	local c = sending.c
	c.mail = c.mail or {}
	for id, n in pairs(sending.items) do c.mail[id] = (c.mail[id] or 0) + n end
	sending = nil
	ns.Fire("BAGS")
end
if hooksecurefunc and SendMail then pcall(hooksecurefunc, "SendMail", B.OnSendMail) end

local mev = CreateFrame("Frame")
B.mailFrame = mev
for _, e in ipairs({ "MAIL_SHOW", "MAIL_INBOX_UPDATE", "MAIL_CLOSED", "MAIL_SEND_SUCCESS", "MAIL_FAILED" }) do
	pcall(mev.RegisterEvent, mev, e)
end
mev:SetScript("OnEvent", function(_, e)
	if e == "MAIL_SHOW" then
		mailOpen = true
	elseif e == "MAIL_INBOX_UPDATE" then
		B.ScanMail()
	elseif e == "MAIL_CLOSED" then
		B.ScanMail()
		mailOpen = false
	elseif e == "MAIL_SEND_SUCCESS" then
		B.OnMailSent()
	elseif e == "MAIL_FAILED" then
		sending = nil
	end
end)

-------------------------------------------------------------------------------
-- (1.17.15) Compras en la subasta: lo comprado va al buzón; se apunta ya como «en el buzón» para que
-- la lista de la compra lo descuente al momento (al abrir el buzón se vuelve a leer lo que hay de verdad)
-------------------------------------------------------------------------------
function B.OnAHBought(id, n)
	id, n = tonumber(id), tonumber(n)
	if not id or not n or n <= 0 then return end
	local c = ns.Char()
	c.mail = c.mail or {}
	c.mail[id] = (c.mail[id] or 0) + n
	ns.Fire("BAGS")
end

local pendingCommodity, pendingItems, lastItemKey = nil, {}, nil
local AH = C_AuctionHouse
if hooksecurefunc and AH then
	-- materiales (mercancías): se confirma la compra con objeto y cantidad
	if AH.ConfirmCommoditiesPurchase then
		pcall(hooksecurefunc, AH, "ConfirmCommoditiesPurchase", function(itemID, quantity)
			pendingCommodity = { id = ns.Plain(itemID), n = ns.Plain(quantity) }
		end)
	end
	-- objetos sueltos: puja al precio de compra inmediata de una subasta de la última búsqueda
	if AH.PlaceBid then
		pcall(hooksecurefunc, AH, "PlaceBid", function(auctionID, bidAmount)
			auctionID, bidAmount = ns.Plain(auctionID), ns.Plain(bidAmount)
			local key = lastItemKey
			if not auctionID or not key or not AH.GetNumItemSearchResults then return end
			local num = ns.SafeCall(AH.GetNumItemSearchResults, key) or 0
			for i = 1, num do
				local r = ns.SafeCall(AH.GetItemSearchResultInfo, key, i)
				if r and ns.Plain(r.auctionID) == auctionID then
					local buyout = ns.Plain(r.buyoutAmount)
					if buyout and bidAmount and bidAmount >= buyout then
						pendingItems[auctionID] = { id = ns.Plain(key.itemID), n = ns.Plain(r.quantity) or 1 }
						ns.lastAHBid = { id = ns.Plain(key.itemID), n = ns.Plain(r.quantity) or 1, at = GetTime and GetTime() or 0 }
					end
					return
				end
			end
		end)
	end
end
-- subasta clásica: compra inmediata de una fila del navegador
if hooksecurefunc and PlaceAuctionBid then
	pcall(hooksecurefunc, "PlaceAuctionBid", function(kind, index, bid)
		if not GetAuctionItemInfo then return end
		local _, _, count, _, _, _, _, _, _, buyout, _, _, _, _, _, _, itemID = GetAuctionItemInfo(kind, index)
		if buyout and buyout > 0 and bid and bid >= buyout then B.OnAHBought(itemID, count or 1) end
	end)
end
local aev = CreateFrame("Frame")
B.ahBuyFrame = aev
for _, e in ipairs({ "COMMODITY_PURCHASE_SUCCEEDED", "COMMODITY_PURCHASE_FAILED", "AUCTION_HOUSE_PURCHASE_COMPLETED",
	"ITEM_SEARCH_RESULTS_UPDATED", "AUCTION_HOUSE_CLOSED" }) do
	pcall(aev.RegisterEvent, aev, e)
end
aev:SetScript("OnEvent", function(_, e, arg)
	if e == "COMMODITY_PURCHASE_SUCCEEDED" then
		if pendingCommodity then B.OnAHBought(pendingCommodity.id, pendingCommodity.n) end
		pendingCommodity = nil
	elseif e == "COMMODITY_PURCHASE_FAILED" then
		pendingCommodity = nil
	elseif e == "AUCTION_HOUSE_PURCHASE_COMPLETED" then
		local p = pendingItems[ns.Plain(arg)]
		if p then B.OnAHBought(p.id, p.n) end
		pendingItems[ns.Plain(arg) or 0] = nil
	elseif e == "ITEM_SEARCH_RESULTS_UPDATED" then
		if type(arg) == "table" then lastItemKey = arg end
	elseif e == "AUCTION_HOUSE_CLOSED" then
		pendingCommodity, lastItemKey = nil, nil
		wipe(pendingItems)
	end
end)

-- Tooltip: banco y otros personajes
function B.AddTooltipLines(id)
	if not id then return end
	local n = B.Count(id)
	if n > 0 then GameTooltip:AddLine(string.format(L.BANK_IN, n), 0.44, 0.66, 1) end
	local m = B.Mail(id)
	if m > 0 then GameTooltip:AddLine(string.format(L.MAIL_IN, m), 0.44, 0.66, 1) end
	for _, l in ipairs(B.AltLines(id)) do GameTooltip:AddLine(l, 0.75, 0.62, 1) end
end

-- (1.21.2) facción de cada personaje (para no contar alters de la otra facción)
ns.On("LOGIN", function() ns.Char().faction = ns.SafeCall(UnitFactionGroup, "player") end)
