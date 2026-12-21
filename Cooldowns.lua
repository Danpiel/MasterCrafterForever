-- MasterCrafter Forever · cooldowns largos de profesión (Tela lunar, transmutaciones, Salero) de todos tus
-- personajes: cuándo vuelven a estar disponibles, en la lista de alters, y un aviso en pantalla con un
-- timbre suave cuando ya se pueden hacer (se mueve con Mayús + arrastrar).
local ADDON, ns = ...
local L, W = ns.L, ns.W
local CD = {}
ns.Cooldowns = CD

-- Grupos: hechizos que comparten el mismo cooldown (o un objeto que se usa) y el objeto que dan
CD.GROUPS = {
	{ key = "MOONCLOTH", spells = { 18560 }, product = 14342, hours = 95 },
	{ key = "TRANSMUTE", spells = { 17187, 1317279, 17559, 17560, 17561, 17562, 17563, 17564, 17565, 17566, 11479, 11480 }, hours = 47 },
	{ key = "SALT", item = 15846, product = 15409, hours = 71 },   -- Salero (requiere Peletería 250)
}
local GCD = 2   -- un cooldown de menos de esto es el global: está disponible
local DAYS_K = { "WD_SUN", "WD_MON", "WD_TUE", "WD_WED", "WD_THU", "WD_FRI", "WD_SAT" }

local function now() return time and time() or 0 end
-- (1.22.12) GetTime() cuenta desde que se encendió el PC: si se reinicia con un cooldown en marcha, el juego
-- da su inicio 2^32 ms (~49,7 días) por delante. Se deshace ese salto y se arreglan las horas ya guardadas.
local WRAP = 2 ^ 32 / 1000
local function maxLeft(g) return ((g.hours or 24) + 25) * 3600 end
CD.WRAP = WRAP

-- Cooldown restante (en segundos) de un hechizo u objeto del personaje actual
local function remaining(spell, item)
	local start, dur
	if spell then
		if C_Spell and C_Spell.GetSpellCooldown then
			local info = ns.SafeCall(C_Spell.GetSpellCooldown, spell)
			if type(info) == "table" then start, dur = ns.Plain(info.startTime), ns.Plain(info.duration) end
		elseif GetSpellCooldown then
			start, dur = ns.SafeCall(GetSpellCooldown, spell)
		end
	elseif item then
		local f = (C_Container and C_Container.GetItemCooldown) or GetItemCooldown
		if f then start, dur = ns.SafeCall(f, item) end
	end
	start, dur = tonumber(start) or 0, tonumber(dur) or 0
	local rem = 0
	if dur > GCD and start > 0 then
		local t = GetTime and GetTime() or 0
		if start > t + WRAP / 2 then start = start - WRAP end
		rem = math.max(0, start + dur - t)
	end
	-- el de la receta (el juego lo da con la profesión abierta): manda si es mayor
	local reliable = rem > 0
	-- (local fix) not from someone else's profession (a link from chat): that cooldown is theirs
	if spell and C_TradeSkillUI and C_TradeSkillUI.GetRecipeCooldown and not ns.ViewingOther() then
		local r = ns.SafeCall(C_TradeSkillUI.GetRecipeCooldown, spell)
		r = tonumber(ns.Plain(r))
		if r and r > WRAP / 2 then r = math.max(0, r - WRAP) end
		if r then
			-- (1.21.2) el de la receta es el bueno: el del hechizo puede venir desfasado (un día de más)
			reliable = true
			rem = r
		end
	end
	return rem, reliable
end
CD.Remaining = remaining

local function owns(item)
	local n = C_Item and C_Item.GetItemCount and ns.SafeCall(C_Item.GetItemCount, item, true) or (W.Count and W.Count(item)) or 0
	return (tonumber(n) or 0) > 0
end

