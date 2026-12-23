-- FS25_Hofwirtschaft - Einstellungen (Bauplan 2.2). Gehoert dem Kern.
-- Datei modSettings/FS25_Hofwirtschaft/hofwirtschaft.xml NUR auf dem Server. Clients bekommen die
-- Werte als Zustand "core" (HWNet). Kaputte Datei -> letzte gueltige Werte bleiben.
-- Neuladen alle 60 s und bei jedem Beitritt. Neue Felder werden automatisch ergaenzt.

HW.settings = {
    FILE_VERSION = 1,
    STAND = 2,          -- Stand der Vorgaben: Dateien davor (Testversionen 0.4.x) bekommen einmalig die neuen Werte
    RELOAD_MS = 60000,
    declared = {},      -- "baustein|name" -> { baustein, name, vorgabe, min, max, modul }
    declaredOrder = {},
    bausteine = {},     -- baustein -> modul
    bausteinOrder = {},
    values = {},        -- "baustein|name" -> Zahl
    on = {},            -- baustein -> boolean
    modOff = {},        -- modulId -> true, wenn das ganze Modul per Einstellung abgeschaltet ist
    released = {},      -- modName -> { version -> true }
    introStart = {},    -- baustein -> Monat, ab dem der Baustein (wieder) lief   (Spielstand, HWSave)
    revision = 0,
    timer = 0,
    loadedOnce = false,
}

-- getestete Fremd-Versionen, mit denen eine NEUE Einstellungsdatei angelegt wird
HW.settings.DEFAULT_RELEASED = {
    FS25_RedTape = { "1.0.3.0" },
    FS25_BankCredit = { "1.1.0.1" },
    FS25_FieldLeasing = { "1.0.0.1" },
}

local S = HW.settings

local function k(baustein, name) return tostring(baustein) .. "|" .. tostring(name) end

