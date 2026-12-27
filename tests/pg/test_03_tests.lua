-- Modul 2 (pg): P1 Maschinentest und P2 Test mit Auflage - Angebot, Annahme, Stunden, Kauf, Rueckgabe, Fehlerfaelle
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

-- ------------------------------------------------------------------ P1: Angebot, Annahme, Stunden, Rueckgabe
neu()
local info = FS25_RedTape.RTSchemes[1101]
local offer = Stub.pgAngebot(1101, 3)                         -- Stufe C
T.eq(offer.props.leihId, "L1", "Angebot: Schlepper aus der Liste")
T.eq(offer.props.rabatt, "18", "Rabatt Stufe C 18 Prozent"); T.eq(offer.props.listenpreis, "40000", "Listenpreis aus der Liste")
T.eq(offer.props.titel, "FENDT Kleiner", "Titel")
T.ok(tonumber(offer.props.monate) >= 1 and tonumber(offer.props.monate) <= 2, "Dauer nach Stufe: " .. offer.props.monate)
local beschr = offer:getDescription()
T.ok(string.find(beschr, "Kleiner", 1, true) ~= nil and string.find(beschr, "Auflage: keine", 1, true) ~= nil, "Beschreibung nennt Maschine und Auflage")
T.ok(string.find(beschr, "Kaufst du nicht", 1, true) ~= nil, "Beschreibung nennt die Folge: " .. beschr)

