-- MasterCrafter Forever · Aviso de venta en la subasta (1.20): cuando sale en el chat «Ha aparecido un
-- comprador para tu …», una tarjeta como la de los saludos de FSC con el icono del objeto, su nombre en el
-- color de su calidad (borde y halo del mismo color), lo ganado (si sabemos a cuánto lo pusiste) y el
-- dinero que te espera en el buzón. Sonido a elegir (Kaching, subasta, monedas) con su volumen.
local ADDON, ns = ...
local L, W = ns.L, ns.W
local T = {}
ns.SaleToast = T

T.SOUNDS = {
	-- (1.20.1) caja registradora: sonido propio del addon (dev/arte/gen_kaching.py)
	KACHING = "Interface\\AddOns\\MasterCrafterForever\\Media\\kaching.ogg",
	AUCTION = (SOUNDKIT and SOUNDKIT.AUCTION_WINDOW_OPEN) or 5274,
	COINS = (SOUNDKIT and SOUNDKIT.LOOT_WINDOW_COIN_SOUND) or 120,
}
local CUT = 0.05   -- comisión de la subasta

local function P() return ns.P and ns.P.general or {} end
local function C() local c = ns.Char() c.ahPosts = c.ahPosts or {} return c end

-------------------------------------------------------------------------------
-- Lo que pones a la venta: objeto, cantidad y precio (para saber lo ganado al venderse)
-------------------------------------------------------------------------------
local function itemOf(loc)
	return loc and ns.Plain(ns.SafeCall(C_Item and C_Item.GetItemID, loc))
end
function T.RecordPost(id, qty, unit, commodity)
	if not id then return end
	local name = W.ItemName(id)
	if not name then return end
	C().ahPosts[name] = { id = id, qty = qty or 1, unit = unit, commodity = commodity, at = time and time() or 0 }
end
local AH = C_AuctionHouse
if hooksecurefunc and AH then
	if AH.PostItem then
		pcall(hooksecurefunc, AH, "PostItem", function(loc, _, qty, _, buyout)
			qty, buyout = ns.Plain(qty) or 1, ns.Plain(buyout)
			T.RecordPost(itemOf(loc), qty, buyout and math.floor(buyout / math.max(1, qty)), false)
		end)
	end
	if AH.PostCommodity then
		pcall(hooksecurefunc, AH, "PostCommodity", function(loc, _, qty, unit)
			T.RecordPost(itemOf(loc), ns.Plain(qty), ns.Plain(unit), true)
		end)
	end
end

-------------------------------------------------------------------------------
-- Dinero en el buzón: lo de verdad al abrirlo; mientras, se suma lo de cada venta
-------------------------------------------------------------------------------
function T.ScanMail()
	if not GetInboxNumItems then return end
	local n = ns.SafeCall(GetInboxNumItems) or 0
	local sum = 0
	for i = 1, n do
		local money = select(5, ns.SafeCall(GetInboxHeaderInfo, i))
		sum = sum + (tonumber(ns.Plain(money)) or 0)
	end
	C().mailMoney = sum
end
function T.MailMoney() return C().mailMoney or 0 end

-------------------------------------------------------------------------------
-- Sonido con su volumen (canal de diálogo: se sube o baja un momento y vuelve a como estaba)
-------------------------------------------------------------------------------
function T.PlaySound(key, volume)
	key = key or P().saleSound or "KACHING"
	if key == "NONE" or not PlaySound then return end
	local id = T.SOUNDS[key] or T.SOUNDS.KACHING
	local function play(channel)
		if type(id) == "string" then
			if PlaySoundFile then pcall(PlaySoundFile, id, channel) end
		else
			pcall(PlaySound, id, channel)
		end
	end
	local vol = math.max(0, math.min(100, tonumber(volume or P().saleVolume) or 60)) / 100
	local canDialog = GetCVar and SetCVar and GetCVar("Sound_EnableDialog") ~= "0"
	if canDialog then
		local old = GetCVar("Sound_DialogVolume")
		pcall(SetCVar, "Sound_DialogVolume", vol)
		play("Dialog")
		if C_Timer then C_Timer.After(2, function() pcall(SetCVar, "Sound_DialogVolume", old) end) end
	else
		play("SFX")
	end
end

