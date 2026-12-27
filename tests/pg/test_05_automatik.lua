-- Modul 2 (pg): P4 Bluehstreifen, P9 Tierwohl, P11 Agrardiesel, P8 Maschinen-Zuschuss, Speichern/Laden, reconcile, Abbau, Client
local GRUND = {
    { id = "L1", kategorie = "schlepper", stufen = "DCBA", datei = "vehicles/a/a.xml", mod = "FS25_testmod", marke = "FENDT", name = "Kleiner", preis = 40000 },
}
local SHOP = { "mods/FS25_testmod/vehicles/a/a.xml" }

local notices
local function neu(opts)
    opts = opts or {}
    opts.afterCore = Stub.pgAfterCore
    opts.pg = true
    reloadMod(opts)
    if not opts.keepFiles then Stub.pgListe(GRUND) end
    Stub.pgShop(SHOP)
    Stub.pgFruechte({ "WHEAT", "BARLEY" })
    for uid in pairs(opts.bekannt or {}) do Stub.pg.bekannt[uid] = true end
    Stub.rtSavedActive = opts.aktiv
    Stub.start()
    PG.rnd = function(n) return 1 end
    PG.p8Zufall = function() return 0.5 end      -- auch wenn vorher Bank-Tests liefen
    notices = {}
    local orig = HW.notify
    HW.notify = function(farmId, stufe, key, ...) notices[#notices + 1] = stufe .. ":" .. key; return orig(farmId, stufe, key, ...) end
end
local function farm1() return g_farmManager:getFarmById(1) end
local function bisMonatImJahr(ziel)
    local n = 0
    repeat Stub.nextMonth(); n = n + 1 until HW.monthOfYear() == ziel or n > 24
end
local function hat(key) return string.find(table.concat(notices, ","), key, 1, true) ~= nil end
local function fahrzeug(uid, name) return { uniqueId = uid, getFullName = function() return name or uid end } end

-- ------------------------------------------------------------------ P4 Bluehstreifen
neu()
local sch = Stub.pgAnnehmen(Stub.pgAngebot(1161, 3), 1)                  -- Maerz
T.eq(tonumber(sch.props.endMonth), HW.month() + 6, "Auswertung im September")
local gras = function(von, bis, name) local h = {}; for m = von, bis do h[m] = { name = name or "GRASS" } end; return h end
Stub.pgFlaechen(1, { { ha = 3, history = gras(5, 8) }, { ha = 4, history = gras(5, 8, "MEADOW") }, { ha = 2, history = gras(5, 8), schnitt = 7 } })
bisMonatImJahr(9)
T.eq(farm1().money, 100000 + 2400, "P4: nur ganze Farmlands unter 5 ha, ungeschnitten: 3 ha x 800")
T.eq(#Stub.pgAktive(1), 0, "P4 endet nach der Auswertung"); T.ok(hat("hw_pg_msg_bluehstreifen_ok"), "Meldung Bluehstreifen")
neu()
sch = Stub.pgAnnehmen(Stub.pgAngebot(1161, 3), 1)
Stub.pgFlaechen(1, { { ha = 3, history = gras(5, 7) } })                     -- August fehlt
bisMonatImJahr(9)
T.eq(farm1().money, 100000, "P4: nicht durchgehend Gras -> keine Praemie, keine Strafe"); T.ok(hat("hw_pg_msg_bluehstreifen_nichts"), "Meldung nennt den Grund")

-- ------------------------------------------------------------------ P9 Tierwohl: einmal annehmen, jedes Jahr im Dezember
neu()
Stub.farmData[1] = { monthlyAnimalHours = 24 * 30 * 10, monthlyEmptyStrawCount = 0, monthlyEmptyFoodCount = 0, monthlyLowProductivityHusbandry = 0, monthlyAnimalSpaceViolations = 0 }
sch = Stub.pgAnnehmen(Stub.pgAngebot(1171, 3), 1)
for _ = 1, 3 do Stub.nextMonth() end                                          -- Mai: Stroh fehlt einen Monat lang
Stub.farmData[1].monthlyEmptyStrawCount = 5
Stub.nextMonth()
Stub.farmData[1].monthlyEmptyStrawCount = 0
bisMonatImJahr(12)
local gut = 0
T.eq(farm1().money, 100000 + 8 * 10 * 6, "P9: 8 gute Monate x 10 Tiere x 6 EUR = 480 (ein Mangel-Monat zaehlt nicht)")
local geld = farm1().money
sch:evaluate()
T.eq(farm1().money, geld, "P9 zahlt je Jahr nur einmal, auch wenn evaluate noch einmal laeuft")
T.eq(#Stub.pgAktive(1), 1, "P9 laeuft weiter (jedes Jahr automatisch)")
neu()
Stub.farmData[1] = { monthlyAnimalHours = 0 }
Stub.pgAnnehmen(Stub.pgAngebot(1171, 3), 1)
bisMonatImJahr(12)
T.eq(farm1().money, 100000, "P9 ohne Tiere: nichts")

-- ------------------------------------------------------------------ P11 Agrardiesel
-- Tankrechnungen werden beim Bezahlen selbst gezaehlt: Zapfsaeule ("other"/finance_purchaseFuel) und Helfer-Tanken
local zapf = MoneyType.register("other", "finance_purchaseFuel")
local sonst = MoneyType.register("other", "finance_other")
local helfer = MoneyType.PURCHASE_FUEL or MoneyType.register("purchaseFuel", "finance_purchaseFuel")
local function tanken(betrag, art) g_currentMission:addMoney(-betrag, 1, art, true) end
neu()
sch = Stub.pgAnnehmen(Stub.pgAngebot(1172, 3), 1)
Stub.nextMonth()
tanken(6000, zapf)
Stub.nextMonth(); Stub.nextMonth()
tanken(4000, helfer)
tanken(999, sonst)                                      -- kein Diesel
T.eq(farm1().money, 100000 - 10999, "die Tankrechnungen selbst bleiben unveraendert")
bisMonatImJahr(12)
T.eq(farm1().money, 100000 - 10999 + 1500, "P11: 15 Prozent von 10.000 = 1.500")
neu()
sch = Stub.pgAnnehmen(Stub.pgAngebot(1172, 3), 1)
Stub.nextMonth()
farm1().money = 1000000
tanken(200000, zapf)
bisMonatImJahr(12)
T.eq(farm1().money, 1000000 - 200000 + 5000, "P11: hoechstens 5.000")
neu()
farm1().money = 1000000
tanken(6000, zapf)                                      -- vor der Annahme im selben Monat
Stub.nextMonth()
sch = Stub.pgAnnehmen(Stub.pgAngebot(1172, 3), 1)       -- ab jetzt zaehlt es
tanken(2000, zapf)
bisMonatImJahr(12)
T.eq(farm1().money, 1000000 - 8000 + 300, "P11: gezaehlt wird ab dem Monat der Annahme")

-- ------------------------------------------------------------------ P8 Maschinen-Zuschuss
neu()
PG.hof(1).p8.kaeufe[1] = { uid = "alt", name = "Altkauf", preis = 100000, monat = HW.month() }
T.eq(PG.p8Betrag(PG.hof(1).p8.kaeufe[1]), 20000, "Kauf von vor der neuen Regel (ohne prozent) behaelt 20 %")
neu()
HW.vehicles.fireBought(1, fahrzeug("klein"), 3000)
T.eq(#PG.hof(1).p8.kaeufe, 0, "unter 5.000 kein Anspruch")
HW.vehicles.fireBought(1, fahrzeug("vx", "Traktor X"), 100000)
T.eq(#PG.hof(1).p8.kaeufe, 1, "Kauf wird vorgemerkt"); T.ok(hat("hinweis:hw_pg_msg_p8_moeglich_bis"), "Hinweis: Zuschuss moeglich")
-- seit 1.6.0 steht der Antrag auf der Seite "Foerderung" (PG.p8Karten), nicht mehr auf "Mein Hof"
local zeile = false
local aktion = nil
for _, r in ipairs(PG.menueZuschuss(1)) do if r[1] == "Traktor X" then zeile = true; aktion = r.aktion end end
T.ok(zeile, "der moegliche Zuschuss ist vorgemerkt"); T.eq(aktion, "p8_beantragen", "die Zeile traegt den Antrag als Aktion")
T.eq(#HW.due.collect(1), 1, "B12: Antragsfrist steht in den Faelligkeiten")
local ok = HW.modules.pg.onAction(1, "p8_beantragen", { uid = "unbekannt" }, false)
T.ok(not ok, "unbekannte Maschine: kein Zuschuss")
ok = HW.modules.pg.onAction(1, "p8_beantragen", { uid = "vx" }, false)
T.ok(ok, "Antrag bewilligt"); T.eq(farm1().money, 100000 + 18000, "18 Prozent von 100.000 (15 + 3, Geraet passt nicht)")
T.eq(#PG.hof(1).p8.halt, 1, "Haltefrist laeuft"); T.ok(hat("hinweis:hw_pg_msg_p8_bewilligt"), "Meldung nennt Haltefrist")
HW.vehicles.fireBought(1, fahrzeug("vy"), 100000)
ok = HW.modules.pg.onAction(1, "p8_beantragen", { uid = "vy" }, false)
T.ok(not ok, "ein Zuschuss je Jahr"); T.ok(hat("hw_pg_msg_p8_jahr"), "Meldung: ein Zuschuss je Jahr")
local due = HW.due.collect(1)
local halt = false
for _, d in ipairs(due) do if type(d.text) == "table" and d.text.key == "hw_pg_due_haltefrist" and d.text[1] == "Traktor X" then halt = true end end
T.ok(halt, "Haltefrist steht dauerhaft in den Faelligkeiten")
-- Verkauf nach 12 Monaten: anteilig die Haelfte zurueck
for _ = 1, 12 do Stub.nextMonth() end
local geld0 = farm1().money
HW.vehicles.fireSold(1, fahrzeug("vx", "Traktor X"), 50000)
T.eq(farm1().money, geld0 - 9000, "Verkauf nach 12 von 24 Monaten: die Haelfte zurueck")
T.ok(hat("hinweis:hw_pg_msg_p8_rueckzahlung"), "Rueckzahlung wird im Verkaufsmoment eingeblendet")
T.eq(#PG.hof(1).p8.halt, 0, "Haltefrist erledigt")
T.eq(PG.hof(1).jahr[HW.yearOf()].rueck, -9000, "Jahreszeile Rueckzahlung negativ")
-- im neuen Jahr wieder moeglich; Frist: Antrag nach Ablauf zu
neu()
HW.vehicles.fireBought(1, fahrzeug("vz"), 100000)
Stub.nextMonth(); Stub.nextMonth(); Stub.nextMonth()     -- Antragsfrist 3 Monate
ok = HW.modules.pg.onAction(1, "p8_beantragen", { uid = "vz" }, false)
T.ok(not ok, "nach der Antragsfrist kein Zuschuss mehr")
-- Verkauf ohne Zuschuss, nach Ablauf der Haltefrist: nichts
neu()
HW.vehicles.fireBought(1, fahrzeug("va"), 100000)
HW.modules.pg.onAction(1, "p8_beantragen", { uid = "va" }, false)
for _ = 1, 25 do Stub.nextMonth() end
T.eq(#PG.hof(1).p8.halt, 0, "nach 24 Monaten ist die Haltefrist vorbei")
geld0 = farm1().money
HW.vehicles.fireSold(1, fahrzeug("va"), 50000)
T.eq(farm1().money, geld0, "Verkauf nach der Haltefrist: nichts zurueck")
-- Praemien-Deckel
neu()
HW.money.deckel[1] = { [HW.yearOf()] = { praemie = 55000 } }
HW.vehicles.fireBought(1, fahrzeug("vd"), 100000)
ok = HW.modules.pg.onAction(1, "p8_beantragen", { uid = "vd" }, false)
T.eq(farm1().money, 100000 + 5000, "Jahresdeckel Praemien: nur noch 5.000"); T.eq(PG.hof(1).p8.halt[1].zuschuss, 5000, "Haltefrist auf den gebuchten Betrag")
-- Baustein aus
neu()
HW.settings.setOn("P8", false)
HW.vehicles.fireBought(1, fahrzeug("vo"), 100000)
T.eq(#PG.hof(1).p8.kaeufe, 0, "P8 aus: kein Anspruch")

-- ------------------------------------------------------------------ Speichern und Laden
neu()
PG.s.p3.cur, PG.s.p3.jahr, PG.s.p3.drawn, PG.s.p3.durchgang = "BARLEY", 1, { "WHEAT", "BARLEY" }, 3
HW.vehicles.fireBought(1, fahrzeug("vs", "Speichertraktor"), 80000)
HW.modules.pg.onAction(1, "p8_beantragen", { uid = "vs" }, false)
PG.s.run["S99"] = { art = "test", stunden = 1.5, base = { veh1 = 100 } }
Stub.save()
neu{ keepFiles = true, bekannt = { vs = true } }
T.eq(PG.s.p3.cur, "BARLEY", "Kultur des Jahres nach dem Laden"); T.eq(#PG.s.p3.drawn, 2, "Ziehung ohne Zuruecklegen bleibt erhalten"); T.eq(PG.s.p3.durchgang, 3, "Durchgang")
T.eq(#PG.hof(1).p8.halt, 1, "Haltefrist nach dem Laden"); T.eq(PG.hof(1).p8.halt[1].name, "Speichertraktor", "Name")
T.eq(PG.s.run["S99"], nil, "reconcile entfernt Laufzustand ohne Programm")
T.ok(T.logHas("reconcile: Zustand ohne Programm entfernt"), "reconcile loggt die Aufloesung")
-- Haltefrist ohne Fahrzeug (Backup-Mischmasch): wird aufgeloest
T.eq(#PG.hof(1).p8.halt, 1, "Haltefrist noch da");
PG.hof(1).p8.halt[1].uid = "gibtsnicht"
HW.save.reconcile()
T.eq(#PG.hof(1).p8.halt, 0, "reconcile entfernt Haltefrist ohne Fahrzeug"); T.ok(T.logHas("Haltefrist ohne Fahrzeug"), "geloggt")
-- kaputter Abschnitt: kein Wurf, Grundzustand
local c = HW.modules.pg
VFS["save/savegame9/hofwirtschaft.xml"]["hofwirtschaft.pg#daten"] = "kaputt;"
neu{ keepFiles = true }
T.eq(HW.state(), "normal", "unlesbarer pg-Abschnitt wirft nicht"); T.eq(PG.s.p3.cur, nil, "Grundzustand")

-- Programm laeuft schon im Spielstand, aber ohne Laufzustand: reconcile legt ihn neu an
neu{ aktiv = { 1101 } }
local run = nil
for _, a in ipairs(PG.alleAktiven()) do run = PG.s.run[a.scheme.id] end
T.ok(run ~= nil, "reconcile legt fehlenden Laufzustand an"); T.ok(T.logHas("hatte keinen Zustand"), "geloggt")

-- ------------------------------------------------------------------ Abbau
neu()
Stub.pgAngebot(1101, 3)                                                      -- offenes Angebot
sch = Stub.pgAnnehmen(Stub.pgAngebot(1101, 3), 1)
local fz = sch.vehicles[1]
T.eq(FS25_RedTape.RTSchemes[5].availabilityProbability, 0, "vor dem Abbau: Kulturfoerderung aus")
local zeilenAbbau = HW.main.teardown()
T.eq(#Stub.pgAktive(1), 0, "Abbau: kein laufendes Programm mehr"); T.ok(fz.deleted, "Abbau: Leihfahrzeug zurueck")
local offene = 0
for _, liste in pairs(g_currentMission.RedTape.SchemeSystem.availableSchemes) do
    for _, o in ipairs(liste) do if o.schemeIndex >= 1101 then offene = offene + 1 end end
end
T.eq(offene, 0, "Abbau: keine offenen Programme"); T.eq(FS25_RedTape.RTSchemes[5].availabilityProbability, 1, "Abbau: Kulturfoerderung von RedTape wieder an")
T.eq(HW.state(), "abgebaut", "Zustand abgebaut")

-- ------------------------------------------------------------------ Client: gleiche Eintraege, keine Leihliste, keine Buchung
neu{ server = false, dedicated = false }
local n = 0
for _, p in ipairs(PG.PROGRAMME) do if not FS25_RedTape.RTSchemes[p.id].hwPlaceholder then n = n + 1 end end
T.eq(n, #PG.PROGRAMME, "Client: alle Programme registriert wie auf dem Server")
T.ok(not PGL.geladen, "Client liest keine Leihliste")
T.eq(HW.money.book(1, 100, "pg_praemie"), 0, "Client bucht nie")
local okC = pcall(Stub.nextMonth, 2)
T.ok(okC, "Client: Monatswechsel ohne Fehler")
