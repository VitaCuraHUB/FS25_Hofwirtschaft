-- Modul 2 (pg): Rueckgabe nach Neustart, Praemien-Deckel, Kultur spaet gezogen, geloeschter Hof und ein Dauerlauf
-- ueber 36 Monate mit Invarianten
local LISTE = {
    { id = "S1", kategorie = "schlepper", datei = "vehicles/a/s.xml", mod = "FS25_testmod", marke = "FENDT", name = "Schlepper", preis = 60000 },
    { id = "D1", kategorie = "drescher", datei = "vehicles/a/dr.xml", mod = "FS25_testmod", marke = "CLAAS", name = "Trion", preis = 329000, selbstfahrer = true,
      partner = { { mod = "FS25_testmod", datei = "vehicles/a/cutter.xml", name = "Schneidwerk", preis = 61000, fuer = "getreide", fruechte = { WHEAT = true, BARLEY = true, OAT = true } } } },
}
local function neu()
    reloadMod{ pg = true, afterCore = Stub.pgAfterCore }
    Stub.pgListe(LISTE)
    Stub.pgShop({ "mods/FS25_testmod/vehicles/a/s.xml", "mods/FS25_testmod/vehicles/a/dr.xml", "mods/FS25_testmod/vehicles/a/cutter.xml" })
    Stub.pgFruechte({ "WHEAT", "BARLEY", "MAIZE", "SUGARBEET", "OAT" })
    Stub.start()
    PG.rnd = function(n) return 1 end
end
local function farm() return g_farmManager:getFarmById(1) end
local function fahrzeuge()
    local n = 0
    for _, v in ipairs(Stub.pg.vehicles) do if not v.deleted then n = n + 1 end end
    return n
end
local TEST, P4, P9, P11, P3, ENTE = HWIds.get("PG_P1_TEST_01"), HWIds.get("PG_P4_BLUEHSTREIFEN"), HWIds.get("PG_P9_TIERWOHL"),
    HWIds.get("PG_P11_AGRARDIESEL"), HWIds.get("PG_P3_KULTURPRAEMIE"), HWIds.get("PG_P2_AUFLAGE_02")

