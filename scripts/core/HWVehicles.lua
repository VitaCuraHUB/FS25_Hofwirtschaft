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

-- SC: Faktor, mit dem das Spiel den Verkaufspreis malnimmt (am Haendler rund 1,2; sonst 1). Kommt mit dem Ereignis;
-- Werte ausserhalb 0 < m <= max(1, EconomyManager.DIRECT_SELL_MULTIPLIER) zaehlen als 1.
function V.sellMultiplier(event)
    local m = type(event) == "table" and (tonumber(event.multiplier) or tonumber(event.sellPriceMultiplier)) or nil
    local max = math.max(1, (EconomyManager ~= nil and tonumber(EconomyManager.DIRECT_SELL_MULTIPLIER)) or 1.2)
    if m == nil or m ~= m or m <= 0 or m > max then return 1 end
    return m
end

-- SC: geschaetzter Erloes eines Verkaufs (Preis des Fahrzeugs mal Faktor des Ereignisses)
function V.sellEstimate(vehicle, event)
    local preis = 0
    pcall(function() preis = tonumber(vehicle:getSellPrice()) or 0 end)
    return math.floor(preis * V.sellMultiplier(event))
end

-- Kern-Haken am Verkauf: Erloes = Buchungen mit Statistik soldVehicles waehrend SellVehicleEvent.run
local function sellHook(orig, event, connection, ...)
    if not HW.isServer() then return orig(event, connection, ...) end
    local vehicle = findVehicle(event)
    -- Verkauf nur mit Zustimmung (Bank: finanziertes Fahrzeug). Der Pruefer bekommt den geschaetzten Erloes.
    if vehicle ~= nil and V.sellCheck ~= nil and HW.state() == "normal" then
        local farmId = ownerOf(vehicle)
        local schaetzung = V.sellEstimate(vehicle, event)
        local okC, erlaubt, textKey, a, b, c = pcall(V.sellCheck, farmId, vehicle, schaetzung)
        if okC and erlaubt == false then
            HW.log("core", string.format("Verkauf abgelehnt: Hof %s (%s)", tostring(farmId), tostring(textKey)))
            if textKey ~= nil then HW.notify(farmId, "wichtig", textKey, a, b, c) end
            -- dem Spieler-PC antworten, damit sein Verkaufsfenster nicht haengt (Bauart wie ServerRules beim Kauf; UNGETESTET)
            -- Die Antwort braucht fuenf Werte (Zustand, Preis, Direktverkauf, Eigentum, Hof) - so baut sie auch
            -- FS25_ObjectStorageVisuals. Fehlt der Zustand im Spiel, wird nichts geschickt (die Meldung oben reicht).
            local state = SellVehicleEvent.SELL_NO_PERMISSION
            if connection ~= nil and state ~= nil and type(SellVehicleEvent.newServerToClient) == "function" then
                local okA, errA = pcall(function()
                    local owned = VehiclePropertyState == nil or vehicle.propertyState == VehiclePropertyState.OWNED
                    local antwort = SellVehicleEvent.newServerToClient(state, 0, event.isDirectSell == true, owned, farmId)
                    connection:sendEvent(antwort)
                end)
                if not okA then HW.warnOnce("sellanswer", "Antwort auf abgelehnten Verkauf nicht sendbar: " .. tostring(errA)) end
            else
                HW.warnOnce("sellanswer2", "Abgelehnter Verkauf: keine Antwort an den Spieler-PC moeglich (SELL_NO_PERMISSION/newServerToClient fehlt)")
            end
            return
        elseif not okC then
            HW.warnOnce("sellcheck", "Verkaufs-Pruefer wirft: " .. tostring(erlaubt))
        end
    end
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

-- S: Pruefer fuer Verkaeufe anmelden: fn(farmId, vehicle, geschaetzterErloes) -> true | false, textKey, a, b, c
-- false = der Verkauf findet nicht statt; der Hof bekommt die Meldung textKey. Nur EIN Pruefer (Bank).
function V.setSellCheck(modulId, fn)
    if type(fn) ~= "function" then return false end
    V.sellCheck = function(...)
        if HW.modules[modulId] ~= nil and not HW.isModuleOn(modulId) then return true end
        return fn(...)
    end
    return true
end

