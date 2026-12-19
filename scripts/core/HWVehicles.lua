-- FS25_Hofwirtschaft - Fahrzeug-Dienst (Bauplan 2.2, AP6). Gehoert dem Kern.
-- Module haengen sich NICHT selbst an BuyVehicleEvent.run; sie melden Zuhoerer an:
--   HW.vehicles.onBought(function(farmId, vehicle, preis) end)   -- S
--   HW.vehicles.onSold(function(farmId, vehicle, erloes) end)    -- S
--
-- Andockstellen laut G0-Lauf vom 19.12.2026 (Server-Log, siehe G0-ERGEBNIS.md Punkt 9):
--   Kauf:    BuyVehicleData.buy -> BuyVehicleEvent.run -> Fahrzeug laedt -> Geld wird gebucht ->
--            BuyVehicleData.onBought(data, fahrzeuge, ladeZustand, ...)  = "Kauf abgeschlossen".
--            Ein Kauf ohne genug Geld kommt gar nicht bis zum Server (Dialog nur auf dem Client).
--   Verkauf: SellVehicleEvent.run bucht den Erloes (Statistik soldVehicles) und entfernt das Fahrzeug danach.
--            Der Erloes wird waehrend run an Farm.changeBalance mitgelesen (laeuft nur auf dem Server, G0 Punkt 5).
-- Vorschau-Fahrzeuge im Shop gehoeren Hof 0 und werden nie gemeldet.
-- NICHT gemeldet werden: Leasing, Kaeufe ueber RedTape-Programme (die buchen direkt, ohne BuyVehicleData).
-- UNGETESTET im Spiel: diese Haken selbst (die Probe hat nur mitgelesen); ein von ServerRules gesperrter Kauf.

HW.vehicles = { bought = {}, sold = {}, hooked = false, sell = nil, fired = { bought = 0, sold = 0 } }

local V = HW.vehicles
local unpackFn = unpack or table.unpack

