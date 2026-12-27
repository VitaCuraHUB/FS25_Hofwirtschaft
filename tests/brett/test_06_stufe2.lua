-- Dorfbrett Stufe 2: Flaeche, Ballen, Baeume, Orte, Zaun, Vorrat
local BR
local function setup(o)
    o = o or {}
    local m = g_currentMission
    if m ~= nil then m.hofMenu, m.hofPost, m.hofBuchLiefert, m.hofZettelGeschafft, m.hofNachbarn = nil, nil, nil, nil, nil end
    reloadMod{ dedicated = o.dedicated ~= false }
    BR = HW.brett
    BR.WERTE.besonders = false
    BR.WERTE.kleinUmsatz = 0
    Stub.feld(1, "WHEAT", "Katie", { ha = 2 })          -- Land 1: eigenes Feld
    Stub.feld(0, "WHEAT", "Ben", { ha = 2 })            -- Land 2: Feld eines Nachbarn (Lohnauftrag)
    Stub.station("Markt A", { WHEAT = 0.5, BOARDS = 1, WOOL = 1 })
    Stub.start()
    Stub.newConnection(1)
    Stub.update(10000)
end
local function st() return BR.hof(1) end
local function takt() Stub.update(10000) end
local function farm() return g_farmManager:getFarmById(1) end
local function neu(teile, o)
    o = o or {}
    local z = { id = o.id or "A", kid = o.kid or "F11", revier = "feld", wer = "amt", monat = HW.month(), wert = 2000, teile = teile }
    for _, t in ipairs(teile) do t.stand = 0 end
    st().zettel = { z }
    return z
end
local function nimm(z) T.ok(BR.annehmen(1, z.id), "angenommen " .. z.kid) takt() end
local function monat() Stub.nextMonth(); takt() end

-- ------------------------------------------------------------------ Flaeche
setup()
local walze = Stub.geraet(1, "processRollerArea", { spec = "spec_roller", pixel = 5000 })    -- 0,5 ha je Aufruf
local z = neu({ { art = "flaeche", arbeit = "walze", ziel = 3 } })
takt()
walze.fahr(1)
T.eq(z.teile[1].stand, 0, "ohne Mach ich zaehlt nichts")
T.ok(not walze.wa.hwMess, "ohne laufenden Zettel wird nichts umhuellt")
nimm(z)
T.ok(walze.wa.hwMess, "mit Zettel umhuellt")
local a, b = walze.fahr(1)
T.ok(a == 5000 and b == 5000, "das Spiel bekommt seine Werte unveraendert")
T.eq(z.teile[1].stand, 0.5, "eigenes Feld zaehlt, auch ohne Fahrer (Helfer)")
walze.fahr(2)
T.eq(z.teile[1].stand, 0.5, "Lohnauftrag auf fremdem Feld zaehlt nicht")
walze.fahr(7)
T.eq(z.teile[1].stand, 0.5, "Land ohne Besitzer zaehlt nicht")
for _ = 1, 10 do walze.fahr(1) end
T.eq(z.teile[1].stand, 2, "je Feld hoechstens einmal die Feldgroesse")
T.ok(not z.fertig, "Ziel 3 ha nicht erreicht")
local mul = Stub.geraet(1, "processMulcherArea", { spec = "spec_mulcher", pixel = 10000 })
takt(); mul.fahr(1)
T.eq(z.teile[1].stand, 2, "andere Arbeit zaehlt nicht")

-- angehaengtes Geraet: auch ein spaeter angehaengtes wird erfasst
setup()
z = neu({ { art = "flaeche", arbeit = "grubber", ziel = 1 } })
nimm(z)
local grub = Stub.geraet(1, "processCultivatorArea", { spec = "spec_cultivator", pixel = 10000 })
takt(); grub.fahr(1)
T.ok(z.fertig, "neues Geraet nach einem Takt dabei")

-- Kalk und Duenger nach Fuellung, Pflanzenschutz nie
setup()
local sp = Stub.geraet(1, "processSprayerArea", { spec = "spec_sprayer", pixel = 2000 })
sp.spec_sprayer.workAreaParameters = { sprayFillType = Stub.idx("HERBICIDE") }
z = neu({ { art = "flaeche", arbeit = "kalk", ziel = 1, land = 1 }, { art = "flaeche", arbeit = "duengen", ziel = 1 } })
nimm(z)
sp.fahr(1)
T.ok(z.teile[1].stand == 0 and z.teile[2].stand == 0, "Spritzen zaehlt nirgends")
sp.spec_sprayer.workAreaParameters.sprayFillType = Stub.idx("LIME")
sp.fahr(1)
T.ok(z.teile[1].stand == 0.2 and z.teile[2].stand == 0, "Kalk")
sp.spec_sprayer.workAreaParameters.sprayFillType = Stub.idx("FERTILIZER")
sp.fahr(1)
T.ok(z.teile[1].stand == 0.2 and z.teile[2].stand == 0.2, "Duenger")

