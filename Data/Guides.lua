-- MasterCrafter Forever · guías de subida de la comunidad (una por profesión)
-- Cada paso: tramo de habilidad y sus opciones { hechizo de la receta, fabricaciones }. La primera
-- opción es la propuesta; las demás son alternativas («Saltar este paso y tomar alternativa»).
-- Los datos de cada receta (materiales, cómo se aprende) salen de la base de datos del addon.
local _, ns = ...
-- (1.22.3) los textos de zonas y consejos van en ns.L (7 idiomas)
ns.Guides = ns.Guides or {}

-- Cocina 1–300 · AlterTime (altertime.es), por Pixpo
ns.Guides[185] = {
	source = "AlterTime",
	author = "Pixpo",
	url = "https://altertime.es/article/guia-de-cocina-1-300-en-world-of-warcraft-forever",
	steps = {
		{ from = 1, to = 50, opts = { { 7751, 55 }, { 7752, 55 }, { 2538, 55 }, { 2540, 55 }, { 8604, 55 } } },
		{ from = 50, to = 100, opts = { { 7753, 55 }, { 7827, 55 }, { 8607, 75 }, { 6499, 55 }, { 2541, 55 }, { 6416, 55 } } },
		{ from = 100, to = 130, opts = { { 7755, 30 }, { 2544, 40 }, { 2546, 35 }, { 2545, 35 } } },
		{ from = 130, to = 150, opts = { { 7755, 25 }, { 3376, 20 }, { 6500, 25 }, { 3398, 25 } } },
		{ from = 150, to = 175, opts = { { 3376, 25 }, { 3398, 25 } } },
		{ from = 175, to = 225, opts = { { 20916, 50 }, { 15855, 50 }, { 3400, 50 } } },
		{ from = 225, to = 275, note = "CLASSIC", opts = { { 18238, 65 }, { 18241, 65 }, { 20626, 65 }, { 15933, 65 }, { 22480, 65 } } },
		{ from = 275, to = 300, note = "CLASSIC", opts = { { 18244, 35 }, { 18243, 35 } } },
	},
}

-- Ingeniería 1–300 · Wowhead («Tried & Tested in Forever»), actualizada el 3/11/2026
ns.Guides[202] = {
	source = "Wowhead",
	author = "Wowhead (Tried & Tested in Forever)",
	url = "https://www.wowhead.com/forever/es/profession-leveling-guides/engineering",
	steps = {
		{ from = 1, to = 30, note = "SAVE", args = { 60 }, opts = { { 3918, 60 } } },
		{ from = 30, to = 50, note = "SAVE", args = { 30 }, opts = { { 3922, 30 } } },
		{ from = 50, to = 51, note = "KEEP_TOOL", opts = { { 7430, 1 } } },
		{ from = 51, to = 75, opts = { { 3923, 29 } } },
		{ from = 75, to = 90, opts = { { 3929, 16 } } },
		{ from = 90, to = 100, opts = { { 3931, 15 } } },
		{ from = 100, to = 105, opts = { { 3973, 5 } } },
		{ from = 105, to = 125, opts = { { 3938, 25 } } },
		{ from = 125, to = 135, opts = { { 3978, 10 } } },
		{ from = 135, to = 150, opts = { { 3942, 23 } } },
		{ from = 150, to = 160, opts = { { 3953, 12 } } },
		{ from = 160, to = 175, opts = { { 3955, 15 } } },
		{ from = 175, to = 194, opts = { { 12585, 51 } } },
		{ from = 194, to = 195, note = "KEEP_TOOL", opts = { { 12590, 1 } } },
		{ from = 195, to = 200, opts = { { 12589, 5 } } },
		{ from = 200, to = 215, opts = { { 12591, 18 } } },
		{ from = 215, to = 238, opts = { { 12599, 33 } } },
		{ from = 238, to = 250, opts = { { 12619, 15 } } },
		{ from = 250, to = 260, opts = { { 19788, 27 } } },
		{ from = 260, to = 285, note = "VENDOR2", args = { "Cortallave Volopiñón", "Sovik" }, opts = { { 19791, 25 } } },
		{ from = 285, to = 300, note = "VENDOR1", args = { "Xizzer Raybuja" }, opts = { { 19795, 15 } } },
	},
}

