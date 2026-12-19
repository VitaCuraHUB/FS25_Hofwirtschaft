-- FS25_Hofwirtschaft - Menue (Bauplan 2.2, AP5). Gehoert dem Kern.
-- GERUEST: Die Anmeldung der Abschnitte und der Datenweg (Zeilen werden auf dem SERVER berechnet und als
-- Zustand "menu" je Hof zum Client geliefert) stehen. Die Seite selbst (gui/) fehlt noch:
-- G0-ABHAENGIG (Punkt 7), Rueckfall Taste plus Standarddialoge.
-- Vier Reiter: "uebersicht", "hof", "bank", "jahr".

HW.menu = { sections = {}, order = {}, client = {}, REITER = { uebersicht = true, hof = true, bank = true, jahr = true } }

local U = HW.menu

-- def = { reiter = "bank", titel = "hw_bank_titel", rows = function(farmId) return {} end, actions = {} }
-- rows liefert eine Liste von Zeilen; jede Zeile ist eine Liste von Texten/Zahlen oder eine Tabelle mit
-- benannten Feldern (nur Zahlen, Texte, Wahrheitswerte - sie reisen ueber HW.codec).
-- actions = { { name = "kuendigen", titel = "hw_bank_btn_kuendigen", admin = false } }
function U.registerSection(modulId, def)
    if type(def) ~= "table" or not U.REITER[def.reiter] or type(def.titel) ~= "string" or type(def.rows) ~= "function" then
        HW.log(modulId, "Menue-Abschnitt abgelehnt (reiter, titel, rows noetig)")
        return false
    end
    def.modul = modulId
    def.key = def.key or (modulId .. ":" .. def.titel)
    if U.sections[def.key] == nil then U.order[#U.order + 1] = def.key end
    U.sections[def.key] = def
    return true
end

-- S: alle Abschnitte eines Hofs berechnen
function U.collect(farmId)
    local result = {}
    for _, key in ipairs(U.order) do
        local def = U.sections[key]
        if HW.modules[def.modul] == nil or HW.isModuleOn(def.modul) then
            local ok, rows = pcall(def.rows, farmId)
            if not ok then
                HW.warnOnce("menurows:" .. key, "Menue-Zeilen von " .. key .. " werfen: " .. tostring(rows))
                rows = {}
            end
            local actions = {}
            for i, a in ipairs(def.actions or {}) do
                actions[i] = { name = a.name, titel = a.titel, admin = a.admin == true }
            end
            result[#result + 1] = { key = key, modul = def.modul, reiter = def.reiter, titel = def.titel,
                rows = type(rows) == "table" and rows or {}, actions = actions }
        end
    end
    return result
end

function U.encode(farmId)
    return HW.codec.encode({
        sections = U.collect(farmId),
        due = HW.due.collect(farmId),
        monat = HW.month(),
    })
end

-- C: vom Server gelieferter Stand
function U.apply(farmId, text)
    local data = HW.codec.decode(text)
    if type(data) ~= "table" then return false end
    U.client[farmId] = data
    return true
end

-- C: Daten fuer die Seite (nil, solange nichts da ist)
function U.get(farmId)
    return U.client[farmId]
end

-- S: Menue-Daten eines Hofs neu senden (Module rufen das nach einer Aenderung; der Kern am Monatsende)
function U.push(farmId)
    return HW.net.setState("menu", farmId)
end
