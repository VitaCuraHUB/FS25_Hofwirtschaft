-- Attrappen fuer die Offline-Tests des Moduls Richtlinien (rl). Wird nach tests/core/stubs.lua geladen.
-- Mit reloadMod{ rl = true } wird das Modul geladen und die RedTape-Attrappe um das erweitert, was das Modul liest:
--   RTPolicies 2..10 (nach RedTape 1.0.3.0 src/system/PolicyList.lua), PolicySystem:WarnAndFine / recordWarning
--   (PolicySystem.lua:400-414), getWarningCountForFarmPolicy (:416), getProgressForFarm (:433), InfoGatherer mit
--   gatherers.farms:getFarmData (FarmGatherer.lua:134) und gatherers.farmlands:getFarmlandData (FarmlandGatherer.lua:73),
--   RTPolicyPointsEvent / WarningEvent / FineEvent / ClearWarningsEvent (src/events), Spiel-Welt (Ackerflaechen, Tiere,
--   Fahrzeuge). Ohne die Option bleibt das Modul leer (Kern-Tests rechnen mit leeren Modulen, siehe HWRichtlinien.lua).
-- Die Attrappen bilden nur nach, was das Modul beruehrt.

local opts = STUB_OPTS or {}
-- R2 (Duengeobergrenze) startet seit Alex' Entscheidung ausgeschaltet. Die rl-Tests pruefen den Baustein weiter
-- und schalten ihn dafuer ein; mit reloadMod{ r2Aus = true } bleibt die Vorgabe.
if STUB_OPTS ~= nil and not opts.r2Aus and opts.bausteineAn == nil then STUB_OPTS.bausteineAn = "R2" end
-- (die fruehere Marke HW_RL_TEST_LEER ist entfallen: der Testlaeufer laedt Module nur fuer ihre eigenen Tests)

Stub.rl = { }