-- Encantamiento 1–300 · Wowhead («Tried & Tested in Forever»), actualizada el 3/11/2026
ns.Guides[333] = {
	source = "Wowhead",
	author = "Wowhead (Tried & Tested in Forever)",
	url = "https://www.wowhead.com/forever/es/profession-leveling-guides/enchanting",
	steps = {
		{ from = 1, to = 2, note = "ROD_FIRST", opts = { { 7421, 1 } } },
		{ from = 2, to = 20, info = "DE", icon = 13262 },
		{ from = 20, to = 79, opts = { { 14293, 59 } } },
		{ from = 79, to = 90, opts = { { 7426, 11 } } },
		{ from = 90, to = 100, opts = { { 7457, 10 } } },
		{ from = 100, to = 101, note = "ROD", args = { 155 }, opts = { { 7795, 1 } } },
		{ from = 101, to = 110, opts = { { 14807, 9 } } },
		{ from = 110, to = 135, note = "VENDOR2", args = { "Dalria", "Kulwia" }, opts = { { 13419, 25 } } },
		{ from = 135, to = 155, opts = { { 13501, 20 } } },
		{ from = 155, to = 156, note = "ROD", args = { 200 }, opts = { { 13628, 1 } } },
		{ from = 156, to = 185, note = "VENDOR2", args = { "Dalria", "Kulwia" }, opts = { { 13536, 36 } } },
		{ from = 185, to = 200, opts = { { 13661, 15 } } },
		{ from = 200, to = 201, note = "ROD", args = { 290 }, opts = { { 13702, 1 } } },
		{ from = 201, to = 220, opts = { { 13661, 26 } } },
		{ from = 220, to = 225, opts = { { 13746, 5 } } },
		{ from = 225, to = 230, opts = { { 13815, 5 } } },
		{ from = 230, to = 235, opts = { { 13836, 5 } } },
		{ from = 235, to = 250, opts = { { 13858, 16 } } },
		{ from = 250, to = 265, note = "VENDOR1", args = { "Lokhtos Tratoscuro" }, opts = { { 25127, 15 } } },
		{ from = 265, to = 294, note = "VENDOR2", args = { "Mythrin'dir", "Daniel Bartlett" }, opts = { { 20017, 30 } } },
		{ from = 294, to = 295, note = "ROD_LAST", args = { "Lorelae Cantinvernal" }, opts = { { 20051, 1 } } },
		{ from = 295, to = 300, note = "VENDOR1", args = { "Lorelae Cantinvernal" }, opts = { { 20015, 5 } } },
	},
}

-------------------------------------------------------------------------------
-- (1.13) Más guías. Si una profesión tiene varias fuentes, ns.Guides[profesión] es una lista y se
-- fusionan en una sola al cargar (ver GuideView: las recetas de las otras pasan a alternativas y se
-- propone la más barata). Los pasos de recolección van por zonas (zones, text, items).
-------------------------------------------------------------------------------
local WH = "Wowhead (Tried & Tested in Forever)"
local function wh(slug) return "https://www.wowhead.com/forever/es/profession-leveling-guides/" .. slug end
local function at(slug) return "https://altertime.es/article/" .. slug end

-- Cocina: AlterTime (la de antes) y Wowhead
ns.Guides[185] = { ns.Guides[185], {
	source = "Wowhead", author = WH, url = wh("cooking"),
	steps = {
		{ from = 1, to = 50, opts = { { 7751, 49 } } },
		{ from = 50, to = 100, note = "VENDOR2", args = { "Tharynn Bouden", "Naal Correbruma" }, opts = { { 7753, 51 } } },
		{ from = 100, to = 175, note = "VENDOR1", args = { "Kilxx" }, opts = { { 7755, 120 } } },
		{ from = 175, to = 225, note = "VENDOR1", args = { "Kelsey Yance" }, opts = { { 20916, 51 } } },
		{ from = 225, to = 275, note = "VENDOR1", args = { "Gikkix" }, opts = { { 18238, 51 } } },
		{ from = 275, to = 300, note = "VENDOR2", args = { "Vivianna", "Sheendra Pastoalto" }, opts = { { 18246, 25 } } },
	},
} }

