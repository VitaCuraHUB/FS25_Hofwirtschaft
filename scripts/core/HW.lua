-- FS25_Hofwirtschaft - Vertrag v3 (Bauplan 4.2; v2 und v3 = v1 plus Ergaenzungen, nichts entfernt oder umbenannt,
-- siehe MODULE-ANLEITUNG.md Abschnitte 8 und 9). Module programmieren NUR hiergegen.
-- Diese Datei gehoert dem Kern. Kein Modul aendert sie; Wuensche: scripts/<modul>/KERN-WUNSCH.md
-- Sprache: gueltig fuer Luau (Spiel) und Lua 5.1 (Offline-Tests). Nur ASCII.
--
-- S = nur Server, C = nur Client, SC = beide. Jeder Aufruf eines Moduls durch den Kern laeuft in pcall.

HW = {
    VERSION = "0.4.90",
    API = 3,
    modules = {},       -- id -> Definition
    moduleOrder = {},   -- Reihenfolge der Anmeldung
    moduleStatus = {},  -- id -> "an" | "aus: <Grund>"
    dir = g_currentModDirectory or "",
    modName = g_currentModName or "FS25_Hofwirtschaft",
}

HW.MODULE_IDS = { rl = true, pg = true, amt = true, bank = true, btr = true, probe = true }
HW.STATES = { normal = true, schutz = true, abgebaut = true }

HW._state = "normal"
HW._stateReason = ""
HW._warned = {}
HW._index = 1.0

local unpack = unpack or table.unpack

-- ------------------------------------------------------------------ Log

function HW.log(modulId, text)
    print(string.format("[Hofwirtschaft][%s] %s", tostring(modulId or "core"), tostring(text)))
end

-- meldet dieselbe Sache nur einmal je Sitzung
function HW.warnOnce(key, text)
    if HW._warned[key] then return false end
    HW._warned[key] = true
    HW.log("core", "WARNUNG " .. tostring(text))
    return true
end

-- ------------------------------------------------------------------ Seite

function HW.isServer()
    if g_currentMission ~= nil and g_currentMission.getIsServer ~= nil then
        return g_currentMission:getIsServer() == true
    end
    return g_server ~= nil
end

function HW.isClient()
    if g_dedicatedServer ~= nil then return false end
    if g_currentMission ~= nil and g_currentMission.getIsClient ~= nil then
        return g_currentMission:getIsClient() == true
    end
    return g_client ~= nil
end

-- ------------------------------------------------------------------ Betriebszustand

-- "normal" | "schutz" (nur Schutzschicht, bucht nichts) | "abgebaut"
function HW.state()
    return HW._state
end

function HW.stateReason()
    return HW._stateReason
end

-- Nur der Kern ruft das. "abgebaut" bleibt; aus "schutz" geht es in der Sitzung nicht zurueck nach "normal".
function HW.setState(state, reason)
    if not HW.STATES[state] then return false end
    if HW._state == state then return true end
    if HW._state == "abgebaut" then return false end
    if HW._state == "schutz" and state == "normal" then return false end
    HW._state = state
    HW._stateReason = tostring(reason or "")
    HW.log("core", "Betriebszustand: " .. state .. (reason and (" (" .. tostring(reason) .. ")") or ""))
    if HW.rt ~= nil and HW.rt.refresh ~= nil then pcall(HW.rt.refresh) end
    if HW.net ~= nil and HW.net.setState ~= nil and HW.isServer() then pcall(HW.net.setState, "core", 0) end
    return true
end

-- ------------------------------------------------------------------ Module

local CALLBACKS = { "onRegister", "onBankReady", "onStart", "onMonth", "onBankMonth", "onHour", "onSave", "onLoad",
    "reconcile", "encodeState", "applyState", "onAction", "selfTest", "teardown" }

-- Testversion? Schema 0.x.9y (dritte Stelle ab 90). Nur dann meldet sich das Probe-Modul des Kerns an.
function HW.isTestVersion()
    local third = tonumber(string.match(HW.VERSION, "^%d+%.%d+%.(%d+)")) or 0
    return third >= 90
