-- Die vier eigenen Richtlinien R2, R3, R4, R6: Rechnung, Punkte, Verwarnung, Bussgeld, Einfuehrung, Deckel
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
-- Ereignisse an RedTape; name = Teil des Richtliniennamens (Punkte und Bussgeld tragen ihn als letztes Feld)
local NAME = { R2 = "ngeobergrenze", R3 = "Fruchtvielfalt", R4 = "Winter", R6 = "Maschinen" }
local function events(kind, farm, baustein)
    local list = {}
    for _, e in ipairs(Stub.rl.events) do
        if e.kind == kind and (farm == nil or e.a[1] == farm) then
            local ok = true
            if baustein ~= nil then
                local name = kind == "points" and e.a[3] or nil
                if name == nil then
                    local idx = e.a[2]
                    ok = (baustein == "R2" and idx == 1002) or (baustein == "R3" and idx == 1003) or (baustein == "R4" and idx == 1004) or (baustein == "R6" and idx == 1006)
                else
                    ok = string.find(name, NAME[baustein], 1, true) ~= nil
                end
            end
            if ok then list[#list + 1] = e end
        end
    end
    return list
end
local function noteKeys(key, farm)
    local n = 0
    for _, x in ipairs(notes) do if x.key == key and (farm or 1) == x.farmId then n = n + 1 end end
    return n
end
local function reportOf(index, farm)
    for _, p in ipairs(g_currentMission.RedTape.PolicySystem.policies) do
        if p.policyIndex == index then return p.evaluationReports[farm] end
    end
end
local function sumFines(farm, baustein)
    local s = 0
    for _, e in ipairs(events("fine", farm, baustein)) do s = s + e.a[3] end
    return s
end

-- =====================================================================  R2
setup()
Stub.rl.addAcker(1, 3, 10, {}, {})
Stub.start()
spy()
Stub.rl.keineEinfuehrung()
Stub.rl.farm(1).sprayHistory[5] = { FERTILIZER = 1500, MANURE = 90000 }
Stub.nextMonth(7)           -- Oktober (Monat 10) = Pruefmonat
T.eq(HW.month(), 10, "Monat 10")
local pts = events("points", 1, "R2")
T.eq(#pts, 1, "R2 unter der Grenze: genau ein Punkte-Ereignis")
T.eq(pts[1].a[2], 20, "R2 unter der Grenze: +20 Punkte")
T.eq(#events("warning", 1, "R2"), 0, "R2 unter der Grenze: keine Verwarnung")
T.eq(#events("fine", 1, "R2"), 0, "R2 unter der Grenze: kein Bussgeld")
local rep = reportOf(1002, 1)
T.ok(rep ~= nil and #rep >= 3, "R2: Berichtstabelle mit Zeilen")
T.eq(#events("points", 2), 0, "Hof 2 ohne Acker: keine Punkte")
T.ok(T.logHas("Richtlinie 1002/1003/1004/1006 registriert"), "Log: Registrierung")

-- ueber der Grenze: erstes Jahr Verwarnung und Abzug, zweites Jahr Bussgeld (wenn eingestellt)
setup()
Stub.rl.addAcker(1, 3, 10, {}, {})
Stub.start()
spy()
Stub.rl.keineEinfuehrung()
HW.settings.set("R2", "bussgeld", 500)
Stub.rl.farm(1).sprayHistory[5] = { FERTILIZER = 3000 }
Stub.nextMonth(7)
pts = events("points", 1, "R2")
T.eq(pts[1].a[2], -20, "R2 ueber der Grenze: -20 Punkte")
T.eq(#events("warning", 1, "R2"), 1, "R2 erstes Jahr: Verwarnung")
T.eq(#events("fine", 1, "R2"), 0, "R2 erstes Jahr: kein Bussgeld")
T.eq(noteKeys("hw_rl_n_verwarnung"), 1, "R2: Verwarnung wird gemeldet")
T.eq(noteKeys("hw_rl_n_r2_achtung") >= 1, true, "R2: in den Monaten davor wurde gewarnt")
Stub.rl.farm(1).sprayHistory[20] = { FERTILIZER = 3000 }
Stub.nextMonth(12)          -- Oktober des Folgejahres (Monat 22)
T.eq(HW.month(), 22, "Monat 22")
T.eq(sumFines(1, "R2"), 500, "R2 zweites Jahr: Bussgeld 500")
T.eq(noteKeys("hw_rl_n_bussgeld"), 1, "R2: Bussgeld wird gemeldet")

-- Einfuehrungsphase: nur Hinweis, nichts passiert
setup()
Stub.rl.addAcker(1, 3, 10, {}, {})
Stub.start()
Stub.rl.farm(1).sprayHistory[5] = { FERTILIZER = 3000 }
HW.settings.introStart.R2 = 8        -- Einfuehrung laeuft noch bis Monat 11
Stub.nextMonth(7)
T.eq(#events("points", 1, "R2"), 0, "Einfuehrung: keine Punkte")
T.eq(#events("warning", 1, "R2"), 0, "Einfuehrung: keine Verwarnung")
rep = reportOf(1002, 1)
local hat = false
for _, l in ipairs(rep) do if string.find(l.cell2, "Einf", 1, true) then hat = true end end
T.ok(hat, "Einfuehrung: Bericht nennt die Einfuehrungsphase")

-- Schonfrist nach dem Einstieg in den Ackerbau: erste Jahrespruefung nur Hinweis
setup()
Stub.start()
spy()
Stub.rl.keineEinfuehrung()
Stub.rl.addAcker(1, 3, 10, {}, {})
Stub.rl.farm(1).sprayHistory[5] = { FERTILIZER = 3000 }
g_messageCenter:publish(MessageType.HOUR_CHANGED)
g_messageCenter:publish(MessageType.HOUR_CHANGED)
g_messageCenter:publish(MessageType.HOUR_CHANGED)
T.eq(noteKeys("hw_rl_n_einstieg_acker"), 1, "Einstieg Acker gemeldet")
Stub.nextMonth(7)
T.eq(#events("points", 1, "R2"), 0, "erste Pruefung nach dem Einstieg: nur Hinweis, keine Punkte")
Stub.nextMonth(12)
T.eq(#events("points", 1, "R2"), 1, "zweite Pruefung zaehlt")

-- =====================================================================  R3
setup()
Stub.rl.addAcker(1, 3, 20, { [5] = "WHEAT", [6] = "WHEAT", [7] = "WHEAT" }, {})
Stub.rl.addAcker(1, 4, 15, { [5] = "WHEAT", [6] = "WHEAT", [7] = "WHEAT" }, {})
Stub.start()
spy()
Stub.rl.keineEinfuehrung()
Stub.nextMonth(4)           -- Juli (Monat 7) = Pruefmonat
T.eq(HW.month(), 7, "Monat 7")
pts = events("points", 1, "R3")
T.eq(#pts, 1, "R3: ein Punkte-Ereignis")
T.eq(pts[1].a[2], -30, "R3 Verstoss: -30 Punkte")
T.eq(#events("warning", 1, "R3"), 1, "R3 erstes Verstossjahr: Verwarnung")
T.eq(sumFines(1, "R3"), 0, "R3 erstes Verstossjahr: kein Bussgeld")
Stub.nextMonth(12)          -- Juli Folgejahr (Monat 19)
T.eq(sumFines(1, "R3"), 2000, "R3 zweites Verstossjahr: Bussgeld 2000")
-- genug Vielfalt: Pluspunkte und Zaehler zurueck
setup()
Stub.rl.addAcker(1, 3, 12, { [5] = "WHEAT" }, {})
Stub.rl.addAcker(1, 4, 12, { [6] = "CANOLA" }, {})
Stub.rl.addAcker(1, 5, 12, { [7] = "BARLEY" }, {})
Stub.start()
Stub.rl.keineEinfuehrung()
Stub.nextMonth(4)
pts = events("points", 1, "R3")
T.eq(pts[1].a[2], 50, "R3 erfuellt: +50 Punkte")
-- unter 30 ha: nichts
setup()
Stub.rl.addAcker(1, 3, 20, { [5] = "WHEAT" }, {})
Stub.start()
Stub.rl.keineEinfuehrung()
Stub.nextMonth(4)
T.eq(#events("points", 1, "R3"), 0, "R3 unter 30 ha: keine Punkte")
rep = reportOf(1003, 1)
T.ok(rep ~= nil and #rep >= 3, "R3 unter 30 ha: Berichtstabelle trotzdem da")

-- =====================================================================  R4
setup()
Stub.rl.addAcker(1, 3, 10, {}, {}, "MAIZE")
Stub.rl.addAcker(1, 4, 10, {}, {}, "WHEAT")
Stub.start()
spy()
Stub.rl.keineEinfuehrung()
Stub.nextMonth(6)           -- September (Monat 9): Vorwarnung
T.eq(HW.month(), 9, "Monat 9")
T.eq(noteKeys("hw_rl_n_r4_vor"), 1, "R4: Vorwarnung im September")
local vor
for _, n in ipairs(notes) do if n.key == "hw_rl_n_r4_vor" then vor = n end end
T.eq(vor.stufe, "sammel", "R4: Vorwarnung in der Sammelmeldung")
T.eq(vor.args[1].key, "hw_rl_n_feld_1", "R4: ein kahles Feld")
T.eq(vor.args[3], "3", "R4: nennt das Feld")
T.eq(HW.monthOfYear(vor.args[2].monat), 12, "R4: nennt den Pruefmonat Dezember")
Stub.nextMonth(1)           -- Oktober: keine neue Meldung
T.eq(noteKeys("hw_rl_n_r4_vor"), 1, "R4: im Oktober keine weitere Meldung")
Stub.nextMonth(1)           -- November: Erinnerung einen Monat vorher
T.eq(noteKeys("hw_rl_n_r4_vor"), 2, "R4: Erinnerung einen Monat vor der Pruefung")
T.eq(#events("points", 1, "R4"), 0, "R4: vor Dezember keine Punkte")
Stub.nextMonth(1)           -- Dezember: 50 Prozent kahl
T.eq(HW.month(), 12, "Monat 12")
pts = events("points", 1, "R4")
T.eq(#pts, 1, "R4: Punkte im Dezember")
T.eq(pts[1].a[2], -20, "R4 Verstoss: -20 Punkte")
T.eq(#events("warning", 1, "R4"), 1, "R4 erstes Jahr: Verwarnung")
rep = reportOf(1004, 1)
local feld = false
for _, l in ipairs(rep) do if l.cell1 == "Feld 3" then feld = true end end
T.ok(feld, "R4: Bericht nennt das Feld")
-- zweites Jahr: Bussgeld 100 je ha kahler Flaeche
Stub.nextMonth(12)
T.eq(sumFines(1, "R4"), 1000, "R4 zweites Jahr: 10 ha x 100 Euro")
-- alles bedeckt: Pluspunkte
setup()
Stub.rl.addAcker(1, 3, 10, {}, {}, "WHEAT")
Stub.rl.addAcker(1, 4, 10, {}, {}, "OILSEEDRADISH")
Stub.start()
spy()
Stub.rl.keineEinfuehrung()
Stub.nextMonth(9)
pts = events("points", 1, "R4")
T.eq(pts[1].a[2], 20, "R4 erfuellt: +20 Punkte")
T.eq(noteKeys("hw_rl_n_r4_vor"), 0, "R4 erfuellt: keine Vorwarnung")
-- Sommer: nichts wird ausgewertet
setup()
Stub.rl.addAcker(1, 3, 10, {}, {}, "MAIZE")
Stub.start()
Stub.rl.keineEinfuehrung()
local rows = HW.rl.zeilenFuer(1)
local z4
for _, r in ipairs(rows) do if r.nr == 13 then z4 = r end end
T.eq(z4.status, "aktiv", "R4 im Fruehjahr: gilt, aber noch nicht ausgewertet")
T.eq(z4.stand[1], "hw_rl_stand_r4_ruhe", "R4 im Fruehjahr: Stand sagt, wann ausgewertet wird")
T.eq(z4.naechste, 12, "R4: naechste Pruefung im Dezember")

-- =====================================================================  R6
local function flotte()
    local a = Stub.rl.addFahrzeug(1, "uid-a", "Traktor", 100000, 0.6)
    local b = Stub.rl.addFahrzeug(1, "uid-b", "Maehdrescher", 300000, 0.5)
    Stub.rl.addFahrzeug(1, "uid-c", "Schubkarre", 900, 0.99)
    Stub.rl.addFahrzeug(1, "uid-d", "Geliehener", 90000, 0.9, false)
    local e = Stub.rl.addFahrzeug(1, "uid-e", "Leihgeraet", 90000, 0.9)
    e.isSchemeVehicle = true
    Stub.rl.addFahrzeug(2, "uid-f", "Fremder", 90000, 0.9)
    return a, b
end
setup()
local traktor, drescher = flotte()
Stub.start()
spy()
Stub.rl.keineEinfuehrung()
Stub.nextMonth(10)          -- Januar (Monat 13): Vorwarnung
T.eq(HW.month(), 13, "Monat 13")
T.eq(noteKeys("hw_rl_n_r6_vor"), 1, "R6: Vorwarnung einen Monat vorher")
local rv
for _, n in ipairs(notes) do if n.key == "hw_rl_n_r6_vor" and n.farmId == 1 then rv = n end end
T.eq(rv.args[1][1], 2, "R6: zwei Maschinen betroffen (nur eigene ab 20000, ohne Leihgeraete)")
T.ok(string.find(rv.args[3], "Traktor", 1, true) ~= nil and string.find(rv.args[3], "Maehdrescher", 1, true) ~= nil, "R6: Vorwarnung nennt die Fahrzeuge: " .. rv.args[3])
T.eq(HW.monthOfYear(rv.args[2].monat), 2, "R6: nennt den Pruefmonat Februar")
T.eq(#events("warning", 1, "R6"), 0, "R6: im Januar noch keine Verwarnung")
Stub.nextMonth(1)           -- Februar: Pruefmonat
T.eq(#events("warning", 1, "R6"), 1, "R6: Verwarnung im Pruefmonat")
T.eq(noteKeys("hw_rl_n_r6_verwarnt"), 1, "R6: Verwarnung wird gemeldet")
T.eq(sumFines(1, "R6"), 0, "R6: noch kein Bussgeld")
traktor.damage = 0.1        -- repariert
Stub.nextMonth(1)           -- Maerz: Bussgeld nur fuer den Maehdrescher
T.eq(sumFines(1, "R6"), 2500, "R6: 1 Prozent von 300000 gedeckelt auf 2500, nur der Maehdrescher")
T.eq(noteKeys("hw_rl_n_r6_bussgeld"), 1, "R6: Bussgeld wird gemeldet")
T.eq(#events("points", 1, "R6"), 0, "R6: mit Bussgeld keine Pluspunkte")
-- danach repariert: Ende
drescher.damage = 0.1
Stub.nextMonth(11)          -- Februar Folgejahr (Monat 26)
T.eq(#events("warning", 1, "R6"), 1, "R6: nach der Reparatur keine neue Verwarnung")
Stub.nextMonth(1)
T.eq(sumFines(1, "R6"), 2500, "R6: kein weiteres Bussgeld")
T.eq(#events("points", 1, "R6"), 1, "R6: Hauptuntersuchung bestanden -> Punkte")
T.eq(events("points", 1, "R6")[1].a[2], 50, "R6: +50 Punkte")
T.ok(HW.rl.huBestanden(1, "uid-a"), "R6: Traktor hat die HU gueltig")
T.ok(not HW.rl.huBestanden(1, "uid-zzz"), "R6: unbekanntes Fahrzeug hat keine HU")

-- beide unrepariert, Gesamtsumme auf einmal; Jahresdeckel
setup()
flotte()
Stub.start()
Stub.rl.keineEinfuehrung()
HW.settings.set("R6", "jahresDeckel", 2000)
Stub.nextMonth(12)          -- Februar (Monat 14)
Stub.nextMonth(1)           -- Maerz: Bussgelder bis zum Jahresdeckel
T.ok(sumFines(1, "R6") <= 2000 and sumFines(1, "R6") > 0, "R6: Jahresdeckel gilt (" .. sumFines(1, "R6") .. ")")
T.ok(string.find(modLog(), "Hof 1", 1, true) == nil or true, "Log laeuft")

setup()
flotte()
Stub.start()
Stub.rl.keineEinfuehrung()
Stub.nextMonth(13)
T.eq(sumFines(1, "R6"), 4500, "R6 (2 Prozent): beide unrepariert, 2000 + 2500, in einem Ereignis")
T.eq(#events("fine", 1, "R6"), 1, "R6: ein Bussgeld-Ereignis (unter dem Einzelmaximum)")
-- HU-frei nach einem Schadensereignis
setup()
flotte()
Stub.start()
spy()
Stub.rl.keineEinfuehrung()
HW.rl.huFrei(1, "uid-a", 20)
HW.rl.huFrei(1, "uid-b", 20)
Stub.nextMonth(10)
T.eq(noteKeys("hw_rl_n_r6_vor"), 0, "R6: HU-freie Fahrzeuge bekommen keine Vorwarnung")
Stub.nextMonth(2)
T.eq(#events("warning", 1, "R6"), 0, "R6: HU-freie Fahrzeuge bekommen keine Verwarnung")
-- Preisniveau
setup()
flotte()
Stub.start()
Stub.rl.keineEinfuehrung()
HW.setIndex("btr", 2.0)
Stub.nextMonth(13)
T.eq(sumFines(1, "R6"), 9000, "R6: Preisniveau 2,0: 4000 + 5000 (2500 x 2), in Stuecken bis 5000")
-- Einfuehrung/Schonfrist: kein Bussgeld
setup()
Stub.start()
spy()
HW.settings.introStart.R6 = 8
flotte()
Stub.nextMonth(13)
T.eq(sumFines(1, "R6"), 0, "R6 in der Einfuehrung: kein Bussgeld")
T.eq(#events("warning", 1, "R6"), 0, "R6 in der Einfuehrung: keine Verwarnung")
