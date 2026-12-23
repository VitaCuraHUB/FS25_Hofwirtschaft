-- Abbau mit Sicherheitsnetz, fremde Werte mit Rueckweg, das Probe-Modul der Mod (Vorlauf fuer T1)
local FILE = "save/savegame9/hofwirtschaft.xml"

-- override: fremder Wert mit Rueckweg
reloadMod{ probeModul = true }
Stub.start()
T.ok(HW.modules.probe ~= nil, "Testversion: das Probe-Modul der Mod meldet sich an")
T.ok(HW.rt.override("pg", "RTSchemes", 1, "availabilityProbability", 0), "RT-Wert geaendert")
T.eq(Stub.RT.RTSchemes[1].availabilityProbability, 0, "neuer Wert")
T.ok(HW.rt.override("pg", "RTSchemes", 1, "availabilityProbability", 0.2), "zweite Aenderung derselben Stelle")
T.ok(HW.rt.override("pg", "RTSchemeSystem", nil, "OPEN_SCHEMES_PER_TIER", 3), "Wert an einer Klasse")
T.ok(not HW.rt.override("pg", "RTSchemes", 77, "x", 1), "unbekannter Eintrag: false")
T.eq(HW.rt.resetForeignValues(), 2, "zwei Stellen zurueckgesetzt")
T.eq(Stub.RT.RTSchemes[1].availabilityProbability, 1, "urspruenglicher Wert (nicht der Zwischenwert)")
T.eq(Stub.RT.RTSchemeSystem.OPEN_SCHEMES_PER_TIER, 1, "Klassenwert zurueck")

