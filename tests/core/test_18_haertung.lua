-- Haertung fuer 1.0: Speicherfehler (pk-09), Monat vor dem Start (pk-10), nan (pk-12), doppelte Meldung (pk-13),
-- Blockzahl (pk-15/MP-11), Blockgrenze (MP-12), Zeitraffer (pk-18), Testhilfen (pk-04), Rechte (MP-03, MP-10),
-- Einstellungs-Uebergang (vs-10), Probe-Reste (vs-11), Modul-Grund (vs-15), Rueckbuchung, Hofleiter
local P
local function setup(o)
    o = o or {}
    o.afterCore = function() P = Stub.probeModule(o.extra); HW.registerModule(P) end
    reloadMod(o)
    if o.vorStart ~= nil then o.vorStart() end
    Stub.start()
end
local function texte(conn)
    local list = {}
    for _, p in ipairs(conn.sent) do
        if p.className == "HWNoticeEvent" then list[#list + 1] = p.event.textKey end
    end
    return table.concat(list, " ")
end

-- ------------------------------------------------------------------ Speichern darf nie still scheitern
setup()
local admin, gast = Stub.newConnection(1, true), Stub.newConnection(1, false)
Stub.readOnly = true
Stub.save()
T.ok(T.logHas("Speichern gescheitert"), "Logzeile")
T.ok(string.find(texte(admin), "hw_core_speichern_fehler", 1, true) ~= nil, "Admin bekommt eine Meldung")
T.eq(string.find(texte(gast), "hw_core_speichern_fehler", 1, true), nil, "Gast nicht")
local n = #admin.sent
Stub.save()
T.eq(#admin.sent, n, "nur einmal je Sitzung")
Stub.readOnly = false

setup({ extra = { onSave = function() error("kaputt") end } })
local writes = Stub.writes or 0
Stub.save()
T.eq(Stub.writes or 0, writes, "Modul kann nicht speichern: die alte Datei bleibt, keine halbe")
T.ok(T.logHas("Speichern gescheitert"), "mit Logzeile")

-- ------------------------------------------------------------------ Monatswechsel vor dem Spielstart
local laeufe = 0
reloadMod{ afterCore = function() P = Stub.probeModule({ onMonth = function() laeufe = laeufe + 1 end }); HW.registerModule(P) end }
T.eq(HW.monthRun.runMonth(), 0, "vor dem Start wird nichts gerechnet")
T.eq(laeufe, 0, "kein onMonth")
Stub.start()
Stub.nextMonth()
T.eq(laeufe, 1, "danach normal")
T.eq(HW.monthRun.running, 0, "Zaehler wieder bei 0")

-- ------------------------------------------------------------------ Kodierer
local t = HW.codec.decode(HW.codec.encode({ a = 0 / 0, b = math.huge, c = -math.huge, d = 2 }))
T.ok(type(t) == "table", "nan und inf machen den Zustand nicht unlesbar")
T.eq(t.a, 0, "nan als 0"); T.eq(t.b, 0, "inf als 0"); T.eq(t.d, 2, "Rest bleibt")

-- ------------------------------------------------------------------ Netz
setup()
local lang = string.rep("a", 883) .. string.rep("\195\188", 30)
HW.menu.encode = function() return lang end
local c = Stub.newConnection(1, false)
HW.net.setState("menu", 1)
local p = c.sent[#c.sent]
local stuecke = {}
for _, item in ipairs(p.stream.items) do
    if item[1] == "s" then stuecke[#stuecke + 1] = item[2] end
end
for i = 2, #stuecke do      -- erster String ist die Modul-Id
    local b = string.byte(stuecke[i], 1)
    T.ok(b == nil or b < 128 or b > 191, "kein Block beginnt mitten in einem Umlaut")
end
T.eq(table.concat(stuecke, "", 2), lang, "und nichts geht verloren")

local ran = 0
local altRun = HW.net.runAction
HW.net.runAction = function() ran = ran + 1 end
local ev = HWActionEvent.emptyNew()
ev:readStream({ items = { { "s", "probe" }, { "s", "x" }, { "i", 1000000 } }, pos = 1 }, c)
ev:readStream({ items = { { "s", "probe" }, { "s", "x" }, { "i", -1 } }, pos = 1 }, c)
T.eq(ran, 0, "unsinnige Blockzahl: Ereignis verworfen")
T.ok(T.logHas("Textbloecken verworfen"), "mit Logzeile")
HW.net.runAction = altRun

-- Einzelspieler / Host: die eigene Verbindung bekommt jede Meldung nur einmal
setup({ dedicated = false })
local eigen = Stub.newConnection(1, true)
eigen.getIsLocal = function() return true end
local vorher = #HW.net.notices
HW.notify(1, "hinweis", "hw_core_abgebaut", "x")
T.eq(#HW.net.notices - vorher, 1, "lokal genau einmal zugestellt")
T.eq(string.find(texte(eigen), "hw_core_abgebaut", 1, true), nil, "nicht zusaetzlich ueber die eigene Verbindung")

-- ------------------------------------------------------------------ Zeitraffer aus dem Spielstand
setup({ vorStart = function() g_currentMission.missionInfo.timeScale = HW.monthRun.FF_SCALE end })
T.eq(g_currentMission.missionInfo.timeScale, 1, "haengengebliebener Zeitraffer wird zurueckgestellt")
g_currentMission.missionInfo.timeScale = 5

-- ------------------------------------------------------------------ fertige Version: keine Testhilfen
setup({ testVersion = false })
T.ok(not HW.isTestVersion(), "als fertige Version geladen")
local chef = Stub.newConnection(1, true)
for _, name in ipairs({ "test", "zeitraffer", "monat" }) do
    T.eq(HW.net.runAction("core", name, { "probe", "buchen" }, 1, true, chef), false, name .. " ist gesperrt")
end
T.eq(HW.net.runAction("core", "wert", { "core", "introMonate", 0 }, 1, true, chef), false, "Einfuehrung nicht abschaltbar")
T.eq(HW.settings.get("core", "introMonate"), 3, "bleibt 3")
T.eq(HW.net.runAction("probe", "test", { "x" }, 1, true, chef), false, "Modul-Testfaelle gesperrt")

-- ------------------------------------------------------------------ Rechte
local getan = 0
setup({ extra = { onAction = function() getan = getan + 1; return true end } })
HW.plan.register("probe", { key = "paket", optionen = { "a", "b" } })
local arm = Stub.newConnection(1, false)
arm.verboten = { transferMoney = true }
T.eq(HW.net.runAction("core", "plan", { "paket", "b" }, 1, false, arm), false, "Jahresplanung ohne Recht: nein")
T.eq(HW.plan.get(1, "paket"), "a", "nichts geaendert")
T.ok(string.find(texte(arm), "hw_core_recht_plan", 1, true) ~= nil, "mit Antwort nur an ihn")
local reich = Stub.newConnection(1, false)
HW.net.runAction("core", "plan", { "paket", "b" }, 1, false, reich)
T.eq(HW.plan.get(1, "paket"), "b", "mit Recht: ja")
local zuschauer = Stub.newConnection(14, false)
T.eq(HW.net.runAction("probe", "x", {}, 0, false, Stub.newConnection(0, false)), false, "Hof 0 loest nichts aus")
T.eq(HW.net.runAction("probe", "x", {}, 14, false, zuschauer), false, "Zuschauer auch nicht")
T.eq(HW.net.runAction("core", "plan", { "paket", "a" }, 14, false, zuschauer), false, "und plant nicht")
T.eq(getan, 0, "kein Modulaufruf")
HW.net.runAction("probe", "x", {}, 1, false, reich)
T.eq(getan, 1, "Mitglied eines Hofs: ja")
HW.wichtig(1, "hw_core_abgebaut", "q")
T.ok(HW.net.runAction("core", "gelesen", {}, 1, false, reich), "gelesen")
T.ok(HW.notices(1)[1].gelesen, "vermerkt")

-- Hofleiter
T.ok(HW.net.isFarmManager(nil, 1), "ohne Verbindung (Server selbst): ja")
local leiter = Stub.newConnection(1, false); leiter.userId = 7
local helfer = Stub.newConnection(1, false); helfer.userId = 8
local farm = g_farmManager:getFarmById(1)
farm.userIdToPlayer = { [7] = { isFarmManager = true }, [8] = { isFarmManager = false } }
T.ok(HW.net.isFarmManager(leiter, 1), "Hofleiter")
T.ok(not HW.net.isFarmManager(helfer, 1), "Helfer nicht")

-- ------------------------------------------------------------------ Rueckbuchung
setup()
HW.money.registerKind("probe_vorschuss", { stat = "vehicleRunningCost", leitplanke = "bussgeld" })
local konto = g_farmManager:getFarmById(1).money
HW.monthRun.running = 1
T.eq(HW.money.bookRueck(1, 500, "probe_vorschuss"), 500, "Rueckbuchung")
HW.monthRun.running = 0
T.eq(g_farmManager:getFarmById(1).money, konto + 500, "auf dem Konto")
T.eq(HW.money.bookRueck(9, 500, "probe_vorschuss"), 0, "ohne Hof: nichts")

-- ------------------------------------------------------------------ Modul-Grund als Klartext
setup({ rtVersion = "9.9.9.9", extra = { needs = { redTape = true, bankCredit = false } } })
T.ok(not HW.isModuleOn("probe"), "unbekannte Version: Modul aus")
local g = HW.modulGrund("probe")
T.eq(g and g.key, "hw_core_grund_version", "Grund als Zelle")
T.eq(g and g[2], "9.9.9.9", "mit Version")
setup()
T.eq(HW.modulGrund("probe"), nil, "laeuft: kein Grund")
T.eq(HW.modulGrund("gibtsnicht").key, "hw_core_grund_fehlt_modul", "unbekanntes Modul")
HW.settings.setModule("probe", false)
T.eq(HW.modulGrund("probe").key, "hw_core_grund_aus", "abgeschaltet")

-- ------------------------------------------------------------------ Einstellungsdatei aus der Testversion
setup()
HW.settings.set("core", "introMonate", 0)
HW.settings.setModule("probe", false)
local pfad = select(2, HW.settings.path())
VFS[pfad]["hofwirtschaft#stand"] = nil          -- so sah die Datei bis 0.4.93 aus
setup({ keepFiles = true })
T.eq(HW.settings.get("core", "introMonate"), 3, "Testwert wandert nicht mit")
T.ok(not HW.isModuleOn("probe"), "Modulschalter bleibt")
T.ok(T.logHas("Einstellungsdatei aus einer Testversion"), "mit Logzeile")
T.eq(VFS[pfad]["hofwirtschaft#stand"], HW.settings.STAND, "Datei neu gestempelt")
HW.settings.set("core", "introMonate", 5)
setup({ keepFiles = true })
T.eq(HW.settings.get("core", "introMonate"), 5, "danach gilt wieder, was der Admin setzt")

-- ------------------------------------------------------------------ Reste der Testversion in RedTape
setup({ testVersion = false, vorStart = function()
    Stub.rtSavedPolicies = { 1099, 1 }
    Stub.rtSavedOffers = { 1199 }
    Stub.rtSavedActive = { 1199 }
end })
local rt = g_currentMission.RedTape
local ids = {}
for _, x in ipairs(rt.PolicySystem.policies) do ids[#ids + 1] = x.policyIndex end
T.eq(table.concat(ids, ","), "1", "1099 entfernt, RT-Richtlinie bleibt")
for _, x in ipairs(rt.SchemeSystem.availableSchemes[1]) do T.ok(x.schemeIndex ~= 1199, "Angebot 1199 entfernt") end
T.eq(#rt.SchemeSystem.activeSchemesByFarm[1], 0, "aktives 1199 entfernt")
T.ok(T.logHas("Reste der Testversion aus RedTape entfernt: 3"), "mit Logzeile")
