-- Etappe 3 (Hofmenue): erst verwarnen, Post, sechs Gruppen, Felder-Bruecke, RedTapes Seite ausblenden
local function setup(o)
    o = o or {}
    o.rl = true
    reloadMod(o)
end
local function ereignisse(kind, farm, index)
    local n = 0
    for _, e in ipairs(Stub.rl.events) do
        if e.kind == kind and e.a[1] == (farm or 1) and (index == nil or e.a[2] == index) then n = n + 1 end
    end
    return n
end
local function regel(idx)
    return { policyIndex = idx, getName = function() return "Regel " .. idx end,
        getWarningCount = function() return g_currentMission.RedTape.PolicySystem:getWarningCountForFarmPolicy(1, idx) end }
end
local mist = { maxWarnings = 0, finePerViolation = 5000 }
local stroh = { maxWarnings = 1, finePerViolation = 50 }

-- ------------------------------------------------------------------ erst verwarnen, dann unveraendert
setup()
Stub.start()
local ps = g_currentMission.RedTape.PolicySystem
ps:WarnAndFine(mist, regel(8), 1, 5000, true)
T.eq(ereignisse("fine"), 0, "Mist: beim ersten Mal kein Bussgeld")
T.eq(ereignisse("warning"), 1, "sondern eine Verwarnung")
ps.warnings = {}                                  -- sauberer Monat: RedTape loescht die Verwarnung
ps:WarnAndFine(mist, regel(8), 1, 5000, true)
T.eq(ereignisse("fine"), 1, "danach gilt das Bussgeld unveraendert")
T.eq(Stub.rl.events[#Stub.rl.events].a[3], 5000, "in voller Hoehe")
-- zu viele Verstoesse auf einmal (skipWarning): erst verwarnen
ps:WarnAndFine(stroh, regel(3), 1, 1500, true)
T.eq(ereignisse("fine", 1, 3), 0, "Stroh, ueber der Schwelle: erst verwarnen")
T.eq(ereignisse("warning", 1, 3), 1, "Verwarnung vermerkt")
ps:WarnAndFine(stroh, regel(3), 1, 1500, true)
T.eq(ereignisse("fine", 1, 3), 1, "zweites Mal: Bussgeld")
-- normale Verwarnung von RedTape zaehlt als die erste
ps:WarnAndFine(stroh, regel(5), 1, 200, false)
T.eq(ereignisse("warning", 1, 5), 1, "RedTape verwarnt selbst")
ps.warnings = {}
ps:WarnAndFine(stroh, regel(5), 1, 900, true)
T.eq(ereignisse("fine", 1, 5), 1, "wer schon verwarnt war, zahlt sofort")
-- wer beim Einbau schon eine Verwarnung hat, bekommt nichts geschenkt
ps.warnings = { { farmId = 1, policyIndex = 4, warningCount = 1 } }
ps:WarnAndFine(stroh, regel(4), 1, 80, false)
T.eq(ereignisse("fine", 1, 4), 1, "alte Verwarnung: Bussgeld wie bisher")
-- unsere eigenen Regeln bleiben unberuehrt
ps:WarnAndFine({ maxWarnings = 0 }, regel(1003), 1, 2000, true)
T.eq(ereignisse("fine", 1, 1003), 1, "eigene Regel: unveraendert")

-- uebersteht den Neustart
ps.warnings = {}
ps:WarnAndFine(mist, regel(10), 1, 250, true)
Stub.save()
setup({ keepFiles = true })
Stub.start()
ps = g_currentMission.RedTape.PolicySystem
T.ok(HW.rl.state.gewarnt[1] ~= nil and HW.rl.state.gewarnt[1][10] == true and HW.rl.state.gewarnt[1][8] == true,
    "gemerkte Verwarnungen geladen")
ps:WarnAndFine(mist, regel(10), 1, 250, true)
T.eq(ereignisse("fine", 1, 10), 1, "nach dem Neustart keine zweite Gratis-Verwarnung")
HW.onFarmDeleted(1)
T.eq(HW.rl.state.gewarnt[1], nil, "geloeschter Hof: Merker weg")

-- ------------------------------------------------------------------ Post statt Ereignisprotokoll
setup()
Stub.start()
local E = Stub.RT
local PS = E.RTPolicySystem
local aufrufe = 0
PS.recordWarning = function() aufrufe = aufrufe + 1 end
PS.recordFine = function() aufrufe = aufrufe + 1 end
E.RTSchemePayoutEvent = { run = function() aufrufe = aufrufe + 1 end }
E.RTSchemes = { [1] = { name = "rt_policy_empty_straw" } }
HW.rl.postFertig = nil
T.ok(HW.rl.postHaken(), "Haken fuer die Post gesetzt")
local vor = #HW.notices(1)
PS.recordWarning({}, 1, 3)
PS.recordFine({}, 1, 3, -500)
E.RTSchemePayoutEvent.run({ farmId = 1, amount = 1200, scheme = { schemeIndex = 1 } })
T.eq(aufrufe, 3, "RedTapes eigene Funktionen laufen weiter")
local post = HW.notices(1)
T.eq(#post - vor, 3, "Verwarnung, Bussgeld und Geld stehen in der Post")
T.eq(post[#post - 2].key, "hw_rl_post_verwarnung", "Verwarnung")
T.eq(post[#post - 1].key, "hw_rl_post_bussgeld", "Bussgeld")
T.eq(post[#post].key, "hw_rl_post_geld", "Auszahlung")
local text = HW.net.noteText(post[#post - 1])
T.ok(string.find(text, "RT-Name 3", 1, true) ~= nil and string.find(text, "500", 1, true) ~= nil, "lesbar: " .. tostring(text))
PS.recordWarning({}, 1, 1003)
T.eq(#HW.notices(1) - vor, 3, "eigene Regeln melden schon selbst")

-- ------------------------------------------------------------------ sechs Gruppen
setup()
Stub.rl.addAcker(1, 3, 35, { [5] = "WHEAT" }, { "WHEAT", "WHEAT", "BARLEY" })
local stall = Stub.rl.addStall(1, 5)
stall.spec_husbandryFood = {}
Stub.start()
Stub.rl.keineEinfuehrung()
HW.menu.apply(1, HW.menu.encode(1))
local function eintraege()
    local t = {}
    for _, e in ipairs(HW.menu.entries(1, "hof", false)) do t[e.titel] = e end
    return t
end
local alle = eintraege()
local function X(key) return HW.menu.text(key) end
for _, g in ipairs(HW.rl.GRUPPEN) do T.ok(alle[X(g.key)] ~= nil, "Gruppe da: " .. g.key) end
T.ok(alle[X("hw_rl_t_5")] == nil, "keine einzelnen Regeln mehr in der Liste")
local amt = alle[X("hw_rl_amt_titel")]
T.ok(amt ~= nil and amt.text ~= "" and not string.find(amt.text, "%d"), "Stand beim Amt ohne Zahl")
local function zeilenUnter(e, kopf)
    local out, drin = {}, false
    for _, r in ipairs(e.rows) do
        if r.head then drin = r.c1 == kopf
        elseif drin then out[r.c1] = r.c2 end
    end
    return out
end
local stallE = alle[X("hw_rl_g_stall")]
local futter, streu = zeilenUnter(stallE, X("hw_rl_t_5")), zeilenUnter(stallE, X("hw_rl_t_3"))
T.ok(futter[X("hw_rl_u_verlangt")] ~= nil, "was verlangt wird steht da")
T.ok(string.find(futter[X("hw_rl_u_droht")] or "", "100", 1, true) ~= nil, "Betrag aus RedTape: " .. tostring(futter[X("hw_rl_u_droht")]))
T.ok(futter[X("hw_rl_col_naechste")] ~= nil, "naechste Pruefung")
T.eq(streu[X("hw_rl_u_stand")], X("hw_rl_u_nicht"), "Stall ohne Einstreu: betrifft euch nicht")
T.ok(streu[X("hw_rl_u_verlangt")] ~= nil, "die Anforderung bleibt sichtbar")
local platz = zeilenUnter(stallE, X("hw_rl_t_6"))
T.eq(platz[X("hw_rl_u_stand")], X("hw_rl_u_passt"), "Platz passt")
for _, e in pairs(alle) do
    for _, r in ipairs(e.rows or {}) do
        T.ok(not string.find(tostring(r.c2), "Punkte", 1, true), "keine Punkte: " .. tostring(r.c2))
    end
end
-- der Betrag folgt der Einstellung, nicht einem abgeschriebenen Text
g_currentMission.RedTape.PolicySystem.warnings = {}
Stub.RT.RTPolicies[5].finePerViolation = 777
HW.menu.apply(1, HW.menu.encode(1))
local neu = zeilenUnter(eintraege()[X("hw_rl_g_stall")], X("hw_rl_t_5"))
T.ok(string.find(neu[X("hw_rl_u_droht")] or "", "777", 1, true) ~= nil, "Betrag wird gelesen")

-- ------------------------------------------------------------------ Bruecke zu den Feldern
local dedi = g_dedicatedServer
g_dedicatedServer = nil
g_currentMission.hofMenu = nil
T.ok(HW.rl.bruecke(), "Bruecke angemeldet")
local zeilen = g_currentMission.hofMenu.feld.hw(1, 3)
T.eq(zeilen[1][1], X("hw_rl_feld_ernten"), "Letzte Ernten")
T.ok(string.find(zeilen[1][2], "WHEAT, WHEAT, BARLEY", 1, true) ~= nil, "in der Reihenfolge: " .. tostring(zeilen[1][2]))
T.eq(zeilen[2][2], X("hw_rl_u_pruefen"), "zweimal Weizen: bitte pruefen")
T.eq(#g_currentMission.hofMenu.feld.hw(1, 99), 0, "fremdes Feld: nichts")
T.eq(#g_currentMission.hofMenu.feld.hw(2, 3), 0, "fremder Hof: nichts")
g_dedicatedServer = {}
g_currentMission.hofMenu = nil
T.ok(not HW.rl.bruecke(), "nicht auf dem Dedicated Server")
g_dedicatedServer = dedi

-- ------------------------------------------------------------------ RedTapes Seite
g_dedicatedServer = nil
local seite, fragen = { name = "rt" }, 0
g_inGameMenu.menuRedTape = seite
g_inGameMenu.pageEnablingPredicates = { [seite] = function() fragen = fragen + 1; return true end }
g_inGameMenu.updatePages = function() error("updatePages darf nie gerufen werden") end
HW.rl.seiteFertig = nil
T.ok(HW.rl.seiteAusblenden(), "Predicate gehakt")
local function sichtbar() return g_inGameMenu.pageEnablingPredicates[seite]() end
HW.settings.set("R1", "rtSeiteZeigen", 0)
T.eq(HW.rl.seiteVersteckt(), HW.isModuleOn("amt") == true, "versteckt nur, wenn auch die Steuer bei uns steht")
local ist = HW.isModuleOn
HW.isModuleOn = function() return true end
T.eq(sichtbar(), false, "Seite ausgeblendet")
HW.settings.set("R1", "rtSeiteZeigen", 1)
T.eq(sichtbar(), true, "Schalter: wieder da")
HW.settings.set("R1", "rtSeiteZeigen", 0)
HW.isModuleOn = function(id) return id ~= "amt" end
T.eq(sichtbar(), true, "ohne unsere Steuerkarte bleibt die Seite")
HW.isModuleOn = function(id) return id ~= "pg" end
T.eq(sichtbar(), true, "ohne unsere Foerderseite bleibt die Seite")
HW.isModuleOn = ist
-- Schalter in der Verwaltung
local gefunden
for _, e in ipairs(HW.menu.entries(1, "admin", true)) do
    if e.titel == X("hw_rl_seite_titel") then gefunden = e end
end
T.ok(gefunden ~= nil and gefunden.actions[1] ~= nil, "Schalter steht in der Verwaltung")
for _, e in ipairs(HW.menu.entries(1, "hof", false)) do
    T.ok(e.titel ~= X("hw_rl_seite_titel"), "nicht fuer alle")
end
