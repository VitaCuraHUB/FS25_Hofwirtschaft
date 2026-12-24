-- FS25_Hofwirtschaft - Bank: Startpakete messen - die Pruef-Funktionen (Kriterien). Nur Server.
-- UNGETESTET im Spiel: alles hier, besonders das Zaehlen von Maschinen, Land, Tieren und Fabriken.

local B = HWBank

local D = {}
B.darlehen = D

local function round(x) return math.floor((tonumber(x) or 0) + 0.5) end

local function besitzer(o)
    if type(o.getOwnerFarmId) == "function" then return o:getOwnerFarmId() end
    return o.ownerFarmId
end

local function gebaeude(farmId, fn)
    local system = g_currentMission.placeableSystem
    for _, o in pairs((system ~= nil and system.placeables) or {}) do
        if besitzer(o) == farmId then fn(o) end
    end
end

-- eigene Maschinen zum Verkehrswert; gemietete und geleaste zaehlen nicht. Liefert Summe und den finanzierten Teil.
function D.maschinen(farmId, st)
    local finanziert = {}
    for _, f in ipairs(st.fz or {}) do
        if (f.uid or "") ~= "" then finanziert[f.uid] = true end
    end
    local summe, davon = 0, 0
    for _, v in pairs(g_currentMission.vehicleSystem.vehicles) do
        if v.ownerFarmId == farmId and v.isDeleted ~= true and HW.vehicles.verwertbar(v)
            and (VehiclePropertyState == nil or v.propertyState == nil or v.propertyState == VehiclePropertyState.OWNED) then
            local wert = HW.vehicles.valueOf(v)
            summe = summe + wert
            local uid = HW.vehicles.identify(v)
            if uid ~= nil and finanziert[uid] then davon = davon + wert end
        end
    end
    return summe, davon
end

local function land(farmId)
    local ha = 0
    for _, l in pairs(g_farmlandManager:getFarmlands()) do
        if g_farmlandManager:getFarmlandOwner(l.id) == farmId then ha = ha + (tonumber(l.areaInHa) or 0) end
    end
    return ha
end

local function tiere(farmId)
    local zahl, staelle = {}, {}
    gebaeude(farmId, function(o)
        if o.spec_husbandryAnimals == nil then return end
        local art = nil
        pcall(function() art = g_currentMission.animalSystem:getTypeByIndex(o:getAnimalTypeIndex()).name end)
        if art == nil then return end
        staelle[art] = (staelle[art] or 0) + 1
        zahl[art] = (zahl[art] or 0) + (o:getNumOfAnimals() or 0)
    end)
    return zahl, staelle
end

local function summeArten(zahlen, arten)
    local s = 0
    for _, art in ipairs(arten or {}) do s = s + (zahlen[art] or 0) end
    return s
end

local function fabriken(farmId)
    local alle = 0
    gebaeude(farmId, function(o)
        if o.spec_productionPoint ~= nil and o.spec_productionPoint.productionPoint ~= nil then alle = alle + 1 end
    end)
    return alle
end

local function summe(reihe)
    local s = 0
    for _, x in ipairs(reihe or {}) do s = s + x end
    return math.max(0, round(s))
end

-- id -> { geld = Betrag statt Zahl, wert(farmId, st, d, k) }
D.KRITERIEN = {
    maschinenNetto = { geld = true, wert = function(farmId, st) return round((D.maschinen(farmId, st))) end },
    hektarEigen = { wert = function(farmId) return math.floor(land(farmId) * 10 + 0.5) / 10 end },
    tiere = { wert = function(farmId, _, _, k) return summeArten((tiere(farmId)), k.tier) end },
    staelle = { wert = function(farmId, _, _, k) local _, staelle = tiere(farmId) return summeArten(staelle, k.tier) end },
    fabrikenBesitz = { wert = function(farmId) return fabriken(farmId) end },
    einnahmen = { geld = true, wert = function(_, _, d, k)
        if k.quelle == nil then return summe(d.u) end
        return summe((d.q or {})[k.quelle])
    end },
}

-- Liefert den Ist-Wert, ob das Ziel "soll" erreicht ist und wie weit es ist (Prozent). Fehler beim Lesen: nicht erfuellt.
function D.messen(farmId, st, d, k, soll)
    local art = D.KRITERIEN[k.id]
    local wert = nil
    if art ~= nil then
        local ok, res = pcall(art.wert, farmId, st, d, k)
        if ok then wert = res else HW.warnOnce("grkrit:" .. tostring(k.id), "Startpaket-Ziel nicht messbar: " .. tostring(res)) end
    else
        HW.warnOnce("grkrit:" .. tostring(k.id), "Startpaket-Ziel: Kriterium unbekannt: " .. tostring(k.id))
    end
    if wert == nil then return 0, false, 0 end
    soll = soll or k.wert or 0
    return wert, wert >= soll, math.floor(wert * 100 / math.max(1, soll))
end
