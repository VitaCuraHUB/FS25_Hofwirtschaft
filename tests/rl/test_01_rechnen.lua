-- Reine Rechenfunktionen des Moduls Richtlinien (kein Spielzugriff)
reloadMod{ rl = true, rt = false, bc = false }
local C = HW.rl.calc

-- ---- Helfer
T.eq(C.kal(1), 1, "Kalendermonat 1")
T.eq(C.kal(12), 12, "Kalendermonat 12")
T.eq(C.kal(13), 1, "Kalendermonat 13 = Januar")
T.eq(C.naechsterPruefMonat(14, { 7 }), 19, "naechste Pruefung Juli ab Februar des Folgejahres")
T.eq(C.naechsterPruefMonat(7, { 7 }), 19, "im Pruefmonat selbst: erst im naechsten Jahr")
T.eq(C.naechsterPruefMonat(4, { 5, 11 }), 5, "zwei Pruefmonate: Mai zuerst")
T.eq(C.naechsterPruefMonat(5, { 5, 11 }), 11, "zwei Pruefmonate: dann November")
T.eq(C.naechsterPruefMonat(5, {}), nil, "ohne Pruefmonate nichts")
T.eq(C.euro(1000, 1.2), 1200, "Euro mit Preisniveau")
T.eq(C.euro(250, 1.0), 250, "Euro ohne Preisniveau")

