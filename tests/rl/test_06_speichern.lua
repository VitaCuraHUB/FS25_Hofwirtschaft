-- Speichern/Laden, Neustart, reconcile, Fehler im Modul
local FILE = "save/savegame9/hofwirtschaft.xml"
local function setup(o)
    o = o or {}
    o.rl = true
    reloadMod(o)
end
local function hours(n) for _ = 1, n do g_messageCenter:publish(MessageType.HOUR_CHANGED) end end

-- ---- Zustand hin und zurueck
setup()
Stub.start()
Stub.rl.keineEinfuehrung()
Stub.rl.addStall(1, 5)
hours(3)                          -- Einstieg Tiere, Monat 3
Stub.rl.addAcker(1, 3, 35, { [5] = "WHEAT", [6] = "WHEAT", [7] = "WHEAT" }, {})
Stub.rl.addFahrzeug(1, "uid-a", "Traktor", 100000, 0.7)
Stub.nextMonth(4)                 -- Juli: R3 Verstoss (Jahr 1), Hof 1 hat Acker seit Start? nein: Einstieg
hours(3)
Stub.nextMonth(7)                 -- Februar? Monat 14: R6 Verwarnung
local st = HW.rl.state
T.ok(st.zweig[1] ~= nil and st.zweig[1].tiere ~= nil, "Zustand: Zweig tiere vorhanden")
T.eq(st.zweig[1].tiere.seit, 3, "Zustand: Einstiegsmonat Tiere")
local vorher = {
    seit = st.zweig[1].tiere.seit, bestand = st.zweig[1].tiere.bestand, verstoss = st.verstoss[1] and st.verstoss[1].R3,
    warn = st.hu[1] and st.hu[1].warn["uid-a"], bekannt = st.bekannt[1],
}
Stub.save()
T.eq(type(VFS[FILE]), "table", "Datei geschrieben")
T.eq(VFS[FILE]["hofwirtschaft.rl#version"], 1, "Abschnittsversion 1")
T.ok(VFS[FILE]["hofwirtschaft.rl.hof(0)#id"] ~= nil, "Hof-Eintrag geschrieben")