-- ------------------------------------------------------------------ Bestaetigungsfenster VOR dem Verkauf (Client)
-- Vorgabe Alex (20.12.2026): Beim Verkauf eines finanzierten Fahrzeugs - egal ob ueber den Laden, die Karte oder
-- die Fahrzeuguebersicht - kommt VOR dem Verkauf ein Fenster mit Restsumme, Erloes, Differenz und Kontostand.
-- Bestaetigen -> der Verkauf laeuft; Abbrechen -> nichts passiert; reicht das Geld nicht -> das Fenster sagt, wie
-- viel fehlt, und es wird nicht verkauft.
-- Alle Verkaufswege enden auf dem Spieler-PC darin, dass ein SellVehicleEvent zum Server geschickt wird. Genau dort
-- haengt die Huelle: Sie haelt das Ereignis an, fragt, und schickt es erst nach dem Ja weiter. Der Server prueft
-- danach noch einmal selbst (V.setSellCheck) und bucht.
--   HW.vehicles.setSellConfirm("bank", function(vehicle) return nil | { erlaubt = true|false, text = "..." } end)   -- C
--   nil = kein Fenster noetig (Fahrzeug nicht finanziert)
-- UNGETESTET im Spiel: die Huelle an Connection.sendEvent; ob ein Verkaufsfenster des Spiels nach einem Abbruch
-- auf eine Antwort wartet.
function V.setSellConfirm(modulId, fn)
    if type(fn) ~= "function" then return false end
    V.sellConfirm = function(vehicle, erloes)
        if HW.state() ~= "normal" or (HW.modules[modulId] ~= nil and not HW.isModuleOn(modulId)) then return nil end
        return fn(vehicle, erloes)
    end
    return true
end

local function isSellEvent(event)
    if type(event) ~= "table" or type(SellVehicleEvent) ~= "table" then return false end
    local ok, res = pcall(function()
        if type(event.isa) == "function" then return event:isa(SellVehicleEvent) end
        local mt = getmetatable(event)
        return mt ~= nil and mt.__index == SellVehicleEvent
    end)
    return ok and res == true
end

