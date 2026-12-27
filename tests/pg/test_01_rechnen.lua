-- Modul 2 (pg): reine Rechenlogik (PGRechnen.lua) - ohne Spielzugriff
reloadMod{}
local R = PGR
T.ok(R ~= nil, "PGR geladen")

-- ------------------------------------------------------------------ Runden, Preisniveau
T.eq(R.runden(2.5), 3, "runden .5 auf"); T.eq(R.runden(-2.5), -3, "runden negativ"); T.eq(R.mal(1000, 1.05), 1050, "Preisniveau")

-- ------------------------------------------------------------------ Stufen und Baender
T.eq(R.stufenBuchstabe(1), "A", "Stufe 1 = A"); T.eq(R.stufenBuchstabe(4), "D", "Stufe 4 = D")
T.eq(R.BAND.D, 150000, "Band D"); T.eq(R.BAND.C, 300000, "Band C"); T.eq(R.BAND.B, 500000, "Band B"); T.ok(R.BAND.A > 1e12, "Band A offen")
T.ok(R.RABATT.D >= 15 and R.RABATT.A <= 25, "Rabatt 15 bis 25 Prozent")
for _, s in ipairs({ "A", "B", "C", "D" }) do
    for i = 1, 20 do
        local m = R.dauer(s, 2, R.rndFolge({ i }))
        T.ok(m >= 2, "Erntetechnik mindestens 2 Monate (Stufe " .. s .. ")")
    end
end
local kurz = false
for i = 1, 20 do if R.dauer("D", 1, R.rndFolge({ i })) == 1 then kurz = true end end
T.ok(kurz, "Stufe D kann 1 Monat geben, wenn die Kategorie es erlaubt")

-- ------------------------------------------------------------------ Auswahl aus der Leihliste
local liste = {
    { id = "a", kategorie = "drescher", stufen = "DCBA", preis = 100000 },
    { id = "b", kategorie = "drescher", stufen = "BA", preis = 400000 },
    { id = "c", kategorie = "schlepper", stufen = "DCBA", preis = 50000 },
}
local function erste(n) return 1 end
T.eq(R.waehle(liste, { "drescher" }, "D", {}, erste).id, "a", "Stufe D bekommt den Drescher aus dem Band")
T.eq(R.waehle(liste, { "drescher" }, "A", {}, function(n) return n end).id, "b", "Stufe A sieht beide")
T.eq(R.waehle(liste, { "ruebenroder" }, "A", {}, erste), nil, "keine Kategorie -> nil")
T.eq(R.waehle(liste, { "drescher" }, "A", { "a" }, erste).id, "b", "zuletzt Gezeigtes wird gemieden")
T.eq(R.waehle(liste, { "schlepper" }, "A", { "c" }, erste).id, "c", "ist nur einer da, kommt er trotzdem")
T.eq(R.waehle(liste, { "drescher" }, "D", {}, erste, function(e) return e.id ~= "a" end), nil, "Pruefung lehnt ab -> nil")

-- ------------------------------------------------------------------ P1/P2
T.eq(R.kaufpreis(100000, 20), 80000, "Kaufpreis 20 Prozent Rabatt")
T.eq(R.p2Stunden(3, 2), 6, "2 Betriebsstunden je Leihmonat")
T.ok(R.p2Erfuellt(4, 2, 2), "Auflage genau erfuellt"); T.ok(not R.p2Erfuellt(3.9, 2, 2), "knapp verfehlt")
T.eq(R.p2Kaufpreis(100000, true, 18, 35), 65000, "erfuellt: 35 Prozent")
T.eq(R.p2Kaufpreis(100000, false, 18, 35), 82000, "nicht erfuellt: Stufenrabatt")
T.eq(R.p2Gebuehr(100000, 2, 1, 5000, 1), 2000, "Gebuehr 1 Prozent je Monat")
T.eq(R.p2Gebuehr(900000, 3, 1, 5000, 1), 5000, "Gebuehr hoechstens 5.000")
T.eq(R.p2Gebuehr(900000, 3, 1, 5000, 1.1), 5500, "Gebuehr-Deckel wandert mit dem Preisniveau")

