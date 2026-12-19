-- Vertrag v1: Anmeldung, Dienste vorhanden, Kodierer, IDs, Faelligkeiten, Bericht, Jahresplanung
local P
reloadMod{ afterCore = function() P = Stub.probeModule(); T.ok(HW.registerModule(P), "Probe-Modul wird angenommen") end }
T.eq(HW.API, 3, "API-Version")
T.eq(HW.VERSION .. ".0", MOD_VERSION, "HW.VERSION passt zu modDesc")

T.ok(not HW.registerModule({ id = "bank" }), "Modul ohne reconcile wird abgelehnt")
T.ok(not HW.registerModule({ id = "xy", reconcile = function() end }), "unbekannte Modul-id wird abgelehnt")
T.ok(not HW.registerModule(Stub.probeModule()), "doppelte Anmeldung wird abgelehnt")
T.ok(not HW.registerModule({ id = "amt", reconcile = function() end, onMonth = 5 }), "Callback, der keine Funktion ist, wird abgelehnt")

-- alle Namen aus Bauplan 4.2 sind da
local names = { "state", "intro", "index", "month", "notify", "log", "registerModule" }
for _, n in ipairs(names) do T.eq(type(HW[n]), "function", "HW." .. n) end
local services = { settings = { "get", "isOn" }, access = { "rt", "bc", "env" }, hooks = { "wrap" },
    rt = { "registerPolicy", "registerScheme", "wrapEvaluate" }, money = { "registerKind", "book" },
    collateral = { "addAdjuster" }, vehicles = { "onBought", "onSold", "checkLoanList" },
    net = { "setState", "sendAction" }, due = { "add", "collect" }, report = { "add", "collect" },
    menu = { "registerSection" }, plan = { "register" } }
for s, fns in pairs(services) do
    for _, n in ipairs(fns) do T.eq(type(HW[s] and HW[s][n]), "function", "HW." .. s .. "." .. n) end
end

-- Kodierer
local data = { a = 1, b = "x;y:z", c = true, d = { 1, 2, { e = -3.5 } }, [7] = false, leer = "" }
local back = HW.codec.decode(HW.codec.encode(data))
T.eq(back.a, 1, "codec Zahl"); T.eq(back.b, "x;y:z", "codec Text mit Sonderzeichen"); T.eq(back.c, true, "codec wahr")
T.eq(back.d[3].e, -3.5, "codec verschachtelt"); T.eq(back[7], false, "codec Zahlenschluessel"); T.eq(back.leer, "", "codec leerer Text")
T.eq(HW.codec.encode(data), HW.codec.encode(back), "codec ist stabil (gleicher Text nach Hin und Zurueck)")
T.eq(HW.codec.decode("murks"), nil, "codec: kaputter Text liefert nil")
T.eq(HW.codec.decode("t2;n1;"), nil, "codec: abgeschnittener Text liefert nil")

