-- FS25_Hofwirtschaft - Kern: gemeinsame Flaechenmessung (Dorfbrett und Foerderaufgaben). Nur Server.
-- Jede Arbeitsflaeche ruft ihre processingFunction und bekommt die bearbeitete Flaeche in Pixeln zurueck
-- (WorkArea.lua). Die Funktion wird je Fahrzeug umhuellt, nie in der Klasse; das Original laeuft immer.
-- Wer messen will, meldet eine Senke an:
--   HW.flaeche.anmelden(id, { fahrzeuge = function() return { vehicle, ... } end,      -- was umhuellt wird
--                             buchen = function(vehicle, workArea, arbeit, ha, ort) end })
-- ort = { x, z, land, besitzer }: besitzer = Hof, dem das Land an der Stelle gehoert (0 = niemandem),
-- nil = das Spiel kann es nicht sagen. Im Spiel UNGETESTET. Nur ASCII.

HW.flaeche = HW.flaeche or { senken = {}, reihe = {} }
local F = HW.flaeche

local BALLEN_STANDARD = 3     -- Liter je qm Schwad, wenn das Spiel keinen Wert nennt

-- Arbeitsfunktion -> Arbeit. Ohne Eintrag zaehlt die Flaeche nur fuer Senken, die alles nehmen.
local ARBEIT = {
    processSowingMachineArea = "saat", processPlowArea = "pflug", processCultivatorArea = "grubber",
    processRollerArea = "walze", processMowerArea = "mahd", processWeederArea = "striegel",
    processMulcherArea = "mulch", processStonePickerArea = "steine", processSprayerArea = "spritzen",
    processManureSpreaderArea = "duengen", processBalerArea = "ballen",
}
local DUENGER = { FERTILIZER = true, LIQUIDFERTILIZER = true, MANURE = true, LIQUIDMANURE = true, DIGESTATE = true }

