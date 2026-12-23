-- Gruenland (RL-1), kurze Aufzeichnung (RL-2), gemaehtes Gras (RL-3), abwesende Hoefe (RL-4), HU nach Kauf (RL-5),
-- neuer Hof (RL-7), leise RedTape-Einblendungen (MS-1), geloeschter Hof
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
local function gemeldet(key, farm)
    local n = 0
    for _, x in ipairs(notes) do if x.key == key and x.farmId == (farm or 1) then n = n + 1 end end
    return n
end
local function ereignisse(kind, farm, index)
    local n = 0
    for _, e in ipairs(Stub.rl.events) do if e.kind == kind and e.a[1] == (farm or 1) and (index == nil or e.a[2] == index) then n = n + 1 end end
    return n
end
local function monatsliste(name, von, bis)
    local t = {}
    for m = von, bis do t[m] = name end
    return t
end

-- ------------------------------------------------------------------ RL-1: Gruenland ist kein Acker
local C
setup()
C = HW.rl.calc
local p = { minHa = 30, minArten = 3, maxAnteilProzent = 75 }
local function feld(ha, name) return { ha = ha, fruit = { [10] = { name = name } } } end
local m = C.r3Messen({ feld(36, "GRASS"), feld(6, "WHEAT") }, 12, 12)
T.eq(m.ackerHa, 6, "Gras zaehlt nicht zur Ackerflaeche"); T.eq(m.gruenHa, 36, "Gruenland getrennt")
local gilt, verstoss, grund = C.r3Verstoss(m, p)
T.ok(not gilt and not verstoss and grund == "gruenland", "ueber 75 Prozent Gruenland: die Regel gilt nicht")
m = C.r3Messen({ feld(20, "MEADOW"), feld(20, "WHEAT"), feld(12, "BARLEY"), feld(8, "CANOLA"), feld(5, "GRAPE") }, 12, 12)
gilt, verstoss = C.r3Verstoss(m, p)
T.eq(m.ackerHa, 40, "nur die Aecker"); T.eq(m.arten, 3, "Gras und Wein sind keine Fruchtart"); T.ok(gilt and not verstoss, "Fruchtfolge auf dem Acker erfuellt")

setup()
Stub.rl.addAcker(1, 1, 36, monatsliste("GRASS", -4, 12), {})
Stub.rl.addAcker(1, 2, 6, monatsliste("WHEAT", -4, 12), {})
Stub.start()
spy()
Stub.rl.keineEinfuehrung()
Stub.nextMonth(4)       -- Juli = Pruefmonat
T.eq(HW.month(), 7, "Juli")
T.eq(ereignisse("points"), 0, "Gruenland-Hof: keine Punkte"); T.eq(ereignisse("warning"), 0, "Gruenland-Hof: keine Verwarnung")

-- ------------------------------------------------------------------ RL-2: erst mit einem Jahr Aufzeichnung urteilen
setup()
Stub.rl.addAcker(1, 1, 40, monatsliste("WHEAT", 3, 7), {})
Stub.start()
spy()
Stub.rl.keineEinfuehrung()
Stub.rl.elapsed = 5
Stub.nextMonth(4)
T.eq(ereignisse("warning"), 0, "5 Monate Aufzeichnung: keine Verwarnung"); T.eq(ereignisse("fine"), 0, "und kein Bussgeld")
local function zeile(nr)
    for _, z in ipairs(HW.rl.zeilenFuer(1)) do if z.nr == nr then return z end end
end
T.eq(zeile(12).stand[1], "hw_rl_stand_r3_kurz", "die Tabelle sagt, dass noch nicht geurteilt wird")
T.eq(zeile(12).droht, 0, "nichts droht"); T.eq(zeile(12).drohtPunkte, 0, "auch keine Punkte")
Stub.rl.elapsed = 17
Stub.nextMonth(12)
T.eq(ereignisse("warning", 1, 1003), 1, "mit voller Aufzeichnung: Verwarnung")

-- ------------------------------------------------------------------ RL-3: gemaehtes Gruenland bedeckt
setup()
C = HW.rl.calc
T.ok(C.istWinterbedeckung("GRASS", 5, 4), "gemaehtes Gras (cut) bedeckt")
T.ok(C.istWinterbedeckung("MEADOW", 6, 4), "gewalzte Stoppel auf der Wiese bedeckt")
T.ok(C.istWinterbedeckung("CLOVER", 5, 4, 9), "gemaehter Klee bedeckt")
T.ok(not C.istWinterbedeckung("GRASS", 9, 4, 9), "verdorrt bedeckt nicht")
T.ok(not C.istWinterbedeckung("WHEAT", 8, 7), "Weizenstoppel bedeckt nicht")

-- ------------------------------------------------------------------ RL-4: abwesende Hoefe
local function zweiJahreNackt(abwesend)
    setup({ abwesend = abwesend })
    Stub.rl.addAcker(1, 3, 10, {}, {})
    Stub.start()
    spy()
    Stub.rl.keineEinfuehrung()
    Stub.nextMonth(9)       -- Dezember 1
    Stub.nextMonth(12)      -- Dezember 2
end
zweiJahreNackt(false)
T.ok(ereignisse("fine") >= 1, "anwesend: im zweiten Jahr Bussgeld")
T.eq(gemeldet("hw_rl_n_bussgeld"), 1, "und eine Meldung")
zweiJahreNackt(true)
T.eq(ereignisse("fine"), 0, "abwesend: kein Bussgeld")
T.eq(ereignisse("warning"), 2, "abwesend: stattdessen Verwarnungen")
T.eq(gemeldet("hw_rl_n_geschont"), 1, "Meldung nennt die Schonung")
T.eq(HW.rl.state.verstoss[1].R4, 2, "der Verstoss zaehlt trotzdem (naechstes Jahr wird er faellig)")

