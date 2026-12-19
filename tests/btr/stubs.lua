-- Attrappen fuer Modul btr (Betrieb): Fahrzeuge, Felder, Tiere, FieldLeasing 1.0.0.1, BankCredit-Leitzins.
-- Wird nach tests/core/stubs.lua geladen (bei jedem reloadMod neu). Die Attrappen bilden nur nach, was btr beruehrt.
-- Vorlagen im echten Code:
--   FieldLeasing: src/FieldLeasingManager.lua (onPeriodChanged: addMoney(-price * getPriceMultiplier(), farmId,
--     MoneyType.FIELD_LEASE, true, true); getPriceMultiplier = (priceMultiplier/100)/12; minDuration, updateMinDuration),
--     src/FieldLeaseAgreement.lua (farmlandId, farmId, price, duration), src/MoneyTypeExtension.lua,
--     src/FinanceStatsExtension.lua (statisticFieldLease).
--   BankCredit: scripts/CreditService.lua Z. 59-105 (getLiquidatedAssets zaehlt Farmland mit price * LIQUIDITY.farmland),
--     scripts/InterestRateModel.lua (getRate).
--   Grundspiel (Wearable): getDamageAmount, setDamageAmount, getRepairPrice, getSellPrice, uniqueId.

FS25_FieldLeasing = nil
VehiclePropertyState = { OWNED = 1, LEASED = 2, MISSION = 3 }
MoneyType.AI = MoneyType.AI or MoneyType.register("wagePayment", "finance_wagePayment")

g_currentMission.vehicleSystem = { vehicles = {} }
g_currentMission.placeableSystem = { placeables = {} }

-- Fahrzeug: Reparaturpreis linear im Schaden (Attrappe, nicht das echte Spiel)
function Stub.addVehicle(farmId, uid, sellPrice, damage, repairFactor)
    local v = { ownerFarmId = farmId, propertyState = VehiclePropertyState.OWNED, uniqueId = uid, sellPrice = sellPrice,
        damage = damage or 0, repairFactor = repairFactor or 0.3 }
    function v:getSellPrice() return self.sellPrice end
    function v:getDamageAmount() return self.damage end
    function v:setDamageAmount(a) self.damage = a end
    function v:getRepairPrice() return self.sellPrice * self.repairFactor * self.damage end
    function v:getFullName() return "Traktor " .. self.uniqueId end
    table.insert(g_currentMission.vehicleSystem.vehicles, v)
    return v
end

function Stub.removeVehicle(uid)
    local list = g_currentMission.vehicleSystem.vehicles
    for i, v in ipairs(list) do
        if v.uniqueId == uid then table.remove(list, i) return end
    end
end

-- Felder mit Besitzer-Hof und stehender Frucht
local fields = {}
g_fieldManager = { getFields = function() return fields end }
Stub.farmlands = {}
g_farmlandManager = {
    getFarmlandOwner = function(_, id) return Stub.farmlands[id] and Stub.farmlands[id].owner or 0 end,
    getFarmlandById = function(_, id) return Stub.farmlands[id] end,
}
function Stub.addFarmland(id, owner, price)
    Stub.farmlands[id] = { id = id, owner = owner, price = price }
end
function Stub.addField(farmlandId, ha, mitFrucht)
    fields[#fields + 1] = { farmland = { id = farmlandId }, areaHa = ha,
        fieldState = { fruitTypeIndex = mitFrucht and 3 or 0, growthState = mitFrucht and 2 or 0, update = function() end },
        getCenterPosition = function() return 0, 0 end }
end

function Stub.addHusbandry(farmId, tiere)
    table.insert(g_currentMission.placeableSystem.placeables, { spec_husbandryAnimals = {}, getOwnerFarmId = function() return farmId end,
        getNumOfAnimals = function() return tiere end })
end

-- FieldLeasing-Version fuer g_modManager
local origGetMod = g_modManager.getModByName
g_modManager.getModByName = function(self, name)
    if name == "FS25_FieldLeasing" and g_modIsLoaded.FS25_FieldLeasing then
        return { version = Stub.flVersion or "1.0.0.1", modName = name }
    end
    return origGetMod(self, name)
end

-- FieldLeasing laden (vor der Mod ueber reloadMod{ beforeMod = Stub.loadFL }).
-- opts: spaet=true -> FieldLeasing abonniert PERIOD_CHANGED erst NACH RedTape (Reihenfolge G3 ungemessen)
function Stub.loadFL(opts)
    opts = opts or {}
    g_modIsLoaded.FS25_FieldLeasing = true
    table.insert(FinanceStats.statNames, "statisticFieldLease")
    FinanceStats.statNameToIndex.statisticFieldLease = #FinanceStats.statNames
    MoneyType.FIELD_LEASE = MoneyType.register("statisticFieldLease", "moneyTypeFieldLease", "FS25_FieldLeasing")
    local E = {}
    local mgr = { priceMultiplier = opts.prozent or 3.0, minDuration = opts.minDuration or 12, fieldLeaseAgreements = {}, charges = 0 }
    function mgr:getPriceMultiplier() return (self.priceMultiplier / 100) / 12 end
    function mgr:updateMinDuration(m) self.minDuration = m end
    function mgr:lease(farmlandId, farmId, price)
        self.fieldLeaseAgreements[farmlandId] = { farmlandId = farmlandId, farmId = farmId, price = price, duration = 0 }
        Stub.farmlands[farmlandId] = Stub.farmlands[farmlandId] or { id = farmlandId, price = price }
        Stub.farmlands[farmlandId].owner = farmId
    end
    function mgr:onPeriodChanged()
        for _, a in pairs(self.fieldLeaseAgreements) do
            self.charges = self.charges + 1
            g_currentMission:addMoney(-a.price * self:getPriceMultiplier(), a.farmId, MoneyType.FIELD_LEASE, true, true)
            a.duration = a.duration + 1
        end
    end
    E.g_fieldLeasingManager = mgr
    E.FieldLeasingManager = {}
    if opts.spaet then
        -- nach reloadMod aufrufen: dann ist RedTapes Listener schon eingetragen, FieldLeasing abonniert danach
        Stub.flSpaetAbonnieren = function()
            addModEventListener({ loadMap = function() g_messageCenter:subscribe(MessageType.PERIOD_CHANGED, mgr.onPeriodChanged, mgr) end })
        end
    else
        g_messageCenter:subscribe(MessageType.PERIOD_CHANGED, mgr.onPeriodChanged, mgr)
    end
    Stub.FL = E
    FS25_FieldLeasing = E
    return mgr
end

-- BankCredit: Bewertungsfaktoren und Leitzins (nach Stub.start() setzen)
function Stub.bcLeitzins(rate)
    local m = g_currentMission.bankManager
    m.rateModel = { getRate = function() return rate end }
end
function Stub.bcLiquiditaet(faktor)
    Stub.BC.CreditService.LIQUIDITY = { farmland = faktor }
end

-- Einfuehrungsphase aller btr-Bausteine beenden
function Stub.einfuehrungAus()
    for _, b in ipairs({ "V1", "V2", "V3", "V4", "V5" }) do HW.settings.introStart[b] = -100 end
end

-- Standard-Fuhrpark: Hof 1 mit 300.000 Euro Zeitwert
function Stub.fuhrpark()
    Stub.addVehicle(1, "v1", 200000, 0.0)
    Stub.addVehicle(1, "v2", 100000, 0.0)
end

-- Test-Zufall: Reihe fester Werte (zyklisch)
function Stub.rngFolge(werte)
    local i = 0
    return function()
        i = i + 1
        return werte[((i - 1) % #werte) + 1]
    end
end
