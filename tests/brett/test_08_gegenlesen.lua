-- Dorfbrett Stufe 2: Befunde aus dem zweiten Gegenlesen
local BR
local function setup()
    local m = g_currentMission
    if m ~= nil then m.hofMenu, m.hofPost, m.hofBuchLiefert, m.hofZettelGeschafft, m.hofNachbarn = nil, nil, nil, nil, nil end
    Stub.baeume = {}
    reloadMod{ dedicated = true }
    BR = HW.brett
    BR.WERTE.besonders = false
    BR.WERTE.kleinUmsatz = 0
    Stub.feld(1, "WHEAT", "Katie", { ha = 2 })
    Stub.station("Markt A", { WHEAT = 0.5, BOARDS = 1, WOOL = 1 })
    Stub.start()
    Stub.newConnection(1)
    Stub.update(10000)
end
local function st() return BR.hof(1) end
local function takt() Stub.update(10000) end
local function neu(teile, o)
    o = o or {}
    local z = { id = o.id or "A", kid = o.kid or "F11", revier = "feld", wer = "amt", monat = HW.month(), wert = 2000, teile = teile }
    for _, t in ipairs(teile) do t.stand = 0 end
    st().zettel = { z }
    return z
end
local function nimm(z) T.ok(BR.annehmen(1, z.id), "angenommen " .. z.kid) takt() end
local function monat() Stub.nextMonth(); takt() end

-- ------------------------------------------------------------------ Zaun: vorher kuerzen zaehlt nicht
local function zaun(p, meter)
    p.spec_husbandryFence = { fence = { getSegments = function() return { {
        getStartPos = function() return 0, 0, 0 end, getEndPos = function() return meter, 0, 0 end } } end } }
end
setup()
local s = Stub.stall(1, { tiere = 10, ware = "WOOL" })
zaun(s, 100); takt()
monat()
zaun(s, 60)
local z = neu({ { art = "zaun", ziel = 40 } }, { kid = "T12" })
nimm(z)
zaun(s, 100); takt()
T.eq(z.teile[1].stand, 0, "abgerissen und wieder aufgebaut: nichts")
zaun(s, 140); takt()
T.eq(z.teile[1].stand, 40, "wirklich laenger zaehlt")
-- nach zwoelf Monaten ist die alte Laenge vergessen
zaun(s, 60)
for _ = 1, 13 do monat() end
z = neu({ { art = "zaun", ziel = 40 } }, { kid = "T12" })
nimm(z)
zaun(s, 100); takt()
T.eq(z.teile[1].stand, 40, "nach einem Jahr gilt die jetzige Laenge")

-- ------------------------------------------------------------------ Vorrat: Fahrsilo und gekaufte Ballen
local function fahrsilo(liter)
    local b = { fillLevel = liter, outputFillType = Stub.idx("SILAGE") }
    Stub.welt.placeables[#Stub.welt.placeables + 1] = { spec_bunkerSilo = { bunkerSilo = b },
        getOwnerFarmId = function() return 1 end, getUniqueId = function() return "fahrsilo" end }
    return b
end
local function ballen(liter)
    g_currentMission.itemSystem = { itemsToSave = { a = { item = { fillType = Stub.idx("SILAGE"), fillLevel = liter,
        ownerFarmId = 1 } } } }
end
local function heu()
    setup()
    local x = neu({ { art = "bestand", waren = { "DRYGRASS_WINDROW", "SILAGE" }, ziel = 4000 } }, { kid = "T13" })
    return x, Stub.geraet(1, "processMowerArea", { spec = "spec_mower", pixel = 500 })
end
local maeher
z, maeher = heu()
local f = fahrsilo(6000)
nimm(z)
maeher.fahr(1)
f.fillLevel = 0
local silo = Stub.silo(1, { SILAGE = 6000 }); takt()
T.eq(z.teile[1].stand, 0, "alte Silage aus dem Fahrsilo umgeladen: nichts")
f.fillLevel = 1500; takt()
T.eq(z.teile[1].stand, 1500, "neue Silage im Fahrsilo zaehlt")

z, maeher = heu()
nimm(z)
maeher.fahr(1); maeher.fahr(1)
ballen(5000); takt()
T.eq(z.teile[1].stand, 0, "neue Ballen ohne eigenes Pressen: gekauft")
local presse = Stub.geraet(1, "processBalerArea", { spec = "spec_baler", pixel = 3000 })
takt(); presse.fahr(1); takt()
T.ok(z.fertig, "selbst gepresst zaehlt")
g_currentMission.itemSystem = nil