if opts.rl == true then
    local R = Stub.rl

    -- ------------------------------------------------------------------ Spiel-Welt
    R.farmData = {}        -- farmId -> Daten wie RTFarmGatherer:getFarmData
    R.farmland = {}        -- farmlandId -> Daten wie RTFarmlandGatherer:getFarmlandData
    R.felder = {}          -- Liste der Aecker (Spiel)
    R.fruechte = {}        -- feldId -> { name, state } Frucht in der Feldmitte jetzt
    R.staelle = {}         -- Liste { farmId, tiere }
    R.fahrzeuge = {}       -- Liste der Fahrzeuge
    R.events = {}          -- vom Modul an RedTape gesendete Ereignisse

    local function farmData(farmId)
        if R.farmData[farmId] == nil then
            R.farmData[farmId] = { monthlySprayViolations = 0, monthlyEmptyStrawCount = 0, monthlyFullSlurryCount = 0,
                monthlyEmptyFoodCount = 0, monthlyLowProductivityHusbandry = 0, monthlyAnimalSpaceViolations = 0,
                monthlyRestrictedSlurryViolations = 0, currentManureLevel = 0, monthlyAnimalHours = 0,
                sprayHistory = {}, produceHistory = {}, biAnnualCutTrees = 0, biAnnualPlantedTrees = 0, monthlyDetail = {} }
        end
        return R.farmData[farmId]
    end
    R.farm = farmData

    FruitType = { GRAPE = 1, OLIVE = 2, GRASS = 3, MEADOW = 4, ALFALFA = 5, CLOVER = 6 }
    local fruitNames = { [1] = "GRAPE", [2] = "OLIVE", [3] = "GRASS", [4] = "MEADOW", [5] = "ALFALFA", [6] = "CLOVER",
        [10] = "WHEAT", [11] = "BARLEY", [12] = "CANOLA", [13] = "MAIZE", [14] = "POTATO", [15] = "OILSEEDRADISH", [16] = "SUGARBEET" }
    R.fruitIndex = {}
    for idx, name in pairs(fruitNames) do R.fruitIndex[name] = idx end
    g_fruitTypeManager = { getFruitTypeByIndex = function(_, idx)
        if fruitNames[idx] == nil then return nil end
        return { name = fruitNames[idx], maxHarvestingGrowthState = 7, cutState = 8 }
    end }
    FSDensityMapUtil = { getFruitTypeIndexAtWorldPos = function(x, z)
        local f = R.fruechte[x]
        if f == nil then return nil end
        return R.fruitIndex[f[1]], f[2]
    end }
    FillType = { MANURE = 1 }
    g_fillTypeManager = { getFillTypeNameByIndex = function(_, idx) return idx == 1 and "MANURE" or "?" end }

    g_farmlandManager = { farmlands = {} }
    g_currentMission.environment.daysPerPeriod = 1
    g_currentMission.husbandrySystem = { placeables = {} }
    g_currentMission.vehicleSystem = { vehicles = {} }
    VehiclePropertyState = { OWNED = 1, LEASED = 2, MISSION = 3 }

    -- Acker anlegen: farmId, Nummer, Hektar. fruit = { [monat] = "WHEAT" } fuer die Historie, ernten = { name1, name2 }
    function R.addAcker(farmId, nr, ha, fruit, ernten, jetzt)
        local data = { fruitHistory = {}, harvestedCropsHistory = {}, rotationExceptions = 0, fallowMonths = 0 }
        for monat, name in pairs(fruit or {}) do data.fruitHistory[monat] = { name = name, growthState = 4 } end
        for i, name in ipairs(ernten or {}) do data.harvestedCropsHistory[i] = { name = name, month = 0 } end
        R.farmland[nr] = data
        local field = { fieldId = nr, getAreaHa = function() return ha end, getCenterOfFieldWorldPosition = function() return nr, nr end }
        g_farmlandManager.farmlands[nr] = { id = nr, farmId = farmId, field = field, showOnFarmlandsScreen = true }
        if jetzt ~= nil then R.fruechte[nr] = { jetzt, 4 } end
        return data
    end

    function R.setzeFrucht(nr, name, state) R.fruechte[nr] = name ~= nil and { name, state or 4 } or nil end

    function R.addStall(farmId, tiere)
        local stall = { isDeleted = false, tiere = tiere }
        function stall:getOwnerFarmId() return farmId end
        function stall:getNumOfAnimals() return self.tiere end
        table.insert(g_currentMission.husbandrySystem.placeables, stall)
        return stall
    end

    function R.addFahrzeug(farmId, uid, name, preis, schaden, eigen)
        local v = { uniqueId = uid, price = preis, damage = schaden, propertyState = (eigen == false) and VehiclePropertyState.LEASED or VehiclePropertyState.OWNED }
        function v:getOwnerFarmId() return farmId end
        function v:getPrice() return self.price end
        function v:getDamageAmount() return self.damage end
        function v:getName() return name end
        function v:getRepairPrice() return math.floor(self.price * self.damage * 0.1) end
        table.insert(g_currentMission.vehicleSystem.vehicles, v)
        return v
    end

    -- ------------------------------------------------------------------ RedTape erweitern
    local origLoadRT = Stub.loadRT
    function Stub.loadRT()
        origLoadRT()
        local E = Stub.RT
        g_i18n.texts._global.rt_policy_a = "RT-Richtlinie A"
        local months = { "Januar", "Februar", "Maerz", "April", "Mai", "Juni", "Juli", "August", "September", "Oktober", "November", "Dezember" }
        for i, name in ipairs(months) do g_i18n.texts._global["ui_month" .. i] = name end
        local names = { [2] = "rt_policy_sprayviolation", [3] = "rt_policy_empty_straw", [4] = "rt_policy_full_slurry",
            [5] = "rt_policy_empty_food", [6] = "rt_policy_animal_space", [7] = "rt_policy_animal_productivity",
            [8] = "rt_policy_manure_spreading", [9] = "rt_policy_restricted_slurry", [10] = "rt_policy_sustainable_forestry" }
        local function orig(idx) return function(info, policy, farmId) Stub.rtLog[#Stub.rtLog + 1] = "eval" .. idx .. ":" .. tostring(farmId); return { { cell1 = "orig" .. idx, cell2 = "", cell3 = "" } } end end
        local fields = {
            [2] = { periodicReward = 5, finePerViolation = 100, warningThreshold = 10, maxWarnings = 1, evaluationInterval = 1 },
            [3] = { periodicReward = 5, finePerViolation = 50, warningThreshold = 24, maxWarnings = 1, evaluationInterval = 1 },
            [4] = { periodicReward = 5, finePerViolation = 80, warningThreshold = 12, maxWarnings = 1, evaluationInterval = 1 },
            [5] = { periodicReward = 5, finePerViolation = 100, warningThreshold = 6, maxWarnings = 1, evaluationInterval = 1 },
            [6] = { periodicReward = 10, finePerViolation = 50, warningThreshold = 24, maxWarnings = 1, evaluationInterval = 1 },
            [7] = { periodicReward = 5, finePerViolation = 100, warningThreshold = 24, maxWarnings = 1, evaluationInterval = 1 },
            [8] = { periodicReward = 50, periodicPenalty = -100, finePerViolation = 5000, maxWarnings = 0, evaluationInterval = 1 },
            [9] = { periodicReward = 20, finePerViolation = 5, warningThreshold = 50, maxWarnings = 1, evaluationInterval = 1 },
            [10] = { excessCutFinePerTree = 250, pointsPerNetTree = 1, penaltyPointsPerTree = -5, maxWarnings = 0, evaluationInterval = 1 },
        }
        for idx = 2, 10 do
            local info = { id = idx, name = names[idx], description = names[idx], report_description = names[idx], probability = 0.5,
                activate = function() end, evaluate = nil }
            for k, v in pairs(fields[idx]) do info[k] = v end
            info.evaluate = orig(idx)
            E.RTPolicies[idx] = info
            g_i18n.texts._global[names[idx]] = "RT-Name " .. idx
        end
        E.RTPolicies[1].periodicPenalty = -200
        function E.RedTape.getElapsedMonths() return Stub.rl.elapsed or 100 end

        -- system/EventLog.lua und instances/EventLogItem.lua: nur, was die Einblendungen betrifft
        E.RTEventLogItem = { EVENT_TYPE = { NONE = 0, POLICY_POINTS = 1, POLICY_ACTIVATED = 2, POLICY_COMPLETED = 3,
            SCHEME_ACTIVATED = 4, SCHEME_PAYOUT = 5, SCHEME_EXPIRED = 6, POLICY_WARNING = 7, POLICY_FINE = 8 } }
        E.RTEventLog = {}
        Stub.rl.eventLog = {}
        function E.RTEventLog:addEvent(farmId, eventType, detail, sendNotification)
            Stub.rl.eventLog[#Stub.rl.eventLog + 1] = { farmId = farmId, art = eventType, melden = sendNotification }
        end
        E.RTPolicySystem.DESIRED_POLICY_COUNT = 10

        -- Ereignisse an den Server (wie src/events): hier nur aufgezeichnet
        local function event(kind) return function(...)
            local a = { ... }
            local e = { kind = kind, a = a, writeStream = function() end }
            R.events[#R.events + 1] = e
            return e
        end end
        E.RTPolicyPointsEvent = { new = event("points") }
        E.RTPolicyWarningEvent = { new = event("warning") }
        E.RTPolicyFineEvent = { new = event("fine") }
        E.RTPolicyClearWarningsEvent = { new = event("clear") }

        -- PolicySystem.lua:400-414 (WarnAndFine), :416 (getWarningCountForFarmPolicy), :433 (getProgressForFarm)
        local PS = E.RTPolicySystem
        PS.THRESHOLDS = { 1500, 750, 300, 0 }
        function PS:getWarningCountForFarmPolicy(farmId, policyIndex)
            for _, w in pairs(self.warnings or {}) do
                if w.farmId == farmId and w.policyIndex == policyIndex then return w.warningCount end
            end
            return 0
        end
        function PS:WarnAndFine(policyInfo, policy, farmId, fineIfDue, skipWarning)
            fineIfDue = math.abs(fineIfDue)
            local maxWarningsReached = false
            if not skipWarning then
                local future = policy:getWarningCount(farmId) + 1
                if future > (policyInfo.maxWarnings or 1) then maxWarningsReached = true end
                g_client:getServerConnection():sendEvent(E.RTPolicyWarningEvent.new(farmId, policy.policyIndex))
                self.warnings = self.warnings or {}
                local found = false
                for _, w in pairs(self.warnings) do
                    if w.farmId == farmId and w.policyIndex == policy.policyIndex then w.warningCount = w.warningCount + 1; found = true end
                end
                if not found then table.insert(self.warnings, { farmId = farmId, policyIndex = policy.policyIndex, warningCount = 1 }) end
            end
            if (maxWarningsReached or skipWarning) and fineIfDue > 0 then
                g_client:getServerConnection():sendEvent(E.RTPolicyFineEvent.new(farmId, policy.policyIndex, fineIfDue))
            end
        end
        function PS:getProgressForFarm(farmId)
            if farmId == nil or farmId == 0 then return nil end
            local points = (self.points or {})[farmId] or 0
            local tier = 4
            for t = 1, 4 do if points >= PS.THRESHOLDS[t] then tier = t; break end end
            return { points = points, tier = tier }
        end
        function E.RTPolicy:getWarningCount(farmId)
            return g_currentMission.RedTape.PolicySystem:getWarningCountForFarmPolicy(farmId, self.policyIndex)
        end

        -- InfoGatherer (InfoGatherer.lua:5-12): Daten kommen aus Stub.rl
        local origLoad = E.RedTape.loadMap
        function E.RedTape:loadMap()
            origLoad(self)
            self.InfoGatherer = { gatherers = {
                farms = { getFarmData = function(_, farmId) return farmData(farmId) end },
                farmlands = { getFarmlandData = function(_, id)
                    if R.farmland[id] == nil then R.farmland[id] = { fruitHistory = {}, harvestedCropsHistory = {}, rotationExceptions = 0, fallowMonths = 0 } end
                    return R.farmland[id]
                end },
            } }
            self.settings = { manureStorageLimit = 5000 }
            self.SchemeSystem.getIsSchemeVehicle = function(_, farmId, vehicle) return vehicle.isSchemeVehicle == true end
        end
        E.RedTape.loadMap = E.RedTape.loadMap

        -- RedTapes Liste und Menue (Client): nur die Teile, die das Modul haengt
        E.RTActivePoliciesRenderer = {}
        function E.RTActivePoliciesRenderer:populateCellForItemInSection(list, section, index, cell)
            local policy = self.data[index]
            cell:getAttribute("name"):setText(policy:getName())
        end
        E.MenuRedTape = {}
        function E.MenuRedTape:displaySelectedPolicy()
            local policy = self.activePoliciesRenderer.data[self.activePoliciesTable.selectedIndex]
            if policy ~= nil then self.selectedPolicyDescription:setText(policy:getDescription()) end
        end
    end
end

-- Anwesenheit: in den Tests sind die Spieler beider Hoefe online (sonst gibt es keine Bussgelder), ausser mit
-- reloadMod{ abwesend = true }. Stub.rl.da(farmId, bool) aendert das je Hof.
if opts.rl == true then
    function Stub.rl.da(farmId, da)
        g_farmManager:getFarmById(farmId).activeUsers = da and { "spieler" } or {}
    end
    for farmId in pairs(g_farmManager.farmIdToFarm) do Stub.rl.da(farmId, not opts.abwesend) end
    Stub.rl.elapsed = nil      -- Monate der Frucht-Aufzeichnung (nil = lange genug)
end

-- Einfuehrungsphase der eigenen Bausteine beenden (sonst gibt es drei Monate nur Hinweise)
if opts.rl == true then
    function Stub.rl.keineEinfuehrung()
        for _, b in ipairs({ "R1", "R2", "R3", "R4", "R6" }) do HW.settings.introStart[b] = -100 end
    end
end
