-- Aufgaben, die im Spiel auch gehen: Fahrzeug fuer Fuhren, Nachwuchs nur bei Tieren, die welchen bekommen,
-- Warennamen in der Zeile und die Zusatzsaetze in "So geht's".
local BR
local function setup()
    if g_currentMission ~= nil then g_currentMission.hofMenu, g_currentMission.hofPost, g_currentMission.animalSystem = nil, nil, nil end
    reloadMod{ dedicated = true }
    BR = HW.brett
end
setup()

-- ------------------------------------------------------------------ Fuhren: kann der Hof die Ware fahren?
local WEIZEN, BRETTER = Stub.idx("WHEAT"), Stub.idx("BOARDS")
local function wagen(kann, o)
    o = o or {}
    local v = { spec_fillUnit = { fillUnits = { { fillLevel = 0 } } }, spec_tensionBelts = o.flaeche and {} or nil }
    function v:getFillUnitSupportsFillType(_, i) return kann[i] == true end
    return { obj = v }
end
local function hof(fahrzeuge, paletten) return { fahrzeuge = fahrzeuge, paletten = paletten or {} } end
T.eq(BR.ladbar(hof({ wagen({}) }), "WHEAT"), false, "nur ein Traktor")
T.eq(BR.ladbar(hof({ wagen({}), wagen({ [WEIZEN] = true }) }), "WHEAT"), true, "Anhaenger fasst sie")
T.eq(BR.ladbar(hof({ wagen({}, { flaeche = true }) }, { BOARDS = true }), "BOARDS"), true, "Palette und Ladeflaeche")
T.eq(BR.ladbar(hof({ wagen({}) }, { BOARDS = true }), "BOARDS"), false, "Palette ohne Ladeflaeche")
T.eq(BR.ladbar(hof({ wagen({}, { flaeche = true }) }), "BOARDS"), false, "weder Palette noch Fuellraum")
T.eq(BR.ladbar(hof({ { schaden = 0 } }), "WHEAT"), true, "nicht abfragbar: im Zweifel ja")
T.eq(BR.ladbar(hof({ { obj = { spec_fillUnit = { fillUnits = { {} } } } } }), "WHEAT"), true, "ohne Abfrage des Spiels: ja")
do
    local hb = { fahrzeuge = { wagen({}) }, bestand = { BOARDS = 9000 }, erzeugt = { BOARDS = true }, paletten = {},
        stationen = { { id = "a", name = "A", preise = { BOARDS = 0.9 }, x = 1, z = 1 } } }
    local c = { farmId = 1, monat = 40, kid = "Z12", f = 1 }
    local z12 = BR.byKid.Z12.teile
    T.eq(z12(hb, c), nil, "Z12 nicht ohne Anhaenger")
    T.eq(BR.bau.fuhreNachWert(hb, c, { "BOARDS" }, 1000, hb.stationen[1]), nil, "Fuhre nach Wert auch nicht")
    hb.fahrzeuge = { wagen({ [BRETTER] = true }) }
    T.ok(z12(hb, c) ~= nil, "mit Anhaenger schon")
end

-- ------------------------------------------------------------------ Nachwuchs
local stall = Stub.stall(1, { tiere = 4 })
stall.cluster.subTypeIndex = 1
T.eq(BR.stall(stall).zucht, nil, "ohne Angabe des Spiels wie bisher")
local sub = { supportsReproduction = false }
g_currentMission.animalSystem = { getSubTypeByIndex = function() return sub end }
T.eq(BR.stall(stall).zucht, false, "Pferde: kein Nachwuchs")
local c = { farmId = 1, monat = 40, kid = "T07", f = 1 }
T.eq(BR.byKid.T07.teile({ staelle = { { tiere = 4, frei = 4, verbrauch = 0, zucht = false } } }, c), nil, "T07 nicht fuer Pferde")
sub.supportsReproduction = nil
T.eq(BR.stall(stall).zucht, nil, "Tierart sagt nichts: wie bisher")
g_currentMission.animalSystem = nil

