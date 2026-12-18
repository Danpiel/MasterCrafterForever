-- MasterCrafter Forever · marcas en el mapa: OpenMap (mapa unido), mapa del juego y TomTom.
-- La marca late dos veces al ponerla para que se vea dónde está.
local ADDON, ns = ...
local L = ns.L
local M = {}
ns.MapPin = M

local current          -- { map, x, y, title, own }
local pin              -- marca propia en el lienzo del mapa
local PULSES = 2

local function openMap()
	local om = _G.OpenMap
	local wm = om and om.GetModule and ns.SafeCall(om.GetModule, om, "worldmap")
	return wm, _G.OpenMapAPI
end

local function stitched()
	local _, api = openMap()
	return api and api.IsStitched and ns.SafeCall(api.IsStitched) or false
end

-------------------------------------------------------------------------------
-- Marca propia sobre el lienzo del mapa (se ve en el mapa clásico y sobre el de OpenMap)
-------------------------------------------------------------------------------
local function canvas()
	local wmf = _G.WorldMapFrame
	if not wmf then return nil end
	local c = (wmf.GetCanvas and ns.SafeCall(wmf.GetCanvas, wmf)) or (wmf.ScrollContainer and wmf.ScrollContainer.Child)
	return c, wmf
end

local function buildPin(parent)
	local f = CreateFrame("Frame", nil, parent)
	f:SetSize(28, 28)
	f.icon = f:CreateTexture(nil, "OVERLAY", nil, 6)
	f.icon:SetAllPoints()
	if not pcall(f.icon.SetAtlas, f.icon, "Waypoint-MapPin-Tracked", false) or not f.icon:GetAtlas() then
		f.icon:SetTexture("Interface\\Minimap\\Ping\\ping5")
	end
	f.ring = f:CreateTexture(nil, "OVERLAY", nil, 5)
	f.ring:SetPoint("CENTER")
	f.ring:SetSize(28, 28)
	f.ring:SetTexture("Interface\\Minimap\\Ping\\ping4")
	f.ring:SetBlendMode("ADD")
	f.ring:SetVertexColor(1, 0.82, 0.2)
	f.ring:SetAlpha(0)
	-- pulso: el anillo crece y se desvanece, dos veces
	local ag = f.ring:CreateAnimationGroup()
	local sc = ag:CreateAnimation("Scale")
	if sc.SetScaleFrom then sc:SetScaleFrom(0.6, 0.6) sc:SetScaleTo(3.2, 3.2) else sc:SetScale(3.2, 3.2) end
	sc:SetDuration(0.8)
	sc:SetOrigin("CENTER", 0, 0)
	local al = ag:CreateAnimation("Alpha")
	if al.SetFromAlpha then al:SetFromAlpha(1) al:SetToAlpha(0) else al:SetChange(-1) end
	al:SetDuration(0.8)
	ag:SetLooping("REPEAT")
	ag:SetScript("OnLoop", function(self)
		self.loops = (self.loops or 0) + 1
		if self.loops >= PULSES then self:Stop() end
	end)
	ag:SetScript("OnPlay", function(self) self.loops = 0 end)
	ag:SetScript("OnFinished", function() f.ring:SetAlpha(0) end)
	ag:SetScript("OnStop", function() f.ring:SetAlpha(0) end)
	f.pulse = ag
	f:EnableMouse(true)
	f:SetScript("OnEnter", function(self)
		if not current then return end
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:AddLine(current.title or "MasterCrafter", 1, 0.82, 0)
		GameTooltip:AddLine(string.format("%.1f, %.1f", current.x * 100, current.y * 100), 1, 1, 1)
		GameTooltip:AddLine(L.MAP_PIN_CLEAR, 0.6, 0.6, 0.6)
		GameTooltip:Show()
	end)
	f:SetScript("OnLeave", function() GameTooltip:Hide() end)
	f:SetScript("OnMouseUp", function() M.Clear() end)
	return f
end

-- Dónde cae el punto en el mapa que se está viendo: (x, y) normalizados, o nil
local function pointOnShownMap()
	if not current then return nil end
	local _, wmf = canvas()
	if not wmf then return nil end
	local shown = ns.SafeCall(wmf.GetMapID, wmf)
	if stitched() then
		local wm, api = openMap()
		local u, v = ns.SafeCall(api.WorldFromMap, current.map, current.x, current.y)
		local host = wm and wm.HostMap and ns.SafeCall(wm.HostMap)
		if u and host and wm.FromWorld then
			local x, y = ns.SafeCall(wm.FromWorld, host, u, v)
			if x and y then return x, y end
		end
		return nil
	end
	if shown == current.map then return current.x, current.y end
	-- mapa padre (continente) mostrando la zona: se traslada con los límites de la zona
	if C_Map and C_Map.GetMapRectOnMap and shown then
		local l, r, t, b = ns.SafeCall(C_Map.GetMapRectOnMap, current.map, shown)
		if l and r and t and b and r > l and b > t then
			return l + (r - l) * current.x, t + (b - t) * current.y
		end
	end
	return nil
