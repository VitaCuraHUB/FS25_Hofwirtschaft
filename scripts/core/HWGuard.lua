-- FS25_Hofwirtschaft - Schutzschicht und RedTape-Eintraege (Bauplan 2.2). Gehoert dem Kern.
-- Die Schutzschicht haengt NUR an der Existenz der Zielfunktionen, nie an der Versionsnummer:
--   * alle IDs aus HWIds stehen IMMER in RTPolicies / RTSchemes (Server = Client), aktiv oder nicht
--   * Platzhalter-Metatable fuer unbekannte IDs ab 1001 (Spielstand aus einer neueren HW-Version)
--   * pcall um RTPolicySystem/RTSchemeSystem/RTTaxSystem/RTGrantSystem.periodChanged
--   * Text-Huellen RTPolicy.getName/getDescription/getReportDescription, RTScheme.getName/getDescription/getReportDescription
-- Abschalten eines Bausteins: Wahrscheinlichkeit 0 und evaluate im Leerlauf - die ID bleibt registriert.
-- G0-ABHAENGIG: Punkt 1 und 2 (sind RTPolicies/RTSchemes von HW aus erreichbar, und wann).
--   install() ist deshalb mehrfach aufrufbar: Skript-Ladezeit, loadMap, loadMission00Finished, vor onStartMission.
-- UNGETESTET im Spiel: alles hier; das Aufraeumen des Platzhalters ist ein eigener Vorschlag.

HW.rt = {
    policies = {},       -- id -> Definition des Moduls
    schemes = {},
    entries = { policy = {}, scheme = {} },   -- id -> Eintrag, der in RTs Tabelle steht
    installed = false,
    guardHooked = false,
    origDesired = nil,   -- RTPolicySystem.DESIRED_POLICY_COUNT vor HW (fuer den Abbau)
}

local G = HW.rt
local PLACEHOLDER_TEXT = "hw_core_platzhalter"

local POLICY_REQUIRED = { name = "string", probability = "number", evaluationInterval = "number",
    activate = "function", evaluate = "function" }
local SCHEME_REQUIRED = { name = "string", tiers = "table", duplicationKey = "string",
    selectionProbability = "number", initialise = "function", selected = "function", evaluate = "function" }

local function check(def, required)
    if type(def) ~= "table" then return "keine Tabelle" end
    for field, t in pairs(required) do
        if type(def[field]) ~= t then return "Pflichtfeld " .. field .. " fehlt oder ist kein " .. t end
    end
    return nil
end

local function register(kind, store, required, id, def)
    local e = HWIds.byId[id]
    if e == nil or e.art ~= kind then
        HW.log("core", string.format("Registrierung abgelehnt: %s ist keine feste %s-ID aus HWIds", tostring(id), kind))
        return false
    end
    local err = check(def, required)
    if err ~= nil then
        HW.log(e.modul, string.format("Registrierung %d abgelehnt: %s", id, err))
        return false
    end
    store[id] = def
    if G.installed then G.install() end
    return true
end

-- Module: feste ID aus HWIds. Pflichtfelder: name, probability, evaluationInterval, activate, evaluate
function G.registerPolicy(id, def)
    return register("policy", G.policies, POLICY_REQUIRED, id, def)
end

-- Pflichtfelder: name, tiers, duplicationKey, selectionProbability, initialise, selected, evaluate
function G.registerScheme(id, def)
    return register("scheme", G.schemes, SCHEME_REQUIRED, id, def)
end

-- Ist der Baustein zu dieser ID gerade fachlich aktiv?
function G.isActive(id)
    local e = HWIds.byId[id]
    if e == nil or HW.state() ~= "normal" then return false end
    if HW.modules[e.modul] == nil or not HW.isModuleOn(e.modul) then return false end
    return HW.settings.isOn(e.baustein)
end

-- jeder eigene Callback in RT-Definitionen laeuft in pcall
local function guarded(id, field, fn, fallback)
    return function(...)
        if not G.isActive(id) then return fallback end
        local res = { pcall(fn, ...) }
        if not res[1] then
            HW.warnOnce("rtcb:" .. id .. ":" .. field, string.format("Callback %s von %d wirft: %s", field, id, tostring(res[2])))
            return fallback
        end
        local unpackFn = unpack or table.unpack
        return unpackFn(res, 2)
    end
