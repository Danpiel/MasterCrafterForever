-- MasterCrafter Forever · barra de casteo propia (estilos Ellesmere, Clásica y Mínima)
-- Toma el color de la probabilidad de subir punto y añade el % al nombre al fabricar.
local ADDON, ns = ...
local L, W = ns.L, ns.W
local CB = {}
ns.CastBar = CB

local TEXTURES = {
	FLAT = W.WHITE,
	BLIZZARD = "Interface\\TargetingFrame\\UI-StatusBar",
	SMOOTH = "Interface\\RaidFrame\\Raid-Bar-Hp-Fill",
	GLOSS = "Interface\\PaperDollInfoFrame\\UI-Character-Skills-Bar",
}
CB.TEXTURES = TEXTURES

local bar          -- marco raíz
local cast         -- lanzamiento actual
local batch        -- lote de fabricación { spell, total, done, per }
local suppressed = {}
local previewing = false

-- Sin opciones: la barra es la integrada en el libro, con su aspecto por defecto
local function cfg() return ns.DEFAULTS.castbar end

-------------------------------------------------------------------------------
-- Barras ajenas: se ocultan con alfa 0 solo mientras la nuestra está activa
-------------------------------------------------------------------------------
local OTHER = { "PlayerCastingBarFrame", "CastingBarFrame", "ERB_CastBarFrame" }

local function hookOther(fr)
	if fr.mcfHooked then return end
	fr.mcfHooked = true
	hooksecurefunc(fr, "SetAlpha", function(self, a)
		if suppressed[self] and a and a > 0 and not self.mcfBusy then
			self.mcfBusy = true
			self:SetAlpha(0)
			self.mcfBusy = false
		end
	end)
	if fr.HookScript then
		fr:HookScript("OnShow", function(self)
			if suppressed[self] then self.mcfBusy = true self:SetAlpha(0) self.mcfBusy = false end
		end)
	end
end

local function suppressOthers(on)
	for _, name in ipairs(OTHER) do
		local fr = _G[name]
		if fr and fr.SetAlpha then
			if on and not suppressed[fr] then
				hookOther(fr)
				suppressed[fr] = fr:GetAlpha() or 1
				fr.mcfBusy = true
				fr:SetAlpha(0)
				fr.mcfBusy = false
			elseif not on and suppressed[fr] then
				local a = suppressed[fr]
				suppressed[fr] = nil
				-- si ya no lanzas nada, se devuelve transparente (como la deja Ellesmere en reposo) y escondida:
				-- con opacidad 1 su fondo vacío se veía en cuanto volvía a mostrarse (p. ej. al cerrar la ventana).
				-- La propia barra se pone a 1 al empezar el siguiente lanzamiento.
				local casting = ns.SafeCall(UnitCastingInfo, "player") ~= nil or ns.SafeCall(UnitChannelInfo, "player") ~= nil
				fr.mcfBusy = true
				fr:SetAlpha(casting and (a > 0 and a or 1) or 0)
				fr.mcfBusy = false
				if not casting and fr.Hide and not (InCombatLockdown and InCombatLockdown()) then pcall(fr.Hide, fr) end
				-- (1.11.1) al acabar de fabricar el juego aún da el lanzamiento por activo un momento: la barra
				-- ajena se quedaba visible y vacía (una sombra en medio de la pantalla). Se vuelve a mirar después.
				if casting and C_Timer then
					for _, t in ipairs({ 0.4, 1.2 }) do
						C_Timer.After(t, function() CB.HideIdleOther(fr) end)
					end
				end
			end
		end
	end
end
-- Barra ajena que se ha quedado a la vista sin lanzar nada: transparente y escondida
function CB.HideIdleOther(fr)
	if not fr or suppressed[fr] then return end
	local casting = ns.SafeCall(UnitCastingInfo, "player") ~= nil or ns.SafeCall(UnitChannelInfo, "player") ~= nil
	if casting then return end
	fr.mcfBusy = true
	fr:SetAlpha(0)
	fr.mcfBusy = false
	if fr.Hide and not (InCombatLockdown and InCombatLockdown()) then pcall(fr.Hide, fr) end
