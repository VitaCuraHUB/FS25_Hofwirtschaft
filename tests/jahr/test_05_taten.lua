-- Aktionen aus Gespraech und Fenster: Erfolg, falscher Hof, falscher Zustand, doppelter Aufruf, Rechte
reloadMod{ dedicated = true }
local J
local JP = JStub.setup()
J = JStub

-- Daten der Stufen fuer diesen Test: Handgriff, Suche, Moment, Lack, Stallpruefung
local function daten()
    local d = JP.def("scheune", 1)
    d.etappen[1].griff = "plane"
    d.etappen[1].gem = { art = "suche", orte = { "museum", "bahnhof" }, wer = "gemeinde" }
    d.etappen[1].moment = "anlasser"
    d.etappen[2].lack = true
    d.etappen[3].pruefung = "stall"
    d.etappen[3].tiere = { "JF_ges" }
end
daten()

local function tat(name, args, hof, conn) return JP.aktion(hof or 1, name, args, conn) end
local st = JP.hof(1)
local function liefere(seite)
    for _, w in ipairs(st.reihe.wege or {}) do
        if w.seite == seite and not w.ok then
            for _, t in ipairs(w.z.teile) do t.stand = t.ziel end
            w.z.fertig = true
            HW.brett.fremd.jahr.fertig(1, w.z)
        end
    end
end

-- ------------------------------------------------------------------ gAnnehmen, gWaehlen
T.ok(not tat("gAnnehmen", { "reihe", "scheune", 1 }, 2), "anderer Hof")
T.ok(not tat("gAnnehmen", { "nix", "scheune", 1 }), "falscher Platz")
T.ok(not tat("gWaehlen", { "reihe", 1 }), "ohne Vorhaben")
T.ok(tat("gAnnehmen", { "reihe", "scheune", 1 }), "angenommen")
T.ok(not tat("gAnnehmen", { "reihe", "scheune", 1 }), "nicht zweimal")
T.ok(not tat("gAbholen", { "reihe" }), "abholen im falschen Zustand")
T.ok(not tat("gRest", { "reihe" }), "Rest im falschen Zustand")
T.ok(not tat("gGriff", { "reihe" }), "Griff im falschen Zustand")
T.ok(not tat("gWaehlen", { "reihe", 9 }), "Maschine gibt es nicht")
T.ok(tat("gWaehlen", { "reihe", 2 }), "gewaehlt")
T.ok(not tat("gWaehlen", { "reihe", 1 }), "nicht zweimal")
local v = st.reihe
T.eq(v.wahl, 2, "die zweite")

-- Etappen mit Suche: der Ort ist einer von beiden
T.ok(v.gem ~= nil and (v.gem.ort == "museum" or v.gem.ort == "bahnhof") and v.gem.ok == false, "Suche angelegt")
local falsch = v.gem.ort == "museum" and "bahnhof" or "museum"

-- ------------------------------------------------------------------ Handgriff
local extra = JP.sichtExtra(1, v, "reihe")
T.eq(extra.griffHier, "plane", "Handgriff der Etappe")
T.eq(extra.griffGemacht, false, "noch nicht")
T.ok(not tat("gGriff", { "reihe" }, 2), "anderer Hof")
T.ok(tat("gGriff", { "reihe" }), "Plane ab")
T.ok(v.griff[1] ~= nil, "gemerkt")
T.ok(not tat("gGriff", { "reihe" }), "nicht zweimal")
T.ok(JP.sichtExtra(1, v, "reihe").griffGemacht, "in der Sicht")

-- ------------------------------------------------------------------ Suche
T.ok(not tat("gFund", { "reihe", falsch }), "am falschen Ort nichts")
T.eq(v.gem.ok, false, "weiter offen")
T.ok(not tat("gFund", { "reihe", v.gem.ort }, 2), "anderer Hof")
T.ok(tat("gFund", { "reihe", v.gem.ort }), "gefunden")
T.eq(v.gem.ok, true, "gemerkt")
T.ok(not tat("gFund", { "reihe", v.gem.ort }), "nicht zweimal")