end

local function policyPlaceholder(id)
    return {
        id = id, hwPlaceholder = true,
        name = PLACEHOLDER_TEXT, description = PLACEHOLDER_TEXT, report_description = PLACEHOLDER_TEXT,
        probability = 0, periodicReward = 0, periodicPenalty = 0, evaluationInterval = 12,
        activate = function() end,
        evaluate = function() return {} end,
    }
end

local function schemePlaceholder(id)
    return {
        id = id, hwPlaceholder = true,
        name = PLACEHOLDER_TEXT, description = PLACEHOLDER_TEXT, report_description = PLACEHOLDER_TEXT,
        duplicationKey = "HW_PLATZHALTER_" .. tostring(id),
        tiers = {},                         -- in keiner Stufe waehlbar
        selectionProbability = 0, availabilityProbability = 0,
        initialise = function() end,
        selected = function() end,
        -- offenes Angebot verfallen lassen (RT: expiryMonth <= aktueller Monat)
        getExpiryMonth = function() return 0 end,
        -- aktives unbekanntes Programm beenden (eigener Vorschlag, UNGETESTET)
        evaluate = function(_, scheme)
            pcall(function()
                local ended = HW.access.env(HW.access.RT, "RTSchemeEndedEvent")
                if HW.isServer() and ended ~= nil and scheme ~= nil and g_client ~= nil then
                    g_client:getServerConnection():sendEvent(ended.new(scheme.id, scheme.farmId))
                end
            end)
        end,
    }
end

local function buildPolicy(id, def)
    local entry = {}
    for key, v in pairs(def) do entry[key] = v end
    entry.id = id
    entry.hwProbability = def.probability
    entry.description = def.description or def.name
    entry.report_description = def.report_description or def.name
    entry.activate = guarded(id, "activate", def.activate, nil)
    -- evaluate faengt selbst ab und liefert IMMER eine Tabelle (sonst bricht RT die Hof-Schleife ab)
    entry.evaluate = function(...)
        if not G.isActive(id) then return {} end
        local ok, report = pcall(def.evaluate, ...)
        if not ok then
            HW.warnOnce("rteval:" .. id, string.format("evaluate von Richtlinie %d wirft: %s", id, tostring(report)))
            return {}
        end
        if type(report) ~= "table" then return {} end
        return report
    end
    return entry
end

local function buildScheme(id, def)
    local entry = {}
    for key, v in pairs(def) do
        if type(v) == "function" then
            entry[key] = guarded(id, key, v, nil)
        else
            entry[key] = v
        end
    end
    if type(def.action) == "table" then
        entry.action = {}
        for key, v in pairs(def.action) do
            if type(v) == "function" then
                entry.action[key] = guarded(id, "action." .. key, v, key == "description" and "" or nil)
            else
                entry.action[key] = v
            end
        end
    end
    entry.id = id
    entry.hwSelection = def.selectionProbability
    entry.hwAvailability = def.availabilityProbability or 1
    entry.description = def.description or def.name
    entry.report_description = def.report_description or def.name
    return entry
end

local function setPlaceholderMeta(tbl, maker)
    if type(tbl) ~= "table" then return end
    local mt = getmetatable(tbl)
    if mt ~= nil and mt.__hwGuard then return end
    if mt ~= nil then return end      -- fremde Metatable nie ersetzen
    local cache = {}
    setmetatable(tbl, {
        __hwGuard = true,
        __index = function(_, key)
            if type(key) == "number" and key >= HWIds.MIN then
                if cache[key] == nil then
                    cache[key] = maker(key)
                    HW.warnOnce("unknownid:" .. key, "unbekannte ID " .. key .. " im Spielstand - Platzhalter eingesetzt")
                end
                return cache[key]
            end
            return nil
        end,
    })
end