-- ---- Bussgeld deckeln
T.eq(C.bussgeldKappen(8000, 5000, nil), 5000, "einzelnes Bussgeld hoechstens 5000")
T.eq(C.bussgeldKappen(3000, 5000, 1200), 1200, "Jahresrest begrenzt")
T.eq(C.bussgeldKappen(3000, 5000, 0), 0, "Jahresdeckel erreicht")
T.eq(C.bussgeldKappen(-5, 5000, nil), 0, "nie negativ")
local teile = C.bussgeldStuecke(12000, 5000)
T.eq(#teile, 3, "12000 in Stuecke zu hoechstens 5000")
T.eq(teile[1] + teile[2] + teile[3], 12000, "Summe bleibt")
T.eq(#C.bussgeldStuecke(0, 5000), 0, "nichts zu teilen")

-- ---- Urteil (R2, R3, R4)
local p = { vorher = 0, belohnung = 30, abzug = 30, bussgeld = 2000, bussgeldAb = 2 }
local u = C.urteil(false, p)
T.eq(u.punkte, 30, "kein Verstoss: Pluspunkte")
T.eq(u.bussgeld, 0, "kein Verstoss: kein Bussgeld")
u = C.urteil(true, p)
T.eq(u.punkte, -30, "erstes Verstossjahr: Punktabzug")
T.eq(u.bussgeld, 0, "erstes Verstossjahr: kein Bussgeld")
T.eq(u.verstoesse, 1, "erstes Verstossjahr gezaehlt")
p.vorher = 1
u = C.urteil(true, p)
T.eq(u.bussgeld, 2000, "zweites Verstossjahr: Bussgeld")
T.eq(u.punkte, -30, "zweites Verstossjahr: auch Punktabzug")
p.intro = true
u = C.urteil(true, p)
T.eq(u.punkte, 0, "Einfuehrungsphase: kein Abzug")
T.eq(u.bussgeld, 0, "Einfuehrungsphase: kein Bussgeld")
T.ok(u.hinweis, "Einfuehrungsphase: nur Hinweis")
T.eq(u.verstoesse, 1, "Einfuehrungsphase zaehlt keine neuen Verstossjahre")

-- ---- R2
T.ok(C.istMineralDuenger("FERTILIZER"), "Mineralduenger: FERTILIZER")
T.ok(C.istMineralDuenger("LIQUIDFERTILIZER"), "Mineralduenger: LIQUIDFERTILIZER")
T.ok(not C.istMineralDuenger("MANURE"), "Mist zaehlt nicht")
T.ok(not C.istMineralDuenger("LIQUIDMANURE"), "Guelle zaehlt nicht")
T.ok(not C.istMineralDuenger("DIGESTATE"), "Gaerrest zaehlt nicht")
T.ok(not C.istMineralDuenger("LIME"), "Kalk zaehlt nicht")
T.ok(not C.istMineralDuenger("HERBICIDE"), "Herbizid zaehlt nicht")
T.ok(not C.istMineralDuenger(nil), "nil zaehlt nicht")
local spray = { [10] = { FERTILIZER = 1000, MANURE = 99999 }, [12] = { LIQUIDFERTILIZER = 500, LIME = 5000 }, [30] = { FERTILIZER = 700 } }
T.eq(C.r2Verbrauch(spray, 12, 12), 1500, "R2: nur Mineraldueng im Fenster")
T.eq(C.r2Verbrauch(spray, 12, 2), 500, "R2: Fenster von 2 Monaten")
T.eq(C.r2Verbrauch(spray, 30, 12), 700, "R2: alte Monate fallen heraus")
T.eq(C.r2Verbrauch(nil, 12, 12), 0, "R2: ohne Historie 0")
local pm = { gabenProHa = 1.5, literProGabe = 160, achtungProzent = 80 }
local r = C.r2Messen(10, 1000, pm)
T.eq(r.grenze, 2400, "R2: Grenze 10 ha x 1,5 x 160 l")
T.eq(r.stufe, "ok", "R2: 42 Prozent ist ok")
r = C.r2Messen(10, 1920, pm)
T.eq(r.stufe, "achtung", "R2: genau 80 Prozent ist Achtung")
r = C.r2Messen(10, 1919, pm)
T.eq(r.stufe, "ok", "R2: knapp unter 80 Prozent ist ok")
r = C.r2Messen(10, 2401, pm)
T.eq(r.stufe, "ueber", "R2: ueber der Grenze")
r = C.r2Messen(10, 2400, pm)
T.eq(r.stufe, "achtung", "R2: genau auf der Grenze ist noch nicht ueber")
r = C.r2Messen(0, 100, pm)
T.eq(r.stufe, "ok", "R2: ohne Acker nie ueber")

-- ---- R3
local felder = {
    { ha = 20, fruit = { [10] = { name = "WHEAT" }, [11] = { name = "WHEAT" }, [12] = { name = "WHEAT" } } },
    { ha = 10, fruit = { [10] = { name = "CANOLA" }, [12] = { name = "CANOLA" } } },
    { ha = 10, fruit = { [3] = { name = "BARLEY" } } },     -- ausserhalb des Fensters
    { ha = 5, fruit = {} },                                  -- Brache
}
local m3 = C.r3Messen(felder, 12, 12)
T.eq(m3.ackerHa, 45, "R3: Ackerflaeche inkl. Brache")
T.eq(m3.arten, 3, "R3: drei Fruchtarten im Fenster 3..12")
m3 = C.r3Messen(felder, 12, 6)
T.eq(m3.arten, 2, "R3: Fenster von 6 Monaten sieht nur zwei Arten")
T.eq(m3.groesste, "WHEAT", "R3: groesste Frucht")
T.near(m3.anteil, 20 / 45, "R3: Anteil der groessten Frucht an der Ackerflaeche")
local gilt, verstoss, grund = C.r3Verstoss({ ackerHa = 20, arten = 1, anteil = 1 }, { minHa = 30 })
T.ok(not gilt and not verstoss, "R3: unter 30 ha gilt die Regel nicht")
gilt, verstoss, grund = C.r3Verstoss({ ackerHa = 30, arten = 2, anteil = 0.5 }, { minHa = 30, minArten = 3, maxAnteilProzent = 75 })
T.ok(gilt and verstoss and grund == "arten", "R3: genau 30 ha, zu wenige Arten")
gilt, verstoss, grund = C.r3Verstoss({ ackerHa = 40, arten = 3, anteil = 0.76 }, { minHa = 30, minArten = 3, maxAnteilProzent = 75 })
T.ok(gilt and verstoss and grund == "anteil", "R3: 76 Prozent sind zu viel")
gilt, verstoss, grund = C.r3Verstoss({ ackerHa = 40, arten = 3, anteil = 0.75 }, { minHa = 30, minArten = 3, maxAnteilProzent = 75 })
T.ok(gilt and not verstoss, "R3: genau 75 Prozent sind erlaubt")
local gleich = C.r3Messen({ { ha = 5, fruit = { [11] = { name = "BARLEY" }, [12] = { name = "WHEAT" } } } }, 12, 12)
T.eq(gleich.groesste, "WHEAT", "R3: bei Gleichstand zaehlt die juengste Frucht als Hauptfrucht")

-- ---- R4
T.ok(C.istWinterbedeckung("WHEAT", 3, 7), "R4: Weizen bedeckt")
T.ok(C.istWinterbedeckung("OILSEEDRADISH", nil, nil), "R4: Oelrettich bedeckt")
T.ok(C.istWinterbedeckung("grass", 1, 7), "R4: Gras bedeckt (Gross-/Kleinschreibung egal)")
T.ok(not C.istWinterbedeckung("MAIZE", 3, 7), "R4: Mais bedeckt nicht")
T.ok(not C.istWinterbedeckung("WHEAT", 9, 7), "R4: verdorrter Weizen bedeckt nicht")
T.ok(not C.istWinterbedeckung(nil, nil, nil), "R4: nackter Boden bedeckt nicht")
local m4 = C.r4Messen({ { nr = 3, ha = 10, bedeckt = true }, { nr = 7, ha = 6, bedeckt = false }, { nr = 5, ha = 4, bedeckt = false } })
T.eq(m4.ackerHa, 20, "R4: Ackerflaeche")
T.eq(m4.nacktHa, 10, "R4: nackte Flaeche")
T.near(m4.nacktProzent, 50, "R4: 50 Prozent nackt")
T.eq(m4.nackt[1].nr, 7, "R4: groesstes nacktes Feld zuerst")
T.eq(#m4.nackt, 2, "R4: zwei nackte Felder")

-- ---- R6
local p6 = { schadenProzent = 50, minPreis = 20000, pruefmonat = 2, bussgeldProzent = 1, bussgeldMin = 250, bussgeldMax = 2500,
    belohnung = 20, index = 1.0, einzelMax = 5000, deckelRest = 10000 }
T.eq(C.r6Bussgeld(100000, p6), 1000, "R6: 1 Prozent von 100000")
T.eq(C.r6Bussgeld(20000, p6), 250, "R6: Mindestbetrag 250")
T.eq(C.r6Bussgeld(900000, p6), 2500, "R6: Hoechstbetrag 2500")
local flotte = {
    { uid = "a", name = "Traktor", preis = 150000, schaden = 0.60 },
    { uid = "b", name = "Pflug", preis = 25000, schaden = 0.10 },
    { uid = "c", name = "Eimer", preis = 500, schaden = 0.99 },       -- unter 20000: zaehlt nicht
    { uid = "d", name = "Maehdrescher", preis = 300000, schaden = 0.50 },
}
local st = {}
T.eq(#C.r6Kandidaten(flotte, st, 20, p6), 3, "R6: Kandidaten ab 20000 Neupreis")
T.eq(#C.r6Schlecht(C.r6Kandidaten(flotte, st, 20, p6), p6), 2, "R6: ab 50 Prozent Schaden (inklusive)")
st.huFrei = { a = 30 }
T.eq(#C.r6Kandidaten(flotte, st, 20, p6), 2, "R6: HU-freies Fahrzeug ist kein Kandidat")
T.eq(#C.r6Kandidaten(flotte, st, 30, p6), 3, "R6: HU-Freiheit endet im Bis-Monat")
st = {}
-- Januar (Monat 25 = Kalender 1): Vorwarnung
local res = C.r6Lauf(flotte, st, 25, p6)
T.eq(#res.vorwarnung, 2, "R6: Vorwarnung im Monat vor dem Pruefmonat")
T.eq(#res.verwarnt, 0, "R6: im Januar noch keine Verwarnung")
-- Februar (26): Verwarnung
res = C.r6Lauf(flotte, st, 26, p6)
T.eq(#res.verwarnt, 2, "R6: Verwarnung im Pruefmonat")
T.eq(st.warn.a, 26, "R6: Verwarnung gemerkt")
T.eq(st.bestanden.b, 26, "R6: Pflug hat bestanden")
-- Maerz (27): Traktor repariert, Maehdrescher nicht
flotte[1].schaden = 0.05
res = C.r6Lauf(flotte, st, 27, p6)
T.eq(#res.gebuesst, 1, "R6: nur das unreparierte Fahrzeug wird bestraft")
T.eq(res.gebuesst[1].uid, "d", "R6: Maehdrescher bekommt das Bussgeld")
T.eq(res.gebuesst[1].betrag, 2500, "R6: 1 Prozent von 300000, gedeckelt auf 2500")
T.eq(res.punkte, 0, "R6: mit Bussgeld keine Pluspunkte")
T.eq(st.warn.a, nil, "R6: Verwarnung erledigt")
T.eq(st.bestanden.a, 27, "R6: Traktor nach Reparatur bestanden")
-- Jahresdeckel
st = {}
p6.deckelRest = 1000
C.r6Lauf(flotte, st, 26, p6)
flotte[1].schaden = 0.9
C.r6Lauf(flotte, st, 26, p6)
res = C.r6Lauf(flotte, st, 27, p6)
T.ok(res.summe <= 1000, "R6: Jahresdeckel wird eingehalten (" .. res.summe .. ")")
-- alles in Ordnung: Pluspunkte
st = {}
p6.deckelRest = 10000
local ok1 = { { uid = "x", name = "Traktor", preis = 90000, schaden = 0.1 } }
C.r6Lauf(ok1, st, 26, p6)
res = C.r6Lauf(ok1, st, 27, p6)
T.eq(res.punkte, 20, "R6: alle bestanden -> +20 Punkte")
T.ok(C.huGueltig(st, "x", 27), "R6: HU gilt")
T.ok(not C.huGueltig(st, "x", 39), "R6: HU gilt nach 12 Monaten nicht mehr")
-- Preisniveau
st = {}
p6.index = 2.0
C.r6Lauf({ { uid = "y", name = "T", preis = 100000, schaden = 0.8 } }, st, 26, p6)
res = C.r6Lauf({ { uid = "y", name = "T", preis = 100000, schaden = 0.8 } }, st, 27, p6)
T.eq(res.summe, 2000, "R6: Preisniveau 2,0 verdoppelt das Bussgeld")
-- Pruefmonat Januar: Vorwarnung im Dezember
local p1 = { schadenProzent = 50, minPreis = 20000, pruefmonat = 1, belohnung = 20, index = 1.0 }
st = {}
res = C.r6Lauf(flotte, st, 24, p1)
T.eq(#res.vorwarnung, 2, "R6: Pruefmonat Januar, Vorwarnung im Dezember")

-- ---- Betriebszweige und Schonfrist
local e, ev = C.zweigAktualisieren(nil, true, 10, true)
T.ok(e.bestand and ev == nil, "Zweig: beim ersten Sehen schon vorhanden -> Bestand, kein Einstieg")
e, ev = C.zweigAktualisieren(nil, false, 10, true)
T.eq(e, nil, "Zweig: nicht vorhanden bleibt leer")
e, ev = C.zweigAktualisieren(nil, true, 10, false)
T.ok(ev == "einstieg" and e.seit == 10 and e.verbraucht ~= nil and not e.bestand, "Zweig: neuer Einstieg")
local e2, ev2 = C.zweigAktualisieren(e, true, 11, false)
T.eq(ev2, nil, "Zweig: weiter aktiv, kein neues Ereignis")
T.eq(e2.seit, 10, "Zweig: Einstiegsmonat bleibt")
local leer = C.zweigAktualisieren(e, false, 12, false)
T.eq(leer.leerSeit, 12, "Zweig: leer seit Monat 12")
local wieder, evw = C.zweigAktualisieren(leer, true, 15, false)
T.eq(evw, nil, "Zweig: kurz leer und wieder da -> keine neue Schonfrist")
T.eq(wieder.leerSeit, nil, "Zweig: leerSeit zurueckgesetzt")
local neu, evn = C.zweigAktualisieren(leer, true, 20, false)
T.eq(evn, "einstieg", "Zweig: nach langer Pause neuer Einstieg")
T.eq(neu.seit, 20, "Zweig: neuer Einstiegsmonat")
T.eq(e.leerSeit, nil, "Zweig: Eingabe wird nicht veraendert")

local ein = { seit = 10, bestand = false, verbraucht = {} }
local akt, bis = C.schonfrist(ein, "monatlich", 11, 3, nil)
T.ok(akt and bis == 13, "Schonfrist monatlich: 3 Monate")
akt = C.schonfrist(ein, "monatlich", 13, 3, nil)
T.ok(not akt, "Schonfrist monatlich: nach 3 Monaten vorbei")
akt, bis = C.schonfrist(ein, "jaehrlich", 11, 3, 19, 11)
T.ok(akt and bis == 19, "Schonfrist jaehrlich: bis zur ersten Pruefung")
akt = C.schonfrist({ seit = 10, bestand = true }, "monatlich", 11, 3, nil)
T.ok(not akt, "Bestand: keine Schonfrist")
akt = C.schonfrist(nil, "monatlich", 11, 3, nil)
T.ok(not akt, "ohne Eintrag keine Schonfrist")
local eh = { seit = 10, bestand = false, verbraucht = {} }
T.ok(not C.hinweisVerbrauchen(eh, "jaehrlich", false, 11, 3, 11), "jaehrlich: ausserhalb des Pruefmonats nichts verbraucht")
T.ok(C.schonfrist(eh, "jaehrlich", 11, 3, 19, 11), "Hinweis bleibt offen")
T.ok(C.hinweisVerbrauchen(eh, "jaehrlich", true, 19, 3, 11), "jaehrlich: erste Pruefung ist Hinweis")
T.ok(not C.schonfrist(eh, "jaehrlich", 20, 3, 31, 11), "Hinweis verbraucht")
T.ok(not C.hinweisVerbrauchen(eh, "jaehrlich", true, 31, 3, 11), "jaehrlich: zweite Pruefung zaehlt")
T.ok(C.hinweisVerbrauchen(eh, "jaehrlich", true, 19, 3, 12), "jede Richtlinie hat ihren eigenen Hinweis")
T.ok(C.hinweisVerbrauchen({ seit = 10, bestand = false, verbraucht = {} }, "monatlich", true, 12, 3, 3), "monatlich: innerhalb von 3 Monaten Hinweis")
T.ok(not C.hinweisVerbrauchen({ seit = 10, bestand = false, verbraucht = {} }, "monatlich", true, 13, 3, 3), "monatlich: danach zaehlt es")

-- ---- RedTape-Rechnungen
local r1 = C.rtMonatlich(5, { finePerViolation = 100, warningThreshold = 10, maxWarnings = 1 }, false, 1, 0)
T.ok(r1.nurWarnung and r1.droht == 0, "RT monatlich: erster Monat nur Verwarnung")
r1 = C.rtMonatlich(5, { finePerViolation = 100, warningThreshold = 10, maxWarnings = 1 }, false, 1, 1)
T.eq(r1.droht, 500, "RT monatlich: zweiter Monat Bussgeld 5 x 100")
r1 = C.rtMonatlich(11, { finePerViolation = 100, warningThreshold = 10, maxWarnings = 1 }, false, 1, 0)
T.eq(r1.droht, 1100, "RT monatlich: ueber der Schwelle sofort Bussgeld")
r1 = C.rtMonatlich(48, { finePerViolation = 50, warningThreshold = 24, maxWarnings = 1 }, true, 2, 1)
T.eq(r1.n, 24, "RT monatlich: nach Tagen je Monat normiert")
T.eq(r1.droht, 1200, "RT monatlich: normiert 24 x 50")
r1 = C.rtMonatlich(0, { finePerViolation = 50, warningThreshold = 24, maxWarnings = 1 }, true, 1, 0)
T.eq(r1.droht, 0, "RT monatlich: ohne Verstoesse nichts")
local gesamt, schlecht = C.rtFruchtwechsel({
    { ha = 10, ernten = { "WHEAT", "WHEAT" } }, { ha = 10, ernten = { "WHEAT", "CANOLA" } },
    { ha = 10, ernten = { "GRASS", "GRASS" } }, { ha = 10, ernten = { "WHEAT" } }, { ha = 10, ernten = { "MAIZE", "MAIZE" }, ausnahmen = 1 },
}, { GRASS = true })
T.eq(gesamt, 20, "Fruchtwechsel: Gras, einzelne Ernte und Ausnahmen zaehlen nicht")
T.eq(schlecht, 10, "Fruchtwechsel: 10 ha ohne Wechsel")
T.eq(C.rtMistGrenze(20000, 5000), 10000, "Mist: halbe Erzeugung")
T.eq(C.rtMistGrenze(2000, 5000), 5000, "Mist: mindestens die Lagergrenze")