-- Primeros auxilios 1–300 · AlterTime
ns.Guides[129] = {
	source = "AlterTime", author = "Pixpo", url = at("guia-de-primeros-auxilios-1-300-en-world-of-warcraft-forever"),
	steps = {
		{ from = 1, to = 40, opts = { { 3275, 50 }, { 1244431, 81 } } },
		{ from = 40, to = 80, opts = { { 3276, 52 } } },
		{ from = 80, to = 115, opts = { { 3277, 50 } } },
		{ from = 115, to = 150, opts = { { 3278, 50 } } },
		{ from = 150, to = 180, opts = { { 7928, 42 } } },
		{ from = 180, to = 210, opts = { { 7929, 46 } } },
		{ from = 210, to = 225, opts = { { 10840, 17 } } },
		{ from = 225, to = 240, note = "CLASSIC", opts = { { 1244435, 16 } } },
		{ from = 240, to = 260, note = "CLASSIC", opts = { { 10841, 30 } } },
		{ from = 260, to = 275, note = "CLASSIC", opts = { { 18629, 20 } } },
		{ from = 275, to = 300, note = "CLASSIC", opts = { { 1244436, 30 } } },
	},
}

-- Peletería: AlterTime (1–225) y Wowhead (1–300)
ns.Guides[165] = { {
	source = "AlterTime", author = "Pixpo", url = at("guia-de-peleteria-1-300-en-world-of-warcraft-forever"),
	steps = {
		{ from = 1, to = 30, opts = { { 2881, 33 } } },
		{ from = 30, to = 55, opts = { { 3816, 27 } } },
		{ from = 55, to = 75, opts = { { 3756, 21 } } },
		{ from = 75, to = 80, opts = { { 20648, 8 } } },
		{ from = 80, to = 90, opts = { { 3817, 10 } } },
		{ from = 90, to = 110, opts = { { 3763, 19 } } },
		{ from = 110, to = 115, opts = { { 9068, 24 } } },
		{ from = 115, to = 125, opts = { { 3766, 10 } } },
		{ from = 125, to = 130, opts = { { 20649, 7 } } },
		{ from = 130, to = 140, opts = { { 3818, 20 } } },
		{ from = 140, to = 155, opts = { { 3764, 20 } } },
		{ from = 155, to = 165, opts = { { 7151, 10 } } },
		{ from = 165, to = 195, opts = { { 7156, 36 } } },
		{ from = 195, to = 210, opts = { { 10507, 21 } } },
		{ from = 210, to = 225, opts = { { 10548, 15 } } },
	},
}, {
	source = "Wowhead", author = WH, url = wh("leatherworking"),
	steps = {
		{ from = 1, to = 30, opts = { { 2881, 32 } } },
		{ from = 30, to = 45, opts = { { 2152, 20 } } },
		{ from = 45, to = 55, opts = { { 3816, 10 } } },
		{ from = 55, to = 85, opts = { { 3756, 35 } } },
		{ from = 85, to = 100, opts = { { 3763, 20 } } },
		{ from = 100, to = 115, opts = { { 7135, 15 } } },
		{ from = 115, to = 118, opts = { { 2167, 7 } } },
		{ from = 118, to = 125, opts = { { 3766, 7 } } },
		{ from = 125, to = 135, opts = { { 3818, 10 } } },
		{ from = 135, to = 143, opts = { { 3766, 18 } } },
		{ from = 143, to = 145, opts = { { 3818, 12 } } },
		{ from = 145, to = 155, opts = { { 3770, 25 } } },
		{ from = 155, to = 160, opts = { { 7151, 5 } } },
		{ from = 160, to = 180, note = "VENDOR1", args = { "Rikqiz" }, opts = { { 3778, 20 } } },
		{ from = 180, to = 185, opts = { { 7151, 12 } } },
		{ from = 185, to = 190, note = "VENDOR1", args = { "Rikqiz" }, opts = { { 3778, 7 } } },
		{ from = 190, to = 200, opts = { { 7156, 20 } } },
		{ from = 200, to = 210, opts = { { 10487, 20 } } },
		{ from = 210, to = 225, opts = { { 10548, 15 } } },
		{ from = 225, to = 230, opts = { { 19058, 5 } } },
		{ from = 230, to = 240, opts = { { 10548, 20 } } },
		{ from = 240, to = 255, note = "VENDOR2", args = { "Leonard Porter", "Werg Filospeso" }, opts = { { 19049, 15 } } },
		{ from = 255, to = 260, note = "VENDOR1", args = { "Zannok Perforapieles" }, opts = { { 19048, 6 } } },
		{ from = 260, to = 270, note = "VENDOR2", args = { "Leonard Porter", "Werg Filospeso" }, opts = { { 19049, 20 } } },
		{ from = 270, to = 300, note = "VENDOR1", args = { "Zannok Perforapieles" }, opts = { { 19088, 33 } } },
	},
} }