end

function M.Refresh()
	local c, wmf = canvas()
	if not c then return end
	if not pin then pin = buildPin(c) end
	if pin:GetParent() ~= c then pin:SetParent(c) end
	local x, y = pointOnShownMap()
	if not x or not (wmf and wmf:IsShown()) then pin:Hide() return end
	local _, api = openMap()
	local top = api and api.ArtTopLevel and ns.SafeCall(api.ArtTopLevel)
	pin:SetFrameLevel(math.max((top or 0) + 20, (c:GetFrameLevel() or 1) + 2000))
	local scale = (wmf.GetCanvasScale and ns.SafeCall(wmf.GetCanvasScale, wmf)) or 1
	pin:SetScale(1 / math.max(0.05, scale))
	-- igual que MapCanvasMixin:SetPinPosition: desplazamiento en el espacio del lienzo / escala de la marca
	pin:ClearAllPoints()
	pin:SetPoint("CENTER", c, "TOPLEFT", (c:GetWidth() * x) / pin:GetScale(), -(c:GetHeight() * y) / pin:GetScale())
	pin.icon:SetShown(current.own)
	pin:Show()
end

local hooked = false
local function hookMap()
	if hooked then return end
	local wmf = _G.WorldMapFrame
	if not wmf then return end
	hooked = true
	if wmf.OnMapChanged then hooksecurefunc(wmf, "OnMapChanged", function() M.Refresh() end) end
	if wmf.OnCanvasScaleChanged then hooksecurefunc(wmf, "OnCanvasScaleChanged", function() M.Refresh() end) end
	wmf:HookScript("OnShow", function() C_Timer.After(0, M.Refresh) end)
	local _, api = openMap()
	if api and api.RegisterCallback then
		pcall(api.RegisterCallback, M, "OpenMap_ViewChanged", function() M.Refresh() end)
		pcall(api.RegisterCallback, M, "OpenMap_StitchedChanged", function() M.Refresh() end)
	end
end

-------------------------------------------------------------------------------
-- Poner la marca
-------------------------------------------------------------------------------
local function showMapAt(map, x, y)
	local wmf = _G.WorldMapFrame
	if not wmf then return end
	if not wmf:IsShown() then
		if ToggleWorldMap then ns.SafeCall(ToggleWorldMap)
		elseif ShowUIPanel then ns.SafeCall(ShowUIPanel, wmf) end
	end
	if stitched() then
		local _, api = openMap()
		local u, v = ns.SafeCall(api.WorldFromMap, map, x, y)
		if u and api.ShowWorld then ns.SafeCall(api.ShowWorld, u, v) return end
	end
	if wmf.SetMapID then ns.SafeCall(wmf.SetMapID, wmf, map) end
end

function M.Set(map, x, y, title)
	if not map or not x or not y then return false end
	hookMap()
	local own = true
	local wm = openMap()
	if wm and wm.TrackPoint then
		-- OpenMap: su propia marca seguida (y la de TomTom si está)
		ns.SafeCall(wm.TrackPoint, map, x, y, title)
		own = false
	else
		if C_Map and C_Map.SetUserWaypoint and UiMapPoint and UiMapPoint.CreateFromCoordinates
			and (not C_Map.CanSetUserWaypointOnMap or ns.SafeCall(C_Map.CanSetUserWaypointOnMap, map)) then
			local ok = pcall(C_Map.SetUserWaypoint, UiMapPoint.CreateFromCoordinates(map, x, y))
			if ok and C_Map.HasUserWaypoint and ns.SafeCall(C_Map.HasUserWaypoint) then
				own = false
				if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then
					ns.SafeCall(C_SuperTrack.SetSuperTrackedUserWaypoint, true)
				end
			end
		end
		if TomTom and TomTom.AddWaypoint then
			ns.SafeCall(TomTom.AddWaypoint, TomTom, map, x, y, { title = title or "MasterCrafter", persistent = false, from = "MasterCrafter" })
		end
	end
	current = { map = map, x = x, y = y, title = title, own = own }
	showMapAt(map, x, y)
	C_Timer.After(0.05, function()
		M.Refresh()
		if pin and pin:IsShown() then pin.pulse:Stop() pin.pulse:Play() end
	end)
	return true
end

function M.Clear()
	current = nil
	if pin then pin:Hide() end
end

function M.Current() return current end

-- Abre el mapa de una zona sin marca exacta
function M.ShowZone(map)
	hookMap()
	local wmf = _G.WorldMapFrame
	if not wmf then return false end
	if not wmf:IsShown() then
		if ToggleWorldMap then ns.SafeCall(ToggleWorldMap)
		elseif ShowUIPanel then ns.SafeCall(ShowUIPanel, wmf) end
	end
	if wmf.SetMapID then ns.SafeCall(wmf.SetMapID, wmf, map) end
	return true
end