-- Probe-Modul: zwei Monate, jede Buchung genau einmal, Speichern/Laden, Neuverbinden
local farm = g_farmManager:getFarmById(1)
local c1 = Stub.newConnection(1, true)
Stub.join(c1)
Stub.nextMonth(2)
local rt = g_currentMission.RedTape
T.eq(#rt.PolicySystem.policies, 2, "RT-Original und Probe-Richtlinie 1099 aktiv")
T.eq(rt.PolicySystem.policies[2].policyIndex, 1099, "feste ID 1099")
T.eq(rt.PolicySystem.policies[2]:getName(), "Probe-Richtlinie (Hofwirtschaft)", "Name aus der eigenen Mod-Umgebung")
T.eq(farm.money, 100000 - 200 + 80, "zwei Monate: je einmal -100 und +40")
local kosten, gutschrift = 0, 0
for _, b in ipairs(farm.booked) do
    if b.stat == "vehicleRunningCost" then kosten = kosten + 1 end
    if b.stat == "hwProbeGutschrift" then gutschrift = gutschrift + 1 end
end
T.eq(kosten, 2, "zwei Kosten-Buchungen"); T.eq(gutschrift, 2, "zwei Gutschriften")
T.eq(HWProbeModul.farms[1].monate, 2, "Zaehler Monatslaeufe"); T.eq(HWProbeModul.farms[1].pruefungen, 1, "Richtlinie im ersten Monat gezogen, im zweiten zum ersten Mal geprueft")
T.eq(HWProbeModul.farms[14], nil, "Zuschauer-Hof wird nicht bebucht")
local st = rt.TaxSystem:statement(1)
T.eq(st.totalExpenses, 200, "RT-Steuer: Kosten als Betriebsausgabe"); T.eq(st.totalTaxableIncome, 80, "RT-Steuer: Gutschrift steuerpflichtig")
T.eq(Stub.income[1], nil, "BC-Einkommen unveraendert (Gutschrift zaehlt nicht)")
T.ok(not T.logHas("Uncategorised") and not T.logHas("WARNUNG"), "kein Uncategorised, keine Warnung")
local sammel = 0
for _, p in ipairs(c1.sent) do if p.className == "HWNoticeEvent" and p.event.stufe == "sammel" then sammel = sammel + 1 end end
T.eq(sammel, 2, "eine Sammelzeile je Monat")
-- Kauf und Verkauf kommen beim Modul an
local veh = Stub.buy(1, 5000)
SellVehicleEvent.new(veh, 4000):run(nil)
T.eq(HWProbeModul.farms[1].kaeufe, 1, "Kauf gezaehlt"); T.eq(HWProbeModul.farms[1].verkaeufe, 1, "Verkauf gezaehlt")
-- Selbsttest und Testfaelle ueber die Verwaltung
HW.net.runAction("core", "test", { "probe", "selbst" }, 1, true, c1)
T.eq(HW.codec.decode(c1.sent[#c1.sent].event.argText)[1], "Selbsttest probe: ok alles da", "Selbsttest")
local before = farm.money
HW.net.runAction("core", "test", { "probe", "buchen" }, 1, true, c1)
T.eq(farm.money, before - 100, "Testfall buchen: genau eine Buchung")
HW.net.runAction("probe", "buchen", {}, 1, false, c1)
T.eq(farm.money, before - 100, "Probe-Buchung ohne Admin-Recht: nichts")
-- trennen und neu verbinden ohne Neustart: Haken nicht doppelt, Zustand kommt an
local c2 = Stub.newConnection(1, true)
Stub.join(c2)
local got = {}
for _, p in ipairs(c2.sent) do if p.className == "HWStateEvent" then got[p.event.modulId] = (got[p.event.modulId] or 0) + 1 end end
T.ok(got.core == 1 and got.probe == 1 and got.menu == 1, "Neuverbinden: core, Modul und Menue je einmal")
local m = farm.money
Stub.nextMonth()
T.eq(farm.money, m - 100 + 40, "nach dem Neuverbinden: weiter jede Buchung genau einmal")
Stub.save()
T.eq(VFS[FILE]["hofwirtschaft.probe.hof(0)#monate"], 3, "Zaehler im Spielstand")

-- Neustart mit Spielstand: Zaehler da, kein Doppel-Lauf
reloadMod{ probeModul = true, keepFiles = true }
Stub.rtSavedPolicies = { 1, 1099 }
g_currentMission.environment.currentPeriod = 4
Stub.start()
T.eq(HWProbeModul.farms[1].monate, 3, "Zaehler geladen")
g_messageCenter:publish(MessageType.PERIOD_CHANGED)
T.eq(HWProbeModul.farms[1].monate, 3, "gespeicherter Monat laeuft nicht noch einmal")
Stub.nextMonth()
T.eq(HWProbeModul.farms[1].monate, 4, "naechster Monat laeuft einmal")
T.eq(#g_currentMission.RedTape.PolicySystem.policies, 2, "Richtlinie 1099 aus dem Spielstand bleibt, keine doppelte")

-- Abbau: Modul raeumt auf, der Kern nimmt den Rest aus RedTapes Zustand
local rt2 = g_currentMission.RedTape
table.insert(rt2.SchemeSystem.availableSchemes[1], Stub.RT.RTScheme.new(1199))
table.insert(rt2.SchemeSystem.availableSchemes[1], Stub.RT.RTScheme.new(1))
rt2.SchemeSystem.activeSchemesByFarm[1] = { Stub.RT.RTScheme.new(1, 1), Stub.RT.RTScheme.new(1150, 1), Stub.RT.RTScheme.new(1199, 1) }
local leih = { id = "leih" }
rt2.SchemeSystem.activeSchemesByFarm[1][3].vehicles = { leih }
HW.rt.override("pg", "RTSchemes", 1, "availabilityProbability", 0)
local admin = Stub.newConnection(1, true)
HW.net.runAction("core", "zeitraffer", { 5 }, 1, true, admin)
HW.net.runAction("core", "abbau", { "ja" }, 1, true, admin)
T.eq(HW.state(), "abgebaut", "abgebaut")
T.eq(#rt2.PolicySystem.policies, 1, "HW-Richtlinie aus RedTapes Zustand entfernt")
T.eq(rt2.PolicySystem.policies[1].policyIndex, 1, "RT-Original bleibt")
T.eq(#rt2.SchemeSystem.availableSchemes[1], 1, "offenes HW-Programm entfernt, RT-Angebot bleibt")
T.eq(#rt2.SchemeSystem.activeSchemesByFarm[1], 1, "aktive HW-Programme entfernt (auch Platzhalter-ID 1150)")
T.eq(rt2.SchemeSystem.activeSchemesByFarm[1][1].schemeIndex, 1, "aktives RT-Programm bleibt")
T.ok(leih.deleted, "Leihfahrzeug zurueckgegeben")
T.eq(Stub.RT.RTSchemes[1].availabilityProbability, 1, "geaenderter RT-Wert zurueckgesetzt")
T.eq(Stub.RT.RTPolicySystem.DESIRED_POLICY_COUNT, 1, "Sollzahl zurueck")
T.eq(g_currentMission.missionInfo.timeScale, 5, "laufender Zeitraffer beendet")
T.ok(T.logHas("Aus RedTape entfernt: 1 Richtlinien, 1 offene Programme, 2 aktive Programme"), "Antwort nennt die Zahlen")
T.eq(VFS[FILE]["hofwirtschaft#zustand"], "abgebaut", "gespeichert")
Stub.nextMonth(2)
T.eq(#rt2.PolicySystem.policies, 1, "nach dem Abbau fuellt RedTape nichts nach")
local okX, errX = pcall(function() return rt2.PolicySystem.policies[1]:getName() end)
T.ok(okX, "RedTape laeuft weiter: " .. tostring(errX))

-- normale Version: das Probe-Modul meldet sich nicht an, 1099/1199 bleiben Platzhalter
reloadMod{ probeModul = true, beforeMod = function() end }
HW.TEST = nil      -- hier zaehlt die Versionsnummer selbst
HW.VERSION = "0.2.0"
T.ok(not HW.isTestVersion(), "0.2.0 ist keine Testversion")
HW.VERSION = "0.1.93"
T.ok(HW.isTestVersion(), "0.1.93 ist eine Testversion")