-------------------------------------------------------------------------------
-- La tarjeta
-------------------------------------------------------------------------------
local card
local function build()
	local b = CreateFrame("Button", "MasterCrafterForeverSaleToast", UIParent)
	b:SetSize(330, 66)
	b:SetFrameStrata("HIGH")
	b:SetClampedToScreen(true)
	b:SetMovable(true)
	b:RegisterForDrag("LeftButton")
	b:RegisterForClicks("AnyUp")
	-- halo que late, borde y fondo (del color de la calidad)
	b.glow = b:CreateTexture(nil, "BACKGROUND", nil, -2)
	b.glow:SetPoint("TOPLEFT", -10, 10)
	b.glow:SetPoint("BOTTOMRIGHT", 10, -10)
	b.glow:SetTexture(W.WHITE)
	b.glow:SetBlendMode("ADD")
	b.edge = b:CreateTexture(nil, "BACKGROUND", nil, -1)
	b.edge:SetAllPoints()
	b.edge:SetTexture(W.WHITE)
	b.bg = b:CreateTexture(nil, "BACKGROUND", nil, 0)
	b.bg:SetPoint("TOPLEFT", 2, -2)
	b.bg:SetPoint("BOTTOMRIGHT", -2, 2)
	b.bg:SetColorTexture(0.10, 0.07, 0.03, 0.96)
	-- icono con borde de calidad
	b.iconEdge = b:CreateTexture(nil, "ARTWORK", nil, 0)
	b.iconEdge:SetSize(44, 44)
	b.iconEdge:SetPoint("LEFT", 11, 0)
	b.iconEdge:SetTexture(W.WHITE)
	b.icon = b:CreateTexture(nil, "ARTWORK", nil, 1)
	b.icon:SetSize(40, 40)
	b.icon:SetPoint("CENTER", b.iconEdge, "CENTER")
	b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	b.kick = W.Text(b, 11, 0.6, 0.57, 0.5)
	b.kick:SetPoint("TOPLEFT", b.iconEdge, "TOPRIGHT", 10, 1)
	b.name = W.Text(b, 14)
	b.name:SetPoint("TOPLEFT", b.kick, "BOTTOMLEFT", 0, -2)
	b.name:SetPoint("RIGHT", b, "RIGHT", -10, 0)
	b.name:SetWordWrap(false)
	b.money = W.Text(b, 12)
	b.money:SetPoint("TOPLEFT", b.name, "BOTTOMLEFT", 0, -3)
	b.money:SetPoint("RIGHT", b, "RIGHT", -10, 0)
	b.money:SetWordWrap(false)
	local ag = b.CreateAnimationGroup and b:CreateAnimationGroup()
	if ag then
		ag:SetLooping("BOUNCE")
		local a = ag:CreateAnimation("Alpha")
		if a then a:SetTarget(b.glow) a:SetFromAlpha(0.2) a:SetToAlpha(0.8) a:SetDuration(0.8) a:SetSmoothing("IN_OUT") end
		b.pulse = ag
	end
	b:SetScript("OnDragStart", function(self) if IsShiftKeyDown() then self:StartMoving() end end)
	b:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		local x, y = self:GetCenter()
		if x and y then ns.db.saleToastPos = { x = x, y = y } end
	end)
	b:SetScript("OnClick", function(self) self:Hide() end)
	b:SetScript("OnEnter", function(self)
		if not self.id then return end
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		pcall(GameTooltip.SetItemByID, GameTooltip, self.id)
		GameTooltip:AddLine(" ")
		GameTooltip:AddLine(L.SALE_HINT, 0.6, 0.6, 0.6)
		GameTooltip:Show()
	end)
	b:SetScript("OnLeave", function() GameTooltip:Hide() end)
	b:SetScript("OnUpdate", function(self, el)
		self.t = (self.t or 0) + (el or 0)
		local dur = tonumber(P().saleDuration) or 8
		if self.t > dur then
			local a = 1 - (self.t - dur) / 0.8
			if a <= 0 then self:Hide() return end
			self:SetAlpha(a)
		end
	end)
	b:Hide()
	card = b
	return b
end

local function place(b)
	b:ClearAllPoints()
	local p = ns.db.saleToastPos
	if p then b:SetPoint("CENTER", UIParent, "BOTTOMLEFT", p.x, p.y) else b:SetPoint("TOP", UIParent, "TOP", 0, -230) end
end

