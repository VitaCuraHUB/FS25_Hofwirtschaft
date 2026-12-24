-- FS25_Hofwirtschaft - Speichern und Laden (Bauplan 2.2). Gehoert dem Kern. Nur Server.
-- Eine Datei hofwirtschaft.xml im Spielstandordner. Je Modul ein Abschnitt "hofwirtschaft.<id>" mit
-- #version; das Modul liest und schreibt darunter selbst (onSave/onLoad, migrate im onLoad).
-- Geldbetraege als Ganzzahl (setXMLInt).
-- Unlesbare Datei: NIE ueberschreiben, HW geht in "nur Schutzschicht".
-- UNGETESTET im Spiel: der Speicher-Haken (FSCareerMissionInfo.saveToXMLFile) sitzt in HWMain.

HW.save = {
    FILE = "hofwirtschaft.xml",
    FILE_VERSION = 1,
    blocked = false,     -- true: Datei war unlesbar, es wird nichts geschrieben
    loaded = false,
    existed = false,
    lastMonth = {},      -- "m:<modul>" / "b:<modul>" -> zuletzt verarbeiteter Monat (HWMonth)
}

local V = HW.save

function V.dir()
    local info = g_currentMission ~= nil and g_currentMission.missionInfo or nil
    if info == nil then return nil end
    local dir = info.savegameDirectory
    if dir == nil and info.savegameIndex ~= nil then
        dir = string.format("%ssavegame%d", getUserProfileAppPath(), info.savegameIndex)
    end
    if dir == nil then return nil end
    return dir .. "/"
end

local function block(reason)
    V.blocked = true
    HW.log("core", "Spielstanddatei wird NICHT ueberschrieben: " .. reason)
    HW.setState("schutz", reason)
end

