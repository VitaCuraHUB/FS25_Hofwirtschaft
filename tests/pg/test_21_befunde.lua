reloadMod{ pg = true }
-- Befunde der Durchsicht: Kultur-Maschine kaufen/zurueckgeben, Angebot je Hof, Grenze der Leihgeraete, Sperre auf dem
-- Spieler-PC, Pickup-Vorsatz, Verwertung durch die Bank
local FRUECHTE = { "WHEAT", "BARLEY", "MAIZE", "SUGARBEET", "GRASS", "OILSEEDRADISH" }
local P1, P3 = 1101, 1160
local LISTE = { { id = "D1", kategorie = "drescher", stufen = "DCBA", datei = "vehicles/a/dr.xml", mod = "FS25_testmod", marke = "CLAAS", name = "Trion",
    preis = 329000, selbstfahrer = true, partner = { { mod = "FS25_testmod", datei = "vehicles/a/cutter.xml", name = "Schneidwerk", preis = 61000, fuer = "getreide" } } } }
local SHOP = { "mods/FS25_testmod/vehicles/a/dr.xml", "mods/FS25_testmod/vehicles/a/cutter.xml" }
for i, k in ipairs({ "schlepper", "boden", "saat", "gruenland" }) do
    LISTE[#LISTE + 1] = { id = "L" .. i, kategorie = k, stufen = "DCBA", datei = "g/" .. k .. ".xml", mod = "FS25_testmod", marke = "M", name = k, preis = 40000 }
    SHOP[#SHOP + 1] = "mods/FS25_testmod/g/" .. k .. ".xml"
end
local notices = {}
local function farm1() return g_farmManager:getFarmById(1) end
local function neu()
    Stub.pg.spawnScheitert, Stub.pg.keinPlatz = nil, nil
    reloadMod{ pg = true, afterCore = Stub.pgAfterCore }
    Stub.pgListe(LISTE); Stub.pgShop(SHOP); Stub.pgFruechte(FRUECHTE)
    g_missionManager = { missions = {} }
    Stub.pgFlaechen(1, { { ha = 20 } })
    Stub.start()
    PG.rnd = function() return 1 end
    notices = {}
    local orig = HW.notify
    HW.notify = function(f, s, key, ...) notices[#notices + 1] = key; return orig(f, s, key, ...) end
    PG.s.p3.jahr, PG.s.p3.cur, PG.s.p3.gemeldet = HW.yearOf(), "WHEAT", HW.yearOf()
    PG.kulturFlaeche = function() return 10 end
    PGR.flaecheMitFrucht = function() return 10 end
end
local function gemeldet(key) local n = 0; for _, m in ipairs(notices) do if m == key then n = n + 1 end end return n end
local function monat() Stub.nextMonth(1); Stub.pgFlush() end
local function kultur(wahl)
    HW.plan.get = function() return wahl end
    local offer = Stub.pgAngebot(P3, 3)
    offer.props.mit = "1"
    return offer
end
local function zustand(farmId)
    local ok, text = HW.call("pg", "encodeState", farmId)
    assert(ok, text)
    return HW.codec.decode(text), text
end
local function alsSpielerPc(fn)
    local echt = HW.isServer
    HW.isServer = function() return false end
    local ok, err = pcall(fn)
    HW.isServer = echt
    assert(ok, err)
end
-- Praemie vom naechsten Dezember: bis Januar weiterlaufen, Zuwachs auf dem Konto
local function bisJanuar()
    local geld = farm1().money
    while HW.monthOfYear() ~= 1 do monat() end
    return farm1().money - geld
end
local function praemie(kaufen)
    neu()
    while HW.monthOfYear() ~= 7 do monat() end
    PG.s.p3.jahr, PG.s.p3.cur, PG.s.p3.gemeldet = HW.yearOf(), "WHEAT", HW.yearOf()
    local sch = Stub.pgAnnehmen(kultur("mit"), 1)
    PG.kulturMaschinenStellen("hinweis")
    T.eq(#sch.vehicles, 2, "Drescher steht da")
    farm1().money = 1000000
    if kaufen then kaufen(sch) end
    notices = {}
    return bisJanuar(), sch
end

-- ------------------------------------------------------------------ 1: Kauf der Kultur-Maschine
local ohneKauf = praemie()
T.ok(ohneKauf > 0, "Praemie mit Maschine: " .. ohneKauf)
local mitKauf = praemie(function(sch)
    T.ok(string.find(PG.kaufText(PG.byProg.p3_kultur, sch), "bleibt davon unber", 1, true) ~= nil, "Rueckfrage nennt die Praemie")
    local v = sch.vehicles[1]
    T.ok(PG.kaufen(sch, "hinweis"), "Kauf"); Stub.pgFlush()
    T.eq(#Stub.pgAktive(1), 1, "Programm laeuft weiter"); T.eq(sch.props.mit, "0", "ohne Maschine")
    T.ok(not v.deleted and v.propertyState == "OWNED", "Maschine gehoert dem Hof")
    T.eq(#PG.leihen(1), 0, "keine Leihe mehr")
    local z = zustand(1)
    T.eq(z.ohneMaschine and z.ohneMaschine[sch.id], true, "Spieler-PC erfaehrt es")
    sch.props.mit = "1"
    alsSpielerPc(function() PG.zustandLesen(z, 1) end)
    T.eq(sch.props.mit, "0", "Spieler-PC: kein Kaufknopf mehr")
end)
T.eq(mitKauf, ohneKauf, "Praemie kommt genau einmal, gleich hoch"); T.eq(#Stub.pgAktive(1), 0, "danach Ende")
T.eq(gemeldet("hw_pg_msg_abgeholt"), 0, "nichts abgeholt")

-- ------------------------------------------------------------------ 3: Zurueckgeben bei der Kultur
local mitRueckgabe = praemie(function(sch)
    local v, w = sch.vehicles[1], sch.vehicles[2]
    local inUse = HW.vehicles.inUse
    HW.vehicles.inUse = function() return true end
    local ok, grund = PG.zurueckgeben(1, sch.id)
    T.ok(not ok and grund == "hw_pgl_msg_besetzt" and #sch.vehicles == 2, "besetzt: nichts passiert")
    HW.vehicles.inUse = inUse
    HW.vehicles.remove = function(x) x.deleted = true; return true end
    T.ok(PG.zurueckgeben(1, sch.id), "zurueckgeben"); Stub.pgFlush()
    T.ok(v.deleted and w.deleted, "beide Teile abgeholt")
    T.eq(#Stub.pgAktive(1), 1, "Programm laeuft weiter"); T.eq(sch.props.mit, "0", "ohne Maschine")
    PG.kulturMaschinenStellen("hinweis")
    T.eq(#sch.vehicles, 0, "keine zweite Lieferung")
end)
T.eq(mitRueckgabe, ohneKauf, "Praemie bleibt")
-- vor der Lieferung heisst der Knopf "Beenden" und beendet das Programm
neu()
local frueh = Stub.pgAnnehmen(kultur("mit"), 1)
T.eq(#frueh.vehicles, 0, "noch nicht geliefert")
T.ok(PG.beendenPerKnopf(1, frueh.id), "beenden"); Stub.pgFlush()
T.eq(#Stub.pgAktive(1), 0, "Programm beendet")

-- ------------------------------------------------------------------ 2: angenommen heisst nur fuer diesen Hof weg
neu()
HW.plan.get = function() return "ohne" end
local offer = Stub.pgAngebot(P3, 1)
local function sieht(farmId)
    for _, a in ipairs(PG.angebote(farmId)) do if a.scheme.id == offer.id then return true end end
    return false
end
local function imMenue(farmId)
    g_currentMission.getFarmId = function() return farmId end
    for _, s in ipairs(g_currentMission.RedTape.SchemeSystem:getAvailableSchemesForCurrentFarm()) do
        if s.id == offer.id then return true end
    end
    return false
end
T.ok(sieht(1) and sieht(2), "vorher beide")
Stub.pgAnnehmen(offer, 1)
T.ok(not sieht(1), "Hof 1 nicht mehr"); T.ok(sieht(2), "Hof 2 weiterhin")
T.ok(not imMenue(1), "auch nicht in RedTapes Liste"); T.ok(imMenue(2), "dort fuer Hof 2 da")
local z = zustand(1)
T.eq(z.genommen and z.genommen[offer.id], true, "geht an die Spieler-PCs")
alsSpielerPc(function()
    PG.zustandLesen(z, 1)
    T.ok(not imMenue(1) and imMenue(2), "Spieler-PC blendet je Hof aus")
end)
T.eq(HW.codec.decode(HW.codec.encode(PG.s)).genommen[1][offer.id], true, "wird gespeichert")
g_currentMission.RedTape.SchemeSystem.availableSchemes = { {} }
PG.genommenPflegen()
T.eq(next(PG.s.genommen[1]), nil, "abgelaufene vergessen")

-- ------------------------------------------------------------------ 4: hoechstens drei Leihgeraete, auch mit Kultur
neu()
for _, name in ipairs({ "p1_schlepper", "p1_boden", "p2_saat" }) do
    local index = PG.byProg[name].id
    if #Stub.pgAktive(1) < 3 then Stub.pgAnnehmen(Stub.pgAngebot(index, 3), 1) end
end
T.eq(#Stub.pgAktive(1), 3, "drei Tests")
local o = kultur("mit")
T.eq(PG.angebotGrund(1, PG.byProg.p3_kultur, o), "hw_pgl_msg_kultur_zahl", "mit Maschine: Grund auf der Karte")
T.ok(PG.anmeldeSperre(1, PG.byProg.p3_kultur, o) ~= nil, "und vor der Anmeldung")
Stub.pgAnnehmen(o, 1)
T.eq(#Stub.pgAktive(1), 3, "abgelehnt"); T.eq(gemeldet("hw_pgl_msg_kultur_zahl"), 1, "mit Grund")
HW.plan.get = function() return "ohne" end
Stub.pgFlaechen(1, { { ha = 3 } })
T.eq(PG.angebotGrund(1, PG.byProg.p3_kultur, o), nil, "ohne Maschine geht es")

-- ------------------------------------------------------------------ 5: Sperre auf dem Spieler-PC
neu()
local test = Stub.pgAnnehmen(Stub.pgAngebot(P1, 3), 1)
T.ok(PG.zurueckgeben(1, test.id), "zurueck"); Stub.pgFlush()
local bis = PG.gesperrtBis(1, PG.byProg.p1_schlepper)
T.ok(bis ~= nil, "Server: gesperrt")
local zz = zustand(1)
alsSpielerPc(function()
    local sperre = PG.s.sperre
    PG.s.sperre = {}          -- den gibt es nur auf dem Server
    T.eq(PG.gesperrtBis(1, PG.byProg.p1_schlepper), nil, "ohne Zustand nichts bekannt")
    PG.zustandLesen(zz, 1)
    T.eq(PG.gesperrtBis(1, PG.byProg.p1_schlepper), bis, "Spieler-PC kennt die Sperre")
    T.eq(PG.passtNicht(1, PG.byProg.p1_schlepper, Stub.pgAngebot(P1, 3)), "hw_pgl_passt_gesperrt", "Menue sagt es vor dem Klick")
    PG.s.sperre = sperre
end)

-- ------------------------------------------------------------------ 6: Aufnahme-Vorsatz (Pickup) zaehlt ueber Liter
neu()
MathUtil = { areaToHa = function(px, sqm) return px * sqm / 10000 end }
g_currentMission.getFruitPixelsToSqm = function() return 1 end
Stub.pgFlaechen(1, { { ha = 5 }, { ha = 5 } })
for _, l in ipairs(g_farmlandManager.farmlands) do l.field = { getAreaHa = function() return 5 end } end
local auf = Stub.pgAnnehmen(Stub.pgAngebot(1173, 3), 1)
PG.messScan()
g_fruitTypeManager.fruitTypes = { { windrowFillType = { index = 7 }, windrowLiterPerSqm = 4 } }
local v = auf.vehicles[1]
v.spec_cutter = { currentInputFillType = 7, workAreaParameters = { lastLiters = 4000 } }
PG.messBuchen(v, { functionName = "processPickupCutterArea" }, 1)
T.ok(math.abs(PG.aufgabeStand(auf) - 0.1) < 1e-6, "4000 l bei 4 l je qm = 0,1 ha: " .. PG.aufgabeStand(auf))

-- ------------------------------------------------------------------ 7: Verwertung durch die Bank
neu()
local function verwerten(wert)
    local fz = Stub.pg.neuesFahrzeug("g/x.xml", 1)
    fz.propertyState = "OWNED"
    fz.getSellPrice = function() return wert end
    PG.s.rueck[fz.uniqueId] = { hof = 1, nachlass = 30000, gezahlt = 70000, bis = HW.month() + 24, name = "x" }
    local geld = farm1().money
    T.ok(HW.vehicles.remove(fz), "entfernt")
    return geld - farm1().money
end
T.eq(verwerten(80000), 0, "gutgeschrieben 40.000 von 70.000 gezahlt: keine Rueckzahlung")
T.eq(verwerten(160000), 10000, "gutgeschrieben 80.000: nur der Gewinn")
