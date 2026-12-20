-- MasterCrafter Forever · encantar como el juego: elegir el objeto a encantar (equipado o en bolsas)
-- y encantarlo directamente, o pulsar Encantar sin objeto y hacer clic en él con el cursor
-- (bolsas, personaje o la casilla «No se comerciará» de la ventana de comercio).
-- El aviso «¿Reemplazar el encantamiento existente?» lo aceptas tú, como siempre.
local ADDON, ns = ...
local L, W = ns.L, ns.W
local E = {}
ns.Enchant = E

local SLOTS = { 1, 2, 3, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18 }

local function fromGUID(guid)
	if not guid then return nil end
	if Item and Item.CreateFromItemGUID then
		local it = Item:CreateFromItemGUID(guid)
		local loc = it and it.GetItemLocation and it:GetItemLocation()
		if loc then return loc end
	end
	return ns.SafeCall(C_Item and C_Item.GetItemLocation, guid)
end

local function describe(loc)
	if not loc then return nil end
	local link = ns.SafeCall(C_Item and C_Item.GetItemLink, loc)
	local icon = ns.SafeCall(C_Item and C_Item.GetItemIcon, loc)
	local name = ns.SafeCall(C_Item and C_Item.GetItemName, loc)
	local equipped = loc.IsEquipmentSlot and loc:IsEquipmentSlot()
	local id = ns.SafeCall(C_Item and C_Item.GetItemID, loc)
	local stack = id and ns.SafeCall(C_Item and C_Item.GetItemMaxStackSizeByID, id) or 1
	return { loc = loc, itemID = id, stackable = (stack or 1) > 1, link = link, icon = icon or 134400, name = name or link or "?", equipped = equipped and true or false,
		guid = ns.SafeCall(C_Item and C_Item.GetItemGUID, loc) }
end