-- ------------------------------------------------------------------ Rueckgabe nach einem Neustart
neu()
local sch = Stub.pgAnnehmen(Stub.pgAngebot(TEST, 1), 1)
T.eq(fahrzeuge(), 1, "Leihschlepper steht da")
-- so laedt RedTape: die Fahrzeuge stehen nur als IDs im Programm
sch.pendingVehicleUniqueIds = { sch.vehicles[1].uniqueId }
sch.vehicles = {}
for i = 1, 4 do Stub.nextMonth(); Stub.pgFlush() end
T.eq(#Stub.pgAktive(1), 0, "Testzeit um: Programm beendet, nichts haengt")
T.eq(fahrzeuge(), 0, "die Maschine ist auch nach dem Neustart zurueckgegeben")

-- ------------------------------------------------------------------ Praemien-Deckel auf RedTapes Auszahlungen
neu()
HW.settings.set("core", "praemienJahrMax", 10000)
local ev = Stub.RT.RTSchemePayoutEvent
local vor = farm().money
ev.new(nil, 1, 8000):run()
ev.new(nil, 1, 8000):run()
ev.new(nil, 1, 8000):run()
T.eq(farm().money - vor, 10000, "RedTapes Praemien enden an der Jahresgrenze")
vor = farm().money
ev.new(nil, 1, -500):run()
T.eq(farm().money - vor, -500, "Abbuchungen bleiben unberuehrt")

-- ------------------------------------------------------------------ Kultur des Jahres wird nach einer Pause nachgeholt
neu()
local function bis(ziel) local n = 0 repeat Stub.nextMonth(); n = n + 1 until HW.monthOfYear() == ziel or n > 24 end
bis(2)
PG.s.p3.jahr = HW.yearOf() - 1          -- der Januar ist ausgefallen
Stub.nextMonth()
T.eq(PG.s.p3.jahr, HW.yearOf(), "im naechsten Monatswechsel nachgezogen")
T.ok(PG.s.p3.cur ~= nil and PG.s.p3.cur ~= "", "eine Frucht steht fest: " .. tostring(PG.s.p3.cur))

-- ------------------------------------------------------------------ geloeschter Hof
neu()
Stub.pgAnnehmen(Stub.pgAngebot(TEST, 1), 1)
Stub.pgAnnehmen(Stub.pgAngebot(P11, 1), 1)
PG.s.diesel[1] = { [HW.month()] = 500 }
HW.onFarmDeleted(1); Stub.pgFlush()
T.eq(#Stub.pgAktive(1), 0, "keine Programme mehr"); T.eq(fahrzeuge(), 0, "keine Leihmaschine mehr")
T.eq(PG.s.diesel[1], nil, "Dieselrechnungen weg")

-- ------------------------------------------------------------------ 36 Monate
neu()
local zapf = MoneyType.register("other", "finance_purchaseFuel")
local function daten()
    Stub.farmData[1] = Stub.farmData[1] or {}
    local d = Stub.farmData[1]
    d.monthlyAnimalHours, d.monthlyEmptyStrawCount, d.monthlyEmptyFoodCount = 24 * 12, 0, 0
    d.monthlyLowProductivityHusbandry, d.monthlyAnimalSpaceViolations = 0, 0
end
local fehler = {}
local function inv(ok, text) if not ok then fehler[#fehler + 1] = text .. " (Monat " .. HW.month() .. ")" end end
daten()
Stub.pgAnnehmen(Stub.pgAngebot(P9, 1), 1)
Stub.pgAnnehmen(Stub.pgAngebot(P11, 1), 1)
farm().money = 2000000
local praemien, angenommen, gekauft = 0, 0, 0
for i = 1, 36 do
    local mo = HW.month() + 1
    local mj = ((mo - 1) % 12) + 1
    local function hist(name) local h = {}; for m = mo - 12, mo do h[m] = { name = name } end; return h end
    Stub.pgFlaechen(1, { { ha = 12, history = hist("WHEAT") }, { ha = 4, history = hist("BARLEY") }, { ha = 2, history = hist("GRASS") } })
    daten()
    Stub.nextMonth()
    Stub.pgFlush()
    g_currentMission:addMoney(-1000, 1, zapf, true)
    local function nimm(index, tier)
        for _, s in ipairs(Stub.pgAktive(1)) do if s.schemeIndex == index then return nil end end
        angenommen = angenommen + 1
        return Stub.pgAnnehmen(Stub.pgAngebot(index, tier or 1), 1)
    end
    if mj == 3 then nimm(P4) end
    if mj == 2 and PG.s.p3.cur ~= nil and PG.s.p3.jahr == HW.yearOf() then
        HW.plan.set(1, "p3_maschine", "mit")
        nimm(P3)
    end
    if mj == 4 then nimm(TEST) end
    if mj == 6 then
        local s = nimm(ENTE)
        if s ~= nil then for _, v in ipairs(s.vehicles) do v.operatingTime = v.operatingTime + 100 * 3600000 end end
    end
    if i % 13 == 0 then
        for _, s in ipairs(Stub.pgAktive(1)) do
            if #s.vehicles > 0 then PG.kaufen(s); gekauft = gekauft + 1; break end
        end
    end
    Stub.pgFlush()
    -- Invarianten
    local je, stehen = {}, 0
    for _, s in ipairs(Stub.pgAktive(1)) do
        je[s.schemeIndex] = (je[s.schemeIndex] or 0) + 1
        stehen = stehen + #s.vehicles
        inv(je[s.schemeIndex] == 1, "Programm " .. s.schemeIndex .. " doppelt aktiv")
        inv(tonumber(s.props.endMonth) == nil or tonumber(s.props.endMonth) >= HW.month() - 1, "Programm " .. s.schemeIndex .. " haengt nach Ablauf")
    end
    inv(#Stub.pgAktive(1) <= 7, "zu viele laufende Programme: " .. #Stub.pgAktive(1))
    inv(farm().money == farm().money, "Kontostand ist keine Zahl")
    inv(HW.moduleStatus.pg == "an", "Modul pg ist nicht mehr an")
    local jahr = PG.hof(1).jahr[HW.yearOf()]
    inv(jahr == nil or (jahr.praemie or 0) <= (HW.settings.get("core", "praemienJahrMax") or 1e9), "Praemien ueber der Jahresgrenze")
    local freie = 0
    for _, v in ipairs(Stub.pg.vehicles) do if not v.deleted and v.propertyState == "MISSION" then freie = freie + 1 end end
    inv(freie == stehen, "Leihmaschinen ohne Programm: " .. freie .. " stehen, " .. stehen .. " gehoeren zu Programmen")
end
T.eq(#fehler, 0, "Dauerlauf 36 Monate ohne Verletzung: " .. table.concat(fehler, "; "))
T.ok(not T.logHas(" wirft"), "kein Modul-Fehler im Log")
T.ok(angenommen >= 12, "es wurde gearbeitet (" .. angenommen .. " Annahmen, " .. gekauft .. " Kaeufe)")
