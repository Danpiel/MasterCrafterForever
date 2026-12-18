-- MasterCrafter Forever · Contabilidad: registro de movimientos (por personaje, 30 días como mucho) y su
-- pestaña. Se apunta: lo que creas (valor y coste), lo que recolectas, lo que desencantas, compras en la
-- subasta (materiales o equipo) y en vendedores, ventas a vendedores, ventas en subasta (avisos del
-- correo), depósitos y el oro de los intercambios con otros jugadores.
local ADDON, ns = ...
local L, W = ns.L, ns.W
local A = {}
ns.Accounting = A

local DAY = 86400
local KEEP = 30 * DAY
local DISENCHANT = 13262
local INCOME = { ah_sale = true, vendor_sale = true, trade_in = true, loot_money = true, junk_sale = true }
local EXPENSE = { mat_ah = true, gear_ah = true, buy_ah = true, vendor_buy = true, deposit = true, trade_out = true }

local function now() return time and time() or 0 end
local function ledger()
	local c = ns.Char()
	c.ledger = c.ledger or {}
	return c.ledger
end
A.Ledger = ledger

-- Resumen de lo antiguo: una entrada por mes, tipo, objeto/receta y profesión (para «FOREVER»)
local function archive()
	local c = ns.Char()
	c.ledgerArch = c.ledgerArch or {}
	return c.ledgerArch
end
A.Archive = archive
local function fold(arch, e)
	local month = date and date("%Y-%m", e.t) or "0"
	local key = table.concat({ month, e.k, tostring(e.item or ""), tostring(e.spell or ""), tostring(e.skill or ""),
		e.service and "s" or "", e.deMat and "d" or "", e.mat == false and "g" or "" }, "|")
	local a = arch[key]
	if not a then
		a = { agg = true, t = e.t, k = e.k, item = e.item, spell = e.spell, skill = e.skill, service = e.service,
			deMat = e.deMat, mat = e.mat, v = 0, n = 0, cnt = 0, cost = 0, cut = 0, iv = 0,
			gain = 0, gainN = 0, loss = 0, lossN = 0 }
		arch[key] = a
	end
	a.t = math.min(a.t, e.t)
	a.v, a.n, a.cnt = a.v + (e.v or 0), a.n + (e.n or 1), a.cnt + (e.cnt or 1)
	a.cost, a.cut, a.iv = a.cost + (e.cost or 0), a.cut + (e.cut or 0), a.iv + (e.iv or 0)
	a.list = (a.list or 0) + (e.list or 0)   -- (1.21) valor puesto en subasta
	if e.agg then
		a.gain, a.gainN, a.loss, a.lossN = a.gain + e.gain, a.gainN + e.gainN, a.loss + e.loss, a.lossN + e.lossN
	elseif e.profit then
		if e.profit >= 0 then a.gain, a.gainN = a.gain + e.profit, a.gainN + 1
		else a.loss, a.lossN = a.loss - e.profit, a.lossN + 1 end
	end