-- nurServer = true: der Wert bleibt auf dem Server und reist nie zum Spieler-PC (Regeln der Bank, ab 0.3.99)
function S.declare(baustein, name, vorgabe, min, max, modul, nurServer)
    local key = k(baustein, name)
    if type(vorgabe) ~= "number" then
        HW.log("core", "Einstellung abgelehnt (Vorgabe muss eine Zahl sein): " .. key)
        return false
    end
    if S.declared[key] == nil then S.declaredOrder[#S.declaredOrder + 1] = key end
    S.declared[key] = { baustein = baustein, name = name, vorgabe = vorgabe, min = min, max = max, modul = modul, nurServer = nurServer == true }
    return true
end

-- vorgabeAus = true: der Baustein ist ausgeschaltet, bis ihn jemand einschaltet (Moduldefinition bausteineAus)
S.vorgabeAus = {}
function S.declareBaustein(baustein, modul, vorgabeAus)
    if S.bausteine[baustein] == nil then S.bausteinOrder[#S.bausteinOrder + 1] = baustein end
    S.bausteine[baustein] = modul
    S.vorgabeAus[baustein] = vorgabeAus == true or nil
end

local function clamp(d, v)
    if d.min ~= nil and v < d.min then v = d.min end
    if d.max ~= nil and v > d.max then v = d.max end
    return v
end

-- SC (Client: vom Server gelieferter Stand). Unbekannte Einstellung -> nil.
function S.get(baustein, name)
    local key = k(baustein, name)
    local d = S.declared[key]
    local v = S.values[key]
    if v == nil then return d and d.vorgabe or nil end
    return v
end

-- Baustein eingeschaltet? (Einfuehrungsphase ist davon getrennt: HW.intro)
function S.isOn(baustein)
    local v = S.on[baustein]
    if v == nil then return S.bausteine[baustein] ~= nil and not S.vorgabeAus[baustein] end
    return v == true
end

-- ganzes Modul an? (Schalter in der Einstellungsdatei, Vorgabe an)
function S.isModuleEnabled(modulId)
    return S.modOff[modulId] ~= true
end

function S.isReleased(modName, version)
    local list = S.released[modName]
    return list ~= nil and list[version] == true
end

-- true = Einfuehrungsphase: nur Anzeigen und Hinweise, keine Strafen, keine Schadensereignisse
function HW.intro(baustein)
    local start = S.introStart[baustein]
    if start == nil then return true end
    return HW.month() < start + (S.get("core", "introMonate") or 3)
end

-- Monat, ab dem der Baustein voll gilt (fuer "Ab Monat X gilt ...")
function S.introEnd(baustein)
    local start = S.introStart[baustein] or HW.month()
    return start + (S.get("core", "introMonate") or 3)
end

-- S: beim ersten Laden und nach jedem Einschalten eines Bausteins
function S.markIntro(monat)
    local changed = false
    for _, b in ipairs(S.bausteinOrder) do
        if S.isOn(b) then
            if S.introStart[b] == nil then
                S.introStart[b] = monat
                changed = true
            end
        elseif S.introStart[b] ~= nil then
            S.introStart[b] = nil    -- aus: beim Wiedereinschalten beginnt die Einfuehrung neu
            changed = true
        end
    end
    return changed
end

-- ------------------------------------------------------------------ Datei (nur Server)

function S.path()
    local dir = getUserProfileAppPath() .. "modSettings/FS25_Hofwirtschaft/"
    return dir, dir .. "hofwirtschaft.xml"
end

local function readFile(path)
    local xml = loadXMLFile("HWSettings", path)
    if xml == nil or xml == 0 then return nil end
    if not hasXMLProperty(xml, "hofwirtschaft") then
        delete(xml)
        return nil
    end
    local data = { values = {}, vorgaben = {}, on = {}, released = {}, modOff = {} }
    data.stand = getXMLInt(xml, "hofwirtschaft#stand") or 1
    local m = 0
    while true do
        local key = string.format("hofwirtschaft.module.modul(%d)", m)
        if not hasXMLProperty(xml, key) then break end
        local name = getXMLString(xml, key .. "#name")
        if name ~= nil and getXMLBool(xml, key .. "#an") == false then data.modOff[name] = true end
        m = m + 1
    end
    local i = 0
    while true do
        local key = string.format("hofwirtschaft.freigegeben.mod(%d)", i)
        if not hasXMLProperty(xml, key) then break end
        local name = getXMLString(xml, key .. "#name")
        local versionen = getXMLString(xml, key .. "#versionen") or ""
        if name ~= nil then
            data.released[name] = {}
            for v in string.gmatch(versionen, "[^,;%s]+") do data.released[name][v] = true end
        end
        i = i + 1
    end
    i = 0
    while true do
        local key = string.format("hofwirtschaft.bausteine.baustein(%d)", i)
        if not hasXMLProperty(xml, key) then break end
        local name = getXMLString(xml, key .. "#name")
        local an = getXMLBool(xml, key .. "#an")
        if name ~= nil and an ~= nil then data.on[name] = an end
        i = i + 1
    end
    i = 0
    while true do
        local key = string.format("hofwirtschaft.werte.wert(%d)", i)
        if not hasXMLProperty(xml, key) then break end
        local b = getXMLString(xml, key .. "#baustein")
        local n = getXMLString(xml, key .. "#name")
        local w = getXMLFloat(xml, key .. "#wert")
        if b ~= nil and n ~= nil and w ~= nil then
            data.values[k(b, n)] = w
            data.vorgaben[k(b, n)] = getXMLFloat(xml, key .. "#vorgabe")
        end
        i = i + 1
    end
    delete(xml)
    return data
end

local function sortedKeys(t)
    local keys = {}
    for key in pairs(t) do keys[#keys + 1] = key end
    table.sort(keys)
    return keys
end

function S.write()
    if not HW.isServer() then return false end
    local dir, path = S.path()
    if createFolder ~= nil then
        pcall(createFolder, getUserProfileAppPath() .. "modSettings/")
        pcall(createFolder, dir)
    end
    local xml = createXMLFile("HWSettings", path, "hofwirtschaft")
    if xml == nil or xml == 0 then
        HW.warnOnce("settingswrite", "Einstellungsdatei laesst sich nicht schreiben: " .. path)
        return false
    end
    setXMLInt(xml, "hofwirtschaft#version", S.FILE_VERSION)
    setXMLInt(xml, "hofwirtschaft#stand", S.STAND)
    local i = 0
    for _, name in ipairs(sortedKeys(S.released)) do
        local key = string.format("hofwirtschaft.freigegeben.mod(%d)", i)
        setXMLString(xml, key .. "#name", name)
        setXMLString(xml, key .. "#versionen", table.concat(sortedKeys(S.released[name]), ","))
        i = i + 1
    end
    i = 0
    for _, id in ipairs(HW.moduleOrder) do
        local key = string.format("hofwirtschaft.module.modul(%d)", i)
        setXMLString(xml, key .. "#name", id)
        setXMLBool(xml, key .. "#an", S.isModuleEnabled(id))
        i = i + 1
    end
    i = 0
    for _, b in ipairs(S.bausteinOrder) do
        local key = string.format("hofwirtschaft.bausteine.baustein(%d)", i)
        setXMLString(xml, key .. "#name", b)
        setXMLBool(xml, key .. "#an", S.isOn(b))
        i = i + 1
    end
    i = 0
    for _, dk in ipairs(S.declaredOrder) do
        local d = S.declared[dk]
        local key = string.format("hofwirtschaft.werte.wert(%d)", i)
        setXMLString(xml, key .. "#baustein", d.baustein)
        setXMLString(xml, key .. "#name", d.name)
        setXMLFloat(xml, key .. "#wert", S.get(d.baustein, d.name))
        setXMLFloat(xml, key .. "#vorgabe", d.vorgabe)       -- damit eine spaeter geaenderte Vorgabe erkannt wird (S.load)
        i = i + 1
    end
    saveXMLFile(xml)
    delete(xml)
    return true
end

local function fingerprint()
    return HW.codec.encode({ v = S.values, o = S.on, r = S.released, m = S.modOff })
end

-- S: Datei lesen. Liefert "neu" | "geladen" | "unveraendert" | "kaputt".
function S.load()
    if not HW.isServer() then return "client" end
    local _, path = S.path()
    local before = fingerprint()
    if not fileExists(path) then
        if not S.loadedOnce then
            for name, list in pairs(S.DEFAULT_RELEASED) do
                S.released[name] = {}
                for _, v in ipairs(list) do S.released[name][v] = true end
            end
        end
        S.loadedOnce = true
        -- Vorgaben ausdruecklich setzen: so gleicht der Stand im Speicher dem, was gleich in der Datei steht
        for _, dk in ipairs(S.declaredOrder) do
            if S.values[dk] == nil then S.values[dk] = S.declared[dk].vorgabe end
        end
        for _, b in ipairs(S.bausteinOrder) do
            if S.on[b] == nil then S.on[b] = not S.vorgabeAus[b] end
        end
        S.write()
        S.revision = S.revision + 1
        HW.log("core", "Einstellungsdatei neu angelegt: " .. path)
        return "neu"
    end
    local data = readFile(path)
    if data == nil then
        HW.warnOnce("settingsbroken", "Einstellungsdatei unlesbar, letzte gueltige Werte bleiben: " .. path)
        S.loadedOnce = true
        return "kaputt"
    end
    HW._warned["settingsbroken"] = nil
    local missing = false
    -- Uebergang von den Testversionen: dort gesetzte Zahlenwerte (z. B. Einfuehrung 0 Monate) wandern nicht mit.
    -- An/Aus der Module und Bausteine und die freigegebenen Fremd-Versionen bleiben.
    if data.stand < S.STAND then
        data.values, data.vorgaben = {}, {}
        missing = true
        HW.log("core", "Einstellungsdatei aus einer Testversion: alle Werte einmalig auf die neuen Vorgaben gesetzt"
            .. " (An/Aus der Module und Bausteine bleibt)")
    end
    local values = {}
    for _, dk in ipairs(S.declaredOrder) do
        local d = S.declared[dk]
        -- Die Datei haelt jeden Wert fest. Steht dort noch die ALTE Vorgabe (niemand hat den Wert veraendert) und die
        -- Mod bringt eine neue mit, gilt die neue. Ein Wert, der von seiner Vorgabe abweicht, wurde bewusst geaendert.
        local alt = data.vorgaben[dk]
        local unveraendert = data.values[dk] ~= nil and alt ~= nil and math.abs(data.values[dk] - alt) < 1e-6 and math.abs(alt - d.vorgabe) > 1e-6
        if unveraendert then
            HW.log("core", string.format("Einstellung %s: Vorgabe hat sich geaendert (%s -> %s), der Wert war nie veraendert - neue Vorgabe gilt", dk, tostring(alt), tostring(d.vorgabe)))
            missing = true
        elseif data.values[dk] ~= nil then
            values[dk] = clamp(d, data.values[dk])
        else
            missing = true
        end
    end
    local on = {}
    for _, b in ipairs(S.bausteinOrder) do
        if data.on[b] ~= nil then on[b] = data.on[b] else missing = true end
    end
    -- neu getestete Fremd-Mods aus dem Code ergaenzen, wenn die Datei die Mod noch gar nicht kennt
    for name, list in pairs(S.DEFAULT_RELEASED) do
        if data.released[name] == nil then
            data.released[name] = {}
            for _, v in ipairs(list) do data.released[name][v] = true end
            missing = true
        end
    end
    S.values, S.on, S.released, S.modOff = values, on, data.released, data.modOff
    S.loadedOnce = true
    if missing then S.write() end    -- neue Felder automatisch ergaenzen
    if fingerprint() == before then return "unveraendert" end
    S.revision = S.revision + 1
    return "geladen"
end

-- S: nach einer Aenderung alles Abhaengige nachziehen
function S.afterChange()
    S.markIntro(HW.month())
    if HW.main ~= nil and HW.main.updateModuleStatus ~= nil then HW.main.updateModuleStatus() end
    if HW.rt ~= nil and HW.rt.refresh ~= nil then pcall(HW.rt.refresh) end
    if HW.net ~= nil then HW.net.setState("core", 0) end
end

function S.reload()
    local res = S.load()
    if res == "geladen" or res == "neu" then
        HW.log("core", "Einstellungen " .. res .. " (Revision " .. S.revision .. ")")
        S.afterChange()
    end
    return res
end

function S.update(dt)
    if not HW.isServer() then return end
    S.timer = S.timer + dt
    if S.timer >= S.RELOAD_MS then
        S.timer = 0
        S.reload()
    end
end

-- S: hwSet <baustein> an|aus
function S.setOn(baustein, an)
    if not HW.isServer() or S.bausteine[baustein] == nil then return false end
    S.on[baustein] = an == true
    S.revision = S.revision + 1
    S.write()
    S.afterChange()
    return true
end

-- S: ganzes Modul schalten. Wirkt sofort auf Haken, Monatslauf und Wahrscheinlichkeiten; ein Modul, das beim
-- Start aus war, braucht zum Einschalten einen Neustart (onRegister lief nicht).
function S.setModule(modulId, an)
    if not HW.isServer() or HW.modules[modulId] == nil then return false end
    S.modOff[modulId] = (not an) or nil
    S.revision = S.revision + 1
    S.write()
    S.afterChange()
    return true
end

-- S: einen Wert setzen (innerhalb min/max)
function S.set(baustein, name, wert)
    local d = S.declared[k(baustein, name)]
    wert = tonumber(wert)
    if not HW.isServer() or d == nil or wert == nil then return false end
    S.values[k(baustein, name)] = clamp(d, wert)
    S.revision = S.revision + 1
    S.write()
    S.afterChange()
    return true
end

-- ------------------------------------------------------------------ Zustand "core" (Server -> Client)

-- Werte fuer den Spieler-PC: ohne die Einstellungen, die nur der Server kennen soll
function S.publicValues()
    local out = {}
    for key, v in pairs(S.values) do
        local d = S.declared[key]
        if d == nil or not d.nurServer then out[key] = v end
    end
    return out
end

function S.encodeCore()
    local rel = {}
    for _, modName in ipairs({ HW.access.RT, HW.access.BC }) do
        rel[modName] = HW.access.usable(modName)
    end
    return HW.codec.encode({
        api = HW.API, version = HW.VERSION, state = HW.state(), grund = HW.stateReason(),
        index = HW.index(), values = S.publicValues(), on = S.on, intro = S.introStart,
        usable = rel, status = HW.moduleStatus, gruende = HW.moduleReason, modOff = S.modOff,
    })
end

function S.applyCore(text)
    local data = HW.codec.decode(text)
    if type(data) ~= "table" then return false end
    S.values = data.values or {}
    S.on = data.on or {}
    S.introStart = data.intro or {}
    S.clientUsable = data.usable or {}
    S.modOff = data.modOff or {}
    HW._index = tonumber(data.index) or 1.0
    if type(data.gruende) == "table" then HW.moduleReason = data.gruende end
    if type(data.status) == "table" then
        for id, st in pairs(data.status) do
            HW.moduleStatus[id] = st
        end
    end
    if data.state ~= nil and data.state ~= HW._state and HW.STATES[data.state] then
        HW._state = data.state      -- der Client folgt dem Server ohne eigene Regeln
        HW._stateReason = tostring(data.grund or "")
    end
    if HW.rt ~= nil and HW.rt.refresh ~= nil then pcall(HW.rt.refresh) end
    return true
end

-- Leitplanken und Einfuehrung (feste Kennzahlen, einstellbar)
S.declare("core", "introMonate", 3, 0, 12, "core")
S.declare("core", "bussgeldMax", 5000, 0, 100000, "core")
S.declare("core", "bussgeldJahrMax", 25000, 0, 500000, "core")
S.declare("core", "praemienJahrMax", 60000, 0, 1000000, "core")