-- Herrería: AlterTime (1–225) y Wowhead (1–300)
ns.Guides[164] = { {
	source = "AlterTime", author = "Pixpo", url = at("guia-de-herreria-1-300-en-world-of-warcraft-forever"),
	steps = {
		{ from = 1, to = 25, opts = { { 2660, 30 } } },
		{ from = 25, to = 50, opts = { { 3320, 30 } } },
		{ from = 50, to = 67, opts = { { 3326, 36 } } },
		{ from = 67, to = 75, opts = { { 3323, 8 } } },
		{ from = 75, to = 80, opts = { { 2666, 5 } } },
		{ from = 80, to = 95, opts = { { 2668, 15 } } },
		{ from = 95, to = 100, opts = { { 2672, 5 } } },
		{ from = 100, to = 112, opts = { { 3337, 20 } } },
		{ from = 112, to = 125, opts = { { 2672, 13 } } },
		{ from = 125, to = 140, opts = { { 2742, 24 } } },
		{ from = 140, to = 165, opts = { { 9985, 29 } } },
		{ from = 165, to = 175, opts = { { 3501, 15 } } },
		{ from = 175, to = 185, opts = { { 7223, 10 } } },
		{ from = 185, to = 215, opts = { { 9931, 36 } } },
		{ from = 215, to = 225, opts = { { 9959, 10 } } },
	},
}, {
	source = "Wowhead", author = WH, url = wh("blacksmithing"),
	steps = {
		{ from = 1, to = 30, opts = { { 2660, 32 } } },
		{ from = 30, to = 65, opts = { { 3320, 42 } } },
		{ from = 65, to = 75, opts = { { 2661, 10 } } },
		{ from = 75, to = 80, opts = { { 19666, 5 } } },
		{ from = 80, to = 90, opts = { { 2668, 10 } } },
		{ from = 90, to = 100, opts = { { 2666, 13 } } },
		{ from = 100, to = 105, opts = { { 2674, 5 } } },
		{ from = 105, to = 110, opts = { { 2666, 10 } } },
		{ from = 110, to = 125, opts = { { 2668, 15 } } },
		{ from = 125, to = 129, opts = { { 8768, 6 } } },
		{ from = 129, to = 140, opts = { { 9985, 11 } } },
		{ from = 140, to = 147, opts = { { 2672, 17 } } },
		{ from = 147, to = 155, opts = { { 3501, 8 } } },
		{ from = 155, to = 165, opts = { { 3506, 12 } } },
		{ from = 165, to = 183, opts = { { 3501, 31 } } },
		{ from = 183, to = 190, opts = { { 9928, 7 } } },
		{ from = 190, to = 200, opts = { { 7223, 16 } } },
		{ from = 200, to = 205, opts = { { 9928, 5 } } },
		{ from = 205, to = 210, opts = { { 9931, 5 } } },
		{ from = 210, to = 215, opts = { { 9928, 12 } } },
		{ from = 215, to = 225, opts = { { 9959, 10 } } },
		{ from = 225, to = 235, opts = { { 16640, 15 } } },
		{ from = 235, to = 240, opts = { { 9961, 12 } } },
		{ from = 240, to = 246, opts = { { 9968, 17 } } },
		{ from = 246, to = 250, opts = { { 10001, 12 } } },
		{ from = 250, to = 257, opts = { { 19669, 10 } } },
		{ from = 257, to = 270, note = "VENDOR1", args = { "Magnus Vespescarcha" }, opts = { { 10013, 20 } } },
		{ from = 270, to = 275, note = "VENDOR1", args = { "Pexmit" }, opts = { { 1252365, 5 } } },
		{ from = 275, to = 279, note = "VENDOR1", args = { "Magnus Vespescarcha" }, opts = { { 16969, 4 } } },
		{ from = 279, to = 300, note = "VENDOR1", args = { "Pexmit" }, opts = { { 1252365, 24 } } },
	},
} }

