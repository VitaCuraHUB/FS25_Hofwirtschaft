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

-- ------------------------------------------------------------------ B6 Score
local P = { gut = 70, sehrGut = 85, schwach = 30, rahmenGut = 15, rahmenSehrGut = 30, rahmenSchwach = 25,
    zinsGut = 0.5, zinsSehrGut = 1.0, zinsSchwach = 1.0, stufenlos = false }
T.eq(R.scoreKlasse(50, P), "mittel", "Start 50 = mittel")
T.eq(R.scoreKlasse(70, P), "gut", "ab 70 gut"); T.eq(R.scoreKlasse(69, P), "mittel", "69 noch mittel")
T.eq(R.scoreKlasse(85, P), "sehrgut", "ab 85 sehr gut")
T.eq(R.scoreKlasse(29, P), "schwach", "unter 30 schwach"); T.eq(R.scoreKlasse(30, P), "mittel", "30 ist mittel")
T.eq(R.scoreZinsDelta(50, P), 0, "Zins: mittel ohne Wirkung")
T.eq(R.scoreZinsDelta(70, P), -0.5, "Zins: gut -0,5"); T.eq(R.scoreZinsDelta(90, P), -1.0, "Zins: sehr gut -1,0")
T.eq(R.scoreZinsDelta(10, P), 1.0, "Zins: schwach +1,0")
-- Rahmen in Klassen (Bauplan)
T.near(R.scoreRahmenFaktor(50, P), 1.0, "Klassen: 50 -> 1,00")
T.near(R.scoreRahmenFaktor(69, P), 1.0, "Klassen: 69 -> 1,00")
T.near(R.scoreRahmenFaktor(70, P), 1.15, "Klassen: 70 -> +15 %")
T.near(R.scoreRahmenFaktor(85, P), 1.30, "Klassen: 85 -> +30 %")
T.near(R.scoreRahmenFaktor(29, P), 0.75, "Klassen: 29 -> -25 %")
-- Rahmen stufenlos: gleiche Stuetzpunkte, dazwischen gerade
P.stufenlos = true
T.near(R.scoreRahmenFaktor(50, P), 1.0, "stufenlos: 50 -> 1,00")
T.near(R.scoreRahmenFaktor(70, P), 1.15, "stufenlos: 70 -> +15 % (wie Klassen)")
T.near(R.scoreRahmenFaktor(85, P), 1.30, "stufenlos: 85 -> +30 % (wie Klassen)")
T.near(R.scoreRahmenFaktor(100, P), 1.30, "stufenlos: Deckel +30 %")
T.near(R.scoreRahmenFaktor(30, P), 0.75, "stufenlos: 30 -> -25 %")
T.near(R.scoreRahmenFaktor(0, P), 0.75, "stufenlos: Boden -25 %")
T.near(R.scoreRahmenFaktor(60, P), 1.075, "stufenlos: 60 -> +7,5 %")
T.near(R.scoreRahmenFaktor(40, P), 0.875, "stufenlos: 40 -> -12,5 %")
T.ok(R.scoreRahmenFaktor(55, P) > R.scoreRahmenFaktor(50, P), "stufenlos: jede Verbesserung hebt den Rahmen")
local vorher = 0
for s = 0, 100 do
    local f = R.scoreRahmenFaktor(s, P)
    T.ok(f >= vorher, "stufenlos: Faktor faellt nie mit steigendem Score (" .. s .. ")")
    vorher = f