local function fill(kind, tbl, defs, build, placeholder)
    if type(tbl) ~= "table" then return 0 end
    local n = 0
    for _, e in ipairs(HWIds.list) do
        if e.art == kind then
            local def = defs[e.id]
            local current = rawget(tbl, e.id)
            if def ~= nil then
                if current == nil or current.hwPlaceholder or current.hwDef ~= def then
                    local entry = build(e.id, def)
                    entry.hwDef = def
                    rawset(tbl, e.id, entry)
                    G.entries[kind][e.id] = entry
                end
            elseif current == nil then
                local entry = placeholder(e.id)
                rawset(tbl, e.id, entry)
                G.entries[kind][e.id] = entry
            end
            n = n + 1
        end
    end
    return n
end

-- Wahrscheinlichkeiten nach aktuellem Stand setzen (Baustein an/aus, Betriebszustand)
function G.refresh()
    local activePolicies = 0
    for id, entry in pairs(G.entries.policy) do
        if not entry.hwPlaceholder then
            local on = G.isActive(id)
            entry.probability = on and entry.hwProbability or 0
            if on and entry.hwProbability > 0 then activePolicies = activePolicies + 1 end
        end
    end
    for id, entry in pairs(G.entries.scheme) do
        if not entry.hwPlaceholder then
            local on = G.isActive(id)
            entry.selectionProbability = on and entry.hwSelection or 0
            entry.availabilityProbability = on and entry.hwAvailability or 0
        end
    end
    -- RT haelt genau DESIRED_POLICY_COUNT Richtlinien aktiv (10 Originale): Platz fuer die eigenen schaffen
    local ps = HW.access.env(HW.access.RT, "RTPolicySystem")
    if type(ps) == "table" and type(ps.DESIRED_POLICY_COUNT) == "number" then
        if G.origDesired == nil then
            G.origDesired = rawget(ps, "__hwOrigDesired") or ps.DESIRED_POLICY_COUNT
            rawset(ps, "__hwOrigDesired", G.origDesired)
        end
        ps.DESIRED_POLICY_COUNT = G.origDesired + activePolicies
    end
    return activePolicies
end

local function wrapProtected(cls, name, label)
    return HW.hooks.wrap(cls, name, "guard", function(orig, ...)
        local res = { pcall(orig, ...) }
        if not res[1] then
            HW.warnOnce("guard:" .. label, "Schutzschicht: " .. label .. " wirft: " .. tostring(res[2]))
            HW.rt.lastGuardError = label
            return nil
        end
        local unpackFn = unpack or table.unpack
        return unpackFn(res, 2)
    end, { label = label })
end

local function textHook(cls, clsName, method, indexField, tblName, field)
    return HW.hooks.wrap(cls, method, "guard", function(orig, self, ...)
        local id = self ~= nil and self[indexField] or nil
        if HWIds.isOurs(id) then
            local tbl = HW.access.env(HW.access.RT, tblName)
            local info = tbl ~= nil and tbl[id] or nil
            if info == nil then return "" end
            if field == "description" and type(info.descriptionFunction) == "function" then
                local ok, text = pcall(info.descriptionFunction, info, self)
                if ok and type(text) == "string" then return text end
            end
            local key = info[field] or info.name or PLACEHOLDER_TEXT
            local ok, text = pcall(function() return HW.monthShift(g_i18n:getText(key, HW.modName)) end)
            return ok and text or tostring(key)
        end
        local ok, text = pcall(orig, self, ...)
        if ok then return text end
        HW.warnOnce("text:" .. clsName .. "." .. method, "Schutzschicht: " .. clsName .. "." .. method .. " wirft: " .. tostring(text))
        return ""
    end, { label = clsName .. "." .. method })
end

