-- Amt S7/S9: Vorauszahlungen, Abrechnung im September, Erstattung, Steuerberater
local FARM, ts

local function farmMoney() return g_farmManager:getFarmById(1).money end

local function setup(o)
    reloadMod(o or {})
    Stub.start()
    Stub.amt.useLoop()
    Stub.amt.endIntro()
    Stub.amt.setMonth(39)                         -- Maerz Jahr 3
    FARM = g_farmManager:getFarmById(1)
    FARM.money = 1000000
    ts = g_currentMission.RedTape.TaxSystem
    -- Steuerjahr 2 (Monate 28 bis 39): Gewinn 150.000, Steuer 20 % = 30.000
    Stub.amt.item(1, 30, "harvestIncome", 200000)
    Stub.amt.item(1, 31, "vehicleRunningCost", -50000)
end

local function goto(m)
    while HW.month() < m do Stub.nextMonth(1) end
end

local function statement() return ts.taxStatements[1] end

local function noteHas(text)
    for _, n in ipairs(statement().notes) do if string.find(n, text, 1, true) then return true end end
    return false
end

-- ------------------------------------------------------------------ erster Bescheid: noch keine Vorauszahlung
setup()
goto(40)                                            -- April: Bescheid
T.eq(statement().totalTax, 30000, "erster Bescheid: 20 % von 150.000")
T.eq(statement().month, 40, "Bescheid vom April")
T.eq(farmMoney(), 1000000, "im April nichts gebucht")
T.eq(next(HW.amt.S.vz), nil, "keine Vorauszahlung vor dem ersten Bescheid")
local due = HW.due.collect(1)
local keys = {}
for _, d in ipairs(due) do keys[d.text] = d end
T.ok(keys.hw_amt_due_steuer ~= nil, "Faelligkeit: Septemberabbuchung steht schon da")
T.eq(keys.hw_amt_due_steuer.betrag, -30000, "mit Betrag"); T.eq(keys.hw_amt_due_steuer.monat, 45, "im September")
T.ok(keys.hw_amt_due_vz ~= nil and keys.hw_amt_due_vz.betrag == -6000 and keys.hw_amt_due_vz.monat == 41, "Faelligkeit: naechste Vorauszahlung im Mai, 6.000")

-- ------------------------------------------------------------------ Vorauszahlungen Mai/August/November/Februar
goto(41)
T.eq(farmMoney(), 994000, "Mai: erste Vorauszahlung 20 % von 30.000")
local v = HW.amt.S.vz[1][3]
T.eq(v.basis, 30000, "Grundlage: der Bescheid"); T.eq(v.rate, 6000, "Rate"); T.eq(v.summe, 6000, "Summe"); T.ok(not v.befreit, "nicht befreit")
goto(43)
T.eq(farmMoney(), 994000, "Juni/Juli: nichts")
goto(44); T.eq(farmMoney(), 988000, "August")
goto(47); T.eq(farmMoney(), 952000, "November (davor im September: der erste Bescheid 30.000 voll, ohne Vorauszahlungen)")
goto(49); T.eq(farmMoney(), 952000, "Januar: nichts")
goto(50); T.eq(farmMoney(), 946000, "Februar: vierte Rate")
T.eq(v.summe, 24000, "vier Raten = 80 % des Vorjahres")
goto(51); T.eq(farmMoney(), 946000, "Maerz: nichts")
T.eq(HW.money.total(1, 3), 18000, "HW-Summe Jahr 3: drei Raten")
local dueNow = HW.due.collect(1)
T.eq(#dueNow, 0, "keine Faelligkeit, solange der naechste Bescheid fehlt (Grundlage der naechsten Rate)")

-- ------------------------------------------------------------------ Verlustjahr: Erstattung (Bauplan 3, S7)
local function jahr2(items, expectNote)
    Stub.amt.item(1, 45, "harvestIncome", items.income or 0)
    if items.expense then Stub.amt.item(1, 46, "vehicleRunningCost", -items.expense) end
    goto(52)                                         -- April Jahr 4: neuer Bescheid
end

-- A) Erstattung: Gewinn 80.000 -> Steuer 16.000, vorausgezahlt 24.000
jahr2({ income = 100000, expense = 20000 })
T.eq(statement().totalTax, 16000, "zweiter Bescheid: 20 % von 80.000")
T.ok(noteHas("Vorauszahlungen 24000 EUR, Erstattung 8000 EUR"), "Notiz im Bescheid (Server): Vorauszahlungen und Erstattung")
goto(56)
local m0 = farmMoney()
T.eq(HW.amt.S.vz[1][4].summe, 6400 * 0 + 3200 * 2, "neues Steuerjahr: zwei Raten a 3.200 (20 % von 16.000)")
goto(57)                                             -- September
T.eq(statement().paid, true, "Bescheid als bezahlt markiert")
T.eq(statement().amountPaid, 0, "RT hat nichts mehr abgebucht (Bescheid unter den Vorauszahlungen)")
T.eq(statement().totalTax, 16000, "Bescheid bleibt unveraendert (Anzeige = echter Bescheid)")
T.eq(farmMoney() - m0, 8000, "Erstattung 8.000 zurueckgebucht")
T.ok(HW.amt.S.vz[1][3].abgerechnet, "Steuerjahr 3 abgerechnet")
T.ok(T.logHas("Erstattung 8000"), "im Log")
T.ok(not T.logHas("Uncategorised"), "kein 'Uncategorised' im Log")

