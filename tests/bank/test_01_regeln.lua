-- Bank: reine Rechenlogik (BankRegeln.lua) - ohne Spiel, ohne BankCredit
reloadMod{}
local R = HWBankRegeln
T.ok(type(R) == "table", "HWBankRegeln geladen")

-- ------------------------------------------------------------------ Grundrechnung
T.near(R.annuitaet(120000, 0, 120), 1000, "Annuitaet ohne Zins")
T.ok(math.abs(R.annuitaet(50000, 3.5, 60) - 909.59) < 0.01, "Annuitaet 50.000 / 3,5 % / 60 Monate = 909,59")
T.eq(R.round(2.5), 3, "runden"); T.eq(R.clamp(5, 0, 3), 3, "begrenzen")

-- ------------------------------------------------------------------ B1 Obergrenze je Hof
T.eq(R.hofGrenze(5000000, 100, 16000000), 5000000, "B1: ganzer Bankrahmen fuer einen Hof")
T.eq(R.hofGrenze(5000000, 25, 16000000), 1250000, "B1: 25 % wie BankCredit")
T.eq(R.hofGrenze(100000000, 100, 16000000), 16000000, "B1: Float32-Grenze 16 Mio. haelt")
T.eq(R.hofGrenze(100000000, 100, 0), 100000000, "B1: hofMax 0 = keine harte Grenze")
T.ok(R.FLOAT32_SICHER < 16777216, "Float32: ganze Euro sind bis 16.777.216 genau")

-- ------------------------------------------------------------------ Einkommens-Schnitt
local e = { [10] = 12000, [11] = 0, [12] = 6000 }
local schnitt, n = R.einkommenSchnitt(e, 13, 12)
T.eq(schnitt, 6000, "Schnitt ueber die bekannten Monate"); T.eq(n, 3, "3 bekannte Monate")
schnitt, n = R.einkommenSchnitt({}, 13, 12); T.eq(schnitt, 0, "ohne Historie 0"); T.eq(n, 0, "0 Monate")
schnitt, n = R.einkommenSchnitt(e, 13, 2); T.eq(schnitt, 3000, "Fenster 2: nur Monat 11 und 12"); T.eq(n, 2, "2 Monate")
schnitt = R.einkommenSchnitt({ [12] = 999999 }, 12, 12); T.eq(schnitt, 0, "der laufende Monat zaehlt nicht mit")

-- ------------------------------------------------------------------ B3 Sollzins
local zins, ueber = R.sollzins(6000, 10000, 25, 25)
T.eq(zins, 125, "6.000 im geduldeten Ueberzug zu 25 % = 125 im Monat"); T.eq(ueber, 0, "nichts ueber der Grenze")
zins, ueber = R.sollzins(15000, 10000, 25, 37)
T.eq(zins, 363, "10.000 zu 25 % + 5.000 zu 37 % = 362,5 -> 363"); T.eq(ueber, 5000, "5.000 ueber der Grenze")
zins = R.sollzins(40000, 60000, 8.5, 25); T.eq(zins, 283, "bewilligter Dispo: 40.000 zu 8,5 %")
T.eq(R.sollzins(0, 10000, 25, 25), 0, "kein Minus, kein Zins")
T.eq(R.sollzins(10, 10000, 25, 25), 1, "mindestens 1 Euro")

-- ------------------------------------------------------------------ B4 Guthabenzins und Festgeld
T.near(R.guthabenSatz(3.5, 2.5), 1.0, "Guthabensatz = Basiszins - Abschlag")
T.eq(R.guthabenSatz(1.25, 2.5), 0, "nie negativ")
local z, basis = R.guthabenzins(300000, 100000, 1.0)
T.eq(z, 166, "200.000 netto zu 1 % = 166 im Monat"); T.eq(basis, 200000, "Basis = Guthaben - Restschuld")
T.eq(R.guthabenzins(100000, 100000, 1.0), 0, "Schulden = Guthaben: 0")
T.eq(R.guthabenzins(100000, 250000, 1.0), 0, "Schulden > Guthaben: 0")
T.eq(R.guthabenzins(-5000, 0, 1.0), 0, "Minus: 0")
T.eq(R.guthabenzins(100000, 0, 0), 0, "Satz 0: 0")
local bonus = { [3] = 0.5, [6] = 1.0, [12] = 1.5 }
T.near(R.festgeldSatz(3.5, 2.5, 3, bonus), 1.5, "Festgeld 3 Monate: +0,5")
T.near(R.festgeldSatz(3.5, 2.5, 6, bonus), 2.0, "Festgeld 6 Monate: +1,0")
T.near(R.festgeldSatz(3.5, 2.5, 12, bonus), 2.5, "Festgeld 12 Monate: +1,5")
T.near(R.festgeldSatz(1.25, 2.5, 12, bonus), 1.5, "Tiefzins: nur der Laufzeit-Bonus")
T.eq(R.festgeldSatz(3.5, 2.5, 5, bonus), nil, "Laufzeit 5 gibt es nicht")
T.eq(R.festgeldZins(100000, 2.5, 12), 2500, "100.000 zu 2,5 % ueber 12 Monate")
T.eq(R.festgeldZins(25000, 1.5, 3), 93, "25.000 zu 1,5 % ueber 3 Monate")
T.eq(R.festgeldZins(25000, 1.5, 0), 0, "0 Monate: kein Zins")

-- ------------------------------------------------------------------ B12 Ampel
local zeilen = { { monat = 11, betrag = -5000 }, { monat = 12, betrag = -5000 }, { monat = 13, betrag = -5000 },
    { monat = 14, betrag = -99999 }, { monat = 12, betrag = 2000 }, { monat = 12, betrag = 0 }, { monat = 12 } }
local farbe, rest, ab, zu = R.ampel(100000, zeilen, 11, 13, 33)
T.eq(farbe, "gruen", "genug Geld: gruen"); T.eq(rest, 87000, "Rest nach 3 Monaten")
T.eq(ab, 15000, "Abfluss 3 Monate (Monat 14 zaehlt nicht)"); T.eq(zu, 2000, "Zufluss")
farbe, rest = R.ampel(15000, zeilen, 11, 13, 33); T.eq(farbe, "gelb", "Rest kleiner als das Polster: gelb"); T.eq(rest, 2000, "Rest 2.000")
farbe, rest = R.ampel(10000, zeilen, 11, 13, 33); T.eq(farbe, "rot", "reicht nicht: rot"); T.eq(rest, -3000, "es fehlen 3.000")
farbe = R.ampel(0, {}, 11, 13, 33); T.eq(farbe, "gruen", "nichts faellig, Konto 0: gruen")
farbe = R.ampel(-100, {}, 11, 13, 33); T.eq(farbe, "rot", "Konto im Minus: rot")
T.eq(R.faelligSumme(zeilen, 11, 11), -5000, "diesen Monat faellig")
T.eq(R.faelligSumme(zeilen, 11, 13), -13000, "naechste 3 Monate")