-- Zettel fuer ein bestimmtes Feld: ein anderes eigenes zaehlt nicht
setup()
Stub.feld(1, nil, nil, { ha = 1 })                      -- Land 3
walze = Stub.geraet(1, "processRollerArea", { spec = "spec_roller", pixel = 5000 })
z = neu({ { art = "flaeche", arbeit = "walze", ziel = 1, land = 3 } })
nimm(z)
walze.fahr(1)
T.eq(z.teile[1].stand, 0, "falsches Feld")
walze.fahr(3)
T.eq(z.teile[1].stand, 0.5, "richtiges Feld")

-- Zwischenfrucht: nur ihre Aussaat, und sie muss am Monatswechsel noch stehen
local function zwischen(stehtNoch)
    setup()
    local saat = Stub.geraet(1, "processSowingMachineArea", { spec = "spec_sowingMachine", pixel = 10000 })
    saat.spec_sowingMachine.workAreaParameters = { seedsFruitType = Stub.idx("WHEAT") }
    local x = neu({ { art = "flaeche", arbeit = "saat", ziel = 1, zwischen = true, steht = true } }, { kid = "F18" })
    nimm(x)
    saat.fahr(1)
    T.eq(x.teile[1].stand, 0, "Weizen ist keine Zwischenfrucht")
    saat.spec_sowingMachine.workAreaParameters.seedsFruitType = Stub.idx("OILSEEDRADISH")
    saat.fahr(1)
    T.ok(x.teile[1].stand == 1 and not x.fertig, "erst am Monatswechsel fertig")
    if stehtNoch then Stub.welt.felder[1].fieldState.fruitTypeIndex = Stub.idx("OILSEEDRADISH") end
    local geld = farm().money
    monat()
    return farm().money - geld
end
T.eq(zwischen(true), 2000, "steht: bezahlt")
T.eq(zwischen(false), 0, "wieder weg: kein Geld")

-- Speichern haelt die gezaehlte Flaeche je Feld
setup()
walze = Stub.geraet(1, "processRollerArea", { spec = "spec_roller", pixel = 5000 })
z = neu({ { art = "flaeche", arbeit = "walze", ziel = 3 } })
nimm(z)
walze.fahr(1)
local kopie = HW.codec.decode(HW.codec.encode(BR.s))
T.near(kopie.farms[1].zettel[1].teile[1].je["1"], 0.5, 0.001, "je Feld gespeichert")
walze.fahr(1)
T.near(BR.flaecheStand(HW.codec.decode(HW.codec.encode(BR.s)).farms[1].zettel[1].teile[1]), 1, 0.001, "laeuft nach dem Laden weiter")

-- ------------------------------------------------------------------ Ballen
setup()
local presse = Stub.geraet(1, "processBalerArea", { spec = "spec_baler", pixel = 3000 })
z = neu({ { art = "ballen", ziel = 8 } }, { kid = "F19" })
nimm(z)
g_farmManager:updateFarmStats(1, "baleCount", 1)
T.eq(z.teile[1].stand, 0, "ohne Pressarbeit auf eigenem Land")
presse.fahr(2); g_farmManager:updateFarmStats(1, "baleCount", 1)
T.eq(z.teile[1].stand, 0, "Pressen auf fremdem Land zaehlt nicht")
presse.fahr(1); g_farmManager:updateFarmStats(1, "baleCount", 1)
T.eq(z.teile[1].stand, 1, "eigenes Land")
g_farmManager:updateFarmStats(1, "wrappedBales", 3)
T.eq(z.teile[1].stand, 1, "Wickeln ist kein Pressen")
z = neu({ { art = "wickel", ziel = 6 } }, { kid = "F20" })
nimm(z)
g_farmManager:updateFarmStats(1, "wrappedBales", 6)
T.ok(z.fertig, "gewickelt")

-- ------------------------------------------------------------------ Baeume
local function pflanze(x, stufe, zielStunde, datei)
    return g_treePlantManager:plantTree(1, x, 0, 500, 0, 0, 0, stufe or 1, 1, true, zielStunde, datei)