local function saveMap(xml, base, map, isInt)
    local keys = {}
    for key in pairs(map) do keys[#keys + 1] = key end
    table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
    for i, key in ipairs(keys) do
        local e = string.format("%s.e(%d)", base, i - 1)
        setXMLString(xml, e .. "#k", tostring(key))
        if isInt then setXMLInt(xml, e .. "#v", map[key]) else setXMLString(xml, e .. "#v", tostring(map[key])) end
    end
end

local function loadMap(xml, base, isInt, numericKeys)
    local map = {}
    local i = 0
    while true do
        local e = string.format("%s.e(%d)", base, i)
        if not hasXMLProperty(xml, e) then break end
        local key = getXMLString(xml, e .. "#k")
        local v
        if isInt then v = getXMLInt(xml, e .. "#v") else v = getXMLString(xml, e .. "#v") end
        if key ~= nil and v ~= nil then
            if numericKeys then key = tonumber(key) or key end
            map[key] = v
        end
        i = i + 1
    end
    return map
end

-- Das Spiel speichert in einen neuen Ordner, der den Spielstand ersetzt: was dort nicht liegt, ist weg.
-- Schreiben wir nicht selbst, wird deshalb die zuletzt gueltige Datei unveraendert mitgenommen.
local function behalteAlte(dir)
    local quelle = V.quelle
    if dir == nil or quelle == nil or quelle == dir .. V.FILE or not fileExists(quelle) then return end
    if type(copyFile) ~= "function" or not pcall(copyFile, quelle, dir .. V.FILE, true) or not fileExists(dir .. V.FILE) then
        HW.log("core", "Alte hofwirtschaft.xml liess sich nicht mitnehmen: " .. quelle)
    end
end

-- S: schreibt die Datei. Liefert true oder false, Grund.
function V.save()
    if not HW.isServer() then return false, "client" end
    if V.blocked then
        HW.warnOnce("saveblocked", "Speichern uebersprungen: hofwirtschaft.xml war unlesbar und bleibt unangetastet")
        behalteAlte(V.dir())
        return false, "gesperrt"
    end
    local dir = V.dir()
    if dir == nil then return false, "kein Spielstandordner" end
    local xml = createXMLFile("HWSave", dir .. V.FILE, "hofwirtschaft")
    if xml == nil or xml == 0 then
        behalteAlte(dir)
        return false, "nicht schreibbar"
    end
    setXMLInt(xml, "hofwirtschaft#version", V.FILE_VERSION)
    setXMLString(xml, "hofwirtschaft#modVersion", HW.VERSION)
    setXMLString(xml, "hofwirtschaft#zustand", HW.state() == "abgebaut" and "abgebaut" or "normal")
    setXMLInt(xml, "hofwirtschaft#gespeichertMonat", HW.month())

    -- Kern
    setXMLString(xml, "hofwirtschaft.core#index", string.format("%.6f", HW.index()))
    saveMap(xml, "hofwirtschaft.core.letzterMonat", V.lastMonth, true)
    saveMap(xml, "hofwirtschaft.core.einfuehrung", HW.settings.introStart, true)
    setXMLString(xml, "hofwirtschaft.core.jahresplanung#daten", HW.codec.encode(HW.plan.choices))
    setXMLString(xml, "hofwirtschaft.core.geld#daten", HW.codec.encode(HW.money.exportState()))
    local S = HW.noteStore
    setXMLString(xml, "hofwirtschaft.core.hinweise#daten", HW.codec.encode({ farms = S.farms, seen = S.seen, nr = S.nr }))
    if HW.vehicles ~= nil and HW.vehicles.vorschussExport ~= nil then
        local ok, liste = pcall(HW.vehicles.vorschussExport)
        if ok and type(liste) == "table" then
            setXMLString(xml, "hofwirtschaft.core.vorschuss#daten", HW.codec.encode(liste))
        else
            HW.warnOnce("vorschussexport", "Vorschuesse nicht speicherbar: " .. tostring(liste))
        end
    end

    -- Module (im Zustand "abgebaut" haben sie keinen Zustand mehr)
    local kaputt = nil
    if HW.state() ~= "abgebaut" then
        for _, id in ipairs(HW.moduleOrder) do
            local def = HW.modules[id]
            if type(def.onSave) == "function" then
                local key = "hofwirtschaft." .. id
                setXMLInt(xml, key .. "#version", def.saveVersion)
                if not HW.call(id, "onSave", xml, key) then kaputt = id end
            end
        end
    end
    if kaputt ~= nil then    -- eine halbe Datei wuerde Vertraege verlieren: die alte bleibt stehen
        delete(xml)
        behalteAlte(dir)
        return false, "Modul " .. kaputt .. " konnte nicht speichern"
    end
    local saved = saveXMLFile(xml)
    delete(xml)
    if saved == false then
        behalteAlte(dir)
        return false, "Schreiben gescheitert"
    end
    return true
end

-- S: liest die Datei (Phase 2). Liefert "neu" | "geladen" | "unlesbar".
function V.load()
    if not HW.isServer() then return "client" end
    V.loaded = true
    local dir = V.dir()
    V.quelle = dir ~= nil and dir .. V.FILE or nil     -- der Spielstand selbst, nicht der Zwischenordner beim Speichern
    if dir == nil or not fileExists(dir .. V.FILE) then
        V.existed = false
        HW.log("core", "kein Spielstand-Zustand vorhanden (erster Lauf)")
        return "neu"
    end
    V.existed = true
    local xml = loadXMLFile("HWSave", dir .. V.FILE)
    if xml == nil or xml == 0 then
        block("hofwirtschaft.xml unlesbar")
        return "unlesbar"
    end
    local version = getXMLInt(xml, "hofwirtschaft#version")
    if version == nil then
        delete(xml)
        block("hofwirtschaft.xml ohne Versionsangabe")
        return "unlesbar"
    end
    if version > V.FILE_VERSION then
        delete(xml)
        block("hofwirtschaft.xml stammt von einer neueren Mod-Version (" .. tostring(version) .. ")")
        return "unlesbar"
    end
    local zustand = getXMLString(xml, "hofwirtschaft#zustand")
    local von = getXMLString(xml, "hofwirtschaft#modVersion")
    if von ~= HW.VERSION then HW.log("core", "Spielstand von Version " .. tostring(von) .. ", jetzt " .. HW.VERSION) end

    HW._index = tonumber(getXMLString(xml, "hofwirtschaft.core#index") or "") or 1.0
    V.lastMonth = loadMap(xml, "hofwirtschaft.core.letzterMonat", true)
    HW.settings.introStart = loadMap(xml, "hofwirtschaft.core.einfuehrung", true)
    local plan = HW.codec.decode(getXMLString(xml, "hofwirtschaft.core.jahresplanung#daten") or "")
    if type(plan) == "table" then HW.plan.choices = plan end
    local geld = HW.codec.decode(getXMLString(xml, "hofwirtschaft.core.geld#daten") or "")
    if type(geld) == "table" then HW.money.importState(geld) end
    local hinweise = HW.codec.decode(getXMLString(xml, "hofwirtschaft.core.hinweise#daten") or "")
    if type(hinweise) == "table" then
        local S = HW.noteStore
        S.farms = type(hinweise.farms) == "table" and hinweise.farms or {}
        S.seen = type(hinweise.seen) == "table" and hinweise.seen or {}
        S.nr = tonumber(hinweise.nr) or 0
    end
    local vorschuss = HW.codec.decode(getXMLString(xml, "hofwirtschaft.core.vorschuss#daten") or "")
    -- offene Vorschuesse erst zurueckbuchen, wenn der Stand ganz geladen ist: eine gesperrte Datei bleibt unveraendert
    -- liegen, und jeder Neustart wuerde sonst erneut abbuchen
    local function vorschussZurueck()
        if type(vorschuss) == "table" and HW.vehicles ~= nil and HW.vehicles.vorschussWiederherstellen ~= nil then
            local ok, err = pcall(HW.vehicles.vorschussWiederherstellen, vorschuss)
            if not ok then HW.log("core", "Vorschuesse nicht wiederherstellbar: " .. tostring(err)) end
        end
    end

    if zustand == "abgebaut" then
        delete(xml)
        vorschussZurueck()
        HW.setState("abgebaut", "laut Spielstand")
        return "geladen"
    end

    for _, id in ipairs(HW.moduleOrder) do
        local def = HW.modules[id]
        local key = "hofwirtschaft." .. id
        if type(def.onLoad) == "function" and hasXMLProperty(xml, key) then
            local modVersion = getXMLInt(xml, key .. "#version") or 1
            local ok = HW.call(id, "onLoad", xml, key, modVersion)
            if not ok then
                delete(xml)
                block("Modul " .. id .. " konnte seinen Abschnitt nicht laden")
                return "unlesbar"
            end
        end
    end
    delete(xml)
    vorschussZurueck()
    return "geladen"
end

-- S: Phase 3, wenn die Instanzen von RT und BC da sind. Pflicht-Callback jedes Moduls.
function V.reconcile()
    if not HW.isServer() or HW.state() ~= "normal" then return end
    for _, id in ipairs(HW.moduleOrder) do
        if HW.isModuleOn(id) then
            local ok = HW.call(id, "reconcile", HW.ctx(id))
            if not ok then
                HW.log(id, "reconcile ist gescheitert - Modul ruht bis zum naechsten Start")
                HW.moduleStatus[id] = "aus: reconcile gescheitert"
            end
        end
    end
end
