-- FS25_Hofwirtschaft - Vertrag v3 (Bauplan 4.2; v2 und v3 = v1 plus Ergaenzungen, nichts entfernt oder umbenannt,
-- siehe MODULE-ANLEITUNG.md Abschnitte 8 und 9). Module programmieren NUR hiergegen.
-- Diese Datei gehoert dem Kern. Kein Modul aendert sie; Wuensche: scripts/<modul>/KERN-WUNSCH.md
-- Sprache: gueltig fuer Luau (Spiel) und Lua 5.1 (Offline-Tests). Nur ASCII.
--
-- S = nur Server, C = nur Client, SC = beide. Jeder Aufruf eines Moduls durch den Kern laeuft in pcall.

HW = {
    VERSION = "1.13.0",
    API = 3,
    modules = {},       -- id -> Definition
    moduleOrder = {},   -- Reihenfolge der Anmeldung
    moduleStatus = {},  -- id -> "an" | "aus: <Grund>"
    dir = g_currentModDirectory or "",
    modName = g_currentModName or "FS25_Hofwirtschaft",
}

HW.MODULE_IDS = { rl = true, pg = true, amt = true, bank = true, btr = true, brett = true, jahr = true, probe = true }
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
    if HW.heute ~= nil and HW.heute.installServer ~= nil then pcall(HW.heute.installServer) end
    if HW.net ~= nil and HW.net.setState ~= nil and HW.isServer() then pcall(HW.net.setState, "core", 0) end
    return true
end

-- ------------------------------------------------------------------ Module

local CALLBACKS = { "onRegister", "onBankReady", "onStart", "onMonth", "onBankMonth", "onHour", "onSave", "onLoad",
    "reconcile", "encodeState", "applyState", "onAction", "selfTest", "teardown", "onFarmDeleted" }

-- Testversion? Schema 0.x.9y (dritte Stelle ab 90). Nur dann gibt es Testhilfen, Zeitraffer und das Probe-Modul.
-- HW.TEST = true|false legt das ausdruecklich fest (nur die Offline-Tests; sonst nil = aus der Nummer).
function HW.isTestVersion()
    if HW.TEST ~= nil then return HW.TEST == true end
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

-- SC: warum ruht ein Modul? nil = es laeuft; sonst eine Menue-Zelle { key = "hw_core_grund_...", ... } (Klartext in
-- der Sprache des Lesers ueber HW.menu.cell bzw. als Zellenwert). Gesetzt von HWMain, zum Client im Zustand "core".
HW.moduleReason = {}
function HW.modulGrund(id)
    if HW.isModuleOn(id) then return nil end
    return HW.moduleReason[id] or { key = "hw_core_grund_fehlt_modul" }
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
HW.MODULE_DIRS = { rl = "richtlinien", pg = "programme", amt = "amt", bank = "bank", btr = "betrieb", brett = "brett", jahr = "jahr", probe = "core" }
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

-- ------------------------------------------------------------------ Monatsnamen wie im Spiel

-- Auf Karten der Suedhalbkugel nennt das Spiel die Monate versetzt (g_i18n:formatPeriod). Gerechnet wird weiter mit
-- Periode + 2 (wie RedTape); nur die NAMEN folgen dem Spiel, damit Menue und Spielanzeige dasselbe sagen.
local function uiMonat(m)
    local ok, t = pcall(function() return g_i18n:getText("ui_month" .. m) end)
    if ok and type(t) == "string" and t ~= "" and string.sub(t, 1, 7) ~= "Missing" then return t end
    return nil
end

-- Name zum Kalendermonat 1..12 (3 = erster Fruehlingsmonat); nil, wenn das Spiel keinen hat
function HW.monthName(m)
    local normal = uiMonat(m)
    if g_i18n == nil or g_i18n.formatPeriod == nil then return normal end
    local ok, t = pcall(g_i18n.formatPeriod, g_i18n, ((m - 3) % 12) + 1, false)
    if ok and type(t) == "string" then
        for i = 1, 12 do
            if t == uiMonat(i) then return t end     -- nur echte Monatsnamen uebernehmen
        end
    end
    return normal
end

local function istBuchstabe(c)
    return c ~= "" and string.find(c, "^%a") ~= nil
end