end
setup()
z = neu({ { art = "pflanz", ziel = 3 } }, { kid = "F21" })
nimm(z)
T.ok(pflanze(1500) ~= nil, "das Spiel pflanzt")
T.eq(z.teile[1].stand, 1, "Setzling auf eigenem Land")
pflanze(1500)
T.eq(z.teile[1].stand, 1, "je Stelle einmal")
pflanze(2500); pflanze(1510, 4); pflanze(1520, 1, 99); pflanze(1530, 1, nil, 7)
T.eq(z.teile[1].stand, 1, "fremdes Land, grosser Baum, geladener Baum zaehlen nicht")
pflanze(1540); pflanze(1550)
T.ok(z.fertig, "drei gepflanzt")
T.eq(#st().patenwald, 3, "Patenwald gemerkt")
T.ok(BR.baumSteht(1540, 500) and not BR.baumSteht(1600, 500), "steht der Baum noch")
-- "stehen noch alle": am Monatswechsel
local function paten(faellen)
    setup()
    pflanze(1500)
    st().patenwald = { { 1500, 500 } }
    local x = neu({ { art = "stehen", ziel = 1 } }, { kid = "F21" })
    x.satz = "F21b"
    nimm(x)
    if faellen then g_treePlantManager.treesData.growingTrees = {} end
    local geld = farm().money
    monat()
    g_treePlantManager.treesData.growingTrees = {}
    return farm().money - geld
end
T.eq(paten(false), 2000, "alle stehen")
T.eq(paten(true), 0, "einer fehlt")

-- faellen: je stehendem Baum einmal, nur eigenes Land
setup()
local b1, b2, b3 = Stub.baum(1500, 500), Stub.baum(1520, 500), Stub.baum(2500, 500)
local stumpf = Stub.baum(1530, 500, false)
z = neu({ { art = "faellen", ziel = 2 } }, { kid = "F22" })
g_currentMission.removeKnownSplitShape = function(self, s) FSBaseMission.removeKnownSplitShape(self, s) end
g_currentMission:removeKnownSplitShape(b1)
T.eq(z.teile[1].stand, 0, "ohne Mach ich nichts")
nimm(z)
Stub.entfernt = 0
g_currentMission:removeKnownSplitShape(b1)
g_currentMission:removeKnownSplitShape(b1)
T.eq(z.teile[1].stand, 1, "je Baum einmal")
T.eq(Stub.entfernt, 2, "das Original laeuft immer")
g_currentMission:removeKnownSplitShape(b3); g_currentMission:removeKnownSplitShape(stumpf)
T.eq(z.teile[1].stand, 1, "fremdes Land und Stuempfe zaehlen nicht")
ChainsawUtil.cutSplitShape(b2)
T.ok(z.fertig, "Motorsaege zaehlt")

-- Baeume auf eigenem Land finden
setup()
Stub.baeume = {}
Stub.baum(1500, 500); Stub.baum(1510, 500); Stub.baum(2500, 500)
T.eq(BR.baeume(1), 2, "nur eigene stehende")
Stub.baeume = {}

-- ------------------------------------------------------------------ Orte
local function anhaenger(x, liter)
    local v = Stub.vehicle(1, "h.xml", 500)
    v.rootNode = { x = x, z = 500 }
    v.spec_fillUnit = { fillUnits = { { fillType = Stub.idx("BOARDS"), fillLevel = liter } } }
    function v:addFillUnitFillLevel(farmId, i, delta) self.spec_fillUnit.fillUnits[i].fillLevel = self.spec_fillUnit.fillUnits[i].fillLevel + delta end
    v.sitzt = false
    function v:getIsControlled() return self.sitzt end
    return v
end
setup()
local h = anhaenger(3000, 4000)
z = neu({ { art = "ort", was = "ladung", waren = { "BOARDS" }, ziel = 3000, x = 5000, z = 500, sname = "Markt A" } }, { kid = "Z12" })
nimm(z)
h.sitzt = true; takt()
T.eq(z.teile[1].stand, 0, "zu weit weg")
h.rootNode.x, h.sitzt = 5010, false
takt()
T.eq(z.teile[1].stand, 0, "niemand sitzt drin (AutoDrive allein zaehlt nicht)")
h.sitzt = true
takt()
T.ok(z.fertig, "abgegeben")
T.eq(h.spec_fillUnit.fillUnits[1].fillLevel, 1000, "genau die Fuhre ist weg")

-- selbst zugekaufte Ware zaehlt nicht
setup()
h = anhaenger(5000, 4000)
z = neu({ { art = "ort", was = "ladung", waren = { "BOARDS" }, ziel = 3000, x = 5000, z = 500, sname = "Markt A" } }, { kid = "Z12" })
nimm(z)
BR.zugekauft(1, "BOARDS", 2500)
h.sitzt = true
takt()
T.eq(z.teile[1].stand, 1500, "nur die eigene Menge")
T.eq(h.spec_fillUnit.fillUnits[1].fillLevel, 2500, "Zugekauftes bleibt auf dem Anhaenger")

setup()
Stub.baeume = {}
h = anhaenger(5005, 0)
h.sitzt = true
z = neu({ { art = "faellen", ziel = 1 }, { art = "ort", was = "stamm", ziel = 1, x = 5000, z = 500, sname = "Markt A" } }, { kid = "Z11" })
nimm(z)
local log = Stub.baum(5000, 500, false)
takt()
T.ok(z.teile[2].stand == 0 and not log.weg, "erst faellen")
local mein = Stub.baum(1500, 500)
g_currentMission.removeKnownSplitShape = function(self, s) FSBaseMission.removeKnownSplitShape(self, s) end
g_currentMission:removeKnownSplitShape(mein)
takt()
T.ok(z.fertig and log.weg, "Stamm angenommen und weg")
Stub.baeume = {}

-- ------------------------------------------------------------------ Zaun
local function zaun(p, meter)
    p.spec_husbandryFence = { fence = { getSegments = function() return { {
        getStartPos = function() return 0, 0, 0 end, getEndPos = function() return meter, 0, 0 end } } end } }
end
local function weide(nachher)
    setup()
    local s = Stub.stall(1, { tiere = 10, ware = "WOOL" })
    zaun(s, 100)
    local x = neu({ { art = "zaun", ziel = 40 } }, { kid = "T12" })
    nimm(x)
    zaun(s, 145); takt()
    T.ok(x.teile[1].stand == 40 and not x.fertig, "erst am Monatswechsel")
    zaun(s, nachher)
    local geld = farm().money
    monat()
    return farm().money - geld
end
T.eq(weide(145), 2000, "steht noch")
T.eq(weide(100), 0, "wieder abgebaut")

-- ------------------------------------------------------------------ Vorrat
setup()
local silo = Stub.silo(1, { DRYGRASS_WINDROW = 1000 })
z = neu({ { art = "bestand", waren = { "DRYGRASS_WINDROW", "SILAGE" }, ziel = 4000 } }, { kid = "T13" })
local maeher = Stub.geraet(1, "processMowerArea", { spec = "spec_mower", pixel = 500 })
nimm(z)
local lager = silo.spec_silo.storages[1]
lager.levels[Stub.idx("DRYGRASS_WINDROW")] = 9000; takt()
T.eq(z.teile[1].stand, 0, "ohne eigene Mahd zaehlt Zugekauftes nicht")
maeher.fahr(1); takt()
T.eq(z.teile[1].stand, 2000, "hoechstens was die Mahd hergibt")
maeher.fahr(1); takt()
T.ok(z.fertig, "Vorrat gewachsen")
-- Ballen zaehlen zum Vorrat
g_currentMission.itemSystem = { itemsToSave = { a = { item = { fillType = Stub.idx("SILAGE"), fillLevel = 700, ownerFarmId = 1 } },
    b = { item = { fillType = Stub.idx("SILAGE"), fillLevel = 900, ownerFarmId = 2 } } } }
T.eq(BR.vorrat(1, { "SILAGE" }), 700, "nur eigene Ballen")
g_currentMission.itemSystem = nil

-- ------------------------------------------------------------------ Texte am Spieler-PC
setup{ dedicated = false }
z = neu({ { art = "flaeche", arbeit = "walze", ziel = 0.8, land = 1 } })
local r = BR.zeilen(1)[1]
local alles = {}
for _, p in ipairs(r.blatt) do alles[#alles + 1] = p[2] end
alles = table.concat(alles, " | ")
T.ok(string.find(alles, "0 von 0,80 ha gewalzt (Feld 1)", 1, true), "Stand: " .. alles)
T.ok(string.find(alles, "eigenen Land", 1, true), "nur eigenes Land")
T.ok(not string.find(alles, "hw_brett", 1, true), "alles uebersetzt")
for _, art in ipairs({ { art = "ballen", ziel = 8 }, { art = "wickel", ziel = 6 }, { art = "pflanz", ziel = 10 },
    { art = "faellen", ziel = 5 }, { art = "stehen", ziel = 10 }, { art = "zaun", ziel = 40 }, { art = "bestand", ziel = 4000 },
    { art = "ort", was = "ladung", ziel = 3000, sname = "Markt A" }, { art = "ort", was = "stamm", ziel = 1, sname = "Markt A" } }) do
    local t = BR.standText({ teile = { art } })
    T.ok(t ~= "" and not string.find(t, "hw_", 1, true) and not string.find(t, "%%", 1, true), "Stand " .. art.art .. ": " .. t)
end