-- Phase 3, nur Client (auch Einzelspieler). Mehrfach aufrufbar.
function V.installSellConfirm()
    if V.confirmHooked or g_dedicatedServer ~= nil then return V.confirmHooked == true end
    if type(Connection) ~= "table" or type(Connection.sendEvent) ~= "function" then
        HW.warnOnce("sellconfirm", "Verkaufs-Bestaetigung: Connection.sendEvent nicht gefunden - kein Fenster vor dem Verkauf (der Server prueft trotzdem)")
        return false
    end
    V.confirmHooked = HW.hooks.wrap(Connection, "sendEvent", "vehicles", function(orig, conn, event, ...)
        if V.sellConfirm == nil or not isSellEvent(event) or rawget(event, "hwBestaetigt") then return orig(conn, event, ...) end
        local toServer = false
        pcall(function() toServer = g_client ~= nil and conn == g_client:getServerConnection() end)
        if not toServer then return orig(conn, event, ...) end
        local vehicle = findVehicle(event)
        local okI, info = pcall(V.sellConfirm, vehicle, vehicle ~= nil and V.sellEstimate(vehicle, event) or 0)
        -- einmal je Verkauf ins Log, was gefunden wurde (Durchsicht S3: findet der Spieler-PC die Finanzierung?)
        local uid = vehicle ~= nil and V.identify(vehicle) or nil
        HW.log("core", string.format("Verkauf abgefangen: Kennung %s, Objekt-Nr %s, Faktor %.2f, Finanzierung %s", tostring(uid),
            tostring(vehicle ~= nil and V.objectId(vehicle) or nil), V.sellMultiplier(event),
            (okI and type(info) == "table") and "gefunden" or (okI and "keine" or ("Fehler: " .. tostring(info)))))
        if not okI or type(info) ~= "table" then return orig(conn, event, ...) end      -- nicht finanziert: wie immer
        V.confirmQueue[#V.confirmQueue + 1] = { orig = orig, conn = conn, event = event, rest = { ... }, info = info }
        if not V.confirmOpen then V.confirmNext() end
    end, { label = "Connection.sendEvent" }) == true
    return V.confirmHooked
end

-- Zwei Verkaeufe im selben Augenblick (Sammelverkauf einer Mod) duerfen sich nicht ueberschreiben: Das Spiel hat
-- nur EIN Ja/Nein-Fenster. Deshalb kommt das naechste Fenster erst nach der Antwort auf das vorige.
V.confirmQueue = {}
V.confirmOpen = false

function V.confirmNext()
    local e = table.remove(V.confirmQueue, 1)
    if e == nil then
        V.confirmOpen = false
        return
    end
    V.confirmOpen = true
    if e.info.erlaubt == false then
        HW.log("core", "Verkauf angehalten: Geld reicht nicht fuer die Restsumme")
        InfoDialog.show(tostring(e.info.text))
        return V.confirmNext()
    end
    YesNoDialog.show(function(yes)
        if not yes then
            HW.log("core", "Verkauf abgebrochen (Bestaetigungsfenster)")
        else
            rawset(e.event, "hwBestaetigt", true)
            local okS, errS = pcall(e.orig, e.conn, e.event, unpackFn(e.rest))
            if not okS then HW.warnOnce("sellsend", "Verkauf nach der Bestaetigung nicht sendbar: " .. tostring(errS)) end
        end
        V.confirmNext()
    end, nil, tostring(e.info.text))
end

-- SC: Objekt-Nummer eines Fahrzeugs im Netz (auf Server und Spieler-PC gleich, aendert sich nach einem Umbau in der
-- Werkstatt). nil, wenn nicht ermittelbar.
function V.objectId(vehicle)
    local id = nil
    pcall(function()
        if NetworkUtil ~= nil and NetworkUtil.getObjectId ~= nil then id = NetworkUtil.getObjectId(vehicle) end
    end)
    return tonumber(id)
end

-- S: Erlauben die Serverregeln (FS25_ServerRules, wenn geladen) dem Hof den Kauf dieses Artikels?
-- Nur lesend ueber dessen eigene Abfragen (getRoleOfFarm, canBuy, getMode) - dieselben, die es beim normalen Kauf
-- benutzt. Nicht geladen: ja. Geladen, aber nicht lesbar: nein (lieber ablehnen als eine Sperre umgehen).
-- UNGETESTET im Spiel.
function V.rulesAllow(farmId, item)
    local modName = "FS25_ServerRules"
    if not HW.access.present(modName) then return true end
    local roles = HW.access.env(modName, "ServerRulesRoles")
    if type(roles) ~= "table" or type(roles.getRoleOfFarm) ~= "function" or type(roles.canBuy) ~= "function" then
        HW.warnOnce("rules", "ServerRules ist geladen, aber die Kaufregeln sind nicht lesbar - Finanzierung wird abgelehnt")
        return false
    end
    local ok, erlaubt = pcall(function()
        local role = roles.getRoleOfFarm(farmId)
        if role == nil or roles.canBuy(role, item) then return true end
        local mode = type(roles.getMode) == "function" and roles.getMode() or "block"
        return mode ~= "block"
    end)
    if not ok then
        HW.warnOnce("rulescall", "ServerRules: Kaufregel nicht pruefbar (" .. tostring(erlaubt) .. ") - Finanzierung wird abgelehnt")
        return false
    end
    return erlaubt == true
end

-- Kennung und Name eines Fahrzeugs (fuer Zuordnungen ueber Speichern und Laden hinweg)
function V.identify(vehicle)
    local uid, name = nil, nil
    pcall(function()
        uid = vehicle.uniqueId
        if uid == nil and type(vehicle.getUniqueId) == "function" then uid = vehicle:getUniqueId() end
    end)
    pcall(function()
        if type(vehicle.getFullName) == "function" then name = vehicle:getFullName() end
        if name == nil and type(vehicle.getName) == "function" then name = vehicle:getName() end
    end)
    return uid ~= nil and tostring(uid) or nil, name ~= nil and tostring(name) or nil
end

-- S: Fahrzeug eines Hofs anhand seiner Kennung finden (oder nil)
function V.find(farmId, uid)
    local found = nil
    pcall(function()
        for _, vehicle in pairs(g_currentMission.vehicleSystem.vehicles) do
            if found == nil and ownerOf(vehicle) == farmId and V.identify(vehicle) == tostring(uid) then found = vehicle end
        end
    end)
    return found
end

-- SC: Preis eines neuen Fahrzeugs laut Laden, mit der gewaehlten Ausstattung. nil, wenn es das Fahrzeug nicht gibt.
-- Der Server rechnet immer selbst und nimmt nie einen Preis vom Spieler-PC.
-- streng = true (Server, vor einer Finanzierung): jede Ausstattung muss das Fahrzeug kennen (Name bekannt, ganze
-- Zahl im Bereich), und ein Fehler der Preisberechnung fuehrt zu nil statt zum Grundpreis (Durchsicht M9).
function V.priceOf(xmlFilename, configurations, streng)
    local item, price = nil, nil
    pcall(function() item = g_storeManager:getItemByXMLFilename(xmlFilename) end)
    if item == nil then return nil end
    if streng and not V.configOk(item, configurations) then return nil end
    local okP = pcall(function()
        if StoreItemUtil ~= nil and StoreItemUtil.getDefaultPrice ~= nil then
            price = StoreItemUtil.getDefaultPrice(item, configurations or {})
        end
    end)
    if streng and not okP and next(configurations or {}) ~= nil then return nil end
    price = tonumber(price) or tonumber(item.price)
    if price == nil then return nil end
    return math.floor(price + 0.5), item
end

-- S: Passt die Ausstattung zum Artikel? Schluessel = Text, Wert = ganze Zahl ab 1; kennt der Artikel seine
-- Ausstattungen (item.configurations), muss der Name dort stehen und die Zahl im Bereich liegen.
function V.configOk(item, configurations)
    if configurations == nil then return true end
    if type(configurations) ~= "table" then return false end
    local bekannt = type(item.configurations) == "table" and item.configurations or nil
    local zahl = 0
    for key, v in pairs(configurations) do
        zahl = zahl + 1
        if zahl > 64 or type(key) ~= "string" or type(v) ~= "number" or v < 1 or v ~= math.floor(v) then return false end
        if bekannt ~= nil then
            local liste = bekannt[key]
            if type(liste) ~= "table" or v > #liste then return false end
        end
    end
    return true
end

-- S: ein neues Fahrzeug fuer den Hof am Haendler bereitstellen, OHNE Buchung (die macht der Aufrufer).
-- Weg wie RedTapes Leihfahrzeuge (Scheme.lua:350-372): VehicleLoadingData mit Ladeplatz am Laden.
-- cb(ok, vehicles) kommt spaeter, wenn das Fahrzeug geladen ist (oder nicht, z. B. kein Platz am Haendler).
-- Liefert true, wenn das Laden begonnen hat. UNGETESTET im Spiel.
function V.deliver(farmId, xmlFilename, configurations, cb)
    if not HW.isServer() or HW.state() ~= "normal" or not V.isRealFarm(farmId) then return false end
    local _, item = V.priceOf(xmlFilename, configurations)
    if item == nil or VehicleLoadingData == nil then return false end
    local started = false
    local ok, err = pcall(function()
        local data = VehicleLoadingData.new()
        data:setFilename(item.xmlFilename or xmlFilename)
        if not data.isValid then return end
        local cfg = {}
        pcall(function() StoreItemUtil.loadSpecsFromXML(item) end)
        for key, v in pairs(item.defaultConfigurationIds or {}) do cfg[key] = v end
        for key, v in pairs(configurations or {}) do cfg[key] = v end
        data:setConfigurations(cfg)
        data:setLoadingPlace(g_currentMission.storeSpawnPlaces, g_currentMission.usedStorePlaces)
        data:setPropertyState(VehiclePropertyState.OWNED)
        data:setOwnerFarmId(farmId)
        data:load(function(_, vehicles, state)
            local list = {}
            for _, vehicle in pairs(vehicles or {}) do list[#list + 1] = vehicle end
            local good = loadedOk(state) and #list > 0
            if not good then
                for _, vehicle in ipairs(list) do pcall(function() vehicle:delete() end) end
            end
            local okCb, errCb = pcall(cb, good, list)
            if not okCb then HW.warnOnce("deliver", "Auslieferung: Rueckruf wirft: " .. tostring(errCb)) end
        end, V, {})
        started = true
    end)
    if not ok then HW.warnOnce("deliverload", "Auslieferung nicht moeglich: " .. tostring(err)) end
    return started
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