-- Alquimia: AlterTime y Wowhead
ns.Guides[171] = { {
	source = "AlterTime", author = "Pixpo", url = at("guia-de-alquimia-1-300-en-world-of-warcraft-forever"),
	steps = {
		{ from = 1, to = 10, opts = { { 1245250, 9 } } },
		{ from = 10, to = 55, opts = { { 7183, 45 } } },
		{ from = 55, to = 65, opts = { { 2331, 15 } } },
		{ from = 65, to = 90, opts = { { 2334, 27 } } },
		{ from = 90, to = 120, opts = { { 3171, 30 } } },
		{ from = 120, to = 130, opts = { { 3173, 10 } } },
		{ from = 130, to = 150, opts = { { 7837, 20 } } },
		{ from = 150, to = 165, opts = { { 7845, 15 } } },
		{ from = 165, to = 195, opts = { { 3452, 36 } } },
		{ from = 195, to = 235, opts = { { 7259, 62 } } },
		{ from = 235, to = 250, note = "CLASSIC", opts = { { 11465, 15 } } },
		{ from = 250, to = 260, note = "CLASSIC", opts = { { 17551, 47 } } },
		{ from = 260, to = 265, note = "CLASSIC", opts = { { 11465, 10 } } },
		{ from = 265, to = 300, note = "CLASSIC", opts = { { 17554, 47 } } },
	},
}, {
	source = "Wowhead", author = WH, url = wh("alchemy"),
	steps = {
		{ from = 1, to = 12, opts = { { 1245250, 11 } } },
		{ from = 12, to = 55, opts = { { 7183, 43 } } },
		{ from = 55, to = 65, opts = { { 2331, 10 } } },
		{ from = 65, to = 90, opts = { { 2334, 26 } } },
		{ from = 90, to = 120, opts = { { 3171, 30 } } },
		{ from = 120, to = 160, opts = { { 3173, 43 } } },
		{ from = 160, to = 195, opts = { { 3452, 38 } } },
		{ from = 195, to = 205, opts = { { 11449, 10 } } },
		{ from = 205, to = 225, opts = { { 11448, 20 } } },
		{ from = 225, to = 226, note = "PHILO", args = { "Alquimista Morterozugg" }, opts = { { 11459, 1 } } },
		{ from = 226, to = 240, opts = { { 11448, 20 } } },
		{ from = 240, to = 260, opts = { { 11460, 23 } } },
		{ from = 260, to = 270, note = "VENDOR2", args = { "Ulthir", "Algernon" }, opts = { { 17553, 10 } } },
		{ from = 270, to = 300, note = "ALC_SUBLIME", opts = { { 1231583, 31 } } },
	},
} }

-- Sastrería: AlterTime (1–225) y Wowhead (1–300)
ns.Guides[197] = { {
	source = "AlterTime", author = "Pixpo", url = at("guia-de-sastreria-1-300-en-world-of-warcraft-forever"),
	steps = {
		{ from = 1, to = 30, opts = { { 2963, 30 } } },
		{ from = 30, to = 55, opts = { { 8776, 28 } } },
		{ from = 55, to = 80, opts = { { 2964, 45 } } },
		{ from = 80, to = 95, opts = { { 2402, 22 } } },
		{ from = 95, to = 100, opts = { { 3848, 5 } } },
		{ from = 100, to = 120, opts = { { 3839, 54 } } },
		{ from = 120, to = 140, opts = { { 3852, 29 } } },
		{ from = 140, to = 150, opts = { { 3865, 23 } } },
		{ from = 150, to = 170, opts = { { 8791, 20 } } },
		{ from = 170, to = 190, opts = { { 8799, 26 } } },
		{ from = 190, to = 215, opts = { { 12053, 38 } } },
		{ from = 215, to = 225, opts = { { 12065, 26 } } },
	},
}, {
	source = "Wowhead", author = WH, url = wh("tailoring"),
	steps = {
		{ from = 1, to = 43, opts = { { 2963, 54 } } },
		{ from = 43, to = 45, opts = { { 2385, 2 } } },
		{ from = 45, to = 70, opts = { { 8776, 33 } } },
		{ from = 70, to = 75, opts = { { 2397, 7 } } },
		{ from = 75, to = 81, opts = { { 2964, 12 } } },
		{ from = 81, to = 100, opts = { { 2402, 27 } } },
		{ from = 100, to = 110, opts = { { 3839, 10 } } },
		{ from = 110, to = 125, opts = { { 3848, 19 } } },
		{ from = 125, to = 132, opts = { { 8760, 7 } } },
		{ from = 132, to = 139, opts = { { 6690, 8 } } },
		{ from = 139, to = 140, opts = { { 3871, 1 } } },
		{ from = 140, to = 149, opts = { { 3865, 11 } } },
		{ from = 149, to = 160, opts = { { 8764, 11 } } },
		{ from = 160, to = 170, opts = { { 8770, 10 } } },
		{ from = 170, to = 180, opts = { { 12048, 10 } } },
		{ from = 180, to = 190, opts = { { 12061, 11 } } },
		{ from = 190, to = 205, opts = { { 12053, 17 } } },
		{ from = 205, to = 214, opts = { { 18401, 11 } } },
		{ from = 214, to = 234, opts = { { 18402, 21 } } },
		{ from = 234, to = 250, note = "VENDOR1", args = { "Darnall" }, opts = { { 18409, 18 } } },
		{ from = 250, to = 260, note = "VENDOR1", args = { "Darnall" }, opts = { { 18423, 12 } } },
		{ from = 260, to = 280, note = "VENDOR1", args = { "Pexmit" }, opts = { { 1257487, 25 } } },
		{ from = 280, to = 285, note = "VENDOR1", args = { "Meilosh" }, opts = { { 23662, 8 } } },
		{ from = 285, to = 292, note = "VENDOR1", args = { "Mishta" }, opts = { { 1297120, 7 } } },
		{ from = 292, to = 299, note = "VENDOR1", args = { "Mishta" }, opts = { { 1297121, 9 } } },
		{ from = 299, to = 300, note = "VENDOR1", args = { "Mishta" }, opts = { { 1297122, 4 } } },
	},
} }