-- zwei Echttage: online gestern zaehlt, vor drei Tagen nicht mehr; der Merker uebersteht den Neustart
setup({ abwesend = true })
local tag = "2026/12/20"
getDate = function() return tag end
Stub.start()
T.ok(not HW.rl.anwesend(1), "nie gesehen: abwesend")
Stub.rl.da(1, true); HW.rl.onMinute({}); Stub.rl.da(1, false)
tag = "2026/12/22"
T.ok(HW.rl.anwesend(1), "vor zwei Tagen online: anwesend")
tag = "2026/12/23"
T.ok(not HW.rl.anwesend(1), "vor drei Tagen: abwesend")
tag = "2027/01/01"
Stub.rl.da(1, true); HW.rl.onMinute({}); Stub.rl.da(1, false)
tag = "2027/01/02"
Stub.save()
setup({ abwesend = true, keepFiles = true })
Stub.start()
T.ok(HW.rl.anwesend(1), "nach dem Neustart weiter bekannt, auch ueber den Jahreswechsel")
T.ok(not HW.rl.anwesend(2), "Hof 2 war nie da")
getDate = nil
T.ok(HW.rl.anwesend(1), "ohne Kalender zaehlt die Laufzeit des Servers")
for i = 1, 2881 do HW.rl.state.minuten = HW.rl.state.minuten + 1 end
T.ok(not HW.rl.anwesend(1), "nach zwei Tagen Laufzeit nicht mehr")

-- RedTapes eigene Richtlinien: dasselbe ueber WarnAndFine
setup({ abwesend = true })
Stub.start()
spy()
local ps = g_currentMission.RedTape.PolicySystem
local policy = { policyIndex = 3, getWarningCount = function() return 5 end, getName = function() return "Stroh" end }
ps:WarnAndFine({ maxWarnings = 1 }, policy, 1, 400, false)
T.eq(ereignisse("fine"), 0, "abwesend: RedTapes Bussgeld entfaellt"); T.eq(ereignisse("warning"), 1, "es bleibt die Verwarnung")
ps:WarnAndFine({ maxWarnings = 0 }, policy, 1, 400, true)
T.eq(ereignisse("fine"), 0, "auch ein Sofort-Bussgeld wird zur Verwarnung"); T.eq(ereignisse("warning"), 2, "zweite Verwarnung")
Stub.rl.da(1, true)
ps:WarnAndFine({ maxWarnings = 0 }, policy, 1, 400, true)
T.eq(ereignisse("fine"), 1, "anwesend: RedTape wie immer")

-- ------------------------------------------------------------------ RL-5: frisch gekaufte Maschinen sind HU-frei
setup()
local alt = Stub.rl.addFahrzeug(1, "uid-alt", "Alt", 200000, 0.8)
Stub.start()
spy()
Stub.rl.keineEinfuehrung()
local neu = Stub.rl.addFahrzeug(1, "uid-neu", "Gebraucht", 100000, 0.9)
HW.vehicles.fireBought(1, neu, 30000)
T.eq(HW.rl.state.hu[1].huFrei["uid-neu"], HW.month() + 2, "zwei Monate HU-frei nach dem Kauf")
T.eq(HW.rl.einstellungen().R6.bussgeldProzent, 2, "HU-Bussgeld 2 Prozent")

-- ------------------------------------------------------------------ RL-7: neuer Hof bekommt die Schonfrist
setup()
Stub.start()
spy()
HW.rl.state.bekannt = {}
HW.rl.onMinute({})          -- der Hof wird gesehen, solange er noch nichts hat
Stub.rl.addStall(1, 10)
HW.rl.onMinute({})
HW.rl.onHour({}); HW.rl.onHour({}); HW.rl.onHour({})
T.ok(HW.rl.state.zweig[1].tiere ~= nil and HW.rl.state.zweig[1].tiere.bestand == false, "Einstieg nach der Gruendung zaehlt als Einstieg")

-- ------------------------------------------------------------------ MS-1: RedTape blendet Anmeldungen nicht mehr ein
setup()
Stub.start()
local E = Stub.RT
local t = E.RTEventLogItem.EVENT_TYPE
for _, art in ipairs({ t.POLICY_ACTIVATED, t.SCHEME_ACTIVATED, t.SCHEME_EXPIRED, t.POLICY_FINE }) do
    E.RTEventLog.addEvent({}, 1, art, "x", true)
end
T.eq(#Stub.rl.eventLog, 4, "alle stehen im Protokoll")
T.eq(Stub.rl.eventLog[1].melden, false, "neue Richtlinie ohne Einblendung")
T.eq(Stub.rl.eventLog[2].melden, false, "neues Programm ohne Einblendung")
T.eq(Stub.rl.eventLog[3].melden, false, "Ablauf ohne Einblendung")
T.eq(Stub.rl.eventLog[4].melden, true, "Bussgeld bleibt sichtbar")

-- ------------------------------------------------------------------ geloeschter Hof
setup()
Stub.rl.addAcker(1, 3, 10, {}, {})
Stub.start()
HW.rl.state.verstoss[1] = { R4 = 3 }; HW.rl.huFrei(1, "u", 5)
HW.onFarmDeleted(1)
for _, k in ipairs({ "zweig", "verstoss", "hu", "bussgeld", "bekannt", "online" }) do
    T.eq(HW.rl.state[k][1], nil, "geloeschter Hof: " .. k .. " leer")
end
