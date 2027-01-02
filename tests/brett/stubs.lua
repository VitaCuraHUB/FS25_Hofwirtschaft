-- Attrappen fuer das Dorfbrett: Waren, Verkaufsstellen, Staelle, Betriebe, Felder, Silo
local WAREN = { "OILSEEDRADISH", "GRASS", "LIME", "FERTILIZER", "HERBICIDE", "DRYGRASS_WINDROW", "SILAGE", "WHEAT", "BARLEY", "BOARDS", "PLANKS", "WOOL", "GOATMILK", "MILK", "EGG", "HONEY", "FABRIC", "CHEESE", "DIESEL" }
g_fillTypeManager = { byName = {}, names = {} }
for i, n in ipairs(WAREN) do
    g_fillTypeManager.byName[n], g_fillTypeManager.names[i] = i, n
end
function g_fillTypeManager:getFillTypeNameByIndex(i) return self.names[i] end
function g_fillTypeManager:getFillTypeIndexByName(n) return self.byName[n] end
function g_fillTypeManager:getFillTypeByName(n) return { title = n, index = self.byName[n] } end
FillType = { DIESEL = g_fillTypeManager.byName.DIESEL }
VehiclePropertyState = { OWNED = 1, MISSION = 3 }
MoneyType.NEW_ANIMALS_COST = MoneyType.register("newAnimalsCost", "finance_newAnimalsCost")
MoneyType.SOLD_ANIMALS = MoneyType.register("soldAnimals", "finance_soldAnimals")

-- die Hofliste als Klasse, damit updateFarmStats umhuellt werden kann
FarmManager = {}
function FarmManager:updateFarmStats(farmId, name, value) return value end
FarmManager.getFarmById = g_farmManager.getFarmById
setmetatable(g_farmManager, { __index = FarmManager })
g_farmManager.getFarmById = nil

SellingStation = {}
function SellingStation:sellFillType(farmId, liters, fillTypeIndex) self.verkauft = (self.verkauft or 0) + liters return liters end

ProductionPoint = {}
function ProductionPoint:updateProduction()
    for _, line in ipairs(self.activeProductions) do
        for _, o in ipairs(line.outputs) do self.storage.levels[o.type] = (self.storage.levels[o.type] or 0) + o.amount end
    end
end

function getWorldTranslation(node) return node.x, 0, node.z end

