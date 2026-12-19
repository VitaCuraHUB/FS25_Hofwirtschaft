-- btr: reine Rechenlogik (BtrCalc), ohne Spielzugriff
reloadMod{}
local C = BtrCalc

-- Hilfen
T.eq(C.rund(2.5), 3, "runden .5 auf"); T.eq(C.rund(-2.5), -3, "runden negativ"); T.eq(C.rund(2.4), 2, "runden ab")
T.eq(C.eur(12340), "12.340", "Euro mit Tausenderpunkt"); T.eq(C.eur(999), "999", "Euro klein"); T.eq(C.eur(-1234567), "-1.234.567", "Euro negativ")
T.eq(C.eur(1000000), "1.000.000", "Euro Million"); T.eq(C.dezimal(2), "2,0", "Dezimal mit Komma"); T.eq(C.zinsText(3.75), "3,75", "Zins mit Komma")

-- V2 Lohn
T.near(C.lohnFaktor(2.0, 1.0), 2.0, "Lohnfaktor ohne Inflation")
T.near(C.lohnFaktor(2.0, 1.02), 2.04, "Lohnfaktor mit Preisniveau")
local neu, extra = C.lohnMitFaktor(-100, 2.0)
T.near(neu, -200, "Lohn mal 2"); T.near(extra, -100, "Aufschlag")
T.eq(C.nebenkosten(1000, 20), 200, "Nebenkosten 20 %"); T.eq(C.nebenkosten(0, 20), 0, "keine Nebenkosten ohne Lohn"); T.eq(C.nebenkosten(-5, 20), 0, "kein negativer Lohn")
T.near(C.stunden(3000, 1500), 2, "Stunden"); T.eq(C.stunden(100, 0), 0, "Stunden ohne Grundlohn")
T.eq(C.lohnAmpel(2000, 10000), "gruen", "Ampel gruen"); T.eq(C.lohnAmpel(7000, 10000), "gelb", "Ampel gelb"); T.eq(C.lohnAmpel(10000, 10000), "rot", "Ampel rot")
T.eq(C.lohnAmpel(99999, 0), "gruen", "Ampel ohne Grenze")

-- V1 Praemie
local s = { maschPromille = 10, minBasis = 600, hagelHa = 15, tierProTier = 5, sfProKlasse = 8, sfMax = 5, huRabatt = 10,
    selbstbehaltBasis = 1000, selbstbehaltVoll = 500 }
local p = { flottenwert = 300000, hektar = 50, tiere = 20, sfKlasse = 0, huBonus = false, index = 1 }
local g, m, sa = C.jahrespraemie("basis", p, s)
T.eq(g, 3000, "Basis: 10 Promille von 300.000"); T.eq(m, 3000, "Basis: alles Maschinen"); T.eq(sa, 0, "Basis: kein Sachteil")
g, m, sa = C.jahrespraemie("voll", p, s)
T.eq(sa, 50 * 15 + 20 * 5, "Voll: Hagel und Tiere im Sachteil"); T.eq(g, m + sa, "Summe stimmt")
T.eq(C.jahrespraemie("keine", p, s), 0, "keine Versicherung kostet nichts")
T.eq(C.jahrespraemie("quatsch", p, s), 0, "unbekanntes Paket kostet nichts")
T.eq(C.jahrespraemie("basis", { flottenwert = 1000, index = 1, sfKlasse = 0 }, s), 600, "Mindestpraemie")
p.sfKlasse = 3
T.eq(C.jahrespraemie("basis", p, s), 2280, "Schadenfreiheit Klasse 3 = 24 % Rabatt")
p.sfKlasse = 99
T.eq(C.jahrespraemie("basis", p, s), 1800, "Klasse ueber dem Maximum zaehlt als Maximum (40 %)")
p.huBonus = true
T.eq(C.jahrespraemie("basis", p, s), 1500, "HU bestanden: weitere 10 %")
p.index = 1.1
T.eq(C.jahrespraemie("basis", p, s), 1650, "Preisniveau wirkt auf die Praemie")
T.near(C.rabatt(10, true, { sfMax = 5, sfProKlasse = 20, huRabatt = 30 }), 0.6, "Rabatt hoechstens 60 %")

