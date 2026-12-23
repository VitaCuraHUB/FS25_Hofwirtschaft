-- Runde 2, B1: keine "(e)", "(en)", "(n)" in irgendeiner Sprachdatei; A7: Preisniveau glatt
local function lies(pfad)
    local f = assert(io.open(MOD_ROOT .. pfad, "r"), pfad)
    local s = f:read("*a")
    f:close()
    return s
end
local anzahl = 0
for _, teil in ipairs({ "amt", "bank", "bankv", "btr", "core", "pg", "rl" }) do
    for _, sprache in ipairs({ "de", "en" }) do
        for name, text in string.gmatch(lies("l10n/parts/" .. teil .. "_" .. sprache .. ".xml"), '<text name="([^"]+)" text="([^"]*)"') do
            anzahl = anzahl + 1
            T.ok(string.find(text, "%([ens]n?%)") == nil, "Ein- und Mehrzahl: " .. sprache .. " " .. name)
        end
    end
end
T.ok(anzahl > 500, "Texte gefunden (" .. anzahl .. ")")

reloadMod{}
T.eq(PGR.mal(40000, 1.024), 41000, "Programm-Betraege glatt")
T.eq(PGR.p8Zuschuss(500000, 20, 40000, 1.024), 41000, "Deckel wie angezeigt")