function F.anmelden(id, senke)
    if F.senken[id] == nil then F.reihe[#F.reihe + 1] = id end
    F.senken[id] = senke
end

function F.abmelden(id)
    F.senken[id] = nil
    for i = #F.reihe, 1, -1 do
        if F.reihe[i] == id then table.remove(F.reihe, i) end
    end
end

local function pixelZuHa(pixel)
    local ha = 0
    pcall(function() ha = MathUtil.areaToHa(pixel, g_currentMission:getFruitPixelsToSqm()) end)
    return ha
end

-- Die Presse meldet Liter statt Flaeche: ueber den Schwadertrag der Frucht zurueckrechnen
local function literZuHa(fill, liter)
    local jeQm = BALLEN_STANDARD
    pcall(function()
        for _, ft in pairs(g_fruitTypeManager.fruitTypes) do
            local w = ft.windrowFillType
            local idx = type(w) == "table" and w.index or w
            if idx == fill and (tonumber(ft.windrowLiterPerSqm) or 0) > 0 then jeQm = ft.windrowLiterPerSqm end
        end
    end)
    return liter / (jeQm * 10000)
end

-- Hektar, die dieser Aufruf wirklich dazugebracht hat
function F.ha(vehicle, workArea, wert)
    local fn = workArea.functionName or "arbeit"
    if fn == "processBalerArea" then
        return literZuHa(vehicle.spec_baler ~= nil and vehicle.spec_baler.fillEffectType or nil, wert)
    elseif fn == "processPickupCutterArea" then
        -- Aufnahme-Vorsatz (Haecksler, Drescher im Schwad): keine Flaeche, nur die Liter dieses Augenblicks
        local spec = vehicle.spec_cutter
        local liter = spec ~= nil and spec.workAreaParameters ~= nil and tonumber(spec.workAreaParameters.lastLiters) or 0
        return literZuHa(spec ~= nil and spec.currentInputFillType or nil, liter)
    elseif fn == "processCutterArea" then
        -- Schneidwerk meldet die Summe aller seiner Arbeitsflaechen dieses Augenblicks: nur den Zuwachs nehmen
        local jetzt = g_currentMission.time or 0
        local alt = vehicle.hwCutter
        local neu = wert
        if alt ~= nil and alt.t == jetzt and wert >= alt.a then neu = wert - alt.a end
        vehicle.hwCutter = { t = jetzt, a = wert }
        return pixelZuHa(neu)
    end
    return pixelZuHa(wert)
end

local function name(index, verwalter)
    local ok, n = pcall(function() return verwalter:getFillTypeNameByIndex(index) end)
    return ok and n or nil
end

-- Name der Arbeit; beim Spritzer entscheidet die Fuellung (Kalk, Duenger; Pflanzenschutz zaehlt nirgends)
function F.arbeit(vehicle, workArea)
    local a = ARBEIT[workArea.functionName or ""]
    if a ~= "spritzen" then return a end
    local spec = vehicle.spec_sprayer
    local p = spec ~= nil and spec.workAreaParameters or nil
    local ware = p ~= nil and p.sprayFillType ~= nil and name(p.sprayFillType, g_fillTypeManager) or nil
    if ware == "LIME" then return "kalk" end
    if ware ~= nil and DUENGER[ware] then return "duengen" end
    return nil
end

-- Frucht, die eine Saemaschine gerade saet (Name) oder nil
function F.saatgut(vehicle)
    local spec = vehicle.spec_sowingMachine
    local p = spec ~= nil and spec.workAreaParameters or nil
    if p == nil or p.seedsFruitType == nil then return nil end
    local ok, desc = pcall(function() return g_fruitTypeManager:getFruitTypeByIndex(p.seedsFruitType) end)
    return ok and desc ~= nil and desc.name or nil
end

local function punkt(node)
    if node == nil or getWorldTranslation == nil then return nil end
    local x, _, z = getWorldTranslation(node)
    return x, z
end

-- Mitte der Arbeitsflaeche (Breite und Hoehe), ohne Knoten die Maschine selbst
local function mitte(vehicle, workArea)
    local wx, wz = punkt(workArea.width)
    local hx, hz = punkt(workArea.height)
    if wx ~= nil and hx ~= nil then return (wx + hx) / 2, (wz + hz) / 2 end
    local x, z = punkt(workArea.start)
    if x ~= nil then return x, z end
    return punkt(vehicle.rootNode)
end

function F.ort(vehicle, workArea)
    local x, z = mitte(vehicle, workArea)
    local ort = { x = x, z = z }
    local fm = g_farmlandManager
    if fm == nil or fm.getFarmlandIdAtWorldPosition == nil then return ort end
    if x == nil then
        ort.besitzer = 0
        return ort
    end
    ort.land = fm:getFarmlandIdAtWorldPosition(x, z)
    ort.besitzer = ort.land ~= nil and fm:getFarmlandOwner(ort.land) or 0
    return ort
end

function F.melden(vehicle, workArea, wert)
    local ha = F.ha(vehicle, workArea, wert)
    if ha <= 0 then return end
    local ort, arbeit = F.ort(vehicle, workArea), F.arbeit(vehicle, workArea)
    for _, id in ipairs(F.reihe) do
        local s = F.senken[id]
        if s ~= nil then
            local ok, err = pcall(s.buchen, vehicle, workArea, arbeit, ha, ort)
            if not ok then HW.warnOnce("flaeche:" .. id, "Flaechenmessung " .. id .. ": " .. tostring(err)) end
        end
    end
end

-- Wender und Schwader melden Breite mal Fahrweg (Quadratmeter, auch ohne Heu) - das waere Flaeche fuers Spazierenfahren
local OHNE_ERTRAG = { processTedderArea = true, processWindrowerArea = true }

local function zaehltNicht(fn)
    return type(fn) ~= "string" or OHNE_ERTRAG[fn] == true or string.find(fn, "RidgeMarker", 1, true) ~= nil
        or string.find(fn, "Drop", 1, true) ~= nil
end

local function huellen(vehicle)
    local spec = vehicle.spec_workArea
    if spec == nil or type(spec.workAreas) ~= "table" then return end
    for _, wa in pairs(spec.workAreas) do
        if not wa.hwMess and type(wa.processingFunction) == "function" and not zaehltNicht(wa.functionName) then
            wa.hwMess = true
            local orig = wa.processingFunction
            wa.processingFunction = function(veh, workArea, dt)
                local a, b = orig(veh, workArea, dt)
                if type(a) == "number" and a > 0 and next(F.senken) ~= nil and HW.isServer() then
                    local ok, err = pcall(F.melden, veh, workArea, a)
                    if not ok then HW.warnOnce("flaeche:mess", "Flaechenmessung: " .. tostring(err)) end
                end
                return a, b
            end
        end
    end
end

local function baum(vehicle, gesehen, tiefe)
    if vehicle == nil or gesehen[vehicle] or tiefe > 6 then return end
    gesehen[vehicle] = true
    huellen(vehicle)
    local dran = nil
    pcall(function() dran = vehicle.getAttachedImplements ~= nil and vehicle:getAttachedImplements() or nil end)
    for _, impl in pairs(dran or {}) do
        if type(impl) == "table" then baum(impl.object, gesehen, tiefe + 1) end
    end
end

-- alle gewuenschten Fahrzeuge und alles daran umhuellen (Anhaengen geht jederzeit, darum regelmaessig)
function F.scan()
    if not HW.isServer() then return end
    local gesehen = {}
    for _, id in ipairs(F.reihe) do
        local s = F.senken[id]
        if s ~= nil then
            local ok, liste = pcall(s.fahrzeuge)
            if ok then
                for _, v in ipairs(liste or {}) do baum(v, gesehen, 0) end
            else
                HW.warnOnce("flaeche:scan:" .. id, "Flaechenmessung " .. id .. ": " .. tostring(liste))
            end
        end
    end
end