-- Monatsnamen, die fest in einem Text stehen ("im April"), auf die Namen der Karte umschreiben
function HW.monthShift(text)
    if type(text) ~= "string" or g_i18n == nil or g_i18n.formatPeriod == nil then return text end
    if HW.monthName(3) == uiMonat(3) then return text end       -- Nordhalbkugel: nichts zu tun
    for i = 1, 12 do
        local alt = uiMonat(i)
        if alt ~= nil then
            local ab = 1
            while true do
                local a, b = string.find(text, alt, ab, true)
                if a == nil then break end
                local davor = a > 1 and string.sub(text, a - 1, a - 1) or ""
                if istBuchstabe(davor) or istBuchstabe(string.sub(text, b + 1, b + 1)) then
                    ab = b + 1
                else
                    local marke = "\1" .. i .. "\2"             -- erst markieren, damit nichts doppelt wandert
                    text = string.sub(text, 1, a - 1) .. marke .. string.sub(text, b + 1)
                    ab = a + #marke
                end
            end
        end
    end
    return (string.gsub(text, "\1(%d+)\2", function(n) return HW.monthName(tonumber(n)) or "" end))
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

-- ------------------------------------------------------------------ Faelligkeiten (B12)

HW.due = { providers = {}, order = {} }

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
    if HW.net ~= nil and HW.isServer() then HW.net.setState("hof", farmId) end   -- nur an den eigenen Hof
    return true
end

-- ------------------------------------------------------------------ Meldungen
-- Stufen (Bauauftrag D):
--   "fenster"  Fenster mit OK (Antwort der Bank, letzte Warnung). Der Client zeigt eines nach dem anderen.
--   "hinweis"  sofort, ruhige Einblendung
--   "sammel"   Zeile fuer die EINE Sammelmeldung je Hof am naechsten Monatswechsel (= HW.sammel)
--   "still"    keine Einblendung, nur die Liste
--   "wichtig"  sofort, rote Einblendung - nur Notfaelle
-- Alles ausser den persoenlichen Antworten (HW.notifyTo) steht in der gespeicherten Liste je Hof (HW.notices).
-- Argumente setzt der CLIENT in seiner Sprache: Text, der mit "hw_" oder "fillType_" beginnt, ist ein
-- Textschluessel; { geld = 1234 }, { monat = 27 }, { key = "hw_x", ... } wie in Menue-Zellen. Zahlen bleiben Zahlen.

-- farms[farmId] = { {nr, monat, key, args, wichtig, gelesen} }, aelteste zuerst
-- seen["<Spieler>:<Hof>"] = letzte Nummer, die der Spieler sehen konnte (fuer "Seit deinem letzten Besuch")
HW.noteStore = { farms = {}, seen = {}, nr = 0, client = {}, dirty = {}, monatNeu = {}, MAX = 60 }
HW.sammelListe = {}     -- farmId -> { {key=, args=, rot=} } bis zum naechsten Monatswechsel

local DIREKT = { fenster = true, hinweis = true, wichtig = true, still = true }
-- Zeilen mit diesen Schluesseln stehen in der Sammelmeldung vorn und machen sie zur Achtung-Meldung
local ROT = { "mahn", "bussgeld", "verwarn", "pfand", "verwert", "schaden", "verfallen", "abgelehnt", "_warn",
    "hw_bankv_vz_%d", "hw_btr_wetter_hagel$", "hw_btr_wetter_hagel_ohne$", "hw_btr_wetter_sturm$", "hw_btr_wetter_sturm_ohne$" }

function HW.isRot(key)
    if type(key) ~= "string" then return false end
    for _, muster in ipairs(ROT) do
        if string.find(key, muster) ~= nil then return true end
    end
    return false
end

local function echterHof(farmId)
    if type(farmId) ~= "number" or farmId <= 0 then return false end
    if HW.vehicles ~= nil and HW.vehicles.isRealFarm ~= nil then return HW.vehicles.isRealFarm(farmId) == true end
    return true
end

-- zuerst gehen gelesene (darunter Routine vor Wichtigem), dann Routine, zuletzt das aelteste
local function opfer(list)
    for _, passt in ipairs({ function(n) return n.gelesen and not n.wichtig end, function(n) return n.gelesen end,
        function(n) return not n.wichtig end }) do
        for i, n in ipairs(list) do
            if i < #list and passt(n) then return i end      -- nie der gerade neue Eintrag
        end
    end
    return 1
end

local function trimNotes(list)
    while #list > HW.noteStore.MAX do table.remove(list, opfer(list)) end
end

