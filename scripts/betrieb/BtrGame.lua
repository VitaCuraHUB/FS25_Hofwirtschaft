-- FS25_Hofwirtschaft - Betrieb (btr): Zugriff aufs Spiel an EINER Stelle (Fahrzeuge, Felder, Tiere, Hoefe,
-- FieldLeasing, BankCredit-Leitzins). Alles geschuetzt (pcall) und nil-sicher; jede Funktion liefert bei
-- Problemen einen harmlosen Ersatzwert. UNGETESTET im Spiel: Namen und Felder sind aus dem Quelltext von
-- BankCredit 1.1.0.1 und FieldLeasing 1.0.0.1 abgeleitet bzw. aus dem Grundspiel bekannt, nicht gemessen.

BtrGame = {}
local G = BtrGame

G.FL = "FS25_FieldLeasing"
-- getestete FieldLeasing-Versionen (zusaetzlich zur Freigabeliste der Einstellungsdatei)
G.FL_TESTED = { ["1.0.0.1"] = true }

local function try(fn, ...)
    local ok, a, b, c = pcall(fn, ...)
    if ok then return a, b, c end
    return nil
end

-- ------------------------------------------------------------------ Hoefe

-- Liste der Hof-Nummern (ohne Zuschauer-Hof 0)
function G.farmIds()
    local ids = {}
    local list = nil
    if g_farmManager ~= nil then
        if type(g_farmManager.getFarms) == "function" then list = try(g_farmManager.getFarms, g_farmManager) end
        if list == nil then list = g_farmManager.farms end
    end
    for _, farm in pairs(list or {}) do
        if type(farm) == "table" and type(farm.farmId) == "number" and farm.farmId > 0 and not farm.isSpectator and HW.vehicles.isRealFarm(farm.farmId) then
            ids[#ids + 1] = farm.farmId
        end
    end
    table.sort(ids)
    return ids
end

function G.farmExists(farmId)
    for _, id in ipairs(G.farmIds()) do
        if id == farmId then return true end
    end
    return false
end

-- ------------------------------------------------------------------ Fahrzeuge

local function isOwned(vehicle)
    if VehiclePropertyState ~= nil and vehicle.propertyState ~= nil then
        return vehicle.propertyState == VehiclePropertyState.OWNED
    end
    return true
end

-- eigene (gekaufte, nicht geleaste) Fahrzeuge eines Hofs. Vorschau-Fahrzeuge haben farm=0 und fallen heraus.
function G.fahrzeuge(farmId)
    local list = {}
    local sys = g_currentMission ~= nil and g_currentMission.vehicleSystem or nil
    if sys == nil or type(sys.vehicles) ~= "table" then return list end
    for _, v in pairs(sys.vehicles) do
        if type(v) == "table" and v.ownerFarmId == farmId and isOwned(v) then
            list[#list + 1] = v
        end
    end
    table.sort(list, function(a, b) return tostring(G.fahrzeugId(a)) < tostring(G.fahrzeugId(b)) end)
    return list
end

function G.fahrzeugId(v)
    return v.uniqueId or v.id
end

function G.fahrzeugName(v)
    local n = try(function() return v:getFullName() end)
    if n == nil then n = v.configFileNameClean or v.typeName or "?" end
    return tostring(n)
end

function G.zeitwert(v)
    local p = try(function() return v:getSellPrice() end)
    if type(p) ~= "number" then return 0 end
    return p
end

function G.flottenwert(farmId)
    local sum = 0
    for _, v in ipairs(G.fahrzeuge(farmId)) do sum = sum + G.zeitwert(v) end
    return sum
end

-- Wearable: Schaden 0..1 (nil, wenn das Fahrzeug keinen Verschleiss kennt)
function G.schaden(v)
    return try(function() return v:getDamageAmount() end)
end

function G.setSchaden(v, wert)
    local ok = pcall(function() v:setDamageAmount(wert, true) end)
    return ok
end

-- Reparaturpreis laut Spiel (Wearable:getRepairPrice), nil wenn nicht messbar
function G.reparaturPreis(v)
    local p = try(function() return v:getRepairPrice() end)
    if type(p) == "number" then return p end
    return nil
end

-- Fahrzeuge, die einen Maschinenbruch bekommen koennen: Verschleiss bekannt, noch nicht fast hinueber
function G.bruchKandidaten(farmId)
    local list = {}
    for _, v in ipairs(G.fahrzeuge(farmId)) do
        local d = G.schaden(v)
        if type(d) == "number" and d < 0.8 and G.reparaturPreis(v) ~= nil then list[#list + 1] = v end
    end
    return list
end

-- ------------------------------------------------------------------ Felder und Tiere

-- bestellte Flaeche in ha (stehende Frucht) auf Feldern des Hofs. UNGETESTET: Feldzustand im Spiel.
function G.bestellteHa(farmId)
    local ha = 0
    pcall(function()
        for _, field in pairs(g_fieldManager:getFields()) do
            local farmland = field.farmland
            local owner = farmland ~= nil and g_farmlandManager:getFarmlandOwner(farmland.id) or nil
            if owner == farmId then
                local state = field.fieldState
                if state ~= nil and field.getCenterPosition ~= nil then
                    local x, z = field:getCenterPosition()
                    state:update(x, z)
                end
                if state ~= nil and (state.fruitTypeIndex or 0) > 0 and (state.growthState or 0) > 0 then
                    ha = ha + (field.areaHa or field.fieldArea or 0)
                end
            end
        end
    end)
    return ha
end

-- gesamte Feldflaeche des Hofs in ha (auch unbestellt): Grundlage der Hagelpraemie. UNGETESTET.
function G.feldHa(farmId)
    local ha = 0
    pcall(function()
        for _, field in pairs(g_fieldManager:getFields()) do
            local farmland = field.farmland
            if farmland ~= nil and g_farmlandManager:getFarmlandOwner(farmland.id) == farmId then
                ha = ha + (field.areaHa or field.fieldArea or 0)
            end
        end
    end)
    return ha
end

-- Zahl der Tiere des Hofs. UNGETESTET.
function G.tiere(farmId)
    local n = 0
    pcall(function()
        for _, placeable in pairs(g_currentMission.placeableSystem.placeables) do
            if placeable.spec_husbandryAnimals ~= nil and placeable:getOwnerFarmId() == farmId then
                if placeable.getNumOfAnimals ~= nil then
                    n = n + (placeable:getNumOfAnimals() or 0)
                else
                    for _, cluster in pairs(placeable:getClusters() or {}) do n = n + (cluster.numAnimals or 0) end
                end
            end
        end
    end)
    return n
end

-- ------------------------------------------------------------------ BankCredit

-- Leitzins (aktueller Basissatz in Prozent) aus BankCredits InterestRateModel, sonst nil
function G.leitzins()
    local bc = HW.access.bc ~= nil and HW.access.bc() or nil
    if bc == nil or bc.rateModel == nil then return nil end
    local r = try(function() return bc.rateModel:getRate() end)
    if type(r) == "number" then return r end
    return nil
end

-- Bewertungsfaktor fuer Farmland in BankCredits Sicherheiten (CreditService.LIQUIDITY.farmland)
function G.liquiditaetFarmland()
    local credit = HW.access.env(HW.access.BC, "CreditService")
    if type(credit) == "table" and type(credit.LIQUIDITY) == "table" and type(credit.LIQUIDITY.farmland) == "number" then
        return credit.LIQUIDITY.farmland
    end
    return nil
end

-- ------------------------------------------------------------------ FieldLeasing

function G.flVorhanden()
    return HW.access.present(G.FL)
end

-- FieldLeasing da UND getestete oder freigegebene Version
function G.flNutzbar()
    if not G.flVorhanden() then return false end
    local v = HW.access.version(G.FL)
    if v == nil then return false end
    return G.FL_TESTED[v] == true or HW.settings.isReleased(G.FL, v)
end

function G.flManager()
    if not G.flNutzbar() then return nil end
    local m = HW.access.env(G.FL, "g_fieldLeasingManager")
    if type(m) == "table" then return m end
    return nil
end

-- Pachtvertraege: Liste { farmlandId, farmId, price, duration }. price = Kaufpreis des Farmlands
-- (FieldLeaseAgreement.price ist der Preis, nicht die Monatspacht).
function G.pachtVertraege(farmId)
    local list = {}
    local m = G.flManager()
    if m == nil or type(m.fieldLeaseAgreements) ~= "table" then return list end
    for farmlandId, a in pairs(m.fieldLeaseAgreements) do
        if type(a) == "table" and (farmId == nil or a.farmId == farmId) then
            list[#list + 1] = { farmlandId = a.farmlandId or farmlandId, farmId = a.farmId, price = a.price or 0,
                duration = a.duration or 0 }
        end
    end
    table.sort(list, function(a, b) return a.farmlandId < b.farmlandId end)
    return list
end

-- aktueller Kaufpreis eines Farmlands (BankCredit bewertet nach farmland.price), sonst der gemerkte Preis
function G.farmlandPreis(farmlandId, ersatz)
    local p = try(function() return g_farmlandManager:getFarmlandById(farmlandId).price end)
    if type(p) == "number" then return p end
    return ersatz or 0
end

-- Preisfaktor von FieldLeasing in Prozent des Kaufpreises je Jahr (priceMultiplier, Vorgabe 1,0)
function G.flProzent()
    local m = G.flManager()
    if m == nil or type(m.priceMultiplier) ~= "number" then return nil end
    return m.priceMultiplier
end

function G.flMindestdauer()
    local m = G.flManager()
    if m == nil then return nil end
    return m.minDuration
end

-- Mindestlaufzeit anheben (nur Laufzeit-Wert der fremden Mod, keine Datei). Liefert true, wenn geaendert.
function G.flSetzeMindestdauer(monate)
    local m = G.flManager()
    if m == nil or type(m.minDuration) ~= "number" or m.minDuration >= monate then return false end
    local ok = pcall(function()
        if type(m.updateMinDuration) == "function" then
            m:updateMinDuration(monate, false)
        else
            m.minDuration = monate
        end
    end)
    return ok
end
