-- btr V3/V5: Feldpacht (FieldLeasing 1.0.0.1), Sicherheiten, Steuer, Mindestlaufzeit, Vorauszahlung mit Skonto
local farm, mgr
local function neu(o)
    o = o or {}
    local flopts = o.fl
    o.beforeMod = function() mgr = Stub.loadFL(flopts) end
    if o.ohneFL then o.beforeMod = nil end
    o.fl = nil; o.ohneFL = nil
    o.bausteineAn = "V3"     -- Feldpacht startet ausgeschaltet (Entscheidung Alex), die Tests schalten sie ein
    reloadMod(o)
    if flopts ~= nil and flopts.spaet then
        Stub.flSpaetAbonnieren()      -- FieldLeasing abonniert erst nach RedTape (Reihenfolge G3 ungemessen)
    end
    Stub.start()
    Stub.einfuehrungAus()
    HW.settings.setOn("V4", false)
    Stub.fuhrpark()
    farm = g_farmManager:getFarmById(1)
    farm.booked = {}
end
local function summeStat(stat)
    local s = 0
    for _, b in ipairs(farm.booked) do if b.stat == stat then s = s + b.amount end end
    return s
end
local function pachte(id, preis, hof)
    mgr:lease(id, hof or 1, preis)
end
local function zumJanuar()       -- Dezember setzen; der naechste Monatswechsel ist Januar
    g_currentMission.environment.currentPeriod = 10
end

-- ------------------------------------------------------------------ Sicherheiten
neu()
Stub.bcLiquiditaet(0.5)
pachte(10, 120000); pachte(11, 60000)
Stub.addFarmland(10, 1, 120000); Stub.addFarmland(11, 1, 60000)
local credit = g_currentMission.bankManager.creditService
T.eq(credit:getLiquidatedAssets(1), 110000, "Pachtland zaehlt nicht als Sicherheit: 200.000 - 0,5 x 180.000")
T.eq(credit:getLiquidatedAssets(2), 80000, "anderer Hof unveraendert")
HW.settings.setOn("V3", false)
T.eq(credit:getLiquidatedAssets(1), 200000, "V3 aus: Pachtland zaehlt wie vorher")
HW.settings.setOn("V3", true)
Stub.einfuehrungAus()     -- beim Wiedereinschalten beginnt die Einfuehrung neu
T.eq(credit:getLiquidatedAssets(1), 110000, "V3 wieder an")
Stub.bcLiquiditaet(0.9)
T.eq(credit:getLiquidatedAssets(1), 38000 + 0, "Sicherheit nie unter 0 (0,9 x 180.000 uebersteigt 200.000 nicht, ergibt 38.000)")
-- Einfuehrungsphase: keine Wirkung
reloadMod{ bausteineAn = "V3", beforeMod = function() mgr = Stub.loadFL() end }
Stub.start(); Stub.bcLiquiditaet(0.5)
pachte(10, 120000)
T.eq(g_currentMission.bankManager.creditService:getLiquidatedAssets(1), 200000, "Einfuehrung: Pachtland zaehlt noch")
-- fremde Version nicht getestet: keine Wirkung
Stub.flVersion = "2.0.0.0"
Stub.einfuehrungAus()
T.eq(g_currentMission.bankManager.creditService:getLiquidatedAssets(1), 200000, "unbekannte FieldLeasing-Version: keine Wirkung")
Stub.flVersion = nil
T.eq(g_currentMission.bankManager.creditService:getLiquidatedAssets(1), 140000, "bekannte Version: wirkt")
-- Client rechnet gleich
reloadMod{ server = false, bausteineAn = "V3", beforeMod = function() mgr = Stub.loadFL() end }
Stub.start(); Stub.einfuehrungAus(); Stub.bcLiquiditaet(0.5)
mgr:lease(10, 1, 120000)
T.eq(g_currentMission.bankManager.creditService:getLiquidatedAssets(1), 140000, "Client: gleiche Sicherheiten wie der Server")