-- Lee los cooldowns del personaje actual y los guarda (con la hora a la que vuelven a estar disponibles)
-- horas guardadas imposibles (más lejos que el cooldown entero): se les quita el salto o se olvidan
function CD.Repair()
	local t = now()
	for _, c in pairs(ns.db and ns.db.chars or {}) do
		for _, g in ipairs(CD.GROUPS) do
			local e = type(c) == "table" and c.cd and c.cd[g.key]
			if e and e.ready and e.ready - t > maxLeft(g) then
				local fixed = e.ready - math.floor(WRAP + 0.5)
				if fixed - t <= maxLeft(g) then e.ready = fixed else e.ready, e.verified = nil, nil end
			end
		end
	end
end

function CD.Scan()
	CD.Repair()
	local c = ns.Char()
	c.cd = c.cd or {}
	for _, g in ipairs(CD.GROUPS) do
		local spell, product
		if g.spells then
			for _, sp in ipairs(g.spells) do
				if ns.IsKnown(sp) then spell = sp break end
			end
			if spell then
				local rec = ns.GetRecipe(spell)
				product = g.product or (rec and rec.product)
			end
		end
		-- solo si el personaje tiene aprendida la receta (el Salero: Peletería 250 o más y tenerlo)
		local lw = c.prof and c.prof[165] and (c.prof[165].rank or 0) or 0
		local active = spell or (g.item and lw >= 250 and owns(g.item))
		if active then
			local rem, reliable = remaining(spell, not spell and g.item or nil)
			if g.item and not spell then reliable = true end   -- el del objeto siempre es fiable
			if rem > maxLeft(g) then rem, reliable = 0, false end   -- lectura imposible: no se guarda
			local e = c.cd[g.key] or {}
			if rem > 0 then
				e.ready, e.verified = now() + math.floor(rem + 0.5), true
			elseif reliable then
				-- el juego dice que está disponible: solo se cree si no hay una hora futura guardada
				if not e.ready or e.ready <= now() + 60 then e.ready, e.verified = math.min(e.ready or now(), now()), true end
			end
			-- (1.15.11) con una lectura vacía no fiable no se toca lo guardado (antes salía «disponible» sin serlo)
			e.spell, e.item, e.product = spell, g.item, product or g.product
			c.cd[g.key] = e
		else
			c.cd[g.key] = nil
		end
	end
end

-- Nombre del objeto o de la transmutación
function CD.Label(e)
	if not e then return "?" end
	if e.spell and not e.product then return W.SpellName(e.spell) or "?" end
	return (e.product and W.ItemName(e.product)) or (e.spell and W.SpellName(e.spell)) or "?"
end
local function qualityColor(id)
	local q = id and ns.Items and ns.Items[id] and ns.Items[id][4]
	q = q or (id and C_Item and C_Item.GetItemQualityByID and ns.SafeCall(C_Item.GetItemQualityByID, id))
	local col = q and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
	if col and col.hex then return col.hex end
	return "|cffffffff"
end
local function classColored(c)
	local col = c.class and ((C_ClassColor and C_ClassColor.GetClassColor and C_ClassColor.GetClassColor(c.class)) or (RAID_CLASS_COLORS and RAID_CLASS_COLORS[c.class]))
	local name = c.name or "?"
	if col and col.r then
		return string.format("|cff%02x%02x%02x%s|r", math.floor(col.r * 255), math.floor(col.g * 255), math.floor(col.b * 255), name)
	end
	return name
end
CD.ClassColored = classColored

-- Grupo de cooldown de una receta (o nil)
function CD.GroupOf(spell)
	for _, g in ipairs(CD.GROUPS) do
		for _, sp in ipairs(g.spells or {}) do if sp == spell then return g end end
	end
end
-- «jueves - 21:40 (en 2 d 5 h)»
-- (1.21.2) cuánto falta («en 9 h 12 min») y, si así lo eliges, también el día y la hora
function CD.Left(ready)
	local rem = math.max(0, ready - now())
	local days, hours, mins = math.floor(rem / 86400), math.floor(rem % 86400 / 3600), math.floor(rem % 3600 / 60)
	return days > 0 and string.format(L.CD_LEFT_DH, days, hours) or string.format(L.CD_LEFT_HM, hours, mins)
