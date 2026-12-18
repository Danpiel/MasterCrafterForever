-- MasterCrafter Forever · piezas de interfaz con varios aspectos: clásico (marco dorado del juego) y planos
-- (Ellesmere, Forja, Polar y Grafito), que solo cambian colores, bordes y letra
local ADDON, ns = ...
local W = {}
ns.W = W

local WHITE = "Interface\\Buttons\\WHITE8X8"
W.WHITE = WHITE
-- (1.9.8) Expressway ya no viene con EllesmereUI: no se usa (la skin Ellesmere lleva Ubuntu, propia)

-- Pone una letra sin dejar nunca el texto sin fuente: si el archivo no carga, la del juego; y si
-- aun así no tiene, el objeto de letra estándar
function W.SafeFont(fs, path, size, flags)
	flags = flags or ""
	local ok, res = pcall(fs.SetFont, fs, path, size, flags)
	if not ok or not res or not fs:GetFont() then
		ok, res = pcall(fs.SetFont, fs, STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", size, flags)
		if (not ok or not res or not fs:GetFont()) and fs.SetFontObject and _G.GameFontNormal then
			pcall(fs.SetFontObject, fs, _G.GameFontNormal)
		end
	end
	return fs:GetFont() ~= nil
end

local NARROW_FONT = "Fonts\\ARIALN.TTF"

-- Aspectos planos: ventana, recuadro y botón (fondo rgba + borde rgba), encima, acento, texto y letra
local THEMES = {
	ELLESMERE = {
		win = { 0.06, 0.06, 0.07, 1, 0, 0, 0, 1 }, inset = { 0.03, 0.03, 0.035, 0.9, 0.16, 0.16, 0.18, 1 },
		button = { 0.12, 0.12, 0.13, 1, 0, 0, 0, 1 }, hover = { 0.18, 0.18, 0.19 },
		accent = { 0.05, 0.82, 0.62 }, text = { 0.91, 0.89, 0.82 }, font = "EUI",
		muted = { 0.66, 0.66, 0.7 },
	},
	-- Forja: cálida y artesanal (marrón de taller, filetes dorados, título grabado)
	FORJA = {
		win = { 0.09, 0.063, 0.04, 0.98, 0.54, 0.42, 0.2, 1 }, inset = { 0.13, 0.09, 0.055, 0.95, 0.36, 0.27, 0.13, 1 },
		button = { 0.17, 0.12, 0.07, 1, 0.54, 0.42, 0.2, 1 }, hover = { 0.25, 0.17, 0.09 },
		accent = { 0.91, 0.75, 0.35 }, text = { 0.94, 0.89, 0.78 }, font = "GAME", titleLine = true,
		muted = { 0.76, 0.69, 0.56 },
	},
	-- Noche (1.5, por defecto): azul noche, tarjetas definidas y acento azul claro; limpia y moderna
	-- casi todo el texto en blanco roto; el secundario, gris muy claro; títulos claros (no dorados);
	-- el azul solo para enlaces, barras y lo seleccionado. Letra un punto más grande.
	NOCHE = {
		-- fondo azul noche oscuro; tarjetas y botones en azul translúcido (no gris), bordes azulados
		win = { 0.027, 0.043, 0.09, 0.97, 0.45, 0.6, 1, 0.16 }, inset = { 0.07, 0.11, 0.21, 0.55, 0.45, 0.6, 1, 0.12 },
		button = { 0.1, 0.17, 0.32, 0.6, 0.45, 0.6, 1, 0.2 }, hover = { 0.13, 0.22, 0.4 },
		accent = { 0.36, 0.63, 1 }, text = { 0.94, 0.95, 0.97 }, font = "MODERN",
		muted = { 0.76, 0.79, 0.85 }, head = { 0.96, 0.97, 0.99 }, titleWhite = true,
	},
	-- Polar: plana y nítida (azul pizarra, bordes finos, acento dorado contenido)
	POLAR = {
		win = { 0.078, 0.094, 0.14, 0.98, 0.23, 0.26, 0.38, 1 }, inset = { 0.106, 0.125, 0.19, 0.95, 0.17, 0.2, 0.29, 1 },
		button = { 0.145, 0.17, 0.25, 1, 0.21, 0.25, 0.36, 1 }, hover = { 0.19, 0.22, 0.32 },
		accent = { 0.88, 0.68, 0.27 }, text = { 0.9, 0.91, 0.95 }, font = "MODERN",
		muted = { 0.72, 0.76, 0.84 },
	},
	-- Grafito: mínima y moderna (gris carbón neutro, acento turquesa)
	GRAFITO = {
		win = { 0.067, 0.067, 0.075, 0.98, 0.16, 0.16, 0.19, 1 }, inset = { 0.094, 0.094, 0.106, 0.95, 0.165, 0.165, 0.19, 1 },
		button = { 0.137, 0.137, 0.16, 1, 0.2, 0.2, 0.23, 1 }, hover = { 0.19, 0.19, 0.22 },
		accent = { 0.25, 0.78, 0.66 }, text = { 0.925, 0.925, 0.94 }, font = "MODERN",
		muted = { 0.74, 0.74, 0.78 },
	},
}
W.THEMES = THEMES
function W.Theme() return THEMES[ns.Skin()] end

function W.Accent()
	local s = ns.Skin()
	if s == "ELLESMERE" then
		local E = _G.EllesmereUI
		if E then
			local r, g, b = ns.SafeCall(E.GetAccentColor)
			if type(r) == "number" then return r, g, b end
		end
	end
	local t = THEMES[s]
	if t then return unpack(t.accent) end
	return 1, 0.82, 0
end

-- Letras disponibles: las del juego, las propias del addon y las que registren otros addons en
-- LibSharedMedia. Solo se ofrecen las que el juego carga de verdad.
-- Letras propias del addon (licencia libre OFL / Ubuntu Font Licence, en Media/Fonts con su licencia):
-- no dependen de ningún otro addon
local FONT_DIR = "Interface\\AddOns\\MasterCrafterForever\\Media\\Fonts\\"
local BUNDLED = {
	{ "B:POPPINS", "Poppins", FONT_DIR .. "Poppins-Regular.ttf", cyr = false },
	{ "B:FIRASANS", "Fira Sans", FONT_DIR .. "FiraSans-Regular.ttf", cyr = true },
	{ "B:FIRACOND", "Fira Sans Condensed", FONT_DIR .. "FiraSansCondensed-Regular.ttf", cyr = true },
	{ "B:UBUNTU", "Ubuntu", FONT_DIR .. "Ubuntu-Regular.ttf", cyr = true },
	{ "B:CHANGA", "Changa", FONT_DIR .. "Changa.ttf", cyr = false },
	{ "B:RUSSO", "Russo One", FONT_DIR .. "RussoOne-Regular.ttf", cyr = true },
}
W.BUNDLED_FONTS = BUNDLED
local function bundledOK(f)
	local loc = GetLocale and GetLocale() or "esES"
	if loc == "zhCN" or loc == "zhTW" or loc == "koKR" then return false end
	if loc == "ruRU" and not f.cyr then return false end
	return true
end

local GAME_FONTS = {
	{ "GAME", "Friz Quadrata", nil },
	{ "NARROW", "Arial Narrow", NARROW_FONT },
	{ "NIMROD", "Nimrod", "Fonts\\NIM_____.ttf" },
	{ "F2002", "2002", "Fonts\\2002.TTF" },
	{ "PAGE", "Pagetext", "Fonts\\K_Pagetext.TTF" },
}
local probe
local function loads(path)
	if not path then return true end
	if not probe then probe = UIParent:CreateFontString(nil, "OVERLAY") end
	return probe:SetFont(path, 12, "") and true or false
end
function W.FontPath(key)
	if not key or key == "AUTO" then return nil end
	if key == "GAME" then return STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF" end
	for _, f in ipairs(BUNDLED) do if f[1] == key then return bundledOK(f) and f[3] or nil end end
	for _, f in ipairs(GAME_FONTS) do if f[1] == key then return f[3] end end
	local name = key:match("^LSM:(.+)$")
	if name and LibStub then
		local LSM = LibStub("LibSharedMedia-3.0", true)
		local p = LSM and LSM.Fetch and LSM:Fetch("font", name, true)
		if p then return p end
	end
	return nil
end
-- Letras que no se ofrecen (poco legibles o con problemas de compatibilidad)
local HIDDEN_FONTS = { ["morpheus"] = true, ["skurri"] = true, ["cinzel decorative"] = true, ["expressway"] = true }

-- La letra de cada skin: de las propias del addon (no hace falta ningún otro addon)
local SKIN_FONT = { NOCHE = "B:POPPINS", FORJA = "B:CHANGA", GRAFITO = "B:FIRACOND", ELLESMERE = "B:UBUNTU", CLASSIC = "B:FIRASANS" }
W.SKIN_FONT = SKIN_FONT
function W.SkinFontPath(skin)
	return W.FontPath(SKIN_FONT[skin or ns.Skin()])
end

-- Texturas de barra: las de LibSharedMedia (incluida en el addon), con las que registren otros addons
function W.LSM() return LibStub and LibStub("LibSharedMedia-3.0", true) end
function W.BarTexture(default)
	local k = ns.P and ns.P.general.barTexture
	if not k or k == "AUTO" then return default end
	local LSM = W.LSM()
	local p = LSM and LSM.Fetch and LSM:Fetch("statusbar", k, true)
	return p or default
end
-- Color de la barra de una profesión (si está activado); si no, el que se pasa
function W.ProfBarColor(skill, r, g, b)
	local c = ns.P and ns.P.general.profColors ~= false and skill and ns.PROF_BAR_COLOR[skill]
	if c then return c[1], c[2], c[3] end
	return r, g, b
end
function W.BarTextureList()
	local out = { { value = "AUTO", label = ns.L.BARTEX_AUTO, tip = ns.L.BARTEX_AUTO_TIP } }
	local LSM = W.LSM()
	local names = LSM and LSM.List and LSM:List("statusbar")
	if type(names) == "table" then
		for _, n in ipairs(names) do
			local p = LSM:Fetch("statusbar", n, true)
			if p then out[#out + 1] = { value = n, label = n, preview = p } end
		end
	end
	return out
end

function W.FontList()
	local out = { { value = "AUTO", label = ns.L.FONT_AUTO, tip = ns.L.FONT_AUTO_TIP } }
	for _, f in ipairs(BUNDLED) do
		if bundledOK(f) and loads(f[3]) then out[#out + 1] = { value = f[1], label = f[2] } end
	end
	for _, f in ipairs(GAME_FONTS) do
		if loads(f[3]) then out[#out + 1] = { value = f[1], label = f[2] } end
	end
	if LibStub then
		local LSM = LibStub("LibSharedMedia-3.0", true)
		local names = LSM and LSM.List and LSM:List("font")
		if type(names) == "table" then
			local seen = {}
			for _, o in ipairs(out) do seen[o.label] = true end
			for _, n in ipairs(names) do
				if not seen[n] and not HIDDEN_FONTS[n:lower()] then out[#out + 1] = { value = "LSM:" .. n, label = n } seen[n] = true end
			end
		end
	end
	return out
end

-- Tamaño de letra: el base de cada texto + el ajuste de las opciones (solo letra; la escala va aparte)
function W.FontDelta()
	return (ns.P and ns.P.general and ns.P.general.fontDelta) or 0
end

function W.Font(size, flags, raw)
	if not raw then
		local th = W.Theme()
		size = math.max(6, size + W.FontDelta() + (th and th.boost or 0))
	end
	-- letra elegida en Opciones (aparte de la skin); «Automática» = la que trae la skin
	local choice = ns.P and ns.P.general and ns.P.general.font or "AUTO"
	if choice ~= "AUTO" then
		local path = W.FontPath(choice)
		if path then return path, size + (choice == "NARROW" and 1 or 0), flags or "" end
		if choice == "GAME" then return STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", size, flags or "" end
	end
	-- «La de la skin»: su letra propia si está disponible
	local sp = W.SkinFontPath()
	if sp then return sp, size, flags or "" end
	local t = W.Theme()
	if t and t.font == "MODERN" then return NARROW_FONT, size + 1, flags or "" end
	return STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", size, flags or ""
end

-- Colores de texto por papel: principal, secundario (antes gris) y títulos (antes dorados).
-- Cada skin pone los suyos (Noche: casi blanco). Los colores «de siempre» que usa el addon se
-- traducen a su papel, también cuando se vuelven a poner con SetTextColor.
local CLASSIC_TEXT = { text = { 0.91, 0.89, 0.82 }, muted = { 0.6, 0.58, 0.52 }, head = { 1, 0.82, 0 } }
function W.RoleColor(role)
	local t = W.Theme()
	if role == "muted" then
		local c = (t and t.muted) or CLASSIC_TEXT.muted
		return c[1], c[2], c[3]
	elseif role == "head" then
		local c = (t and t.head) or CLASSIC_TEXT.head
		return c[1], c[2], c[3]
	end
	local c = (t and t.text) or CLASSIC_TEXT.text
	return c[1], c[2], c[3]
end
function W.Muted() return W.RoleColor("muted") end
-- «|cff…» del color secundario para textos con códigos de color
function ns.MC()
	local r, g, b = W.RoleColor("muted")
	return string.format("|cff%02x%02x%02x", math.floor(r * 255 + 0.5), math.floor(g * 255 + 0.5), math.floor(b * 255 + 0.5))
end
local function near(r, g, b, c) return math.abs(r - c[1]) < 0.011 and math.abs(g - c[2]) < 0.011 and math.abs(b - c[3]) < 0.011 end
local MUTED_SET = { { 0.6, 0.58, 0.52 }, { 0.58, 0.62, 0.7 }, { 0.6, 0.56, 0.45 }, { 0.6, 0.6, 0.6 }, { 0.5, 0.5, 0.5 } }
local TEXT_SET = { { 0.91, 0.89, 0.82 }, { 0.85, 0.85, 0.85 } }
function W.RoleOf(r, g, b)
	if r == nil then return "text" end
	if type(r) ~= "number" then return nil end
	for _, c in ipairs(MUTED_SET) do if near(r, g, b, c) then return "muted" end end
	for _, c in ipairs(TEXT_SET) do if near(r, g, b, c) then return "text" end end
	if near(r, g, b, { 1, 0.82, 0 }) then return "head" end
	return nil
end

-- Registro de textos de ventanas para reaplicar la letra al cambiar el ajuste
local texts = setmetatable({}, { __mode = "k" })
local roles = setmetatable({}, { __mode = "k" })
local function roleSetTextColor(self, r, g, b, a)
	local role = W.RoleOf(r, g, b)
	roles[self] = role
	if role then r, g, b = W.RoleColor(role) end
	return self.mcfSTC(self, r, g, b, a)
end
function W.Text(parent, size, r, g, b, layer)
	local fs = parent:CreateFontString(nil, layer or "OVERLAY")
	texts[fs] = size or 12
	local f, s, fl = W.Font(size or 12)
	W.SafeFont(fs, f, s, fl)
	fs.mcfSTC = fs.SetTextColor
	fs.SetTextColor = roleSetTextColor
	fs:SetTextColor(r, g, b)
	fs:SetJustifyH("LEFT")
	fs:SetWordWrap(false)
	return fs
end

function W.RefreshFonts()
	for fs, base in pairs(texts) do
		if not fs.mcfOwnFont then
			local f, s = W.Font(base)
			local fl = fs.mcfFlags or ""
			W.SafeFont(fs, f, s, fl)
		end
	end
	-- los textos con papel cambian de color con la skin
	for fs, role in pairs(roles) do fs.mcfSTC(fs, W.RoleColor(role)) end
end

-- Escala de las ventanas del addon (no afecta a la barra de casteo, que tiene su propio tamaño)
function W.Scale()
	return ((ns.P and ns.P.general and ns.P.general.scale) or 100) / 100
end

-- Esquinas redondeadas (skins planas): dos texturas propias de rectángulo redondeado, estiradas en
-- nueve piezas: el borde detrás y el relleno encima, un píxel hacia dentro. SetBackdropColor y
-- SetBackdropBorderColor de ese marco pasan a teñirlas, así el resto del código no cambia.
local ROUND = { win = { "Interface\\AddOns\\MasterCrafterForever\\Media\\round8", 8 },
	small = { "Interface\\AddOns\\MasterCrafterForever\\Media\\round4", 4 } }
local function roundTex(f, layer, sub, spec)
	local t = f:CreateTexture(nil, layer, nil, sub)
	t:SetTexture(spec[1])
	if not t.SetTextureSliceMargins then return nil end
	t:SetTextureSliceMargins(spec[2], spec[2], spec[2], spec[2])
	if t.SetTextureSliceMode and Enum and Enum.UITextureSliceMode then t:SetTextureSliceMode(Enum.UITextureSliceMode.Stretched) end
	return t
end
local function setRound(f, spec)
	local r = f.mcfRound
	if not r then
		local border = roundTex(f, "BACKGROUND", -8, spec)
		if not border then return false end
		local fill = roundTex(f, "BACKGROUND", -7, spec)
		border:SetAllPoints()
		fill:SetPoint("TOPLEFT", 1, -1)
		fill:SetPoint("BOTTOMRIGHT", -1, 1)
		r = { border = border, fill = fill, sbc = f.SetBackdropColor, sbbc = f.SetBackdropBorderColor }
		f.mcfRound = r
	end
	if r.spec ~= spec then
		r.spec = spec
		for _, t in ipairs({ r.border, r.fill }) do
			t:SetTexture(spec[1])
			t:SetTextureSliceMargins(spec[2], spec[2], spec[2], spec[2])
		end
	end
	f:SetBackdrop(nil)
	r.border:Show() r.fill:Show()
	f.SetBackdropColor = function(self, cr, cg, cb, ca) self.mcfRound.fill:SetVertexColor(cr, cg, cb, ca or 1) end
	f.SetBackdropBorderColor = function(self, cr, cg, cb, ca) self.mcfRound.border:SetVertexColor(cr, cg, cb, ca or 1) end
	return true
end
local function unRound(f)
	local r = f.mcfRound
	if not r then return end
	r.border:Hide() r.fill:Hide()
	f.SetBackdropColor = r.sbc
	f.SetBackdropBorderColor = r.sbbc
end
W.SetRound, W.UnRound = setRound, unRound

-- Fondo + borde según el aspecto
function W.Backdrop(f, kind)
	if not f.SetBackdrop then Mixin(f, BackdropTemplateMixin) end
	local t = W.Theme()
	if t then
		local c = (kind == "inset" and t.inset) or (kind == "button" and t.button) or t.win
		if not setRound(f, kind and ROUND.small or ROUND.win) then
			f:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
		end
		f:SetBackdropColor(c[1], c[2], c[3], c[4])
		f:SetBackdropBorderColor(c[5], c[6], c[7], c[8])
	else
		unRound(f)
		if kind == "inset" then
			f:SetBackdrop({ bgFile = WHITE, edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 12,
				insets = { left = 3, right = 3, top = 3, bottom = 3 } })
			f:SetBackdropColor(0.05, 0.04, 0.03, 0.85)
			f:SetBackdropBorderColor(0.55, 0.45, 0.25, 1)
		elseif kind == "button" then
			f:SetBackdrop({ bgFile = WHITE, edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 10,
				insets = { left = 2, right = 2, top = 2, bottom = 2 } })
			f:SetBackdropColor(0.22, 0.03, 0.02, 1)
			f:SetBackdropBorderColor(0.8, 0.65, 0.3, 1)
		else
			f:SetBackdrop({ bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
				edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border", tile = true, tileSize = 32, edgeSize = 32,
				insets = { left = 11, right = 12, top = 12, bottom = 11 } })
			f:SetBackdropColor(1, 1, 1, 1)
			f:SetBackdropBorderColor(1, 1, 1, 1)
		end
	end
end

function W.Window(name, w, h, title, strata)
	local f = CreateFrame("Frame", name, UIParent, "BackdropTemplate")
	f:SetSize(w, h)
	f:SetPoint("CENTER")
	-- MEDIUM como las ventanas del juego (sube al frente al pincharla); las opciones van en DIALOG
	f:SetFrameStrata(strata or "MEDIUM")
	if f.SetToplevel then f:SetToplevel(true) end
	f:SetScale(W.Scale())
	f:HookScript("OnShow", function(self) if self.Raise then self:Raise() end end)
	f:SetClampedToScreen(true)
	f:EnableMouse(true)
	f:SetMovable(true)
	f:RegisterForDrag("LeftButton")
	f:SetScript("OnDragStart", f.StartMoving)
	f:SetScript("OnDragStop", f.StopMovingOrSizing)
	f:Hide()
	tinsert(UISpecialFrames, name)
	f.logo = f:CreateTexture(nil, "ARTWORK")
	f.logo:SetSize(20, 20)
	f.logo:SetPoint("TOPLEFT", 14, -12)
	f.logo:SetTexture("Interface\\AddOns\\" .. ADDON .. "\\Media\\icon")
	f.title = W.Text(f, 14, 1, 0.82, 0)
	f.title:SetPoint("LEFT", f.logo, "RIGHT", 6, 0)
	f.title:SetText(title)
	f.close = W.Button(f, "×", 22, 20, function() f:Hide() end)
	f.close:SetPoint("TOPRIGHT", -10, -10)
	-- Forja: doble filete dorado bajo el título
	f.titleLines = {}
	for i = 1, 2 do
		local l = f:CreateTexture(nil, "ARTWORK")
		l:SetTexture(WHITE)
		l:SetHeight(1)
		l:SetPoint("TOPLEFT", 8, -38 - (i - 1) * 3)
		l:SetPoint("TOPRIGHT", -8, -38 - (i - 1) * 3)
		l:Hide()
		f.titleLines[i] = l
	end
	function f:Reskin()
		W.Backdrop(self)
		self.close:Reskin()
		local t = W.Theme()
		local font, size = W.Font(15)
		if t and t.titleFont then font, size = t.titleFont, 17 + W.FontDelta() end
		local tf = ns.P and ns.P.general and ns.P.general.titleFont
		if tf and tf ~= "SAME" and W.FontPath(tf) then font = W.FontPath(tf) end
		W.SafeFont(self.title, font, size, "")
		local r, g, b = W.Accent()
		if ns.Skin() == "CLASSIC" then r, g, b = 1, 0.82, 0 end
		if t and t.titleWhite then r, g, b = W.RoleColor("head") end
		self.title.mcfSTC(self.title, r, g, b)
		for _, l in ipairs(self.titleLines) do
			l:SetVertexColor(r, g, b, 0.45)
			l:SetShown(t and t.titleLine and true or false)
		end
		self:SetScale(W.Scale())
	end
	f:Reskin()
	return f
end

function W.Button(parent, label, w, h, onClick)
	local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
	b:SetSize(w or 90, h or 22)
	b.text = W.Text(b, 12)
	b.text:SetPoint("CENTER")
	b.text:SetJustifyH("CENTER")
	b.text:SetText(label or "")
	b:SetScript("OnClick", function(self, btn) if onClick then onClick(self, btn) end end)
	b:SetScript("OnEnter", function(self)
		self.hover = true
		self:Reskin()
		if self.tip then
			GameTooltip:SetOwner(self, "ANCHOR_TOP")
			GameTooltip:SetText(self.tip, 1, 1, 1, 1, true)
			GameTooltip:Show()
		end
	end)
	b:SetScript("OnLeave", function(self) self.hover = false self.down = false self:Reskin() GameTooltip:Hide() end)
	-- pulsado: el texto baja un píxel, como los botones del juego
	b:SetScript("OnMouseDown", function(self) self.down = true self.text:ClearAllPoints() self.text:SetPoint("CENTER", 1, -1) end)
	b:SetScript("OnMouseUp", function(self) self.down = false self.text:ClearAllPoints() self.text:SetPoint("CENTER") end)
	-- estados: normal, encima (hover) y activo (highlight: ficha elegida, filtro encendido)
	function b:Reskin()
		W.Backdrop(self, "button")
		local r, g, bl = W.Accent()
		local classic = ns.Skin() == "CLASSIC"
		if self.highlight then
			if classic then
				-- clásico: relleno dorado oscuro, borde dorado vivo y texto blanco
				self:SetBackdropColor(0.5, 0.33, 0.04, 1)
				self:SetBackdropBorderColor(1, 0.86, 0.35, 1)
			else
				self:SetBackdropColor(r * 0.28, g * 0.28, bl * 0.28, 1)
				self:SetBackdropBorderColor(r, g, bl, 1)
			end
		elseif self.hover then
			if classic then
				self:SetBackdropColor(0.4, 0.08, 0.04, 1)
				self:SetBackdropBorderColor(1, 0.86, 0.35, 1)
			else
				local h = (W.Theme() or THEMES.ELLESMERE).hover
				self:SetBackdropColor(h[1], h[2], h[3], 1)
				self:SetBackdropBorderColor(r, g, bl, 1)
			end
		end
		local font, size = W.Font(12)
		W.SafeFont(self.text, font, size, "")
		if self.highlight then
			if classic then self.text:SetTextColor(1, 1, 1) else self.text:SetTextColor(r, g, bl) end
		elseif classic then
			if self.hover then self.text:SetTextColor(1, 0.95, 0.7) else self.text:SetTextColor(1, 0.82, 0) end
		else
			local tc = (W.Theme() or THEMES.ELLESMERE).text
			self.text.mcfSTC(self.text, tc[1], tc[2], tc[3])
		end
	end
	function b:SetLabel(t) self.text:SetText(t) end
	b:Reskin()
	return b
end

-- Fichas de selección única (chips)
function W.Chips(parent, options, get, set, maxW)
	local box = CreateFrame("Frame", nil, parent)
	box.buttons = {}
	local x, y, widest = 0, 0, 0
	for i, o in ipairs(options) do
		local b = W.Button(box, o.label, nil, 20, function()
			set(o.value)
			box:Refresh()
		end)
		b.text:SetText(o.label)
		b:SetWidth(math.max(44, (b.text:GetStringWidth() or 40) + 16))
		if maxW and x > 0 and x + b:GetWidth() > maxW then x, y = 0, y + 24 end
		b:SetPoint("TOPLEFT", x, -y)
		b.tip = o.tip
		x = x + b:GetWidth() + 4
		widest = math.max(widest, x)
		b.value = o.value
		box.buttons[i] = b
	end
	box:SetSize(math.max(1, widest), y + 20)
	function box:Refresh()
		local cur = get()
		for _, b in ipairs(self.buttons) do
			b.highlight = (b.value == cur)
			b:Reskin()
		end
	end
	box:Refresh()
	return box
end

-- Ejemplo en miniatura de una skin (pintado con sus propios colores, sea cual sea la skin activa):
-- ventana, título, dos recetas con sus colores de dificultad y un botón con el acento
local CLASSIC_PREVIEW = {
	win = { 0.1, 0.075, 0.05, 1, 0.8, 0.65, 0.3, 1 }, inset = { 0.05, 0.04, 0.03, 0.9, 0.55, 0.45, 0.25, 1 },
	button = { 0.22, 0.03, 0.02, 1, 0.8, 0.65, 0.3, 1 }, accent = { 1, 0.82, 0 }, text = { 1, 0.82, 0 },
}
function W.PreviewTheme(key)
	if key == "AUTO" then key = ns.HasEllesmere() and "ELLESMERE" or "CLASSIC" end
	return THEMES[key] or CLASSIC_PREVIEW, key
end
local function paint(f, c, round)
	if not f.SetBackdrop then Mixin(f, BackdropTemplateMixin) end
	if not (round and setRound(f, ROUND.small)) then
		unRound(f)
		f:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
	end
	f:SetBackdropColor(c[1], c[2], c[3], c[4])
	f:SetBackdropBorderColor(c[5], c[6], c[7], c[8])
end
function W.SkinPreview(parent, key, w, h)
	local p = CreateFrame("Frame", nil, parent, "BackdropTemplate")
	p:SetSize(w, h)
	p.key = key
	p.title = W.Text(p, 9)
	p.title:SetPoint("TOPLEFT", 6, -5)
	p.title:SetText("MasterCrafter")
	p.line = p:CreateTexture(nil, "ARTWORK")
	p.line:SetTexture(WHITE)
	p.line:SetHeight(1)
	p.line:SetPoint("TOPLEFT", 4, -17)
	p.line:SetPoint("TOPRIGHT", -4, -17)
	p.list = CreateFrame("Frame", nil, p, "BackdropTemplate")
	p.list:SetPoint("TOPLEFT", 5, -21)
	p.list:SetPoint("BOTTOMRIGHT", p, "BOTTOMLEFT", w * 0.62, 5)
	p.rows = {}
	for i, col in ipairs({ { 1, 0.5, 0.25 }, { 1, 0.82, 0 }, { 0.25, 0.75, 0.25 } }) do
		local r = p.list:CreateTexture(nil, "ARTWORK")
		r:SetTexture(WHITE)
		r:SetHeight(3)
		r:SetPoint("TOPLEFT", 4, -4 - (i - 1) * 7)
		r:SetWidth((w * 0.62 - 14) * (1 - (i - 1) * 0.18))
		r:SetVertexColor(col[1], col[2], col[3], 0.9)
		p.rows[i] = r
	end
	p.btn = CreateFrame("Frame", nil, p, "BackdropTemplate")
	p.btn:SetPoint("BOTTOMRIGHT", -5, 5)
	p.btn:SetPoint("TOPLEFT", p, "BOTTOMRIGHT", -(w * 0.38 - 8), 16)
	function p:Repaint()
		local t, real = W.PreviewTheme(self.key)
		local round = real ~= "CLASSIC"
		paint(self, t.win, round)
		paint(self.list, t.inset, round)
		paint(self.btn, t.button, round)
		self.btn:SetBackdropBorderColor(t.accent[1], t.accent[2], t.accent[3], 1)
		local font = W.SkinFontPath(real) or ((t.font == "MODERN") and NARROW_FONT or (STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"))
		W.SafeFont(self.title, font, 9, "")
		self.title:SetTextColor(t.accent[1], t.accent[2], t.accent[3])
		self.line:SetVertexColor(t.accent[1], t.accent[2], t.accent[3], 0.5)
	end
	p:Repaint()
	return p
end

-- Rejilla de skins para elegir: ejemplo + nombre; la elegida, con borde del acento
function W.SkinCards(parent, options, get, set, cols, cardW)
	local box = CreateFrame("Frame", nil, parent)
	box.cards = {}
	cols = cols or 3
	cardW = cardW or 110
	local cardH = 66
	for i, o in ipairs(options) do
		local c = CreateFrame("Button", nil, box, "BackdropTemplate")
		c:SetSize(cardW, cardH + 18)
		c:SetPoint("TOPLEFT", ((i - 1) % cols) * (cardW + 8), -math.floor((i - 1) / cols) * (cardH + 26))
		c.value = o.value
		c.preview = W.SkinPreview(c, o.value, cardW - 6, cardH - 6)
		c.preview:SetPoint("TOP", 0, -3)
		c.preview:EnableMouse(false)
		c.label = W.Text(c, 11)
		c.label:SetPoint("BOTTOM", 0, 3)
		c.label:SetJustifyH("CENTER")
		c.label:SetText(o.label)
		c.tip = o.tip
		c:SetScript("OnClick", function() set(o.value) box:Refresh() end)
		c:SetScript("OnEnter", function(self)
			self.hover = true box:Refresh()
			if self.tip then
				GameTooltip:SetOwner(self, "ANCHOR_TOP")
				GameTooltip:SetText(self.tip, 1, 1, 1, 1, true)
				GameTooltip:Show()
			end
		end)
		c:SetScript("OnLeave", function(self) self.hover = false box:Refresh() GameTooltip:Hide() end)
		box.cards[i] = c
	end
	local rows = math.ceil(#options / cols)
	box:SetSize(cols * (cardW + 8) - 8, rows * (cardH + 26) - 8)
	function box:Refresh()
		local cur = get()
		local r, g, b = W.Accent()
		for _, c in ipairs(self.cards) do
			W.Backdrop(c, "inset")
			if c.value == cur then
				c:SetBackdropBorderColor(r, g, b, 1)
				c.label:SetTextColor(r, g, b)
			elseif c.hover then
				c:SetBackdropBorderColor(r * 0.6, g * 0.6, b * 0.6, 1)
				c.label:SetTextColor(1, 1, 1)
			else
				c.label:SetTextColor(0.85, 0.83, 0.78)
			end
			c.preview:Repaint()
		end
	end
	box:Refresh()
	return box
end

-- Botón de icono (cabecera): sin caja hasta pasar el ratón; tooltip con su nombre
function W.IconButton(parent, texture, size, onClick, tip)
	local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
	b:SetSize(size + 8, size + 8)
	b.icon = b:CreateTexture(nil, "ARTWORK")
	b.icon:SetSize(size, size)
	b.icon:SetPoint("CENTER")
	b.icon:SetTexture(texture)
	b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	b.tip = tip
	b:SetScript("OnClick", function(self, btn) if onClick then onClick(self, btn) end end)
	function b:Reskin()
		W.Backdrop(self, "button")
		-- icono siempre en color; al pasar el ratón, borde del acento (azul en Noche)
		if not self.hover then
			self:SetBackdropColor(0, 0, 0, 0)
			self:SetBackdropBorderColor(0, 0, 0, 0)
		else
			self:SetBackdropBorderColor(W.Accent())
		end
		self.icon:SetDesaturated(false)
		self.icon:SetAlpha(1)
	end
	b:SetScript("OnEnter", function(self)
		self.hover = true self:Reskin()
		if self.tip then
			GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
			GameTooltip:SetText(self.tip, 1, 1, 1, 1, true)
			GameTooltip:Show()
		end
	end)
	b:SetScript("OnLeave", function(self) self.hover = false self:Reskin() GameTooltip:Hide() end)
	function b:SetLabel() end
	b:Reskin()
	return b
end

-- Texto con borde y sombra (se lee sobre cualquier fondo, p. ej. las barras de progreso)
function W.Outlined(fs)
	fs.mcfFlags = "OUTLINE"
	local f, s = fs:GetFont()
	if f then W.SafeFont(fs, f, s, "OUTLINE") end
	fs:SetShadowColor(0, 0, 0, 1)
	fs:SetShadowOffset(1, -1)
	return fs
end

-- Barra con la textura de una profesión del juego: el relleno es una textura propia que se RECORTA
-- (no se estira ni se repite) según el progreso; el fondo, la textura de fondo entera.
-- art = { fill, atlas, bg, bgAtlas } copiada de la ventana del juego; sin art, la barra normal.
local function atlasRect(name)
	local info = C_Texture and C_Texture.GetAtlasInfo and ns.SafeCall(C_Texture.GetAtlasInfo, name)
	if type(info) == "table" and info.file then
		return info.file, info.leftTexCoord or 0, info.rightTexCoord or 1, info.topTexCoord or 0, info.bottomTexCoord or 1
	end
end
local function applyArt(bar)
	local art, frac = bar.mcfArt, bar.mcfFrac or 0
	local fill = bar.artFill
	if not art or not art.fill then
		if fill then fill:Hide() end
		return
	end
	local w = bar:GetWidth() or 0
	if w <= 0 then w = 200 end
	frac = math.max(0, math.min(1, frac))
	fill:ClearAllPoints()
	fill:SetPoint("TOPLEFT")
	fill:SetPoint("BOTTOMLEFT")
	fill:SetWidth(math.max(0.01, w * frac))
	local file, l, r, t, b
	if art.atlas then file, l, r, t, b = atlasRect(art.fill) end
	if file then
		fill:SetTexture(file)
		fill:SetTexCoord(l, l + (r - l) * frac, t, b)
	elseif art.atlas then
		if fill.SetAtlas then pcall(fill.SetAtlas, fill, art.fill, false) end
	else
		fill:SetTexture(art.fill)
		fill:SetTexCoord(0, frac, 0, 1)
	end
	fill:SetVertexColor(1, 1, 1, 1)
	fill:SetShown(frac > 0)
end
-- Aspecto completo de una barra del libro de profesiones del juego: relleno, fondo, bordes y
-- remates, tal cual (textura, recorte, color, capa y anclajes). Se guarda como datos para
-- dibujarla igual en nuestra ventana, aunque el libro del juego no esté abierto.
local function regionInfo(r, owner, idx)
	if not (r.GetObjectType and ns.SafeCall(r.GetObjectType, r) == "Texture") then return nil end
	local tex, atlas
	local a = r.GetAtlas and ns.SafeCall(r.GetAtlas, r)
	if a and a ~= "" then atlas = a else tex = r.GetTexture and ns.SafeCall(r.GetTexture, r) end
	if not tex and not atlas then return nil end
	local layer, sub = r:GetDrawLayer()
	local info = { tex = tex, atlas = atlas, layer = layer or "ARTWORK", sub = sub or 0,
		tc = { r:GetTexCoord() }, col = { r:GetVertexColor() }, alpha = r:GetAlpha() or 1,
		blend = r.GetBlendMode and r:GetBlendMode() or "BLEND", w = r:GetWidth() or 0, h = r:GetHeight() or 0,
		shown = r:IsShown() ~= false, pts = {} }
	for i = 1, (r:GetNumPoints() or 0) do
		local p, rel, rp, x, y = r:GetPoint(i)
		local key
		if rel == nil or owner[rel] then key = "bar" elseif idx[rel] then key = idx[rel] end
		if key then info.pts[#info.pts + 1] = { p, key, rp, x or 0, y or 0 } end
	end
	return info
end
function W.SnapshotBar(sb)
	if type(sb) ~= "table" or not sb.GetStatusBarTexture then return nil end
	local fillT = sb:GetStatusBarTexture()
	local look = { w = sb:GetWidth() or 0, h = sb:GetHeight() or 0, regions = {} }
	if look.h <= 0 then return nil end
	if fillT then
		local a = fillT.GetAtlas and ns.SafeCall(fillT.GetAtlas, fillT)
		if a and a ~= "" then look.fillAtlas = a else look.fill = fillT.GetTexture and ns.SafeCall(fillT.GetTexture, fillT) end
		look.fillCol = { fillT:GetVertexColor() }
		local layer, sub = fillT:GetDrawLayer()
		look.fillLayer, look.fillSub = layer, sub
	end
	look.barCol = { sb:GetStatusBarColor() }
	-- la barra y sus marcos hijos cuentan como «la barra» para los anclajes
	local owner, srcs = { [sb] = true }, { sb }
	for _, c in ipairs({ sb:GetChildren() }) do
		if type(c) == "table" and c.GetRegions and not (c.IsProtected and c:IsProtected()) then owner[c] = true srcs[#srcs + 1] = c end
	end
	local all, idx = {}, {}
	for _, fr in ipairs(srcs) do
		for _, r in ipairs({ fr:GetRegions() }) do
			if r ~= fillT and r.GetObjectType and ns.SafeCall(r.GetObjectType, r) == "Texture" then
				all[#all + 1] = r
				idx[r] = #all
			end
		end
	end
	for i, r in ipairs(all) do look.regions[i] = regionInfo(r, owner, idx) or false end
	if not look.fill and not look.fillAtlas then return nil end
	return look
end
-- Dibuja ese aspecto en una barra nuestra (proporcional a su alto). Sin aspecto, se quita.
function W.SetBarLook(bar, look)
	bar.lookTex = bar.lookTex or {}
	for _, t in ipairs(bar.lookTex) do t:Hide() end
	if type(look) ~= "table" or not (look.fill or look.fillAtlas) then if bar.bg then bar.bg:Show() end return false end
	local s = (bar:GetHeight() or look.h) / look.h
	if s <= 0 then s = 1 end
	local fillT = bar:GetStatusBarTexture()
	if look.fillAtlas then
		bar:SetStatusBarTexture(look.fill or "Interface\\TargetingFrame\\UI-StatusBar")
		fillT = bar:GetStatusBarTexture()
		if fillT and fillT.SetAtlas then pcall(fillT.SetAtlas, fillT, look.fillAtlas, false) end
	else
		bar:SetStatusBarTexture(look.fill)
		fillT = bar:GetStatusBarTexture()
	end
	local bc, fc = look.barCol or {}, look.fillCol or {}
	bar:SetStatusBarColor((bc[1] or 1) * (fc[1] or 1), (bc[2] or 1) * (fc[2] or 1), (bc[3] or 1) * (fc[3] or 1), bc[4] or 1)
	if fillT and look.fillLayer then fillT:SetDrawLayer(look.fillLayer, look.fillSub or 0) end
	if bar.artFill then bar.artFill:Hide() end
	if bar.bg then bar.bg:SetTexture(nil) bar.bg:Hide() end
	local made = {}
	for i, info in ipairs(look.regions or {}) do
		if info then
			local t = bar.lookTex[i]
			if not t then t = bar:CreateTexture(nil, "ARTWORK") bar.lookTex[i] = t end
			made[i] = t
		end
	end
	for i, info in ipairs(look.regions or {}) do
		local t = made[i]
		if t then
			local sub = math.max(-8, math.min(7, info.sub or 0))
			t:SetDrawLayer(info.layer, sub)
			if info.atlas and t.SetAtlas then pcall(t.SetAtlas, t, info.atlas, false) else t:SetTexture(info.tex) end
			local tc = info.tc or {}
			if #tc == 8 then t:SetTexCoord(tc[1], tc[2], tc[3], tc[4], tc[5], tc[6], tc[7], tc[8]) end
			local c = info.col or {}
			t:SetVertexColor(c[1] or 1, c[2] or 1, c[3] or 1, c[4] or 1)
			t:SetAlpha(info.alpha or 1)
			if t.SetBlendMode then pcall(t.SetBlendMode, t, info.blend or "BLEND") end
			t:ClearAllPoints()
			local n = 0
			for _, p in ipairs(info.pts or {}) do
				local rel = p[2] == "bar" and bar or made[p[2]]
				if rel then t:SetPoint(p[1], rel, p[3], (p[4] or 0) * s, (p[5] or 0) * s) n = n + 1 end
			end
			if n == 0 then t:SetPoint("CENTER", bar, "CENTER") end
			if n < 2 then t:SetSize(math.max(0.01, (info.w or 0) * s), math.max(0.01, (info.h or 0) * s)) end
			t:SetShown(info.shown)
		end
	end
	return true
end

function W.SetBarArt(bar, art, frac)
	if not bar.artFill then
		bar.artFill = bar:CreateTexture(nil, "ARTWORK", nil, 2)
		bar:HookScript("OnSizeChanged", function(self) applyArt(self) end)
	end
	bar.mcfArt, bar.mcfFrac = art, frac
	bar:SetValue(frac or 0)
	if art and art.fill then
		bar:SetStatusBarColor(1, 1, 1, 0)   -- el relleno normal no se ve: manda la textura recortada
		if art.bg then
			local file, l, r, t, b
			if art.bgAtlas then file, l, r, t, b = atlasRect(art.bg) end
			if file then bar.bg:SetTexture(file) bar.bg:SetTexCoord(l, r, t, b)
			elseif art.bgAtlas and bar.bg.SetAtlas then pcall(bar.bg.SetAtlas, bar.bg, art.bg, false)
			else bar.bg:SetTexture(art.bg) bar.bg:SetTexCoord(0, 1, 0, 1) end
			bar.bg:SetVertexColor(1, 1, 1, 1)
		else
			bar.bg:SetTexture(W.WHITE) bar.bg:SetTexCoord(0, 1, 0, 1) bar.bg:SetVertexColor(0, 0, 0, 0.75)
		end
	else
		bar.bg:SetTexture(W.WHITE) bar.bg:SetTexCoord(0, 1, 0, 1) bar.bg:SetVertexColor(0, 0, 0, 0.75)
	end
	applyArt(bar)
end

function W.Link(parent, label, size, onClick)
	local b = CreateFrame("Button", nil, parent)
	b.text = W.Text(b, size or 12)
	b.text:SetPoint("LEFT")
	b:SetScript("OnClick", function(self, btn) if onClick then onClick(self, btn) end end)
	function b:SetLabel(t)
		self.text:SetText(t)
		self:SetSize((self.text:GetStringWidth() or 60) + 2, (size or 12) + 6)
	end
	function b:Reskin()
		local r, g, bl = W.Accent()
		if ns.Skin() == "CLASSIC" then r, g, bl = 1, 0.82, 0 end
		if self.hover then r, g, bl = math.min(1, r + 0.2), math.min(1, g + 0.2), math.min(1, bl + 0.2) end
		self.text.mcfSTC(self.text, r, g, bl)
	end
	b:SetScript("OnEnter", function(self)
		self.hover = true self:Reskin()
		if self.tip then
			GameTooltip:SetOwner(self, "ANCHOR_TOP")
			GameTooltip:SetText(self.tip, 1, 1, 1, 1, true)
			GameTooltip:Show()
		end
	end)
	b:SetScript("OnLeave", function(self) self.hover = false self:Reskin() GameTooltip:Hide() end)
	b:SetLabel(label or "")
	b:Reskin()
	return b
end

function W.Check(parent, label, get, set, tip)
	local c = CreateFrame("Button", nil, parent, "BackdropTemplate")
	c:SetSize(14, 14)
	c.mark = c:CreateTexture(nil, "OVERLAY")
	c.mark:SetPoint("TOPLEFT", 3, -3)
	c.mark:SetPoint("BOTTOMRIGHT", -3, 3)
	c.mark:SetTexture(WHITE)
	c.label = W.Text(c, 12)
	c.label:SetPoint("LEFT", c, "RIGHT", 6, 0)
	c.label:SetText(label)
	c.tip = tip
	c:SetHitRectInsets(0, -((c.label:GetStringWidth() or 100) + 8), 0, 0)
	c:SetScript("OnClick", function(self) set(not get()) self:Refresh() end)
	c:SetScript("OnEnter", function(self)
		if self.tip then
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:SetText(self.tip, 1, 1, 1, 1, true)
			GameTooltip:Show()
		end
	end)
	c:SetScript("OnLeave", function() GameTooltip:Hide() end)
	function c:Refresh()
		W.Backdrop(self, "inset")
		local r, g, b = W.Accent()
		self.mark:SetVertexColor(r, g, b)
		self.mark:SetShown(get() and true or false)
	end
	c:Refresh()
	return c
end

function W.Slider(parent, label, min, max, step, get, set, fmt)
	local s = CreateFrame("Slider", nil, parent, "BackdropTemplate")
	s:SetOrientation("HORIZONTAL")
	s:SetSize(160, 10)
	s:SetMinMaxValues(min, max)
	s:SetValueStep(step)
	s:SetObeyStepOnDrag(true)
	s.thumb = s:CreateTexture(nil, "OVERLAY")
	s.thumb:SetTexture(WHITE)
	s.thumb:SetSize(8, 14)
	s:SetThumbTexture(s.thumb)
	s.fmt = fmt or "%d"
	local function clamp(v) return math.max(min, math.min(max, math.floor(v / step + 0.5) * step)) end
	-- flechas a ambos lados: un paso cada clic (5 % la escala, 1 punto la letra)
	local function nudge(d)
		local v = clamp((get() or min) + d * step)
		set(v)
		s:Refresh()
	end
	s.dec = W.Button(s, "<", 20, 18, function() nudge(-1) end)
	s.dec:SetPoint("RIGHT", s, "LEFT", -4, 0)
	s.inc = W.Button(s, ">", 20, 18, function() nudge(1) end)
	s.inc:SetPoint("LEFT", s, "RIGHT", 4, 0)
	s.label = W.Text(s, 12)
	s.label:SetPoint("BOTTOMLEFT", s.dec, "TOPLEFT", 0, 4)
	s.value = W.Text(s, 12)
	s.value:SetPoint("LEFT", s.inc, "RIGHT", 8, 0)
	-- al arrastrar solo se ve el valor; se aplica al soltar (si no, la escala cambia bajo el ratón y se acelera)
	local function dragging(self)
		if self.IsDraggingThumb then return self:IsDraggingThumb() end
		return IsMouseButtonDown and IsMouseButtonDown("LeftButton")
	end
	s:SetScript("OnValueChanged", function(self, v)
		v = clamp(v)
		self.value:SetText(string.format(self.fmt, v))
		if self.busy then return end
		if dragging(self) then self.pending = v else self.pending = nil set(v) end
	end)
	s:SetScript("OnMouseUp", function(self)
		local v = self.pending
		self.pending = nil
		if v and v ~= get() then set(v) end
	end)
	function s:Refresh()
		self.dec:Reskin() self.inc:Reskin()
		W.Backdrop(self, "inset")
		local r, g, b = W.Accent()
		self.thumb:SetVertexColor(r, g, b)
		self.busy = true
		self:SetValue(get())
		self.value:SetText(string.format(self.fmt, get()))
		self.busy = false
	end
	s.label:SetText(label)
	s:Refresh()
	return s
end

function W.Swatch(parent, get, set)
	local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
	b:SetSize(18, 18)
	b.col = b:CreateTexture(nil, "OVERLAY")
	b.col:SetPoint("TOPLEFT", 2, -2)
	b.col:SetPoint("BOTTOMRIGHT", -2, 2)
	b.col:SetTexture(WHITE)
	b:SetScript("OnClick", function(self)
		local r, g, bl, a = get()
		local function apply(restore)
			local nr, ng, nb, na
			if restore then nr, ng, nb, na = unpack(restore)
			else
				nr, ng, nb = ColorPickerFrame:GetColorRGB()
				na = ColorPickerFrame.GetColorAlpha and ColorPickerFrame:GetColorAlpha() or a
			end
			set(nr, ng, nb, na)
			self:Refresh()
		end
		if ColorPickerFrame and ColorPickerFrame.SetupColorPickerAndShow then
			ColorPickerFrame:SetupColorPickerAndShow({
				r = r, g = g, b = bl, opacity = a, hasOpacity = a ~= nil,
				swatchFunc = function() apply() end,
				opacityFunc = function() apply() end,
				cancelFunc = function() apply({ r, g, bl, a }) end,
			})
		end
	end)
	function b:Refresh()
		W.Backdrop(self, "inset")
		local r, g, bl = get()
		self.col:SetVertexColor(r, g, bl)
	end
	b:Refresh()
	return b
end

-- Desplegable sencillo con MenuUtil (moderno) o lista propia
function W.Dropdown(parent, w, options, get, set)
	local b = W.Button(parent, "", w or 140, 20)
	b.text:ClearAllPoints()
	b.text:SetPoint("LEFT", 8, 0)
	b.text:SetPoint("RIGHT", -16, 0)
	b.arrow = W.Text(b, 11)
	b.arrow:SetPoint("RIGHT", -6, 0)
	b.arrow:SetText("v")
	function b:Refresh()
		local cur = get()
		local opts = type(options) == "function" and options() or options
		for _, o in ipairs(opts) do if o.value == cur then self.text:SetText(o.label) return end end
		self.text:SetText(tostring(cur or ""))
	end
	b:SetScript("OnClick", function(self)
		local opts = type(options) == "function" and options() or options
		if MenuUtil and MenuUtil.CreateContextMenu then
			MenuUtil.CreateContextMenu(self, function(_, root)
				if #opts > 20 and root.SetScrollMode then root:SetScrollMode(420) end
				for _, o in ipairs(opts) do
					local label = o.label
					if o.preview then label = "|T" .. o.preview .. ":12:90|t  " .. label end
					root:CreateRadio(label, function() return get() == o.value end, function()
						set(o.value) self:Refresh()
					end)
				end
			end)
		else
			-- sin MenuUtil: rota entre opciones
			local cur, idx = get(), 1
			for i, o in ipairs(opts) do if o.value == cur then idx = i end end
			local n = opts[idx % #opts + 1]
			set(n.value)
			self:Refresh()
		end
	end)
	b:Refresh()
	return b
end

function W.Edit(parent, w, h)
	local e = CreateFrame("EditBox", nil, parent, "BackdropTemplate")
	e:SetSize(w or 140, h or 20)
	e:SetAutoFocus(false)
	e:SetTextInsets(6, 6, 0, 0)
	W.SafeFont(e, W.Font(12))
	e:SetTextColor(0.91, 0.89, 0.82)
	e:SetScript("OnEscapePressed", e.ClearFocus)
	e:SetScript("OnEnterPressed", e.ClearFocus)
	function e:Reskin() W.Backdrop(self, "inset") end
	e:Reskin()
	return e
end

-- Barra de umbrales naranja/amarilla/verde/gris con la marca de la habilidad
function W.ThresholdBar(parent)
	local f = CreateFrame("Frame", nil, parent)
	f:SetHeight(8)
	f.seg = {}
	for i, key in ipairs({ "orange", "yellow", "green", "grey" }) do
		local t = f:CreateTexture(nil, "ARTWORK")
		t:SetTexture(WHITE)
		t:SetVertexColor(unpack(ns.COLORS[key]))
		f.seg[i] = t
	end
	f.mark = f:CreateTexture(nil, "OVERLAY")
	f.mark:SetTexture(WHITE)
	f.mark:SetSize(2, 14)
	f.labels = {}
	for i = 1, 4 do
		f.labels[i] = W.Text(f, 10, 0.6, 0.58, 0.52)
	end
	function f:Set(rec, skill)
		local lo, hi = rec.req, rec.grey + math.max(5, math.floor((rec.grey - rec.req) * 0.15))
		local w = self:GetWidth()
		if w <= 0 then w = 300 end
		local function x(v) return (math.max(lo, math.min(hi, v)) - lo) / math.max(1, hi - lo) * w end
		local edges = { rec.req, rec.yellow, rec.green, rec.grey, hi }
		for i = 1, 4 do
			local t = self.seg[i]
			t:ClearAllPoints()
			t:SetPoint("TOPLEFT", self, "TOPLEFT", x(edges[i]), 0)
			t:SetSize(math.max(1, x(edges[i + 1]) - x(edges[i])), 8)
			local lb = self.labels[i]
			lb:ClearAllPoints()
			lb:SetPoint("TOP", self, "TOPLEFT", x(edges[i]), -10)
			lb:SetText((i == 1 and rec.estimated) and ("≈" .. edges[i]) or edges[i])
		end
		if skill then
			self.mark:Show()
			self.mark:ClearAllPoints()
			self.mark:SetPoint("CENTER", self, "LEFT", x(skill), 0)
		else
			self.mark:Hide()
		end
	end
	return f
end

-- Marca de receta nueva de Forever: atlas del propio cliente teñido de dorado
function W.ForeverMark(parent, size)
	local t = parent:CreateTexture(nil, "OVERLAY")
	t:SetSize(size or 14, size or 14)
	local ok = pcall(t.SetAtlas, t, ns.FOREVER_ATLAS, false)
	if not ok or not t:GetAtlas() then
		t:SetTexture("Interface\\AddOns\\" .. ADDON .. "\\Media\\forever")
	end
	t:SetVertexColor(unpack(ns.FOREVER_TINT))
	return t
end

function W.ItemIcon(itemID)
	if not itemID then return 134400 end
	local ic = ns.SafeCall(C_Item and C_Item.GetItemIconByID, itemID)
	if ic then return ic end
	local it = ns.Items and ns.Items[itemID]
	return it and it[5] and it[5] > 0 and it[5] or 134400
end

-- (1.19.1) nombres ya leídos en memoria, y cada objeto se pide al juego una sola vez
local nameCache, requested = {}, {}
function W.ItemName(itemID)
	if not itemID then return nil end
	local n = nameCache[itemID]
	if n then return n end
	n = ns.SafeCall(C_Item and C_Item.GetItemNameByID, itemID) or ns.SafeCall(GetItemInfo, itemID)
	if n then
		nameCache[itemID] = n
	elseif not requested[itemID] and C_Item and C_Item.RequestLoadItemDataByID then
		requested[itemID] = true
		ns.SafeCall(C_Item.RequestLoadItemDataByID, itemID)
	end
	return n
end
-- mientras llega el nombre: «…» en vez del número del objeto
function W.ItemNameOr(itemID) return W.ItemName(itemID) or "…" end

function W.SpellName(spell)
	local fix = ns.SpellNameFix and ns.SpellNameFix[spell]
	if fix then return fix end
	return ns.SafeCall(C_Spell and C_Spell.GetSpellName, spell) or ns.SafeCall(GetSpellInfo, spell) or ("#" .. spell)
end

function W.Count(itemID)
	local n = ns.SafeCall(C_Item and C_Item.GetItemCount, itemID, false) or ns.SafeCall(GetItemCount, itemID) or 0
	return n
end

-- Barra de desplazamiento vertical arrastrable (y clic en el carril para saltar).
-- get() → valor, máximo, visible (mismas unidades: filas o píxeles); set(v) aplica el valor.
-- Se sincroniza sola (lee get() unas veces por segundo), así vale para cualquier lista o ScrollFrame.
function W.ScrollBar(parent, get, set)
	local sb = CreateFrame("Frame", nil, parent)
	sb:SetWidth(8)
	sb:SetFrameLevel((parent:GetFrameLevel() or 1) + 10)
	sb.track = sb:CreateTexture(nil, "BACKGROUND")
	sb.track:SetPoint("TOP")
	sb.track:SetPoint("BOTTOM")
	sb.track:SetWidth(4)
	sb.track:SetTexture(WHITE)
	sb.track:SetVertexColor(1, 1, 1, 0.06)
	sb.thumb = CreateFrame("Button", nil, sb)
	sb.thumb:SetWidth(8)
	sb.thumb.tex = sb.thumb:CreateTexture(nil, "OVERLAY")
	sb.thumb.tex:SetPoint("TOP")
	sb.thumb.tex:SetPoint("BOTTOM")
	sb.thumb.tex:SetWidth(4)
	sb.thumb.tex:SetTexture(WHITE)
	sb:EnableMouse(true)
	sb.thumb:EnableMouse(true)
	sb.thumb:RegisterForDrag("LeftButton")

	local function cursorY()
		local _, y = GetCursorPosition()
		return (y or 0) / (sb:GetEffectiveScale() or 1)
	end
	local function geom()
		local v, max, view = get()
		v, max, view = v or 0, math.max(0, max or 0), math.max(1, view or 1)
		local h = sb:GetHeight() or 0
		local th = math.max(16, math.min(h, h * view / (view + max)))
		return v, max, h, th
	end
	function sb:Update()
		local v, max, h, th = geom()
		if max <= 0 or h <= 0 then self.thumb:Hide() self.track:Hide() return end
		self.track:Show()
		self.thumb:Show()
		self.thumb:SetHeight(th)
		self.thumb:ClearAllPoints()
		self.thumb:SetPoint("TOP", self, "TOP", 0, -(h - th) * math.max(0, math.min(1, v / max)))
		local r, g, b = W.Accent()
		self.thumb.tex:SetVertexColor(r, g, b, (self.drag or self.thumb:IsMouseOver()) and 1 or 0.7)
	end
	local function startDrag()
		local v = geom()
		sb.drag = { y = cursorY(), v = v }
	end
	sb.thumb:SetScript("OnMouseDown", startDrag)
	sb.thumb:SetScript("OnMouseUp", function() sb.drag = nil sb:Update() end)
	sb.thumb:SetScript("OnDragStart", function() if not sb.drag then startDrag() end end)
	sb.thumb:SetScript("OnDragStop", function() sb.drag = nil sb:Update() end)
	-- clic en el carril: salta ahí y sigue arrastrando
	sb:SetScript("OnMouseDown", function(self)
		local _, max, h, th = geom()
		if max <= 0 then return end
		local top = (self:GetTop() or 0)
		local frac = (top - cursorY() - th / 2) / math.max(1, h - th)
		set(math.max(0, math.min(max, frac * max)))
		startDrag()
	end)
	sb:SetScript("OnMouseUp", function() sb.drag = nil end)
	sb.t = 0
	sb:SetScript("OnUpdate", function(self, el)
		if self.drag then
			if IsMouseButtonDown and not IsMouseButtonDown("LeftButton") then self.drag = nil self:Update() return end
			local _, max, h, th = geom()
			if max > 0 then
				local dy = self.drag.y - cursorY()
				set(math.max(0, math.min(max, self.drag.v + dy / math.max(1, h - th) * max)))
			end
			self:Update()
			return
		end
		self.t = self.t + (el or 0)
		if self.t >= 0.1 then self.t = 0 self:Update() end
	end)
	return sb
end

-- La misma barra para un ScrollFrame con su hijo (lo que se desplaza)
function W.ScrollFor(sf, child, parent)
	local sb = W.ScrollBar(parent or sf:GetParent(), function()
		local view = sf:GetHeight() or 1
		return sf:GetVerticalScroll() or 0, math.max(0, (child:GetHeight() or 0) - view), view
	end, function(v) sf:SetVerticalScroll(v) end)
	sb:SetPoint("TOPRIGHT", sf, "TOPRIGHT", -2, -3)
	sb:SetPoint("BOTTOMRIGHT", sf, "BOTTOMRIGHT", -2, 3)
	return sb
end