-- ------------------------------------------------------------------ Steuer: Pacht ist Betriebsausgabe
neu()
pachte(10, 120000)
HW.settings.setOn("V5", false)
Stub.nextMonth(1)
T.eq(mgr.charges, 1, "FieldLeasing hat belastet")
local st = g_currentMission.RedTape.TaxSystem:statement(1)
T.eq(st.totalExpenses, 300, "Pacht 120.000 x 3 % / 12 = 300 als Betriebsausgabe")
T.ok(not T.logHas("Uncategorised"), "kein Uncategorised fuer statisticFieldLease")
T.eq(farm.money, 100000 - 300, "Kontostand: nur die Pacht von FieldLeasing")
T.ok(HW.money.kinds.btr_pacht_vorab ~= nil, "Pacht-Art registriert")

-- ------------------------------------------------------------------ Mindestlaufzeit
neu({ fl = { minDuration = 6 } })
T.eq(mgr.minDuration, 12, "Mindestlaufzeit 6 wird auf 12 Monate angehoben")
T.ok(T.logHas("Mindestlaufzeit"), "steht im Log")
neu({ fl = { minDuration = 24 } })
T.eq(mgr.minDuration, 24, "laengere Mindestlaufzeit bleibt")
neu({ fl = { minDuration = 6 } })
-- V3 aus: nichts anfassen
reloadMod{ bausteineAn = "V3", beforeMod = function() mgr = Stub.loadFL({ minDuration = 6 }) end }
HW.settings.setOn("V3", false)
Stub.start()
T.eq(mgr.minDuration, 6, "V3 aus: FieldLeasing bleibt, wie es ist")

-- ------------------------------------------------------------------ Vorauszahlung mit Skonto (FieldLeasing belastet VOR unserem Monatslauf)
neu()
pachte(10, 120000); pachte(11, 60000)
Stub.addFarmland(10, 1, 120000); Stub.addFarmland(11, 1, 60000)
HW.plan.set(1, "btr_zahlweise", "jaehrlich")
zumJanuar()
Stub.nextMonat = nil
local geld0 = farm.money
Stub.nextMonth(1)         -- Januar: FieldLeasing belastet 450, dann Jahresvorauszahlung fuer 11 Monate
local f = HWBtr.Z.farms[1]
T.eq(summeStat("statisticFieldLease"), -450 - 4802, "Januar: monatliche Pacht 450 plus Vorauszahlung fuer 11 Monate (4.950 - 3 %)")
T.eq(f.pachtVorab, 4802, "Vorauszahlung gemerkt")
T.eq(f.ersparnis, 148, "Skonto 148 Euro gespart")
T.ok(f.pachtGedeckt[10] and f.pachtGedeckt[11], "beide Vertraege gedeckt")
T.eq(f.pachtEnde, HW.month() + 11, "gedeckt bis Dezember")
local nachJan = farm.money
Stub.nextMonth(11)        -- Februar bis Dezember
T.eq(farm.money, nachJan, "Februar bis Dezember: die monatliche Pacht entfaellt")
T.eq(mgr.charges, 12 * 2, "FieldLeasing hat 12 Monate x 2 Vertraege belastet (der Betrag wurde unterwegs erlassen)")
-- neuer Vertrag im vorausbezahlten Jahr: wird weiter monatlich bezahlt
neu()
pachte(10, 120000)
HW.plan.set(1, "btr_zahlweise", "jaehrlich")
zumJanuar(); Stub.nextMonth(1)
pachte(12, 60000)         -- 150 im Monat, nicht im Voraus bezahlt
local vor = farm.money
Stub.nextMonth(1)
T.eq(farm.money, vor - 150, "neuer Vertrag: nur dessen Pacht (150) wird belastet")
-- Kuendigung eines gedeckten Vertrags: der Rest der gedeckten Pacht gilt fuer die uebrigen
mgr.fieldLeaseAgreements[10] = nil
vor = farm.money
Stub.nextMonth(1)
T.eq(farm.money, vor - 150, "Vertrag 10 gekuendigt: Vertrag 12 zahlt weiter 150")
-- Januar danach: Vorauszahlung neu
zumJanuar(); Stub.nextMonth(1)
f = HWBtr.Z.farms[1]
T.ok(f.pachtGedeckt[12] and not f.pachtGedeckt[10], "naechstes Jahr: neue Deckung nur fuer bestehende Vertraege")

