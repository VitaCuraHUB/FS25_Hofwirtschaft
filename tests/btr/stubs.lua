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

-- ======================================================================================================
-- Wetter-Attrappe (Entscheidung 3). Tabellen der Grundkarte EU (data/maps/mapEU/config/environment.xml, erzeugt mit
-- versuche/entwurf-wetter/gen_stub.py). Nachgebaut nach MK environment/weather/Weather.lua, WeatherObject.lua, WeatherInstance.lua:
-- weather.weatherObjects[season], weather.forecastItems, weather:getWeatherObjectByIndex, object.variations (weight, minHours,
-- maxHours, wind.windVelocity), object:getIsAvailable, instance (season, objectIndex, variationIndex, startDay, startDayTime, duration).
-- Wie im Spiel meldet Weather:update WEATHER_CHANGED, BEVOR der alte Eintrag aus forecastItems entfernt wird.
-- ======================================================================================================
Stub.WETTER_EU = {
    spring = {
        { typ = "SUN", weight = 18, vars = { { w = 1, min = 6, max = 12, wind = 4 }, { w = 1, min = 6, max = 12, wind = 8 }, { w = 1, min = 8, max = 12, wind = 10 }, { w = 1, min = 8, max = 12, wind = 13 } } },
        { typ = "CLOUDY", weight = 18, vars = { { w = 1, min = 5, max = 10, wind = 17 }, { w = 1, min = 5, max = 10, wind = 21 }, { w = 1, min = 5, max = 10, wind = 24 }, { w = 1, min = 5, max = 10, wind = 28 } } },
        { typ = "RAIN", weight = 14, vars = { { w = 1, min = 1, max = 3, wind = 38 }, { w = 1, min = 1, max = 3, wind = 44 }, { w = 1, min = 1, max = 3, wind = 57 }, { w = 1, min = 1, max = 3, wind = 68 } } },
        { typ = "HAIL", weight = 5, vars = { { w = 1, min = 1, max = 3, wind = 38 }, { w = 1, min = 1, max = 3, wind = 44 }, { w = 1, min = 1, max = 3, wind = 57 }, { w = 1, min = 1, max = 3, wind = 68 } } },
        { typ = "TWISTER", weight = 1, vars = { { w = 1, min = 3, max = 6, wind = 120 } } },
    },
    summer = {
        { typ = "SUN", weight = 20, vars = { { w = 3, min = 6, max = 12, wind = 4 }, { w = 1, min = 6, max = 12, wind = 8 }, { w = 1, min = 8, max = 12, wind = 10 }, { w = 1, min = 8, max = 12, wind = 13 } } },
        { typ = "CLOUDY", weight = 16, vars = { { w = 1, min = 5, max = 10, wind = 17 }, { w = 1, min = 5, max = 10, wind = 21 }, { w = 1, min = 5, max = 10, wind = 24 }, { w = 1, min = 5, max = 10, wind = 28 } } },
        { typ = "RAIN", weight = 12, vars = { { w = 1, min = 1, max = 3, wind = 38 }, { w = 1, min = 1, max = 3, wind = 44 }, { w = 1, min = 1, max = 3, wind = 57 }, { w = 1, min = 1, max = 3, wind = 68 } } },
        { typ = "HAIL", weight = 5, vars = { { w = 1, min = 1, max = 3, wind = 38 }, { w = 1, min = 1, max = 3, wind = 44 }, { w = 1, min = 1, max = 3, wind = 57 }, { w = 1, min = 1, max = 3, wind = 68 } } },
        { typ = "TWISTER", weight = 1, vars = { { w = 1, min = 3, max = 6, wind = 120 } } },
    },
    autumn = {
        { typ = "SUN", weight = 8, vars = { { w = 1, min = 6, max = 12, wind = 4 }, { w = 1, min = 6, max = 12, wind = 8 }, { w = 1, min = 8, max = 12, wind = 10 }, { w = 1, min = 8, max = 12, wind = 13 } } },
        { typ = "CLOUDY", weight = 10, vars = { { w = 1, min = 5, max = 10, wind = 17 }, { w = 1, min = 5, max = 10, wind = 21 }, { w = 1, min = 5, max = 10, wind = 24 }, { w = 1, min = 5, max = 10, wind = 28 } } },
        { typ = "RAIN", weight = 6, vars = { { w = 1, min = 1, max = 3, wind = 38 }, { w = 1, min = 1, max = 3, wind = 44 }, { w = 1, min = 1, max = 3, wind = 57 }, { w = 1, min = 1, max = 3, wind = 68 } } },
    },
    winter = {
        { typ = "SUN", weight = 4, vars = { { w = 1, min = 6, max = 12, wind = 4 }, { w = 1, min = 6, max = 12, wind = 8 }, { w = 1, min = 8, max = 12, wind = 10 }, { w = 1, min = 8, max = 12, wind = 13 } } },
        { typ = "CLOUDY", weight = 7, vars = { { w = 1, min = 5, max = 10, wind = 17 }, { w = 1, min = 5, max = 10, wind = 21 }, { w = 1, min = 5, max = 10, wind = 24 }, { w = 1, min = 5, max = 10, wind = 28 } } },
        { typ = "SNOW", weight = 5, vars = { { w = 1, min = 4, max = 8, wind = 8 }, { w = 1, min = 4, max = 8, wind = 18 }, { w = 1, min = 4, max = 8, wind = 37 }, { w = 1, min = 1, max = 3, wind = 68 } } },
    },
}