-- S: Eintrag in die Liste des Hofs. quelle "merk" (HW.wichtig) verschmilzt mit einer gleichen Meldung desselben
-- Monats, damit notify + wichtig nicht doppelt erscheinen. Liefert true, wenn ein neuer Eintrag entstand.
local function addNote(farmId, key, args, wichtig, quelle)
    if not HW.isServer() or type(key) ~= "string" or not echterHof(farmId) then return false end
    local S = HW.noteStore
    local list = S.farms[farmId] or {}
    S.farms[farmId] = list
    local monat = HW.month()
    local text = HW.codec.encode(args or {})
    for i = #list, 1, -1 do
        local n = list[i]
        if (quelle == "merk" or n.quelle == "merk") and n.monat == monat and n.key == key
            and HW.codec.encode(n.args) == text then
            if wichtig then n.wichtig = true end
            n.quelle = "beide"      -- ein Paar fasst genau einmal zusammen
            return false
        end
    end
    S.nr = S.nr + 1
    list[#list + 1] = { nr = S.nr, monat = monat, key = key, args = HW.codec.decode(text) or {}, wichtig = wichtig == true,
        gelesen = false, quelle = quelle }
    trimNotes(list)
    S.dirty[farmId] = true
    if HW.net ~= nil and HW.net.markSeen ~= nil then HW.net.markSeen(farmId, S.nr) end
    return true
end

