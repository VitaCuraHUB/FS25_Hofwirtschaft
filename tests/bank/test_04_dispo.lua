-- Bank: geduldeter Ueberzug, Sollzins, Mahnleiter (B3/B7), Dispo auf Antrag - nach Alex' Vorgabe:
-- kein automatischer Dispo; Minus bis ca. 10.000 zu 25 % geduldet; echter Dispo nur auf Antrag.
local B, R, mgr, f1, st, c1
local function setup(o)
    reloadMod(o or {})
    Stub.start()
    B, R, mgr, f1 = HWBank, HWBankRegeln, Bank.mgr(), Bank.farm(1)
    c1 = Stub.newConnection(1, false)
    HW.settings.setOn("B4", false)      -- ohne Guthabenzins, damit die Zahlen ueberschaubar bleiben
    Bank.ohneEinfuehrung()
    Stub.nextMonth(1)
    st = B.farms[1]
end
local function aktion(farmId, name, args) return HW.net.runAction("bank", name, args or {}, farmId, false, nil) end
local function letzte(conn) local w = Bank.wichtig(conn); return w[#w] end

-- ------------------------------------------------------------------ geduldeter Ueberzug: 25 %, keine Mahnung
setup()
T.eq(st.dispo.bewilligt, false, "kein automatischer Dispo")
T.eq(B.grenze(st), 10000, "geduldeter Ueberzug 10.000")
Bank.setzeKonto(1, -6000)
Stub.nextMonth(1)
T.eq(st.zinsSoll, 125, "6.000 Minus zu 25 % = 125 im Monat")
T.eq(f1.money, -6125, "Sollzins gebucht"); T.eq(f1.booked[#f1.booked].stat, "bankLoanInterest", "als Bank-Zins (bei RedTape absetzbar)")
T.eq(st.mahn.stufe, 0, "innerhalb der Grenze: keine Mahnung"); T.eq(#Bank.wichtig(c1), 0, "keine Einblendung")
T.ok(st.minusGesehen, "G10-Merker gesetzt"); T.ok(T.logHas("G10: Hof 1 hat am Monatswechsel einen negativen Kontostand"), "G10 steht im Log")
local zeile = Bank.zeile(B.zeilenKonto(1), "hw_bank_row_ueberzug")
T.eq(zeile.a, 10000, "Anzeige: geduldet bis 10.000"); T.eq(zeile.b, "25,00", "Anzeige: 25 %")
T.eq(Bank.zeile(B.zeilenKonto(1), "hw_bank_row_sollzins").a, 125, "Anzeige: Zins des letzten Monats")
-- Warnung ab 80 % der Grenze
Bank.setzeKonto(1, -8500)
Stub.nextMonth(1)
T.ok(st.warn, "nahe an der Grenze: Warnung"); T.eq(st.mahn.stufe, 0, "noch keine Mahnung")
T.ok(Bank.zeile(B.zeilenLiquiditaet(1), "hw_bank_row_achtung_grenze") ~= nil, "Achtung-Zeile in der Uebersicht")
-- Konto ausgeglichen
Bank.setzeKonto(1, 5000)
Stub.nextMonth(1)
T.eq(st.zinsSoll, 0, "Konto im Plus: kein Sollzins"); T.eq(st.mahn.minusMonate, 0, "Zaehler zurueck"); T.ok(not st.warn, "Warnung weg")
-- Preisniveau: die Grenze waechst mit
HW.setIndex("btr", 1.2)
T.eq(B.grenze(st), 12000, "geduldeter Ueberzug waechst mit dem Preisniveau")
HW.setIndex("btr", 1.0)

-- ------------------------------------------------------------------ Mahnleiter ueber der Grenze
setup()
Bank.setzeKonto(1, -15000)
Stub.nextMonth(1)
T.eq(st.mahn.stufe, 1, "Monat 1 ueber der Grenze: Erinnerung"); T.eq(letzte(c1), "hw_bank_msg_mahn_1", "Einblendung Erinnerung")
T.eq(st.zinsSoll, 313, "10.000 und 5.000 zu 25 % (noch kein Verzugszins)")
T.eq(st.ueber, 5000, "5.000 ueber der Grenze"); T.eq(st.score, 50, "Erinnerung kostet keine Punkte")
T.eq(Bank.zeile(B.zeilenLiquiditaet(1), "hw_bank_row_achtung_mahn_1").a, 5000, "Achtung-Zeile nennt den Betrag zum Ausgleichen")
Bank.setzeKonto(1, -15000)
local buchungen = #f1.booked
Stub.nextMonth(1)
T.eq(st.mahn.stufe, 2, "Monat 2: Mahnung"); T.eq(letzte(c1), "hw_bank_msg_mahn_2", "Einblendung Mahnung")
T.eq(f1.booked[buchungen + 1].amount, -250, "Mahngebuehr 250"); T.eq(f1.booked[buchungen + 2].amount, -363, "Sollzins mit 12 Punkten Verzugszins auf den Ueberzug")
T.eq(st.score, 40, "Mahnstufe 2: Score -10"); T.ok(not st.sperre, "noch keine Sperre")
T.ok(not mgr.loanService:canDisburse(1, 20000, 1, 60).ok, "Stufe 2: ab 0.3.99 kein neues Geschaeft, solange die Mahnung offen ist")
Bank.setzeKonto(1, -15000)
Stub.nextMonth(1)
T.eq(st.mahn.stufe, 2, "Monat 3: bleibt Stufe 2 (Sperre erst nach mehr als 3 Monaten im Minus)"); T.eq(st.score, 40, "Score-Abzug nur einmal")
Bank.setzeKonto(1, -15000)
Stub.nextMonth(1)
T.eq(st.mahn.stufe, 3, "Monat 4: Stufe 3"); T.ok(st.sperre, "Kreditsperre"); T.eq(st.score, 15, "Mahnstufe 3: Score -25")
T.eq(letzte(c1), "hw_bank_msg_mahn_3", "Einblendung Kreditsperre")
local check = mgr.loanService:canDisburse(1, 20000, 1, 60)
T.ok(not check.ok and check.hw == "sperre", "Kreditsperre wirkt in BankCredits Zusage")
T.ok(Bank.zeile(B.zeilenLiquiditaet(1), "hw_bank_row_achtung_sperre") ~= nil, "Achtung-Zeile Sperre")
Bank.setzeKonto(1, -15000)
Stub.nextMonth(1)
T.eq(st.mahn.stufe, 3, "bleibt Stufe 3"); T.eq(st.score, 15, "kein weiterer Abzug")
-- Ausgleich setzt alles zurueck
Bank.setzeKonto(1, 200)
Stub.nextMonth(1)
T.eq(st.mahn.stufe, 0, "Konto im Plus: Stufe 0"); T.ok(not st.sperre, "Sperre aufgehoben"); T.eq(st.ueber, 0, "nichts mehr ueber der Grenze")
T.ok(mgr.loanService:canDisburse(1, 20000, 1, 60).ok, "Kredit wieder moeglich")
T.eq(st.score, 15, "der Score bleibt - er erholt sich nur durch gutes Zahlen")
-- Jahreszeilen (S10)
local rep = HW.report.collect(1, HW.yearOf())
local function repZeile(text) for _, z in ipairs(rep) do if z.text == text then return z end end end
T.ok(repZeile("hw_bank_rep_mahngebuehr").betrag <= -1000, "Jahreszeile Mahngebuehren"); T.ok(repZeile("hw_bank_rep_sollzins").betrag < 0, "Jahreszeile Sollzins")
T.eq(repZeile("hw_bank_rep_mahngebuehr").hw, true, "als 'durch Hofwirtschaft' gekennzeichnet")

-- Hof mit vollen Lagern und leerem Konto landet nicht in Stufe 3
setup()
Stub.inventory[1] = 40000
for _ = 1, 6 do
    Bank.setzeKonto(1, -15000)
    Stub.nextMonth(1)
end
T.eq(st.mahn.stufe, 2, "volle Lager: keine Stufe 3"); T.ok(not st.sperre, "keine Kreditsperre")
T.eq(letzte(c1), "hw_bank_msg_mahn_2_lager", "Einblendung nennt die Loesung: Ware verkaufen")
Stub.inventory[1] = 1000
Bank.setzeKonto(1, -15000)
Stub.nextMonth(1)
T.eq(st.mahn.stufe, 3, "Lager leer: jetzt Stufe 3")

-- Einfuehrungsphase: nur Hinweise, nichts wird gebucht
reloadMod{}
Stub.start()
B, f1 = HWBank, Bank.farm(1)
HW.settings.setOn("B4", false)
c1 = Stub.newConnection(1, false)
T.ok(HW.intro("B3") and HW.intro("B7"), "Einfuehrungsphase laeuft")
Bank.setzeKonto(1, -15000)
Stub.nextMonth(1)
st = B.farms[1]
T.eq(f1.money, -15000, "Einfuehrung: kein Sollzins, keine Gebuehr gebucht")
T.eq(st.zinsSoll, 313, "der Betrag wird nur gezeigt"); T.eq(st.mahn.stufe, 0, "keine Mahnstufe"); T.eq(#Bank.wichtig(c1), 0, "keine rote Einblendung")
T.ok(Bank.zeile(B.zeilenKonto(1), "hw_bank_row_sollzins_hinweis") ~= nil, "Hinweis-Zeile")
Bank.setzeKonto(1, 0)
Stub.nextMonth(2)
T.ok(not HW.intro("B3"), "Einfuehrung vorbei (3 Monate)")
Bank.setzeKonto(1, -15000)
Stub.nextMonth(1)
T.ok(f1.money < -15000, "danach wird wirklich gebucht"); T.eq(st.mahn.stufe, 1, "und die Leiter beginnt mit der Erinnerung")

-- B3 und B7 aus
setup()
HW.settings.setOn("B3", false); HW.settings.setOn("B7", false)
Bank.setzeKonto(1, -50000)
Stub.nextMonth(2)
T.eq(f1.money, -50000, "B3/B7 aus: nichts gebucht"); T.eq(st.mahn.stufe, 0, "keine Mahnstufe")
-- nur B7 aus: Zins ja, Mahnung nein
setup()
HW.settings.setOn("B7", false)
Bank.setzeKonto(1, -15000)
Stub.nextMonth(1)
T.eq(f1.money, -15313, "B7 aus: nur der Sollzins"); T.eq(st.mahn.stufe, 0, "keine Leiter")

-- Leitplanke: Mahngebuehren zaehlen in den Jahresdeckel der Bussgelder
setup()
HW.settings.set("core", "bussgeldJahrMax", 300)
Bank.setzeKonto(1, -15000); Stub.nextMonth(1)
Bank.setzeKonto(1, -15000); Stub.nextMonth(1)
Bank.setzeKonto(1, -15000)
local n = #f1.booked
Stub.nextMonth(1)
T.eq(f1.booked[n + 1].amount, -50, "Jahresdeckel: von der zweiten Mahngebuehr gehen nur noch 50")

-- ------------------------------------------------------------------ Dispo auf Antrag
setup()
T.ok(aktion(1, "dispo_antrag"), "Antrag angenommen")
T.eq(st.antwort, "hw_bank_antwort_dispo_historie", "neuer Hof: die Bank kennt ihn noch nicht lange genug")
T.ok(not st.dispo.bewilligt, "abgelehnt"); T.eq(st.dispo.sperrBis, HW.month() + 3, "Sperrfrist 3 Monate")
aktion(1, "dispo_antrag")
T.eq(st.antwort, "hw_bank_antwort_dispo_sperrfrist", "zweiter Antrag in der Sperrfrist")
T.eq(st.dispo.sperrBis, HW.month() + 3, "die Sperrfrist verlaengert sich dadurch nicht")
T.eq(Bank.zeile(B.zeilenKonto(1), "hw_bank_row_dispo_sperrfrist").a, "3", "Anzeige: in 3 Monaten wieder")
-- sechs Monate mit regelmaessigen Einnahmen
Bank.monate(6, 1, 20000)
T.eq(st.schnitt, 20000, "Schnitt seit dem ersten Umsatz: 6 x 20.000"); T.eq(st.monate, 6, "6 Monate Historie")
aktion(1, "dispo_antrag")
T.eq(st.antwort, "hw_bank_antwort_dispo_ja", "regelmaessige Umsaetze, Hof steht besser da: bewilligt")
T.ok(st.dispo.bewilligt, "Dispo bewilligt"); T.eq(st.dispo.rahmen, 30000, "Startrahmen = Monatseinnahmen x 1,5")
T.eq(B.grenze(st), 30000, "die Grenze ist jetzt der Dispo")
zeile = Bank.zeile(B.zeilenKonto(1), "hw_bank_row_dispo")
T.eq(zeile.a, 30000, "Anzeige: Rahmen"); T.eq(zeile.b, "8,50", "Anzeige: Zins = Bankzins 3,5 + 5")
aktion(1, "dispo_antrag"); T.eq(st.antwort, "hw_bank_antwort_dispo_schon", "zweiter Antrag: schon bewilligt")
-- waechst mit der Wirtschaft des Hofs
Bank.monate(3, 1, 60000)
T.ok(st.dispo.rahmen > 30000, "mehr Einnahmen: der Rahmen waechst von selbst")
T.eq(st.dispo.rahmen, R.dispoRahmen(st.schnitt, 1.5, 10000, 250000), "Rahmen folgt dem Schnitt")
-- im Dispo: guenstiger Zins, keine Mahnung
local rahmen = st.dispo.rahmen
Bank.setzeKonto(1, -20000)
n = #f1.booked
Stub.nextMonth(1)
T.eq(f1.booked[n + 1].amount, -142, "20.000 im Dispo zu 8,5 % = 142 im Monat (statt 417 zu 25 %)")
T.eq(st.mahn.stufe, 0, "im Dispo-Rahmen: keine Mahnung")
-- schrumpft hoechstens 10 % je Monat
Bank.setzeKonto(1, 1000)
Stub.nextMonth(1)
local alt = st.dispo.rahmen
Bank.monate(1, 1, 0)
T.ok(st.dispo.rahmen < alt, "weniger Einnahmen: der Rahmen sinkt")
T.ok(st.dispo.rahmen >= math.floor(alt * 0.9 / 1000 + 0.5) * 1000, "aber hoechstens um 10 % im Monat")
-- Mahnstufe 3 entzieht den Dispo
for _ = 1, 4 do
    Bank.setzeKonto(1, -400000)
    Stub.nextMonth(1)
end
T.eq(st.mahn.stufe, 3, "weit ueber dem Dispo: Stufe 3"); T.ok(not st.dispo.bewilligt, "Dispo entzogen")
T.eq(B.grenze(st), 10000, "es gilt wieder der geduldete Ueberzug"); T.ok(T.logHas("Dispo entzogen"), "steht im Log")
Bank.setzeKonto(1, 5000); Stub.nextMonth(1)
aktion(1, "dispo_antrag")
T.eq(st.antwort, "hw_bank_antwort_dispo_sperrfrist", "nach dem Entzug gilt die Sperrfrist")

-- abgelehnt: unregelmaessige Umsaetze / Entwicklung nach unten / offene Mahnung
setup()
Bank.monate(1, 1, 90000); Stub.nextMonth(5)
aktion(1, "dispo_antrag")
T.eq(st.antwort, "hw_bank_antwort_dispo_umsatz", "ein grosser Verkauf in 6 Monaten: zu unregelmaessig")
setup()
Bank.monate(6, 1, 20000)
for m = HW.month() - 12, HW.month() - 7 do st.einnahmen[m] = 50000 end     -- das Halbjahr davor war viel besser
st.netto[HW.month() - 6] = 900000                                           -- und der Hof stand besser da
aktion(1, "dispo_antrag")
T.eq(st.antwort, "hw_bank_antwort_dispo_entwicklung", "Entwicklung nach unten: abgelehnt")
setup()
Bank.monate(6, 1, 20000)
st.mahn.stufe = 1
aktion(1, "dispo_antrag")
T.eq(st.antwort, "hw_bank_antwort_dispo_mahnung", "offene Mahnung: abgelehnt")
HW.settings.setOn("B3", false)
aktion(1, "dispo_antrag"); T.eq(st.antwort, "hw_bank_antwort_aus", "B3 aus: kein Antrag")

-- ------------------------------------------------------------------ Aktionen: Rechte und G10-Test
setup()
T.ok(not HW.net.runAction("bank", "dispo_antrag", {}, 0, false, nil), "Hof 0 (Zuschauer): abgelehnt")
T.ok(not HW.net.runAction("bank", "gibtsnicht", {}, 1, false, nil), "unbekannte Aktion: abgelehnt")
T.ok(not HW.net.runAction("bank", "test", { "g10" }, 1, false, nil), "Test-Aktion ohne Admin-Recht: abgelehnt")
local geld = f1.money
local ok, text = HW.call("bank", "onAction", 1, "test", { "g10" }, true)
T.ok(ok and string.find(text, "Konto KANN negativ werden", 1, true) ~= nil, "G10-Test: Ergebnis in Worten")
T.eq(f1.money, geld, "G10-Test bucht alles zurueck"); T.ok(T.logHas("G10: vorher"), "G10-Test steht im Log")
ok, text = HW.call("bank", "onAction", 1, "test", { "status" }, true)
T.ok(ok and string.find(text, "Score 50", 1, true) ~= nil, "Status-Zeile fuer den Admin")