local sch = Stub.pgAnnehmen(offer, 1)
T.eq(#Stub.pgAktive(1), 1, "Programm laeuft"); T.eq(#sch.vehicles, 1, "Leihmaschine steht auf dem Hof")
T.eq(sch.props.vehicleToSpawn1, "mods/FS25_testmod/vehicles/a/a.xml", "Fahrzeug-Pfad stammt vom Server")
local monate = tonumber(sch.props.monate)
T.eq(tonumber(sch.props.endMonth), HW.month() + monate, "Ende = Annahme + Dauer")
T.ok(string.find(meldungen(), "hinweis:hw_pg_msg_angenommen", 1, true) ~= nil, "Meldung angenommen: " .. meldungen())
T.eq(lebende(), 1, "ein Fahrzeug lebt")

-- Kaufoption: Text nennt den Preis, der Client-Preis wird nie benutzt
local text = info.action.description(info, sch)
T.ok(string.find(text, "32800", 1, true) ~= nil, "Kaufoption nennt 32.800 (18 Prozent Rabatt): " .. tostring(text))
T.eq(sch.props.buyPrice, "32800", "buyPrice fuer RedTapes Dialog")

-- Auf einem Client passiert beim Bestaetigen nichts
local alt = g_currentMission.getIsServer
g_currentMission.getIsServer = function() return false end
info.action.confirm(info, sch, 1)
g_currentMission.getIsServer = alt
T.eq(farm1().money, 100000, "Client-Aufruf bucht nichts"); T.eq(#sch.vehicles, 1, "Client-Aufruf aendert nichts")

-- Server: Kauf zum Server-Preis, obwohl der Client "1" schickt
info.action.confirm(info, sch, 1)
Stub.pgFlush()
T.eq(farm1().money, 100000 - 32800, "Kauf zum Server-Preis 32.800, nicht zum Client-Preis")
T.eq(#Stub.pgAktive(1), 0, "Programm beendet nach dem Kauf")
T.eq(lebende(), 1, "Fahrzeug bleibt (gehoert jetzt dem Hof)")
T.eq(Stub.pg.bought[1].propertyState, "OWNED", "Fahrzeug im Besitz des Hofs")
T.eq(#PG.hof(1).p8.kaeufe, 0, "P8: Programm-Kaeufe geben keinen Zuschuss")
T.ok(string.find(meldungen(), "hinweis:hw_pg_msg_gekauft", 1, true) ~= nil, "Meldung gekauft")

-- Rueckgabe ohne Kauf: nach der Testzeit wird die Maschine abgeholt, keine Kosten
neu()
offer = Stub.pgAngebot(1101, 3)
sch = Stub.pgAnnehmen(offer, 1)
monate = tonumber(sch.props.monate)
for i = 1, monate - 1 do Stub.nextMonth() end
T.eq(#Stub.pgAktive(1), 1, "vor dem Ende laeuft es noch")
if monate >= 2 or true then
    -- Vorwarnung genau einen Monat vorher
    local vorher = meldungen()
    T.ok(monate < 2 or string.find(vorher, "sammel:hw_pg_msg_abholung", 1, true) ~= nil, "Abhol-Vorwarnung einen Monat vorher: " .. vorher)
end
Stub.nextMonth()
T.eq(#Stub.pgAktive(1), 0, "nach der Testzeit ist das Programm zu"); T.eq(lebende(), 0, "Maschine wurde abgeholt")
T.eq(farm1().money, 100000, "Rueckgabe kostet nichts (P1)")
T.ok(string.find(meldungen(), "still:hw_pg_msg_abgeholt", 1, true) ~= nil, "Meldung abgeholt")

-- Faelligkeiten (B12): Abholung mit Kaufpreis
neu()
offer = Stub.pgAngebot(1101, 3); sch = Stub.pgAnnehmen(offer, 1)
local due = HW.due.collect(1)
T.eq(#due, 1, "eine Faelligkeit")
T.eq(due[1].text.key, "hw_pg_due_abholung", "Faelligkeit ist ein Textschluessel (Sprache des Clients)")
T.eq(due[1].text[2].geld, 32800, "Faelligkeit nennt den Kaufpreis")
T.eq(due[1].monat, tonumber(sch.props.endMonth), "Faelligkeit im Endmonat")
-- seit 1.6.0: die Leihmaschine ist eine Karte der Seite "Foerderung", "Mein Hof" verweist nur noch darauf
local gefunden = false
for _, k in ipairs(PG.karten(1)) do
    if k.reiter == "laeuft" then gefunden = k.titel == "FENDT Kleiner" and k.bis.key == "hw_pgs_bis_abholung" end
end
T.ok(gefunden, "Karte zeigt die Leihmaschine (Schluessel und Daten, keine fertigen Saetze)")
local verweis = nil
for _, sec in ipairs(HW.menu.collect(1)) do if sec.key == "pg:foerderung" then verweis = sec end end
T.ok(verweis ~= nil and verweis.rows[1][1] == "hw_pgs_verweis" and verweis.seite == "hwFoerderFrame", "Mein Hof: Verweis auf die neue Seite")
local menuText = HW.menu.rows(1, "hof", false)
T.ok(menuText ~= nil, "Menue-Zeilen werden gebaut")

-- ------------------------------------------------------------------ Grenzen
neu()
local a1 = Stub.pgAnnehmen(Stub.pgAngebot(1101, 3), 1)
local geld = farm1().money
local a2 = Stub.pgAnnehmen(Stub.pgAngebot(1104, 3), 1)       -- anderes Geraet dazu (Drescher)
T.eq(#Stub.pgAktive(1), 2, "zwei verschiedene Geraete gleichzeitig"); T.ok(lebende() >= 2, "beide Maschinen stehen da")
T.eq(farm1().money, geld, "nichts gebucht")
-- anderer Hof darf
local b1 = Stub.pgAnnehmen(Stub.pgAngebot(1101, 3), 2)
T.eq(#Stub.pgAktive(2), 1, "Hof 2 hat einen eigenen Test")

-- ------------------------------------------------------------------ Stufe D bekommt ein Drescher-Angebot, Dauer mindestens 2 Monate
neu()
offer = Stub.pgAngebot(1104, 4)
T.eq(offer.props.leihId, "L3", "Stufe D bekommt einen Drescher (gelockertes Band)")
T.eq(offer.props.listenpreis, "390000", "Drescher + Schneidwerk zusammen")
T.ok(tonumber(offer.props.monate) >= 2, "Erntetechnik mindestens 2 Monate")
sch = Stub.pgAnnehmen(offer, 1)
T.eq(#sch.vehicles, 2, "Drescher und Schneidwerk stehen da")
T.eq(sch.vehicles[1].xml, "mods/FS25_testmod/vehicles/a/dr.xml", "Hauptfahrzeug zuerst")

-- ------------------------------------------------------------------ zweites Fahrzeug fehlt absichtlich: nichts bleibt stehen
neu()
offer = Stub.pgAngebot(1104, 4)
g_storeManager.items["mods/FS25_testmod/vehicles/a/cutter.xml"] = nil          -- Partner fehlt im Shop
local vorher = lebende()
sch = Stub.pgAnnehmen(offer, 1)
T.eq(lebende(), vorher, "kein Fahrzeug bleibt stehen"); T.eq(#Stub.pgAktive(1), 0, "Programm endet sauber")
T.ok(string.find(meldungen(), "hinweis:hw_pg_msg_abbruch_fahrzeug", 1, true) ~= nil, "Meldung an den Hof: " .. meldungen())
T.eq(farm1().money, 100000, "nichts gebucht")

-- Fahrzeug laedt nicht (asynchroner Fehler): RedTape meldet failedToLoadVehicles, das Programm endet im naechsten Monat sauber
neu()
Stub.pg.spawnScheitert = true
offer = Stub.pgAngebot(1101, 3); sch = Stub.pgAnnehmen(offer, 1)
T.ok(sch.failedToLoadVehicles, "Spawn gescheitert")
Stub.nextMonth()
T.eq(#Stub.pgAktive(1), 0, "Programm beendet"); T.ok(string.find(meldungen(), "hw_pg_msg_abbruch_laden", 1, true) ~= nil, "Meldung: Maschine nicht angekommen")

-- Client schickt manipulierte Props: Maschine aus zu hoher Stufe, falscher Rabatt, falsche Dauer
neu()
offer = Stub.pgAngebot(1101, 4)                                 -- Stufe D: nur L1
local copy = offer:createFarmScheme(1)
offer.props.leihId = "L5"; offer.props.rabatt = "90"; offer.props.monate = "9"
sch = Stub.pgAnnehmen(offer, 1)
T.eq(#Stub.pgAktive(1), 0, "Maschine aus hoeherer Stufe wird abgelehnt"); T.eq(lebende(), 0, "nichts gestellt")
offer = Stub.pgAngebot(1101, 3)
offer.props.rabatt = "90"; offer.props.monate = "9"
sch = Stub.pgAnnehmen(offer, 1)
T.eq(sch.props.rabatt, "18", "Rabatt kommt vom Server"); T.ok(tonumber(sch.props.monate) <= 2, "Dauer wird auf das Erlaubte gesetzt: " .. sch.props.monate)
T.eq(sch.props.listenpreis, "40000", "Listenpreis kommt vom Server")

-- Baustein aus: Wahrscheinlichkeit 0, ID bleibt
neu()
HW.settings.setOn("P1", false)
T.eq(FS25_RedTape.RTSchemes[1101].selectionProbability, 0, "Baustein aus -> nie angeboten"); T.ok(FS25_RedTape.RTSchemes[1101] ~= nil, "ID bleibt")
HW.settings.setOn("P1", true)
T.eq(FS25_RedTape.RTSchemes[1101].selectionProbability, 1, "wieder an -> wieder angeboten")

-- ------------------------------------------------------------------ P2 Auflage
local function p2()
    neu()
    HW.settings.markIntro(1)                                -- Einfuehrungsphase vorbei
    g_currentMission.environment.currentPeriod = 6          -- Monat nach der Einfuehrungsphase (3 Monate ab Start)
    HW.settings.introStart = { P2 = -100 }
    local o = Stub.pgAngebot(1140, 3)
    return o, Stub.pgAnnehmen(o, 1)
end

-- Auflage verfehlt: Gebuehr 1 Prozent des Listenpreises je Monat
local o, s2 = p2()
T.eq(#s2.vehicles, 1, "P2: Schlepper steht da")
local mo = tonumber(s2.props.monate)
T.eq(tonumber(s2.props.stunden), mo * 0.5, "Pflichtstunden = 0,5 je Monat")
local info2 = FS25_RedTape.RTSchemes[1140]
local t2 = info2.action.description(info2, s2)
T.ok(string.find(t2, "26000", 1, true) ~= nil and string.find(t2, "32800", 1, true) ~= nil, "Kaufoption nennt beide Preise (35 Prozent: 26.000 / sonst 32.800): " .. tostring(t2))
for i = 1, mo do Stub.nextMonth() end
T.eq(#Stub.pgAktive(1), 0, "P2 zu")
local gebuehr = math.floor(40000 * 0.01 * mo + 0.5)
T.eq(farm1().money, 100000 - gebuehr, "Gebuehr " .. gebuehr .. " abgebucht (Auflage nicht erfuellt)")
T.ok(string.find(meldungen(), "sammel:hw_pg_msg_auflage_gebuehr", 1, true) ~= nil, "Meldung nennt Stunden, Gebuehr und Loesung")
T.eq(PG.hof(1).jahr[HW.yearOf()].gebuehr, -gebuehr, "Jahreszeile Gebuehr (negativ, S10)")
T.eq(lebende(), 0, "Maschine zurueck")

-- Auflage erfuellt: keine Gebuehr, Kauf zu 35 Prozent
o, s2 = p2()
mo = tonumber(s2.props.monate)
HW.modules.pg.onHour({})                                     -- Basis der Betriebsstunden setzen (erste Stunde nach dem Stellen)
s2.vehicles[1].operatingTime = s2.vehicles[1].operatingTime + (mo * 2 + 0.5) * 3600000    -- Helfer + Fahrer
HW.modules.pg.onHour({})                                     -- eine Stunde spaeter: gemessen
T.ok(PG.s.run[s2.id].stunden >= mo * 2, "Stunden gemessen: " .. tostring(PG.s.run[s2.id].stunden))
local info3 = FS25_RedTape.RTSchemes[1140]
info3.action.confirm(info3, s2, 5)
Stub.pgFlush()
T.eq(farm1().money, 100000 - 26000, "Kauf zum Auflagenpreis 35 Prozent = 26.000")
T.eq(#Stub.pgAktive(1), 0, "nach dem Kauf zu")

-- erfuellt bis zum Ende, nicht gekauft: keine Gebuehr
o, s2 = p2()
mo = tonumber(s2.props.monate)
HW.modules.pg.onHour({})                                     -- Basis setzen
s2.vehicles[1].operatingTime = s2.vehicles[1].operatingTime + (mo * 2) * 3600000
for i = 1, mo do Stub.nextMonth() end
T.eq(farm1().money, 100000, "Auflage erfuellt: keine Gebuehr"); T.ok(string.find(meldungen(), "hw_pg_msg_auflage_erfuellt", 1, true) ~= nil, "Meldung erfuellt")

-- Einfuehrungsphase: keine Gebuehr, nur Hinweis
neu()
local oe = Stub.pgAngebot(1140, 3); local se = Stub.pgAnnehmen(oe, 1)
for i = 1, tonumber(se.props.monate) do Stub.nextMonth() end
T.eq(farm1().money, 100000, "Einfuehrungsphase: keine Leihgebuehr"); T.ok(string.find(meldungen(), "sammel:hw_pg_msg_auflage_einfuehrung", 1, true) ~= nil, "nur Hinweis")

-- Kauf ohne Geld und gesperrter Kauf: kein Zuschuss, Maschine bleibt Leihe
neu()
farm1().money = 100
o = Stub.pgAngebot(1101, 3); sch = Stub.pgAnnehmen(o, 1)
info.action.confirm(info, sch, 0)
T.eq(#Stub.pgAktive(1), 1, "Kauf ohne Geld: Programm laeuft weiter"); T.eq(farm1().money, 100, "nichts gebucht")
T.ok(string.find(meldungen(), "hinweis:hw_pg_msg_kauf_geld", 1, true) ~= nil, "Meldung nennt das fehlende Geld")
T.eq(#PG.hof(1).p8.kaeufe, 0, "kein Zuschuss-Anspruch")
farm1().money = 100000
Stub.pg.sperre = true
info.action.confirm(info, sch, 0)
T.eq(#Stub.pgAktive(1), 1, "gesperrter Kauf: Programm laeuft weiter"); T.ok(string.find(meldungen(), "hinweis:hw_pg_msg_kauf_sperre", 1, true) ~= nil, "Meldung Sperre")
T.eq(#PG.hof(1).p8.kaeufe, 0, "auch dann kein Zuschuss-Anspruch")

-- Kern-Dienst fehlt (noch nicht gebaut): sauber ablehnen
neu()
HW.vehicles.buyLoan = nil
o = Stub.pgAngebot(1101, 3); sch = Stub.pgAnnehmen(o, 1)
info.action.confirm(info, sch, 0)
T.eq(farm1().money, 100000, "ohne Kern-Dienst nichts gebucht"); T.ok(T.logHas("HW.vehicles.buyLoan fehlt"), "Log nennt den fehlenden Kern-Dienst")

-- Monatslauf ohne Fehler, Zustand wird gespeichert und gelesen
neu()
o = Stub.pgAngebot(1140, 3); sch = Stub.pgAnnehmen(o, 1)
HW.modules.pg.onHour({})
local ok = pcall(Stub.save)
T.ok(ok, "Speichern")
local daten = HW.codec.encode(PG.s)
T.ok(string.find(daten, sch.id, 1, true) ~= nil, "Laufzustand im Spielstand")