end
CB.SuppressOthers = suppressOthers

-------------------------------------------------------------------------------
-- Construcción visual
-------------------------------------------------------------------------------
-- Libro abierto y opción activa: la barra va dentro, abajo a la derecha (40 % del ancho)
local DOCK_H = 16
function CB.DockTarget()
	local c = cfg()
	local b = ns.Book and ns.Book.frame
	if c.dockBook ~= false and b and b:IsShown() then return b end
end

local function anchorDefault()
	local c = cfg()
	bar:ClearAllPoints()
	local dock = CB.DockTarget()
	if dock then
		bar:SetParent(dock)
		bar:SetFrameStrata(dock:GetFrameStrata())
		bar:SetFrameLevel(dock:GetFrameLevel() + 20)
		bar:SetScale(1)
		bar:SetPoint("BOTTOMRIGHT", dock, "BOTTOMRIGHT", -14, 8)
		return
	end
	bar:SetParent(UIParent)
	bar:SetFrameStrata("MEDIUM")
	if c.moved then
		bar:SetPoint(c.point or "CENTER", UIParent, c.point or "CENTER", c.x or 0, c.y or -180)
		return
	end
	-- por defecto, encima de la barra que sustituimos
	local ref = _G.ERB_CastBarFrame or _G.PlayerCastingBarFrame or _G.CastingBarFrame
	if ref and ref.GetCenter and ref:GetCenter() then
		local x, y = ref:GetCenter()
		local ux, uy = UIParent:GetCenter()
		local s = (ref:GetEffectiveScale() or 1) / (UIParent:GetEffectiveScale() or 1)
		bar:SetPoint("CENTER", UIParent, "CENTER", x * s - ux, y * s - uy)
	else
		bar:SetPoint("CENTER", UIParent, "CENTER", 0, -180)
	end
end

local function create()
	bar = CreateFrame("Frame", "MasterCrafterForeverCastBar", UIParent, "BackdropTemplate")
	bar:SetFrameStrata("MEDIUM")
	bar:SetClampedToScreen(true)
	bar:SetMovable(true)
	bar:RegisterForDrag("LeftButton")
	bar:SetScript("OnDragStart", function(self) if not cfg().locked then self:StartMoving() end end)
	bar:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		local x, y = self:GetCenter()
		local ux, uy = UIParent:GetCenter()
		local c = cfg()
		c.moved, c.point, c.x, c.y = true, "CENTER", math.floor(x - ux + 0.5), math.floor(y - uy + 0.5)
	end)
	bar.status = CreateFrame("StatusBar", nil, bar)
	bar.status:SetMinMaxValues(0, 1)
	bar.bg = bar.status:CreateTexture(nil, "BACKGROUND")
	bar.bg:SetAllPoints()
	bar.bg:SetTexture(W.WHITE)
	bar.grad = bar.status:CreateTexture(nil, "ARTWORK", nil, 2)
	bar.grad:SetTexture(W.WHITE)
	bar.spark = bar.status:CreateTexture(nil, "OVERLAY")
	bar.spark:SetTexture("Interface\\CastingBar\\UI-CastingBar-Spark")
	bar.spark:SetBlendMode("ADD")
	bar.icon = bar:CreateTexture(nil, "ARTWORK")
	bar.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	bar.iconBorder = CreateFrame("Frame", nil, bar, "BackdropTemplate")
	bar.divider = bar:CreateTexture(nil, "OVERLAY")
	bar.divider:SetTexture(W.WHITE)
	bar.divider:SetVertexColor(0, 0, 0, 1)
	bar.frameArt = bar:CreateTexture(nil, "OVERLAY")
	bar.textHost = CreateFrame("Frame", nil, bar.status)
	bar.textHost:SetAllPoints()
	bar.textHost:SetFrameLevel(bar.status:GetFrameLevel() + 3)
	bar.name = W.Text(bar.textHost, 11)
	bar.timer = W.Text(bar.textHost, 11)
	bar.pct = W.Text(bar, 11) -- solo estilo Mínima (fuera de la barra)
	bar.move = bar:CreateTexture(nil, "OVERLAY")
	bar.move:SetAllPoints()
	bar.move:SetTexture(W.WHITE)
	bar.move:SetVertexColor(0.05, 0.82, 0.62, 0.25)
	bar:Hide()
	bar:SetScript("OnUpdate", function(_, el) CB.OnUpdate(el) end)