-- Mehrfach aufrufbar. Liefert true, sobald RTs Tabellen erreichbar waren.
function G.install()
    local policies = HW.access.env(HW.access.RT, "RTPolicies")
    local schemes = HW.access.env(HW.access.RT, "RTSchemes")
    if type(policies) ~= "table" or type(schemes) ~= "table" then
        return false
    end
    local np = fill("policy", policies, G.policies, buildPolicy, policyPlaceholder)
    local ns = fill("scheme", schemes, G.schemes, buildScheme, schemePlaceholder)
    setPlaceholderMeta(policies, policyPlaceholder)
    setPlaceholderMeta(schemes, schemePlaceholder)

    if not G.guardHooked then
        local sys = { "RTPolicySystem", "RTSchemeSystem", "RTTaxSystem", "RTGrantSystem" }
        for _, name in ipairs(sys) do
            local cls = HW.access.env(HW.access.RT, name)
            if type(cls) == "table" then wrapProtected(cls, "periodChanged", name .. ".periodChanged") end
        end
        local policy = HW.access.env(HW.access.RT, "RTPolicy")
        if type(policy) == "table" then
            textHook(policy, "RTPolicy", "getName", "policyIndex", "RTPolicies", "name")
            textHook(policy, "RTPolicy", "getDescription", "policyIndex", "RTPolicies", "description")
            textHook(policy, "RTPolicy", "getReportDescription", "policyIndex", "RTPolicies", "report_description")
        end
        local scheme = HW.access.env(HW.access.RT, "RTScheme")
        if type(scheme) == "table" then
            textHook(scheme, "RTScheme", "getName", "schemeIndex", "RTSchemes", "name")
            textHook(scheme, "RTScheme", "getDescription", "schemeIndex", "RTSchemes", "description")
            textHook(scheme, "RTScheme", "getReportDescription", "schemeIndex", "RTSchemes", "report_description")
        end
        G.guardHooked = true
    end
    if not G.installed then
        G.installed = true
        HW.log("core", string.format("Schutzschicht aktiv: %d Richtlinien-IDs, %d Programm-IDs eingetragen (%s)",
            np, ns, HW.isServer() and "Server" or "Client"))
    end
    G.refresh()
    return true
end

-- R1: Huelle um die evaluate-Funktion einer (auch fremden) Richtlinie.
-- fn(orig, policyInfo, policy, farmId, tier) -> Berichtstabelle. Faengt ab, ruft bei eigenem Fehler das
-- Original und liefert immer eine Tabelle.
function G.wrapEvaluate(policyIndex, modulId, fn)
    local policies = HW.access.env(HW.access.RT, "RTPolicies")
    local info = type(policies) == "table" and rawget(policies, policyIndex) or nil
    if type(info) ~= "table" then
        HW.log(modulId, "wrapEvaluate: Richtlinie " .. tostring(policyIndex) .. " nicht gefunden")
        return false
    end
    return HW.hooks.wrap(info, "evaluate", modulId, fn, { ensureTable = true, label = "RTPolicies[" .. tostring(policyIndex) .. "].evaluate" })
end

