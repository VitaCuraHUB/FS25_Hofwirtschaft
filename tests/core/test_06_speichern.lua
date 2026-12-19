-- Speichern/Laden, unlesbare Datei -> nur Schutzschicht, abgebaut bleibt abgebaut, reconcile
local P
local FILE = "save/savegame9/hofwirtschaft.xml"
local function setup(o)
    o = o or {}
    o.afterCore = function()
        P = Stub.probeModule(o.extra)
        P.saveVersion = o.saveVersion or 2
        HW.registerModule(P)
        HW.money.registerKind("probe_kosten", { stat = "vehicleRunningCost", leitplanke = "bussgeld" })
        HW.plan.register("probe", { key = "paket", optionen = { "a", "b" } })
    end
    reloadMod(o)
end

setup()
Stub.start()
T.eq(VFS[FILE], nil, "vor dem ersten Speichern gibt es keine Datei")
P.state.zaehler = 42
HW.plan.set(1, "paket", "b")
HW.money.book(1, -4000, "probe_kosten")
Stub.nextMonth(2)
Stub.save()
T.eq(type(VFS[FILE]), "table", "Datei geschrieben")
T.eq(VFS[FILE]["hofwirtschaft.probe#zaehler"], 42, "Modul schreibt unter seinem Abschnitt")
T.eq(VFS[FILE]["hofwirtschaft.probe#version"], 2, "Abschnittsversion")
T.eq(VFS[FILE]["hofwirtschaft#zustand"], "normal", "Zustand")

-- neu laden
setup({ keepFiles = true })
Stub.start()
T.eq(P.state.zaehler, 42, "Modulzustand geladen"); T.eq(P.loadedVersion, 2, "onLoad bekommt die Abschnittsversion")
T.eq(HW.plan.get(1, "paket"), "b", "Jahresplanung geladen")
T.eq(HW.save.lastMonth["m:probe"], 5, "zuletzt verarbeiteter Monat geladen")
g_currentMission.environment.currentPeriod = 3
g_messageCenter:publish(MessageType.PERIOD_CHANGED)
T.eq(T.count(P.calls, "onMonth:5"), 0, "nach dem Laden kein zweiter Lauf fuer den gespeicherten Monat")
local kosten = HW.money.total(1, 0)
T.eq(kosten, 4000, "Jahressummen geladen")
for _ = 1, 4 do HW.money.book(1, -5000, "probe_kosten") end
T.eq(HW.money.book(1, -5000, "probe_kosten"), -1000, "Jahresdeckel zaehlt ueber das Laden hinweg (4.000 + 20.000 + 1.000)")
T.eq(T.count(P.calls, "reconcile"), 1, "reconcile nach dem Laden")
T.eq(P.last_reconcile[1].modul, "probe", "reconcile bekommt den Kontext")
T.ok(HW.settings.introStart.K0 == 3, "Beginn der Einfuehrung bleibt der erste Monat")

-- unlesbare Datei: nie ueberschreiben, nur Schutzschicht, nichts buchen
setup({ keepFiles = true })
VFS[FILE] = "KAPUTT"
Stub.start()
T.eq(HW.state(), "schutz", "unlesbare Datei: Zustand schutz")
T.ok(HW.rt.installed, "Schutzschicht aktiv")
T.eq(HW.money.book(1, -100, "probe_kosten"), 0, "schutz: nichts gebucht")
local ok = pcall(Stub.nextMonth, 2)
T.ok(ok, "schutz: Monatswechsel laufen")
Stub.save()
T.eq(VFS[FILE], "KAPUTT", "unlesbare Datei wird NICHT ueberschrieben")
T.eq(T.count(P.calls, "reconcile"), 0, "schutz: kein reconcile")
local conn = Stub.newConnection(1, false)
Stub.join(conn)
local core
for _, p in ipairs(conn.sent) do if p.className == "HWStateEvent" and p.event.modulId == "core" then core = HW.codec.decode(p.event.text) end end
T.eq(core and core.state, "schutz", "Client erfaehrt den Zustand schutz")