end

local function setFont(fs, size)
	fs.mcfOwnFont = true -- la barra tiene sus propios tamaños: no le afecta el ajuste de letra de las ventanas
	local f, s = W.Font(size, nil, true)
	W.SafeFont(fs, f, s, "OUTLINE")
end

function CB.Apply()
	if not bar then create() end
	local c = cfg()
	local style = c.style
	local w, h = c.width, c.height
	local dock = CB.DockTarget()
	if dock then h = DOCK_H end
	if style == "MINIMAL" then h = math.max(3, math.min(h, 8)) end
	local iconOn = c.showIcon and style ~= "MINIMAL"
	local isz = (c.iconSize and c.iconSize > 0 and not dock) and c.iconSize or h
	if dock then w = math.floor((dock:GetWidth() or 800) * 0.40) - (iconOn and isz or 0) end
	bar:SetSize(w + (iconOn and isz or 0), h)
	anchorDefault()

	-- fondo y borde
	bar.status:ClearAllPoints()
	if iconOn and not c.iconRight then
		bar.status:SetPoint("TOPLEFT", isz, 0)
		bar.status:SetPoint("BOTTOMRIGHT")
	elseif iconOn then
		bar.status:SetPoint("TOPLEFT")
		bar.status:SetPoint("BOTTOMRIGHT", -isz, 0)
	else
		bar.status:SetAllPoints()
	end
	local tex = TEXTURES[c.texture] or W.WHITE
	if style == "CLASSIC" and c.texture == "FLAT" then tex = TEXTURES.BLIZZARD end
	tex = W.BarTexture(tex)   -- la textura elegida en Opciones (si no es Automática)
	bar.status:SetStatusBarTexture(tex)
	bar.bg:SetVertexColor(c.bgR, c.bgG, c.bgB, c.bgA)

	bar.frameArt:Hide()
	if style == "ELLESMERE" or style == "MINIMAL" then
		local bs = style == "MINIMAL" and 0 or c.borderSize
		if bs > 0 then
			bar:SetBackdrop({ edgeFile = W.WHITE, edgeSize = bs })
			bar:SetBackdropBorderColor(c.borderR, c.borderG, c.borderB, c.borderA)
		else
			bar:SetBackdrop(nil)
		end
	else
		bar:SetBackdrop(nil)
		bar.frameArt:Show()
		bar.frameArt:SetTexture("Interface\\CastingBar\\UI-CastingBar-Border")
		bar.frameArt:ClearAllPoints()
		-- la textura clásica tiene el marco centrado con mucho margen
		bar.frameArt:SetPoint("TOPLEFT", bar.status, "TOPLEFT", -w * 0.13, h * 1.15)
		bar.frameArt:SetPoint("BOTTOMRIGHT", bar.status, "BOTTOMRIGHT", w * 0.13, -h * 1.15)
	end

	-- icono
	bar.icon:SetShown(iconOn)
	bar.iconBorder:SetShown(iconOn and style == "CLASSIC")
	bar.divider:SetShown(iconOn and c.iconDivider and style == "ELLESMERE")
	if iconOn then
		bar.icon:SetSize(isz, isz)
		bar.icon:ClearAllPoints()
		if c.iconRight then
			bar.icon:SetPoint("LEFT", bar.status, "RIGHT", c.iconX, c.iconY)
		else
			bar.icon:SetPoint("RIGHT", bar.status, "LEFT", c.iconX, c.iconY)
		end
		bar.divider:ClearAllPoints()
		bar.divider:SetWidth(1)
		bar.divider:SetPoint("TOP", bar.status, c.iconRight and "TOPRIGHT" or "TOPLEFT")
		bar.divider:SetPoint("BOTTOM", bar.status, c.iconRight and "BOTTOMRIGHT" or "BOTTOMLEFT")
		if style == "CLASSIC" then
			bar.iconBorder:ClearAllPoints()
			bar.iconBorder:SetPoint("TOPLEFT", bar.icon, -3, 3)
			bar.iconBorder:SetPoint("BOTTOMRIGHT", bar.icon, 3, -3)
			bar.iconBorder:SetBackdrop({ edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 10 })
			bar.iconBorder:SetBackdropBorderColor(0.8, 0.65, 0.3, 1)
		end
	end

	-- degradado superpuesto
	bar.grad:SetShown(c.gradient)
	if c.gradient then
		bar.grad:ClearAllPoints()
		bar.grad:SetAllPoints(bar.status:GetStatusBarTexture())
		if bar.grad.SetGradient and CreateColor then
			bar.grad:SetGradient(c.gradDir == "VERTICAL" and "VERTICAL" or "HORIZONTAL",
				CreateColor(c.gradR, c.gradG, c.gradB, 0), CreateColor(c.gradR, c.gradG, c.gradB, 0.8))
		end
	end

	-- chispa
	bar.spark:SetSize(style == "MINIMAL" and 8 or 20, h * (style == "MINIMAL" and 3 or 2.2))

	-- textos
	setFont(bar.name, c.spellTextSize)
	setFont(bar.timer, c.timerSize)
	setFont(bar.pct, c.spellTextSize)
	bar.name:SetTextColor(c.spellTextR, c.spellTextG, c.spellTextB)
	bar.timer:SetTextColor(c.timerR, c.timerG, c.timerB)
	bar.name:ClearAllPoints()
	bar.timer:ClearAllPoints()
	bar.pct:ClearAllPoints()
	if style == "MINIMAL" then
		bar.name:SetParent(bar)
		bar.timer:SetParent(bar)
		bar.name:SetPoint("BOTTOMLEFT", bar.status, "TOPLEFT", c.spellTextX, 3 + c.spellTextY)
		bar.pct:SetPoint("BOTTOMRIGHT", bar.status, "TOPRIGHT", 0, 3 + c.spellTextY)
		bar.timer:SetPoint("TOPRIGHT", bar.status, "BOTTOMRIGHT", c.timerX, -2 + c.timerY)
		bar.name:SetJustifyH("LEFT")
	else
		bar.name:SetParent(bar.textHost)
		bar.timer:SetParent(bar.textHost)
		local side = (style == "CLASSIC" and c.spellTextSide == "LEFT") and "CENTER" or c.spellTextSide
		if side == "CENTER" then
			bar.name:SetPoint("CENTER", bar.status, "CENTER", c.spellTextX, c.spellTextY)
			bar.name:SetJustifyH("CENTER")
		elseif side == "RIGHT" then
			bar.name:SetPoint("RIGHT", bar.status, "RIGHT", -4 + c.spellTextX, c.spellTextY)
			bar.name:SetJustifyH("RIGHT")
		else
			bar.name:SetPoint("LEFT", bar.status, "LEFT", 4 + c.spellTextX, c.spellTextY)
			bar.name:SetJustifyH("LEFT")
		end
		if c.timerSide == "LEFT" then
			bar.timer:SetPoint("LEFT", bar.status, "LEFT", 4 + c.timerX, c.timerY)
		else
			bar.timer:SetPoint("RIGHT", bar.status, "RIGHT", -4 + c.timerX, c.timerY)
		end
		if not c.fitSpellName then
			bar.name:SetWidth(math.max(20, w - (c.showTimer and 44 or 8)))
		else
			bar.name:SetWidth(0)
		end
	end
	bar.pct:SetShown(style == "MINIMAL")
	bar.name:SetShown(c.showSpellText)
	bar.timer:SetShown(c.showTimer)
	bar.move:SetShown(not c.locked)
	bar:EnableMouse(not c.locked)
	if not c.locked or (c.alwaysShow and c.enabled) then
		bar:Show()
		if not cast then CB.Idle() end
	elseif not cast and not previewing then
		bar:Hide()
	end