-- ------------------------------------------------------------------ Stamm: nur der mitgebrachte
local function fahrzeug(x)
    local v = Stub.vehicle(1, "t.xml", 500)
    v.rootNode = { x = x, z = 500 }
    function v:getIsControlled() return true end
    return v
end
setup()
local alt = Stub.baum(5003, 500, false)      -- lag schon beim Annehmen da, direkt neben dem Platz
z = neu({ { art = "ort", was = "stamm", ziel = 1, x = 5000, z = 500, sname = "Markt A" } }, { kid = "Z11" })
nimm(z)
fahrzeug(5005)
takt()
T.ok(not z.fertig and not alt.weg, "der Stamm von vorher bleibt liegen")
local fremd = Stub.baum(4980, 500, false)    -- 25 m vom Fahrzeug
takt()
T.ok(not z.fertig and not fremd.weg, "fremder Stamm in 25 m Abstand bleibt")
local mein = Stub.baum(5008, 500, false)
takt()
T.ok(z.fertig and mein.weg and not fremd.weg and not alt.weg, "der mitgebrachte zaehlt")
Stub.baeume = {}

-- ------------------------------------------------------------------ erste Mahd ohne Zettel
setup()
while HW.monthOfYear(HW.month()) ~= 5 do monat() end
maeher = Stub.geraet(1, "processMowerArea", { spec = "spec_mower", pixel = 5000 })
takt(); maeher.fahr(1)
T.eq(st().gemaeht["1"], HW.month(), "im Mai vorgemerkt, auch ohne Zettel")
local t11 = BR.byKid.T11.teile({ geraete = { mahd = true }, wiese = 2, felderInfo = { { land = 1, ha = 2, x = 1, z = 1, gras = true } } },
    { farmId = 1, monat = HW.month() + 2, gemaeht = st().gemaeht })
T.ok(t11 ~= nil, "im Juli ist der zweite Schnitt moeglich")
setup()
while HW.monthOfYear(HW.month()) ~= 9 do monat() end
maeher = Stub.geraet(1, "processMowerArea", { spec = "spec_mower", pixel = 5000 })
takt()
T.ok(not maeher.wa.hwMess, "sonst wird ohne Zettel nichts umhuellt")

-- ------------------------------------------------------------------ zur Jahreszeit, ohne gleich zu wiederholen
setup()
local kat = BR.KATALOG
local function k(kid, revier, monate) return { kid = kid, revier = revier, wer = "amt", klasse = kid, monate = monate,
    teile = function() return { { art = "faellen", ziel = 1 } } end } end
local function wahl(liste, verlauf)
    BR.KATALOG = liste
    local w = BR.dreiZettel({ farmId = 1, monat = 25, kal = 1, hb = {}, verlauf = verlauf, klasse = {}, oft = {} }, function() end)
    BR.KATALOG = kat
    return w
end
local winter = { 11, 12, 1, 2 }
local alle = { 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12 }
local f05 = k("F05", "feld", alle)
f05.mag = { 1 }
local w = wahl({ k("F22", "feld", winter), f05 }, { F22 = 24 })
T.eq(w.feld.kat.kid, "F05", "nicht noch einmal der vom Vormonat")
w = wahl({ k("F22", "feld", winter), k("F05", "feld", alle), k("T03", "tiere", winter) }, { F22 = 24 })
T.ok(w.feld.kat.kid == "F05" and w.tiere.kat.kid == "T03", "Jahreszeit aus einem anderen Revier")
w = wahl({ k("F22", "feld", winter), k("F05", "feld", alle) , k("T02", "tiere", alle) }, { F22 = 24 })
T.eq(w.feld.kat.kid, "F22", "gibt es sonst nirgends etwas zur Jahreszeit, doch noch einmal")

-- ------------------------------------------------------------------ Etwas Neues: seltener, mit Betrieb
setup()
local t = BR.byKid.Z03.teile({ bestand = { WOOL = 100 }, erzeugt = {}, gemacht = {},
    betriebe = { { name = "Webstube", linien = { { inputs = { "WOOL" }, outputs = { "FABRIC" } } } } } },
    { farmId = 1, monat = 16, kid = "Z03" })