-- ID-Tabelle = eingecheckte Liste
local lines = {}
for _, e in ipairs(HWIds.list) do lines[#lines + 1] = string.format("%d;%s;%s;%s;%s", e.id, e.art, e.modul, e.baustein, e.key) end
T.eq(table.concat(lines, "\n") .. "\n", (string.gsub(IDS_ERWARTET, "\r", "")), "HWIds entspricht tests/ids-erwartet.txt")
T.eq(HWIds.get("RL_R2_DUENGEOBERGRENZE"), 1002, "feste ID R2")
T.eq(HWIds.get("PG_P3_KULTURPRAEMIE"), 1160, "feste ID P3")
T.eq(#HWIds.forModule("rl", "policy"), 4, "vier Richtlinien-IDs fuer Modul rl")
local seen = {}
for _, e in ipairs(HWIds.list) do
    T.ok(not seen[e.id], "ID nur einmal: " .. e.id); seen[e.id] = true
    if e.art == "policy" then T.ok(e.id >= 1001 and e.id <= 1099, "Richtlinie im Nummernkreis: " .. e.id) end
    if e.art == "scheme" then T.ok(e.id >= 1101 and e.id <= 1199, "Programm im Nummernkreis: " .. e.id) end
end

Stub.start()
T.eq(T.count(P.calls, "onRegister"), 1, "onRegister einmal")
T.eq(T.count(P.calls, "onBankReady"), 1, "onBankReady einmal")
T.eq(T.count(P.calls, "reconcile"), 1, "reconcile einmal (Pflicht)")
T.eq(T.count(P.calls, "onStart"), 1, "onStart einmal")
local order = table.concat(P.calls, ",")
T.ok(string.find(order, "onRegister,onBankReady,reconcile,onStart", 1, true) ~= nil, "Reihenfolge der Phasen: " .. order)
T.eq(HW.month(), 3, "HW.month zaehlt wie RedTape (Periode 1 = Monat 3)")
T.eq(HW.monthOfYear(15), 3, "Kalendermonat"); T.eq(HW.yearOf(12), 0, "Jahr 0 bis Monat 12"); T.eq(HW.yearOf(13), 1, "Jahr 1 ab Monat 13")

-- Faelligkeiten und Bericht: Fehler eines Lieferanten stoert die anderen nicht
HW.due.add("probe", function(farmId) return { { monat = 9, text = "Steuer", betrag = -500 }, { monat = 4, text = "Rate", betrag = -100 } } end)
HW.due.add("bank", function() error("kaputt") end)
local due = HW.due.collect(1)
T.eq(#due, 2, "zwei Faelligkeiten trotz Fehler im zweiten Lieferanten")
T.eq(due[1].monat, 4, "Faelligkeiten nach Monat sortiert"); T.eq(due[1].modul, "probe", "Modul steht an der Zeile")
HW.report.add("probe", function(farmId, jahr) return { { text = "x", betrag = 5, hw = true } } end)
T.eq(#HW.report.collect(1, 0), 1, "Berichtszeile")

-- Jahresplanung: ohne Wahl gilt Startwert, danach bleibt die Wahl ("wie Vorjahr")
T.ok(HW.plan.register("probe", { key = "versicherung", optionen = { "keine", "basis", "voll" }, start = "keine" }), "Plan angemeldet")
T.eq(HW.plan.get(1, "versicherung"), "keine", "Startwert")
T.ok(HW.plan.set(1, "versicherung", "voll"), "Wahl setzen")
T.ok(not HW.plan.set(1, "versicherung", "gibtsnicht"), "unbekannte Option abgelehnt")
T.eq(HW.plan.get(1, "versicherung"), "voll", "Wahl bleibt"); T.eq(HW.plan.get(2, "versicherung"), "keine", "anderer Hof unberuehrt")

-- Sicherheiten-Anpasser
HW.collateral.addAdjuster("probe", function(farmId, wert) return wert - 1000 end)
T.eq(g_currentMission.bankManager.creditService:getLiquidatedAssets(1), 199000, "Anpasser wirkt auf BC-Sicherheiten")
HW.collateral.addAdjuster("probe", function() error("kaputt") end)
T.eq(g_currentMission.bankManager.creditService:getLiquidatedAssets(1), 200000, "kaputter Anpasser: Originalwert bleibt")

-- ohne Fremd-Mods, mit nur einer: laedt ohne Fehler
for _, o in ipairs({ { rt = false, bc = false }, { rt = true, bc = false }, { rt = false, bc = true }, { rt = true, bc = true, rtFirst = true } }) do
    local M
    o.afterCore = function() M = Stub.probeModule(); HW.registerModule(M) end
    reloadMod(o)
    local ok, err = pcall(Stub.start)
    T.ok(ok, string.format("Start rt=%s bc=%s rtFirst=%s ohne Fehler: %s", tostring(o.rt), tostring(o.bc), tostring(o.rtFirst), tostring(err)))
    local ok2, err2 = pcall(Stub.nextMonth, 2)
    T.ok(ok2, "zwei Monatswechsel ohne Fehler: " .. tostring(err2))
    T.eq(HW.state(), "normal", "Zustand normal")
    T.eq(T.count(M.calls, "onMonth:4"), 1, "onMonth Monat 4 genau einmal")
    T.eq(T.count(M.calls, "onBankMonth:5"), 1, "onBankMonth Monat 5 genau einmal")
    T.ok(not T.logHas("WARNUNG"), "keine Warnung im Log")
end