end

-------------------------------------------------------------------------------
-- Color y texto
-------------------------------------------------------------------------------
local function classColor()
	local _, cls = UnitClass("player")
	local c = cls and RAID_CLASS_COLORS and RAID_CLASS_COLORS[cls]
	if c then return c.r, c.g, c.b end
	return 1, 0.82, 0
end

function CB.CraftInfo(spellID)
	local rec = spellID and ns.GetRecipe(spellID)
	if not rec then return nil end
	local rank = ns.SkillOf(rec.skill)
	local open, liveRank = ns.OpenProfession()
	if open == rec.skill and liveRank then rank = liveRank end
	if not rank then return rec end
	local color, chance = ns.Difficulty(rec, rank)
	return rec, color, chance
end

function CB.ColorFor(c, isCraft, color, chance, channel, notInterruptible)
	if isCraft and color and (c.colorMode == "BAND" or c.colorMode == "GRAD") then
		return ns.ChanceColor(color, chance, c.colorMode == "GRAD" and "grad" or nil)
	end
	if channel and c.channelOverride then return c.channelR, c.channelG, c.channelB end
	if notInterruptible and c.uninterruptibleOverride then return c.uninterruptibleR, c.uninterruptibleG, c.uninterruptibleB end
	if c.colorMode == "CLASS" then return classColor() end
	return c.fillR, c.fillG, c.fillB