-- ------------------------------------------------------------------ Moment: erst nach der Etappe
T.ok(not tat("gMoment", { "reihe", "anlasser", true }), "vor dem Ende der Etappe nicht")
local geld = J.geld()
T.ok(JP.bezahlen(1, "reihe"), "bezahlt")
liefere("feld") liefere("tiere")
T.eq(v.zustand, "warten", "geschafft")
T.eq(JP.momentFaellig(v, JP.defVon(v)), "anlasser", "jetzt dran")
T.ok(not tat("gMoment", { "reihe", "quatsch" }), "unbekannte Art")
T.ok(not tat("gMoment", { "reihe", "anlasser" }, 2), "anderer Hof")
T.ok(tat("gMoment", { "reihe", "anlasser", true }), "angelassen")
T.eq(v.moment.anlasser.monat, HW.month(), "Monat gemerkt")
T.ok(not tat("gMoment", { "reihe", "anlasser", false }), "nur einmal")
T.eq(JP.momentFaellig(v, JP.defVon(v)), nil, "erledigt")

-- ------------------------------------------------------------------ Lack
T.ok(not tat("gLack", { "reihe", "alt" }), "in Etappe 1 nicht")
J.monat(1)
T.eq(v.etappe, 2, "Etappe 2")
local voll = v.rechnung.betrag
extra = JP.sichtExtra(1, v, "reihe")
T.ok(extra.lackFrage, "Frage offen")
T.eq(extra.ersparnis, voll - JP.runde(voll * 0.7, 100), "Ersparnis")
T.ok(not tat("gLack", { "reihe", "bunt" }), "unbekannte Wahl")
T.ok(not tat("gLack", { "reihe", "alt" }, 2), "anderer Hof")
T.ok(tat("gLack", { "reihe", "alt" }), "wie frueher")
T.eq(v.rechnung.betrag, JP.runde(voll * 0.7, 100), "30 Prozent kleiner")
T.eq(v.lack, "alt", "gemerkt")
T.ok(not tat("gLack", { "reihe", "alt" }), "nicht zweimal")
T.ok(not tat("gLack", { "reihe", "neu" }), "gewaehlt bleibt gewaehlt")
T.eq(v.rechnung.betrag, JP.runde(voll * 0.7, 100), "Betrag bleibt")
T.eq(JP.sichtExtra(1, v, "reihe").ersparnis, voll - v.rechnung.betrag, "gesparter Betrag")
T.eq(J.geld(), geld - (10800), "Wahl kostet nichts")
-- eine bezahlte Rechnung aendert sich nicht
v.lack, v.rechnung = nil, { betrag = 5000, ok = true }
T.ok(not tat("gLack", { "reihe", "alt" }), "nach dem Bezahlen kein alt")
T.eq(v.rechnung.betrag, 5000, "unveraendert")
T.eq(JP.sichtExtra(1, v, "reihe").ersparnis, 0, "keine Ersparnis mehr")
T.ok(tat("gLack", { "reihe", "neu" }), "neu geht noch")
T.eq(v.rechnung.betrag, 5000, "unveraendert")

-- ------------------------------------------------------------------ Rest
T.ok(not tat("gRest", { "reihe" }), "ohne fertigen Teil nicht")
liefere("feld")
T.ok(not tat("gRest", { "reihe" }, 2), "anderer Hof")
T.ok(tat("gRest", { "reihe" }), "Rest")
T.eq(v.zustand, "warten", "geschafft")
T.ok(not tat("gRest", { "reihe" }), "nicht zweimal")

-- ------------------------------------------------------------------ Stallpruefung
J.monat(2)
T.eq(v.etappe, 3, "Etappe 3")
J.hb = { staelle = { { tiere = 20, gesund = 70, obj = { getTotalFood = function() return J.futter end } } } }
J.futter = 100
T.ok(JP.sichtExtra(1, v, "reihe").stallFaellig, "Pruefung offen")
T.ok(not tat("gPruefung", { "reihe" }, 2), "anderer Hof")
T.ok(tat("gPruefung", { "reihe" }), "sie schaut")
T.eq(v.stall.gesund, 70, "echte Zahl")
T.eq(v.stall.tiere, 20, "echte Tierzahl")
T.eq(v.stall.ok, false, "noch nicht")
T.ok(JP.sichtExtra(1, v, "reihe").stallFaellig, "bleibt offen")
J.hb.staelle[1].gesund, J.futter = 90, 0
T.ok(tat("gPruefung", { "reihe" }), "noch einmal")
T.eq(v.stall.trog, false, "Trog leer")
T.eq(v.stall.ok, false, "nicht bestanden")
J.futter = 100
T.ok(tat("gPruefung", { "reihe" }), "bestanden")
T.eq(v.stall.ok, true, "ja")
local tw
for _, w in ipairs(v.wege or {}) do if w.seite == "tiere" then tw = w end end
T.ok(tw ~= nil and tw.ok, "Tier-Teil sofort fertig")
T.ok(not tat("gPruefung", { "reihe" }), "danach nichts mehr")
T.ok(not JP.sichtExtra(1, v, "reihe").stallFaellig, "nicht mehr faellig")
liefere("feld")
T.ok(JP.bezahlen(1, "reihe"), "bezahlt")
T.eq(v.zustand, "warten" == v.zustand and "warten" or "uebergabe", "weiter")
while v.zustand == "warten" do J.monat(1) end
T.eq(v.zustand, "uebergabe", "Uebergabe")