-- ------------------------------------------------------------------ Reste der Testversionen
-- S: Das Probe-Modul (Richtlinie 1099, Programm 1199) gibt es nur in Testversionen. Alte Spielstaende tragen seine
-- Eintraege in RedTapes Zustand; sie werden beim Start einmal herausgenommen. Liefert Anzahl entfernt.
function G.purgeProbe()
    local rt = g_currentMission ~= nil and g_currentMission.RedTape or nil
    if type(rt) ~= "table" then return 0 end
    local ids = {}
    for _, e in ipairs(HWIds.list) do
        if e.modul == "probe" then ids[e.id] = true end
    end
    local n = 0
    local function sweep(list)
        for i = #list, 1, -1 do
            if ids[list[i].policyIndex or list[i].schemeIndex] then
                table.remove(list, i)
                n = n + 1
            end
        end
    end
    pcall(function() sweep(rt.PolicySystem.policies) end)
    pcall(function() for _, schemes in pairs(rt.SchemeSystem.availableSchemes) do sweep(schemes) end end)
    pcall(function()
        for _, schemes in pairs(rt.SchemeSystem.activeSchemesByFarm) do
            local keys = {}
            for key, scheme in pairs(schemes) do
                if ids[scheme.schemeIndex] then keys[#keys + 1] = key end
            end
            table.sort(keys, function(a, b) return tostring(a) > tostring(b) end)
            for _, key in ipairs(keys) do
                if type(key) == "number" then table.remove(schemes, key) else schemes[key] = nil end
                n = n + 1
            end
        end
    end)
    if n > 0 then HW.log("core", "Reste der Testversion aus RedTape entfernt: " .. n) end
    return n
end

-- ------------------------------------------------------------------ fremde Werte aendern (mit Rueckweg)

-- SC: Einen Wert in einer RT-Tabelle aendern, z. B. RedTapes eigene Kulturfoerderung stilllegen:
--   HW.rt.override("pg", "RTSchemes", 5, "availabilityProbability", 0)
-- Der Kern merkt sich den alten Wert und stellt ihn beim Abbau wieder her. Liefert true/false.
G.overrides = {}
function G.override(modulId, tableName, id, field, value)
    local tbl = HW.access.env(HW.access.RT, tableName)
    local target = tbl
    if id ~= nil and type(tbl) == "table" then target = rawget(tbl, id) end
    if type(target) ~= "table" then
        HW.log(modulId, string.format("override: %s[%s] nicht gefunden", tostring(tableName), tostring(id)))
        return false
    end
    local key = string.format("%s|%s|%s", tableName, tostring(id), tostring(field))
    if G.overrides[key] == nil then
        G.overrides[key] = { target = target, field = field, old = target[field], hadValue = target[field] ~= nil, modul = modulId }
    end
    target[field] = value
    return true
end

-- Abbau: veraenderte RT-Werte zuruecksetzen (Kern-Teil von hwAbbau)
function G.resetForeignValues()
    local ps = HW.access.env(HW.access.RT, "RTPolicySystem")
    if type(ps) == "table" and G.origDesired ~= nil then
        ps.DESIRED_POLICY_COUNT = G.origDesired
    end
    local n = 0
    for key, o in pairs(G.overrides) do
        o.target[o.field] = o.old
        G.overrides[key] = nil
        n = n + 1
    end
    G.refresh()     -- Sollzahl passend zum aktuellen Zustand (im Zustand "abgebaut": RTs eigener Wert)
    return n
end

-- Abbau, Sicherheitsnetz des Kerns (S): alles mit HW-IDs aus RedTapes Zustand nehmen, auch wenn ein Modul in
-- teardown etwas uebersehen hat. Aktive UND offene Eintraege, alle Stufen. Leihfahrzeuge gibt RedTapes eigenes
-- removeVehicles zurueck. Liefert Anzahl Richtlinien, offene Programme, aktive Programme.
-- UNGETESTET im Spiel. Der verbundene Client behaelt seine Eintraege bis zum Neuverbinden (RT hat kein Ereignis dafuer).
function G.purgeState()
    local rt = g_currentMission ~= nil and g_currentMission.RedTape or nil
    local np, no, na = 0, 0, 0
    if type(rt) ~= "table" then return np, no, na end
    pcall(function()
        local list = rt.PolicySystem.policies
        for i = #list, 1, -1 do
            if HWIds.isOurs(list[i].policyIndex) then
                table.remove(list, i)
                np = np + 1
            end
        end
    end)
    pcall(function()
        for _, schemes in pairs(rt.SchemeSystem.availableSchemes) do
            for i = #schemes, 1, -1 do
                if HWIds.isOurs(schemes[i].schemeIndex) then
                    table.remove(schemes, i)
                    no = no + 1
                end
            end
        end
    end)
    pcall(function()
        for _, schemes in pairs(rt.SchemeSystem.activeSchemesByFarm) do
            local keys = {}
            for key, scheme in pairs(schemes) do
                if HWIds.isOurs(scheme.schemeIndex) then keys[#keys + 1] = key end
            end
            table.sort(keys, function(a, b) return tostring(a) > tostring(b) end)
            for _, key in ipairs(keys) do
                local scheme = schemes[key]
                pcall(function() if scheme.removeVehicles ~= nil then scheme:removeVehicles() end end)
                if type(key) == "number" then table.remove(schemes, key) else schemes[key] = nil end
                na = na + 1
            end
        end
    end)
    return np, no, na
end