end

function CB.Label(c, name, isCraft, chance, b)
	local t = name or ""
	if isCraft and b and b.total > 1 and c.showSpellRank then
		t = t .. " " .. (b.done + 1) .. "/" .. b.total
	end
	if isCraft and c.showPercent and chance and c.style ~= "MINIMAL" then
		t = t .. " (" .. math.floor(chance * 100 + 0.5) .. "%)"
	end
	return t
end

-------------------------------------------------------------------------------
-- Ciclo de lanzamiento
-------------------------------------------------------------------------------
local function gamepadActive()
	return C_GamePad and C_GamePad.GetActiveDeviceID and ns.SafeCall(C_GamePad.GetActiveDeviceID) ~= nil
end

local function shouldTake(isCraft)
	-- solo fabricaciones y solo con el libro abierto (la barra va dentro de él); si no, la del juego
	return isCraft and CB.DockTarget() ~= nil
end

function CB.Begin(channel)
	if not bar then create() CB.Apply() end
	local name, _, texture, startMS, endMS, isTradeSkill, notInterruptible, spellID
	if channel then
		name, _, texture, startMS, endMS, isTradeSkill, notInterruptible, spellID = UnitChannelInfo("player")
	else
		local castID
		name, _, texture, startMS, endMS, isTradeSkill, castID, notInterruptible, spellID = UnitCastingInfo("player")
	end
	-- valores secretos: no tocamos nada y la barra del juego sigue
	for _, v in ipairs({ name, startMS, endMS, spellID }) do
		if ns.issecret(v) then CB.Stop() return end
	end
	if not name or not startMS or not endMS then return end
	local isCraft = (spellID and ns.SpellSkill[spellID]) and true or (isTradeSkill and true or false)
	if not shouldTake(isCraft) then CB.Stop() return end
	local rec, color, chance = CB.CraftInfo(spellID)
	local c = cfg()
	-- lotes de fabricación
	if isCraft and ns.pendingCraft and ns.pendingCraft.spell == spellID then
		batch = { spell = spellID, total = ns.pendingCraft.count, done = 0 }
		ns.pendingCraft = nil
	elseif batch and batch.spell ~= spellID then
		batch = nil
	end
	local per = (endMS - startMS) / 1000
	if batch then batch.per = per end
	cast = {
		name = name, texture = texture, start = startMS / 1000, finish = endMS / 1000,
		channel = channel, isCraft = isCraft, chance = chance, color = color, spell = spellID,
	}
	bar.status:SetStatusBarColor(CB.ColorFor(c, isCraft, color, chance, channel, notInterruptible))
	bar.status:GetStatusBarTexture():SetAlpha((c.fillOpacity or 100) / 100)
	bar.icon:SetTexture(texture)
	bar.name:SetText(CB.Label(c, name, isCraft, chance, batch))
	if c.style == "MINIMAL" and isCraft and chance and c.showPercent then
		bar.pct:SetText(math.floor(chance * 100 + 0.5) .. "%")
		bar.pct:SetTextColor(ns.ChanceColor(color, chance, c.colorMode == "GRAD" and "grad" or nil))
	else
		bar.pct:SetText("")
	end
	suppressOthers(true)
	bar:SetAlpha(1)
	bar:Show()
	CB.OnUpdate(0)
