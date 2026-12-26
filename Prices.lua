-- MasterCrafter Forever · precios: captura propia en la subasta, Auctionator/TSM y cálculo de beneficio
local ADDON, ns = ...
local L = ns.L
local P = {}
ns.Prices = P

local DAY = 86400
local craftCache = {}   -- coste de fabricar componentes, se vacía al cambiar precios o recetas
local MAX_SAMPLES = 20

local function now() return time() end

-------------------------------------------------------------------------------
-- Almacén de muestras propias
-------------------------------------------------------------------------------
-- Media ponderada de las unidades más baratas hasta "depth" unidades.
function P.WeightedCheapest(listings, depth)
	table.sort(listings, function(a, b) return a.unit < b.unit end)
	local left, total, units, min = depth, 0, 0, nil
	for _, l in ipairs(listings) do
		if l.unit and l.unit > 0 and l.qty and l.qty > 0 then
			min = min or l.unit
			local take = math.min(left, l.qty)
			total = total + take * l.unit
			units = units + take
			left = left - take
			if left <= 0 then break end
		end
	end
	if units == 0 then return nil end
	return total / units, min, units
end

function P.Record(itemID, avg, min, qty)
	if not itemID or not avg then return end
	wipe(craftCache)
	local e = ns.db.prices[itemID] or { h = {} }
	local h = e.h
	local t = now()
	local last = h[#h]
	if last and t - last.t < 300 then table.remove(h) end -- una muestra por cada 5 minutos
	h[#h + 1] = { t = t, a = math.floor(avg + 0.5), m = min and math.floor(min + 0.5) or nil, q = qty }
	while #h > MAX_SAMPLES do table.remove(h, 1) end
	ns.db.prices[itemID] = e
	ns.Fire("PRICES", itemID)
end

-- Precio medio propio: media de las muestras dentro de la antigüedad configurada
function P.Own(itemID)
	local e = ns.db.prices[itemID]
	if not e or not e.h or #e.h == 0 then return nil end
	local maxAge = (ns.P.prices.maxAgeDays or 14) * DAY
	local t, sum, n, newest = now(), 0, 0, 0
	for _, s in ipairs(e.h) do
		if t - s.t <= maxAge then
			sum, n = sum + s.a, n + 1
			if s.t > newest then newest = s.t end
		end
	end
	if n == 0 then
		local s = e.h[#e.h]
		return s.a, s.t, 1, true
	end
	return sum / n, newest, n, false
end

function P.External(itemID)
	if Auctionator and Auctionator.API and Auctionator.API.v1 and Auctionator.API.v1.GetAuctionPriceByItemID then
		local v = ns.SafeCall(Auctionator.API.v1.GetAuctionPriceByItemID, ADDON, itemID)
		if v and v > 0 then return v, "Auctionator" end
	end
	if TSM_API and TSM_API.GetCustomPriceValue then
		local v = ns.SafeCall(TSM_API.GetCustomPriceValue, "DBMarket", "i:" .. itemID)
		if v and v > 0 then return v, "TSM" end
	end
	return nil
end

-- Precio de subasta efectivo según la fuente elegida
function P.AH(itemID)
	local src = ns.P.prices.source
	if src ~= "EXTERNAL" then
		local v, t, n, old = P.Own(itemID)
		if v then return v, "OWN", t, n, old end
	end
	if src ~= "OWN" then
		local v, who = P.External(itemID)
		if v then return v, who end
	end
	return nil
end

function P.Vendor(itemID)
	local v = ns.db.vendor[itemID]
	if v then return v end
	local it = ns.Items and ns.Items[itemID]
	if it and it[3] == 1 and it[2] > 0 then return it[2] end
	return nil
end

-- Objeto que se liga al recogerlo: no se puede vender en la subasta
function P.BindsOnPickup(itemID)
	local it = ns.Items and ns.Items[itemID]
	if it and it[6] == 1 then return true end
	local bind = select(14, ns.SafeCall(C_Item and C_Item.GetItemInfo or GetItemInfo, itemID))
	return bind == 1
end

function P.SellToVendor(itemID)
	local it = ns.Items and ns.Items[itemID]
	return it and it[1] > 0 and it[1] or nil
end

-------------------------------------------------------------------------------
-- Coste y beneficio de una receta
-------------------------------------------------------------------------------
-- Componentes que puedes fabricar tú: [objeto] = { hechizo, ... } (cualquier profesión)
local producers
local function producerIndex()
	if producers then return producers end
	producers = {}
	for skill, list in pairs(ns.Recipes or {}) do
		for spell, r in pairs(list) do
			local prod = r[5]
			if prod and prod > 0 then
				producers[prod] = producers[prod] or {}
				table.insert(producers[prod], spell)
			end
		end
	end
	return producers
end

-- Coste por unidad de fabricar tú un componente (receta aprendida más barata); nil si no puedes
-- (craftCache se declara arriba, junto a DAY)
function P.ResetCraftCache() wipe(craftCache) end
for _, e in ipairs({ "PRICES", "DATA", "PROFESSION_UPDATE", "PROFESSION_SHOW", "SETTINGS", "LOGIN" }) do
	ns.On(e, function() wipe(craftCache) end)
end
-- (local fix) Auctionator's new prices: the crafting costs kept above, the home page's best crafts and the open
-- windows stayed on the old ones until something else changed. It tells other addons after a scan and after any
-- search that brought prices; a run of searches counts once.
ns.On("LOGIN", function()
	local api = type(Auctionator) == "table" and Auctionator.API and Auctionator.API.v1
	if not api then return end
	ns.SafeCall(api.RegisterForDBUpdate, ADDON, function()
		if ns.P.prices.source == "OWN" then return end
		ns.Later("auctionator", 0.5, function() ns.Fire("PRICES") end)
	end)
end)
function P.CraftCost(itemID, depth)
	depth = depth or 0
	if depth > 2 then return nil end
	local hit = craftCache[itemID]
	if hit ~= nil then
		if hit == false then return nil end
		return hit[1], hit[2]
	end
	local c, s = P.CraftCostRaw(itemID, depth)
	craftCache[itemID] = c and { c, s } or false
	return c, s
end

function P.CraftCostRaw(itemID, depth)
	local list = producerIndex()[itemID]
	if not list then return nil end
	local bestCost, bestSpell
	for _, spell in ipairs(list) do
		if ns.IsKnown(spell) then
			local rec = ns.GetRecipe(spell)
			if rec then
				local bd = P.Breakdown(rec, depth + 1)
				if bd.costBest then
					local unit = bd.costBest / math.max(1, rec.qty or 1)
					if not bestCost or unit < bestCost then bestCost, bestSpell = unit, spell end
				end
			end
		end
	end
	return bestCost, bestSpell
end

-- Preferencia por componente: true = fabricarlo, false = comprarlo, nil = lo más barato
function P.CraftPref(itemID) return ns.db.craftPref and ns.db.craftPref[itemID] end
function P.SetCraftPref(itemID, v)
	ns.db.craftPref = ns.db.craftPref or {}
	ns.db.craftPref[itemID] = v
	wipe(craftCache)
	ns.Fire("PRICES")
end

-- ¿Se fabrica este componente en lugar de comprarlo? Devuelve el hechizo y el coste por unidad
function P.UseCraft(itemID)
	local craft, spell = P.CraftCost(itemID)
	if not craft then return nil end
	local pref = P.CraftPref(itemID)
	if pref == false then return nil end
	if pref == true then return spell, craft end
	local other = P.BuyPrice(itemID)
	if not other or craft < other then return spell, craft end
	return nil
end

-- Encantamientos sin objeto: no se venden en subasta; precio recomendado = materiales en subasta + margen
function P.EnchantMargin() return (ns.P.prices.enchantMargin or 33) / 100 end
function P.IsEnchant(rec) return rec and rec.skill == 333 and not rec.product end

-- Precio de compra de un material: del vendedor (fijo) o, si así se elige en Opciones, de la subasta
-- cuando la hay (p. ej. vendedores que solo vienen a veces, como los de la Feria de la Luna Negra)
function P.BuyPrice(id)
	local ah, vend = P.AH(id), P.Vendor(id)
	if vend and ah and ns.P.prices.matVendor == "AH" then return ah, "AH" end
	if vend then return vend, "VENDOR" end
	if ah then return ah, "AH" end
	return nil, nil
end

function P.Breakdown(rec, depth)
	local out = { lines = {}, costAH = 0, costBest = 0, missingAH = false, missingBest = false,
		matAH = 0, matVendor = 0, matCraft = 0 }
	for _, r in ipairs(rec.reagents) do
		local ah = P.AH(r.id)
		local vend = P.Vendor(r.id)
		local best, src = nil, nil
		-- si lo vende un vendedor, se compra al vendedor (stock ilimitado y precio fijo), aunque alguien
		-- lo tenga más barato en la subasta
		best, src = P.BuyPrice(r.id)
		-- fabricarlo tú: opcional por componente (por defecto, si sale más barato o no hay otro precio)
		local craft, craftSpell = P.CraftCost(r.id, depth)
		if craft then
			local pref = P.CraftPref(r.id)
			if pref == true or (pref == nil and (not best or craft < best)) then best, src = craft, "CRAFT" end
		end
		out.lines[#out.lines + 1] = { id = r.id, count = r.count, ah = ah, vendor = vend, best = best, src = src,
			craft = craft, craftSpell = craftSpell }
		if ah then out.costAH = out.costAH + ah * r.count
		elseif vend then out.costAH = out.costAH + vend * r.count
		else out.missingAH = true end
		if best then out.costBest = out.costBest + best * r.count else out.missingBest = true end
		-- partidas de la factura: lo que se compra en subasta y lo que se compra al vendedor
		if src == "AH" then out.matAH = out.matAH + best * r.count
		elseif src == "VENDOR" then out.matVendor = out.matVendor + best * r.count
		elseif src == "CRAFT" then out.matCraft = out.matCraft + best * r.count end
	end
	if out.missingAH then out.costAH = nil end
	if out.missingBest then out.costBest = nil end
	local qty = rec.qty or 1
	local cutRate = ns.P.prices.ahCut and 0.05 or 0
	out.bop = rec.product and P.BindsOnPickup(rec.product) or false
	if rec.product then
		local ah = (not out.bop) and P.AH(rec.product) or nil
		if ah then
			out.saleAHGross = ah * qty
			out.saleAH = out.saleAHGross * (1 - cutRate)
		end
		local sv = P.SellToVendor(rec.product)
		if sv then out.saleVendor = sv * qty end
	end
	-- venta: en subasta (con su comisión); al vendedor si no hay precio de subasta o, con la opción, si paga más
	if out.saleAH then
		out.saleSource, out.saleGross, out.saleCut = "AH", out.saleAHGross, out.saleAHGross * cutRate
	end
	if out.saleVendor and (not out.saleAH or (ns.P.prices.useVendorSale and out.saleVendor > out.saleAH)) then
		out.saleSource, out.saleGross, out.saleCut = "VENDOR", out.saleVendor, 0
	end
	-- encantamiento: precio mínimo recomendado = materiales a precio de subasta + margen (33 %)
	if P.IsEnchant(rec) then
		out.enchant = true
		local base = out.costAH or out.costBest
		if base then
			out.saleSource, out.saleGross, out.saleCut = "ENCHANT", base * (1 + P.EnchantMargin()), 0
		end
	end
	if out.saleGross then out.sale = out.saleGross - out.saleCut end
	if out.sale and out.costBest then out.profit = out.sale - out.costBest end
	return out
end

function P.CostPerPoint(b, chance)
	if not b.costBest or not chance or chance <= 0 then return nil end
	return b.costBest / chance
end

-------------------------------------------------------------------------------
-- Escaneo en la subasta (API moderna y, si existe, la clásica)
-------------------------------------------------------------------------------
local queue, scanning, current = {}, false, nil
local prog = { total = 0, done = 0, start = 0 }
P.queue = queue

local function modernAH()
	return C_AuctionHouse and C_AuctionHouse.SendSearchQuery and C_AuctionHouse.MakeItemKey
end

function P.IsAHOpen()
	return P.ahOpen and true or false
end

local function commodityResults(itemID)
	local n = ns.SafeCall(C_AuctionHouse.GetNumCommoditySearchResults, itemID) or 0
	local list = {}
	for i = 1, n do
		local r = ns.SafeCall(C_AuctionHouse.GetCommoditySearchResultInfo, itemID, i)
		if r then list[#list + 1] = { unit = r.unitPrice, qty = r.quantity } end
	end
	return list
end

local function itemResults(itemKey)
	local n = ns.SafeCall(C_AuctionHouse.GetNumItemSearchResults, itemKey) or 0
	local list = {}
	for i = 1, n do
		local r = ns.SafeCall(C_AuctionHouse.GetItemSearchResultInfo, itemKey, i)
		if r and r.buyoutAmount then
			local q = math.max(1, r.quantity or 1)
			list[#list + 1] = { unit = r.buyoutAmount / q, qty = q }
		end
	end
	return list
end

-- (1.22.4) escaneo más rápido:
--  · por lotes (si el juego lo permite): una sola petición para muchos objetos; guarda el precio mínimo
--  · se envía en cuanto el servidor acepta otra petición (sin pausas fijas) y lo descartado se reintenta
--  · no se consulta lo que no se puede subastar ni lo escaneado hace menos de 10 minutos
local BATCH, FRESH = 50, 600
local batch, seq, waitingReady = nil, 0, false
local stats = { t0 = 0, n = 0, timeouts = 0, drops = 0, batches = 0, priced = 0 }
P.scanStats = stats

local function batchAPI()
	return C_AuctionHouse and C_AuctionHouse.SearchForItemKeys and C_AuctionHouse.GetBrowseResults and C_AuctionHouse.MakeItemKey
end
function P.ScanMode()
	if ns.P.prices.scanMode == "DETAIL" or not batchAPI() then return "DETAIL" end
	return "BATCH"
end
local function serverReady()
	local fn = C_AuctionHouse and C_AuctionHouse.IsThrottledMessageSystemReady
	if not fn then return true end
	local ok, r = pcall(fn)
	return not ok or r ~= false
end

-- (local fix) Looked for on the auction house and not found: when (ns.db.ahMiss[id]). A price keeps the last
-- listing seen, so without this an item sold out since still looked available.
local function missed(id)
	if not id then return end
	ns.db.ahMiss = ns.db.ahMiss or {}
	ns.db.ahMiss[id] = now()
end
-- (local fix) On the auction house now: the last scan of it found it, at most a day ago. Also gives when.
function P.OnAH(id)
	local e = id and ns.db.prices[id]
	local last = e and e.h and e.h[#e.h]
	if not last then return false end
	local miss = ns.db.ahMiss and ns.db.ahMiss[id]
	if miss and miss >= last.t then return false end
	return now() - last.t <= DAY, last.t
end

local function finishItem(itemID, list)
	local avg, min, qty = P.WeightedCheapest(list, ns.P.prices.depth or 25)
	if avg and current == itemID then stats.priced = stats.priced + 1 end
	if avg then P.Record(itemID, avg, min, qty) elseif current == itemID then missed(itemID) end   -- (local fix)
	if current == itemID then
		current = nil
		prog.done = prog.done + 1
		stats.n = stats.n + 1
	end
end

local nextQuery
-- la siguiente petición en cuanto el servidor la acepte (el aviso del juego o, por si no llega, un reloj)
local function schedule()
	if serverReady() then
		C_Timer.After(0.05, function() nextQuery() end)
	else
		waitingReady = true
		C_Timer.After(1.5, function() if waitingReady then waitingReady = false nextQuery() end end)
	end
end
P.Schedule = schedule

local function finishScan()
	scanning = false
	if not ns.debug and prog.total > 0 then
		-- (1.22.6) aviso al terminar: con lotes acaba en segundos y si no, parece que el botón no hace nada
		ns.Print(string.format(L.SCAN_DONE_MSG, prog.total, stats.priced))
	elseif ns.debug and prog.total > 0 then
		ns.Print(string.format("[scan] %d objetos · con precio %d · %.1f s · %s · lotes %d · sin respuesta %d · descartadas %d",
			prog.total, stats.priced, (GetTime() - stats.t0), P.batchBroken and "DETAIL (lotes sin respuesta)" or P.ScanMode(),
			stats.batches, stats.timeouts, stats.drops))
	end
	-- fin del escaneo: la campana de la casa de subastas
	if prog.total > 0 and PlaySound then
		ns.SafeCall(PlaySound, (SOUNDKIT and SOUNDKIT.AUCTION_WINDOW_OPEN) or 5274, "Master")
	end
	prog.total, prog.done = 0, 0
	ns.Fire("SCAN_DONE")
end

-- lote: los resultados del buscador (pueden llegar en varias páginas)
local armBatch
local function finishBatch(b)
	if batch ~= b then return end
	batch = nil
	prog.done = math.min(prog.total, prog.done + #b.ids)
	stats.n = stats.n + #b.ids
	for id, r in pairs(b.got) do P.Record(id, r.min, r.min, r.qty) stats.priced = stats.priced + 1 end
	-- (local fix) the game listed the whole batch (every page): what it did not list is not on sale
	if b.complete then for _, id in ipairs(b.ids) do if not b.got[id] then missed(id) end end end
end
-- sin respuesta: si el juego nunca contestó al lote, sus objetos vuelven a la cola y se sigue objeto a objeto
armBatch = function(b)
	b.tok = (b.tok or 0) + 1
	local tok = b.tok
	C_Timer.After(8, function()
		if batch ~= b or b.tok ~= tok then return end
		stats.timeouts = stats.timeouts + 1
		if b.answered then
			finishBatch(b)
		else
			batch = nil
			for i = #b.ids, 1, -1 do table.insert(queue, 1, b.ids[i]) end
			P.batchBroken = true
		end
		nextQuery()
	end)
end
local function readBatch()
	local b = batch
	if not b then return false end
	b.answered = true
	b.got = {}   -- la lista del juego trae todas las páginas juntas: se cuenta de nuevo
	local res = ns.SafeCall(C_AuctionHouse.GetBrowseResults)
	if type(res) == "table" then
		for _, r in ipairs(res) do
			local id = r.itemKey and ns.Plain(r.itemKey.itemID)
			local mp = ns.Plain(r.minPrice)
			if id and b.set[id] and mp and mp > 0 then
				-- equipo: varias entradas del mismo objeto (nivel, sufijo): la más barata y la cantidad total
				local g = b.got[id]
				if not g then b.got[id] = { min = mp, qty = ns.Plain(r.totalQuantity) or 0 }
				else g.min = math.min(g.min, mp) g.qty = g.qty + (ns.Plain(r.totalQuantity) or 0) end
			end
		end
	end
	local full = C_AuctionHouse.HasFullBrowseResults and ns.SafeCall(C_AuctionHouse.HasFullBrowseResults)
	if full == false and C_AuctionHouse.RequestMoreBrowseResults and b.pages < 10 then
		b.pages = b.pages + 1
		ns.SafeCall(C_AuctionHouse.RequestMoreBrowseResults)
		armBatch(b)   -- el reloj vuelve a contar desde la última página
		return true
	end
	b.complete = full ~= false   -- (local fix) all its pages are here
	finishBatch(b)
	schedule()
	return true
end
P.ReadBatch = readBatch

local function sendBatch()
	local ids, set, keys = {}, {}, {}
	while #ids < BATCH and #queue > 0 do
		local id = table.remove(queue, 1)
		if not set[id] then
			set[id] = true
			ids[#ids + 1] = id
			keys[#keys + 1] = C_AuctionHouse.MakeItemKey(id)
		end
	end
	if #ids == 0 then return false end
	seq = seq + 1
	local b = { ids = ids, set = set, got = {}, pages = 0, seq = seq }
	batch = b
	stats.batches = stats.batches + 1
	local sorts = { { sortOrder = Enum and Enum.AuctionHouseSortOrder and Enum.AuctionHouseSortOrder.Price or 0, reverseSort = false } }
	local ok = pcall(C_AuctionHouse.SearchForItemKeys, keys, sorts)
	if not ok then
		-- el juego no acepta la búsqueda por lotes: se vuelve al modo detallado para este escaneo
		batch = nil
		for i = #ids, 1, -1 do table.insert(queue, 1, ids[i]) end
		P.batchBroken = true
		return false
	end
	ns.Fire("SCAN_STEP", ids[1], #queue)
	armBatch(b)
	return true
end

nextQuery = function()
	if not P.ahOpen then scanning = false return end
	if current or batch then return end
	if #queue == 0 then
		-- una búsqueda a mano (lista de compra, buscador del juego) no es un escaneo: nada que terminar
		if scanning then finishScan() end
		return
	end
	if not serverReady() then
		if not waitingReady then
			waitingReady = true
			C_Timer.After(1.5, function() if waitingReady then waitingReady = false nextQuery() end end)
		end
		return
	end
	waitingReady = false
	if P.ScanMode() == "BATCH" and not P.batchBroken and sendBatch() then return end
	local id = table.remove(queue, 1)
	current = id
	seq = seq + 1
	local mine = seq
	if modernAH() then
		local key = C_AuctionHouse.MakeItemKey(id)
		local sorts = { { sortOrder = Enum and Enum.AuctionHouseSortOrder and Enum.AuctionHouseSortOrder.Price or 0, reverseSort = false } }
		local ok = pcall(C_AuctionHouse.SendSearchQuery, key, sorts, true)
		if not ok then current = nil; table.insert(queue, 1, id); scanning = false; return end
	elseif QueryAuctionItems then
		local name = C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id) or GetItemInfo(id)
		if not name or not (CanSendAuctionQuery and CanSendAuctionQuery()) then
			current = nil; table.insert(queue, 1, id); scanning = false; return
		end
		pcall(QueryAuctionItems, name, nil, nil, 0, false, nil, false, true)
	end
	ns.Fire("SCAN_STEP", id, #queue)
	-- red de seguridad si la subasta no responde
	C_Timer.After(6, function()
		if current == id and seq == mine then
			current = nil; prog.done = prog.done + 1; stats.timeouts = stats.timeouts + 1; nextQuery()
		end
	end)
end

-- el servidor descartó la última petición: se vuelve a poner en cola y se espera a que esté listo
function P.OnDropped()
	stats.drops = stats.drops + 1
	if batch then
		local b = batch
		batch = nil
		for i = #b.ids, 1, -1 do table.insert(queue, 1, b.ids[i]) end
	elseif current then
		table.insert(queue, 1, current)
		current = nil
		seq = seq + 1
	else
		return
	end
	waitingReady = true
	C_Timer.After(1.5, function() if waitingReady then waitingReady = false nextQuery() end end)
end

-- se escaneó hace menos de 10 minutos
function P.Fresh(id)
	local e = id and ns.db.prices[id]
	local last = e and e.h and e.h[#e.h]
	return last and (now() - last.t) < FRESH or false
end

function P.QueueItems(ids)
	local before = #queue
	local idle = not scanning and not current and not batch
	local seen = {}
	for _, q in ipairs(queue) do seen[q] = true end
	P.skipped = idle and 0 or (P.skipped or 0)
	-- (1.22.6) Mayús + clic: vuelve a escanear también lo reciente
	local force = IsShiftKeyDown and IsShiftKeyDown()
	for _, id in ipairs(ids) do
		-- (1.22.4) fuera: lo que no se puede subastar (ligado al recogerlo) y lo escaneado hace nada
		-- (los de vendedor sí se consultan, por si la subasta es más barata)
		if id and not seen[id] then
			seen[id] = true
			if P.BindsOnPickup(id) or (not force and P.Fresh(id)) then
				P.skipped = P.skipped + 1
			else
				queue[#queue + 1] = id
			end
		end
	end
	local added = #queue - before
	if idle then
		prog.total, prog.done, prog.start = #queue, 0, GetTime()
		stats.t0, stats.n, stats.timeouts, stats.drops, stats.batches, stats.priced = GetTime(), 0, 0, 0, 0, 0
		P.batchBroken = nil
	else
		prog.total = prog.total + added
	end
end

-- Progreso: hechos, total, restantes y segundos estimados que faltan
function P.Progress()
	local remaining = math.max(0, prog.total - prog.done)
	local eta
	if prog.done > 0 then
		eta = (GetTime() - prog.start) / prog.done * remaining
	else
		eta = remaining * 1.5
	end
	return prog.done, prog.total, remaining, eta
end

function P.ScanRecipe(rec)
	local ids = {}
	for _, r in ipairs(rec.reagents) do ids[#ids + 1] = r.id end
	if rec.product then ids[#ids + 1] = rec.product end
	P.QueueItems(ids)
	P.Start()
end

function P.ScanTracked()
	for spell in pairs(ns.db.tracked) do
		local rec = ns.GetRecipe(spell)
		if rec then
			local ids = {}
			for _, r in ipairs(rec.reagents) do ids[#ids + 1] = r.id end
			if rec.product then ids[#ids + 1] = rec.product end
			P.QueueItems(ids)
		end
	end
	P.Start()
end

-- Todas las recetas aprendidas del personaje (de todas sus profesiones): ingredientes y productos
function P.LearnedItems()
	local ids, seen, n = {}, {}, 0
	for skill in pairs(ns.Char().prof) do
		for spell in pairs(ns.Recipes[skill] or {}) do
			if ns.IsKnown(spell) then
				local rec = ns.GetRecipe(spell)
				n = n + 1
				for _, r in ipairs(rec.reagents) do
					if not seen[r.id] then seen[r.id] = true ids[#ids + 1] = r.id end
				end
				if rec.product and not seen[rec.product] then seen[rec.product] = true ids[#ids + 1] = rec.product end
			end
		end
	end
	return ids, n
end

local learnedRun = false   -- (local fix) a scan of every known recipe is running
local function scanned(who) ns.db.scanned = ns.db.scanned or {} ns.db.scanned[who] = now() end
function P.ScanLearned()
	local ids, n = P.LearnedItems()
	if not P.ahOpen then
		ns.Print(L.MSG_OPEN_AH)
		return false
	end
	P.QueueItems(ids)
	ns.Print(string.format(L.MSG_SCAN_LEARNED, n, #ids))
	learnedRun = true
	P.Start()
	if not scanning and #queue == 0 then learnedRun = false scanned(ns.CharKey()) end   -- all of it is fresh
	ns.Fire("SCAN_STEP")
	return true
end
ns.On("SCAN_DONE", function() if learnedRun then learnedRun = false scanned(ns.CharKey()) end end)
ns.On("AH_CLOSE", function() learnedRun = false end)

-------------------------------------------------------------------------------
-- (local fix) The prices once a day, by themselves
-------------------------------------------------------------------------------
-- The game lets an addon search only while the auction house is open: the scan starts when you open it and the last
-- one is over a day old. It is the scan your prices come from: Auctionator's, MasterCrafter's own of every recipe
-- you know, or with both sources the one and then the other. ns.db.scanned: when each last ended, started by hand
-- or not; one cut short by closing the auction house does not count, the next visit starts it again.
local function due(who)
	return now() - (ns.db.scanned and ns.db.scanned[who] or 0) >= DAY
end
-- Auctionator's scan frame, by its own choice of scan. It exists once the auction house has been shown.
local function auctionatorScan()
	local a = Auctionator
	if type(a) ~= "table" or type(a.State) ~= "table" or type(a.Config) ~= "table" then return nil end
	local replicate = a.Config.Options and a.Config.Options.REPLICATE_SCAN
	replicate = replicate and ns.SafeCall(a.Config.Get, replicate)
	local fr = a.State[replicate and "FullScanFrameRef" or "IncrementalScanFrameRef"]
	return fr and type(fr.InitiateScan) == "function" and fr or nil
end
function P.AutoScan()
	if not P.ahOpen or not ns.P.prices.autoScan or scanning or current or batch then return end
	local src = ns.P.prices.source
	local fr = src ~= "OWN" and auctionatorScan()
	if fr then
		if fr.doingFullScan or fr.inProgress then return end   -- running already; its end calls this again
		if due("Auctionator") and (not fr.CanInitiate or ns.SafeCall(fr.CanInitiate, fr)) then
			ns.SafeCall(fr.InitiateScan, fr)
			return
		end
	end
	if src ~= "EXTERNAL" and due(ns.CharKey()) and #P.LearnedItems() > 0 then P.ScanLearned() end
end
-- a moment after opening: Auctionator makes its frames and starts its own autoscan, if you use it, two seconds in
ns.On("AH_SHOW", function() ns.Later("autoscan", 3, P.AutoScan) end)
ns.On("LOGIN", function()
	local a = Auctionator
	if type(a) ~= "table" or type(a.EventBus) ~= "table" or not a.IncrementalScan or not a.FullScan then return end
	ns.db.scanned = ns.db.scanned or {}
	if not ns.db.scanned.Auctionator then   -- first time: what Auctionator remembers itself
		local st = type(a.SavedState) == "table" and a.SavedState or {}
		ns.db.scanned.Auctionator = math.max(st.TimeOfLastBrowseScan or 0, st.TimeOfLastReplicateScan or 0)
	end
	ns.SafeCall(a.EventBus.Register, a.EventBus, { ReceiveEvent = function()
		scanned("Auctionator")
		ns.Later("autoscan", 1, P.AutoScan)
	end }, { a.IncrementalScan.Events.ScanComplete, a.FullScan.Events.ScanComplete })
end)

function P.Start()
	if not P.ahOpen or scanning then return end
	scanning = #queue > 0
	if scanning then nextQuery()
	elseif (P.skipped or 0) > 0 then ns.Print(L.SCAN_ALL_FRESH) end
end

function P.IsScanning() return scanning, #queue end

function P.Track(spell, on)
	if on == nil then on = not ns.db.tracked[spell] end
	ns.db.tracked[spell] = on or nil
	ns.Fire("TRACKED", spell)
	return on
end

-------------------------------------------------------------------------------
-- Eventos de la subasta
-------------------------------------------------------------------------------
local f = CreateFrame("Frame")
P.eventFrame = f
for _, e in ipairs({ "AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED", "COMMODITY_SEARCH_RESULTS_UPDATED",
	"ITEM_SEARCH_RESULTS_UPDATED", "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED", "AUCTION_ITEM_LIST_UPDATE",
	"AUCTION_HOUSE_THROTTLED_SYSTEM_READY", "AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED", "AUCTION_HOUSE_BROWSE_RESULTS_ADDED" }) do
	pcall(f.RegisterEvent, f, e)
end
f:SetScript("OnEvent", function(_, e, a)
	if e == "AUCTION_HOUSE_SHOW" then
		P.ahOpen = true
		ns.Fire("AH_SHOW")
	elseif e == "AUCTION_HOUSE_CLOSED" then
		P.ahOpen = false
		scanning, current, batch, waitingReady = false, nil, nil, false
		wipe(queue)
		prog.total, prog.done = 0, 0
		ns.Fire("AH_CLOSE")
	elseif e == "COMMODITY_SEARCH_RESULTS_UPDATED" then
		local id = ns.Plain(a)
		if id then
			local was = current == id
			finishItem(id, commodityResults(id))
			if was then schedule() end
		end
	elseif e == "ITEM_SEARCH_RESULTS_UPDATED" then
		local key = a
		local id = type(key) == "table" and ns.Plain(key.itemID)
		if id then
			local was = current == id
			finishItem(id, itemResults(key))
			if was then schedule() end
		end
	elseif (e == "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED" or e == "AUCTION_HOUSE_BROWSE_RESULTS_ADDED") and batch then
		readBatch()
	elseif e == "AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED" then
		if scanning then P.OnDropped() end
	elseif e == "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED" then
		-- precios mínimos de lo que el jugador busca a mano (solo reactivos y productos conocidos)
		local res = ns.SafeCall(C_AuctionHouse.GetBrowseResults)
		if type(res) == "table" then
			for _, r in ipairs(res) do
				local id = r.itemKey and ns.Plain(r.itemKey.itemID)
				local mp = ns.Plain(r.minPrice)
				local pick = P.pendingPick
				if pick and pick.id == id and GetTime() - pick.t < 8 then
					-- (1.22.10) clic en la lista de la compra: abre ese objeto (su lista de subastas) y su precio se actualiza
					P.pendingPick = nil
					if mp then P.Record(id, mp, mp, ns.Plain(r.totalQuantity)) end
					local ahf = _G.AuctionHouseFrame
					if ahf and ahf.SelectBrowseResult then
						C_Timer.After(0, function() pcall(ahf.SelectBrowseResult, ahf, r) end)
					end
				elseif id and mp and (ns.ReagentUses[id] or ns.ProductRecipes[id]) and not (ns.db.prices[id] and ns.db.prices[id].h[1] and time() - ns.db.prices[id].h[#ns.db.prices[id].h].t < 3600) then
					P.Record(id, mp, mp, ns.Plain(r.totalQuantity))
				end
			end
		end
	elseif e == "AUCTION_ITEM_LIST_UPDATE" then
		if current and GetNumAuctionItems then
			local n = ns.SafeCall(GetNumAuctionItems, "list") or 0
			local list = {}
			for i = 1, n do
				local _, _, count, _, _, _, _, _, _, buyout, _, _, _, _, _, _, itemID = ns.SafeCall(GetAuctionItemInfo, "list", i)
				if itemID == current and buyout and buyout > 0 then
					list[#list + 1] = { unit = buyout / math.max(1, count or 1), qty = count or 1 }
				end
			end
			finishItem(current, list)
			C_Timer.After(0.3, nextQuery)
		end
	elseif e == "AUCTION_HOUSE_THROTTLED_SYSTEM_READY" then
		if waitingReady or (scanning and not current and not batch) then waitingReady = false nextQuery() end
	end
end)