-- S: fn(farmId, vehicle, preis)
function V.onBought(fn)
    if type(fn) ~= "function" then return false end
    V.bought[#V.bought + 1] = fn
    return true
end

-- S: fn(farmId, vehicle, erloes)
function V.onSold(fn)
    if type(fn) ~= "function" then return false end
    V.sold[#V.sold + 1] = fn
    return true
end

local function fire(list, what, farmId, vehicle, betrag)
    if not HW.isServer() or HW.state() ~= "normal" then return 0 end
    local n = 0
    for i, fn in ipairs(list) do
        local ok, err = pcall(fn, farmId, vehicle, betrag)
        if ok then
            n = n + 1
        else
            HW.warnOnce("veh:" .. what .. ":" .. i, "Zuhoerer fuer " .. what .. " wirft: " .. tostring(err))
        end
    end
    return n
end

function V.fireBought(farmId, vehicle, preis)
    V.fired.bought = V.fired.bought + 1
    return fire(V.bought, "Kauf", farmId, vehicle, preis)
end

function V.fireSold(farmId, vehicle, erloes)
    V.fired.sold = V.fired.sold + 1
    return fire(V.sold, "Verkauf", farmId, vehicle, erloes)
end

-- echter Hof: nicht 0 (Vorschau, niemand) und nicht der Zuschauer-Hof
-- Im Testlauf 0.2.92 gab es einen Hof 14 (nicht in farms.xml, Kontostand 0), der mitgebucht wurde. Deshalb zaehlen
-- nur Hoefe 1 bis FarmManager.MAX_NUM_FARMS (Spiel: 8), die nicht als Zuschauer markiert sind.
function V.isRealFarm(farmId)
    if type(farmId) ~= "number" or farmId <= 0 then return false end
    local max = (FarmManager ~= nil and tonumber(FarmManager.MAX_NUM_FARMS)) or 8
    if farmId > max then return false end
    if FarmManager ~= nil and farmId == FarmManager.SPECTATOR_FARM_ID then return false end
    local farm = nil
    pcall(function() farm = g_farmManager:getFarmById(farmId) end)
    if type(farm) == "table" and farm.isSpectator == true then return false end
    return true
end

local function loadedOk(state)
    if VehicleLoadingState ~= nil and VehicleLoadingState.OK ~= nil then return state == VehicleLoadingState.OK end
    return state == 1      -- G0: beim gelungenen Kauf war der Wert 1
end

local function ownerOf(vehicle)
    local farmId = nil
    pcall(function()
        if vehicle.getOwnerFarmId ~= nil then farmId = vehicle:getOwnerFarmId() else farmId = vehicle.ownerFarmId end
    end)
    return farmId
end

-- Kern-Haken an "Kauf abgeschlossen"
local function onBoughtHook(orig, data, vehicles, state, ...)
    local res = { orig(data, vehicles, state, ...) }
    if HW.isServer() and type(data) == "table" and type(vehicles) == "table" and loadedOk(state) then
        local farmId = data.ownerFarmId
        local leased = data.leaseVehicle == true
        if V.isRealFarm(farmId) and not leased then
            local list = {}
            for _, vehicle in pairs(vehicles) do
                if type(vehicle) == "table" then list[#list + 1] = vehicle end
            end
            local preis = tonumber(data.price) or 0
            for _, vehicle in ipairs(list) do
                -- mehrere Fahrzeuge in einem Kauf: Preis gleichmaessig aufteilen
                V.fireBought(farmId, vehicle, preis / #list)
            end
        end
    end
    return unpackFn(res)
end

local function findVehicle(event)
    if type(event) ~= "table" then return nil end
    if type(event.vehicle) == "table" then return event.vehicle end
    for _, v in pairs(event) do
        if type(v) == "table" and v.configFileName ~= nil then return v end
    end
    return nil
end

-- Kern-Haken am Verkauf: Erloes = Buchungen mit Statistik soldVehicles waehrend SellVehicleEvent.run
local function sellHook(orig, event, connection, ...)
    if not HW.isServer() then return orig(event, connection, ...) end
    local vehicle = findVehicle(event)
    local ctx = { erloes = 0, booked = false, farmId = vehicle ~= nil and ownerOf(vehicle) or nil }
    local outer = V.sell
    V.sell = ctx
    local res = { pcall(orig, event, connection, ...) }
    V.sell = outer
    if not res[1] then error(res[2], 0) end
    if ctx.booked and vehicle ~= nil and V.isRealFarm(ctx.farmId) then
        V.fireSold(ctx.farmId, vehicle, ctx.erloes)
    end
    return unpackFn(res, 2)
end

local function balanceHook(orig, farm, amount, moneyType, ...)
    local ctx = V.sell
    if ctx ~= nil and moneyType ~= nil and moneyType.statistic == "soldVehicles" and type(amount) == "number" then
        if ctx.farmId == nil or (farm ~= nil and farm.farmId == ctx.farmId) then
            ctx.erloes = ctx.erloes + amount
            ctx.booked = true
            if ctx.farmId == nil and farm ~= nil then ctx.farmId = farm.farmId end
        end
    end
    return orig(farm, amount, moneyType, ...)
end

-- Phase 3. Mehrfach aufrufbar. Nur auf dem Server noetig (G0 Punkt 5 und 9), auf Clients wird nichts gesetzt.
function V.install()
    if V.hooked then return true end
    if not HW.isServer() then return false end
    local okB = type(BuyVehicleData) == "table" and HW.hooks.wrap(BuyVehicleData, "onBought", "vehicles", onBoughtHook,
        { label = "BuyVehicleData.onBought" })
    local okS = type(SellVehicleEvent) == "table" and HW.hooks.wrap(SellVehicleEvent, "run", "vehicles", sellHook,
        { label = "SellVehicleEvent.run" })
    local okF = type(Farm) == "table" and HW.hooks.wrap(Farm, "changeBalance", "vehicles", balanceHook,
        { label = "Farm.changeBalance" })
    V.hooked = (okB and okS and okF) == true
    if not V.hooked then
        HW.warnOnce("vehicleshook", string.format("HW.vehicles: Andockstellen unvollstaendig (Kauf=%s Verkauf=%s Konto=%s)",
            tostring(okB), tostring(okS), tostring(okF)))
    end
    return V.hooked
end

-- S: Leihmaschine(n) eines aktiven RedTape-Programms kaufen (Modul pg: P1, P2, P3). preis = vom SERVER berechneter
-- Gesamtpreis, 0 = Geschenk. Liefert true oder false, grund ("geld" | "keine_fahrzeuge" | "fehler").
-- Ablauf wie RedTapes eigener Testkauf (SchemeList.lua:602-617): Kauf buchen (Statistik newVehiclesCost),
-- Fahrzeuge auf den Hof umschreiben, RedTapes Ausnahme aufheben, scheme.vehicles leeren - damit RedTape die
-- gekauften Fahrzeuge am Programmende nicht loescht. Das Programm beendet das Modul danach selbst.
-- Meldet KEINEN Kauf an HW.vehicles.onBought (Programm-Kaeufe geben keinen P8-Zuschuss).
-- UNGETESTET im Spiel. Bekannte Luecke: ein ServerRules-Kaufverbot wird hier nicht geprueft (Schnittstelle unbekannt).
function V.buyLoan(scheme, preis)
    if not HW.isServer() or HW.state() ~= "normal" then return false, "fehler" end
    preis = math.floor((tonumber(preis) or -1) + 0.5)
    if type(scheme) ~= "table" or preis < 0 then return false, "fehler" end
    local farmId = scheme.farmId
    local list = {}
    for _, vehicle in pairs(scheme.vehicles or {}) do list[#list + 1] = vehicle end
    if #list == 0 then return false, "keine_fahrzeuge" end
    local farm = g_farmManager ~= nil and g_farmManager:getFarmById(farmId) or nil
    if farm == nil or not V.isRealFarm(farmId) then return false, "fehler" end
    if preis > 0 and (tonumber(farm.money) or 0) < preis then return false, "geld" end
    if preis > 0 then
        local moneyType = HW.money.findType("newVehiclesCost")
        if moneyType == nil then return false, "fehler" end
        HW.money.locked = true
        local ok = pcall(function() g_currentMission:addMoney(-preis, farmId, moneyType, true, true) end)
        HW.money.locked = false
        if not ok then return false, "fehler" end
    end
    local owned = VehiclePropertyState ~= nil and VehiclePropertyState.OWNED or nil
    local rtClass = HW.access.env(HW.access.RT, "RedTape")
    for _, vehicle in ipairs(list) do
        pcall(function()
            if owned ~= nil then vehicle.propertyState = owned end
            if vehicle.setOwnerFarmId ~= nil then vehicle:setOwnerFarmId(farmId) else vehicle.ownerFarmId = farmId end
            if type(rtClass) == "table" and type(rtClass.setADSExcluded) == "function" then rtClass.setADSExcluded(vehicle, false) end
        end)
    end
    scheme.vehicles = {}
    scheme.spawnedVehicles = false
    if HW.net ~= nil and HW.net.sendOwned ~= nil then pcall(HW.net.sendOwned, list, farmId) end
    HW.log("core", string.format("Leihmaschine gekauft: Hof %s, %d Fahrzeug(e), Preis %d", tostring(farmId), #list, preis))
    return true
end

-- S, vor der Annahme eines Leihprogramms: alle Pfade muessen im Shop bekannt sein.
-- Liefert ok, fehlendeListe. UNGETESTET im Spiel (Pfadbildung fuer Mod-Fahrzeuge).
function V.checkLoanList(pfade)
    local fehlend = {}
    if type(pfade) ~= "table" or #pfade == 0 then return false, fehlend end
    for _, pfad in ipairs(pfade) do
        local item = nil
        pcall(function() item = g_storeManager:getItemByXMLFilename(pfad) end)
        if item == nil then fehlend[#fehlend + 1] = pfad end
    end
    return #fehlend == 0, fehlend
end

-- Leihfahrzeuge: RedTape ruft im Fehlerzweig table.clear(self.vehiclesToLoad) auf ein Feld, das es nicht gibt
-- (Scheme.lua:423). table.clear(nil) WIRFT (G0 Punkt 8) - dann bleiben schon erzeugte Fahrzeuge stehen.
-- Die Huelle legt das Feld an, nur fuer eigene Programme (IDs ab 1001); RedTapes eigene bleiben unberuehrt.
function V.installSpawnGuard()
    local scheme = HW.access.env(HW.access.RT, "RTScheme")
    if type(scheme) ~= "table" then return false end
    return HW.hooks.wrap(scheme, "onSpawnedVehicle", "guard", function(orig, self, ...)
        if type(self) == "table" and HWIds.isOurs(self.schemeIndex) and self.vehiclesToLoad == nil then
            self.vehiclesToLoad = {}
        end
        return orig(self, ...)
    end, { label = "RTScheme.onSpawnedVehicle" })
end