-- S: Eintrag der Post ohne Verschmelzen (HWHeute.lua): art, Ort und Mod des Textes reisen mit
function HW.postNote(farmId, key, args, art, ort, mod, quelle)
    local ok = addNote(farmId, key, args, art == "achtung", quelle)
    if not ok then return false end
    local list = HW.noteStore.farms[farmId]
    local n = list[#list]
    n.art, n.ort, n.mod = art, ort, mod
    return true
end

-- S: Meldungen eines Hofs, aelteste zuerst: { monat, key, args, gelesen, wichtig }. C: Stand vom Server.
function HW.notices(farmId)
    local list
    if HW.isServer() then list = HW.noteStore.farms[farmId] else list = HW.noteStore.client[farmId] end
    local out = {}
    for _, n in ipairs(list or {}) do
        out[#out + 1] = { monat = n.monat, key = n.key, args = n.args, gelesen = n.gelesen == true, wichtig = n.wichtig == true,
            art = n.art, ort = n.ort, mod = n.mod, quelle = n.quelle }
    end
    return out
end

-- S: alles gelesen (Kern-Aktion "core" "gelesen" vom Menue)
function HW.noticesGelesen(farmId)
    if not HW.isServer() then return false end
    for _, n in ipairs(HW.noteStore.farms[farmId] or {}) do
        if not n.gelesen then
            n.gelesen = true
            HW.noteStore.dirty[farmId] = true
        end
    end
    return true
end

-- S: Zeile fuer die eine Sammelmeldung am Monatswechsel (der Kern schickt sie nach dem Bank-Monat)
function HW.sammel(farmId, textKey, ...)
    if not HW.isServer() or type(textKey) ~= "string" or not echterHof(farmId) then return false end
    local args = { ... }
    local list = HW.sammelListe[farmId] or {}
    HW.sammelListe[farmId] = list
    local rot = HW.isRot(textKey)
    list[#list + 1] = { key = textKey, args = args, rot = rot }
    addNote(farmId, textKey, args, rot, "sammel")
    return true
end

-- S: bleibt in der Liste des Hofs (fuer abwesende Mitglieder), ohne Einblendung
function HW.wichtig(farmId, textKey, ...)
    local args = { ... }
    if addNote(farmId, textKey, args, true, "merk") then
        local running = HW.monthRun ~= nil and (HW.monthRun.running or 0) > 0
        if running then HW.noteStore.monatNeu[farmId] = (HW.noteStore.monatNeu[farmId] or 0) + 1 end
        if HW.net ~= nil then HW.net.sendNotice(farmId, "still", textKey, args) end
    end
    return true
end

-- S: siehe Stufen oben. Unbekannte Stufe gilt als "sammel".
function HW.notify(farmId, stufe, textKey, ...)
    if not DIREKT[stufe] then return HW.sammel(farmId, textKey, ...) end
    local args = { ... }
    local neu = addNote(farmId, textKey, args, stufe == "fenster" or stufe == "wichtig", "notify")
    -- ein Brief zaehlt sich nicht selbst: die stille Meldung dazu zaehlt fuer beide
    if stufe == "still" and neu and HW.monthRun ~= nil and (HW.monthRun.running or 0) > 0 then
        HW.noteStore.monatNeu[farmId] = (HW.noteStore.monatNeu[farmId] or 0) + 1
    end
    if HW.net ~= nil then HW.net.sendNotice(farmId, stufe, textKey, args) end
    return true
end

-- S: persoenliche Antwort nur an EINE Verbindung (den Spieler, der gefragt hat); sie wird nicht gespeichert.
-- connection == nil (Einzelspieler, Test): an den Hof.
function HW.notifyTo(connection, farmId, stufe, textKey, ...)
    if HW.net == nil then return false end
    return HW.net.sendNotice(farmId, stufe, textKey, { ... }, connection)
end

-- S/C: ein Hof wurde geloescht - alles, was an seiner Nummer haengt, entfernen (die Nummer wird neu vergeben)
function HW.onFarmDeleted(farmId)
    if type(farmId) ~= "number" then return false end
    HW.plan.choices[farmId] = nil
    local S = HW.noteStore
    S.farms[farmId], S.client[farmId], S.dirty[farmId], S.monatNeu[farmId] = nil, nil, nil, nil
    HW.sammelListe[farmId] = nil
    if HW.vehicles ~= nil and HW.vehicles.vorschussHofWeg ~= nil then HW.vehicles.vorschussHofWeg(farmId) end
    local ende = ":" .. farmId
    local keys = {}
    for key in pairs(S.seen) do
        if string.sub(key, -#ende) == ende then keys[#keys + 1] = key end
    end
    for _, key in ipairs(keys) do S.seen[key] = nil end
    if HW.money ~= nil then
        HW.money.jahr[farmId], HW.money.deckel[farmId], HW.money.sammel[farmId] = nil, nil, nil
    end
    if HW.net ~= nil then
        for _, farms in pairs(HW.net.states) do farms[farmId] = nil end
        for _, farms in pairs(HW.net.client) do farms[farmId] = nil end
    end
    if HW.isServer() then
        HW.log("core", "Hof " .. farmId .. " geloescht: Kern-Zustand des Hofs entfernt")
        HW.each("onFarmDeleted", farmId)
    end
    return true
end

-- ------------------------------------------------------------------ kleiner Kodierer fuer State-Texte

-- HW.codec.encode(wert) -> Text, HW.codec.decode(text) -> wert. Zahlen, Wahrheitswerte, Texte, Tabellen.
HW.codec = {}

local function enc(v, out)
    local t = type(v)
    if t == "number" then
        if v ~= v or v == math.huge or v == -math.huge then
            -- der Dekodierer lehnt nan/inf ab: ein einziger solcher Wert machte den ganzen Zustand unlesbar
            HW.warnOnce("codec:nan", "nicht endliche Zahl im Zustand, als 0 geschrieben")
            v = 0
        end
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

-- Laengen und Anzahlen kommen auch vom Spieler-PC: nur ganze Zahlen, die in den Text passen (sonst Endlosschleife)
local MAX_TIEFE = 32

local function anzahl(n, hoechstens)
    if n == nil or n < 0 or n ~= math.floor(n) or n > hoechstens then error("codec: ungueltige Laenge") end
    return n
end

local function dec(s, pos, tiefe)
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
        if tiefe >= MAX_TIEFE then error("codec: zu tief verschachtelt") end
        local n = anzahl(tonumber(body), #s)
        local t = {}
        pos = stop + 1
        for _ = 1, n do
            local k, v
            k, pos = dec(s, pos, tiefe + 1)
            v, pos = dec(s, pos, tiefe + 1)
            t[k] = v
        end
        return t, pos
    elseif c == "s" then
        local colon = string.find(s, ":", pos, true)
        if colon == nil then error("codec: : fehlt") end
        local len = anzahl(tonumber(string.sub(s, pos + 1, colon - 1)), #s - colon)
        return string.sub(s, colon + 1, colon + len), colon + len + 1
    end
    error("codec: unbekanntes Zeichen an Stelle " .. pos)
end

-- liefert wert oder nil, fehler
function HW.codec.decode(s)
    if type(s) ~= "string" or s == "" then return nil, "leer" end
    local ok, v = pcall(dec, s, 1, 0)
    if not ok then return nil, v end
    return v
end
