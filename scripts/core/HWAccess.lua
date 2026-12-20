-- FS25_Hofwirtschaft - Zugriff auf Fremd-Mods (Bauplan 2.2). Gehoert dem Kern.
-- Phasen:  1 = loadMap (nur Klassen/Tabellen ueber die Mod-Umgebung)
--          2 = nach loadMission00Finished, nach BankCredit (MoneyTypes, TRACKED_STATS)
--          3 = onStartMission (Instanzen, Menue)
-- G0-ABHAENGIG (Punkt 1): ob FS25_RedTape.<Name> von einer dritten Mod aus erreichbar ist.
--   Variante A (Annahme): Mod-Umgebung ueber den globalen Namen der Mod.
--   Variante B (Rueckfall): der Name liegt direkt global.
--   Welche Variante gegriffen hat, steht je Mod einmal im Log und in hwStatus.

HW.access = { phase = 0, via = {}, RT = "FS25_RedTape", BC = "FS25_BankCredit" }

local function globalTable()
    local g = nil
    pcall(function() g = getfenv(0) end)
    if type(g) ~= "table" then g = _G end
    return g
end

local function modEnv(modName)
    local env = nil
    pcall(function() env = _G[modName] end)
    if type(env) ~= "table" then
        pcall(function() env = globalTable()[modName] end)
    end
    if type(env) == "table" then return env end
    return nil
end

-- Klasse oder Tabelle einer Fremd-Mod. nil, wenn nicht erreichbar.
function HW.access.env(modName, name)
    local env = modEnv(modName)
    if env ~= nil then
        local v = nil
        pcall(function() v = env[name] end)
        if v ~= nil then
            HW.access.via[modName] = "Mod-Umgebung"
            return v
        end
    end
    if not HW.access.present(modName) then return nil end
    -- Variante B: nur wenn die Mod sicher geladen ist, damit kein gleichnamiges Fremd-Global greift
    local v = nil
    pcall(function() v = rawget(globalTable(), name) end)
    if v ~= nil then
        HW.access.via[modName] = "global"
    end
    return v
end

-- true, wenn die Mod in dieser Sitzung geladen ist
function HW.access.present(modName)
    local loaded = false
    pcall(function() loaded = g_modIsLoaded ~= nil and g_modIsLoaded[modName] == true end)
    if loaded then return true end
    return modEnv(modName) ~= nil
end

-- Versionstext der Fremd-Mod oder nil. G0-ABHAENGIG (Punkt 6).
function HW.access.version(modName)
    local version = nil
    pcall(function()
        local mod = g_modManager:getModByName(modName)
        if mod ~= nil and mod.version ~= nil then version = tostring(mod.version) end
    end)
    return version
end

-- true, wenn die geladene Version in der Liste der getesteten Versionen steht (Einstellungsdatei)
function HW.access.released(modName)
    local version = HW.access.version(modName)
    if version == nil then return false end
    return HW.settings.isReleased(modName, version)
end

-- fachliche Nutzung erlaubt: Mod da UND Version freigegeben
function HW.access.usable(modName)
    return HW.access.present(modName) and HW.access.released(modName)
end

-- Instanzen, erst ab Phase 3
function HW.access.rt()
    if HW.access.phase < 3 or g_currentMission == nil then return nil end
    return g_currentMission.RedTape
end

function HW.access.bc()
    if HW.access.phase < 3 or g_currentMission == nil then return nil end
    return g_currentMission.bankManager
end

-- Kurztext je Fremd-Mod fuer Log, hwStatus und Menue
function HW.access.status(modName)
    if not HW.access.present(modName) then return "nicht geladen" end
    local version = HW.access.version(modName) or "?"
    -- die Liste der freigegebenen Versionen kennt nur der Server; der Spieler-PC erfaehrt das Ergebnis beim Abgleich
    if not HW.isServer() then
        local cu = HW.settings.clientUsable
        if cu == nil then return "geladen (" .. version .. "), Freigabe meldet der Server" end
        if cu[modName] then return "an (" .. version .. ", vom Server freigegeben)" end
        return "aus: auf dem Server nicht freigegeben (" .. version .. ")"
    end
    if not HW.access.released(modName) then
        return "aus: Version nicht freigegeben (" .. version .. ")"
    end
    return "an (" .. version .. ", Zugriff ueber " .. tostring(HW.access.via[modName] or "noch nicht benutzt") .. ")"
end