-- B) Gewinnjahr: Steuer 60.000, vorausgezahlt 24.000 -> September 36.000
setup()
goto(50)
jahr2({ income = 300000 })
T.eq(statement().totalTax, 60000, "Bescheid 60.000")
T.ok(noteHas("Vorauszahlungen 24000 EUR, Rest 36000 EUR"), "Notiz: Vorauszahlungen X, Rest Y")
goto(56)
m0 = farmMoney()
goto(57)
T.eq(m0 - farmMoney(), 36000, "September: Bescheid minus Vorauszahlungen")
T.eq(statement().amountPaid, 36000, "Anzeige des gezahlten Betrags = abgebuchter Betrag")
T.eq(statement().totalTax, 60000, "Bescheid unveraendert")

-- C) Verlustjahr: Steuer 0 -> alles zurueck
setup()
goto(50)
jahr2({ income = 0, expense = 100000 })
T.eq(statement().totalTax, 0, "Verlustjahr: Steuer 0")
T.ok(noteHas("Erstattung 24000 EUR"), "Notiz: Erstattung")
goto(56)
m0 = farmMoney()
goto(57)
T.eq(farmMoney() - m0, 24000, "Verlustjahr: Vorauszahlungen kommen zurueck")

-- ------------------------------------------------------------------ Befreiung kleiner Hoefe, Preisniveau, Einfuehrung
setup()
ts.lineItems[1] = {}
Stub.amt.item(1, 30, "harvestIncome", 40000)         -- Gewinn 40.000 -> Steuer 8.000: unter 10.000
goto(41)
T.eq(HW.amt.S.vz[1][3].befreit, true, "Steuer 8.000: befreit"); T.eq(farmMoney(), 1000000, "keine Vorauszahlung")
goto(44); T.eq(farmMoney(), 1000000, "auch im August nicht")

setup()
HW._index = 2.0
ts.lineItems[1] = {}
Stub.amt.item(1, 30, "harvestIncome", 70000)         -- Steuer 14.000: unter 20.000 (Freibetrag mal Preisniveau)
goto(41)
T.eq(HW.amt.S.vz[1][3].befreit, true, "Freibetrag waechst mit dem Preisniveau")

setup()
Stub.amt.startIntro()                               -- Einfuehrung: nur Hinweise
goto(40); goto(41)
T.eq(farmMoney(), 1000000, "Einfuehrung: keine Vorauszahlung abgebucht")
T.eq(HW.amt.S.vz[1][3].summe, 0, "nichts vorgemerkt")

setup()
HW.settings.on["S7"] = false
goto(41)
T.eq(farmMoney(), 1000000, "S7 aus: keine Vorauszahlung")
T.eq(HW.amt.S.vz[1], nil, "S7 aus: kein Zustand")

-- HW im Zustand "schutz": nichts buchen, Bescheid unveraendert
setup()
goto(40)
HW.setState("schutz", "Test")
goto(41)
T.eq(farmMoney(), 1000000, "Schutzschicht: nichts gebucht")

-- ------------------------------------------------------------------ S9 Steuerberater
setup()
goto(48)                                            -- Dezember Jahr 3
T.eq(HW.plan.get(1, "steuerberater"), "nein", "Voreinstellung: ohne Berater (kein Nachteil)")
HW.plan.set(1, "steuerberater", "ja")
local m48 = farmMoney()
goto(49)                                            -- Januar: Honorar
T.eq(m48 - farmMoney(), 1200, "Januar: Honorar 1.200 (ab-06)")
T.ok(HW.amt.S.berater[1].aktiv, "Berater aktiv"); T.eq(HW.amt.S.berater[1].jahr, 4, "fuer Jahr 4")
T.eq(HW.money.total(1, 4), 1200, "HW-Summe Jahr 4: Honorar")
Stub.amt.item(1, 45, "harvestIncome", 200000); Stub.amt.item(1, 46, "vehicleRunningCost", -50000)
goto(52)                                            -- April: Bescheid mit Nachlass
local st = statement()
T.eq(st.totalTax, 28500, "Bescheid 30.000 minus 5 % Berater")
T.ok(noteHas("Steuerberater: 5 % weniger Steuer (-1500 EUR)"), "Notiz im Bescheid")

