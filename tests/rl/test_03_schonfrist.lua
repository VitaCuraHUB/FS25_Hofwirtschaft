-- R1: Einstieg in einen Betriebszweig, Hinweis, Schonfrist, Bestandshoefe
local notes
local function setup(o)
    o = o or {}
    o.rl = true
    reloadMod(o)
    notes = {}
end
local function spy()
    HW.notify = function(farmId, stufe, key, ...) notes[#notes + 1] = { farmId = farmId, stufe = stufe, key = key, args = { ... } } end
end
local function hours(n) for _ = 1, n do g_messageCenter:publish(MessageType.HOUR_CHANGED) end end
local function ranFor(nr, farm)
    return T.count(Stub.rtLog, "eval" .. nr .. ":" .. farm)
end

-- ---- Tierkauf: Einblendung mit Monat, Schonfrist 3 Monate
setup()
Stub.start()
spy()
Stub.rl.keineEinfuehrung()
hours(3)
T.eq(#notes, 0, "ohne Tiere keine Meldung")
Stub.rl.addStall(1, 10)
hours(3)
T.eq(#notes, 1, "Tierkauf: genau eine Meldung")
T.eq(notes[1].stufe, "still", "Einstieg steht nur unter Meldungen, keine Einblendung")
T.eq(notes[1].key, "hw_rl_n_einstieg_tiere", "Meldung Einstieg Tiere")
T.eq(notes[1].args[1].key, "hw_rl_stich_liste_3", "hoechstens drei Stichworte")
T.eq(HW.menu.cell(notes[1].args[1]), "Stroh, Güllelager, Futter", "Stichworte statt Nummern")
T.ok(string.find(HW.menu.cell({ key = notes[1].key, HW.menu.cell(notes[1].args[1]), "Juni" }), "mehr unter Mein Hof", 1, true) ~= nil, "Verweis")
T.eq(HW.monthOfYear(notes[1].args[2].monat), 6, "Meldung nennt den Monat, ab dem es voll gilt (Maerz + 3 = Juni)")
T.eq(notes[1].farmId, 1, "Meldung an den richtigen Hof")
hours(6)
T.eq(#notes, 1, "keine Wiederholung der Meldung")
T.ok(T.logHas("Hof 1 steigt in Zweig 'tiere' ein"), "Log nennt den Einstieg")

-- Schonfrist: RedTapes Originale werden fuer Hof 1 nicht gerufen, fuer Hof 2 schon
Stub.nextMonth(1)    -- April: Richtlinien werden aktiviert
Stub.rtLog = {}
Stub.nextMonth(1)    -- Mai: erste Pruefung, Hof 1 in Schonfrist
T.eq(ranFor(3, 1), 0, "Schonfrist: Original 3 fuer Hof 1 nicht gerufen")
T.eq(ranFor(5, 1), 0, "Schonfrist: Original 5 fuer Hof 1 nicht gerufen")
T.eq(ranFor(3, 2), 1, "Hof 2 (ohne Tiere, kein Einstieg): Original 3 laeuft")
local pol3
for _, p in ipairs(g_currentMission.RedTape.PolicySystem.policies) do if p.policyIndex == 3 then pol3 = p end end
T.ok(pol3 ~= nil, "Richtlinie 3 ist aktiv")
local rep = pol3.evaluationReports[1]
T.ok(rep ~= nil and #rep == 1 and string.find(rep[1].cell2, "Schonfrist", 1, true) ~= nil, "Hof 1 bekommt eine Berichtstabelle mit Hinweis: " .. tostring(rep and rep[1].cell2))
T.eq(pol3.evaluationReports[2][1].cell1, "orig3", "Hof 2 bekommt den Bericht des Originals")
Stub.rtLog = {}
Stub.nextMonth(1)    -- Juni: Schonfrist vorbei
T.eq(ranFor(3, 1), 1, "nach der Schonfrist laeuft Original 3 auch fuer Hof 1")
T.eq(ranFor(7, 1), 1, "nach der Schonfrist laeuft Original 7 auch fuer Hof 1")

-- Zeile in der Tabelle zeigt die Schonfrist, solange sie gilt
setup()
Stub.start()
Stub.rl.keineEinfuehrung()
Stub.rl.addStall(1, 4)
hours(3)
local rows = HW.rl.zeilenFuer(1)
local z
for _, r in ipairs(rows) do if r.nr == 3 then z = r end end
T.eq(z.schonBis, 6, "Tabelle: Schonfrist bis Monat 6")
T.ok(z.hinweis, "Tabelle: Hinweis-Markierung")
Stub.rl.farm(1).monthlyEmptyStrawCount = 30
Stub.RT.RTPolicySystem.warnings = { { farmId = 1, policyIndex = 3, warningCount = 1 } }
rows = HW.rl.zeilenFuer(1)
for _, r in ipairs(rows) do if r.nr == 3 then z = r end end
T.eq(z.droht, 0, "in der Schonfrist droht nichts")
T.eq(z.status, "achtung", "Achtung bleibt sichtbar")
local text = HW.rl.zeileText(z, HW.month())
T.ok(string.find(text.schonfrist, "Schonfrist bis Juni", 1, true) ~= nil, "Schonfrist-Text: " .. tostring(text.schonfrist))

-- ---- Bestandshof: Tiere schon da, als die Mod zum ersten Mal laeuft -> keine Schonfrist
setup()
Stub.rl = Stub.rl
reloadMod{ rl = true }
Stub.rl.addStall(1, 7)
Stub.start()
spy()
Stub.rl.keineEinfuehrung()
hours(3)
T.eq(#notes, 0, "Bestand: keine Einstiegsmeldung")
Stub.nextMonth(2)
Stub.rtLog = {}
Stub.nextMonth(1)
T.eq(ranFor(3, 1), 1, "Bestand: Original laeuft ohne Schonfrist")

-- ---- Jaehrliche/halbjaehrliche Richtlinie: erste Pruefung nach dem Einstieg nur Hinweis (Mist: Mai/November)
setup()
Stub.start()
spy()
Stub.rl.keineEinfuehrung()
hours(3)
Stub.rl.farm(1).currentManureLevel = 100
hours(3)
local manure
for _, n in ipairs(notes) do if n.key == "hw_rl_n_einstieg_mist" then manure = n end end
T.ok(manure ~= nil, "Mist auf dem Hof: Einstiegsmeldung")
T.eq(HW.menu.cell(manure.args[1]), "Mist ausbringen", "Meldung nennt das Stichwort")
Stub.nextMonth(2)     -- Maerz -> Mai (Monat 5): Richtlinien aktiv seit April, Mai ist erste Pruefung
Stub.rtLog = {}
-- Monat 5 ist Pruefmonat (Mai); der Wechsel nach Mai hat oben schon stattgefunden: ein Monat weiter bis Juni, dann November
local pol8
for _, p in ipairs(g_currentMission.RedTape.PolicySystem.policies) do if p.policyIndex == 8 then pol8 = p end end
local rep8 = pol8.evaluationReports[1]
T.ok(rep8 ~= nil and string.find(rep8[1].cell2, "Schonfrist", 1, true) ~= nil, "Mist: erste Pruefung im Mai nur Hinweis")
Stub.nextMonth(1)     -- Juni: kein Pruefmonat, Original laeuft
Stub.rtLog = {}
Stub.nextMonth(5)     -- November (Monat 11)
T.ok(ranFor(8, 1) >= 1, "Mist: im November zaehlt es (Original laeuft)")

-- ---- Wiedereinstieg: kurze Pause keine neue Schonfrist, lange Pause schon
setup()
Stub.start()
spy()
Stub.rl.keineEinfuehrung()
local stall = Stub.rl.addStall(1, 5)
hours(3)
T.eq(#notes, 1, "Einstieg gemeldet")
Stub.nextMonth(1)
stall.tiere = 0       -- alle verkauft
hours(3)
Stub.nextMonth(2)
stall.tiere = 5       -- nach 2 Monaten wieder da
hours(3)
T.eq(#notes, 1, "kurze Pause: kein neuer Einstieg")
Stub.nextMonth(1)
stall.tiere = 0
hours(3)
Stub.nextMonth(8)
stall.tiere = 5
hours(3)
T.eq(#notes, 2, "lange Pause: neuer Einstieg mit neuer Schonfrist")

-- ---- Baustein R1 aus: Originale laufen unveraendert
setup()
Stub.start()
Stub.rl.keineEinfuehrung()
HW.settings.setOn("R1", false)
Stub.rl.addStall(1, 5)
hours(3)
Stub.nextMonth(1)
Stub.rtLog = {}
Stub.nextMonth(1)
T.eq(ranFor(3, 1), 1, "R1 aus: Original laeuft")
T.eq(#HW.rl.zeilenFuer(1), 0, "R1 aus: keine Tabelle")

-- ---- Fehler in der Messung: Original laeuft, Bericht ist eine Tabelle
setup()
Stub.start()
Stub.rl.keineEinfuehrung()
Stub.rl.addStall(1, 5)
hours(3)
Stub.nextMonth(1)
HW.rl.daten.messung = function() error("Messung kaputt") end
Stub.rtLog = {}
Stub.nextMonth(1)
T.eq(ranFor(3, 1), 1, "kaputte Messung: Original laeuft trotzdem")
T.eq(ranFor(3, 2), 1, "kaputte Messung: zweiter Hof wird geprueft")

-- ---- Maschinen-Zweig wird nicht "leer", nur weil eine Messung ohne Fahrzeuge lief (Regressionstest)
setup()
Stub.rl.addFahrzeug(1, "uid-a", "Traktor", 100000, 0.1)
Stub.start()
Stub.rl.keineEinfuehrung()
Stub.nextMonth(1)
Stub.nextMonth(10)         -- viele Monatslaeufe: Huelle und eigene Richtlinien messen ohne Fahrzeuge
local e = HW.rl.state.zweig[1].maschinen
T.ok(e ~= nil and e.leerSeit == nil, "Maschinen-Zweig bleibt aktiv (kein leerSeit)")
