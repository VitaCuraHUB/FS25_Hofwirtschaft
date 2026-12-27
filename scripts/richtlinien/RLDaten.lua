-- FS25_Hofwirtschaft - Modul 1 Richtlinien (rl): Messung. Liest Spiel und RedTape und liefert eine schlichte Tabelle
-- (siehe RLStatus.lua, Feld "m"). Nur Server. Jeder Zugriff ist geschuetzt: fehlt etwas, bleibt der Wert leer.
-- Gelesen aus RedTape 1.0.3.0: InfoGatherer.gatherers.farms:getFarmData (FarmGatherer.lua:134), .farmlands:getFarmlandData
-- (FarmlandGatherer.lua:73), PolicySystem (PolicySystem.lua). Fahrzeuge: Engine-API, im Spiel UNGETESTET.

local RL = HW.rl
local C = RL.calc

local D = {}
RL.daten = D

local function try(fn, ...)
    local ok, a, b = pcall(fn, ...)
    if ok then return a, b end
    return nil
end

-- RedTape-Instanz (Phase 3) oder nil
function D.rt()
    return HW.access.rt()
end

local function gatherer(rt, key)
    if rt == nil or rt.InfoGatherer == nil then return nil end
    return (rt.InfoGatherer.gatherers or {})[key]
end

-- Tiere des Hofs: Anzahl und Zahl der Staelle mit Tieren
function D.tiere(farmId)
    local n, staelle = 0, 0
    local sys = g_currentMission ~= nil and g_currentMission.husbandrySystem or nil
    for _, h in pairs((sys and sys.placeables) or {}) do
        if not h.isDeleted and not h.isDeleting and try(h.getOwnerFarmId, h) == farmId then
            local k = try(h.getNumOfAnimals, h)
            if type(k) ~= "number" then k = 0 end
            if k > 0 then
                n = n + k
                staelle = staelle + 1
            end
        end
    end
    return n, staelle
end

-- Was koennen die Staelle des Hofs? nil, wenn kein Stall da ist oder seine Teile nicht zu erkennen sind
function D.stall(farmId)
    local st, gesehen = { stroh = false, futter = false, guelle = false }, false
    local sys = g_currentMission ~= nil and g_currentMission.husbandrySystem or nil
    for _, h in pairs((sys and sys.placeables) or {}) do
        if not h.isDeleted and not h.isDeleting and try(h.getOwnerFarmId, h) == farmId then
            if h.spec_husbandryStraw ~= nil or h.spec_husbandryFood ~= nil or h.spec_husbandryLiquidManure ~= nil then
                gesehen = true
                st.stroh = st.stroh or h.spec_husbandryStraw ~= nil
                st.futter = st.futter or h.spec_husbandryFood ~= nil
                st.guelle = st.guelle or h.spec_husbandryLiquidManure ~= nil
            end
        end
    end
    if gesehen then return st end
    return nil
end

-- Namen der Fruechte, die RedTape beim Fruchtwechsel ueberspringt (Wein, Oliven, Gras ...)
function D.fruchtwechselAusnahmen()
    local skip = {}
    if FruitType == nil or g_fruitTypeManager == nil then return skip end
    local indizes = { FruitType.GRAPE, FruitType.OLIVE, FruitType.GRASS, FruitType.MEADOW, FruitType.ALFALFA, FruitType.CLOVER }
    for _, idx in pairs(indizes) do
        local ft = try(g_fruitTypeManager.getFruitTypeByIndex, g_fruitTypeManager, idx)
        if ft ~= nil and ft.name ~= nil then skip[ft.name] = true end
    end
    return skip
end

-- Frucht in der Feldmitte jetzt: name, Wachstumsstufe, letzte erntbare Stufe
local function feldFrucht(field)
    if FSDensityMapUtil == nil or field == nil then return nil end
    local x, z = try(field.getCenterOfFieldWorldPosition, field)
    if x == nil then return nil end
    local idx, state = try(FSDensityMapUtil.getFruitTypeIndexAtWorldPos, x, z)
    if idx == nil then return nil end
    local ft = try(g_fruitTypeManager.getFruitTypeByIndex, g_fruitTypeManager, idx)
    if ft == nil then return nil end
    return ft.name, state, ft.maxHarvestingGrowthState, ft.witheredState
end