end

-- Meldet ein Modul an (zur Skript-Ladezeit). Liefert true oder false, Grund.
function HW.registerModule(def)
    if type(def) ~= "table" then return false, "keine Tabelle" end
    local id = def.id
    if type(id) ~= "string" or not HW.MODULE_IDS[id] then
        HW.log("core", "Modul abgelehnt: unbekannte id '" .. tostring(id) .. "'")
        return false, "unbekannte id"
    end
    if HW.modules[id] ~= nil then
        HW.log("core", "Modul abgelehnt: '" .. id .. "' ist schon angemeldet")
        return false, "doppelt"
    end
    if type(def.reconcile) ~= "function" then
        HW.log("core", "Modul abgelehnt: '" .. id .. "' hat kein reconcile (Pflicht)")
        return false, "reconcile fehlt"
    end
    for _, name in ipairs(CALLBACKS) do
        if def[name] ~= nil and type(def[name]) ~= "function" then
            HW.log("core", "Modul abgelehnt: '" .. id .. "." .. name .. "' ist keine Funktion")
            return false, name .. " ist keine Funktion"
        end
    end
    def.bausteine = def.bausteine or {}
    def.needs = def.needs or {}
    def.saveVersion = tonumber(def.saveVersion) or 1
    HW.modules[id] = def
    HW.moduleOrder[#HW.moduleOrder + 1] = id
    HW.moduleStatus[id] = "an"
    local aus = {}
    for _, b in ipairs(def.bausteineAus or {}) do aus[b] = true end     -- Bausteine, die mit "aus" starten
    for _, b in ipairs(def.bausteine) do
        HW.settings.declareBaustein(b, id, aus[b])
    end
    for _, s in ipairs(def.settings or {}) do
        HW.settings.declare(s[1], s[2], s[3], s[4], s[5], id, s[6] == "server")
    end
    return true
end

-- Ruft eine Modulfunktion geschuetzt. Liefert ok, ergebnis. Fehler werden je Modul+Funktion einmal gemeldet.
function HW.call(id, fnName, ...)
    local def = HW.modules[id]
    if def == nil or type(def[fnName]) ~= "function" then return false, nil end
    local res = { pcall(def[fnName], ...) }
    if not res[1] then
        HW.warnOnce("call:" .. id .. ":" .. fnName, string.format("Modul %s.%s wirft: %s", id, fnName, tostring(res[2])))
        HW.lastError = string.format("%s.%s: %s", id, fnName, tostring(res[2]))
        return false, res[2]
    end
    return true, unpack(res, 2)
end

function HW.isModuleOn(id)
    return HW.moduleStatus[id] == "an"
end

-- Ruft fnName bei allen eingeschalteten Modulen (Reihenfolge der Anmeldung).
function HW.each(fnName, ...)
    for _, id in ipairs(HW.moduleOrder) do
        if HW.isModuleOn(id) then
            HW.call(id, fnName, ...)
        end
    end
end

-- Kontext, den jedes Modul in seinen Callbacks bekommt
function HW.ctx(id)
    return {
        modul = id,
        isServer = HW.isServer(),
        isClient = HW.isClient(),
        state = HW.state(),
        monat = HW.month(),
        phase = HW.access ~= nil and HW.access.phase or 0,
    }
end

-- Weitere Dateien eines Moduls nachladen (modDesc.xml kennt nur die eine Stub-Datei je Modul).
-- Aufruf im Modul: HW.include("bank", "BankScore.lua")  -> scripts/bank/BankScore.lua
HW.MODULE_DIRS = { rl = "richtlinien", pg = "programme", amt = "amt", bank = "bank", btr = "betrieb", probe = "core" }
function HW.include(id, fileName)
    local sub = HW.MODULE_DIRS[id]
    if sub == nil then return false end
    source(HW.dir .. "scripts/" .. sub .. "/" .. fileName)
    return true
end

-- ------------------------------------------------------------------ Zeit und Preisniveau

-- Fortlaufender Monat wie RedTape.getCumulativeMonth() (Monat = Periode + 2). SC
function HW.month()
    if HW.access ~= nil then
        local rtClass = HW.access.env("FS25_RedTape", "RedTape")
        if type(rtClass) == "table" and type(rtClass.getCumulativeMonth) == "function" then
            local ok, m = pcall(rtClass.getCumulativeMonth)
            if ok and type(m) == "number" then return m end
        end
    end
    local env = g_currentMission ~= nil and g_currentMission.environment or nil
    if env == nil then return 0 end
    local month = (env.currentPeriod or 1) + 2
    if month > 12 then month = month - 12 end
    local year = (env.currentYear or 1) - 1
    if month < 3 then year = year + 1 end
    return year * 12 + month
end

-- Kalendermonat 1..12 und Jahreszaehler zu einem fortlaufenden Monat
function HW.monthOfYear(monat)
    monat = monat or HW.month()
    return ((monat - 1) % 12) + 1
end

function HW.yearOf(monat)
    monat = monat or HW.month()
    return math.floor((monat - 1) / 12)
end

-- Preisniveau (V4). 1.0 ohne V4. SC (Client: vom Server gelieferter Stand)
function HW.index()
    return HW._index
end

-- S: nur Modul btr (V4) setzt das Preisniveau. Vertragsergaenzung, siehe ABWEICHUNGEN.md
function HW.setIndex(modulId, wert)
    wert = tonumber(wert)
    if wert == nil or wert <= 0 or not HW.isServer() then return false end
    if wert ~= HW._index then
        HW._index = wert
        HW.log(modulId, string.format("Preisniveau jetzt %.4f", wert))
        if HW.net ~= nil then HW.net.setState("core", 0) end
    end
    return true
end

-- ------------------------------------------------------------------ Faelligkeiten (B12) und Jahresbericht (S10)

HW.due = { providers = {}, order = {} }
HW.report = { providers = {}, order = {} }

local function addProvider(reg, modulId, fn)
    if type(fn) ~= "function" then return false end
    if reg.providers[modulId] == nil then reg.order[#reg.order + 1] = modulId end
    reg.providers[modulId] = fn
    return true
end

local function collect(reg, ...)
    local result = {}
    for _, modulId in ipairs(reg.order) do
        if HW.modules[modulId] == nil or HW.isModuleOn(modulId) then
            local ok, rows = pcall(reg.providers[modulId], ...)
            if ok and type(rows) == "table" then
                for _, row in ipairs(rows) do
                    if type(row) == "table" then
                        row.modul = modulId
                        result[#result + 1] = row
                    end
                end
            elseif not ok then
                HW.warnOnce("collect:" .. modulId, "Lieferant von " .. modulId .. " wirft: " .. tostring(rows))
            end
        end
    end
    return result
end

-- S: fn(farmId) -> { {monat=, text=, betrag=} }
function HW.due.add(modulId, fn) return addProvider(HW.due, modulId, fn) end
-- S: alle Faelligkeiten eines Hofs, nach Monat sortiert
-- Konvention fuer alle Module: monat = fortlaufender Monat, AN DESSEN Monatswechsel gebucht wird
-- ("diesen Monat faellig" = HW.month() + 1); betrag negativ = Abfluss, positiv = Gutschrift, 0 = reine Frist;
-- text = Textschluessel oder Zelle. Optional ersetzt = "hw_bank_due_steuer": diese Zeile ersetzt die Zeilen
-- mit dem genannten Text (z. B. liefert das Amt die Steuer nach Abzug der Vorauszahlungen).
function HW.due.collect(farmId)
    local rows = collect(HW.due, farmId)
    local ersetzt = {}
    for _, r in ipairs(rows) do
        if type(r.ersetzt) == "string" then ersetzt[r.ersetzt] = true end
    end
    for i = #rows, 1, -1 do
        if type(rows[i].text) == "string" and ersetzt[rows[i].text] then table.remove(rows, i) end
    end
    table.sort(rows, function(a, b) return (a.monat or 0) < (b.monat or 0) end)
    return rows
end

-- S: fn(farmId, jahr) -> { {text=, betrag=, hw=true} }
function HW.report.add(modulId, fn) return addProvider(HW.report, modulId, fn) end
function HW.report.collect(farmId, jahr) return collect(HW.report, farmId, jahr) end

-- ------------------------------------------------------------------ Sicherheiten (BC getLiquidatedAssets)

HW.collateral = { adjusters = {}, order = {} }

-- SC: fn(farmId, wert) -> neuer wert. Reihenfolge der Anmeldung.
function HW.collateral.addAdjuster(modulId, fn)
    if type(fn) ~= "function" then return false end
    if HW.collateral.adjusters[modulId] == nil then
        HW.collateral.order[#HW.collateral.order + 1] = modulId
    end
    HW.collateral.adjusters[modulId] = fn
    return true
end

function HW.collateral.apply(farmId, wert)
    if HW.state() ~= "normal" then return wert end
    for _, modulId in ipairs(HW.collateral.order) do
        if HW.isModuleOn(modulId) then
            local ok, neu = pcall(HW.collateral.adjusters[modulId], farmId, wert)
            if ok and type(neu) == "number" then
                wert = neu
            elseif not ok then
                HW.warnOnce("collateral:" .. modulId, "Sicherheiten-Anpasser von " .. modulId .. " wirft: " .. tostring(neu))
            end
        end
    end
    return wert
end

-- ------------------------------------------------------------------ Jahresplanung

HW.plan = { entries = {}, order = {}, choices = {} }   -- choices[farmId][key] = option

-- def = { key = "versicherung", optionen = {"keine","basis","voll"}, vorgabe = "wie_vorjahr", start = "keine" }
function HW.plan.register(modulId, def)
    if type(def) ~= "table" or type(def.key) ~= "string" or type(def.optionen) ~= "table" then return false end
    def.modul = modulId
    def.vorgabe = def.vorgabe or "wie_vorjahr"
    if HW.plan.entries[def.key] == nil then HW.plan.order[#HW.plan.order + 1] = def.key end
    HW.plan.entries[def.key] = def
    return true
end

-- SC: geltende Wahl. Ohne Wahl: Vorjahresstand bleibt, sonst def.start bzw. erste Option.
function HW.plan.get(farmId, key)
    local def = HW.plan.entries[key]
    if def == nil then return nil end
    local c = HW.plan.choices[farmId]
    if c ~= nil and c[key] ~= nil then return c[key] end
    return def.start or def.optionen[1]
end

-- S: Wahl setzen (kommt ueber HWActionEvent vom Hof oder aus einem Test)
function HW.plan.set(farmId, key, option)
    local def = HW.plan.entries[key]
    if def == nil then return false end
    local ok = false
    for _, o in ipairs(def.optionen) do
        if o == option then ok = true end
    end
    if not ok then return false end
    HW.plan.choices[farmId] = HW.plan.choices[farmId] or {}
    HW.plan.choices[farmId][key] = option
    return true
end

-- ------------------------------------------------------------------ Meldungen

HW.notices = { sammel = {} }   -- sammel[farmId] = { {textKey=, args=} }

-- S. stufe:
--   "sammel"   stille Zeile; erscheint nach dem Monatswechsel unter "Letzte Meldungen" der Uebersicht
--   "hinweis"  sofort, ruhige Einblendung (z. B. Antwort der Bank auf einen Antrag, Wirtschaftsnachricht)
--   "wichtig"  sofort, auffaellige Einblendung - nur fuer die Faelle aus Bauplan 2.2 "Meldungen"
-- Argumente werden beim CLIENT in dessen Sprache gesetzt: Text, der mit "hw_" oder "fillType_" beginnt, ist ein
-- Textschluessel; { geld = 1234 }, { monat = 27 }, { key = "hw_x", ... } wie in Menue-Zellen. Zahlen bleiben Zahlen.
--   "fenster"  sofort, als Fenster mit OK - fuer die Antwort auf eine Anfrage; ueber HW.notifyTo nur an den Anfrager
function HW.notify(farmId, stufe, textKey, ...)
    if stufe == "wichtig" or stufe == "hinweis" or stufe == "fenster" then
        if HW.net ~= nil then HW.net.sendNotice(farmId, stufe, textKey, { ... }) end
        return true
    end
    local list = HW.notices.sammel[farmId]
    if list == nil then
        list = {}
        HW.notices.sammel[farmId] = list
    end
    list[#list + 1] = { textKey = textKey, args = { ... } }
    return true
end

-- S: Meldung nur an EINE Verbindung (den Spieler, der gefragt hat). connection == nil (Einzelspieler, Test): an den Hof.
function HW.notifyTo(connection, farmId, stufe, textKey, ...)
    if HW.net == nil then return false end
    return HW.net.sendNotice(farmId, stufe, textKey, { ... }, connection)
end

-- ------------------------------------------------------------------ kleiner Kodierer fuer State-Texte

-- HW.codec.encode(wert) -> Text, HW.codec.decode(text) -> wert. Zahlen, Wahrheitswerte, Texte, Tabellen.
HW.codec = {}

local function enc(v, out)
    local t = type(v)
    if t == "number" then
        if v == math.floor(v) and math.abs(v) < 1e15 then
            out[#out + 1] = "n" .. string.format("%d", v) .. ";"
        else
            out[#out + 1] = "n" .. tostring(v) .. ";"
        end
    elseif t == "boolean" then
        out[#out + 1] = v and "b1;" or "b0;"
    elseif t == "string" then
        out[#out + 1] = "s" .. #v .. ":" .. v
    elseif t == "table" then
        local keys = {}
        for k in pairs(v) do
            if type(k) == "number" or type(k) == "string" then keys[#keys + 1] = k end
        end
        table.sort(keys, function(a, b)
            if type(a) == type(b) then return a < b end
            return type(a) == "number"
        end)
        out[#out + 1] = "t" .. #keys .. ";"
        for _, k in ipairs(keys) do
            enc(k, out)
            enc(v[k], out)
        end
    else
        out[#out + 1] = "b0;"
    end
end

function HW.codec.encode(v)
    local out = {}
    enc(v, out)
    return table.concat(out)
end

local function dec(s, pos)
    local c = string.sub(s, pos, pos)
    if c == "n" or c == "b" or c == "t" then
        local stop = string.find(s, ";", pos, true)
        if stop == nil then error("codec: ; fehlt") end
        local body = string.sub(s, pos + 1, stop - 1)
        if c == "n" then
            -- nur endliche Zahlen: "nan" und "inf" kaemen sonst als Rechenwert bis in die Module (Durchsicht S4)
            local zahl = tonumber(body)
            if zahl == nil or zahl ~= zahl or zahl == math.huge or zahl == -math.huge then error("codec: ungueltige Zahl") end
            return zahl, stop + 1
        end
        if c == "b" then return body == "1", stop + 1 end
        local n = tonumber(body)
        local t = {}
        pos = stop + 1
        for _ = 1, n do
            local k, v
            k, pos = dec(s, pos)
            v, pos = dec(s, pos)
            t[k] = v
        end
        return t, pos
    elseif c == "s" then
        local colon = string.find(s, ":", pos, true)
        if colon == nil then error("codec: : fehlt") end
        local len = tonumber(string.sub(s, pos + 1, colon - 1))
        return string.sub(s, colon + 1, colon + len), colon + len + 1
    end
    error("codec: unbekanntes Zeichen an Stelle " .. pos)
end

-- liefert wert oder nil, fehler
function HW.codec.decode(s)
    if type(s) ~= "string" or s == "" then return nil, "leer" end
    local ok, v = pcall(dec, s, 1)
    if not ok then return nil, v end
    return v
end
