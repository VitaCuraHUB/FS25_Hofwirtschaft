-- RedTapes Knoepfe auf dem Server: Hof und Recht aus der Verbindung, Angebot vom Server, Gebuehr bei fruehem Ende
-- Diese Datei prueft die ALTEN Konditionen: sie gelten weiter fuer alle Zusagen ohne Regel-Marke.
local neuLaden = reloadMod
local function reloadMod(o) o.alteRegeln = true return neuLaden(o) end
local P1_SCHLEPPER, P2_SCHLEPPER = HWIds.get("PG_P1_TEST_01") or 1101, 1140
local GRUND = {
    { id = "L1", kategorie = "schlepper", stufen = "DCBA", datei = "vehicles/a/a.xml", mod = "FS25_testmod", marke = "FENDT", name = "Kleiner", preis = 40000 },
    { id = "L3", kategorie = "drescher", stufen = "DCBA", datei = "vehicles/a/dr.xml", mod = "FS25_testmod", marke = "CLAAS", name = "Trion", preis = 329000, selbstfahrer = true,
      partner = { { mod = "FS25_testmod", datei = "vehicles/a/cutter.xml", name = "Schneidwerk", preis = 61000, fuer = "getreide" } } },
    { id = "L5", kategorie = "schlepper", stufen = "BA", datei = "vehicles/a/gross.xml", mod = "FS25_testmod", marke = "BIGBUD", name = "Riese", preis = 400000 },
}
local SHOP = { "mods/FS25_testmod/vehicles/a/a.xml", "mods/FS25_testmod/vehicles/a/dr.xml", "mods/FS25_testmod/vehicles/a/cutter.xml",
    "mods/FS25_testmod/vehicles/a/gross.xml" }

local conn
local notices = {}
local function neu(opts)
    opts = opts or {}
    opts.afterCore = Stub.pgAfterCore
    opts.pg = true
    reloadMod(opts)
    Stub.pgListe(GRUND)
    Stub.pgShop(SHOP)
    Stub.start()
    PG.rnd = function(n) return 1 end
    conn = Stub.newConnection(1, false)
    notices = {}
    local orig = HW.notify
    HW.notify = function(farmId, stufe, key, ...)       -- alle Meldungen mitschreiben (auch die Sammelmeldungen)
        notices[#notices + 1] = stufe .. ":" .. key
        return orig(farmId, stufe, key, ...)
    end
end
local function meldungen() return table.concat(notices, ",") end
local function lebende()
    local n = 0
    for _, v in ipairs(Stub.pg.vehicles) do if not v.deleted then n = n + 1 end end
    return n
end
local function farm1() return g_farmManager:getFarmById(1) end

local E
local function neuK()
    neu(); E = FS25_RedTape
    local offen = g_currentMission.RedTape.SchemeSystem.availableSchemes
    for t = 1, 4 do offen[t] = offen[t] or {} end      -- wie RedTape: eine Liste je Stufe
end
local function klick(name, ev, c) E[name].run(ev, c or conn); Stub.pgFlush() end
local function ohneRecht() local c = Stub.newConnection(1, false); c.verboten = { buyVehicle = true }; return c end

-- Kauf ohne Hofrecht und von fremdem Hof: nichts gebucht, Meldung
neuK()
local sch = Stub.pgAnnehmen(Stub.pgAngebot(1101, 3), 1)
klick("RTSchemeBuyVehiclesEvent", { schemeId = sch.id, farmId = 1, price = 1 }, ohneRecht())
T.eq(farm1().money, 100000, "ohne Recht nichts gekauft"); T.eq(#Stub.pgAktive(1), 1, "Programm laeuft weiter")
klick("RTSchemeBuyVehiclesEvent", { schemeId = sch.id, farmId = 1, price = 1 }, Stub.newConnection(2, false))
T.eq(farm1().money, 100000, "fremder Hof kauft nichts")
klick("RTSchemeEndedEvent", { id = sch.id, farmId = 1 }, Stub.newConnection(2, false))
T.eq(#Stub.pgAktive(1), 1, "fremder Hof beendet nichts")
klick("RTSchemeBuyVehiclesEvent", { schemeId = sch.id, farmId = 1, price = 1 })
T.eq(farm1().money, 100000 - 32800, "mit Recht gekauft"); T.eq(#Stub.pgAktive(1), 0, "danach zu")

-- Annehmen: Recht noetig, Inhalt kommt vom offenen Angebot des Servers
neuK()
local offer = Stub.pgAngebot(1101, 3)
local falsch = offer:createFarmScheme(1); falsch.id = offer.id; falsch.props.leihId = "L5"
klick("RTSchemeSelectedEvent", { scheme = falsch, farmId = 1 }, ohneRecht())
T.eq(#Stub.pgAktive(1), 0, "ohne Recht nicht angenommen")
klick("RTSchemeSelectedEvent", { scheme = falsch, farmId = 1 })
T.eq(#Stub.pgAktive(1), 1, "angenommen"); T.eq(Stub.pgAktive(1)[1].props.leihId, "L1", "Maschine aus dem Angebot des Servers")
neuK()
offer = Stub.pgAngebot(1101, 3)
falsch = offer:createFarmScheme(1); falsch.id = "erfunden"
klick("RTSchemeSelectedEvent", { scheme = falsch, farmId = 1 })
T.eq(#Stub.pgAktive(1), 0, "ohne offenes Angebot nicht angenommen")

-- Dauertest vor Ablauf beenden
local function p2()
    neuK()
    HW.settings.introStart = { P2 = -100 }
    local s = Stub.pgAnnehmen(Stub.pgAngebot(1140, 3), 1)
    HW.modules.pg.onHour({})
    return s
end
local s2 = p2()
klick("RTSchemeEndedEvent", { id = s2.id, farmId = 1 })
T.eq(farm1().money, 100000, "ohne Betriebsstunde sofort zurueck: keine Gebuehr"); T.eq(#Stub.pgAktive(1), 0, "beendet")
s2 = p2()
s2.vehicles[1].operatingTime = s2.vehicles[1].operatingTime + 0.25 * 3600000
klick("RTSchemeEndedEvent", { id = s2.id, farmId = 1 }, ohneRecht())
T.eq(#Stub.pgAktive(1), 1, "ohne Recht nicht beendet")
klick("RTSchemeEndedEvent", { id = s2.id, farmId = 1 })
T.eq(farm1().money, 100000 - 400, "genutzt und abgebrochen: Gebuehr fuer einen Monat")
T.eq(#Stub.pgAktive(1), 0, "beendet")

-- Kauf beendet das Programm selbst: keine Gebuehr obendrauf
s2 = p2()
s2.vehicles[1].operatingTime = s2.vehicles[1].operatingTime + 0.25 * 3600000
klick("RTSchemeBuyVehiclesEvent", { schemeId = s2.id, farmId = 1, price = 1 })
T.eq(farm1().money, 100000 - 32800, "nur der Kaufpreis")
klick("RTSchemeEndedEvent", { id = s2.id, farmId = 1 })
T.eq(farm1().money, 100000 - 32800, "das eigene Ende kostet nichts")