-- ------------------------------------------------------------------ Warennamen
local function zelle(waren, was)
    return BR.standZelle({}, { art = "ort", was = was or "ladung", waren = waren, ziel = 3000, sname = "Markt" })
end
T.eq(zelle({ "BOARDS", "PLANKS" })[3].key, "hw_brett_liste2", "zwei")
T.eq(zelle("BOARDS PLANKS WHEAT")[3].key, "hw_brett_liste3", "drei")
local viele = zelle({ "BOARDS", "PLANKS", "WHEAT", "BARLEY" })[3]
T.ok(viele.key == "hw_brett_listeMehr" and viele[3] == "fillType_WHEAT" and viele[4] == nil, "hoechstens drei Namen")
local text = HW.menu.cell(zelle({ "BOARDS", "PLANKS" }))
T.ok(string.find(text, "BOARDS oder PLANKS", 1, true), "Zeile: " .. text)
T.eq(zelle({ "DRYGRASS_WINDROW", "STRAW" }, "ballen").key, "hw_brett_s_ortBallenWare", "Ballensorten in der Zeile")
T.eq(zelle(nil, "ballen").key, "hw_brett_s_ortBallen", "ohne Angabe wie bisher")

-- ------------------------------------------------------------------ So geht's
local function keys(teile, z) return table.concat(BR.wieKeys(teile, z), " ") end
T.eq(keys({ { art = "ort", was = "ladung", waren = { "BOARDS" } } }), "hw_brett_wie_ort_ladung hw_brett_wie_nurHolz", "Holz")
T.eq(keys({ { art = "ort", was = "ladung", waren = "WHEAT" } }), "hw_brett_wie_ort_ladung", "kein Holz")
T.eq(keys({ { art = "ort", was = "ballen", waren = "DRYGRASS_WINDROW STRAW" } }), "hw_brett_wie_ort_ballen hw_brett_wie_nurHeuStroh", "Heu und Stroh")
T.eq(keys({ { art = "ort", was = "ballen", waren = { "STRAW" } } }), "hw_brett_wie_ort_ballen hw_brett_wie_nurStroh", "nur Stroh")
T.eq(keys({ { art = "flaeche", arbeit = "saat", land = 5 }, { art = "flaeche", arbeit = "walze", land = 5 } }),
    "hw_brett_wie_a_saat hw_brett_wie_a_walze hw_brett_wie_nurFeld", "nur das eine Feld")
T.eq(keys({ { art = "flaeche", arbeit = "saat" } }), "hw_brett_wie_a_saat", "jedes Feld")
local trog = { art = "trog" }
T.eq(keys({ trog }, { kid = "T03", teile = { trog } }), "hw_brett_wie_trogVoll", "Kein leerer Trog")
T.eq(keys({ trog }, { kid = "T07", teile = { trog } }), "hw_brett_wie_trogDicht", "zaehlt sofort, darf nie leer sein")
T.eq(keys({ { art = "trog", darfLeer = true } }, { teile = {} }), "hw_brett_wie_trog", "nur nachfuellen")
T.eq(keys({ trog }, { fremd = "jahr", teile = { trog } }), "hw_brett_wie_trog", "fremde Zettel scheitern nie")
for _, k in ipairs({ "nurFeld", "nurHolz", "nurHeuStroh", "nurHeu", "nurStroh", "trogVoll", "trogDicht" }) do
    local key = "hw_brett_wie_" .. k
    T.ok(HW.menu.text(key) ~= key, "Text " .. key)
end
-- die Tierzahl im Text ist die der Mod
for _, k in ipairs({ "trog", "gesund", "stall" }) do
    T.ok(string.find(HW.menu.text("hw_brett_wie_monat_" .. k), "mindestens 5 Tiere", 1, true), "Tierzahl " .. k)
end