-- Datei ohne Versionsangabe, Datei aus neuerer Version
for _, bad in ipairs({ { hofwirtschaft = true }, { hofwirtschaft = true, ["hofwirtschaft#version"] = 99 } }) do
    setup({ keepFiles = true })
    VFS[FILE] = bad
    Stub.start()
    T.eq(HW.state(), "schutz", "nicht lesbare Version: schutz")
    Stub.save()
    T.eq(VFS[FILE], bad, "Datei unangetastet")
end

-- onLoad des Moduls wirft: schutz, Datei bleibt
setup()
Stub.start(); P.state.zaehler = 7; Stub.save()
local saved = VFS[FILE]
setup({ keepFiles = true, extra = { } })
P.onLoad = function() error("migrate kaputt") end
Stub.start()
T.eq(HW.state(), "schutz", "onLoad wirft: schutz")
Stub.save()
T.eq(VFS[FILE], saved, "Datei bleibt, wenn ein Modul nicht laden konnte")

-- reconcile wirft: nur dieses Modul ruht
setup({ extra = { reconcile = function() error("Waise nicht aufloesbar") end } })
Stub.start()
T.eq(HW.state(), "normal", "reconcile wirft: Zustand bleibt normal")
T.eq(HW.moduleStatus.probe, "aus: reconcile gescheitert", "Modul ruht")
Stub.nextMonth()
T.eq(T.count(P.calls, "onMonth:4"), 0, "ruhendes Modul bekommt keinen Monatslauf")

-- Abbau: Zustand abgebaut wird gespeichert und ueberlebt den Neustart, nichts wird neu aufgefuellt
setup({ extra = { needs = { redTape = true } } })
P.onRegister = function()
    HW.rt.registerPolicy(1099, { name = "hw_core_titel", probability = 1, evaluationInterval = 1, activate = function() end, evaluate = function() return {} end })
end
Stub.start()
T.eq(Stub.RT.RTPolicySystem.DESIRED_POLICY_COUNT, 2, "vor dem Abbau: Sollzahl erhoeht")
local admin = Stub.newConnection(1, true)
HW.net.runAction("core", "abbau", {}, 1, true, admin)
T.eq(HW.state(), "normal", "hwAbbau ohne Bestaetigung tut nichts")
HW.net.runAction("core", "abbau", { "ja" }, 1, false, admin)
T.eq(HW.state(), "normal", "hwAbbau ohne Admin-Recht tut nichts")
HW.net.runAction("core", "abbau", { "ja" }, 1, true, admin)
T.eq(HW.state(), "abgebaut", "Zustand abgebaut")
T.eq(T.count(P.calls, "teardown"), 1, "teardown des Moduls lief")
T.eq(Stub.RT.RTPolicySystem.DESIRED_POLICY_COUNT, 1, "RT-Sollzahl zurueckgesetzt")
T.eq(Stub.RT.RTPolicies[1099].probability, 0, "Wahrscheinlichkeit 0")
T.eq(VFS[FILE]["hofwirtschaft#zustand"], "abgebaut", "abgebaut gespeichert")
T.eq(VFS[FILE]["hofwirtschaft.probe#version"], nil, "kein Modulzustand mehr in der Datei")
setup({ keepFiles = true, extra = { needs = { redTape = true } } })
P.onRegister = function()
    HW.rt.registerPolicy(1099, { name = "hw_core_titel", probability = 1, evaluationInterval = 1, activate = function() end, evaluate = function() return {} end })
end
Stub.start()
T.eq(HW.state(), "abgebaut", "Neustart MIT Hofwirtschaft: bleibt abgebaut")
Stub.nextMonth(2)
T.eq(#g_currentMission.RedTape.PolicySystem.policies, 1, "RT fuellt keine HW-Richtlinie nach")
T.eq(Stub.RT.RTPolicySystem.DESIRED_POLICY_COUNT, 1, "Sollzahl bleibt RTs Wert")
T.ok(rawget(Stub.RT.RTPolicies, 1099) ~= nil, "Schutzschicht-Eintraege bleiben (Wahrscheinlichkeit 0)")
T.eq(HW.money.book(1, -100, "probe_kosten"), 0, "abgebaut: nichts buchen")
T.eq(T.count(P.calls, "onMonth:4"), 0, "abgebaut: kein Monatslauf")
Stub.save()
T.eq(VFS[FILE]["hofwirtschaft#zustand"], "abgebaut", "bleibt nach erneutem Speichern abgebaut")