-- Schadenfreiheit
T.eq(C.sfNeu(0, true, false, 5), 1, "schadenfreies Jahr: Klasse +1")
T.eq(C.sfNeu(5, true, false, 5), 5, "Klasse bleibt am Maximum")
T.eq(C.sfNeu(3, true, true, 5), 1, "Schaden: Klasse -2")
T.eq(C.sfNeu(1, true, true, 5), 0, "Klasse nie unter 0")
T.eq(C.sfNeu(2, false, false, 5), 2, "ohne Versicherung bleibt die Klasse")

-- Raten
local r = C.raten(1000, 12)
local sum = 0
for _, v in ipairs(r) do sum = sum + v end
T.eq(#r, 12, "zwoelf Raten"); T.eq(sum, 1000, "Raten ergeben den Jahresbetrag"); T.eq(r[1], 84, "Rest in den ersten Raten"); T.eq(r[12], 83, "letzte Rate kleiner")
T.eq(#C.raten(100, 0), 0, "keine Raten bei 0 Monaten")
T.eq(C.anteilig(1200, 9), 900, "anteilig 9 Monate"); T.eq(C.anteilig(1200, 20), 1200, "anteilig hoechstens ein Jahr")
T.eq(C.restMonate(1), 12, "ab Januar 12 Monate"); T.eq(C.restMonate(4), 9, "ab April 9 Monate"); T.eq(C.restMonate(12), 1, "ab Dezember 1 Monat")

-- V5 Skonto
local netto, spar = C.skonto(10000, 3)
T.eq(netto, 9700, "Skonto netto"); T.eq(spar, 300, "Skonto Ersparnis"); T.eq(C.skonto(10000, 0), 10000, "ohne Skonto")

-- Erstattung
T.eq(C.erstattung("basis", "maschine", 5000, 1000), 4000, "Basis erstattet Maschinen minus Selbstbehalt")
T.eq(C.erstattung("basis", "hagel", 5000, 1000), 0, "Basis deckt kein Hagel")
T.eq(C.erstattung("voll", "tier", 5000, 500), 4500, "Voll deckt Tiere")
T.eq(C.erstattung("voll", "maschine", 300, 500), 0, "unter dem Selbstbehalt zahlt niemand")
T.eq(C.erstattung("keine", "maschine", 5000, 0), 0, "ohne Paket nichts")
T.eq(C.selbstbehalt("basis", s, 1.1), 1100, "Selbstbehalt mit Preisniveau"); T.eq(C.selbstbehalt("voll", s, 1), 500, "Selbstbehalt Voll")
T.eq(C.hagelSchaden(10, 150, 15000, 1), 1500, "Hagel 150 je ha"); T.eq(C.hagelSchaden(500, 150, 15000, 1), 15000, "Hagel gedeckelt")
T.eq(C.hagelSchaden(0, 150, 15000, 1), 0, "Hagel ohne Flaeche"); T.eq(C.hagelSchaden(10, 150, 15000, 1.1), 1650, "Hagel mit Preisniveau")
T.eq(C.tierSchaden(10, 25, 8000, 1), 250, "Tierarzt je Tier"); T.eq(C.tierSchaden(1000, 25, 8000, 1), 8000, "Tierarzt gedeckelt"); T.eq(C.tierSchaden(0, 25, 8000, 1), 0, "ohne Tiere")
T.ok(C.hagelMonat(4) and C.hagelMonat(9), "Hagel April bis September"); T.ok(not C.hagelMonat(3) and not C.hagelMonat(10) and not C.hagelMonat(1), "Hagel nicht im Winter")

-- Takt
local z = { intro = false, monat = 20, sperreEnde = 10, letzter = nil, abstand = 3, mahnstufe = 0 }
T.ok(C.ereignisErlaubt(z), "Ereignis erlaubt")
z.intro = true; local ok, grund = C.ereignisErlaubt(z); T.ok(not ok and grund == "einfuehrung", "keine Ereignisse in der Einfuehrung"); z.intro = false
z.sperreEnde = 21; ok, grund = C.ereignisErlaubt(z); T.ok(not ok and grund == "sperre", "keine Ereignisse in den ersten Monaten"); z.sperreEnde = 10
z.letzter = 18; ok, grund = C.ereignisErlaubt(z); T.ok(not ok and grund == "takt", "hoechstens eines je 3 Monate"); z.letzter = 17
T.ok(C.ereignisErlaubt(z), "nach drei Monaten wieder erlaubt")
z.mahnstufe = 2; ok, grund = C.ereignisErlaubt(z); T.ok(not ok and grund == "mahnstufe", "keine Ereignisse bei Mahnstufe 2"); z.mahnstufe = 1
T.ok(C.ereignisErlaubt(z), "Mahnstufe 1 sperrt nicht")

-- Wuerfeln
local alle = { maschine = true, hagel = true, tier = true }
T.eq(C.ereignisWahl(alle, 0, function() return 0 end), nil, "Chance 0: nie")
T.eq(C.ereignisWahl(alle, 100, Stub.rngFolge({ 0.5, 0.0 })), "maschine", "Wurf 0 = Maschine")
T.eq(C.ereignisWahl(alle, 100, Stub.rngFolge({ 0.5, 0.6 })), "hagel", "Wurf 0,6 = Hagel (50..75)")
T.eq(C.ereignisWahl(alle, 100, Stub.rngFolge({ 0.5, 0.9 })), "tier", "Wurf 0,9 = Tier")
T.eq(C.ereignisWahl({ maschine = false, hagel = false, tier = true }, 100, Stub.rngFolge({ 0.1, 0.1 })), "tier", "nur Tier moeglich")
T.eq(C.ereignisWahl({}, 100, function() return 0 end), nil, "nichts moeglich: kein Ereignis")
T.eq(C.ereignisWahl(alle, 20, Stub.rngFolge({ 0.25, 0 })), nil, "Chance 20 %: Wurf 0,25 trifft nicht")
T.eq(C.ereignisWahl(alle, 20, Stub.rngFolge({ 0.15, 0 })), "maschine", "Chance 20 %: Wurf 0,15 trifft")

-- Schadenssprung und HU
local nd, sprung = C.schadenssprung(0.1, 15, 35, 0.5)
T.near(nd, 0.35, "Sprung 25 Punkte"); T.near(sprung, 0.25, "Sprung gemeldet")
nd, sprung = C.schadenssprung(0.9, 15, 35, 1.0); T.near(nd, 1.0, "Schaden hoechstens 100 %"); T.near(sprung, 0.1, "Sprung gekappt")
T.eq(C.huFreiBis(30, 2), 32, "HU-frei zwei Monate")

-- V3 Pacht
T.near(C.pachtMonat(120000, 3), 300, "Pacht wie FieldLeasing: 3 % im Jahr, durch 12")
local w, abzug = C.sicherheitenOhnePacht(500000, 120000, 0.5)
T.near(w, 440000, "Pachtland zaehlt nicht als Sicherheit"); T.near(abzug, 60000, "Abzug")
T.near(C.sicherheitenOhnePacht(10000, 120000, 0.5), 0, "Sicherheit nie unter 0")
local netto2, spar2, brutto = C.pachtJahrVorab(300, 3)
T.eq(brutto, 3600, "Pacht Jahresbetrag"); T.eq(netto2, 3492, "Pacht Vorauszahlung mit Skonto"); T.eq(spar2, 108, "Skonto Pacht")
local rest, erl = C.pachtErlass(300, 0, 200)
T.near(rest, 0, "Pacht ganz erlassen"); T.near(erl, 200, "erlassener Teil")
rest, erl = C.pachtErlass(300, 200, 250)
T.near(erl, 100, "nur der Rest des gedeckten Betrags"); T.near(rest, 150, "der Rest wird belastet")
rest, erl = C.pachtErlass(0, 0, 100); T.near(rest, 100, "nichts gedeckt: alles wird belastet")

-- V4 Inflation
T.near(C.inflationsrate(2, 0.5, 0.5, 0, 4), 2.0, "Mitte: Grundwert")
T.near(C.inflationsrate(2, 0.5, 1.0, 0, 4), 2.5, "oben"); T.near(C.inflationsrate(2, 0.5, 0.0, 0, 4), 1.5, "unten")
T.near(C.inflationsrate(0.2, 1, 0.0, 0, 4), 0.0, "nie unter 0"); T.near(C.inflationsrate(3.9, 1, 1.0, 0, 4), 4.0, "nie ueber 4")
T.near(C.neuerIndex(1.0, 2.0), 1.02, "Preisniveau +2 %"); T.near(C.neuerIndex(1.02, 2.0), 1.0404, "zweites Jahr")
T.eq(C.prozentText(2.5), "2,5", "Prozent mit Komma")
