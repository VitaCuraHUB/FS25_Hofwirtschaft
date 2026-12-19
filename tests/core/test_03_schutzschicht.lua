-- Schutzschicht: IDs immer vollstaendig, Platzhalter, pcall um RTs Monatslauf, Texte, an/aus
local P
local function setup(o)
    o = o or {}
    o.afterCore = function()
        P = Stub.probeModule({ needs = { redTape = true } })
        P.onRegister = function(ctx)
            HW.rt.registerPolicy(1099, { name = "hw_core_titel", probability = 0.5, evaluationInterval = 1,
                activate = function() P.activated = true end,
                evaluate = function(info, policy, farmId, tier)
                    P.evals = (P.evals or 0) + 1
                    if P.evalThrows then error("Modul-evaluate wirft") end
                    return { { cell1 = "hw", cell2 = farmId, cell3 = "" } }
                end })
            HW.rt.registerScheme(1199, { name = "hw_core_titel", tiers = { [1] = {} }, duplicationKey = "PROBE",
                selectionProbability = 1, initialise = function() end, selected = function() end,
                evaluate = function() P.schemeEvals = (P.schemeEvals or 0) + 1 end,
                descriptionFunction = function() return "eigene Beschreibung" end,
                action = { confirm = function() error("confirm wirft") end, description = function() return "Kaufen" end } })
        end
        HW.registerModule(P)
    end
    reloadMod(o)
end

for _, rtFirst in ipairs({ false, true }) do
    setup({ rtFirst = rtFirst })
    local label = rtFirst and " (RedTape zuerst geladen)" or " (Hofwirtschaft zuerst geladen)"
    if rtFirst then
        T.ok(rawget(Stub.RT.RTPolicies, 1002) ~= nil, "IDs stehen schon zur Skript-Ladezeit in RTPolicies" .. label)
    end
    Stub.start()
    local np, ns = 0, 0
    for _, e in ipairs(HWIds.list) do
        local tbl = e.art == "policy" and Stub.RT.RTPolicies or Stub.RT.RTSchemes
        if rawget(tbl, e.id) ~= nil then if e.art == "policy" then np = np + 1 else ns = ns + 1 end end
    end
    T.eq(np, 5, "alle 5 Richtlinien-IDs eingetragen" .. label)
    T.eq(ns, 64, "alle 64 Programm-IDs eingetragen" .. label)
    T.ok(Stub.RT.RTPolicies[1002].hwPlaceholder, "nicht angemeldete ID ist Platzhalter")
    T.eq(Stub.RT.RTPolicies[1002].probability, 0, "Platzhalter wird nie gezogen")
    T.ok(not Stub.RT.RTPolicies[1099].hwPlaceholder, "angemeldete Richtlinie ist echt" .. label)
    T.eq(Stub.RT.RTPolicies[1099].probability, 0.5, "Wahrscheinlichkeit des Moduls")
    T.eq(Stub.RT.RTPolicySystem.DESIRED_POLICY_COUNT, 2, "Platz fuer die eigene Richtlinie (1 Original + 1)")
    T.eq(Stub.RT.RTPolicies[1].probability, 0.8, "RT-Original unberuehrt")
end