end

function CB.Idle()
	if not bar then return end
	cast = nil
	bar.status:SetValue(0)
	bar.name:SetText(cfg().locked and "" or L.CASTBAR_MOVE)
	bar.timer:SetText("")
	bar.pct:SetText("")
	bar.spark:Hide()
end

function CB.Stop()
	cast = nil
	if previewing then return end
	suppressOthers(false)
	if not bar then return end
	local c = cfg()
	if (c.alwaysShow or CB.DockTarget()) and c.enabled or not c.locked then CB.Idle() bar:Show() else bar:Hide() end
end

-- El libro se abre o se cierra: la barra entra o sale de él (vacía mientras no fabricas)
function CB.Dock()
	if not bar then create() end
	CB.Apply()
	local book = ns.Book and ns.Book.frame
	if book and book.status then
		book.status:ClearAllPoints()
		if CB.DockTarget() then
			book.status:SetPoint("RIGHT", bar, "LEFT", -12, 0)
		else
			book.status:SetPoint("BOTTOMRIGHT", -16, 12)
		end
	end
	if cast or previewing then return end
	CB.Stop()
end

function CB.OnUpdate()
	if not cast then return end
	local c = cfg()
	local now = GetTime()
	local dur = cast.finish - cast.start
	if dur <= 0 then return end
	local p = (now - cast.start) / dur
	if p > 1 then p = 1 end
	local value = cast.channel and (1 - p) or p
	local remaining = math.max(0, cast.finish - now)
	if batch and batch.total > 1 then
		local left = batch.total - batch.done - 1
		if c.mergeCrafts then value = (batch.done + p) / batch.total end
		if c.fullCraftTime then remaining = remaining + left * (batch.per or dur) end
	end
	bar.status:SetValue(value)
	if c.showSpark and value > 0 and value < 1 then
		bar.spark:Show()
		bar.spark:ClearAllPoints()
		bar.spark:SetPoint("CENTER", bar.status, "LEFT", bar.status:GetWidth() * value, 0)
	else
		bar.spark:Hide()
	end
	if c.showTimer then
		if c.showTotalDuration then
			local total = dur
			if batch and c.fullCraftTime then total = (batch.per or dur) * batch.total end
			bar.timer:SetText(string.format("%.1f / %.1f", remaining, total))
		else
			bar.timer:SetText(string.format("%.1f", remaining))
		end
	end
	if previewing and p >= 1 then CB.PreviewLoop() end
end

