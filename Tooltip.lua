-- MasterCrafter Forever · en el tooltip de cada objeto del juego, bajo el nombre del addon: el favor de los
-- cajones, la reputación de las libranzas y las recetas en las que se usa como material
local ADDON, ns = ...
local L, W = ns.L, ns.W
local T = {}
ns.Tooltip = T

local MAX = 5

-- [objeto] = { hechizos de las recetas que lo usan }
local index
function T.Index()
	if index then return index end
	index = {}
	for skill, spells in pairs(ns.Recipes or {}) do
		for spell in pairs(spells) do
			local rec = ns.GetRecipe(spell)
			for _, r in ipairs(rec and rec.reagents or {}) do
				index[r.id] = index[r.id] or {}
				table.insert(index[r.id], spell)
			end
		end
	end
	for _, list in pairs(index) do
		table.sort(list, function(a, b)
			local ra, rb = ns.GetRecipe(a), ns.GetRecipe(b)
			if (ra.req or 0) ~= (rb.req or 0) then return (ra.req or 0) > (rb.req or 0) end
			return a < b
		end)
	end
	return index
end

function T.RecipesFor(id) return id and T.Index()[id] or nil end

local function itemID(tt, data)
	local id = data and ns.Plain(data.id)
	if id then return id end
	if tt.GetItem then
		local _, link = tt:GetItem()
		link = ns.Plain(link)
		if type(link) == "string" then return tonumber(link:match("item:(%d+)")) end
	end
end

-- (1.17.16) Todo lo de MasterCrafter en el tooltip va junto, bajo su nombre con el logo a la izquierda
local LOGO = "|TInterface\\AddOns\\MasterCrafterForever\\Media\\icon:16:16|t "
local IND = "    "
local function header(tt, st)
	if st.h then return end
	st.h = true
	if st.compact then return end
	local ar, ag, ab = W.Accent()
	tt:AddLine(" ")
	tt:AddLine(LOGO .. "MasterCrafter Forever", ar, ag, ab)
end
T.Header = header

-- (1.22.3) modo compacto (por defecto): una línea por cosa, con el logo en la primera; Mayús enseña el detalle
function T.Compact()
	if IsShiftKeyDown and IsShiftKeyDown() then return false end
	return (ns.P.general.tooltipMode or "COMPACT") == "COMPACT"
end
local function lead(st)
	if not st.compact then return IND end
	if st.lg then return IND .. "  " end   -- alineado con el texto tras el logo
	st.lg = true
	return LOGO
end

-- (1.17.14) cajones saqueados: el favor de los mercaderes que da lleno
function T.AddCrate(tt, id, st)
	local c = id and ns.Crates and ns.Crates[id]
	-- (1.22.11) el cajón ya lleno (sellado) también dice el favor que da al entregarlo
	local sealed = not c and id and ns.SealedCrates and ns.SealedCrates[id]
	c = c or sealed
	if not c or not c.f then return end
	st = st or {}
	header(tt, st)
	tt:AddDoubleLine(lead(st) .. L.CRATE_FAVOR, "+" .. c.f .. " " .. ns.FavorIcon(13), 1, 0.82, 0, 1, 1, 1)
	if st.compact or sealed then return end
	tt:AddLine(IND .. L.CRATE_ALT_TIP, 0.6, 0.6, 0.6)
end

-- (1.17.17) Alt + clic en un cajón saqueado (bolsas, enlaces…): a la lista de la compra con sus lotes
function T.OnModifiedItemClick(link)
	if not (IsAltKeyDown and IsAltKeyDown()) or (IsShiftKeyDown and IsShiftKeyDown()) or (IsControlKeyDown and IsControlKeyDown()) then return end
	local id = type(link) == "string" and tonumber(link:match("item:(%d+)"))
	if not id then return end
	if ns.Crates and ns.Crates[id] then
		ns.Shopping.AddCrate(id)
		ns.Print(string.format(L.WRIT_ADDED, W.ItemName(id) or ("#" .. id)))
		return
	end
	-- (1.17.21) libranza: lo que pide; la receta si la sabes, si no el objeto
	local w = T.WritFor and T.WritFor(id)
	if w then T.AddWritNeeds(w) end
end

-- lo que pide una libranza a la lista de la compra: la receta si la sabes; si no, el objeto
function T.AddWritNeeds(w)
	-- (1.18.5) la libranza entra en la lista con su objeto debajo; si sabes fabricarlo, también la receta
	if w.q or ns.Writs then
		local q = w.q
		if not q then for k, v in pairs(ns.Writs) do if v == w then q = k break end end end
		if q then ns.Shopping.AddWrit(q) end
	end
	for _, d in ipairs(w.d or {}) do
		local spell
		for _, sp in ipairs(ns.ProductRecipes[d[1]] or {}) do
			if ns.IsKnown(sp) then spell = sp break end
		end
		if spell then
			local rec = ns.GetRecipe(spell)
			local per = math.max(1, rec and rec.qty or 1)
			ns.Shopping.Set(spell, (ns.Shopping.Quantity(spell) or 0) + math.ceil(d[2] / per))
			ns.Print(string.format(L.WRIT_ADDED, W.SpellName(spell)))
		end
	end
end
if hooksecurefunc and HandleModifiedItemClick then
	pcall(hooksecurefunc, "HandleModifiedItemClick", function(link) pcall(T.OnModifiedItemClick, ns.Plain(link)) end)