end
function A.Prune()
	local l, t0 = ledger(), now() - KEEP
	local keep, arch = {}, nil
	for _, e in ipairs(l) do
		if e.t >= t0 then keep[#keep + 1] = e
		else arch = arch or archive() fold(arch, e) end
	end
	if #keep ~= #l then ns.Char().ledger = keep end
end

function A.Add(kind, v, extra)
	local e = extra or {}
	e.t, e.k, e.v = e.t or now(), kind, math.floor((v or 0) + 0.5)
	local l = ledger()
	l[#l + 1] = e
	if #l % 50 == 0 then A.Prune() end
	if A.IsShown() then A.Refresh() end
	return e
end

local function ahPrice(id) return id and ns.Prices.AH(id) or nil end

-- Materiales de fabricación (para saber si una compra es material o equipo)
local reagentSet
local function isReagent(id)
	if not reagentSet then
		reagentSet = {}
		for skill in pairs(ns.Recipes or {}) do
			for spell in pairs(ns.Recipes[skill]) do
				local rec = ns.GetRecipe(spell)
				for _, r in ipairs(rec and rec.reagents or {}) do reagentSet[r.id] = true end
			end
		end
	end
	return reagentSet[id] or false
end
A.IsReagent = isReagent
local gatherSet
local function isGathered(id)
	if not gatherSet then
		gatherSet = {}
		for _, items in pairs(ns.GatherData or {}) do for item in pairs(items) do gatherSet[item] = true end end
	end
	return gatherSet[id] or false
end

-------------------------------------------------------------------------------
-- Creaciones
-------------------------------------------------------------------------------
-- (1.22.3) lo que de verdad sale de cada creación («Creas: X x2»): los procs dobles (p. ej. la ventaja de
-- Cocina) suben el valor y la ganancia de esa creación; nunca se rebaja por debajo de lo que da la receta
local lastCraft, pendingMade = nil, nil
local function clock() return GetTime and GetTime() or 0 end
local function applyMade(lc)
	local e = lc.entry
	local made = math.max(lc.made, lc.qty)
	if made == (e.made or lc.qty) then return end
	e.made = made
	e.v = math.floor(lc.base * made / lc.qty + 0.5)
	if lc.profit then e.profit = lc.profit + (e.v - lc.base) end
	if A.IsShown() then A.Refresh() end
end
function A.OnCreated(id, n)
	if not id then return end
	local t = clock()
	if lastCraft and lastCraft.entry.item == id and t - lastCraft.at <= 3 then
		lastCraft.made = lastCraft.made + (n or 1)
		applyMade(lastCraft)
	else
		pendingMade = { id = id, n = n or 1, at = t }
	end
end

function A.OnCraft(spell)
	local rec = spell and ns.GetRecipe(spell)
	if not rec then return end
	local bd = ns.Prices.Breakdown(rec)
	local e = A.Add("craft", bd and bd.sale or 0, { spell = spell, item = rec.product, n = 1, cost = bd and bd.costBest or 0,
		profit = bd and bd.profit or nil, skill = rec.skill or ns.SpellSkill[spell] })
	if rec.product then
		lastCraft = { entry = e, base = e.v, profit = e.profit, qty = math.max(1, rec.qty or 1), made = 0, at = clock() }
		-- el «Creas:» puede llegar justo antes que el fin del lanzamiento
		if pendingMade and pendingMade.id == rec.product and lastCraft.at - pendingMade.at <= 1 then
			lastCraft.made = pendingMade.n
			applyMade(lastCraft)
		end
		pendingMade = nil
	else
		lastCraft = nil
	end
	return e
end

-------------------------------------------------------------------------------
-- Botín: recolección y desencantar
-------------------------------------------------------------------------------
local deUntil = 0
-- (1.21.1) de qué objeto sale cada material desencantado (src): se sabe un poco después del lanzamiento
local deSrc, pendMats = nil, {}
local function lootPattern(fmt)
	if not fmt then return nil end
	local p = fmt:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1")
	p = p:gsub("%%%%s", "(.+)"):gsub("%%%%d", "(%%d+)")
	return "^" .. p .. "$"
end
function A.ParseLoot(msg)
	if type(msg) ~= "string" then return nil end
	local multi = lootPattern(LOOT_ITEM_SELF_MULTIPLE)
	local single = lootPattern(LOOT_ITEM_SELF)
	local link, n
	if multi then link, n = msg:match(multi) end
	if not link and single then link = msg:match(single) end
	if not link then return nil end
	local id = tonumber(link:match("item:(%d+)"))
	return id, tonumber(n) or 1
end
function A.ParseCreated(msg)
	if type(msg) ~= "string" then return nil end
	local multi = lootPattern(LOOT_ITEM_CREATED_SELF_MULTIPLE)
	local single = lootPattern(LOOT_ITEM_CREATED_SELF)
	local link, n
	if multi then link, n = msg:match(multi) end
	if not link and single then link = msg:match(single) end
	if not link then return nil end
	return tonumber(link:match("item:(%d+)")), tonumber(n) or 1
end
function A.OnLoot(msg)
	local cid, cn = A.ParseCreated(msg)
	if cid then return A.OnCreated(cid, cn) end
	local id, n = A.ParseLoot(msg)
	if not id then return end
	local p = ahPrice(id)
	if GetTime and GetTime() <= deUntil then
		local me = A.Add("de_mat", (p or 0) * n, { item = id, n = n, src = deSrc })
		if not deSrc then pendMats[#pendMats + 1] = me end
		ns.db.deMatIds = ns.db.deMatIds or {}
		ns.db.deMatIds[id] = true
	elseif isGathered(id) then
		A.Add("gather", (p or 0) * n, { item = id, n = n, skill = ns.Gather and ns.Gather.SkillFor(id) or nil })
	else
		-- objetos despojados (enemigos, cofres…): a precio de subasta o, si no, de vendedor
		local v = (not ns.Prices.BindsOnPickup(id) and p) or A.SellPrice(id) or 0
		A.Add("loot_item", v * n, { item = id, n = n })
	end
end

-- Precio de venta al vendedor de un objeto
function A.SellPrice(id)
	local v = ns.Prices.SellToVendor(id)
	if v then return v end
	local s = select(11, ns.SafeCall(C_Item and C_Item.GetItemInfo or GetItemInfo, id))
	return (type(s) == "number" and s > 0) and s or nil
end

-------------------------------------------------------------------------------
-- Oro: compras y ventas (según lo que tengas abierto), depósitos e intercambios
-------------------------------------------------------------------------------
local lastMoney
local lastBuy                    -- { kind, item, at } de la última compra lanzada
local lastPost = 0
local lastVendorItem, lastVendorAt = nil, 0
local tradeOpen, tradeGive, tradeGet = false, 0, 0
local tradeEnchants = 0           -- encantamientos lanzados con el comercio abierto (encantar por dinero)
local lootOpen, lootClosedAt = false, 0
local pendingJunk = 0             -- valor de la chatarra que acabas de vender (a la espera del oro)

-- Oro ganado y gastado desde que tienes el addon (si el juego no da sus estadísticas)
local function life(d)
	local c = ns.Char()
	c.life = c.life or { gain = 0, spend = 0, since = now() }
	if d > 0 then c.life.gain = c.life.gain + d elseif d < 0 then c.life.spend = c.life.spend - d end
	-- también por días, para el periodo elegido (hoy, 7 y 30 días)
	local t = now()
	local key = date and date("%Y-%m-%d", t) or "0"
	c.goldDays = c.goldDays or {}
	local b = c.goldDays[key]
	if not b then
		local dt = date and date("*t", t)
		b = { t = dt and (t - (dt.hour * 3600 + dt.min * 60 + dt.sec)) or t, gain = 0, spend = 0 }
		c.goldDays[key] = b
	end
	if d > 0 then b.gain = b.gain + d elseif d < 0 then b.spend = b.spend - d end
end

-- Oro ganado y gastado en un periodo (por días; FOREVER = toda la vida)
function A.GoldIn(period)
	if period == "FOREVER" then return A.Lifetime() end
	local since, gain, spend = A.Since(period), 0, 0
	for _, b in pairs(ns.Char().goldDays or {}) do
		if b.t + DAY > since then gain, spend = gain + b.gain, spend + b.spend end
	end
	return gain, spend, false
end
A.LifeAdd = life

function A.OnMoney()
	local m = ns.SafeCall(GetMoney) or 0
	if not lastMoney then lastMoney = m return end
	local d = m - lastMoney
	lastMoney = m
	if d == 0 or tradeOpen then return end
	life(d)
	local t = GetTime and GetTime() or 0
	if d > 0 and (lootOpen or t - lootClosedAt < 1.5) then
		A.Add("loot_money", d)
		return
	end
	if ns.Prices.IsAHOpen() then
		if d < 0 then
			if t - lastPost < 4 then A.Add("deposit", -d)
			elseif lastBuy and t - lastBuy.at < 20 then A.Add(lastBuy.kind, -d, { item = lastBuy.item, n = lastBuy.n })
			else A.Add("buy_ah", -d) end
		end
	elseif ns.Shopping and ns.Shopping.MerchantOpen and ns.Shopping.MerchantOpen() then
		if d < 0 then
			if t - lastVendorAt < 4 then A.Add("vendor_buy", -d, { item = lastVendorItem, mat = lastVendorItem and isReagent(lastVendorItem) or false }) end
		else
			local junk = math.min(d, pendingJunk)
			pendingJunk = math.max(0, pendingJunk - junk)
			if junk > 0 then A.Add("junk_sale", junk) end
			if d - junk > 0 then A.Add("vendor_sale", d - junk) end
		end
	end
end

-- Chatarra (objetos grises) vendida: se anota su valor al venderla, antes de que llegue el oro
local function junkAt(bag, slot)
	local info = C_Container and C_Container.GetContainerItemInfo and ns.SafeCall(C_Container.GetContainerItemInfo, bag, slot)
	if type(info) ~= "table" then return 0 end
	local q, id = ns.Plain(info.quality), ns.Plain(info.itemID)
	if q ~= 0 or not id then return 0 end
	return (A.SellPrice(id) or 0) * (ns.Plain(info.stackCount) or 1)
end
A.JunkAt = junkAt
function A.OnSellSlot(bag, slot)
	if ns.Shopping and ns.Shopping.MerchantOpen and ns.Shopping.MerchantOpen() then
		pendingJunk = pendingJunk + junkAt(bag, slot)
	end
end
function A.OnSellAllJunk()
	local total = 0
	for bag = 0, 5 do
		local n = C_Container and C_Container.GetContainerNumSlots and ns.SafeCall(C_Container.GetContainerNumSlots, bag) or 0
		for slot = 1, n do total = total + junkAt(bag, slot) end
	end
	pendingJunk = pendingJunk + total
end

-- Desencantar: qué objeto se rompe (lo que desaparece de las bolsas)
local deSnap
local function bagCounts()
	local out = {}
	for bag = 0, 5 do
		local n = C_Container and C_Container.GetContainerNumSlots and ns.SafeCall(C_Container.GetContainerNumSlots, bag) or 0
		for slot = 1, n do
			local info = ns.SafeCall(C_Container.GetContainerItemInfo, bag, slot)
			local id = type(info) == "table" and ns.Plain(info.itemID)
			if id then out[id] = (out[id] or 0) + (ns.Plain(info.stackCount) or 1) end
		end
	end
	return out
end
A.BagCounts = bagCounts
function A.OnDEStart() deSnap = bagCounts() end
-- (pruebas) olvida el botín y el desencantar en curso
function A.ResetLootState() deUntil, lootOpen, lootClosedAt, pendingJunk = 0, false, -10, 0 end
function A.OnDEDone(entry)
	if not deSnap or not entry then return end
	local now2 = bagCounts()
	for id, n in pairs(deSnap) do
		if (now2[id] or 0) < n and not (ns.db.deMatIds and ns.db.deMatIds[id]) then
			entry.item = id
			entry.iv = (not ns.Prices.BindsOnPickup(id) and ahPrice(id)) or A.SellPrice(id) or 0
			deSrc = id
			for _, me in ipairs(pendMats) do me.src = id end
			pendMats = {}
			break
		end
	end
	deSnap = nil
	if A.IsShown() then A.Refresh() end
end

-- Avisos de venta de la subasta en el correo (cada uno una vez)
function A.ScanInvoices()
	if not GetInboxNumItems or not GetInboxInvoiceInfo then return end
	local c = ns.Char()
	c.ledgerSeen = c.ledgerSeen or {}
	local n = ns.SafeCall(GetInboxNumItems) or 0
	for i = 1, n do
		local itype, name, buyer, bid, _, deposit, cut = ns.SafeCall(GetInboxInvoiceInfo, i)
		if itype == "seller" and bid then
			local _, _, _, subject, _, _, daysLeft = ns.SafeCall(GetInboxHeaderInfo, i)
			local key = table.concat({ tostring(name), tostring(buyer), tostring(bid), tostring(math.floor((daysLeft or 0) * 24)) }, "|")
			if not c.ledgerSeen[key] then
				c.ledgerSeen[key] = now()
				local deMat
				for id in pairs(ns.db.deMatIds or {}) do if W.ItemName(id) == name then deMat = true break end end
				A.Add("ah_sale", (bid or 0) - (cut or 0), { name = name, cut = cut or 0, bid = bid, deMat = deMat, item = A.ItemByName(name) })
			end
		end
	end
	local t0 = now() - KEEP - DAY
	for k, t in pairs(c.ledgerSeen) do if t < t0 then c.ledgerSeen[k] = nil end end
end

-- (1.21) objeto por su nombre: lo que pusiste en subasta o lo que el juego ya conoce
function A.ItemByName(name)
	if not name then return nil end
	local posts = ns.Char().ahPosts
	if posts and posts[name] and posts[name].id then return posts[name].id end
	local _, link = ns.SafeCall(GetItemInfo, name)
	return link and tonumber(tostring(link):match("item:(%d+)")) or nil
end

-- (1.21) tus subastas activas (al abrir la subasta): lo que tienes puesto y a cuánto
function A.ScanOwned()
	local AH = C_AuctionHouse
	if not AH or not AH.GetNumOwnedAuctions then return end
	local n = ns.SafeCall(AH.GetNumOwnedAuctions) or 0
	local list = {}
	for i = 1, n do
		local o = ns.SafeCall(AH.GetOwnedAuctionInfo, i)
		if o and o.itemKey then
			local status = ns.Plain(o.status)
			local q = ns.Plain(o.quantity) or 1
			local buy = ns.Plain(o.buyoutAmount) or 0
			list[#list + 1] = { id = ns.Plain(o.itemKey.itemID), n = q, v = buy * q, sold = status == 1 }
		end
	end
	local c = ns.Char()
	c.ahOwned, c.ahOwnedAt = list, now()
	if A.IsShown() then A.Refresh() end
end
function A.Owned() return ns.Char().ahOwned or {}, ns.Char().ahOwnedAt end

local function hookPurchases()
	if A.hooked then return end
	A.hooked = true
	local AH = C_AuctionHouse
	if AH and hooksecurefunc then
		local function commodity(itemID, qty)
			itemID = ns.Plain(itemID)
			lastBuy = { kind = (itemID and isReagent(itemID)) and "mat_ah" or "gear_ah", item = itemID, n = ns.Plain(qty), at = GetTime() }
		end
		for _, fn in ipairs({ "StartCommoditiesPurchase", "ConfirmCommoditiesPurchase" }) do
			if AH[fn] then pcall(hooksecurefunc, AH, fn, commodity) end
		end
		if AH.PlaceBid then pcall(hooksecurefunc, AH, "PlaceBid", function()
			-- (1.21) el banco ya buscó qué subasta es (objeto y cantidad)
			local b = ns.lastAHBid
			if b and GetTime() - (b.at or 0) < 2 then
				lastBuy = { kind = (b.id and isReagent(b.id)) and "mat_ah" or "gear_ah", item = b.id, n = b.n, at = GetTime() }
			else
				lastBuy = { kind = "gear_ah", at = GetTime() }
			end
		end) end
		-- (1.21) lo que pones en subasta: objeto, cantidad y precio
		local function itemOf(loc) return loc and ns.Plain(ns.SafeCall(C_Item and C_Item.GetItemID, loc)) end
		if AH.PostItem then pcall(hooksecurefunc, AH, "PostItem", function(loc, _, qty, _, buyout)
			lastPost = GetTime()
			local id = itemOf(loc)
			qty, buyout = ns.Plain(qty) or 1, ns.Plain(buyout) or 0
			if id then A.Add("ah_post", 0, { item = id, n = qty, list = buyout }) end
		end) end
		if AH.PostCommodity then pcall(hooksecurefunc, AH, "PostCommodity", function(loc, _, qty, unit)
			lastPost = GetTime()
			local id = itemOf(loc)
			qty, unit = ns.Plain(qty) or 1, ns.Plain(unit) or 0
			if id then A.Add("ah_post", 0, { item = id, n = qty, list = unit * qty }) end
		end) end
	end
	if hooksecurefunc and C_Container and C_Container.UseContainerItem then
		pcall(hooksecurefunc, C_Container, "UseContainerItem", function(bag, slot) A.OnSellSlot(bag, slot) end)
	end
	if hooksecurefunc and C_MerchantFrame and C_MerchantFrame.SellAllJunkItems then
		pcall(hooksecurefunc, C_MerchantFrame, "SellAllJunkItems", function() A.OnSellAllJunk() end)
	end
	if hooksecurefunc and BuyMerchantItem then
		pcall(hooksecurefunc, "BuyMerchantItem", function(index)
			lastVendorItem = ns.SafeCall(GetMerchantItemID, index)
			lastVendorAt = GetTime()
		end)
	end
end
A.HookPurchases = hookPurchases

-------------------------------------------------------------------------------
-- Eventos
-------------------------------------------------------------------------------
local ev = CreateFrame("Frame")
A.eventFrame = ev
for _, e in ipairs({ "OWNED_AUCTIONS_UPDATED", "AUCTION_HOUSE_SHOW", "PLAYER_MONEY", "CHAT_MSG_LOOT", "MAIL_INBOX_UPDATE", "TRADE_SHOW", "TRADE_CLOSED",
	"TRADE_MONEY_CHANGED", "TRADE_ACCEPT_UPDATE", "UI_INFO_MESSAGE", "LOOT_OPENED", "LOOT_CLOSED" }) do pcall(ev.RegisterEvent, ev, e) end
pcall(ev.RegisterUnitEvent, ev, "UNIT_SPELLCAST_SUCCEEDED", "player")
pcall(ev.RegisterUnitEvent, ev, "UNIT_SPELLCAST_START", "player")
ev:SetScript("OnEvent", function(_, e, a1, a2, a3)
	if e == "OWNED_AUCTIONS_UPDATED" then A.ScanOwned() return end
	if e == "AUCTION_HOUSE_SHOW" then
		-- pedir tus subastas (llegan con OWNED_AUCTIONS_UPDATED)
		if C_AuctionHouse and C_AuctionHouse.QueryOwnedAuctions and C_Timer then
			C_Timer.After(1, function() ns.SafeCall(C_AuctionHouse.QueryOwnedAuctions, {}) end)
		end
		return
	end
	if e == "UNIT_SPELLCAST_START" then
		if ns.Plain(a3) == DISENCHANT then A.OnDEStart() end
	elseif e == "UNIT_SPELLCAST_SUCCEEDED" then
		local spell = ns.Plain(a3)
		if spell == DISENCHANT then
			deUntil = (GetTime and GetTime() or 0) + 5
			deSrc, pendMats = nil, {}
			local entry = A.Add("de", 0, { n = 1 })
			if C_Timer then C_Timer.After(0.6, function() A.OnDEDone(entry) end) else A.OnDEDone(entry) end
		elseif spell and ns.SpellSkill[spell] then
			local entry = A.OnCraft(spell)
			-- encantar con el comercio abierto: es un encantamiento para otro jugador
			if tradeOpen and ns.SpellSkill[spell] == 333 then
				tradeEnchants = tradeEnchants + 1
				if entry then entry.service = true end
			end
		end
	elseif e == "LOOT_OPENED" then lootOpen = true
	elseif e == "LOOT_CLOSED" then lootOpen, lootClosedAt = false, GetTime and GetTime() or 0
	elseif e == "PLAYER_MONEY" then A.OnMoney()
	elseif e == "CHAT_MSG_LOOT" then A.OnLoot(ns.Plain(a1))
	elseif e == "MAIL_INBOX_UPDATE" then A.ScanInvoices()
	elseif e == "TRADE_SHOW" then tradeOpen, tradeGive, tradeGet, tradeEnchants = true, 0, 0, 0
	elseif e == "TRADE_MONEY_CHANGED" or e == "TRADE_ACCEPT_UPDATE" then
		tradeGive = ns.SafeCall(GetPlayerTradeMoney) or tradeGive
		tradeGet = ns.SafeCall(GetTargetTradeMoney) or tradeGet
	elseif e == "UI_INFO_MESSAGE" then
		local msg = a2 or a1
		if tradeOpen and ERR_TRADE_COMPLETE and msg == ERR_TRADE_COMPLETE then
			if (tradeGet or 0) > 0 then A.Add("trade_in", tradeGet, { service = tradeEnchants > 0 and "enchant" or nil }) end
			if (tradeGive or 0) > 0 then A.Add("trade_out", tradeGive) end
			life((tradeGet or 0) - (tradeGive or 0))
			tradeGive, tradeGet, tradeEnchants = 0, 0, 0
		end
	elseif e == "TRADE_CLOSED" then
		tradeOpen = false
		lastMoney = ns.SafeCall(GetMoney) or lastMoney
	end
end)
ns.On("LOGIN", function() lastMoney = ns.SafeCall(GetMoney) hookPurchases() A.Prune() end)

-------------------------------------------------------------------------------
-- Resúmenes de un periodo (HOY desde medianoche, WEEK, MONTH)
-------------------------------------------------------------------------------
function A.Since(period)
	local t = now()
	if period == "TODAY" then
		local d = date and date("*t", t)
		if d then return t - (d.hour * 3600 + d.min * 60 + d.sec) end
		return t - DAY
	elseif period == "MONTH" then return t - 30 * DAY
	elseif period == "FOREVER" then return 0 end
	return t - 7 * DAY
end

-- Todas las entradas de un periodo (con FOREVER, también los resúmenes por mes de lo antiguo)
function A.Entries(period)
	local t0, out = A.Since(period), {}
	if period == "FOREVER" then for _, e in pairs(archive()) do out[#out + 1] = e end end
	for _, e in ipairs(ledger()) do if e.t >= t0 then out[#out + 1] = e end end
	return out
end

-- Oro ganado y gastado en toda la vida del personaje: estadísticas del juego si las hay; si no, lo que
-- ha contado el addon desde que lo tienes. Devuelve ganado, gastado y si viene del juego.
local function statMoney(id)
	if not GetStatistic then return nil end
	local s = ns.SafeCall(GetStatistic, id)
	if type(s) ~= "string" or s == "" or s == "--" then return nil end
	local g = tonumber(s:match("(%d+)%s*|TInterface\\MoneyFrame\\UI%-GoldIcon")) or 0
	local sv = tonumber(s:match("(%d+)%s*|TInterface\\MoneyFrame\\UI%-SilverIcon")) or 0
	local cp = tonumber(s:match("(%d+)%s*|TInterface\\MoneyFrame\\UI%-CopperIcon")) or 0
	if g + sv + cp == 0 then return tonumber(s:match("^%s*(%d+)%s*$")) end
	return g * 10000 + sv * 100 + cp
end
A.StatMoney = statMoney
function A.Lifetime()
	local earned = statMoney(328)              -- «Oro total conseguido»
	if earned and earned > 0 then
		local cur = ns.SafeCall(GetMoney) or 0
		return earned, math.max(0, earned - cur), true
	end
	local c = ns.Char()
	local l = c.life or { gain = 0, spend = 0 }
	return l.gain or 0, l.spend or 0, false, l.since
end

function A.Summary(period)
	local s = { crafted = 0, craftValue = 0, matAH = 0, matVendor = 0, gainN = 0, gain = 0, lossN = 0, loss = 0,
		tradeN = 0, trade = 0, ahN = 0, ahSales = 0, ahCut = 0, deN = 0, deValue = 0, gearAH = 0, gather = 0, gatherN = 0,
		items = {}, lootMoney = 0, lootMoneyN = 0, lootItems = 0, lootN = 0, junk = 0, junkN = 0, vendorSale = 0,
		deItemValue = 0, deMatN = 0, deMatAH = 0, deMatAHN = 0, services = 0, serviceGold = 0, serviceCost = 0,
		income = 0, expense = 0, loot = {}, gathered = {}, deMats = {}, deBroken = {}, bySkill = {} }
	local function skillOf(e) return e.skill or (e.spell and ns.SpellSkill[e.spell]) end
	local function prof(sk)
		local b = s.bySkill[sk]
		if not b then b = { n = 0, value = 0, cost = 0, gain = 0, loss = 0, gather = 0, extra = 0 } s.bySkill[sk] = b end
		return b
	end
	local function addItem(t, e)
		if not e.item then return end
		local it = t[e.item] or { item = e.item, n = 0, value = 0 }
		it.n, it.value = it.n + (e.n or 1), it.value + (e.v or 0)
		t[e.item] = it
	end
	for _, e in ipairs(A.Entries(period)) do
		local k, cnt = e.k, e.cnt or 1
		if INCOME[k] then s.income = s.income + e.v elseif EXPENSE[k] then s.expense = s.expense + e.v end
		if k == "craft" then
			s.crafted = s.crafted + (e.n or 1)
			s.craftValue = s.craftValue + e.v
			local g, gn, l, ln = 0, 0, 0, 0
			if e.agg then g, gn, l, ln = e.gain, e.gainN, e.loss, e.lossN
			elseif e.profit then
				if e.profit >= 0 then g, gn = e.profit, 1 else l, ln = -e.profit, 1 end
			end
			s.gain, s.gainN, s.loss, s.lossN = s.gain + g, s.gainN + gn, s.loss + l, s.lossN + ln
			local sk = skillOf(e)
			if sk then
				local b = prof(sk)
				b.n, b.value, b.cost, b.gain, b.loss = b.n + (e.n or 1), b.value + e.v, b.cost + (e.cost or 0), b.gain + g, b.loss + l
			end
			if e.service then s.serviceCost = s.serviceCost + (e.cost or 0) end
			local key = e.item or e.spell
			if key then
				local it = s.items[key] or { item = e.item, spell = e.spell, n = 0, value = 0, cost = 0 }
				it.n, it.value, it.cost = it.n + (e.n or 1), it.value + e.v, it.cost + (e.cost or 0)
				s.items[key] = it
			end
		elseif k == "mat_ah" then s.matAH = s.matAH + e.v
		elseif k == "vendor_buy" then if e.mat ~= false then s.matVendor = s.matVendor + e.v end
		elseif k == "gear_ah" then s.gearAH = s.gearAH + e.v
		elseif k == "deposit" then s.lossN = s.lossN + cnt s.loss = s.loss + e.v
		elseif k == "trade_in" then
			s.tradeN = s.tradeN + cnt s.trade = s.trade + e.v
			if e.service then s.services = s.services + cnt s.serviceGold = s.serviceGold + e.v prof(333).extra = prof(333).extra + e.v end
		elseif k == "trade_out" then s.tradeN = s.tradeN + cnt s.trade = s.trade - e.v
		elseif k == "ah_sale" then
			s.ahN = s.ahN + cnt s.ahSales = s.ahSales + e.v s.ahCut = s.ahCut + (e.cut or 0)
			if e.deMat then s.deMatAHN = s.deMatAHN + cnt s.deMatAH = s.deMatAH + e.v prof(333).extra = prof(333).extra + e.v end
		elseif k == "vendor_sale" then s.vendorSale = s.vendorSale + e.v
		elseif k == "de" then
			s.deN = s.deN + cnt
			s.deItemValue = s.deItemValue + (e.iv or 0)
			if e.item and not e.agg then s.deBroken[#s.deBroken + 1] = e end
		elseif k == "de_mat" then
			s.deValue = s.deValue + e.v s.deMatN = s.deMatN + (e.n or 1)
			addItem(s.deMats, e)
		elseif k == "gather" then
			s.gather = s.gather + e.v s.gatherN = s.gatherN + (e.n or 1)
			addItem(s.gathered, e)
			local sk = e.skill or (ns.Gather and e.item and ns.Gather.SkillFor(e.item))
			if sk then prof(sk).gather = prof(sk).gather + e.v end
		elseif k == "loot_money" then s.lootMoney = s.lootMoney + e.v s.lootMoneyN = s.lootMoneyN + cnt
		elseif k == "loot_item" then s.lootItems = s.lootItems + e.v s.lootN = s.lootN + (e.n or 1) addItem(s.loot, e)
		elseif k == "junk_sale" then s.junk = s.junk + e.v s.junkN = s.junkN + cnt
		end
	end
	s.invest = s.matAH + s.matVendor
	s.deBalance = s.deValue - s.gearAH
	s.deGold = s.deMatAH + s.serviceGold - s.gearAH        -- oro de verdad que ha dejado desencantar
	s.farmGold = s.lootMoney + s.junk                       -- oro directo del farmeo
	s.farmValue = s.lootItems + s.gather                    -- valor de lo despojado y recolectado
	local list = {}
	for _, it in pairs(s.items) do it.profit = it.value - it.cost list[#list + 1] = it end
	table.sort(list, function(x, y) return math.abs(x.profit) > math.abs(y.profit) end)
	s.top = list
	local function sorted(t)
		local o = {}
		for _, it in pairs(t) do o[#o + 1] = it end
		table.sort(o, function(x, y) return x.value > y.value end)
		return o
	end
	s.lootTop, s.gatherTop, s.deMatTop = sorted(s.loot), sorted(s.gathered), sorted(s.deMats)
	table.sort(s.deBroken, function(x, y) return x.t > y.t end)
	return s
end

-- Puntos del gráfico: dinero que entra − sale, acumulado desde 0 al empezar el periodo
-- (HOY por horas; 7 y 30 días por días; FOREVER en 30 tramos desde el primer movimiento)
function A.Series(period)
	local t0 = A.Since(period)
	local step = period == "TODAY" and 3600 or DAY
	local n = period == "TODAY" and 24 or ((period == "MONTH" or period == "FOREVER") and 30 or 7)
	local entries = A.Entries(period)
	if period == "FOREVER" then
		local first = now()
		for _, e in ipairs(entries) do first = math.min(first, e.t) end
		t0 = math.min(first, now() - 30 * DAY)
		step = math.max(DAY, (now() - t0) / n)
	end
	local buckets = {}
	for i = 1, n do buckets[i] = 0 end
	for _, e in ipairs(entries) do
		if e.t >= t0 then
			local i = math.max(1, math.min(n, math.floor((e.t - t0) / step) + 1))
			if INCOME[e.k] then buckets[i] = buckets[i] + e.v elseif EXPENSE[e.k] then buckets[i] = buckets[i] - e.v end
		end
	end
	local pts, acc = { 0 }, 0
	for i = 1, n do acc = acc + buckets[i] pts[#pts + 1] = acc end
	return pts
end

-------------------------------------------------------------------------------
-- Interfaz
-------------------------------------------------------------------------------
local ui
local MUTED = { 0.58, 0.62, 0.7 }
local CARDS = {
	{ key = "crafted", icon = "Interface\\ICONS\\Trade_BlackSmithing", color = { 0.36, 0.63, 1 } },
	{ key = "invest", icon = "Interface\\ICONS\\INV_Misc_Bag_10", color = { 1, 0.42, 0.35 } },
	{ key = "gain", icon = "Interface\\ICONS\\INV_Misc_Coin_02", color = { 0.3, 0.82, 0.48 } },
	{ key = "loss", icon = "Interface\\ICONS\\INV_Misc_Coin_04", color = { 1, 0.42, 0.35 } },
	{ key = "trade", icon = "Interface\\ICONS\\INV_Letter_15", color = { 0.95, 0.78, 0.25 } },
	{ key = "ah", icon = "Interface\\ICONS\\INV_Misc_Coin_01", color = { 0.3, 0.82, 0.48 } },
}

local function card(parent)
	local c = CreateFrame("Frame", nil, parent, "BackdropTemplate")
	W.Backdrop(c, "inset")
	c.top = c:CreateTexture(nil, "ARTWORK")
	c.top:SetTexture(W.WHITE)
	c.top:SetHeight(2)
	c.top:SetPoint("TOPLEFT", 6, -1)
	c.top:SetPoint("TOPRIGHT", -6, -1)
	c.title = W.Text(c, 11, MUTED[1], MUTED[2], MUTED[3])
	c.title:SetPoint("TOPLEFT", 12, -10)
	return c
end

local function statCard(parent, def)
	local c = card(parent)
	c.icon = c:CreateTexture(nil, "ARTWORK")
	c.icon:SetSize(18, 18)
	c.icon:SetPoint("TOPLEFT", 12, -10)
	c.icon:SetTexture(def.icon)
	c.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	c.title:ClearAllPoints()
	c.title:SetPoint("LEFT", c.icon, "RIGHT", 8, 0)
	c.title:SetTextColor(0.94, 0.95, 0.97)
	c.sub = W.Text(c, 10, MUTED[1], MUTED[2], MUTED[3])
	c.sub:SetPoint("TOPLEFT", c.icon, "BOTTOMLEFT", 0, -7)
	c.sub:SetPoint("RIGHT", -12, 0)
	c.count = W.Text(c, 11, MUTED[1], MUTED[2], MUTED[3])
	c.count:SetPoint("BOTTOMLEFT", 12, 11)
	c.value = W.Text(c, 15)
	c.value:SetPoint("BOTTOMRIGHT", -12, 10)
	c.value:SetJustifyH("RIGHT")
	c.top:SetVertexColor(def.color[1], def.color[2], def.color[3], 0.9)
	return c
end

local function listRow(parent)
	local r = CreateFrame("Frame", nil, parent)
	r:SetHeight(18)
	r.icon = r:CreateTexture(nil, "ARTWORK")
	r.icon:SetSize(14, 14)
	r.icon:SetPoint("LEFT")
	r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	r.name = W.Text(r, 11)
	r.name:SetPoint("LEFT", r.icon, "RIGHT", 6, 0)
	r.val = W.Text(r, 11)
	r.val:SetPoint("RIGHT")
	r.val:SetJustifyH("RIGHT")
	r.name:SetPoint("RIGHT", r.val, "LEFT", -6, 0)
	return r
end

local function money(v, signed)
	return ns.Coins(math.floor((v or 0) + 0.5), signed, true)
end
local function colored(v)
	if v > 0 then return "|cff4cd17a+" .. money(v) .. "|r" elseif v < 0 then return "|cffff6b5a−" .. money(-v) .. "|r" end
	return money(0)
end

local FOOT = 30   -- alto de la línea del oro de toda la vida
local function build(parent, top)
	ui = CreateFrame("Frame", nil, parent)
	ui:SetPoint("TOPLEFT", 16, top)
	ui:SetPoint("BOTTOMRIGHT", -16, 40)
	-- el resumen de siempre; las otras secciones (Farmeo, Desencantar, Profesiones) van aparte
	ui.sv = CreateFrame("Frame", nil, ui)
	ui.sv:SetPoint("TOPLEFT")
	ui.sv:SetPoint("BOTTOMRIGHT", 0, FOOT)
	local SV = ui.sv
	ui.cards = {}
	for i, def in ipairs(CARDS) do ui.cards[i] = statCard(SV, def) end
	ui.mats = card(SV)
	ui.mats.rows = {}
	ui.mats.total = W.Text(ui.mats, 11)
	ui.mats.total:SetPoint("BOTTOMRIGHT", -12, 10)
	ui.mats.totalLab = W.Text(ui.mats, 10, MUTED[1], MUTED[2], MUTED[3])
	ui.mats.totalLab:SetPoint("BOTTOMLEFT", 12, 11)
	ui.mats.line = ui.mats:CreateTexture(nil, "ARTWORK")
	ui.mats.line:SetTexture(W.WHITE)
	ui.mats.line:SetHeight(1)
	ui.mats.line:SetPoint("BOTTOMLEFT", 12, 30)
	ui.mats.line:SetPoint("BOTTOMRIGHT", -12, 30)
	ui.mats.line:SetVertexColor(1, 1, 1, 0.1)
	ui.top = card(SV)
	ui.top.rows = {}
	ui.top.empty = W.Text(ui.top, 11, MUTED[1], MUTED[2], MUTED[3])
	ui.top.empty:SetPoint("TOPLEFT", 12, -34)
	ui.top.empty:SetText(L.ACC_TOP_EMPTY)
	ui.chart = card(SV)
	ui.chart.net = W.Text(ui.chart, 13)
	ui.chart.net:SetPoint("LEFT", ui.chart.title, "RIGHT", 10, 0)
	ui.chart.note = W.Text(ui.chart, 10, MUTED[1], MUTED[2], MUTED[3])
	ui.chart.note:SetPoint("TOPRIGHT", -12, -10)
	ui.chart.note:SetText(L.ACC_CHART_NOTE)
	ui.chart.plot = CreateFrame("Frame", nil, ui.chart)
	ui.chart.plot:SetPoint("TOPLEFT", 16, -38)
	ui.chart.plot:SetPoint("BOTTOMRIGHT", -16, 16)
	ui.chart.lines = {}
	ui.chart.zero = ui.chart.plot:CreateTexture(nil, "ARTWORK")
	ui.chart.zero:SetTexture(W.WHITE)
	ui.chart.zero:SetHeight(1)
	ui.chart.maxLab = W.Text(ui.chart.plot, 10, MUTED[1], MUTED[2], MUTED[3])
	ui.chart.zeroLab = W.Text(ui.chart.plot, 10, MUTED[1], MUTED[2], MUTED[3])
	ui.de = card(SV)
	ui.de.lines = {}
	for i = 1, 4 do
		local r = listRow(ui.de)
		r.icon:Hide()
		r.name:ClearAllPoints()
		r.name:SetPoint("LEFT")
		r.name:SetPoint("RIGHT", r.val, "LEFT", -6, 0)
		ui.de.lines[i] = r
	end
	ui.periods = W.Chips(parent, {
		{ value = "TODAY", label = L.ACC_TODAY },
		{ value = "WEEK", label = L.ACC_WEEK },
		{ value = "MONTH", label = L.ACC_MONTH },
		{ value = "FOREVER", label = "FOREVER", tip = L.ACC_FOREVER_TIP },
	}, function() return ns.P.general.accPeriod or "WEEK" end, function(v) ns.P.general.accPeriod = v A.Refresh() end)
	ui.sections = W.Chips(parent, {
		{ value = "SUMMARY", label = L.ACC_V_SUMMARY },
		{ value = "FARM", label = L.ACC_V_FARM },
		{ value = "DE", label = L.ACC_V_DE },
		{ value = "PROFS", label = L.ACC_V_PROFS },
		{ value = "AH", label = L.ACC_V_AH },
	}, function() return ns.P.general.accView or "SUMMARY" end, function(v) ns.P.general.accView = v A.Refresh() end)
	-- abajo del todo: el oro de toda la vida del personaje
	ui.foot = CreateFrame("Frame", nil, ui)
	ui.foot:SetPoint("BOTTOMLEFT")
	ui.foot:SetPoint("BOTTOMRIGHT")
	ui.foot:SetHeight(FOOT - 6)
	ui.foot.text = W.Text(ui.foot, 12)
	ui.foot.text:SetPoint("CENTER")
	ui.foot.text:SetJustifyH("CENTER")
	ui.foot:EnableMouse(true)
	ui.foot:SetScript("OnEnter", function(self)
		if not self.tip then return end
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:SetText(self.tip, 1, 1, 1, 1, true)
		GameTooltip:Show()
	end)
	ui.foot:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

local function layout()
	local w, h = ui.sv:GetWidth(), ui.sv:GetHeight()
	if not w or w <= 0 then w = 868 end
	if not h or h <= 0 then h = 446 end
	local gap = 10
	local cw = (w - 2 * gap) / 3
	local chH = 82
	for i, c in ipairs(ui.cards) do
		c:ClearAllPoints()
		c:SetPoint("TOPLEFT", ((i - 1) % 3) * (cw + gap), -math.floor((i - 1) / 3) * (chH + gap))
		c:SetSize(cw, chH)
	end
	local y2 = -(2 * chH + 2 * gap)
	local midH = 146
	ui.mats:ClearAllPoints()
	ui.mats:SetPoint("TOPLEFT", 0, y2)
	ui.mats:SetSize(math.floor((w - gap) * 0.4), midH)
	ui.top:ClearAllPoints()
	ui.top:SetPoint("TOPLEFT", ui.mats, "TOPRIGHT", gap, 0)
	ui.top:SetPoint("RIGHT", ui.sv, "RIGHT", 0, 0)
	ui.top:SetHeight(midH)
	-- el gráfico: tres cuartos del ancho; el cuarto que queda, Desencantar
	local chartW = math.floor((w - gap) * 0.75)
	ui.chart:ClearAllPoints()
	ui.chart:SetPoint("TOPLEFT", 0, y2 - midH - gap)
	ui.chart:SetPoint("BOTTOMLEFT", 0, 0)
	ui.chart:SetWidth(chartW)
	ui.de:ClearAllPoints()
	ui.de:SetPoint("TOPLEFT", ui.chart, "TOPRIGHT", gap, 0)
	ui.de:SetPoint("BOTTOMRIGHT", ui.sv, "BOTTOMRIGHT", 0, 0)
end

local function drawChart(pts)
	local ch = ui.chart
	local p = ch.plot
	local pw, ph = p:GetWidth(), p:GetHeight()
	if not pw or pw <= 0 then pw = 600 end
	if not ph or ph <= 0 then ph = 160 end
	local mx, mn = 0, 0
	for _, v in ipairs(pts) do mx = math.max(mx, v) mn = math.min(mn, v) end
	if mx == mn then mx = mn + 1 end
	local function y(v) return (v - mn) / (mx - mn) * (ph - 14) + 4 end
	local sx = pw / math.max(1, #pts - 1)
	for i = 1, #pts - 1 do
		local l = ch.lines[i]
		if not l then
			l = p.CreateLine and p:CreateLine(nil, "ARTWORK") or p:CreateTexture(nil, "ARTWORK")
			if l.SetThickness then l:SetThickness(1.6) end
			if l.SetColorTexture then l:SetColorTexture(1, 1, 1, 1) else l:SetTexture(W.WHITE) end
			ch.lines[i] = l
		end
		if l.SetStartPoint then
			l:SetStartPoint("BOTTOMLEFT", p, (i - 1) * sx, y(pts[i]))
			l:SetEndPoint("BOTTOMLEFT", p, i * sx, y(pts[i + 1]))
		end
		if pts[i + 1] >= 0 then l:SetVertexColor(0.3, 0.82, 0.48, 1) else l:SetVertexColor(1, 0.42, 0.35, 1) end
		l:Show()
	end
	for i = #pts, #ch.lines do ch.lines[i]:Hide() end
	ch.zero:ClearAllPoints()
	ch.zero:SetPoint("BOTTOMLEFT", p, "BOTTOMLEFT", 0, y(0))
	ch.zero:SetPoint("BOTTOMRIGHT", p, "BOTTOMLEFT", pw, y(0))
	ch.zero:SetVertexColor(1, 1, 1, 0.18)
	ch.maxLab:ClearAllPoints()
	ch.maxLab:SetPoint("TOPRIGHT", p, "TOPRIGHT", 0, 0)
	ch.maxLab:SetText(money(mx))
	ch.zeroLab:ClearAllPoints()
	ch.zeroLab:SetPoint("BOTTOMRIGHT", p, "BOTTOMLEFT", pw, y(0) + 2)
	ch.zeroLab:SetText("0")
	local last = pts[#pts] or 0
	ch.net:SetText(colored(last))
end

function A.Refresh()
	if not ui or not ui:IsShown() then return end
	layout()
	local period = ns.P.general.accPeriod or "WEEK"
	local s = A.Summary(period)
	A.RefreshFooter()
	ui.periods:Refresh()
	ui.sections:Refresh()
	local view = ns.P.general.accView or "SUMMARY"
	if not A.Views[view] then view = "SUMMARY" end
	ui.sv:SetShown(view == "SUMMARY")
	for k, vw in pairs(A.Views) do
		if k ~= view and vw.frame then vw.frame:Hide() end
	end
	if view ~= "SUMMARY" then
		local vw = A.Views[view]
		if not vw.frame then vw.frame = vw.build() end
		vw.frame:Show()
		vw.refresh(vw.frame, s)
		return
	end
	for _, c in ipairs(ui.cards) do W.Backdrop(c, "inset") end
	for _, c in ipairs({ ui.mats, ui.top, ui.chart, ui.de }) do W.Backdrop(c, "inset") end
	local C = ui.cards
	C[1].title:SetText(L.ACC_C_CRAFTED) C[1].sub:SetText(L.ACC_C_CRAFTED_SUB)
	C[1].count:SetText(string.format(L.ACC_N_ITEMS, s.crafted)) C[1].value:SetText(money(s.craftValue))
	C[2].title:SetText(L.ACC_C_INVEST)
	C[2].sub:SetText(string.format(L.ACC_C_INVEST_SUB, money(s.matAH), money(s.matVendor)))
	C[2].count:SetText("") C[2].value:SetText(colored(-s.invest))
	C[3].title:SetText(L.ACC_C_GAIN) C[3].sub:SetText(L.ACC_C_GAIN_SUB)
	C[3].count:SetText(string.format(L.ACC_N_CASES, s.gainN)) C[3].value:SetText(colored(s.gain))
	C[4].title:SetText(L.ACC_C_LOSS) C[4].sub:SetText(L.ACC_C_LOSS_SUB)
	C[4].count:SetText(string.format(L.ACC_N_CASES, s.lossN)) C[4].value:SetText(colored(-s.loss))
	C[5].title:SetText(L.ACC_C_TRADE) C[5].sub:SetText(L.ACC_C_TRADE_SUB)
	C[5].count:SetText(string.format(L.ACC_N_TRADES, s.tradeN)) C[5].value:SetText(colored(s.trade))
	C[6].title:SetText(L.ACC_C_AH) C[6].sub:SetText(string.format(L.ACC_C_AH_SUB, money(s.ahCut)))
	C[6].count:SetText(string.format(L.ACC_N_AUCTIONS, s.ahN)) C[6].value:SetText(colored(s.ahSales))
	-- materiales en posesión (bolsa, banco y buzón) a precio de subasta
	ui.mats.title:SetText(L.ACC_MATS)
	local mats = ns.Alts and ns.Alts.Materials(ns.Char()) or {}
	local rows, total = {}, 0
	for _, m in ipairs(mats) do
		local p = ahPrice(m.id)
		if p then total = total + p * m.total end
		rows[#rows + 1] = { m = m, v = p and p * m.total or nil }
	end
	table.sort(rows, function(a, b) return (a.v or 0) > (b.v or 0) end)
	for i = 1, 4 do
		local r = ui.mats.rows[i] or listRow(ui.mats)
		ui.mats.rows[i] = r
		local e = rows[i]
		r:ClearAllPoints()
		r:SetPoint("TOPLEFT", 12, -32 - (i - 1) * 21)
		r:SetPoint("RIGHT", ui.mats, "RIGHT", -12, 0)
		if e then
			r.icon:SetTexture(W.ItemIcon(e.m.id))
			r.name:SetText((W.ItemName(e.m.id) or ("#" .. e.m.id)) .. " ×" .. e.m.total)
			r.val:SetText(e.v and money(e.v) or (ns.MC() .. "?|r"))
			r:Show()
		else r:Hide() end
	end
	ui.mats.totalLab:SetText(L.ACC_MATS_TOTAL)
	ui.mats.total:SetText("|cfff2c641" .. money(total) .. "|r")
	-- lo más rentable del periodo
	ui.top.title:SetText(L.ACC_TOP)
	for i = 1, 5 do
		local r = ui.top.rows[i] or listRow(ui.top)
		ui.top.rows[i] = r
		local it = s.top[i]
		r:ClearAllPoints()
		r:SetPoint("TOPLEFT", 12, -32 - (i - 1) * 21)
		r:SetPoint("RIGHT", ui.top, "RIGHT", -12, 0)
		if it then
			r.icon:SetTexture(it.item and W.ItemIcon(it.item) or (it.spell and ns.Book.RecipeIcon(ns.GetRecipe(it.spell))))
			local nm = it.item and W.ItemName(it.item) or (it.spell and W.SpellName(it.spell)) or "?"
			local col = it.profit >= 0 and "|cff4cd17a" or "|cffff6b5a"
			r.name:SetText(col .. nm .. " ×" .. it.n .. "|r")
			r.val:SetText(colored(it.profit))
			r:Show()
		else r:Hide() end
	end
	ui.top.empty:SetShown(#s.top == 0)
	-- gráfico
	ui.chart.title:SetText(L.ACC_CHART)
	drawChart(A.Series(period))
	-- desencantar para vender
	ui.de.title:SetText(L.ACC_DE)
	local dl = ui.de.lines
	for i, r in ipairs(dl) do
		r:ClearAllPoints()
		r:SetPoint("TOPLEFT", 12, -34 - (i - 1) * 24)
		r:SetPoint("RIGHT", ui.de, "RIGHT", -12, 0)
	end
	dl[1].name:SetText(L.ACC_DE_N) dl[1].val:SetText(tostring(s.deN))
	dl[2].name:SetText(L.ACC_DE_MATS) dl[2].val:SetText(money(s.deValue))
	dl[3].name:SetText(L.ACC_DE_GEAR) dl[3].val:SetText(colored(-s.gearAH))
	dl[4].name:SetText(L.ACC_DE_BAL) dl[4].val:SetText(colored(s.deBalance))
	ui.periods:Refresh()
end

-------------------------------------------------------------------------------
-- Oro de toda la vida del personaje (abajo del todo, centrado)
-------------------------------------------------------------------------------
function A.RefreshFooter()
	if not ui then return end
	local period = ns.P.general.accPeriod or "WEEK"
	local gain, spend, fromGame, since = A.GoldIn(period)
	local forever = period == "FOREVER"
	ui.foot.text:SetText((forever and L.ACC_LIFE_GAIN or L.ACC_PER_GAIN) .. ": |cff4cd17a" .. money(gain) .. "|r        " ..
		(forever and L.ACC_LIFE_SPEND or L.ACC_PER_SPEND) .. ": |cffff6b5a" .. money(spend) .. "|r")
	if not forever then ui.foot.tip = L.ACC_PER_TIP
	elseif fromGame then ui.foot.tip = L.ACC_LIFE_GAME_TIP
	else ui.foot.tip = string.format(L.ACC_LIFE_ADDON_TIP, since and date and date("%d/%m/%Y", since) or "?") end
end

-------------------------------------------------------------------------------
-- Secciones: Farmeo, Desencantar y Profesiones
-------------------------------------------------------------------------------
local function viewFrame()
	local v = CreateFrame("Frame", nil, ui)
	v:SetPoint("TOPLEFT")
	v:SetPoint("BOTTOMRIGHT", 0, FOOT)
	return v
end
local function textLines(c, n, y0, step)
	c.lines = c.lines or {}
	for i = 1, n do
		local r = c.lines[i]
		if not r then
			r = listRow(c)
			r.icon:Hide()
			r.name:ClearAllPoints()
			r.name:SetPoint("LEFT")
			r.name:SetPoint("RIGHT", r.val, "LEFT", -6, 0)
			c.lines[i] = r
		end
		r:ClearAllPoints()
		r:SetPoint("TOPLEFT", 12, (y0 or -34) - (i - 1) * (step or 22))
		r:SetPoint("RIGHT", c, "RIGHT", -12, 0)
	end
	return c.lines
end
local function itemRows(c, list, max, valueText)
	c.rows = c.rows or {}
	local room = math.max(1, math.floor(((c:GetHeight() or 200) - 40) / 21))
	max = math.min(max, room)
	for i = 1, math.max(max, #c.rows) do
		local r = c.rows[i]
		if not r and i <= max then r = listRow(c) c.rows[i] = r end
		if r then
			local it = i <= max and list[i]
			r:ClearAllPoints()
			r:SetPoint("TOPLEFT", 12, -32 - (i - 1) * 21)
			r:SetPoint("RIGHT", c, "RIGHT", -12, 0)
			if it then
				r.icon:SetTexture(W.ItemIcon(it.item))
				r.name:SetText((W.ItemName(it.item) or ("#" .. it.item)) .. ((it.n or 1) > 1 and (" ×" .. it.n) or ""))
				r.val:SetText(valueText(it))
				r:Show()
			else r:Hide() end
		end
	end
	if c.empty then c.empty:SetShown(#list == 0) end
end
local function emptyText(c, text)
	c.empty = W.Text(c, 11, MUTED[1], MUTED[2], MUTED[3])
	c.empty:SetPoint("TOPLEFT", 12, -34)
	c.empty:SetPoint("RIGHT", -12, 0)
	c.empty:SetJustifyH("LEFT")
	c.empty:SetText(text)
end
-- cuatro fichas arriba y tres tarjetas debajo (anchos en proporción)
local function layout4(v, cards, cols, fr)
	local w = v:GetWidth() or 0
	if w <= 0 then w = 868 end
	local gap, chH = 10, 82
	local cw = (w - 3 * gap) / 4
	for i, c in ipairs(cards) do
		c:ClearAllPoints()
		c:SetPoint("TOPLEFT", (i - 1) * (cw + gap), 0)
		c:SetSize(cw, chH)
	end
	local x = 0
	for i, c in ipairs(cols) do
		c:ClearAllPoints()
		c:SetPoint("TOPLEFT", x, -(chH + gap))
		if i == #cols then c:SetPoint("BOTTOMRIGHT", v, "BOTTOMRIGHT", 0, 0)
		else
			local cwid = math.floor((w - gap * (#cols - 1)) * fr[i])
			c:SetPoint("BOTTOM", v, "BOTTOM", 0, 0)
			c:SetWidth(cwid)
			x = x + cwid + gap
		end
	end
end
local function setCard(c, title, sub, count, value)
	W.Backdrop(c, "inset")
	c.title:SetText(title) c.sub:SetText(sub) c.count:SetText(count or "") c.value:SetText(value or "")
end

A.Views = { SUMMARY = {} }

A.Views.FARM = {
	build = function()
		local v = viewFrame()
		v.cards = {}
		for i, def in ipairs({
			{ icon = "Interface\\ICONS\\INV_Misc_Coin_02", color = { 0.95, 0.78, 0.25 } },
			{ icon = "Interface\\ICONS\\INV_Misc_Bag_08", color = { 0.36, 0.63, 1 } },
			{ icon = "Interface\\ICONS\\INV_Misc_Herb_07", color = { 0.3, 0.82, 0.48 } },
			{ icon = "Interface\\ICONS\\INV_Misc_Bone_HumanSkull_01", color = { 0.62, 0.62, 0.62 } },
		}) do v.cards[i] = statCard(v, def) end
		v.loot = card(v) emptyText(v.loot, L.ACC_F_LOOT_EMPTY)
		v.gath = card(v) emptyText(v.gath, L.ACC_F_GATH_EMPTY)
		v.eco = card(v)
		return v
	end,
	refresh = function(v, s)
		layout4(v, v.cards, { v.loot, v.gath, v.eco }, { 0.36, 0.32 })
		local C = v.cards
		setCard(C[1], L.ACC_F_GOLD, L.ACC_F_GOLD_SUB, string.format(L.ACC_N_TIMES, s.lootMoneyN), colored(s.lootMoney))
		setCard(C[2], L.ACC_F_ITEMS, L.ACC_F_ITEMS_SUB, string.format(L.ACC_N_ITEMS, s.lootN), money(s.lootItems))
		setCard(C[3], L.ACC_F_GATHER, L.ACC_F_GATHER_SUB, string.format(L.ACC_N_ITEMS, s.gatherN), money(s.gather))
		setCard(C[4], L.ACC_F_JUNK, L.ACC_F_JUNK_SUB, string.format(L.ACC_N_TIMES, s.junkN), colored(s.junk))
		for _, c in ipairs({ v.loot, v.gath, v.eco }) do W.Backdrop(c, "inset") end
		v.loot.title:SetText(L.ACC_F_LOOT)
		itemRows(v.loot, s.lootTop, 8, function(it) return money(it.value) end)
		v.gath.title:SetText(L.ACC_F_GATH)
		itemRows(v.gath, s.gatherTop, 8, function(it) return money(it.value) end)
		v.eco.title:SetText(L.ACC_F_ECO)
		local ln = textLines(v.eco, 5, -34, 24)
		local total = s.farmGold + s.farmValue
		ln[1].name:SetText(L.ACC_F_ECO_GOLD) ln[1].val:SetText(colored(s.farmGold))
		ln[2].name:SetText(L.ACC_F_ECO_VALUE) ln[2].val:SetText(money(s.farmValue))
		ln[3].name:SetText(L.ACC_F_ECO_TOTAL) ln[3].val:SetText("|cfff2c641" .. money(total) .. "|r")
		ln[4].name:SetText(L.ACC_F_ECO_INCOME) ln[4].val:SetText(money(s.income))
		local share = s.income > 0 and math.floor(s.farmGold / s.income * 100 + 0.5) or 0
		ln[5].name:SetText(L.ACC_F_ECO_SHARE) ln[5].val:SetText(share .. "%")
	end,
}

A.Views.DE = {
	build = function()
		local v = viewFrame()
		v.cards = {}
		for i, def in ipairs({
			{ icon = "Interface\\ICONS\\INV_Enchant_Disenchant", color = { 0.6, 0.35, 0.9 } },
			{ icon = "Interface\\ICONS\\INV_Enchant_DustStrange", color = { 0.36, 0.63, 1 } },
			{ icon = "Interface\\ICONS\\INV_Misc_Coin_01", color = { 0.3, 0.82, 0.48 } },
			{ icon = "Interface\\ICONS\\Trade_Engraving", color = { 0.95, 0.78, 0.25 } },
		}) do v.cards[i] = statCard(v, def) end
		v.broken = card(v) emptyText(v.broken, L.ACC_D_BROKEN_EMPTY)
		v.mats = card(v) emptyText(v.mats, L.ACC_D_MATS_EMPTY)
		v.bal = card(v)
		return v
	end,
	refresh = function(v, s)
		layout4(v, v.cards, { v.broken, v.mats, v.bal }, { 0.34, 0.3 })
		local C = v.cards
		setCard(C[1], L.ACC_D_N, L.ACC_D_N_SUB, string.format(L.ACC_N_ITEMS, s.deN), money(s.deItemValue))
		setCard(C[2], L.ACC_D_MATS, L.ACC_D_MATS_SUB, string.format(L.ACC_N_ITEMS, s.deMatN), money(s.deValue))
		setCard(C[3], L.ACC_D_AH, L.ACC_D_AH_SUB, string.format(L.ACC_N_AUCTIONS, s.deMatAHN), colored(s.deMatAH))
		setCard(C[4], L.ACC_D_SERV, L.ACC_D_SERV_SUB, string.format(L.ACC_N_TIMES, s.services), colored(s.serviceGold))
		for _, c in ipairs({ v.broken, v.mats, v.bal }) do W.Backdrop(c, "inset") end
		v.broken.title:SetText(L.ACC_D_BROKEN)
		local broken = {}
		for _, e in ipairs(s.deBroken) do broken[#broken + 1] = { item = e.item, n = 1, value = e.iv or 0 } end
		itemRows(v.broken, broken, 8, function(it) return money(it.value) end)
		v.mats.title:SetText(L.ACC_D_MATLIST)
		itemRows(v.mats, s.deMatTop, 8, function(it) return money(it.value) end)
		v.bal.title:SetText(L.ACC_D_BAL)
		local ln = textLines(v.bal, 6, -34, 23)
		ln[1].name:SetText(L.ACC_D_L_ITEMS) ln[1].val:SetText(money(s.deItemValue))
		ln[2].name:SetText(L.ACC_D_L_MATS) ln[2].val:SetText(money(s.deValue))
		ln[3].name:SetText(L.ACC_D_L_AH) ln[3].val:SetText(colored(s.deMatAH))
		ln[4].name:SetText(L.ACC_D_L_SERV) ln[4].val:SetText(colored(s.serviceGold))
		ln[5].name:SetText(L.ACC_D_L_GEAR) ln[5].val:SetText(colored(-s.gearAH))
		ln[6].name:SetText(L.ACC_D_L_GOLD) ln[6].val:SetText(colored(s.deGold))
	end,
}

-- Placa (no se pulsa) con un resultado: verde con flecha arriba si gana, roja con flecha abajo si
-- pierde y gris sin flecha si se queda en ~0 (menos de 1 plata)
local EVEN = 100
local function makeBadge(parent)
	local bd = CreateFrame("Frame", nil, parent, "BackdropTemplate")
	bd:SetHeight(32)
	bd.arrow = bd:CreateTexture(nil, "OVERLAY")
	bd.arrow:SetSize(16, 16)
	bd.arrow:SetPoint("LEFT", 10, 0)
	bd.label = W.Text(bd, 14, 1, 1, 1)
	bd.val = W.Text(bd, 14, 1, 1, 1)
	bd.val:SetPoint("RIGHT", -10, 0)
	bd.val:SetJustifyH("RIGHT")
	return bd
end
local function setBadge(bd, total)
	W.Backdrop(bd, "button")
	local state = (math.abs(total) < EVEN and "even") or (total > 0 and "up") or "down"
	bd.state = state
	bd.up = state == "up"
	bd.label:ClearAllPoints()
	if state == "even" then
		bd:SetBackdropColor(0.22, 0.23, 0.26, 0.95) bd:SetBackdropBorderColor(0.5, 0.52, 0.56, 1)
		bd.arrow:Hide()
		bd.label:SetPoint("LEFT", 10, 0)
		bd.label:SetText(L.ACC_P_EVEN)
		bd.label:SetTextColor(0.75, 0.77, 0.8)
		bd.val:SetTextColor(0.75, 0.77, 0.8)
		bd.val:SetText(money(math.abs(total)))
		return
	end
	if state == "up" then
		bd:SetBackdropColor(0.12, 0.42, 0.2, 0.95) bd:SetBackdropBorderColor(0.3, 0.82, 0.48, 1)
	else
		bd:SetBackdropColor(0.48, 0.12, 0.11, 0.95) bd:SetBackdropBorderColor(1, 0.42, 0.35, 1)
	end
	if ns.Book and ns.Book.SetTrendArrow then ns.Book.SetTrendArrow(bd.arrow, state == "up") end
	bd.arrow:SetVertexColor(1, 1, 1, 1)
	bd.arrow:Show()
	bd.label:SetPoint("LEFT", bd.arrow, "RIGHT", 6, 0)
	bd.label:SetText(state == "up" and L.ACC_P_GAIN or L.ACC_P_LOSS)
	bd.label:SetTextColor(1, 1, 1)
	bd.val:SetTextColor(1, 1, 1)
	bd.val:SetText(money(math.abs(total)))
end
A.SetBadge = setBadge

local function profTotal(p) return p.gain - p.loss + p.gather + p.extra end
local EMPTY_PROF = { n = 0, value = 0, cost = 0, gain = 0, loss = 0, gather = 0, extra = 0 }

-------------------------------------------------------------------------------
-- (1.21) Casa de subastas: comprado · fabricado con lo comprado · puesto en subasta · balance
-------------------------------------------------------------------------------
function A.AHData(period)
	local d = { bought = {}, crafted = {}, posted = {}, invest = 0, investN = 0, recovered = 0, soldN = 0 }
	local byB, byC, byP, boughtSet = {}, {}, {}, {}
	local entries = A.Entries(period)
	for _, e in ipairs(entries) do
		if e.k == "mat_ah" or e.k == "gear_ah" then
			d.invest = d.invest + (e.v or 0)
			local key = e.item or 0
			local b = byB[key]
			if not b then b = { item = key, n = 0, v = 0 } byB[key] = b d.bought[#d.bought + 1] = b end
			b.n, b.v = b.n + (e.n or 1), b.v + (e.v or 0)
			d.investN = d.investN + (e.n or 1)
			if e.item then boughtSet[e.item] = true end
		end
	end
	for _, e in ipairs(entries) do
		if e.k == "craft" and e.spell and e.item then
			local rec = ns.GetRecipe(e.spell)
			local uses = false
			for _, r in ipairs(rec and rec.reagents or {}) do if boughtSet[r.id] then uses = true break end end
			if uses then
				local key = e.item or e.spell
				local c = byC[key]
				if not c then c = { item = e.item, spell = e.spell, n = 0, v = 0 } byC[key] = c d.crafted[#d.crafted + 1] = c end
				c.n, c.v = c.n + (e.n or 1), c.v + (e.v or 0)
			end
		elseif e.k == "de_mat" and e.item and e.src and boughtSet[e.src] then
			-- (1.21.1) materiales desencantados de equipo comprado en subasta
			local key = "de" .. e.item
			local c = byC[key]
			if not c then c = { item = e.item, n = 0, v = 0, de = true } byC[key] = c d.crafted[#d.crafted + 1] = c end
			c.n, c.v = c.n + (e.n or 1), c.v + (e.v or 0)
		elseif e.k == "ah_post" and e.item then
			local p = byP[e.item]
			if not p then p = { item = e.item, n = 0, v = 0, soldN = 0, sold = 0 } byP[e.item] = p d.posted[#d.posted + 1] = p end
			p.n, p.v = p.n + (e.n or 1), p.v + (e.list or 0)
		elseif e.k == "ah_sale" then
			d.recovered = d.recovered + (e.v or 0)
			d.soldN = d.soldN + (e.cnt or 1)
			local id = e.item or A.ItemByName(e.name)
			if id then
				local p = byP[id]
				if not p then p = { item = id, n = 0, v = 0, soldN = 0, sold = 0 } byP[id] = p d.posted[#d.posted + 1] = p end
				p.soldN, p.sold = p.soldN + (e.cnt or 1), p.sold + (e.v or 0)
			end
		end
	end
	-- (1.21.1) equipo comprado que luego desencantaste
	local deBroken = {}
	for _, e in ipairs(entries) do if e.k == "de" and e.item then deBroken[e.item] = (deBroken[e.item] or 0) + (e.n or 1) end end
	for _, b in ipairs(d.bought) do b.deN = deBroken[b.item] end
	-- en subasta ahora (lo último que vimos de tus subastas, sin lo ya vendido)
	local owned = A.Owned()
	d.onSale, d.onSaleN = 0, 0
	for _, o in ipairs(owned) do
		if not o.sold then d.onSale, d.onSaleN = d.onSale + (o.v or 0), d.onSaleN + 1 end
	end
	d.forecast = math.floor(d.onSale * 0.95 + 0.5)   -- lo que llegaría si se vende todo (−5 %)
	d.total = d.recovered + d.forecast - d.invest
	table.sort(d.bought, function(a, b) return a.v > b.v end)
	table.sort(d.crafted, function(a, b) return a.v > b.v end)
	table.sort(d.posted, function(a, b) return (a.v + a.sold) > (b.v + b.sold) end)
	return d
end

A.Views.AH = {
	build = function()
		local v = viewFrame()
		v.buy = card(v) emptyText(v.buy, L.ACC_AH_BUY_EMPTY)
		v.craft = card(v) emptyText(v.craft, L.ACC_AH_CRAFT_EMPTY)
		v.post = card(v) emptyText(v.post, L.ACC_AH_POST_EMPTY)
		v.post.sum = {}
		for i = 1, 2 do
			local r = listRow(v.post)
			r.icon:Hide()
			r.name:ClearAllPoints() r.name:SetPoint("LEFT") r.name:SetPoint("RIGHT", r.val, "LEFT", -6, 0)
			v.post.sum[i] = r
		end
		v.post.line = v.post:CreateTexture(nil, "ARTWORK")
		v.post.line:SetTexture(W.WHITE)
		v.post.line:SetHeight(1)
		v.post.line:SetVertexColor(1, 1, 1, 0.1)
		-- barra de abajo: balance de ventas
		v.bar = card(v)
		v.bar.cells = {}
		for i = 1, 5 do
			local c = CreateFrame("Frame", nil, v.bar)
			c.lab = W.Text(c, 10, MUTED[1], MUTED[2], MUTED[3])
			c.lab:SetPoint("TOP", 0, -2)
			c.val = W.Text(c, 13)
			c.val:SetPoint("BOTTOM", 0, 2)
			v.bar.cells[i] = c
		end
		return v
	end,
	refresh = function(v, s)
		local period = ns.P.general.accPeriod or "WEEK"
		local d = A.AHData(period)
		local w = v:GetWidth() or 0
		if w <= 0 then w = 868 end
		local gap, barH = 10, 52
		local cw = math.floor((w - 2 * gap) / 3)
		for i, c in ipairs({ v.buy, v.craft, v.post }) do
			c:ClearAllPoints()
			c:SetPoint("TOPLEFT", (i - 1) * (cw + gap), 0)
			c:SetPoint("BOTTOM", v, "BOTTOM", 0, barH + gap)
			c:SetWidth(i == 3 and (w - 2 * (cw + gap)) or cw)
			W.Backdrop(c, "inset")
		end
		v.buy.top:SetVertexColor(1, 0.42, 0.35, 0.9)
		v.craft.top:SetVertexColor(0.36, 0.63, 1, 0.9)
		v.post.top:SetVertexColor(0.3, 0.82, 0.48, 0.9)
		v.buy.title:SetText(L.ACC_AH_BUY .. "  " .. ns.MC() .. "·  " .. money(d.invest) .. "|r")
		v.craft.title:SetText(L.ACC_AH_CRAFT_DE)
		v.post.title:SetText(L.ACC_AH_POST)
		-- izquierda: comprado (cantidad, coste por unidad y total)
		itemRows(v.buy, d.bought, 40, function(it)
			local unit = (it.n or 0) > 0 and it.v / it.n or it.v
			return (it.deN and ("|cffa335ee" .. L.ACC_AH_DE_TAG .. "|r  ") or "") .. ns.MC() .. money(unit) .. " c/u|r  " .. money(it.v)
		end)
		for _, r in ipairs(v.buy.rows or {}) do
			if r:IsShown() and r.name:GetText() == "#0" then r.name:SetText(L.ACC_AH_OTHER) end
		end
		-- centro: lo fabricado con materiales comprados en subasta
		itemRows(v.craft, d.crafted, 40, function(it)
			return (it.de and ("|cffa335ee" .. L.ACC_AH_DE_TAG .. "|r  ") or "") .. money(it.v)
		end)
		-- derecha: puesto en subasta (y vendido); abajo, en subasta ahora y vendido
		local listH = (v.post:GetHeight() or 200) - 52
		v.post.rowsMax = math.max(1, math.floor((listH - 32) / 21))
		itemRows(v.post, d.posted, v.post.rowsMax, function(it)
			local t = it.n > 0 and string.format(L.ACC_AH_POSTED_N, it.n) or ""
			if it.soldN > 0 then t = t .. (t ~= "" and "  " or "") .. "|cff4cd17a" .. string.format(L.ACC_AH_SOLD_N, it.soldN) .. "|r" end
			return t
		end)
		v.post.line:ClearAllPoints()
		v.post.line:SetPoint("BOTTOMLEFT", 12, 50)
		v.post.line:SetPoint("BOTTOMRIGHT", -12, 50)
		local S = v.post.sum
		for i, r in ipairs(S) do
			r:ClearAllPoints()
			r:SetPoint("BOTTOMLEFT", 12, 30 - (i - 1) * 20)
			r:SetPoint("RIGHT", v.post, "RIGHT", -12, 0)
		end
		S[1].name:SetText(string.format(L.ACC_AH_ONSALE, d.onSaleN)) S[1].val:SetText(money(d.onSale))
		S[2].name:SetText(string.format(L.ACC_AH_SOLD, d.soldN)) S[2].val:SetText("|cff4cd17a" .. money(d.recovered) .. "|r")
		-- barra: balance de ventas
		local bar = v.bar
		bar:ClearAllPoints()
		bar:SetPoint("BOTTOMLEFT", 0, 0)
		bar:SetPoint("BOTTOMRIGHT", 0, 0)
		bar:SetHeight(barH)
		W.Backdrop(bar, "inset")
		bar.top:SetVertexColor(0.95, 0.78, 0.25, 0.9)
		bar.title:SetText(L.ACC_AH_BALANCE)
		local labs = { L.ACC_AH_INVEST, L.ACC_AH_RECOVERED, L.ACC_AH_FORECAST, L.ACC_AH_TOTAL }
		local vals = { "|cffff6b5a" .. money(d.invest) .. "|r", "|cff4cd17a" .. money(d.recovered) .. "|r",
			"|cffffd100" .. money(d.forecast) .. "|r", colored(d.total) }
		local x0 = 150
		local cwb = math.floor((w - x0 - 12) / 4)
		for i, c in ipairs(bar.cells) do
			if i <= 4 then
				c:ClearAllPoints()
				c:SetPoint("TOPLEFT", x0 + (i - 1) * cwb, -8)
				c:SetSize(cwb, barH - 14)
				c.lab:SetText(labs[i]) c.val:SetText(vals[i])
				c:Show()
			else c:Hide() end
		end
		bar.title:ClearAllPoints()
		bar.title:SetPoint("LEFT", 14, 0)
		bar.title:SetTextColor(1, 0.82, 0)
	end,
}

A.Views.PROFS = {
	build = function()
		local v = viewFrame()
		v.cards = {}
		v.empty = W.Text(v, 12, MUTED[1], MUTED[2], MUTED[3])
		v.empty:SetPoint("CENTER")
		v.empty:SetText(L.ACC_P_NONE)
		-- tarjeta con todas las profesiones: lo que suma o resta cada una y el resultado final
		v.sum = card(v)
		v.sum.rows = {}
		v.sum.line = v.sum:CreateTexture(nil, "ARTWORK")
		v.sum.line:SetTexture(W.WHITE)
		v.sum.line:SetHeight(1)
		v.sum.line:SetVertexColor(1, 1, 1, 0.12)
		v.sum.badge = makeBadge(v.sum)
		v.sum.badge:SetPoint("BOTTOMLEFT", 12, 12)
		v.sum.badge:SetPoint("BOTTOMRIGHT", -12, 12)
		v.sum.line:SetPoint("BOTTOMLEFT", v.sum.badge, "TOPLEFT", 0, 8)
		v.sum.line:SetPoint("BOTTOMRIGHT", v.sum.badge, "TOPRIGHT", 0, 8)
		return v
	end,
	refresh = function(v, s)
		local w, h = v:GetWidth() or 0, v:GetHeight() or 0
		if w <= 0 then w = 868 end
		if h <= 0 then h = 446 end
		local skills = {}
		local c = ns.Char()
		for _, sk in ipairs(ns.ALL_PROFESSIONS) do if c.prof and c.prof[sk] then skills[#skills + 1] = sk end end
		v.empty:SetShown(#skills == 0)
		local gap, cols = 10, 3
		local slots = #skills + (#skills > 0 and 1 or 0)        -- + la tarjeta del resumen
		local rowsN = math.max(1, math.ceil(slots / cols))
		local cw, chh = (w - (cols - 1) * gap) / cols, (h - (rowsN - 1) * gap) / rowsN
		local function placeAt(fr, i)
			fr:ClearAllPoints()
			fr:SetPoint("TOPLEFT", ((i - 1) % cols) * (cw + gap), -math.floor((i - 1) / cols) * (chh + gap))
			fr:SetSize(cw, chh)
		end
		for i = 1, math.max(#skills, #v.cards) do
			local cd = v.cards[i]
			local sk = skills[i]
			if sk and not cd then
				cd = card(v)
				cd.icon = cd:CreateTexture(nil, "ARTWORK")
				cd.icon:SetSize(18, 18)
				cd.icon:SetPoint("TOPLEFT", 12, -10)
				cd.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
				cd.title:ClearAllPoints()
				cd.title:SetPoint("LEFT", cd.icon, "RIGHT", 8, 0)
				cd.title:SetTextColor(0.94, 0.95, 0.97)
				cd.badge = makeBadge(cd)
				cd.badge:SetPoint("BOTTOMLEFT", 12, 12)
				cd.badge:SetPoint("BOTTOMRIGHT", -12, 12)
				v.cards[i] = cd
			end
			if cd then
				if sk then
					W.Backdrop(cd, "inset")
					placeAt(cd, i)
					cd.icon:SetTexture(ns.PROF_ICON[sk])
					cd.title:SetText(ns.ProfessionName(sk))
					local r, g, b = W.ProfBarColor(sk, W.Accent())
					if ns.P.general.profColors == false then r, g, b = W.Accent() end
					cd.top:SetVertexColor(r, g, b, 0.9)
					local p = s.bySkill[sk] or EMPTY_PROF
					local ln = textLines(cd, 5, -38, math.max(18, math.min(24, (chh - 92) / 5)))
					ln[1].name:SetText(string.format(L.ACC_P_CRAFTED, p.n)) ln[1].val:SetText(money(p.value))
					ln[2].name:SetText(L.ACC_P_COST) ln[2].val:SetText(colored(-p.cost))
					ln[3].name:SetText(L.ACC_P_PROFIT) ln[3].val:SetText(colored(p.gain - p.loss))
					ln[4].name:SetText(L.ACC_P_GATHER) ln[4].val:SetText(money(p.gather))
					ln[5].name:SetText(L.ACC_P_EXTRA) ln[5].val:SetText(colored(p.extra))
					setBadge(cd.badge, profTotal(p))
					cd.badge:Show()
					cd:Show()
				else cd:Hide() end
			end
		end
		-- resumen de todas
		local sm = v.sum
		if #skills == 0 then sm:Hide() return end
		W.Backdrop(sm, "inset")
		placeAt(sm, #skills + 1)
		sm.top:SetVertexColor(0.95, 0.78, 0.25, 0.9)
		sm.title:SetText(L.ACC_P_SUMMARY)
		local total = 0
		local step = math.max(16, math.min(22, (chh - 100) / math.max(1, #skills)))
		for i = 1, math.max(#skills, #sm.rows) do
			local r = sm.rows[i]
			local sk = skills[i]
			if sk and not r then r = listRow(sm) sm.rows[i] = r end
			if r then
				if sk then
					local t = profTotal(s.bySkill[sk] or EMPTY_PROF)
					total = total + t
					r:ClearAllPoints()
					r:SetPoint("TOPLEFT", 12, -32 - (i - 1) * step)
					r:SetPoint("RIGHT", sm, "RIGHT", -12, 0)
					r.icon:SetTexture(ns.PROF_ICON[sk])
					r.name:SetText(ns.ProfessionName(sk))
					r.val:SetText(math.abs(t) < EVEN and (ns.MC() .. money(0) .. "|r") or colored(t))
					r:Show()
				else r:Hide() end
			end
		end
		setBadge(sm.badge, total)
		sm:Show()
	end,
}

function A.Show(parent, top, anchor)
	if not ui then build(parent, top) end
	ui:Show()
	ui.periods:ClearAllPoints()
	if anchor then ui.periods:SetPoint("RIGHT", anchor, "RIGHT", 0, 0) else ui.periods:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -18, -56) end
	ui.periods:Show()
	ui.sections:ClearAllPoints()
	ui.sections:SetPoint("TOPLEFT", parent, "TOPLEFT", 18, -56)
	ui.sections:Show()
	A.Refresh()
end
function A.Hide() if ui then ui:Hide() ui.periods:Hide() ui.sections:Hide() end end
function A.IsShown() return ui and ui:IsShown() or false end
A.UI = function() return ui end

ns.On("SETTINGS", function() if A.IsShown() then A.Refresh() end end)
ns.On("PRICES", function() if A.IsShown() then A.Refresh() end end)