-- zwei Monatswechsel: eigene Richtlinie wird aktiviert und geprueft, RT laeuft durch
setup()
Stub.start()
Stub.nextMonth(2)
local rt = g_currentMission.RedTape
T.eq(#rt.PolicySystem.policies, 2, "Original und eigene Richtlinie aktiv")
T.ok(P.activated, "activate des Moduls lief")
T.ok((P.evals or 0) >= 2, "evaluate des Moduls lief fuer beide Hoefe")
T.eq(T.count(Stub.rtLog, "reset"), 2, "RTs Monatszaehler werden jeden Monat zurueckgesetzt")

-- eigenes evaluate wirft: Tabelle, zweiter Hof wird trotzdem geprueft, Stichtag rueckt weiter
P.evalThrows = true
P.evals = 0
local pol = rt.PolicySystem.policies[2]
local before = pol.evaluationCount
Stub.nextMonth()
T.eq(P.evals, 2, "beide Hoefe geprueft, obwohl evaluate wirft")
T.eq(pol.evaluationCount, before + 1, "Stichtag verschiebt sich nicht")
T.eq(type(pol.evaluationReports[2]), "table", "Bericht ist eine Tabelle")
T.ok(not T.logHas("RedTape Error"), "RT sieht keinen Fehler")
P.evalThrows = false

-- Texte: eigene IDs aus der eigenen Mod-Umgebung, fremde unveraendert
T.eq(pol:getName(), "Hofwirtschaft", "Name der eigenen Richtlinie")
T.eq(rt.PolicySystem.policies[1]:getName(), "Missing 'rt_policy_a' in l10n", "RT-Text laeuft wie vorher durch RTs Weg (Attrappe ohne globalen Text)")
local s = Stub.RT.RTScheme.new(1199, 1)
T.eq(s:getName(), "Hofwirtschaft", "Name des eigenen Programms")
T.eq(s:getDescription(), "eigene Beschreibung", "descriptionFunction des Moduls")
T.eq(Stub.RT.RTScheme.new(1150, 1):getName(), "Hofwirtschaft (nicht aktiv)", "Platzhalter-Text")
T.eq(g_i18n:getText("hw_core_titel"), "Hofwirtschaft", "hw_-Texte ohne Mod-Umgebung aufloesbar")
-- Callbacks in pcall
local ok = pcall(Stub.RT.RTSchemes[1199].action.confirm)
T.ok(ok, "action.confirm des Moduls wirft nicht nach aussen")
T.eq(Stub.RT.RTSchemes[1199].action.description(), "Kaufen", "action.description liefert den Text")

-- unbekannte ID (neuere HW-Version im Spielstand): Platzhalter statt Fehler
T.eq(Stub.RT.RTPolicies[1050].probability, 0, "unbekannte Richtlinien-ID liefert Platzhalter")
T.eq(Stub.RT.RTSchemes[1180].selectionProbability, 0, "unbekannte Programm-ID liefert Platzhalter")
T.eq(Stub.RT.RTPolicies[50], nil, "IDs unter 1001 bleiben nil")
T.eq(Stub.RT.RTPolicy.new(1050):getName(), "Hofwirtschaft (nicht aktiv)", "Text zur unbekannten ID")
local n = 0
for _ in pairs(Stub.RT.RTPolicies) do n = n + 1 end
T.eq(n, 6, "pairs() sieht nur echte Eintraege (1 Original + 5 HW)")

-- Baustein aus: ID bleibt, Wahrscheinlichkeit 0, evaluate im Leerlauf; wieder an: wie vorher
HW.settings.setOn("K0", false)
T.ok(rawget(Stub.RT.RTPolicies, 1099) ~= nil, "aus: ID bleibt registriert")
T.eq(Stub.RT.RTPolicies[1099].probability, 0, "aus: Wahrscheinlichkeit 0")
T.eq(Stub.RT.RTSchemes[1199].selectionProbability, 0, "aus: Programm nicht mehr waehlbar")
T.eq(Stub.RT.RTPolicySystem.DESIRED_POLICY_COUNT, 1, "aus: RTs Sollzahl wieder wie vorher")
P.evals = 0
Stub.nextMonth()
T.eq(P.evals, 0, "aus: evaluate im Leerlauf")
T.eq(type(pol.evaluationReports[1]), "table", "aus: Bericht bleibt eine Tabelle")
HW.settings.setOn("K0", true)
T.eq(Stub.RT.RTPolicies[1099].probability, 0.5, "wieder an: Wahrscheinlichkeit zurueck")
T.eq(Stub.RT.RTPolicies[1099].id, 1099, "IDs unveraendert")

-- RT wirft im Monatslauf: die anderen Systeme, das Zuruecksetzen und HWs Monatslauf laufen trotzdem
setup()
Stub.start()
Stub.rtPolicySystemThrows = true
Stub.rtLog = {}
local ok2, err2 = pcall(Stub.nextMonth)
T.ok(ok2, "Monatswechsel bricht nicht ab: " .. tostring(err2))
T.eq(table.concat(Stub.rtLog, ","), "schemes,tax,grant,reset,collectAll", "Steuer, Zuschuesse und Zuruecksetzen laufen")
T.eq(T.count(P.calls, "onMonth:4"), 1, "HW-Monatslauf lief")
T.ok(T.logHas("Schutzschicht: RTPolicySystem.periodChanged wirft"), "Fehler gemeldet")

-- T4: Fremd-Version nicht freigegeben, Spielstand enthaelt HW-IDs -> Monatslauf laeuft, fachlich aus
setup({ rtVersion = "1.0.4.0" })
Stub.rtSavedPolicies = { 1, 1099, 1002 }
Stub.rtSavedOffers = { 1199, 1150 }
Stub.rtSavedActive = { 1161 }
Stub.start()
T.eq(HW.moduleStatus.probe, "aus: Version von RedTape nicht freigegeben", "Modul fachlich aus")
T.eq(T.count(P.calls, "onRegister"), 0, "onRegister lief nicht")
T.ok(HW.rt.installed, "Schutzschicht trotzdem aktiv")
Stub.rtLog = {}
local ok3, err3 = pcall(Stub.nextMonth, 2)
T.ok(ok3, "zwei Monatswechsel mit HW-IDs im Spielstand: " .. tostring(err3))
T.eq(T.count(Stub.rtLog, "reset"), 2, "RTs Monatslauf vollstaendig")
T.ok(not T.logHas("RedTape Error"), "kein RT-Fehler")
T.eq(T.count(Stub.rtLog, "expired:1199"), 1, "offenes HW-Angebot verfaellt (Platzhalter)")
T.eq(T.count(Stub.rtLog, "expired:1150"), 1, "offenes Angebot mit Platzhalter-ID verfaellt")
T.eq(#Stub.toServer, 2, "aktives Platzhalter-Programm wird je Monat zum Beenden gemeldet")
T.eq(Stub.toServer[1].event.rtEnded, "s1161", "Ende-Ereignis fuer das richtige Programm")
T.eq(T.count(P.calls, "onMonth:4"), 0, "Modul bekommt keinen Monatslauf")

-- wrapEvaluate (R1) auf ein RT-Original
setup()
Stub.start()
local seen
T.ok(HW.rt.wrapEvaluate(1, "probe", function(orig, info, policy, farmId, tier)
    seen = farmId
    if P.schonfrist then return { { cell1 = "Schonfrist" } } end
    return orig(info, policy, farmId, tier)
end), "wrapEvaluate gesetzt")
T.eq(Stub.RT.RTPolicies[1].evaluate(Stub.RT.RTPolicies[1], {}, 1, 1)[1].cell1, "orig", "Original laeuft durch die Huelle")
P.schonfrist = true
T.eq(Stub.RT.RTPolicies[1].evaluate(Stub.RT.RTPolicies[1], {}, 2, 1)[1].cell1, "Schonfrist", "Schonfrist: Original nicht gerufen, Bericht ist Tabelle")
HW.rt.wrapEvaluate(1, "probe", function() error("R1 wirft") end)
T.eq(Stub.RT.RTPolicies[1].evaluate(Stub.RT.RTPolicies[1], {}, 1, 1)[1].cell1, "orig", "Fehler im Modul: Original laeuft")
Stub.rtPolicy1Throws = true
local okE, resE = pcall(Stub.RT.RTPolicies[1].evaluate, Stub.RT.RTPolicies[1], {}, 1, 1)
T.ok(okE and type(resE) == "table", "auch wenn das Original wirft: Tabelle")
T.ok(not HW.rt.wrapEvaluate(77, "probe", function() end), "unbekannte Richtlinie: false")

-- Registrierung prueft Pflichtfelder und feste IDs
T.ok(not HW.rt.registerPolicy(1002, { name = "x" }), "Pflichtfelder fehlen: abgelehnt")
T.ok(not HW.rt.registerPolicy(1234, { name = "x", probability = 1, evaluationInterval = 1, activate = function() end, evaluate = function() end }), "ID nicht in HWIds: abgelehnt")
T.ok(not HW.rt.registerScheme(1002, {}), "Richtlinien-ID als Programm: abgelehnt")

-- Mod-Umgebung nicht erreichbar (G0 Punkt 1 negativ): kein Fehler, Schutzschicht meldet sich nicht
reloadMod{ envAccess = false, afterCore = function() P = Stub.probeModule(); HW.registerModule(P) end }
local ok4, err4 = pcall(function() Stub.start(); Stub.nextMonth() end)
T.ok(ok4, "ohne Zugriff auf die Mod-Umgebung: Start und Monat ohne Fehler: " .. tostring(err4))
T.ok(not HW.rt.installed, "Schutzschicht nicht installiert (Abbruchkriterium fuer Modul 1 und 2 sichtbar)")
T.eq(T.count(P.calls, "onMonth:4"), 1, "Monatslauf ueber den Rueckfall (eigenes Abo)")