end

-- (1.17.14) libranzas del artesano: la reputación que dan con la facción de comercio
local writByItem
function T.WritFor(id)
	if not id or not ns.Writs then return nil end
	if not writByItem then
		writByItem = {}
		for _, w in pairs(ns.Writs) do writByItem[w.w] = w end
	end
	return writByItem[id]
end
function T.AddWrit(tt, id, st)
	if not id or not ns.Writs then return end
	if not writByItem then
		writByItem = {}
		for _, w in pairs(ns.Writs) do writByItem[w.w] = w end
	end
	local w = T.WritFor(id)
	if not w then return end
	st = st or {}
	header(tt, st)
	local fac = ns.WritView and select(1, ns.WritView.Reputation()) or L.REPUTATION
	tt:AddDoubleLine(lead(st) .. fac, string.format(L.WRIT_REP, w.rep or 0), 1, 0.82, 0, 0.25, 0.86, 0.35)
	if st.compact then return end
	-- (1.17.22) lo que pide la libranza y su precio en subasta (el último escaneado)
	for _, d in ipairs(w.d or {}) do
		local name = W.ItemName(d[1]) or ("#" .. d[1])
		local ah = ns.Prices.AH(d[1])
		local known = false
		for _, sp in ipairs(ns.ProductRecipes[d[1]] or {}) do if ns.IsKnown(sp) then known = true break end end
		tt:AddDoubleLine(IND .. L.WRIT_NEEDS .. " |T" .. W.ItemIcon(d[1]) .. ":12:12|t " .. name .. (d[2] > 1 and (" ×" .. d[2]) or "") ..
			(known and (" |cff40bf40(" .. L.WRIT_YOU_CRAFT .. ")|r") or ""),
			ah and ns.Coins(ah * d[2], false, true, true) or (L.SRC_AH .. " ?"), 1, 0.82, 0, 1, 1, 1)
	end
	tt:AddLine(IND .. L.WRIT_ALT_TIP, 0.6, 0.6, 0.6)
end

-- recetas en las que se usa el objeto (las 5 de habilidad más alta; con Mayús, todas)
function T.Add(tt, id, st)
	if not id or ns.P.general.tooltipRecipes == false then return end
	local list = T.RecipesFor(id)
	if not list or #list == 0 then return end
	st = st or {}
	header(tt, st)
	local all = IsShiftKeyDown and IsShiftKeyDown()
	local used = string.format(L.TT_USED_IN, #list):gsub("^%l", string.upper)
	if st.compact then
		tt:AddDoubleLine(lead(st) .. used, L.TT_SHIFT_DETAIL, 1, 0.82, 0, 0.5, 0.5, 0.5)
		return
	end
	tt:AddLine(IND .. used, 1, 0.82, 0)
	local n = all and #list or math.min(MAX, #list)
	for i = 1, n do
		local rec = ns.GetRecipe(list[i])
		local name = W.SpellName(list[i]) or ("#" .. list[i])
		local icon = ns.PROF_ICON[rec.skill] or 134400
		local rank = ns.SkillOf(rec.skill)
		local r, g, b = 0.9, 0.9, 0.9
		if rank then
			local color, chance = ns.Difficulty(rec, rank)
			r, g, b = ns.TextChanceColor(color, chance)
		end
		local mark = ns.IsKnown(list[i]) and " |TInterface\\RaidFrame\\ReadyCheck-Ready:12:12|t" or ""
		tt:AddDoubleLine(IND .. IND .. "|T" .. icon .. ":12:12|t " .. name .. mark, tostring(rec.req or "?"), r, g, b, 0.6, 0.6, 0.6)
	end
	if #list > MAX then
		tt:AddLine(IND .. IND .. (all and L.TT_SHIFT_LESS or string.format(L.TT_SHIFT_MORE, #list - MAX)), 0.6, 0.6, 0.6)
	end
end

local function onItem(tt, data)
	if tt ~= GameTooltip and tt ~= ItemRefTooltip then return end
	local ok, id = pcall(itemID, tt, data)
	if ok and id then
		local st = { compact = T.Compact() }
		pcall(T.AddCrate, tt, id, st)
		pcall(T.AddWrit, tt, id, st)
		pcall(T.Add, tt, id, st)
		if st.h then tt:Show() end
	end
end

-- ganchos: el sistema de tooltips nuevo del juego o el de siempre
if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
	pcall(TooltipDataProcessor.AddTooltipPostCall, Enum.TooltipDataType.Item, onItem)
else
	for _, tt in ipairs({ GameTooltip, ItemRefTooltip }) do
		if tt and tt.HookScript then pcall(tt.HookScript, tt, "OnTooltipSetItem", function(self) onItem(self) end) end
	end
end

-- Mayús: se vuelve a pintar el tooltip con todas (o con 5 al soltarla)
local ev = CreateFrame("Frame")
pcall(ev.RegisterEvent, ev, "MODIFIER_STATE_CHANGED")
ev:SetScript("OnEvent", function(_, _, key)
	if not (key == "LSHIFT" or key == "RSHIFT") then return end
	if GameTooltip:IsShown() and GameTooltip.GetItem and select(2, GameTooltip:GetItem()) then
		if GameTooltip.RefreshData then pcall(GameTooltip.RefreshData, GameTooltip) end
	end
end)
T.eventFrame = ev