end
function CD.DateText(ready)
	local d = date and date("*t", ready)
	return d and (L[DAYS_K[d.wday]] .. " - " .. string.format("%02d:%02d", d.hour, d.min)) or "?"
end
-- texto corto para las listas: lo que falta (por defecto) o el día y la hora
function CD.WhenShort(ready)
	if (ns.P.general.cdFormat or "LEFT") == "DATE" then return CD.DateText(ready) end
	return CD.Left(ready)
end
function CD.When(ready)
	if (ns.P.general.cdFormat or "LEFT") == "DATE" then return CD.DateText(ready) .. " (" .. CD.Left(ready) .. ")" end
	return CD.Left(ready)
end
-- Texto del cartel de la receta (personaje actual)
function CD.BannerText(spell)
	local g = CD.GroupOf(spell)
	if not g then return nil end
	local e = ns.Char().cd and ns.Char().cd[g.key]
	if not ns.IsKnown(spell) or not e then return string.format(L.CD_BANNER_INFO, g.hours or 0), "info" end
	if not e.verified or not e.ready then return L.CD_BANNER_UNKNOWN, "info" end
	if (e.ready or 0) <= now() then return L.CD_BANNER_READY, "ready" end
	if (ns.P.general.cdFormat or "LEFT") == "DATE" then return string.format(L.CD_BANNER_WAIT, CD.When(e.ready)), "wait" end
	return string.format(L.CD_BANNER_LEFT, CD.Left(e.ready)), "wait"
end