end
-- Raten und Tilgung
T.eq(R.scoreRate(true, 0, 6), 1, "puenktliche Rate +1")
T.eq(R.scoreRate(true, 6, 6), 0, "hoechstens +6 im Jahr")
T.eq(R.scoreRate(false, 0, 6), 0, "Rate aus dem Minus bezahlt: kein Punkt")
local TP = { klein = 25000, gross = 100000, plusKlein = 5, plusGross = 10, minRaten = 6 }
T.eq(R.scoreTilgung(50000, 12, TP), 5, "Alex' Beispiel: 50.000 sauber getilgt -> +5")
T.eq(R.scoreTilgung(50000, 1, TP), 0, "aufnehmen und sofort tilgen: kein Schub")
T.eq(R.scoreTilgung(50000, 5, TP), 0, "5 Raten reichen nicht"); T.eq(R.scoreTilgung(50000, 6, TP), 5, "6 Raten reichen")
T.eq(R.scoreTilgung(200000, 24, TP), 10, "ab 100.000 -> +10")
T.eq(R.scoreTilgung(10000, 24, TP), 0, "Kleinkredit unter 25.000: kein Schub")
T.eq(R.scoreAendern(98, 10), 100, "Score hoechstens 100"); T.eq(R.scoreAendern(10, -25), 0, "Score mindestens 0")
local kl, fehlt = R.scoreNaechsterSchritt(67, P)
T.eq(kl, "gut", "naechster Schritt: gut"); T.eq(fehlt, 3, "noch 3 Punkte bis gut")
kl, fehlt = R.scoreNaechsterSchritt(80, P); T.eq(kl, "sehrgut", "danach sehr gut"); T.eq(fehlt, 5, "noch 5")
T.eq(R.scoreNaechsterSchritt(90, P), nil, "ganz oben: kein naechster Schritt")
kl, fehlt = R.scoreNaechsterSchritt(20, P); T.eq(kl, "mittel", "von schwach nach mittel"); T.eq(fehlt, 10, "noch 10")

-- ------------------------------------------------------------------ Einkommens-Schnitt
local e = { [10] = 12000, [11] = 0, [12] = 6000 }
local schnitt, n = R.einkommenSchnitt(e, 13, 12)
T.eq(schnitt, 6000, "Schnitt ueber die bekannten Monate"); T.eq(n, 3, "3 bekannte Monate")
schnitt, n = R.einkommenSchnitt({}, 13, 12); T.eq(schnitt, 0, "ohne Historie 0"); T.eq(n, 0, "0 Monate")
schnitt, n = R.einkommenSchnitt(e, 13, 2); T.eq(schnitt, 3000, "Fenster 2: nur Monat 11 und 12"); T.eq(n, 2, "2 Monate")
schnitt = R.einkommenSchnitt({ [12] = 999999 }, 12, 12); T.eq(schnitt, 0, "der laufende Monat zaehlt nicht mit")

-- ------------------------------------------------------------------ B9 Haushaltspruefung
local function hh(raten, rateNeu, schnitt, monate)
    return R.haushalt({ schnitt = schnitt, monate = monate, minMonate = 3, raten = raten, rateNeu = rateNeu, quote = 40 })
end
local ok, grund = hh(0, 4000, 10000, 12); T.ok(ok, "40 % genau: geht"); T.eq(grund, "ok", "Grund ok")
ok, grund = hh(0, 4001, 10000, 12); T.ok(not ok, "knapp darueber: abgelehnt"); T.eq(grund, "raten", "Grund raten")
ok = hh(3000, 1500, 10000, 12); T.ok(not ok, "Bestandsraten zaehlen mit (3.000 + 1.500 > 4.000)")
ok = hh(3000, 900, 10000, 12); T.ok(ok, "Bestand 3.000 + neu 900 passt")
ok, grund = hh(50000, 50000, 0, 2); T.ok(ok, "ohne Historie gilt nur die Sicherheiten-Grenze"); T.eq(grund, "ohne_historie", "Grund ohne_historie")
ok = hh(0, 100, 0, 6); T.ok(not ok, "mit Historie, aber ohne Einnahmen: abgelehnt")

-- ------------------------------------------------------------------ B3 Dispo-Antrag
local function antrag(o)
    local a = { monat = 20, einnahmen = {}, netto = {}, fenster = 6, minUmsatzMonate = 4, mahnStufe = 0, sperre = false,
        score = 50, minScore = 40, sperrBis = 0, bewilligt = false }
    for m = 8, 19 do a.einnahmen[m] = 10000 end
    a.netto[14], a.netto[20] = 50000, 60000
    for k, v in pairs(o or {}) do a[k] = v end
    return R.dispoAntrag(a)