-- Client rechnet die Schaetzung mit demselben Nachlass (Zustand kommt vom Server)
local text = HW.amt.encodeState(1)
T.eq(HW.codec.decode(text).berater, 1, "Zustand: Berater ja")
T.eq(HW.codec.decode(HW.amt.encodeState(2)).berater, 0, "Hof 2: nein")
setup({ server = false })
T.ok(not HW.amt.beraterAktiv(1), "Client ohne Zustand: kein Nachlass")
HW.amt.applyState(1, text)
T.ok(HW.amt.beraterAktiv(1), "Client uebernimmt den Zustand")
local cts = g_currentMission.RedTape.TaxSystem
Stub.amt.item(1, HW.month(), "harvestIncome", 50000)
local est = cts:generateTaxStatement(1, HW.month(), HW.month(), false)
T.eq(est.totalTax, 9500, "Client-Schaetzung: 10.000 minus 5 %")
HW.amt.applyState(1, HW.codec.encode({ farm = 1, berater = 0 }))
T.eq(cts:generateTaxStatement(1, HW.month(), HW.month(), false).totalTax, 10000, "ohne Berater: ungekuerzt")

-- Prognose (Server)
setup()
goto(48); HW.plan.set(1, "steuerberater", "ja"); goto(52)
goto(56)                                            -- August: 5 Monate seit April
Stub.amt.item(1, 53, "harvestIncome", 50000)
local p = HW.amt.tax.prognose(1)
T.eq(p.bisher, 9500, "Prognose: Steuer bisher mit Nachlass"); T.eq(p.monate, 5, "fuenf Monate seit April")
T.eq(p.hochgerechnet, 22800, "hochgerechnet auf zwoelf Monate")
local rowsP = HW.amt.report.prognoseRows(1)
T.ok(#rowsP >= 3 and rowsP[1][1].key == "hw_amt_r_prognose_bisher", "Prognose-Zeilen mit Berater")
local gewinnZeile
for _, r in ipairs(rowsP) do if type(r[1]) == "table" and r[1].key == "hw_amt_r_prognose_gewinn" then gewinnZeile = r end end
T.ok(gewinnZeile ~= nil and type(gewinnZeile[2]) == "table" and type(gewinnZeile[2].geld) == "number", "0.3.97: der Berater nennt den durchschnittlichen Monatsgewinn laut Jahresabschluss")
T.eq(rowsP[#rowsP][1].key, "hw_amt_r_prognose_gewinn_info", "mit Richtwert-Hinweis")
setup()
goto(52)
T.eq(HW.amt.report.prognoseRows(1)[1][1].key, "hw_amt_r_prognose_ohne", "ohne Berater: Hinweis statt Prognose")
-- Lauf 0.3.97: bestellt, aber noch nicht Januar - es muss etwas Verstaendliches dastehen
HW.plan.set(1, "steuerberater", "ja")
local rowsB = HW.amt.report.prognoseRows(1)
T.eq(rowsB[1][1].key, "hw_amt_r_prognose_bestellt", "bestellt, faengt im Januar an: das steht da")
local letzteB = rowsB[#rowsB][1].key
T.ok(#rowsB >= 2 and (letzteB == "hw_amt_r_prognose_gewinn_info" or letzteB == "hw_amt_r_prognose_gewinn_keine"), "und darunter der Monatsgewinn oder 'noch keine Zahlen': " .. tostring(letzteB))

-- Wechsel nur im Januar; Umentscheiden im Januar erstattet das Honorar
setup()
goto(50)                                            -- Februar Jahr 4
HW.plan.set(1, "steuerberater", "ja")
m0 = farmMoney()
goto(55)
T.ok(not HW.amt.beraterAktiv(1), "mitten im Jahr gewaehlt: noch kein Berater (gilt ab Januar)")
local mDec = 0
goto(60)                                            -- Dezember Jahr 4
mDec = farmMoney()
goto(61)                                            -- Januar Jahr 5: automatische Verlaengerung der Wahl
T.ok(HW.amt.beraterAktiv(1), "Januar: Wahl vom Vorjahr gilt weiter (automatische Verlaengerung)")
T.eq(HW.amt.S.berater[1].jahr, 5, "Berater fuer Jahr 5")
HW.plan.set(1, "steuerberater", "nein")
local mJan = farmMoney()
g_messageCenter:publish(MessageType.HOUR_CHANGED)
T.ok(not HW.amt.beraterAktiv(1), "im Januar umentschieden: Berater beendet")
T.eq(farmMoney() - mJan, 1200, "Honorar zurueckgebucht")
goto(62)
HW.plan.set(1, "steuerberater", "ja"); g_messageCenter:publish(MessageType.HOUR_CHANGED)
T.ok(not HW.amt.beraterAktiv(1), "Februar: kein Wechsel")

-- Honorar waechst mit dem Preisniveau; Aktion aus dem Menue
setup()
HW._index = 1.2
goto(48)
-- gewaehlt wird nur im Hofmanagement (Kern-Aktion "plan"); eigene Steuerberater-Knoepfe gibt es nicht mehr (T57)
T.ok(not HW.net.runAction("amt", "berater_ja", {}, 1, false, nil), "keine eigene Berater-Aktion mehr")
HW.net.runAction("core", "plan", { "steuerberater", "ja" }, 1, false, nil)
T.eq(HW.plan.get(1, "steuerberater"), "ja", "Wahl gespeichert")
m48 = farmMoney()
goto(49)
T.eq(m48 - farmMoney(), 1450, "Honorar 1.200 mal Preisniveau 1,2, glatt")

-- S9 aus: kein Nachlass, kein Honorar
setup()
HW.settings.on["S9"] = false
goto(48); HW.plan.set(1, "steuerberater", "ja"); goto(49)
T.ok(not HW.amt.beraterAktiv(1), "S9 aus: kein Berater")

-- ------------------------------------------------------------------ S9 zweite Stufe: Steuerkanzlei (Idee Alex)
setup()
goto(48)
HW.plan.set(1, "steuerberater", "kanzlei")
local k48 = farmMoney()
goto(49)                                            -- Januar: Honorar der Kanzlei
T.eq(k48 - farmMoney(), 3000, "Januar: Honorar der Kanzlei 3.000")
T.eq(HW.amt.beraterStufe(1), "kanzlei", "Stufe Kanzlei beauftragt"); T.eq(HW.amt.beraterRabatt(1), 10, "10 % Nachlass")
Stub.amt.item(1, 45, "harvestIncome", 200000); Stub.amt.item(1, 46, "vehicleRunningCost", -50000)
goto(52)
T.eq(statement().totalTax, 27000, "Bescheid 30.000 minus 10 % Kanzlei")
T.eq(HW.codec.decode(HW.amt.encodeState(1)).stufe, "kanzlei", "Stufe reist zum Client")
-- im Januar noch auf den einfachen Berater umentschieden: altes Honorar zurueck, neues gebucht
setup()
goto(48)
HW.plan.set(1, "steuerberater", "kanzlei")
local u48 = farmMoney()
goto(49)
HW.plan.set(1, "steuerberater", "ja"); g_messageCenter:publish(MessageType.HOUR_CHANGED)
T.eq(u48 - farmMoney(), 1200, "Wechsel im Januar: am Ende ist nur das Honorar des Beraters bezahlt")
T.eq(HW.amt.beraterStufe(1), "ja", "Stufe Berater"); T.eq(HW.amt.beraterRabatt(1), 5, "5 % Nachlass")
T.eq(HW.amt.beraterRabatt(2), 0, "ohne Bestellung kein Berater und kein Nachlass")
-- Speichern und Laden behaelt die Stufe
HW.plan.set(1, "steuerberater", "kanzlei"); g_messageCenter:publish(MessageType.HOUR_CHANGED)
T.eq(HW.amt.beraterStufe(1), "kanzlei", "wieder Kanzlei")
Stub.save()
reloadMod{ keepFiles = true }
Stub.start()
T.eq(HW.amt.beraterStufe(1), "kanzlei", "Stufe nach dem Laden")

-- ------------------------------------------------------------------ Steuer auf einen Blick (ersetzt RedTapes Steuerseite)
local function karte()
    local r = {}
    for _, z in ipairs(HW.amt.tax.rows(1)) do r[z[1].key] = z end
    return r
end
setup()
goto(40)
local k = karte()
T.ok(k.hw_amt_r_st_bisher ~= nil or k.hw_amt_r_st_null_verlust ~= nil, "Steuer dieses Jahr steht da")
T.ok(k.hw_amt_r_st_bescheid_offen ~= nil, "offener Bescheid steht da")
T.ok(k.hw_amt_r_st_termine ~= nil, "Termine stehen da")
T.ok(k.hw_amt_r_st_verlust == nil, "ohne Verlust keine Verlustzeile")
ts.lossRollover[1] = 571679
local echt = HW.amt.tax.steuerBisher
HW.amt.tax.steuerBisher = function() return 0 end
k = karte()
T.ok(k.hw_amt_r_st_null_verlust ~= nil, "Null wegen Verlusten wird gesagt")
T.ok(k.hw_amt_r_st_verlust ~= nil and k.hw_amt_r_st_bisher == nil, "mit dem Verlustbetrag")
HW.amt.tax.steuerBisher = echt
for key in pairs(k) do T.ok(HW.menu.text(key) ~= key, "Text da: " .. key) end