-- ------------------------------------------------------------------ Abholen, Bewaehrung, Ausfahrt
local neuesFahrzeug
g_currentMission.hofMaschine.liefern = function(farmId, m, _, fertig)
    neuesFahrzeug = Stub.vehicle(farmId, m.files[1], 1000)
    neuesFahrzeug.operatingTime = 100 * 3600000          -- gebraucht: hat schon Stunden
    fertig(true)
    return true
end
T.ok(not tat("gAbholen", { "reihe" }, 2), "anderer Hof")
T.ok(tat("gAbholen", { "reihe" }), "abgeholt")
T.ok(not tat("gAbholen", { "reihe" }), "nicht zweimal")
local f = st.fertig[1]
T.eq(f.bewaehrt, false, "wartet auf Betrieb")
T.ok(not tat("gAusfahrt", { 1 }), "vorher nicht")
neuesFahrzeug.operatingTime = neuesFahrzeug.operatingTime + 29 * 60000
JP.minute()
T.eq(f.bewaehrt, false, "29 Minuten reichen nicht")
neuesFahrzeug.operatingTime = neuesFahrzeug.operatingTime + 60000
local posten = #(HW.noteStore.farms[1] or {})
JP.minute()
T.eq(f.bewaehrt, true, "30 Minuten")
T.ok(#(HW.noteStore.farms[1] or {}) > posten, "Post")
JP.minute()
T.eq(#(HW.noteStore.farms[1] or {}), posten + 1, "nur einmal")
T.ok(not tat("gAusfahrt", { 2 }), "Eintrag gibt es nicht")
T.ok(not tat("gAusfahrt", { 1 }, 2), "anderer Hof")
T.ok(tat("gAusfahrt", { 1 }), "Ausfahrt")
T.eq(f.ausfahrt, HW.month(), "gemerkt")
T.ok(not tat("gAusfahrt", { 1 }), "nicht zweimal")
local sicht = JP.sicht(1)
T.eq(sicht.fertig[1].ausfahrt, f.ausfahrt, "in der Sicht")
T.eq(sicht.fertig[1].bewaehrt, true, "in der Sicht")

-- ------------------------------------------------------------------ Rechte: Geld und Zusagen nur mit Ueberweisungsrecht
reloadMod{ dedicated = true }
JP = JStub.setup()
J = JStub
daten()
st = JP.hof(1)
local conn = Stub.newConnection(1)
local alt = HW.net.hasPermission
HW.net.hasPermission = function(c) return c ~= conn end
T.ok(not tat("gAnnehmen", { "reihe", "scheune", 1 }, 1, conn), "annehmen ohne Recht nicht")
T.ok(tat("gAnnehmen", { "reihe", "scheune", 1 }), "mit Recht")
T.ok(not tat("gWaehlen", { "reihe", 1 }, 1, conn), "waehlen ohne Recht nicht")
T.ok(tat("gWaehlen", { "reihe", 1 }), "mit Recht")
T.ok(tat("gGriff", { "reihe" }, 1, conn), "der Handgriff braucht kein Recht")
v = st.reihe
T.ok(JP.bezahlen(1, "reihe"), "bezahlt")
liefere("feld")
T.ok(not tat("gRest", { "reihe" }, 1, conn), "Rest ohne Recht nicht")
T.ok(not tat("gLack", { "reihe", "neu" }, 1, conn), "Lack ohne Recht nicht")
T.ok(not tat("gAbholen", { "reihe" }, 1, conn), "Abholen ohne Recht nicht")
HW.net.hasPermission = alt

-- ------------------------------------------------------------------ Speichern und Laden mit allen neuen Feldern
v.stall = { tiere = 3, gesund = 50, trog = false, ok = false }
local vorher = HW.codec.encode(JP.s)
Stub.save()
JP = JStub.setup({ keepFiles = true })
J = JStub
T.eq(HW.codec.encode(JP.s), vorher, "Spielstand unveraendert nach dem Laden")