-- Líneas para la ficha de un alter: «Próximo X disponible: lunes - 14:30» o «X está disponible para creación»
local DAYS = DAYS_K
-- Cooldowns de tus otros personajes, para Inicio: «Tu alter X tiene disponible Y» o «… el jueves - 21:40»
function CD.AltLines(max)
	local out, me, t = {}, ns.CharKey(), now()
	local list = {}
	for key, c in pairs(ns.db.chars or {}) do
		if key ~= me then
			for _, g in ipairs(CD.GROUPS) do
				local e = c.cd and c.cd[g.key]
				if e and e.verified and e.ready then list[#list + 1] = { c = c, e = e } end
			end
		end
	end
	table.sort(list, function(a, b) return (a.e.ready or 0) < (b.e.ready or 0) end)
	for i, x in ipairs(list) do
		if max and i > max then break end
		local name = "|T" .. CD.Icon(x.e) .. ":16:16|t " .. qualityColor(x.e.product) .. CD.Label(x.e) .. "|r"
		if (x.e.ready or 0) <= t then
			out[#out + 1] = string.format(L.CD_ALT_READY, classColored(x.c), name)
		else
			local when = CD.WhenShort(x.e.ready)
			out[#out + 1] = string.format(L.CD_ALT_WAIT, classColored(x.c), name, when)
		end
	end
	return out, list
end

-- Icono del objeto (o del hechizo) de un cooldown
function CD.Icon(e)
	if not e then return 134400 end
	return (e.product and W.ItemIcon(e.product)) or (e.spell and ns.SafeCall(C_Spell and C_Spell.GetSpellTexture, e.spell)) or 134400
end
-- Cooldowns guardados de un personaje (en el orden de los grupos)
function CD.Entries(c)
	local out = {}
	for _, g in ipairs(CD.GROUPS) do
		local e = c.cd and c.cd[g.key]
		if e then out[#out + 1] = e end
	end
	return out
end
function CD.Lines(c, withIcons)
	local out = {}
	for _, g in ipairs(CD.GROUPS) do
		local e = c.cd and c.cd[g.key]
		if e then
			local name = qualityColor(e.product) .. CD.Label(e) .. "|r"
			if withIcons then name = "|T" .. CD.Icon(e) .. ":16:16|t " .. name end
			if not e.verified or not e.ready then
				out[#out + 1] = string.format(L.CD_UNKNOWN, name)
			elseif (e.ready or 0) <= now() then
				out[#out + 1] = "|cff4cd17a" .. string.format(L.CD_READY, name) .. "|r"
			else
				local when = CD.WhenShort(e.ready)
				out[#out + 1] = string.format(L.CD_NEXT, name, when)
			end
		end
	end
	return out
end

-------------------------------------------------------------------------------
-- Aviso en pantalla
-------------------------------------------------------------------------------
local f
local queue = {}
local function build()
	f = CreateFrame("Frame", "MasterCrafterForeverCooldownAlert", UIParent, "BackdropTemplate")
	f:SetSize(460, 92)
	f:SetFrameStrata("HIGH")
	f:SetClampedToScreen(true)
	f:SetMovable(true)
	f:EnableMouse(true)
	f:RegisterForDrag("LeftButton")
	f:SetScript("OnDragStart", function(self) if IsShiftKeyDown and IsShiftKeyDown() then self:StartMoving() self.moving = true end end)
	f:SetScript("OnDragStop", function(self)
		if not self.moving then return end
		self.moving = false
		self:StopMovingOrSizing()
		local x, y = self:GetLeft(), self:GetTop()
		if x and y then ns.db.cdAlertPos = { x = x, y = y } end
	end)
	f.icon = f:CreateTexture(nil, "ARTWORK")
	f.icon:SetSize(44, 44)
	f.icon:SetPoint("LEFT", 16, 0)
	f.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	f.text = W.Text(f, 13, 1, 1, 1)
	f.text:SetPoint("TOPLEFT", f.icon, "TOPRIGHT", 12, 2)
	f.text:SetPoint("RIGHT", -30, 0)
	f.text:SetWordWrap(true)
	f.hint = W.Text(f, 11, 1, 0.82, 0)
	f.hint:SetPoint("TOPLEFT", f.text, "BOTTOMLEFT", 0, -6)
	f.close = W.Button(f, "×", 20, 20, function() CD.Next() end)
	f.close:SetPoint("TOPRIGHT", -6, -6)
	f:SetScript("OnMouseUp", function(self, btn)
		if self.moving or (IsShiftKeyDown and IsShiftKeyDown()) or btn ~= "LeftButton" then return end
		CD.OnClick()
	end)
	-- (local fix) «Click to create it now»: the click also opens the recipe's profession in the game (a
	-- secure button over the alert, all but its ×), so Create crafts at once. Shift + drag still moves it.
	f.hit = CreateFrame("Frame", nil, f)
	f.hit:SetPoint("TOPLEFT")
	f.hit:SetPoint("BOTTOMRIGHT", -30, 0)
	if ns.Book and ns.Book.OpenOver then
		f.openOver = ns.Book.OpenOver(f.hit, function()
			local item = f.cur
			if not item or item.key ~= ns.CharKey() or (IsShiftKeyDown and IsShiftKeyDown()) then return nil end
			return item.e and item.e.spell
		end, function(button) if button == "LeftButton" then CD.OnClick() end end)
	end
	f:Hide()
end

local function place()
	f:ClearAllPoints()
	local p = ns.db.cdAlertPos
	if p then f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", p.x, p.y) else f:SetPoint("CENTER", 0, 180) end
end

local function chime()
	local id = (SOUNDKIT and (SOUNDKIT.UI_70_ARTIFACT_FORGE_RELIC_PLACE or SOUNDKIT.ALARM_CLOCK_WARNING_2)) or 12867
	if PlaySound then pcall(PlaySound, id, "Master") end
end

function CD.ShowAlert(item)
	if not f then build() end
	f.cur = item
	local e, c = item.e, item.c
	W.Backdrop(f)
	place()
	f.icon:SetTexture((e.product and W.ItemIcon(e.product)) or (e.spell and ns.SafeCall(C_Spell and C_Spell.GetSpellTexture, e.spell)) or 134400)
	local name = qualityColor(e.product) .. CD.Label(e) .. "|r"
	f.text:SetText(string.format(L.CD_ALERT, classColored(c), name))
	local mine = item.key == ns.CharKey()
	f.hint:SetText(mine and L.CD_CLICK or "")
	f.close:Reskin()
	f:SetHeight(math.max(80, (f.text:GetStringHeight() or 30) + (mine and 26 or 8) + 30))
	f:Show()
	chime()
end
function CD.Next()
	if f then f:Hide() f.cur = nil end
	local item = table.remove(queue, 1)
	if item then CD.ShowAlert(item) end
end
function CD.OnClick()
	local item = f and f.cur
	if not item or item.key ~= ns.CharKey() then return end
	local e = item.e
	if e.spell and ns.Book and ns.Book.Select then ns.Book.Select(e.spell)
	elseif e.item then ns.Print(string.format(L.CD_USE_ITEM, W.ItemName(e.item) or "?")) end
	CD.Next()
end
function CD.IsShown() return f and f:IsShown() or false end
CD.Frame = function() return f end

-- Revisa todos los personajes de la cuenta y avisa de lo que ya está disponible (una vez por cooldown)
function CD.Check()
	if InCombatLockdown and InCombatLockdown() then return end
	local t = now()
	for key, c in pairs(ns.db.chars or {}) do
		for _, g in ipairs(CD.GROUPS) do
			local e = c.cd and c.cd[g.key]
			local on = ns.P.general["cdAlert" .. g.key] ~= false
			if e and on and e.verified and e.ready and e.ready <= t and e.announcedFor ~= e.ready then
				e.announcedFor = e.ready
				queue[#queue + 1] = { key = key, c = c, e = e }
			end
		end
	end
	if not CD.IsShown() then CD.Next() end
end

local ev = CreateFrame("Frame")
CD.eventFrame = ev
for _, e in ipairs({ "SPELL_UPDATE_COOLDOWN", "BAG_UPDATE_COOLDOWN", "TRADE_SKILL_SHOW" }) do pcall(ev.RegisterEvent, ev, e) end
pcall(ev.RegisterUnitEvent, ev, "UNIT_SPELLCAST_SUCCEEDED", "player")
ev:SetScript("OnEvent", function(_, e, unit, _, spell)
	if e == "UNIT_SPELLCAST_SUCCEEDED" then
		spell = ns.Plain(spell)
		local g = spell and CD.GroupOf(spell)
		if g then
			-- acabas de crearlo: disponible de nuevo dentro de su cooldown (lo exacto llega con la lectura)
			local c = ns.Char()
			c.cd = c.cd or {}
			local en = c.cd[g.key] or {}
			en.ready, en.verified, en.spell = now() + (g.hours or 24) * 3600, true, spell
			c.cd[g.key] = en
		end
	end
	-- se actualiza lo guardado (sin avisar) y se programa el aviso de su hora
	if C_Timer then C_Timer.After(0.5, function() CD.Scan() CD.Schedule() end) else CD.Scan() end
end)
-- (1.15.11) Solo se comprueba dos veces: al conectar con el personaje y cuando llega la hora de cada
-- cooldown (un temporizador por cada uno); solo se avisa si de verdad está disponible
local scheduled = {}
function CD.Schedule()
	if not C_Timer then return end
	local t = now()
	for key, c in pairs(ns.db.chars or {}) do
		for _, g in ipairs(CD.GROUPS) do
			local e = c.cd and c.cd[g.key]
			if e and e.verified and e.ready and e.ready > t then
				local id = key .. g.key .. e.ready
				if not scheduled[id] and e.ready - t < 7 * 86400 then
					scheduled[id] = true
					C_Timer.After(e.ready - t + 2, function() CD.Check() end)
				end
			end
		end
	end
end
ns.On("LOGIN", function()
	if C_Timer then
		C_Timer.After(5, function() CD.Scan() CD.Check() CD.Schedule() end)
	end
end)