-- ------------------------------------------------------------------ P3: Ziehung ohne Zuruecklegen
local pool = { "WHEAT", "BARLEY", "OAT", "CANOLA", "MAIZE", "SUGARBEET", "POTATO" }
local drawn, letzte = {}, nil
local gesehen = {}
for jahr = 1, #pool do
    local kultur
    kultur, drawn = R.ziehung(pool, drawn, letzte, R.rndFolge({ 3, 1, 4, 1, 5, 9, 2, 6 }))
    letzte = kultur
    T.ok(not gesehen[kultur], "Jahr " .. jahr .. ": " .. tostring(kultur) .. " war noch nicht dran")
    gesehen[kultur] = true
end
local n = 0
for _ in pairs(gesehen) do n = n + 1 end
T.eq(n, #pool, "nach " .. #pool .. " Jahren war jede Feldfrucht genau einmal dran")
-- danach wird neu gemischt, die letzte kommt nicht zweimal hintereinander
for versuch = 1, 30 do
    local k2, d2, neu = R.ziehung(pool, drawn, letzte, R.rndFolge({ versuch }))
    T.ok(neu, "alle waren dran -> neuer Durchgang")
    T.ok(k2 ~= letzte, "nach dem Neumischen nicht dieselbe Kultur zweimal hintereinander")
    T.eq(#d2, 1, "neuer Durchgang beginnt mit einer Kultur")
end
-- Karte aendert sich: unbekannte gezogene Kultur zaehlt nicht, neue Frucht kommt dran
local k3 = R.ziehung({ "WHEAT", "RICE" }, { "WHEAT", "WEIZENNEU" }, nil, erste)
T.eq(k3, "RICE", "nur Fruechte der Karte zaehlen")
T.eq(R.ziehung({}, {}, nil, erste), nil, "leerer Pool -> keine Kultur")
local k4 = R.ziehung({ "WHEAT" }, { "WHEAT" }, "WHEAT", erste)
T.eq(k4, "WHEAT", "eine einzige Frucht darf sich wiederholen")

local p = R.kulturPool({ { name = "wheat" }, { name = "GRASS" }, { name = "MEADOW" }, { name = "barley", allowsSeeding = true },
    { name = "POPLAR" }, { name = "OILSEEDRADISH" }, { name = "WEED", allowsSeeding = false }, { name = "maize" } })
T.eq(table.concat(p, ","), "BARLEY,MAIZE,WHEAT", "Pool ohne Gras, Zwischenfrucht, Baeume")

-- P3 Praemie und Kauf
local b, ok = R.p3Praemie(10, false, 1000, 3, 30, 60, 1); T.eq(b, 10000, "P3 ohne Maschine 1.000 je ha"); T.ok(ok, "erfuellt")
b = R.p3Praemie(10, true, 1000, 3, 30, 60, 1); T.eq(b, 6000, "P3 mit Maschine 60 Prozent")
b = R.p3Praemie(50, false, 1000, 3, 30, 60, 1); T.eq(b, 30000, "P3 bis 30 ha")
b, ok = R.p3Praemie(2.9, false, 1000, 3, 30, 60, 1); T.eq(b, 0, "unter 3 ha keine Praemie"); T.ok(not ok, "nicht erfuellt")
b = R.p3Praemie(10, false, 1000, 3, 30, 60, 1.1); T.eq(b, 11000, "P3 mit Preisniveau")
local kp, geschenkt = R.p3Kaufpreis(200000, 30, 50000, 1); T.eq(kp, 60000, "P3 Kauf zu 30 Prozent"); T.ok(not geschenkt, "kein Geschenk")
kp, geschenkt = R.p3Kaufpreis(49999, 30, 50000, 1); T.eq(kp, 0, "unter 50.000 geschenkt"); T.ok(geschenkt, "Geschenk")
kp = R.p3Kaufpreis(50000, 30, 50000, 1); T.eq(kp, 15000, "ab 50.000 wird gekauft")
T.eq(R.p3Annahmeschluss(14, 1, 5), 19, "Annahmeschluss: Januar bis Saatende Mai (Folgemonat Juni)")
T.eq(R.kulturInfo("wheat").maschine, "drescher", "Weizen -> Drescher"); T.eq(R.kulturInfo("SUGARBEET").maschine, "ruebenroder", "Ruebe -> Roder")
T.eq(R.kulturInfo("UNBEKANNT").maschine, nil, "unbekannte Frucht ohne Maschine")

-- ------------------------------------------------------------------ Felder
local fl = {
    { id = 1, areaHa = 4, history = { [20] = { name = "WHEAT" }, [24] = { name = "WHEAT" } } },
    { id = 2, areaHa = 6, history = { [20] = { name = "BARLEY" } } },
    { id = 3, areaHa = 2, history = {} },
}
local ha, ids = R.flaecheMitFrucht(fl, "wheat", 14, 25)
T.eq(ha, 4, "Weizenflaeche"); T.eq(#ids, 1, "ein Farmland")
T.eq((R.flaecheMitFrucht(fl, "WHEAT", 21, 23)), 0, "ausserhalb des Zeitraums nichts")
local gras = { GRASS = true, MEADOW = true }
local f2 = {
    { id = 1, areaHa = 3, history = { [5] = { name = "GRASS" }, [6] = { name = "MEADOW" }, [7] = { name = "GRASS" } } },
    { id = 2, areaHa = 2, history = { [5] = { name = "GRASS" }, [6] = { name = "GRASS" }, [7] = { name = "GRASS" } }, lastGrassHarvest = 6 },
    { id = 3, areaHa = 2, history = { [5] = { name = "GRASS" }, [7] = { name = "GRASS" } } },
    { id = 4, areaHa = 1, history = { [5] = { name = "WHEAT" }, [6] = { name = "GRASS" }, [7] = { name = "GRASS" } } },
}
local gl, gi = R.grasFlaechen(f2, gras, 5, 7)
T.eq(#gl, 1, "nur das ungeschnittene, durchgehende Gras zaehlt"); T.eq(gi[1], 1, "Farmland 1")

-- ------------------------------------------------------------------ P4
b, ha = R.p4Praemie({ 3, 4 }, 800, 5, 1); T.eq(b, 2400, "P4: 4 ha passt nicht mehr dazu (3 + 4 > 5), nur 3 ha"); T.eq(ha, 3, "3 ha")
b, ha = R.p4Praemie({ 2, 2, 2 }, 800, 5, 1); T.eq(ha, 4, "P4: zwei ganze Farmlands, das dritte passt nicht"); T.eq(b, 3200, "3.200")
b = R.p4Praemie({ 8 }, 800, 5, 1); T.eq(b, 0, "P4: ein zu grosses Farmland zaehlt nicht (nur ganze)")
b = R.p4Praemie({ 5 }, 800, 5, 1.1); T.eq(b, 4400, "P4: genau 5 ha mit Preisniveau")

-- ------------------------------------------------------------------ P8
T.eq(R.p8Zuschuss(100000, 20, 40000, 1), 20000, "P8 20 Prozent"); T.eq(R.p8Zuschuss(500000, 20, 40000, 1), 40000, "P8 hoechstens 40.000")
T.eq(R.p8Zuschuss(500000, 20, 40000, 1.1), 44000, "P8-Deckel mit Preisniveau")
T.eq(R.p8Prozent, nil, "P8: kein Zufallssatz mehr"); T.eq(R.p8Zuschuss(100000, 20, 40000, 1), 20000, "P8 fest 20 %")
T.eq(R.p8Rueckzahlung(20000, 24, 0), 20000, "Verkauf am ersten Tag: alles zurueck")
T.eq(R.p8Rueckzahlung(20000, 24, 12), 10000, "nach 12 Monaten: die Haelfte")
T.eq(R.p8Rueckzahlung(20000, 24, 24), 0, "nach 24 Monaten: nichts"); T.eq(R.p8Rueckzahlung(20000, 24, 30), 0, "danach nichts")
T.ok(R.p8AntragOffen(10, 10, 2) and R.p8AntragOffen(10, 11, 2), "Antrag im Kauf- und Folgemonat offen")
T.ok(not R.p8AntragOffen(10, 12, 2), "danach zu"); T.ok(not R.p8AntragOffen(10, 9, 2), "vor dem Kauf nicht")
T.ok(R.p8JahrFrei(nil, 3) and R.p8JahrFrei(2, 3) and not R.p8JahrFrei(3, 3), "ein Zuschuss je Jahr")

-- ------------------------------------------------------------------ P9, P11
T.ok(R.tierwohlMonat({ tierStunden = 100 }), "Tiere da, nichts gefehlt"); T.ok(not R.tierwohlMonat({ tierStunden = 100, leerStroh = 1 }), "Stroh fehlte")
T.ok(not R.tierwohlMonat({ tierStunden = 0 }), "ohne Tiere kein Tierwohl-Monat")
local monate = { { gut = true, schnitt = 10 }, { gut = true, schnitt = 20 }, { gut = false, schnitt = 50 } }
b, ok = R.p9Praemie(monate, 6, 6000, 1); T.eq(b, 180, "P9: (10+20) * 6 Euro"); T.eq(ok, 2, "zwei gute Monate")
b = R.p9Praemie({ { gut = true, schnitt = 1000 } }, 6, 6000, 1); T.eq(b, 6000, "P9 hoechstens 6.000")
T.eq(R.dieselSumme({ [20] = 1000, [25] = 500.4 }, 14, 30), 1500, "Tankmonate im Fenster"); T.eq(R.dieselSumme({ [20] = 1000, [25] = 500 }, 21, 30), 500, "Zeitraum")
T.eq(R.dieselSumme(nil, 1, 3), 0, "ohne Tanken 0")
T.ok(R.tierwohlMonat({ tierStunden = 100, leerStroh = 2 }, 2), "bis 2 Stunden Mangel zaehlt noch"); T.ok(not R.tierwohlMonat({ tierStunden = 100, leerStroh = 2, leerFutter = 1 }, 2), "3 Stunden sind zu viel")
T.eq(R.komma(1.25), "1,2", "Dezimalkomma"); T.eq(R.stundenText(1.5, 4), "1,5 / 4", "Stunden mit Komma")
local nurNormal = R.kulturPool({ { name = "WHEAT" }, { name = "RICE" }, { name = "RICELONGGRAIN" }, { name = "SUGARCANE" }, { name = "GRAPE" },
    { name = "PEA", useForFieldMissions = false }, { name = "REIS2", seedRequiredFieldType = 3 } })
T.eq(table.concat(nurNormal, ","), "WHEAT", "Kultur-Pool nur mit normalen Ackerfruechten")
T.eq(R.ziehung({ "WHEAT", "OAT" }, {}, nil, erste, function(n) return n == "WHEAT" end), "WHEAT", "spaete Ziehung: nur noch Saeebares")
T.eq(R.ziehung({ "OAT" }, {}, nil, erste, function() return false end), "OAT", "geht gar nichts, wird trotzdem gezogen")
T.eq(R.p11Erstattung(1500, 15, 5000, 1), 225, "P11 15 Prozent"); T.eq(R.p11Erstattung(100000, 15, 5000, 1), 5000, "P11 hoechstens 5.000")

-- ------------------------------------------------------------------ Gleichzeitigkeit
T.ok(R.vorwarnung(10, 9) and not R.vorwarnung(10, 8) and not R.vorwarnung(10, 10), "Vorwarnung genau einen Monat vorher")