-- FieldLeasing belastet NACH unserem Monatslauf: voller Zwoelf-Monats-Betrag, der Januar ist schon gedeckt
neu({ fl = { spaet = true } })
pachte(10, 120000)
HW.plan.set(1, "btr_zahlweise", "jaehrlich")
zumJanuar()
Stub.nextMonth(1)
f = HWBtr.Z.farms[1]
T.eq(summeStat("statisticFieldLease"), -3492, "Januar: nur die Vorauszahlung 12 x 300 - 3 % = 3.492, keine zusaetzliche Monatspacht")
T.eq(f.pachtStart, HW.month(), "Deckung beginnt im Januar")

-- Monatlich bleibt monatlich
neu()
pachte(10, 120000)
Stub.nextMonth(2)
T.eq(summeStat("statisticFieldLease"), -600, "monatliche Zahlweise: FieldLeasing wie gewohnt")
T.eq(HWBtr.Z.farms[1].pachtStart, -1, "keine Vorauszahlung")

-- V5 aus: keine Vorauszahlung
neu()
pachte(10, 120000)
HW.settings.setOn("V5", false)
HW.plan.set(1, "btr_zahlweise", "jaehrlich")
zumJanuar(); Stub.nextMonth(1)
T.eq(summeStat("statisticFieldLease"), -300, "V5 aus: nur die Monatspacht")

-- Faelligkeiten und Menue
neu()
pachte(10, 120000)
local due = HW.due.collect(1)
local gefunden = false
for _, r in ipairs(due) do if r.text == "hw_btr_due_pacht" then gefunden = true; T.eq(r.betrag, -300, "Faelligkeit Pacht") end end
T.ok(gefunden, "Pacht steht in den Faelligkeiten")
local rows = HWBtr.Menu.bankRows(1)
local hatSicherheit = false
for _, r in ipairs(rows) do if r.textKey == "hw_btr_row_pacht_sicherheit" then hatSicherheit = true end end
T.ok(hatSicherheit, "Menue erklaert: Pachtland ist keine Sicherheit")

-- reconcile: vorausbezahlter Vertrag ohne Vertrag wird aufgeloest und geloggt
neu()
pachte(10, 120000)
HWBtr.Z.farm(1).pachtGedeckt = { [10] = true, [99] = true }
HW.modules.btr.reconcile(HW.ctx("btr"))
T.ok(HWBtr.Z.farms[1].pachtGedeckt[10] and not HWBtr.Z.farms[1].pachtGedeckt[99], "reconcile entfernt den Vertrag ohne Gegenstueck")
T.ok(T.logHas("Farmland 99 ohne Vertrag"), "reconcile loggt")

-- ohne FieldLeasing: alles ruhig
neu({ ohneFL = true })
T.ok(HW.money.kinds.btr_pacht_vorab == nil, "ohne FieldLeasing keine Pacht-Statistik registriert")
T.ok(FinanceStats.statNameToIndex.statisticFieldLease == nil, "ohne FieldLeasing keine fremde Statistik angelegt")
HW.plan.set(1, "btr_zahlweise", "jaehrlich")
zumJanuar(); Stub.nextMonth(1)
T.ok(not T.logHas("wirft"), "ohne FieldLeasing kein Fehler im Monatslauf")
T.eq(#HWBtr.Menu.bankRows(1), 2, "ohne FieldLeasing nur Versicherungs-Hinweis und Wetterzeile, keine Pacht-Zeilen")
T.eq(summeStat("statisticFieldLease"), 0, "ohne FieldLeasing keine Pacht")

-- Vorgabe ohne Schalter: V3 ist aus, FieldLeasing wird nicht angefasst, nichts haengt davon ab
reloadMod{ beforeMod = function() mgr = Stub.loadFL() end }
Stub.start()
T.ok(not HW.settings.isOn("V3"), "Feldpacht (V3) startet ausgeschaltet")
T.ok(not HWBtr.Pacht.aktiv(), "ohne V3 ist die Pacht-Anbindung nicht aktiv")
T.eq(HW.moduleStatus.btr, "an", "das Modul laeuft ohne FieldLeasing und ohne V3")