-------------------------------------------------------------------------------
-- Vista previa (opciones y /mcf barra)
-------------------------------------------------------------------------------
local previewSkill = 245
function CB.PreviewLoop()
	if not previewing then return end
	local c = cfg()
	local rec = { req = 215, yellow = 235, green = 255, grey = 275 }
	previewSkill = previewSkill + 7
	if previewSkill > 280 then previewSkill = 210 end
	local color, chance = ns.Difficulty(rec, previewSkill)
	cast = { name = L.PREVIEW_RECIPE, texture = 134831, start = GetTime(), finish = GetTime() + 2.5,
		isCraft = true, chance = chance, color = color }
	bar.status:SetStatusBarColor(CB.ColorFor(c, true, color, chance))
	bar.status:GetStatusBarTexture():SetAlpha((c.fillOpacity or 100) / 100)
	bar.icon:SetTexture(134831)
	bar.name:SetText(CB.Label(c, L.PREVIEW_RECIPE, true, chance, nil))
	if c.style == "MINIMAL" and c.showPercent then
		bar.pct:SetText(math.floor(chance * 100 + 0.5) .. "%")
		bar.pct:SetTextColor(ns.ChanceColor(color, chance, c.colorMode == "GRAD" and "grad" or nil))
	end
end

function CB.Preview(on)
	if not bar then create() CB.Apply() end
	if on == nil then on = not previewing end
	previewing = on
	if on then
		CB.Apply()
		bar:Show()
		CB.PreviewLoop()
	else
		CB.Stop()
	end
end

function CB.IsPreviewing() return previewing end

-------------------------------------------------------------------------------
-- Eventos
-------------------------------------------------------------------------------
local ev = CreateFrame("Frame")
ns.On("LOGIN", function()
	CB.Apply()
	for _, e in ipairs({ "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_FAILED",
		"UNIT_SPELLCAST_INTERRUPTED", "UNIT_SPELLCAST_DELAYED", "UNIT_SPELLCAST_SUCCEEDED",
		"UNIT_SPELLCAST_CHANNEL_START", "UNIT_SPELLCAST_CHANNEL_UPDATE", "UNIT_SPELLCAST_CHANNEL_STOP" }) do
		pcall(ev.RegisterUnitEvent, ev, e, "player")
	end
	-- lotes lanzados desde la ventana del juego
	if C_TradeSkillUI and C_TradeSkillUI.CraftRecipe then
		hooksecurefunc(C_TradeSkillUI, "CraftRecipe", function(spell, count)
			spell = ns.Plain(spell)
			count = ns.Plain(count)
			if spell then ns.pendingCraft = { spell = spell, count = math.max(1, count or 1) } end
		end)
	end
end)
ns.On("SETTINGS", function() if bar then CB.Apply() end end)

ev:SetScript("OnEvent", function(_, e, unit, _, spellID)
	if previewing then return end
	if e == "UNIT_SPELLCAST_START" or e == "UNIT_SPELLCAST_DELAYED" then
		CB.Begin(false)
	elseif e == "UNIT_SPELLCAST_CHANNEL_START" or e == "UNIT_SPELLCAST_CHANNEL_UPDATE" then
		CB.Begin(true)
	elseif e == "UNIT_SPELLCAST_SUCCEEDED" then
		spellID = ns.Plain(spellID)
		if batch and spellID == batch.spell then
			batch.done = batch.done + 1
			if batch.done >= batch.total then batch = nil end
		end
	elseif e == "UNIT_SPELLCAST_INTERRUPTED" or e == "UNIT_SPELLCAST_FAILED" then
		batch = nil
		if cast and not cast.channel then CB.Stop() end
	elseif e == "UNIT_SPELLCAST_STOP" then
		if cast and not cast.channel then CB.Stop() end
	elseif e == "UNIT_SPELLCAST_CHANNEL_STOP" then
		if cast and cast.channel then CB.Stop() end
	end
end)