-- Objetos que se pueden encantar con esta receta. Usa la lista del juego (la misma que su ventana de
-- profesiones) y, si no existe, el equipo puesto y las armas y armaduras de las bolsas.
function E.Targets(spell)
	local out, seen = {}, {}
	local guids = ns.SafeCall(C_TradeSkillUI and C_TradeSkillUI.GetEnchantItems, spell)
	if type(guids) == "table" and #guids > 0 then
		for _, g in ipairs(guids) do
			local d = describe(fromGUID(g))
			if d and not seen[d.guid or g] then seen[d.guid or g] = true out[#out + 1] = d end
		end
	else
		for _, slot in ipairs(SLOTS) do
			local loc = ItemLocation and ItemLocation.CreateFromEquipmentSlot and ItemLocation:CreateFromEquipmentSlot(slot)
			if loc and ns.SafeCall(C_Item and C_Item.DoesItemExist, loc) then out[#out + 1] = describe(loc) end
		end
		local nb = (NUM_BAG_SLOTS or 4)
		for bag = 0, nb do
			for slot = 1, (ns.SafeCall(C_Container and C_Container.GetContainerNumSlots, bag) or 0) do
				local loc = ItemLocation and ItemLocation.CreateFromBagAndSlot and ItemLocation:CreateFromBagAndSlot(bag, slot)
				if loc and ns.SafeCall(C_Item and C_Item.DoesItemExist, loc) then
					local id = ns.SafeCall(C_Item.GetItemID, loc)
					local _, _, _, _, _, classID = ns.SafeCall(C_Item.GetItemInfoInstant, id)
					if classID == 2 or classID == 4 then out[#out + 1] = describe(loc) end
				end
			end
		end
	end
	table.sort(out, function(a, b)
		if a.equipped ~= b.equipped then return a.equipped end
		return (a.name or "") < (b.name or "")
	end)
	return out
end

-- Objeto elegido para cada receta (se olvida si ya no existe)
local chosen = {}
function E.Chosen(spell)
	local d = chosen[spell]
	if d and d.loc and not ns.SafeCall(C_Item and C_Item.DoesItemExist, d.loc) then chosen[spell] = nil return nil end
	return chosen[spell]
end
function E.Choose(spell, d) chosen[spell] = d ns.Fire("DATA") end

local function dbg(...) if ns.debug then ns.Print("[encantar] " .. string.format(...)) end end

-- El juego no deja a un addon dar el objetivo con código (SpellStopTargeting está prohibido y
-- CraftEnchant ignora el objeto). Lo que sí deja es lo de las macros de siempre: lanzar el encantamiento
-- y «/use ranura» (o «/use bolsa hueco») en el mismo clic. Eso lo hace un botón seguro encima de Encantar.
function E.MacroFor(spell)
	local d = E.Chosen(spell)
	if not d or not d.loc then return nil end
	if d.loc.IsEquipmentSlot and d.loc:IsEquipmentSlot() then
		return "/use " .. d.loc:GetEquipmentSlot()
	elseif d.loc.GetBagAndSlot then
		local bag, slot = d.loc:GetBagAndSlot()
		if bag and slot then return "/use " .. bag .. " " .. slot end
	end
end

-- Lanzar el encantamiento (uno), como el botón del juego. Sin objeto elegido, el cursor queda esperando a
-- que hagas clic en el objeto (bolsas, personaje o casilla «No se comerciará» del comercio).
function E.Cast(rec)
	ns.pendingCraft = { spell = rec.spell, count = 1 }
	local ok, err = pcall(C_TradeSkillUI.CraftRecipe, rec.spell, 1)
	dbg("CraftRecipe(%s) ok=%s err=%s apuntando=%s macro=%s", tostring(rec.spell), tostring(ok), tostring(err),
		tostring(SpellIsTargeting and SpellIsTargeting() or false), tostring(E.MacroFor(rec.spell)))
	return ok
end

-- (1.9.9) Aplicar el encantamiento que espera objetivo al objeto elegido: como hacer clic en él con el
-- cursor (equipado: su casilla del personaje; en bolsas: su hueco)
function E.ApplyTo(d)
	local loc = d and d.loc
	if not loc then return false end
	local ok = false
	if loc.IsEquipmentSlot and loc:IsEquipmentSlot() then
		local slot = loc:GetEquipmentSlot()
		if slot and PickupInventoryItem then ok = pcall(PickupInventoryItem, slot) end
	elseif loc.GetBagAndSlot then
		local bag, slot = loc:GetBagAndSlot()
		-- (1.22.13) el objeto puede haberse movido de hueco desde que lo elegiste: se busca por su GUID
		if d.guid and C_Item and C_Item.GetItemGUID then
			local g = ns.SafeCall(C_Item.GetItemGUID, loc)
			if g ~= d.guid then
				local nl = fromGUID(d.guid)
				if nl and nl.GetBagAndSlot then bag, slot = nl:GetBagAndSlot() end
				dbg("el objeto cambió de hueco: ahora %s %s", tostring(bag), tostring(slot))
			end
		end
		local err
		if bag and slot and C_Container and C_Container.PickupContainerItem then ok, err = pcall(C_Container.PickupContainerItem, bag, slot) end
		dbg("bolsa %s hueco %s: ok=%s err=%s cursor=%s", tostring(bag), tostring(slot), tostring(ok), tostring(err),
			tostring(CursorHasItem and CursorHasItem() or false))
	end
	-- por si el objeto se hubiera quedado en el cursor en vez de recibir el encantamiento
	if CursorHasItem and CursorHasItem() and ClearCursor then ClearCursor() end
	return ok
end

-- Clic en Encantar: con un objeto puesto, se encanta ese; sin objeto, el cursor queda para elegirlo
-- (bolsas, personaje o la casilla «No se comerciará» del comercio)
function E.Craft(rec)
	local d = E.Chosen(rec.spell)
	E.watchErr = GetTime and GetTime() + 3 or nil
	E.Cast(rec)
	local targeting = SpellIsTargeting and SpellIsTargeting()
	if d and targeting then
		E.ApplyTo(d)
		targeting = SpellIsTargeting and SpellIsTargeting()
		dbg("objeto %s: sigue apuntando=%s", tostring(d.name), tostring(targeting))
	end
	if d and not targeting then return "TARGET" end
	return "CURSOR"
end

-- Botón seguro encima de Encantar: PreClick lanza el encantamiento y la macro «/use» lo aplica al objeto
-- (1.6.5) Va suelto en la pantalla (hijo de UIParent), colocado por coordenadas encima de Encantar: si
-- fuera hijo o estuviera anclado a la ventana, el juego protegería toda la ventana en combate (no se
-- podría abrir, cerrar ni mover). Al entrar en combate se esconde; al salir, vuelve a su sitio.
local overs = {}

-- (local fix) Strata and level of a secure button laid over a window's button. In the window's own strata it
-- was above the window only by its frame level, and a toplevel window is raised above every frame of its
-- strata at each click and each time it shows: with the secure button there, the window's level climbed by
-- about 60 every time, until the button could not go above it any more (level 9000) and Create took the
-- click itself («press Create again», again and again). Over a toplevel window the secure button now sits in
-- the strata above the window's, where the window's level does not count and raising it climbs nothing.
local STRATA_RANK = { BACKGROUND = 1, LOW = 2, MEDIUM = 3, HIGH = 4, DIALOG = 5, FULLSCREEN = 6,
	FULLSCREEN_DIALOG = 7, TOOLTIP = 8 }
local STRATA_UP = { BACKGROUND = "LOW", LOW = "MEDIUM", MEDIUM = "HIGH", HIGH = "DIALOG", DIALOG = "FULLSCREEN",
	FULLSCREEN = "FULLSCREEN_DIALOG", FULLSCREEN_DIALOG = "TOOLTIP" }
function E.Layer(s, bt, top)
	local strata = bt:GetFrameStrata() or "MEDIUM"
	if top and top ~= UIParent and top.IsToplevel and top:IsToplevel() then
		local ts = top:GetFrameStrata() or strata
		if (STRATA_RANK[strata] or 3) <= (STRATA_RANK[ts] or 3) then strata = STRATA_UP[ts] or strata end
	end
	s:SetFrameStrata(strata)
	s:SetFrameLevel(math.min(9000, math.max(top and top:GetFrameLevel() or 1, bt:GetFrameLevel() or 1) + 60))
end

function E.SecureOver(btn, getRec)
	local s = CreateFrame("Button", nil, UIParent, "SecureActionButtonTemplate")
	s.anchorBtn = btn
	overs[#overs + 1] = s
	s:RegisterForClicks("AnyUp", "AnyDown")
	s:SetAttribute("type", "macro")
	s:SetScript("PreClick", function(self, _, down)
		if down ~= nil and down ~= (GetCVarBool and GetCVarBool("ActionButtonUseKeyDown")) then return end
		local rec = getRec()
		if rec and not (InCombatLockdown and InCombatLockdown()) then E.Cast(rec) end
	end)
	s:SetScript("OnEnter", function() local f = btn:GetScript("OnEnter") if f then f(btn) end end)
	s:SetScript("OnLeave", function() local f = btn:GetScript("OnLeave") if f then f(btn) end end)
	s:Hide()
	-- encima del botón, por coordenadas (sin anclarse a la ventana)
	function s:Place()
		local bt = self.anchorBtn
		if not bt:IsVisible() or not bt:GetLeft() then self:Hide() return false end
		local sc = (bt:GetEffectiveScale() or 1) / (UIParent:GetEffectiveScale() or 1)
		self:ClearAllPoints()
		self:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", bt:GetLeft() * sc, bt:GetBottom() * sc)
		self:SetSize(bt:GetWidth() * sc, bt:GetHeight() * sc)
		local top = bt:GetParent()
		while top and top:GetParent() and top:GetParent() ~= UIParent do top = top:GetParent() end
		if top then E.Layer(self, bt, top) end   -- (local fix)
		return true
	end
	-- solo fuera de combate se puede cambiar
	function s:Sync(spell, enabled)
		if InCombatLockdown and InCombatLockdown() then return end
		if spell ~= nil or enabled ~= nil then self.spell, self.enabled = spell, enabled end
		-- (1.9.9) apagado: en Forever la macro no llegaba a apuntar y el juego pedía el objeto con el
		-- cursor. Ahora lo hace el propio clic de Encantar (E.Craft → E.ApplyTo)
		local m = (E.useSecure and self.enabled and self.spell) and E.MacroFor(self.spell) or nil
		self.mcfMacro = m
		self:SetAttribute("macrotext", m or "")
		if m and self:Place() then self:Show() else self:Hide() end
	end
	-- si el botón se desplaza (scroll del detalle), lo sigue
	s.t = 0
	s:SetScript("OnUpdate", function(self, el)
		self.t = self.t + (el or 0)
		if self.t < 0.2 then return end
		self.t = 0
		if not (InCombatLockdown and InCombatLockdown()) then self:Place() end
	end)
	-- la ventana se cierra o se mueve: el botón la sigue
	local top = btn:GetParent()
	while top and top:GetParent() and top:GetParent() ~= UIParent do top = top:GetParent() end
	if top and top.HookScript then
		top:HookScript("OnHide", function() if not (InCombatLockdown and InCombatLockdown()) then s:Hide() end end)
		top:HookScript("OnShow", function() s:Sync() end)
		top:HookScript("OnDragStop", function() s:Sync() end)
	end
	return s
end

-- (1.9.10) Botón seguro con una macro encima de otro botón (p. ej. «/cast Alquimia» sobre Crear para
-- abrir la profesión: abrirla desde un addon está protegido en Forever). macroFn() da la macro o nil.
function E.MacroOver(btn, macroFn, onPost)
	local s = CreateFrame("Button", nil, UIParent, "SecureActionButtonTemplate")
	s.anchorBtn = btn
	overs[#overs + 1] = s
	s:RegisterForClicks("AnyUp", "AnyDown")
	s:SetAttribute("type", "macro")
	s:SetScript("OnEnter", function() local f = btn:GetScript("OnEnter") if f then f(btn) end end)
	s:SetScript("OnLeave", function() local f = btn:GetScript("OnLeave") if f then f(btn) end end)
	s:Hide()
	s.Place = function(self)
		local bt = self.anchorBtn
		if not bt:IsVisible() or not bt:GetLeft() then self:Hide() return false end
		local sc = (bt:GetEffectiveScale() or 1) / (UIParent:GetEffectiveScale() or 1)
		self:ClearAllPoints()
		self:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", bt:GetLeft() * sc, bt:GetBottom() * sc)
		self:SetSize(bt:GetWidth() * sc, bt:GetHeight() * sc)
		local top = bt:GetParent()
		while top and top:GetParent() and top:GetParent() ~= UIParent do top = top:GetParent() end
		if top then
			-- (local fix) at least in the button's own strata: the profession tabs are HIGH, above the window,
			-- and in the window's strata this button stayed under them (a tab click never opened the
			-- profession); over a toplevel window, above the window's strata (E.Layer)
			E.Layer(self, bt, top)
		end
		return true
	end
	function s:Sync()
		if InCombatLockdown and InCombatLockdown() then return end
		local m = macroFn()
		self.mcfMacro = m
		self:SetAttribute("macrotext", m or "")
		if m and self:Place() then self:Show() else self:Hide() end
	end
	s.t = 0
	s:SetScript("OnUpdate", function(self, el)
		self.t = self.t + (el or 0)
		if self.t < 0.2 then return end
		self.t = 0
		if not (InCombatLockdown and InCombatLockdown()) then
			-- (1.21.2) si ha cambiado lo que hace falta (otra profesión elegida o abierta), se actualiza solo
			if macroFn() ~= self.mcfMacro then self:Sync() else self:Place() end
		end
	end)
	-- tras abrir la profesión con el botón, se vuelve a mirar en cuanto el juego la abre
	s:SetScript("PostClick", function(self, button, down)
		-- (local fix) it gets the press and the release: onPost once, for the one that ran the macro
		local ran = down == nil or not GetCVarBool or down == GetCVarBool("ActionButtonUseKeyDown")
		if onPost and ran then pcall(onPost, button) end
		if C_Timer then
			C_Timer.After(0.3, function() self:Sync() end)
			C_Timer.After(1, function() self:Sync() end)
		end
	end)
	local top = btn:GetParent()
	while top and top:GetParent() and top:GetParent() ~= UIParent do top = top:GetParent() end
	if top and top.HookScript then
		top:HookScript("OnHide", function() if not (InCombatLockdown and InCombatLockdown()) then s:Hide() end end)
		top:HookScript("OnShow", function() s:Sync() end)
	end
	-- al abrir o cerrar una profesión cambia si hace falta
	local ev = CreateFrame("Frame")
	for _, e in ipairs({ "TRADE_SKILL_SHOW", "TRADE_SKILL_CLOSE", "TRADE_SKILL_LIST_UPDATE" }) do pcall(ev.RegisterEvent, ev, e) end
	ev:SetScript("OnEvent", function()
		if C_Timer then C_Timer.After(0.2, function() s:Sync() end) else s:Sync() end
	end)
	-- (local fix) a hidden button gets no OnUpdate: while the button it covers is on screen, this frame
	-- brings it back as soon as it is needed (another profession chosen, the button placed late…)
	ev.t = 0
	ev:SetScript("OnUpdate", function(self, el)
		self.t = self.t + (el or 0)
		if self.t < 0.25 then return end
		self.t = 0
		if s:IsShown() or not btn:IsVisible() or (InCombatLockdown and InCombatLockdown()) then return end
		if macroFn() then s:Sync() end
	end)
	return s
end

-- en combate no se puede tocar un botón seguro: se esconde justo antes y vuelve al salir
local cev = CreateFrame("Frame")
pcall(cev.RegisterEvent, cev, "PLAYER_REGEN_DISABLED")
pcall(cev.RegisterEvent, cev, "PLAYER_REGEN_ENABLED")
cev:SetScript("OnEvent", function(_, e)
	for _, s in ipairs(overs) do
		if e == "PLAYER_REGEN_DISABLED" then s:Hide() else s:Sync() end
	end
end)
E.Overs = overs
E.combatFrame = cev

-- Menú para elegir el objeto
function E.OpenMenu(owner, rec, onPick)
	local targets = E.Targets(rec.spell)
	local function pick(d) E.Choose(rec.spell, d) if onPick then onPick(d) end end
	if MenuUtil and MenuUtil.CreateContextMenu then
		MenuUtil.CreateContextMenu(owner, function(_, root)
			root:CreateTitle(L.ENCH_PICK_TITLE)
			root:CreateRadio(L.ENCH_NONE, function() return E.Chosen(rec.spell) == nil end, function() pick(nil) end)
			for _, d in ipairs(targets) do
				local label = "|T" .. d.icon .. ":14:14|t " .. (d.link or d.name) .. (d.equipped and ("  " .. ns.MC() .. "" .. L.ENCH_EQUIPPED .. "|r") or "")
				root:CreateRadio(label, function() local c = E.Chosen(rec.spell) return c and c.guid == d.guid end, function() pick(d) end)
			end
		end)
	else
		-- sin menú del juego: rota entre «ninguno» y los objetos
		local cur, idx = E.Chosen(rec.spell), 0
		for i, d in ipairs(targets) do if cur and d.guid == cur.guid then idx = i end end
		pick(targets[idx + 1])
	end
	return targets
end

-- (1.22.13) depuración: el mensaje de error del juego justo después de pulsar Encantar
do
	local ef = CreateFrame("Frame")
	pcall(ef.RegisterEvent, ef, "UI_ERROR_MESSAGE")
	pcall(ef.RegisterEvent, ef, "ADDON_ACTION_BLOCKED")
	pcall(ef.RegisterEvent, ef, "ADDON_ACTION_FORBIDDEN")
	ef:SetScript("OnEvent", function(_, e, a, b)
		if not ns.debug or not E.watchErr or not GetTime or GetTime() > E.watchErr then return end
		dbg("%s: %s %s", e, tostring(ns.Plain(a)), tostring(ns.Plain(b)))
	end)
end