-- Pesca 1–300 · ExpCarry (por zonas)
ns.Guides[356] = {
	source = "ExpCarry", author = "ExpCarry", url = "https://expcarry.com/es/guia-pesca-wow-forever",
	steps = {
		{ from = 1, to = 75, info = "ZONE", items = { 6291, 6289 },
			zones = ns.L.GZ_F1Z,
			text = ns.L.GZ_F1T },
		{ from = 75, to = 150, info = "ZONE",
			zones = ns.L.GZ_F2Z,
			text = ns.L.GZ_F2T },
		{ from = 150, to = 225, info = "ZONE", items = { 8365, 6358 },
			zones = ns.L.GZ_F3Z,
			text = ns.L.GZ_F3T },
		{ from = 225, to = 300, info = "ZONE",
			zones = ns.L.GZ_F4Z,
			text = ns.L.GZ_F4T },
	},
}

-- Desuello 1–300 · ExpCarry (por zonas)
ns.Guides[393] = {
	source = "ExpCarry", author = "ExpCarry", url = "https://expcarry.com/es/guia-desuello-wow-forever",
	steps = {
		{ from = 1, to = 75, info = "ZONE", items = { 2934, 2318, 783 },
			zones = ns.L.GZ_S1Z,
			text = ns.L.GZ_S1T },
		{ from = 75, to = 150, info = "ZONE", items = { 2318, 2319, 4232 },
			zones = ns.L.GZ_S2Z,
			text = ns.L.GZ_S2T },
		{ from = 150, to = 225, info = "ZONE", items = { 2319, 4234, 4304 },
			zones = ns.L.GZ_S3Z },
		{ from = 225, to = 275, info = "ZONE", items = { 4304 },
			zones = ns.L.GZ_S4Z },
		{ from = 275, to = 300, info = "ZONE", items = { 8170 },
			zones = ns.L.GZ_S5Z },
	},
}

-- (1.22) Venenos (pícaro) 1–300 · propia de MasterCrafter: en cada tramo la receta naranja (punto seguro)
-- más barata y otras que también suben. Los venenos se aprenden con el instructor de pícaros; el polvo
-- de descomposición y la esencia de dolor los vende el proveedor de venenos.
ns.Guides[40] = {
	source = "MasterCrafter",
	author = "MasterCrafter",
	steps = {
		{ from = 1, to = 125, opts = { { 8681, 125 } } },
		{ from = 125, to = 150, opts = { { 3420, 30 }, { 8681, 30 } } },
		{ from = 150, to = 165, opts = { { 5763, 15 }, { 6510, 18 }, { 8687, 18 } } },
		{ from = 165, to = 185, opts = { { 13220, 20 }, { 2835, 22 }, { 8687, 24 } } },
		{ from = 185, to = 205, opts = { { 8691, 20 }, { 2837, 22 }, { 13220, 24 } } },
		{ from = 205, to = 225, opts = { { 13228, 20 }, { 8694, 22 }, { 2837, 22 } } },
		{ from = 225, to = 245, opts = { { 11341, 20 }, { 13228, 24 } } },
		{ from = 245, to = 265, opts = { { 13229, 20 }, { 11357, 22 }, { 11341, 24 } } },
		{ from = 265, to = 285, opts = { { 11342, 20 }, { 11400, 20 }, { 3421, 22 } } },
		{ from = 285, to = 300, opts = { { 13230, 15 }, { 11358, 18 }, { 11342, 18 } } },
	},
}