local W = { placeables = {}, stationen = {}, betriebe = {}, felder = {}, nr = 0 }
Stub.welt = W
g_currentMission.placeableSystem = { placeables = W.placeables }
g_currentMission.storageSystem = { getUnloadingStations = function() return W.stationen end }
g_currentMission.productionChainManager = { getProductionPointsForFarmId = function(_, farmId)
    local out = {}
    for _, p in ipairs(W.betriebe) do if p.farmId == farmId then out[#out + 1] = p end end
    return out
end }
g_farmlandManager = { lands = {}, owner = {} }
function g_farmlandManager:getFarmlands() return self.lands end
function g_farmlandManager:getFarmlandOwner(id) return self.owner[id] or 0 end
g_fieldManager = { fields = W.felder }
g_fruitTypeManager = { getFillTypeByFruitTypeIndex = function(_, i) return { name = g_fillTypeManager.names[i] } end }

local function neueId(p) W.nr = W.nr + 1; return p .. string.format("%03d", W.nr) end

local function idx(name) return g_fillTypeManager.byName[name] end
Stub.idx = idx

local function speicher(levels)
    local s = { levels = {} }
    for n, l in pairs(levels or {}) do s.levels[idx(n)] = l end
    function s:getFillLevels() return self.levels end
    function s:getFillLevel(i) return self.levels[i] or 0 end
    return s
end

-- Verkaufsstelle: preise = { WHEAT = 0.5, ... }
function Stub.station(name, preise)
    local s = setmetatable({ isSellingPoint = true, acceptedFillTypes = {}, preise = {} }, { __index = SellingStation })
    for n, p in pairs(preise) do s.acceptedFillTypes[idx(n)], s.preise[idx(n)] = true, p end
    function s:getEffectiveFillTypePrice(i) return self.preise[i] end
    local id = neueId("station")
    s.owningPlaceable = { rootNode = { x = W.nr * 10, z = W.nr }, getOwnerFarmId = function() return 0 end,
        getUniqueId = function() return id end, getName = function() return name end }
    function s:getName() return name end
    s.id = id
    W.stationen[#W.stationen + 1] = s
    return s
end

function Stub.silo(farmId, levels)
    local id = neueId("silo")
    local p = { farmId = farmId, spec_silo = { storages = { speicher(levels) } } }
    function p:getOwnerFarmId() return self.farmId end
    function p:getUniqueId() return id end
    W.placeables[#W.placeables + 1] = p
    return p
end

-- o = { tiere, max, gesund, futter, ware }
function Stub.stall(farmId, o)
    local id = neueId("stall")
    local p = { farmId = farmId, futter = o.futter or 5000 }
    local cluster = { numAnimals = o.tiere or 10, health = o.gesund or 100 }
    p.cluster = cluster
    p.spec_husbandryAnimals = { clusterSystem = { getClusters = function() return { cluster } end } }
    p.spec_husbandryFood = { litersPerHour = o.verbrauch or 100 }
    if o.ware ~= nil then p.spec_husbandryPallets = { fillTypes = { idx(o.ware) } } end
    function p:getOwnerFarmId() return self.farmId end
    function p:getUniqueId() return id end
    function p:getNumOfAnimals() return cluster.numAnimals end
    function p:getMaxNumOfAnimals() return o.max or 100 end
    function p:getTotalFood() return self.futter end
    W.placeables[#W.placeables + 1] = p
    return p
end

-- linien = { { in = {"WOOL"}, out = {"FABRIC"}, aktiv = true } }
function Stub.betrieb(farmId, linien)
    local pp = setmetatable({ farmId = farmId, productions = {}, activeProductions = {}, storage = speicher() },
        { __index = ProductionPoint })
    for _, l in ipairs(linien) do
        local line = { inputs = {}, outputs = {} }
        for _, n in ipairs(l.rein) do line.inputs[#line.inputs + 1] = { type = idx(n), amount = 1 } end
        for _, n in ipairs(l.raus) do line.outputs[#line.outputs + 1] = { type = idx(n), amount = l.menge or 100 } end
        pp.productions[#pp.productions + 1] = line
        if l.aktiv then pp.activeProductions[#pp.activeProductions + 1] = line end
    end
    function pp:getOwnerFarmId() return self.farmId end
    W.betriebe[#W.betriebe + 1] = pp
    local id = neueId("fabrik")
    W.placeables[#W.placeables + 1] = { spec_productionPoint = { productionPoint = pp }, getOwnerFarmId = function() return farmId end,
        getUniqueId = function() return id end }
    return pp
end

-- Land: je 1000 m in x ein Grundstueck (Nummer = floor(x / 1000)). z = Zustand: { ha, wachs, steine, unkraut, kalk, duenger }
function Stub.feld(farmId, frucht, npc, z)
    z = z or {}
    local nr = #W.felder + 1
    local ha = z.ha or 1
    local land = { id = nr, areaHa = ha + 1, xWorldPos = nr * 1000 + 500, zWorldPos = 500 }
    if npc ~= nil then land.getNPC = function() return { title = npc } end end
    g_farmlandManager.lands[nr], g_farmlandManager.owner[nr] = land, farmId
    W.felder[nr] = { farmland = land, areaHa = ha, posX = nr * 1000 + 500, posZ = 500, fieldState = {
        fruitTypeIndex = frucht ~= nil and idx(frucht) or nil, growthState = z.wachs or 3, stoneLevel = z.steine or 0,
        weedState = z.unkraut or 0, limeLevel = z.kalk or 2, sprayLevel = z.duenger or 2 } }
    return W.felder[nr]
end
function g_farmlandManager:getFarmlandIdAtWorldPosition(x, z) return math.floor(x / 1000) end
function g_farmlandManager:getFarmlandById(id) return self.lands[id] end

-- Baeume: Knoten sind Tabellen { x, z, stehend }
ClassIds = { MESH_SPLIT_SHAPE = 1 }
RigidBodyType = { STATIC = 1, DYNAMIC = 2 }
CollisionFlag = { TREE = 1 }
Stub.baeume, Stub.geloescht = {}, {}
function getHasClassId(n) return type(n) == "table" and n.baum == true end
function getSplitType() return 1 end
function getRigidBodyType(n) return n.stehend and RigidBodyType.STATIC or RigidBodyType.DYNAMIC end
function getIsSplitShapeSplit(n) return not n.stehend end
function getMass(n) return n.masse or 0.5 end
function entityExists(n) return type(n) ~= "table" or n.weg ~= true end
local altDelete = delete
function delete(n)
    if type(n) == "table" and n.baum then n.weg = true Stub.geloescht[#Stub.geloescht + 1] = n return end
    if altDelete ~= nil then return altDelete(n) end
end
function Stub.baum(x, z, stehend)
    local b = { baum = true, x = x, z = z, stehend = stehend ~= false }
    Stub.baeume[#Stub.baeume + 1] = b
    return b
end
function overlapSphere(x, y, z, radius, fn, ziel, maske, dynamik, statik)
    for _, b in ipairs(Stub.baeume) do
        if not b.weg and ((b.stehend and statik) or (not b.stehend and dynamik)) and (b.x - x) ^ 2 + (b.z - z) ^ 2 <= radius * radius then
            if ziel[fn](ziel, b) == false then return end
        end
    end
end
TreePlantManager = {}
function TreePlantManager:plantTree(art, x, y, z, rx, ry, rz, stufe, var, waechst, zielStunde, datei)
    local t = { x = x, z = z, node = { x = x, z = z } }
    table.insert(self.treesData.growingTrees, t)
    return t.node
end
g_treePlantManager = setmetatable({ treesData = { growingTrees = {}, splitTrees = {} } }, { __index = TreePlantManager })
FSBaseMission.removeKnownSplitShape = function(mission, shape)
    Stub.entfernt = (Stub.entfernt or 0) + 1
    if type(shape) == "table" and shape.baum then shape.stehend = false end     -- wie im Spiel: danach steht er nicht mehr
end
ChainsawUtil = { cutSplitShape = function(shape) if type(shape) == "table" then shape.stehend = false end end }
MathUtil = { areaToHa = function(px, sqm) return px * sqm / 10000 end }
g_currentMission.getFruitPixelsToSqm = function() return 1 end

-- Saatgut: WHEAT normal, OILSEEDRADISH Zwischenfrucht
function g_fruitTypeManager:getFruitTypeByIndex(i)
    local n = g_fillTypeManager.names[i]
    if n == nil then return nil end
    return { name = n, isCatchCrop = n == "OILSEEDRADISH", cutState = 9 }
end
function g_fruitTypeManager:getFruitTypeByName(n) return { name = n, isCatchCrop = n == "OILSEEDRADISH" } end

-- ein Fahrzeug mit einer Arbeitsflaeche auf dem Grundstueck <land>; o = { spec, pixel, fuellung }
function Stub.geraet(farmId, fn, o)
    o = o or {}
    local v = Stub.vehicle(farmId, "g.xml", 1000)
    local spec = o.spec
    if spec ~= nil then v[spec] = v[spec] or {} end
    local wa = { functionName = fn, processingFunction = function() return o.pixel or 1000, o.pixel or 1000 end }
    v.spec_workArea = { workAreas = { wa } }
    v.wa = wa
    v.fahr = function(land)
        wa.width, wa.height = { x = land * 1000 + 490, z = 500 }, { x = land * 1000 + 510, z = 500 }
        return wa.processingFunction(v, wa, 16)
    end
    return v
end
