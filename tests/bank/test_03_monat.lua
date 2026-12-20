-- Bank: Monatslauf - Historie, Zahlungshistorie (B6), Guthabenzins und Festgeld (B4), Speichern und Laden
reloadMod{}
Stub.start()
local B, R = HWBank, HWBankRegeln
local mgr = Bank.mgr()
local f1, f2 = Bank.farm(1), Bank.farm(2)

-- ------------------------------------------------------------------ Historie: Uebernahme aus BankCredit, Schnitt
T.eq(HW.month(), 3, "Start in Monat 3"); T.eq(mgr.incomeTracker:getCurrentPeriodIndex(), 13, "BankCredit-Index = Monat + 10")
mgr.incomeTracker.history[1] = { [10] = 9000, [12] = 3000 }     -- Monate 0 und 2, Monat 1 ohne Einnahmen
Bank.einnahme(1, 6000)
Stub.nextMonth(1)
local st = B.farms[1]
T.ok(st ~= nil, "Hof 1 hat einen Zustand")
T.eq(st.einnahmen[3], 6000, "Einnahmen des abgeschlossenen Monats 3")
T.eq(st.einnahmen[0], 9000, "frueherer Monat aus BankCredit uebernommen"); T.eq(st.einnahmen[1], 0, "Monat ohne Eintrag zaehlt als 0")
T.eq(st.einnahmen[2], 3000, "Monat 2 uebernommen"); T.eq(st.einnahmen[-1], nil, "vor dem aeltesten Eintrag: unbekannt")
T.eq(st.schnitt, 4500, "Schnitt der bekannten Monate"); T.eq(st.monate, 4, "4 bekannte Monate")
T.ok(T.logHas("fruehere Monate aus BankCredits Einkommenszaehlung"), "Uebernahme steht im Log")
T.eq(B.farms[2].monate, 0, "Hof 2 hat noch nie etwas eingenommen: keine Historie"); T.eq(B.farms[2].schnitt, 0, "Hof 2 ohne Einnahmen")