setup({ keepFiles = true })
Stub.rl.addStall(1, 5)
Stub.rl.addAcker(1, 3, 35, { [5] = "WHEAT" }, {})
Stub.rl.addFahrzeug(1, "uid-a", "Traktor", 100000, 0.7)
Stub.start()
st = HW.rl.state
T.eq(st.zweig[1].tiere.seit, vorher.seit, "Laden: Einstiegsmonat Tiere bleibt")
T.eq(st.zweig[1].tiere.bestand, vorher.bestand, "Laden: Bestand-Markierung bleibt")
T.eq((st.verstoss[1] and st.verstoss[1].R3) or 0, vorher.verstoss or 0, "Laden: Verstossjahre bleiben")
T.eq(st.hu[1] and st.hu[1].warn["uid-a"], vorher.warn, "Laden: Verwarnung fuer das Fahrzeug bleibt")
T.eq(st.bekannt[1], vorher.bekannt, "Laden: Hof ist bekannt")
T.ok(st.zweig[1].acker ~= nil and st.zweig[1].acker.verbraucht ~= nil, "Laden: Acker-Zweig mit Hinweis-Liste")
-- Zeilen nach dem Laden gleich
local rows = HW.rl.zeilenFuer(1)
T.eq(#rows, 14, "nach dem Laden 14 Zeilen")

-- einzelne Felder hin und zurueck (verbraucht-Liste)
setup()
Stub.start()
HW.rl.state.zweig[1] = { acker = { seit = 5, bestand = false, verbraucht = { [1] = true, [11] = true }, leerSeit = 7 } }
HW.rl.state.verstoss[1] = { R2 = 1, R3 = 2, R4 = 0 }
HW.rl.state.bussgeld[1] = { [1] = { gesamt = 1500, r6 = 500 } }
HW.rl.state.hu[1] = { warn = { x = 20 }, huFrei = { y = 30 }, bestanden = { z = 12 }, zyklus = { kandidaten = 3, verwarnt = 1, gebuesst = 0 } }
HW.rl.state.bekannt[1] = true
Stub.save()
setup({ keepFiles = true })
Stub.start()
st = HW.rl.state
local a = st.zweig[1].acker
T.ok(a.verbraucht[1] and a.verbraucht[11] and not a.verbraucht[2], "Laden: verbraucht-Liste 1 und 11")
T.eq(a.leerSeit, 7, "Laden: leerSeit")
T.eq(a.seit, 5, "Laden: seit")
T.eq(st.verstoss[1].R3, 2, "Laden: Verstoss R3")
T.eq(st.bussgeld[1][1].gesamt, 1500, "Laden: Bussgeld gesamt")
T.eq(st.bussgeld[1][1].r6, 500, "Laden: Bussgeld R6")
T.eq(st.hu[1].warn.x, 20, "Laden: HU warn")
T.eq(st.hu[1].huFrei.y, 30, "Laden: HU frei")
T.eq(st.hu[1].bestanden.z, 12, "Laden: HU bestanden")
T.eq(st.hu[1].zyklus.kandidaten, 3, "Laden: HU Zyklus")

-- Neustart mitten im Pruefzeitraum: Status bleibt, nichts doppelt
setup()
Stub.rl.addAcker(1, 3, 35, { [5] = "WHEAT", [6] = "WHEAT", [7] = "WHEAT" }, {})
Stub.start()
Stub.rl.keineEinfuehrung()
Stub.nextMonth(4)           -- Juli: Pruefung R3
local n1 = #Stub.rl.events
Stub.save()
setup({ keepFiles = true })
Stub.rl.addAcker(1, 3, 35, { [5] = "WHEAT", [6] = "WHEAT", [7] = "WHEAT" }, {})
Stub.start()
Stub.rl.keineEinfuehrung()
g_currentMission.environment.currentPeriod = 5      -- Juli (Monat 7), wie gespeichert
g_messageCenter:publish(MessageType.PERIOD_CHANGED)
local pts = 0
for _, e in ipairs(Stub.rl.events) do if e.kind == "points" and string.find(tostring(e.a[3]), "Fruchtvielfalt", 1, true) then pts = pts + 1 end end
T.eq(pts, 0, "nach dem Neustart im selben Monat keine zweite Pruefung")

-- ---- reconcile
setup()
Stub.rl.addFahrzeug(1, "uid-a", "Traktor", 100000, 0.7)
Stub.start()
HW.rl.state.hu[1] = { warn = { ["uid-a"] = 4, ["uid-weg"] = 4 }, huFrei = { ["uid-weg"] = 40 }, bestanden = { ["uid-a"] = 4 } }
HW.rl.state.zweig[7] = { tiere = { seit = 1, bestand = true, verbraucht = {} } }     -- Hof 7 gibt es nicht
HW.rl.state.bekannt[7] = true
HW.rl.reconcile({})
T.eq(HW.rl.state.hu[1].warn["uid-weg"], 4, "reconcile loescht HU-Eintraege nicht sofort (beim Laden fehlen Fahrzeuge noch)")
HW.rl.onHour({}); HW.rl.onHour({})
T.eq(HW.rl.state.hu[1].warn["uid-weg"], 4, "nach einer Spielstunde noch da")
HW.rl.onHour({})
T.eq(HW.rl.state.hu[1].warn["uid-weg"], nil, "reconcile: Verwarnung ohne Fahrzeug entfernt")
T.eq(HW.rl.state.hu[1].huFrei["uid-weg"], nil, "reconcile: HU-Freiheit ohne Fahrzeug entfernt")
T.eq(HW.rl.state.hu[1].warn["uid-a"], 4, "reconcile: vorhandenes Fahrzeug bleibt")
T.eq(HW.rl.state.zweig[7], nil, "reconcile: Hof ohne Farm entfernt")
T.ok(T.logHas("HU-Eintrag (warn) ohne Fahrzeug uid-weg entfernt"), "jede Aufloesung steht im Log")
T.ok(T.logHas("nicht mehr vorhandenen Hoefen entfernt"), "reconcile loggt entfernte Hoefe")
-- ohne Fahrzeugliste (nicht lesbar) nichts loeschen
HW.rl.state.hu[1].warn["uid-x"] = 5
g_currentMission.vehicleSystem.vehicles = {}
HW.rl.reconcile({}); HW.rl.onHour({}); HW.rl.onHour({}); HW.rl.onHour({})
T.eq(HW.rl.state.hu[1].warn["uid-x"], 5, "leere Fahrzeugliste loescht nichts")

-- ---- Fehler im Modul
setup()
Stub.rl.addAcker(1, 3, 10, {}, {})
Stub.rl.addAcker(2, 4, 10, {}, {})
Stub.start()
Stub.rl.keineEinfuehrung()
local calls = 0
local orig = HW.rl.daten.messung
HW.rl.daten.messung = function(farmId, opts) calls = calls + 1; if farmId == 1 then error("kaputt") end return orig(farmId, opts) end
Stub.nextMonth(1)
Stub.nextMonth(6)     -- bis Oktober (Pruefmonat R2): Hof 1 wirft, Hof 2 wird geprueft
local punkteHof2 = 0
for _, e in ipairs(Stub.rl.events) do if e.kind == "points" and e.a[1] == 2 then punkteHof2 = punkteHof2 + 1 end end
T.ok(punkteHof2 >= 1, "Fehler bei Hof 1: Hof 2 bekommt trotzdem seine Punkte")
T.ok(T.logHas("evaluate von Richtlinie 1002 wirft"), "Kern meldet den Fehler einmal")
T.eq(HW.state(), "normal", "ein Fehler in einer Richtlinie wirft die Mod nicht in den Schutzzustand")
local ok, grund = HW.modules.rl.selfTest({})
T.ok(ok, "selfTest: " .. tostring(grund))