end
ok, grund = antrag(); T.ok(ok, "regelmaessige Umsaetze, Hof steht besser da: bewilligt"); T.eq(grund, "ok", "Grund ok")
ok, grund = antrag({ bewilligt = true }); T.ok(not ok, "schon bewilligt"); T.eq(grund, "schon", "Grund schon")
ok, grund = antrag({ sperrBis = 22 }); T.eq(grund, "sperrfrist", "Sperrfrist nach Ablehnung")
ok, grund = antrag({ sperrBis = 20 }); T.ok(ok, "Sperrfrist vorbei")
ok, grund = antrag({ mahnStufe = 1 }); T.eq(grund, "mahnung", "offene Mahnung")
ok, grund = antrag({ sperre = true }); T.eq(grund, "mahnung", "Kreditsperre")
ok, grund = antrag({ score = 35 }); T.eq(grund, "mahnung", "schwache Zahlungshistorie")
local kurz = { [17] = 10000, [18] = 10000, [19] = 10000 }
ok, grund = antrag({ einnahmen = kurz }); T.eq(grund, "historie", "nur 3 Monate bekannt: Historie zu kurz")
ok, grund = antrag({ netto = { [20] = 60000 } }); T.eq(grund, "historie", "Nettostand von vor 6 Monaten fehlt")
local selten = {}
for m = 8, 19 do selten[m] = 0 end
selten[15], selten[19] = 40000, 40000
ok, grund = antrag({ einnahmen = selten }); T.eq(grund, "umsatz", "nur 2 von 6 Monaten mit Umsatz")
local saison = {}
for m = 8, 19 do saison[m] = 0 end
saison[14], saison[15], saison[17], saison[19] = 20000, 5000, 5000, 30000
ok, grund = antrag({ einnahmen = saison }); T.ok(ok, "4 von 6 Monaten mit Umsatz reichen (Saisongeschaeft)")
ok, grund = antrag({ netto = { [14] = 60000, [20] = 40000 } })
T.ok(ok, "Hof steht schlechter da, nimmt aber so viel ein wie im Halbjahr davor: bewilligt")
local fallend = {}
for m = 8, 13 do fallend[m] = 20000 end
for m = 14, 19 do fallend[m] = 5000 end
ok, grund = antrag({ einnahmen = fallend, netto = { [14] = 60000, [20] = 40000 } })
T.ok(not ok, "weniger Umsatz UND schlechter gestellt: abgelehnt"); T.eq(grund, "entwicklung", "Grund entwicklung")
ok = antrag({ einnahmen = fallend }); T.ok(ok, "weniger Umsatz, aber Hof steht besser da: bewilligt")

-- Rahmen
T.eq(R.dispoRahmen(20000, 1.5, 10000, 250000), 30000, "Rahmen = Monatseinnahmen mal 1,5")
T.eq(R.dispoRahmen(1000, 1.5, 10000, 250000), 10000, "Rahmen nie unter dem geduldeten Ueberzug")
T.eq(R.dispoRahmen(900000, 1.5, 10000, 250000), 250000, "Rahmen-Deckel")
T.eq(R.dispoRahmen(23456, 1.5, 10000, 250000), 35000, "auf volle 1.000 gerundet")
T.eq(R.dispoNeuBemessen(30000, 45000, 10, 10000), 45000, "waechst sofort")
T.eq(R.dispoNeuBemessen(30000, 10000, 10, 10000), 27000, "schrumpft hoechstens 10 % je Monat")
T.eq(R.dispoNeuBemessen(30000, 29000, 10, 10000), 29000, "kleiner Rueckgang wird ganz uebernommen")
T.eq(R.dispoNeuBemessen(10000, 2000, 10, 10000), 10000, "nie unter dem Minimum")

