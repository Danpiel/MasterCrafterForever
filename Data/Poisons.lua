-- MasterCrafter Forever · (1.22) Venenos del pícaro: se aprenden con el instructor de pícaros, cada uno
-- a partir de un nivel de personaje (los de la Temporada / Forever no están aquí).
local _, ns = ...
local LEVEL = {
	[8681] = 20, [3420] = 20, [5763] = 24, [8687] = 28, [2835] = 30, [13220] = 32, [6510] = 34,
	[8691] = 36, [2837] = 38, [8694] = 38, [13228] = 40, [11341] = 44, [11357] = 46, [13229] = 48,
	[3421] = 50, [11342] = 52, [11400] = 52, [11358] = 54, [13230] = 56, [11343] = 60,
}
ns.Sources = ns.Sources or {}
for spell, lvl in pairs(LEVEL) do
	if not ns.Sources[spell] then ns.Sources[spell] = { s = "T", l = lvl, rogue = true } end
end