MessageType.WEATHER_CHANGED = 5
Season = { SPRING = 1, SUMMER = 2, AUTUMN = 3, WINTER = 4 }
WeatherType = { SUN = 1, PARTIALLY_CLOUDY = 2, CLOUDY = 3, RAIN = 4, SNOW = 5, HAIL = 6, TWISTER = 7, THUNDER = 8 }
do
    local namen = {}
    for k, v in pairs(WeatherType) do namen[v] = k end
    WeatherType.getName = function(i) return namen[i] end
end
-- Werte im Spiel ungemessen (Pruefliste im Bericht): getestet wird nur gegen die Namen DISABLED und ENABLED
DisasterDestructionState = { DISABLED = 1, ENABLED = 2, VISUAL = 3 }

-- Optionen aus reloadMod{ ... }: katastrophen = "DISABLED" | "ENABLED" | "VISUAL", ohneHagel = true (Karte ohne Hagelwetter),
-- ohneTwister = true, ohneWetter = true (gar keine Wetterobjekte), tageProMonat = 1, ohneFruchtManager = true
local O = STUB_OPTS or {}
local env = g_currentMission.environment
env.daysPerPeriod = O.tageProMonat or 1
env.currentMonotonicDay = 10
env.dayTime = 8 * 3600000
g_currentMission.missionInfo.disasterDestructionState = DisasterDestructionState[O.katastrophen or "ENABLED"]