-- ------------------------------------------------------------------ B4 Guthabenzins
T.eq(st.zinsHaben, 88, "Guthabenzins: 106.000 zu 1,0 % = 88 im Monat")
T.eq(f1.money, 106088, "gutgeschrieben")
T.eq(f1.booked[#f1.booked].stat, "hwBankZinsertrag", "eigene Statistik fuer den Zinsertrag")
local tax = g_currentMission.RedTape.TaxSystem:statement(1)
T.eq(tax.totalTaxableIncome, 6000 + 88, "Zinsertrag ist steuerpflichtig (kein Steuerloch)")
T.eq(Stub.income[1], 6000, "Zinsertrag zaehlt bei der Bank nicht als Betriebseinkommen")
T.eq(st.netto[4], 106088, "Nettostand zum Monatsbeginn gemerkt")
-- Schulden >= Guthaben: 0 mit Grund
local gross = Bank.kredit(1, 200000, 120)
Stub.nextMonth(1)
T.eq(st.zinsHaben, 0, "Schulden groesser als Guthaben: kein Guthabenzins"); T.eq(st.zinsHabenGrund, "schulden", "Grund: Schulden")
T.ok(Bank.zeile(B.zeilenKonto(1), "hw_bank_row_guthabenzins_schulden") ~= nil, "Zeile 'Guthabenzins: 0, weil Schulden ...' steht da")
gross.paidOff = true
mgr.ledger.totalOutstanding = 0
B.farms[1].kredite[gross.id] = nil
mgr.rateModel.currentRate = 1.25
Stub.nextMonth(1)
T.eq(st.zinsHabenGrund, "satz", "Tiefzins: Bank zahlt nichts")
mgr.rateModel.currentRate = 3.5
HW.settings.setOn("B4", false)
local vor = f1.money
Stub.nextMonth(1)
T.eq(f1.money, vor, "B4 aus: kein Guthabenzins")
HW.settings.setOn("B4", true)

-- ------------------------------------------------------------------ B6: Alex' Beispiel - 50.000 sauber abbezahlt
reloadMod{}
Stub.start()
B, R = HWBank, HWBankRegeln
mgr = Bank.mgr()
f1, f2 = Bank.farm(1), Bank.farm(2)
HW.settings.setOn("B4", false)      -- hier ohne Zinsbuchungen
Bank.ohneEinfuehrung()
Stub.assets[1] = 300000
local vorherRahmen = mgr.creditService:getBorrowerLimit(1, mgr.repository)
local traktor = Bank.kredit(1, 50000, 12)
Stub.nextMonth(1)
st = B.farms[1]
T.eq(st.kredite[traktor.id].raten, 1, "erste Rate gezaehlt"); T.eq(st.score, 51, "puenktliche Rate: +1")
Stub.nextMonth(5)
T.eq(st.score, 56, "sechs puenktliche Raten: +6")
Stub.nextMonth(3)
T.eq(st.score, 56, "im selben Jahr hoechstens +6 fuer Raten"); T.eq(HW.yearOf(), 0, "noch Jahr 0 (Monat 12)")
Stub.nextMonth(3)
T.eq(HW.month(), 15, "Monat 15"); T.ok(traktor.paidOff, "Kredit nach 12 Raten getilgt")
T.eq(st.kredite[traktor.id].raten, 12, "12 Raten gezaehlt"); T.ok(st.kredite[traktor.id].fertig, "als getilgt vermerkt")
T.eq(st.score, 64, "neues Jahr: +3 fuer Raten, +5 fuer den sauber getilgten 50.000-Euro-Kredit")
T.eq(st.getilgt, 1, "ein sauber getilgter Kredit")
T.ok(T.logHas("Kredit ueber 50000 sauber getilgt"), "steht im Log")
-- ab 0.3.99: der Rahmen haengt nicht mehr an Punkten; angezeigt wird die Einstufung in Worten, nie ein Punktwert
T.eq(mgr.creditService:getBorrowerLimit(1, mgr.repository), vorherRahmen, "der Rahmen bei BankCredit bleibt, wie BankCredit ihn rechnet")
T.eq(Bank.zeile(B.zeilenKonto(1), "hw_bank_row_score"), nil, "Anzeige: kein Punktwert mehr")
local zeile = Bank.zeile(B.akte.zeilen(1), "hw_bank_row_note")
T.ok(zeile ~= nil and string.sub(zeile.a, 1, 13) == "hw_bank_note_" and string.sub(zeile.b, 1, 16) == "hw_bank_tendenz_", "Anzeige: Einstufung in Worten mit Tendenz")
T.ok(Bank.zeile(B.akte.zeilen(1), "hw_bank_row_akte") ~= nil, "Anzeige: die Akte")
T.ok(T.logHas("Hof 1: Einstufung "), "Monatslauf schreibt die Einstufung ins Server-Log")

-- aufnehmen und sofort tilgen: kein Schub
local schnell = Bank.kredit(2, 50000, 60)
Stub.nextMonth(1)
T.eq(B.farms[2].score, 51, "Hof 2: eine puenktliche Rate")
mgr.loanService:earlyRepayment(schnell, schnell.restAmount)
T.ok(schnell.paidOff, "sofort getilgt")
Stub.nextMonth(1)
T.eq(B.farms[2].score, 51, "Sofort-Tilgung: kein Schub, auch kein Punkt fuer die Sondertilgung")
T.eq(B.farms[2].getilgt, 0, "zaehlt nicht als sauber getilgt")
-- Rate aus dem Minus bezahlt: kein Punkt
local knapp = Bank.kredit(2, 30000, 24)
Bank.setzeKonto(2, 100)
Stub.nextMonth(1)
T.ok(f2.money < 0, "Hof 2 ist nach dem Einzug im Minus")
T.eq(B.farms[2].score, 51, "Rate aus dem Minus: kein Punkt")
T.eq(B.farms[2].kredite[knapp.id].raten, 1, "die Rate zaehlt aber als gezahlt")
-- grosser Kredit: +10; kleiner Kredit: nichts
reloadMod{}
Stub.start()
B, mgr = HWBank, Bank.mgr()
HW.settings.setOn("B4", false)
local grossK, kleinK = Bank.kredit(1, 120000, 6), Bank.kredit(2, 10000, 6)
Bank.setzeKonto(1, 500000)
Stub.nextMonth(6)
T.ok(grossK.paidOff and kleinK.paidOff, "beide Kredite nach 6 Raten getilgt")
T.eq(B.farms[1].score, 50 + 6 + 10, "120.000 mit 6 Raten getilgt: +6 Raten, +10 Tilgung")
T.eq(B.farms[2].score, 50 + 6, "10.000 getilgt: nur die Raten-Punkte")
-- B6 aus: Raten werden gezaehlt, der Score bleibt
HW.settings.setOn("B6", false)
local ohne = Bank.kredit(1, 50000, 6)
Stub.nextMonth(2)
T.eq(B.farms[1].score, 66, "B6 aus: Score unveraendert"); T.eq(B.farms[1].kredite[ohne.id].raten, 2, "Raten werden weiter gezaehlt")
-- getilgte Kredite verschwinden nach einem Jahr aus der Liste
Stub.nextMonth(13)
T.eq(B.farms[1].kredite[grossK.id], nil, "alter getilgter Kredit ist aus der Liste")

-- ------------------------------------------------------------------ B4 Festgeld
reloadMod{}
Stub.start()
B, R, mgr = HWBank, HWBankRegeln, Bank.mgr()
f1 = Bank.farm(1)
local function aktion(farmId, name, args) return HW.net.runAction("bank", name, args or {}, farmId, false, nil) end
T.ok(aktion(1, "festgeld_3"), "Festgeld 3 Monate angelegt")
st = B.farms[1]
T.eq(#st.festgeld, 1, "ein Festgeld"); T.eq(st.festgeld[1].betrag, 25000, "Mindestbetrag 25.000")
T.eq(st.festgeld[1].satz100, 150, "Satz fest: 1,0 % + 0,5 Punkte"); T.eq(st.festgeld[1].ende, 6, "faellig in Monat 6")
T.eq(f1.money, 75000, "Betrag vom Konto"); T.eq(f1.booked[#f1.booked].stat, "hwBankFestgeld", "eigene, neutrale Statistik")
T.eq(st.antwort, "hw_bank_antwort_fg_ja", "Antwort der Bank")
tax = g_currentMission.RedTape.TaxSystem:statement(1)
T.eq(tax.totalExpenses, 0, "Festgeld anlegen ist keine Ausgabe"); T.eq(tax.totalTaxableIncome, 0, "und keine Einnahme")
T.ok(not T.logHas("Uncategorised"), "kein Uncategorised bei RedTape")
aktion(1, "festgeld_neu", { betrag = 1000, laufzeit = 12 }); T.eq(st.antwort, "hw_bank_antwort_fg_min", "unter dem Mindestbetrag")
aktion(1, "festgeld_neu", { betrag = 30000, laufzeit = 5 }); T.eq(st.antwort, "hw_bank_antwort_fg_laufzeit", "Laufzeit 5 gibt es nicht")
aktion(1, "festgeld_neu", { betrag = 90000, laufzeit = 12 }); T.eq(st.antwort, "hw_bank_antwort_fg_geld", "mehr als auf dem Konto")
T.eq(#st.festgeld, 1, "nichts davon wurde angelegt"); T.eq(f1.money, 75000, "nichts gebucht")
HW.settings.setOn("B4", false)
aktion(1, "festgeld_12"); T.eq(st.antwort, "hw_bank_antwort_aus", "B4 aus: kein neues Festgeld")
HW.settings.setOn("B4", true)
-- Laufzeit, Auto-Verlaengerung
mgr.rateModel.currentRate = 4.5
Stub.nextMonth(2)
T.eq(#st.festgeld, 1, "vor der Faelligkeit passiert nichts")
local konto = f1.money
Stub.nextMonth(1)
local zins3 = R.festgeldZins(25000, 1.5, 3)
T.eq(zins3, 93, "Zins fuer 3 Monate")
T.eq(#st.festgeld, 1, "faellig: automatisch verlaengert"); T.eq(st.festgeld[1].start, 6, "neuer Start"); T.eq(st.festgeld[1].ende, 9, "neues Ende")
T.eq(st.festgeld[1].satz100, 250, "neuer Satz nach dem jetzigen Bankzins (4,5 - 2,5 + 0,5)")
T.eq(f1.money, konto + zins3 + st.zinsHaben, "Zinsen aufs Konto (plus der normale Guthabenzins)")
-- Jahresplanung: auslaufen lassen
T.ok(HW.plan.set(1, "bank_festgeld", "auslaufen"), "Jahresplanung: Festgeld auslaufen lassen")
T.ok(Bank.zeile(B.zeilenKonto(1), "hw_bank_row_festgeld_auslaufen") ~= nil, "Anzeige: wird ausgezahlt")
Stub.nextMonth(2)
konto = f1.money
Stub.nextMonth(1)
T.eq(#st.festgeld, 0, "ausgelaufen: ausgezahlt")
T.eq(f1.money, konto + 25000 + R.festgeldZins(25000, 2.5, 3) + st.zinsHaben, "Betrag und Zinsen zurueck")
HW.plan.set(1, "bank_festgeld", "verlaengern")
-- vorzeitig aufloesen: kostet nur den Zins
aktion(1, "festgeld_6"); aktion(1, "festgeld_12")
T.eq(#st.festgeld, 2, "zwei Festgelder"); T.eq(B.festgeldSumme(st), 50000, "Summe 50.000")
konto = f1.money
aktion(1, "festgeld_aufloesen")
T.eq(#st.festgeld, 1, "das juengste ist aufgeloest"); T.eq(st.festgeld[1].laufzeit, 6, "das aeltere bleibt")
T.eq(f1.money, konto + 25000, "Betrag zurueck, kein Zins"); T.eq(st.antwort, "hw_bank_antwort_fg_aufgeloest", "Antwort")
aktion(1, "festgeld_aufloesen", { id = 99 }); T.eq(st.antwort, "hw_bank_antwort_fg_keins", "unbekannte Nummer")
-- B4 abgeschaltet: laufendes Festgeld laeuft aus, wird nicht verlaengert
HW.settings.setOn("B4", false)
Stub.nextMonth(6)
T.eq(#st.festgeld, 0, "B4 aus: laufendes Festgeld wird bei Faelligkeit ausgezahlt")
HW.settings.setOn("B4", true)

-- ------------------------------------------------------------------ Speichern und Laden
aktion(1, "festgeld_12")
st.score, st.scoreJahr, st.scorePlus, st.getilgt = 77, 1, 4, 2
st.dispo = { bewilligt = true, rahmen = 42000, seit = 12, sperrBis = 0 }
st.mahn = { stufe = 2, minusMonate = 3 }
st.sperre, st.minusGesehen = true, true
st.kredite[7] = { betrag = 80000, raten = 5, restD = 55, start = 10, fz = true, uid = "veh-123", name = "Traktor X", bis = 0, fertig = false, fertigMonat = 0 }
local erwartet = { einnahmen = st.einnahmen[HW.month() - 1], netto = st.netto[HW.month()], fgEnde = st.festgeld[1].ende, schnitt = st.schnitt, monate = st.monate }
Stub.save()
T.ok(VFS["save/savegame9/hofwirtschaft.xml"] ~= nil, "Spielstanddatei geschrieben")
T.eq(VFS["save/savegame9/hofwirtschaft.xml"]["hofwirtschaft.bank#version"], 2, "Abschnittsversion 2 (Akte der neuen Bonitaet)")
local monatVorher = HW.month()
reloadMod{ keepFiles = true }
g_currentMission.environment.currentPeriod = ((monatVorher - 3) % 12) + 1
g_currentMission.environment.currentYear = math.floor((monatVorher - 3) / 12) + 1
Stub.start()
B = HWBank
T.eq(HW.month(), monatVorher, "gleicher Monat nach dem Laden")
T.eq(HW.state(), "normal", "Laden ohne Schutzschicht")
st = B.farms[1]
T.ok(st ~= nil, "Hof 1 geladen")
T.eq(st.score, 77, "Score"); T.eq(st.scoreJahr, 1, "Score-Jahr"); T.eq(st.scorePlus, 4, "Raten-Punkte des Jahres"); T.eq(st.getilgt, 2, "getilgte Kredite")
T.ok(st.dispo.bewilligt, "Dispo bewilligt"); T.eq(st.dispo.rahmen, 42000, "Dispo-Rahmen"); T.eq(st.dispo.seit, 12, "Dispo seit")
T.eq(st.mahn.stufe, 2, "Mahnstufe"); T.eq(st.mahn.minusMonate, 3, "Monate im Minus"); T.ok(st.sperre, "Kreditsperre"); T.ok(st.minusGesehen, "G10-Merker")
T.eq(#st.festgeld, 1, "Festgeld"); T.eq(st.festgeld[1].betrag, 25000, "Betrag"); T.eq(st.festgeld[1].ende, erwartet.fgEnde, "Ende"); T.eq(st.festgeld[1].satz100, 350, "Satz (bei 4,5 % Bankzins angelegt: 2,0 + 1,5)")
T.eq(st.einnahmen[monatVorher - 1], erwartet.einnahmen, "Einnahmen-Reihe"); T.eq(st.netto[monatVorher], erwartet.netto, "Netto-Reihe")
T.eq(st.schnitt, erwartet.schnitt, "Schnitt"); T.eq(st.monate, erwartet.monate, "Monate")
T.eq(st.antwort, "hw_bank_antwort_fg_ja", "letzte Antwort")
-- reconcile: BankCredits Datei kam hier aus einem "aelteren Backup" (leer) -> Markierung ohne Kredit wird aufgeloest
T.eq(st.kredite[7], nil, "Kredit 7 fehlt bei BankCredit: Eintrag entfernt")
T.ok(T.logHas("reconcile: Hof 1, Kredit 7 steht bei Hofwirtschaft, fehlt aber bei BankCredit"), "Aufloesung steht im Log")
-- umgekehrt: Kredit bei BankCredit ohne Eintrag
local fremd = Bank.kredit(1, 60000, 60)
fremd.restDuration = 50
HW.call("bank", "reconcile", HW.ctx("bank"))
T.eq(st.kredite[fremd.id].raten, 10, "Kredit ohne Eintrag: aufgenommen, bisherige Raten zaehlen"); T.eq(st.kredite[fremd.id].fz, false, "als Hofkredit")
T.ok(T.logHas("von BankCredit neu aufgenommen"), "steht im Log")
-- Fahrzeug-Kennung ohne Fahrzeug
st.kredite[fremd.id].fz, st.kredite[fremd.id].uid = true, "veh-weg"
HW.call("bank", "reconcile", HW.ctx("bank"))
T.eq(st.kredite[fremd.id].fz, true, "leere Fahrzeugliste (noch nicht geladen?): nichts wird aufgeloest")
g_currentMission.vehicleSystem.vehicles = { { uniqueId = "veh-anderes" } }
HW.call("bank", "reconcile", HW.ctx("bank"))
T.eq(st.kredite[fremd.id].fz, false, "Fahrzeug fehlt: laeuft als normaler Kredit weiter"); T.eq(st.kredite[fremd.id].uid, nil, "Kennung entfernt")
st.kredite[fremd.id].fz, st.kredite[fremd.id].uid = true, "veh-da"
g_currentMission.vehicleSystem.vehicles = { { uniqueId = "veh-da" } }
HW.call("bank", "reconcile", HW.ctx("bank"))
T.eq(st.kredite[fremd.id].fz, true, "Fahrzeug vorhanden: Markierung bleibt")

-- kaputte Werte im Abschnitt: defensiv gelesen, kein Absturz, keine Schutzschicht
local datei = VFS["save/savegame9/hofwirtschaft.xml"]
datei["hofwirtschaft.bank.hof(0)#score"] = 999
datei["hofwirtschaft.bank.hof(0).mahn#stufe"] = 17
datei["hofwirtschaft.bank.hof(0)#schnitt"] = nil
reloadMod{ keepFiles = true }
Stub.start()
T.eq(HW.state(), "normal", "kaputte Werte: Zustand bleibt normal")
T.eq(HWBank.farms[1].score, 100, "Score auf 0..100 begrenzt"); T.eq(HWBank.farms[1].mahn.stufe, 3, "Mahnstufe auf 0..3 begrenzt")
T.eq(HWBank.farms[1].schnitt, 0, "fehlendes Feld bekommt den Startwert")

-- ------------------------------------------------------------------ ausgelassene Monate: nur Historie, keine Buchung
reloadMod{}
Stub.start()
B = HWBank
Stub.nextMonth(1)
local geld = Bank.farm(1).money
Stub.skipMonths(3)
Stub.nextMonth(1)
T.ok(T.logHas("onBankMonth holt 3 ausgelassene Monate nach"), "Kern holt nach")
T.eq(B.farms[1].einnahmen[7], 0, "nachgeholte Monate stehen in der Historie")
T.eq(Bank.farm(1).money, geld + B.farms[1].zinsHaben, "gebucht wird nur der aktuelle Monat")