T.eq(t[1].sname, "Webstube", "der Betrieb steht dabei")
T.ok(string.find(BR.standText({ teile = t }), "Webstube", 1, true), "auch im Text")
local function z03(oft)
    return BR.waehle({ farmId = 1, monat = 25, kal = 1, verlauf = {}, klasse = {}, oft = { Z03 = oft },
        hb = { bestand = { WOOL = 100 }, erzeugt = {}, gemacht = {}, stationen = {}, fahrzeuge = {}, staelle = {},
            betriebe = { { linien = { { inputs = { "WOOL" }, outputs = { "FABRIC" } } } } } } }, "beide")
end
T.ok(z03({ 20 }) ~= nil, "ein zweites Mal im Jahr geht")
T.ok(z03({ 16, 20 }) == nil, "ein drittes Mal nicht")

-- ------------------------------------------------------------------ Abladestelle und Holzhandel
setup()
local station = Stub.welt.stationen[1]
station.unloadTriggers = { { exactFillRootNode = { x = 4321, z = 77 } } }
local liste = BR.stationen({ WHEAT = true })
T.ok(liste[1].x == 4321 and liste[1].z == 77, "der Punkt ist die Abladestelle")
local stationen = { { id = "a", name = "Saege", x = 1, z = 1, preise = {}, holz = true },
    { id = "b", name = "Markt", x = 2, z = 2, preise = {} } }
for monatNr = 1, 12 do
    local z11 = BR.byKid.Z11.teile({ land = true, fahrzeuge = { {} }, baeume = 1, stationen = stationen },
        { farmId = 1, monat = monatNr, kid = "Z11" })
    T.eq(z11[2].sname, "Markt", "der Stamm geht nicht zum Holzhandel")
end

-- ------------------------------------------------------------------ Texte
local function lies(p) local d = assert(io.open(MOD_ROOT .. "l10n/parts/" .. p)) local x = d:read("*a") d:close() return x end
local de, en = lies("brett_de.xml"), lies("brett_en.xml")
for _, weg in ipairs({ "Die erste Wolle des Jahres", "Festplatz", "beides an einen Platz", "f\195\188r den Nachbarn" }) do
    T.ok(not string.find(de, weg, 1, true), "de ohne: " .. weg)
end
for _, weg in ipairs({ "starter package", "first wool of the year", "fairground" }) do
    T.ok(not string.find(en, weg, 1, true), "en ohne: " .. weg)
end

-- ------------------------------------------------------------------ Brett laeuft aus
setup()
Stub.stall(1, { tiere = 10, ware = "WOOL" })
st().zettel, st().gehaengt, st().anwesend = {}, nil, HW.month()
z = neu({ { art = "ballen", ziel = 1 } }, { kid = "F19" })
nimm(z)
T.ok(HW.settings.bausteine.Z2 == "brett", "eigener Schalter")
HW.settings.on.Z2 = false
st().gehaengt = nil
local n = #st().zettel
T.ok(not BR.haengen(1), "keine neuen Zettel")
T.eq(#st().zettel, n, "es kommt nichts dazu")
local p = Stub.geraet(1, "processBalerArea", { spec = "spec_baler", pixel = 3000 })
takt(); p.fahr(1); g_farmManager:updateFarmStats(1, "baleCount", 1)
T.ok(z.fertig, "und laeuft zu Ende")
HW.settings.on.Z2 = nil
st().gehaengt = nil
T.ok(BR.haengen(1), "wieder an: es haengt wieder")

-- Server-Test 27.12.2026: der Maibaum gehoert auf den Dorfplatz, nicht zur Getreidemuehle
do
    local z11 = nil
    for _, k in ipairs(HW.brett.KATALOG) do if k.kid == "Z11" then z11 = k end end
    local hb = { felder = 1, staelle = {}, betriebe = {}, fahrzeuge = { {} }, bestand = {}, erzeugt = {}, gemacht = {}, baeume = 20, land = {},
        stationen = { { id = "a", name = "Muehle", x = 1, z = 1, preise = {} }, { id = "b", name = "Bauernmarkt", x = 2, z = 2, preise = {}, markt = true },
            { id = "c", name = "Hafen", x = 3, z = 3, preise = {} } } }
    for monat = 1, 6 do
        local t = z11.teile(hb, { farmId = 1, monat = monat, kal = 5, kid = "Z11", f = 1 })
        local ort = nil
        for _, x in ipairs(t or {}) do if x.art == "ort" then ort = x end end
        T.eq(ort ~= nil and ort.station, "b", "Dorfplatz ist der Bauernmarkt, Monat " .. monat)
    end
end