-- muestra el aviso: id (o nil), nombre, ganado (o nil)
function T.Show(id, name, earned)
	if P().saleToast == false then return end
	local b = card or build()
	-- (1.20.1) escala propia del aviso
	b:SetScale(W.Scale() * (tonumber(P().saleScale) or 100) / 100)
	b.id = id
	local q = id and select(3, ns.SafeCall(GetItemInfo, id))
	if not q and id and ns.Items and ns.Items[id] then q = ns.Items[id][4] end
	local col = (ITEM_QUALITY_COLORS and q and ITEM_QUALITY_COLORS[q]) or { r = 1, g = 0.82, b = 0 }
	b.glow:SetVertexColor(col.r, col.g, col.b, 0.5)
	b.edge:SetVertexColor(col.r, col.g, col.b, 1)
	b.iconEdge:SetVertexColor(col.r, col.g, col.b, 1)
	b.icon:SetTexture(id and W.ItemIcon(id) or "Interface\\ICONS\\INV_Misc_Coin_02")
	b.kick:SetText(L.SALE_KICK)
	b.name:SetText(name or "?")
	b.name:SetTextColor(col.r, col.g, col.b)
	local parts = {}
	if earned and earned > 0 then parts[#parts + 1] = string.format(L.SALE_EARNED, ns.Coins(earned, false, true)) end
	local mail = T.MailMoney()
	if mail > 0 then parts[#parts + 1] = ns.MC() .. string.format(L.SALE_MAIL, ns.Coins(mail, false, true)) .. "|r" end
	b.money:SetText(table.concat(parts, "   "))
	place(b)
	b.t = 0
	b:SetAlpha(1)
	b:Show()
	if b.pulse then b.pulse:Play() end
	T.PlaySound()
end
T.Frame = function() return card end

-------------------------------------------------------------------------------
-- «Ha aparecido un comprador para tu …»
-------------------------------------------------------------------------------
local soldPattern
local function pattern()
	if soldPattern then return soldPattern end
	local s = ERR_AUCTION_SOLD_S
	if type(s) ~= "string" then return nil end
	-- (1.20.2) el hueco puede ser %s o %1$s según el idioma
	local a, b = s:find("%%[%d%$]*s")
	if not a then return nil end
	local function esc(x) return (x:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1")) end
	soldPattern = "^" .. esc(s:sub(1, a - 1)) .. "(.+)" .. esc(s:sub(b + 1)) .. "$"
	return soldPattern
end

-- (1.20.2) un objeto se ha vendido: nombre o enlace del objeto. Se ignora si ya avisamos de él hace nada
-- (el juego puede mandar la misma venta por varios eventos)
local lastName, lastAt = nil, 0
function T.OnSold(what)
	what = ns.Plain(what)
	if type(what) ~= "string" or what == "" then return false end
	local id = tonumber(what:match("item:(%d+)"))
	local name = what:match("|h%[(.-)%]|h") or what
	local nowT = GetTime and GetTime() or 0
	if name == lastName and nowT - lastAt < 2 then return true end
	lastName, lastAt = name, nowT
	local rec = C().ahPosts[name]
	id = id or (rec and rec.id)
	local earned
	if rec and rec.unit then
		local qty = rec.commodity and 1 or (rec.qty or 1)
		earned = math.floor(rec.unit * qty * (1 - CUT) + 0.5)
		if not rec.commodity then C().ahPosts[name] = nil end   -- el objeto suelto ya se vendió entero
	end
	if not id and GetItemInfo then
		local _, link = ns.SafeCall(GetItemInfo, name)
		id = link and tonumber(tostring(link):match("item:(%d+)"))
	end
	if earned then C().mailMoney = T.MailMoney() + earned end
	T.Show(id, name, earned)
	return true
end

-- mensaje del chat «Ha aparecido un comprador para tu subasta de …» (cliente clásico)
function T.OnSystemMessage(msg)
	msg = ns.Plain(msg)
	local pat = type(msg) == "string" and pattern()
	local what = pat and msg:match(pat)
	if not what then return false end
	return T.OnSold(what)
end

-- (1.20.2) motor nuevo: la venta llega por los avisos de la subasta, no como mensaje del sistema
local function isSold(n)
	local E = Enum and Enum.AuctionHouseNotification
	return E and E.AuctionSold ~= nil and n == E.AuctionSold
end
function T.OnNotification(notification, text)
	notification = ns.Plain(notification)
	text = ns.Plain(text)
	local E = Enum and Enum.AuctionHouseNotification
	if not E or E.AuctionSold == nil then
		-- sin la lista de avisos: solo si el texto es la frase de «vendido»
		local pat = pattern()
		local inner = pat and type(text) == "string" and text:match(pat)
		return inner and T.OnSold(inner) or false
	end
	if not isSold(notification) then return false end
	if type(text) == "string" and text ~= "" then
		-- puede venir solo el objeto o la frase entera
		local pat = pattern()
		local inner = pat and text:match(pat)
		return T.OnSold(inner or text)
	end
	return false
end

local ev = CreateFrame("Frame")
T.eventFrame = ev
for _, e in ipairs({ "CHAT_MSG_SYSTEM", "AUCTION_HOUSE_SHOW_NOTIFICATION", "AUCTION_HOUSE_SHOW_FORMATTED_NOTIFICATION",
	"MAIL_SHOW", "MAIL_INBOX_UPDATE", "MAIL_CLOSED" }) do pcall(ev.RegisterEvent, ev, e) end
ev:SetScript("OnEvent", function(_, e, a1, a2)
	if e == "CHAT_MSG_SYSTEM" then pcall(T.OnSystemMessage, a1)
	elseif e == "AUCTION_HOUSE_SHOW_NOTIFICATION" or e == "AUCTION_HOUSE_SHOW_FORMATTED_NOTIFICATION" then pcall(T.OnNotification, a1, a2)
	else T.ScanMail() end
end)