local saisonId = { spring = Season.SPRING, summer = Season.SUMMER, autumn = Season.AUTUMN, winter = Season.WINTER }
if not O.ohneWetter then
    local weather = { weatherObjects = {}, forecastItems = {}, typeToWeatherObject = {} }
    for sname, objs in pairs(Stub.WETTER_EU) do
        local liste = {}
        for _, o in ipairs(objs) do
            if not ((o.typ == "HAIL" and O.ohneHagel) or (o.typ == "TWISTER" and O.ohneTwister)) then
                local obj = { weatherType = WeatherType[o.typ], weight = o.weight, index = #liste + 1, variations = {} }
                for j, v in ipairs(o.vars) do
                    obj.variations[j] = { weight = v.w, minHours = v.min, maxHours = v.max, index = j, wind = { windVelocity = v.wind } }
                end
                function obj:getIsAvailable()
                    if self.weatherType == WeatherType.HAIL or self.weatherType == WeatherType.TWISTER then
                        return g_currentMission.missionInfo.disasterDestructionState ~= DisasterDestructionState.DISABLED
                    end
                    return true
                end
                function obj:getVariationByIndex(k) return self.variations[k] end
                liste[#liste + 1] = obj
            end
        end
        weather.weatherObjects[saisonId[sname]] = liste
    end
    function weather:getWeatherObjectByIndex(season, idx) return self.weatherObjects[season][idx] end
    if not O.ohneTwister then weather.twister = { rootNode = 4711, fadeValue = 1, isSpawned = true } end
    env.weather = weather
end

-- Lage des Twisters fuer getWorldTranslation (Engine-Funktion)
Stub.twister = { x = 0, z = 0 }
function getWorldTranslation(node) return Stub.twister.x, 0, Stub.twister.z end

-- eine Vorhersage-Eintrag anhaengen: typ "SUN" | "HAIL" | ..., tag, Uhrzeit in Stunden, Dauer in Stunden, Variante (1..4)
function Stub.wetterInstanz(typ, tag, zeitH, dauerH, variation, season)
    local w = g_currentMission.environment.weather
    season = season or Season.SUMMER
    local idx
    for i, o in ipairs(w.weatherObjects[season]) do
        if o.weatherType == WeatherType[typ] then idx = i end
    end
    assert(idx ~= nil, "Wetterart fehlt in dieser Jahreszeit: " .. typ)
    table.insert(w.forecastItems, { season = season, objectIndex = idx, variationIndex = variation or 1, startDay = tag,
        startDayTime = zeitH * 3600000, duration = dauerH * 3600000 })
end

function Stub.wetterZeit(tag, zeitH)
    local e = g_currentMission.environment
    e.currentMonotonicDay, e.dayTime = tag, zeitH * 3600000
end

-- Zeit stellen. Ist der naechste Eintrag faellig, meldet das Spiel WEATHER_CHANGED und entfernt DANACH den ersten
-- (Weather:update, MK Weather.lua Z. 331-336).
function Stub.wetterVor(tag, zeitH)
    Stub.wetterZeit(tag, zeitH)
    local e = g_currentMission.environment
    local w = e.weather
    while #w.forecastItems >= 2 do
        local n = w.forecastItems[2]
        if n.startDay < tag or (n.startDay == tag and n.startDayTime < e.dayTime) then
            g_messageCenter:publish(MessageType.WEATHER_CHANGED, w:getWeatherObjectByIndex(n.season, n.objectIndex))
            table.remove(w.forecastItems, 1)
        else
            break
        end
    end
end

-- Spielstand wird geladen: Weather:init meldet das laufende Wetter (forecastItems[1])
function Stub.wetterInit()
    local w = g_currentMission.environment.weather
    local n = w.forecastItems[1]
    g_messageCenter:publish(MessageType.WEATHER_CHANGED, w:getWeatherObjectByIndex(n.season, n.objectIndex))
end

-- Fruchtbeschreibungen (Weizen nach data/foliage/wheat/wheat.xml: greenMiddle = 4, harvestReady = 8; Kartoffel; Gras regrows)
Stub.fruechte = {
    [3] = { name = "WHEAT", literPerSqm = 0.89, minDisasterDestructionState = 4, maxHarvestingGrowthState = 8, regrows = false,
        fillType = { index = 10, pricePerLiter = 0.337 } },
    [5] = { name = "POTATO", literPerSqm = 4.13, minDisasterDestructionState = 4, maxHarvestingGrowthState = 6, regrows = false,
        fillType = { index = 12, pricePerLiter = 0.222 } },
    [9] = { name = "GRASS", literPerSqm = 4.37, minDisasterDestructionState = 2, maxHarvestingGrowthState = 4, regrows = true,
        fillType = { index = 14, pricePerLiter = 0.045 } },
}
if not O.ohneFruchtManager then
    g_fruitTypeManager = { getFruitTypeByIndex = function(_, i) return Stub.fruechte[i] end }
else
    g_fruitTypeManager = nil
end
g_currentMission.economyManager = { getPricePerLiter = function(_, ft)
    for _, d in pairs(Stub.fruechte) do if d.fillType.index == ft then return d.fillType.pricePerLiter end end
    return 0.2
end }

-- Feld mit Lage, Frucht und Wachstumszustand (Mittelpunkt wie im Spiel: getCenterOfFieldWorldPosition)
function Stub.addFeld(farmlandId, ha, fruit, state, x, z, id)
    local feld = { farmland = { id = farmlandId }, areaHa = ha, fieldId = id, posX = x, posZ = z,
        fieldState = { fruitTypeIndex = 0, growthState = 0 } }
    feld.fieldState.fruit, feld.fieldState.state = fruit, state
    -- Zustand erst nach update(x, z) gueltig (GS FieldState.lua: Konstruktor setzt UNKNOWN/0)
    function feld.fieldState:update() self.fruitTypeIndex, self.growthState = self.fruit, self.state end
    function feld:getCenterOfFieldWorldPosition() return self.posX, self.posZ end
    fields[#fields + 1] = feld
    return feld
end

-- Standardwetter fuer Tests mit Hagel: Sommer, Tag 10; laufend SUN seit 0:00, danach HAIL von 14:00 bis 16:00 (Variante 3), dann SUN
function Stub.wetterStandard()
    local w = g_currentMission.environment.weather
    w.forecastItems = {}
    Stub.wetterZeit(10, 8)
    Stub.wetterInstanz("SUN", 10, 0, 14, 1)
    Stub.wetterInstanz("HAIL", 10, 14, 2, 3)
    Stub.wetterInstanz("SUN", 10, 16, 8, 1)
end
if env.weather ~= nil and not O.ohneHagel then Stub.wetterStandard() end

-- Die Rechen-Tests rechnen mit den runden Zahlen aus 0.4.x (10 Promille, 600 Mindestpraemie, 5 je Tier, 1000
-- Selbstbehalt Basis). Die neuen Vorgaben (Eichung ab-05) prueft test_08_eichung mit neueVorgaben = true.
do
    local start = Stub.start
    Stub.start = function(...)
        local r = start(...)
        if not (STUB_OPTS and STUB_OPTS.neueVorgaben) then
            HW.settings.set("V1", "maschPromille", 10); HW.settings.set("V1", "minBasis", 600)
            HW.settings.set("V1", "praemieTier", 5); HW.settings.set("V1", "selbstbehaltBasis", 1000)
        end
        return r
    end
end