-- ------------------------------------------------------------------ B3 Sollzins
local zins, ueber = R.sollzins(6000, 10000, 25, 25)
T.eq(zins, 125, "6.000 im geduldeten Ueberzug zu 25 % = 125 im Monat"); T.eq(ueber, 0, "nichts ueber der Grenze")
zins, ueber = R.sollzins(15000, 10000, 25, 37)
T.eq(zins, 363, "10.000 zu 25 % + 5.000 zu 37 % = 362,5 -> 363"); T.eq(ueber, 5000, "5.000 ueber der Grenze")
zins = R.sollzins(40000, 60000, 8.5, 25); T.eq(zins, 283, "bewilligter Dispo: 40.000 zu 8,5 %")
T.eq(R.sollzins(0, 10000, 25, 25), 0, "kein Minus, kein Zins")
T.eq(R.sollzins(10, 10000, 25, 25), 1, "mindestens 1 Euro")

-- ------------------------------------------------------------------ B7 Mahnleiter
local function leiter(staende, grenze, lager, einf)
    local st, ereignisse = { stufe = 0, minusMonate = 0 }, {}
    for i, stand in ipairs(staende) do
        local ev
        st, ev = R.mahnSchritt(st, { stand = stand, grenze = grenze, lagerwert = lager or 0, einfuehrung = einf, warnAb = 80 })
        ereignisse[i] = ev
    end
    return st, table.concat(ereignisse, ",")
end
local st, evs = leiter({ 5000, 0, 100 }, 10000)
T.eq(evs, "ruhe,ruhe,ruhe", "Konto im Plus: Ruhe"); T.eq(st.stufe, 0, "Stufe 0")
st, evs = leiter({ -5000, -7999, -8000, -10000 }, 10000)
T.eq(evs, "im_rahmen,im_rahmen,warn,warn", "innerhalb der Grenze keine Mahnung, Warnung ab 80 %"); T.eq(st.stufe, 0, "Stufe bleibt 0")
st, evs = leiter({ -15000, -15000, -15000, -15000, -15000 }, 10000)
T.eq(evs, "stufe1,stufe2,stufe2,stufe3,stufe3_weiter", "Leiter: Erinnerung, Mahnung, Mahnung, Sperre (erst nach mehr als 3 Monaten im Minus)")
T.eq(st.stufe, 3, "Stufe 3")
st, evs = leiter({ -15000, -15000, -15000, -15000, 10 }, 10000)
T.eq(st.stufe, 0, "Konto ausgeglichen: Stufe zurueck auf 0"); T.ok(string.find(evs, ",frei$") ~= nil, "Ereignis frei")
T.eq(st.minusMonate, 0, "Zaehler zurueck")
st, evs = leiter({ -15000, -15000, -15000, -15000, -15000 }, 10000, 8000)
T.eq(st.stufe, 2, "volle Lager decken den Ueberzug: keine Stufe 3")
T.ok(string.find(evs, "stufe2_lager") ~= nil, "Ereignis stufe2_lager")
st, evs = leiter({ -15000, -15000, -15000, -15000 }, 10000, 4999)
T.eq(st.stufe, 3, "Lager deckt den Ueberzug nicht ganz: Stufe 3")
st, evs = leiter({ -15000, -9000, -9000, -15000 }, 10000)
T.eq(evs, "stufe1,warn,warn,stufe2", "zurueck in die Grenze: Stufe ruht, naechster Ueberzug steigt weiter")
st, evs = leiter({ -15000, -15000, -15000 }, 10000, 0, true)
T.eq(evs, "hinweis,hinweis,hinweis", "Einfuehrungsphase: nur Hinweise"); T.eq(st.stufe, 0, "keine Stufe in der Einfuehrung")
st, evs = leiter({ -5000, -5000, -5000, -5000, -15000, -15000 }, 10000)
T.eq(evs, "im_rahmen,im_rahmen,im_rahmen,im_rahmen,stufe1,stufe2", "lange im Rahmen, dann drueber: trotzdem erst Erinnerung")
st, evs = leiter({ -500 }, 0); T.eq(evs, "stufe1", "Grenze 0: jedes Minus ist drueber")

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
