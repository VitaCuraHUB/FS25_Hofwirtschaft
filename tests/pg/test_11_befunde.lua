-- Befunde 10, 11, 13: Zuschuss nach Ruecknahme durch die Bank, verschwundene Leihmaschine, doppelte Annahme
-- Diese Datei prueft die ALTEN Konditionen: sie gelten weiter fuer alle Zusagen ohne Regel-Marke.
local neuLaden = reloadMod
local function reloadMod(o) o.alteRegeln = true return neuLaden(o) end
local GRUND = { { id = "L1", kategorie = "schlepper", stufen = "DCBA", datei = "vehicles/a/a.xml", mod = "FS25_testmod", marke = "FENDT", name = "Kleiner", preis = 40000 } }
local notices, E, conn
local function neu()
    reloadMod{ pg = true, afterCore = Stub.pgAfterCore }
    Stub.pgListe(GRUND)
    Stub.pgShop({ "mods/FS25_testmod/vehicles/a/a.xml" })
    Stub.pgFruechte({ "WHEAT", "BARLEY" })
    Stub.start()
    PG.rnd = function() return 1 end
    PG.p8Zufall = function() return 0.5 end      -- auch wenn vorher Bank-Tests liefen
    conn = Stub.newConnection(1, false)
    notices = {}
    local orig = HW.notify
    HW.notify = function(farmId, stufe, key, ...) notices[#notices + 1] = stufe .. ":" .. key; return orig(farmId, stufe, key, ...) end
    E = FS25_RedTape
    local offen = g_currentMission.RedTape.SchemeSystem.availableSchemes
    for t = 1, 4 do offen[t] = offen[t] or {} end
end
local function farm1() return g_farmManager:getFarmById(1) end
local function hat(key) return string.find(table.concat(notices, ",") .. ",", ":" .. key .. ",", 1, true) ~= nil end

-- ------------------------------------------------------------------ 10: Zuschuss und Ruecknahme durch die Bank
local function auto(uid)
    local v = { uniqueId = uid, ownerFarmId = 1, getFullName = function() return uid end, delete = function(self)
        local liste = g_currentMission.vehicleSystem.vehicles
        for i = #liste, 1, -1 do if liste[i] == self then table.remove(liste, i) end end
    end }
    table.insert(g_currentMission.vehicleSystem.vehicles, v)
    return v
end
local function kauf()
    neu()
    g_currentMission.vehicleSystem.vehicles = {}
    auto("bleibt")
    local v = auto("vx")
    HW.vehicles.fireBought(1, v, 100000)
    return v
end
local function antrag() return HW.modules.pg.onAction(1, "p8_beantragen", { uid = "vx" }, false) end

local v = kauf()
T.ok(HW.vehicles.remove(v), "Bank nimmt das Fahrzeug")
T.eq(#PG.hof(1).p8.kaeufe, 0, "Vormerkung gestrichen")
T.ok(not antrag(), "kein Zuschuss mehr"); T.eq(farm1().money, 100000, "nichts gezahlt")

v = kauf()
T.ok(antrag(), "Zuschuss bewilligt")
local nachZuschuss = farm1().money
T.eq(nachZuschuss, 118000, "18 Prozent (15 + 3, Geraet passt nicht)")
HW.vehicles.remove(v)
T.eq(farm1().money, 100000, "sofort an die Bank: Zuschuss zurueck wie beim Verkauf")
T.eq(#PG.hof(1).p8.halt, 0, "Haltefrist weg"); T.ok(hat("hw_pg_msg_p8_rueckzahlung_bank"), "Meldung nennt die Bank")

-- Fahrzeug ohne Meldung verschwunden (Altstand): kein Antrag, kein Menue-Knopf
v = kauf()
v:delete()
local knopf = false
for _, r in ipairs(PG.menueZuschuss(1)) do if r.aktion == "p8_beantragen" then knopf = true end end
T.ok(not knopf, "kein Knopf fuer ein Fahrzeug, das weg ist")
T.ok(not antrag(), "Antrag abgelehnt"); T.eq(farm1().money, 100000, "nichts gezahlt"); T.ok(hat("hw_pg_msg_p8_weg"), "mit Grund")

-- ------------------------------------------------------------------ 11: Leihmaschine nach dem Laden verschwunden
local function p2()
    neu()
    HW.settings.introStart = { P2 = -100 }
    local s = Stub.pgAnnehmen(Stub.pgAngebot(1140, 3), 1)
    HW.modules.pg.onHour({})
    return s
end
for _, fall in ipairs({ "kennung", "ganz weg" }) do
    local s = p2()
    s.vehicles[1].deleted = true
    s.pendingVehicleUniqueIds = fall == "kennung" and { s.vehicles[1].uniqueId } or nil
    s.vehicles = {}
    for _ = 1, tonumber(s.props.monate) do Stub.nextMonth() end
    T.eq(#Stub.pgAktive(1), 0, fall .. ": beendet")
    T.eq(farm1().money, 100000, fall .. ": keine Gebuehr")
    T.ok(hat("hw_pg_msg_leihe_weg"), fall .. ": Meldung"); T.ok(not hat("hw_pg_msg_abgeholt"), fall .. ": nichts abgeholt")
end
local s = p2()
s.vehicles[1].operatingTime = s.vehicles[1].operatingTime + 0.5 * 3600000
HW.modules.pg.onHour({})
s.pendingVehicleUniqueIds, s.vehicles = { "fort" }, {}
E.RTSchemeEndedEvent.run({ id = s.id, farmId = 1 }, conn)
T.eq(farm1().money, 100000, "vorzeitig beendet ohne Maschine: keine Gebuehr")

-- ------------------------------------------------------------------ 13: zweiter Klick auf dasselbe Angebot
for _, index in ipairs({ 1172, 1161 }) do
    neu()
    local offer = Stub.pgAngebot(index, 3)
    local c2 = Stub.newConnection(1, false)
    for _, c in ipairs({ conn, c2 }) do
        local wunsch = offer:createFarmScheme(1); wunsch.id = offer.id
        E.RTSchemeSelectedEvent.run({ scheme = wunsch, farmId = 1 }, c)
        Stub.pgFlush()
    end
    T.eq(#Stub.pgAktive(1), 1, index .. ": nur einmal angenommen")
end