-- Aecker des Hofs. winter = true: zusaetzlich die Frucht auf dem Feld jetzt bestimmen (R4)
function D.felder(farmId, rt, winter)
    local felder = {}
    local ackerHa = 0
    local fg = gatherer(rt, "farmlands")
    local manager = g_farmlandManager
    local diag = { farmlands = 0, eigene = 0, mitFeld = 0, wegA = 0, wegB = 0, wegC = 0 }
    for _, farmland in pairs((manager and manager.farmlands) or {}) do
        diag.farmlands = diag.farmlands + 1
        if farmland.farmId == farmId then diag.eigene = diag.eigene + 1 end
        if farmland.farmId == farmId and farmland.field ~= nil then
            diag.mitFeld = diag.mitFeld + 1
            -- Flaeche des Felds: drei Wege, der erste mit einem Wert > 0 gilt (Lauf 0.2.92: Hof mit Aeckern galt als "ohne Acker")
            local field = farmland.field
            local ha = try(field.getAreaHa, field)
            if type(ha) == "number" and ha > 0 then
                diag.wegA = diag.wegA + 1
            else
                ha = tonumber(field.areaHa) or tonumber(field.fieldArea)
                if type(ha) == "number" and ha > 0 then
                    diag.wegB = diag.wegB + 1
                else
                    local d = fg ~= nil and try(fg.getFarmlandData, fg, farmland.id) or nil
                    ha = d ~= nil and tonumber(d.areaHa) or 0      -- RedTapes eigene Messung (ganze Hektar)
                    if ha > 0 then diag.wegC = diag.wegC + 1 end
                end
            end
            local data = fg ~= nil and try(fg.getFarmlandData, fg, farmland.id) or {}
            local f = {
                id = farmland.id,
                nr = (farmland.field.fieldId or farmland.field.farmlandId or farmland.id),
                ha = ha,
                fruit = data.fruitHistory or {},
                ernten = {},
                ausnahmen = data.rotationExceptions or 0,
                brachMonate = data.fallowMonths or 0,
            }
            local h = data.harvestedCropsHistory or {}
            if h[1] ~= nil then f.ernten[1] = h[1].name end
            if h[2] ~= nil then f.ernten[2] = h[2].name end
            if h[3] ~= nil then f.ernten[3] = h[3].name end
            local n = field.getName ~= nil and try(field.getName, field) or nil
            f.name = n ~= nil and tostring(n) or nil
            if winter then
                local name, state, maxErnte, verdorrt = feldFrucht(farmland.field)
                f.aktuell = name
                f.bedeckt = C.istWinterbedeckung(name, state, maxErnte, verdorrt)
            end
            felder[#felder + 1] = f
            ackerHa = ackerHa + ha
        end
    end
    table.sort(felder, function(a, b) return tostring(a.nr) < tostring(b.nr) end)
    -- Diagnose: einmal je Hof und Sitzung ins Log (und bei jedem "Test rl: messung")
    D.diag = D.diag or {}
    local zeile = string.format("Messung Acker Hof %s: Farmlands gesamt %d, eigene %d, davon mit Feld %d, Flaeche %.2f ha (getAreaHa %d, Feldwert %d, RedTape %d)",
        tostring(farmId), diag.farmlands, diag.eigene, diag.mitFeld, ackerHa, diag.wegA, diag.wegB, diag.wegC)
    if D.diag[farmId] ~= zeile and (D.diagLaut or D.diag[farmId] == nil) then HW.log("rl", zeile) end
    D.diag[farmId] = zeile
    return felder, ackerHa
end

-- Fahrzeuge des Hofs, die zur HU zaehlen koennen: nur eigene (OWNED), keine Leihgeraete aus Programmen.
-- Neupreis und Schaden sind Engine-API: im Spiel UNGETESTET (getPrice, getDamageAmount, uniqueId).
function D.fahrzeuge(farmId, rt)
    local liste = {}
    local sys = g_currentMission ~= nil and g_currentMission.vehicleSystem or nil
    local alle = (sys and sys.vehicles) or (g_currentMission and g_currentMission.vehicles) or {}
    for _, v in pairs(alle) do
        if type(v) == "table" and not v.isDeleted and not v.isDeleting and try(v.getOwnerFarmId, v) == farmId then
            local eigen = true
            if VehiclePropertyState ~= nil and v.propertyState ~= nil and v.propertyState ~= VehiclePropertyState.OWNED then
                eigen = false
            end
            if eigen and rt ~= nil and rt.SchemeSystem ~= nil and rt.SchemeSystem.getIsSchemeVehicle ~= nil then
                if try(rt.SchemeSystem.getIsSchemeVehicle, rt.SchemeSystem, farmId, v) == true then eigen = false end
            end
            local schaden = v.getDamageAmount ~= nil and try(v.getDamageAmount, v) or nil
            if eigen and type(schaden) == "number" and v.uniqueId ~= nil then
                local preis = (v.getPrice ~= nil and try(v.getPrice, v)) or v.price or 0
                if type(preis) == "number" and preis > 0 then
                    liste[#liste + 1] = {
                        uid = tostring(v.uniqueId),
                        name = (v.getName ~= nil and try(v.getName, v)) or "?",
                        preis = preis,
                        schaden = schaden,
                        reparatur = v.getRepairPrice ~= nil and try(v.getRepairPrice, v) or nil,
                    }
                end
            end
        end
    end
    return liste
end

-- Die Messung eines Hofs. opts = { winter = true } fuer die Feldfruechte, { fahrzeuge = false } zum Auslassen
function D.messung(farmId, opts)
    opts = opts or {}
    local rt = D.rt()
    local env = g_currentMission ~= nil and g_currentMission.environment or {}
    local m = {
        farmId = farmId,
        monat = HW.month(),
        tageProMonat = env.daysPerPeriod or 1,
        tiere = 0, staelle = 0,
        mistLiter = 0, mistProduziert6 = 0, mistLagerGrenze = 5000,
        ackerHa = 0, felder = {}, spray = {},
        wald = { gefaellt = 0, gepflanzt = 0 },
        rt = {}, fahrzeuge = {}, fahrzeugeGemessen = opts.fahrzeuge ~= false, warnungen = {}, naechste = {}, rtSkip = D.fruchtwechselAusnahmen(),
    }
    m.tiere, m.staelle = D.tiere(farmId)
    m.stall = D.stall(farmId)

    local fg = gatherer(rt, "farms")
    local fd = fg ~= nil and try(fg.getFarmData, fg, farmId) or nil
    if fd ~= nil then
        m.rt = {
            sprayViol = fd.monthlySprayViolations or 0, strohLeer = fd.monthlyEmptyStrawCount or 0,
            guelleVoll = fd.monthlyFullSlurryCount or 0, futterLeer = fd.monthlyEmptyFoodCount or 0,
            platz = fd.monthlyAnimalSpaceViolations or 0, produktiv = fd.monthlyLowProductivityHusbandry or 0,
            guelleRestr = fd.monthlyRestrictedSlurryViolations or 0, tierStunden = fd.monthlyAnimalHours or 0,
        }
        m.spray = fd.sprayHistory or {}
        m.mistLiter = fd.currentManureLevel or 0
        m.wald = { gefaellt = fd.biAnnualCutTrees or 0, gepflanzt = fd.biAnnualPlantedTrees or 0 }
        local manureName = "MANURE"
        if g_fillTypeManager ~= nil and FillType ~= nil and FillType.MANURE ~= nil then
            manureName = try(g_fillTypeManager.getFillTypeNameByIndex, g_fillTypeManager, FillType.MANURE) or manureName
        end
        for mm = m.monat - 6, m.monat - 1 do
            local h = (fd.produceHistory or {})[mm]
            if h ~= nil and type(h[manureName]) == "number" then m.mistProduziert6 = m.mistProduziert6 + h[manureName] end
        end
    end
    if rt ~= nil and rt.settings ~= nil and type(rt.settings.manureStorageLimit) == "number" then
        m.mistLagerGrenze = rt.settings.manureStorageLimit
    end

    m.felder, m.ackerHa = D.felder(farmId, rt, opts.winter)
    if opts.fahrzeuge ~= false then m.fahrzeuge = D.fahrzeuge(farmId, rt) end

    local ps = rt ~= nil and rt.PolicySystem or nil
    if ps ~= nil then
        for idx = 1, 10 do
            local n = try(ps.getWarningCountForFarmPolicy, ps, farmId, idx)
            if type(n) == "number" then m.warnungen[idx] = n end
        end
        for _, policy in pairs(ps.policies or {}) do
            if policy.policyIndex ~= nil and policy.nextEvaluationMonth ~= nil and policy.nextEvaluationMonth > 0 then
                m.naechste[policy.policyIndex] = policy.nextEvaluationMonth
            end
        end
        local prog = try(ps.getProgressForFarm, ps, farmId)
        if prog ~= nil then m.punkte, m.stufe = prog.points, prog.tier end
    end
    return m
end

-- RedTapes Richtlinien-Eintraege fuer die Zahlen (Bussgelder, Schwellen); leer ohne RedTape
function D.rtInfos()
    local infos = {}
    local policies = HW.access.env(HW.access.RT, "RTPolicies")
    if type(policies) == "table" then
        for idx = 1, 10 do
            local info = rawget(policies, idx)
            if type(info) == "table" then infos[idx] = info end
        end
    end
    return infos
end

-- alle Hoefe, die Richtlinien betreffen (ohne Zuschauer-Hof 0)
function D.hoefe()
    local ids = {}
    if g_farmManager == nil then return ids end
    for id, farm in pairs(g_farmManager.farmIdToFarm or {}) do
        local fid = farm.farmId or id
        if type(fid) == "number" and fid > 0 and HW.vehicles.isRealFarm(fid) then ids[#ids + 1] = fid end
    end
    table.sort(ids)
    return ids
end
