-- FS25_Hofwirtschaft - Fahrzeug-Dienst (Bauplan 2.2, AP6). Gehoert dem Kern.
-- Module haengen sich NICHT selbst an BuyVehicleEvent.run; sie melden Zuhoerer an:
--   HW.vehicles.onBought(function(farmId, vehicle, preis) end)   -- S
--   HW.vehicles.onSold(function(farmId, vehicle, erloes) end)    -- S
-- Finanzierter Kauf (Bank): Vorschuss + Originalkauf des Spiels, siehe Abschnitt "Vorschuss" weiter unten.
-- Weitere Dienste: isRealFarm, istZugfahrzeug, verwertbar, priceOf, findSale.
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

HW.vehicles = { bought = {}, sold = {}, zukauf = {}, hooked = false, sell = nil, fired = { bought = 0, sold = 0 } }

local V = HW.vehicles
local unpackFn = unpack or table.unpack

-- S: fn(farmId, vehicle, preis)
function V.onBought(fn)
    if type(fn) ~= "function" then return false end
    V.bought[#V.bought + 1] = fn
    return true
end

-- S: fn(farmId, preis, liste, finanzart) - im Laden gekaufte Ballen, Paletten und BigBags (keine Fahrzeuge, sie melden
-- onBought nicht). finanzart = storeItem.financeCategory (z. B. "PURCHASE_BALES", "OTHER" oder nil). Das Spiel bucht den
-- Kauf schon selbst unter dieser Art am Konto; wer die Buchung dort sieht, darf ihn hier nicht noch einmal zaehlen.
function V.onZukauf(fn)
    if type(fn) ~= "function" then return false end
    V.zukauf[#V.zukauf + 1] = fn
    return true
end

-- S: fn(farmId, vehicle, erloes)
function V.onSold(fn)
    if type(fn) ~= "function" then return false end
    V.sold[#V.sold + 1] = fn
    return true
end

-- Finanzart des Ladens -> Name der Statistik, wie er an der Buchung steht: "PURCHASE_BALES" -> "purchaseBales".
function V.finanzStatistik(finanzart)
    if type(finanzart) ~= "string" or finanzart == "" then return nil end
    return (string.gsub(string.lower(finanzart), "_(%a)", string.upper))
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

-- echter Hof: ein Hof des Spiels mit Mitgliedern. Nicht: 0 (Zuschauer, Vorschau), 14 (Rundgang-Hof des Spiels,
-- FarmManager.GUIDED_TOUR_FARM_ID, ab-01), 15 (ungueltig), Nummern ohne Hof (geloescht, pk-08) und - nur auf dem
-- Server, wo die Mitgliederliste vollstaendig ist - Hoefe ohne ein einziges Mitglied (der Spieler-PC bekommt nur
-- die gerade angemeldeten Spieler).
function V.isRealFarm(farmId)
    if type(farmId) ~= "number" or farmId <= 0 then return false end
    local fm = type(FarmManager) == "table" and FarmManager or {}
    if farmId > (tonumber(fm.MAX_NUM_FARMS) or 8) then return false end
    if farmId == fm.SPECTATOR_FARM_ID or farmId == (fm.GUIDED_TOUR_FARM_ID or 14) or farmId == (fm.INVALID_FARM_ID or 15) then return false end
    if g_farmManager == nil or type(g_farmManager.getFarmById) ~= "function" then return true end
    local ok, farm = pcall(g_farmManager.getFarmById, g_farmManager, farmId)
    if not ok then return true end
    if type(farm) ~= "table" or farm.isSpectator == true then return false end
    if HW.isServer() and type(farm.players) == "table" and #farm.players == 0 then return false end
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

-- Palette, Ballen oder BigBag? (werden ueber dieselbe BuyVehicleData gekauft, sind aber keine Fahrzeuge). Im Laden steht dafuer
-- meist ein Sammelartikel (Typ multipleItemPurchase), der die gewaehlte Zahl Paletten absetzt und dann verschwindet
-- Der Typname wird genau verglichen: "attachableCombinePalletFiller" (Dewulf GCCI, Grundspiel) ist eine Maschine, und bei Mods steht
-- der Mod-Name davor ("FS25_TelehandlerPalletFork.gabel").
local PALETTEN_TYPEN = { pallet = true, bigbag = true, treesaplingpallet = true, multipleitempurchase = true }
function V.istPalette(vehicle)
    if type(vehicle) ~= "table" then return false end
    if vehicle.isPallet == true or vehicle.spec_pallet ~= nil or vehicle.spec_bigBag ~= nil or vehicle.spec_multipleItemPurchase ~= nil then return true end
    local typ = type(vehicle.typeName) == "string" and string.lower(vehicle.typeName) or ""
    return PALETTEN_TYPEN[string.match(typ, "([^%.]*)$")] == true
end

local function keinFahrzeugArtikel(item)
    return type(item) == "table" and item.species ~= nil and type(StoreSpecies) == "table"
        and StoreSpecies.VEHICLE ~= nil and item.species ~= StoreSpecies.VEHICLE
end

-- Kern-Haken an "Kauf abgeschlossen": erst den Vorschuss einloesen oder zuruecknehmen, dann die Zuhoerer
local function onBoughtHook(orig, data, vehicles, state, ...)
    local res = { orig(data, vehicles, state, ...) }
    if not HW.isServer() or type(data) ~= "table" then return unpackFn(res) end
    local list = {}
    if loadedOk(state) then
        for _, vehicle in pairs(type(vehicles) == "table" and vehicles or {}) do
            if type(vehicle) == "table" then list[#list + 1] = vehicle end
        end
    end
    local p = data.hwVorschuss
    if p ~= nil then
        if loadedOk(state) then V.vorschussErfuellt(p, data, list)
        else V.vorschussAbbrechen(p, "Laden fehlgeschlagen (" .. tostring(state) .. ")") end
    end
    if data.leaseVehicle ~= true and data.isFreeOfCharge ~= true and #list > 0 and V.isRealFarm(data.ownerFarmId) then
        local paletten = 0
        for _, vehicle in ipairs(list) do
            if V.istPalette(vehicle) then paletten = paletten + 1 end
        end
        if paletten == #list then
            for i, fn in ipairs(V.zukauf) do
                local ok, err = pcall(fn, data.ownerFarmId, tonumber(data.price) or 0, list,
                    type(data.storeItem) == "table" and data.storeItem.financeCategory or nil)
                if not ok then HW.warnOnce("veh:zukauf:" .. i, "Zuhoerer fuer Zukauf wirft: " .. tostring(err)) end
            end
        end
    end
    if data.leaseVehicle == true or data.isFreeOfCharge == true or keinFahrzeugArtikel(data.storeItem) then return unpackFn(res) end
    if V.isRealFarm(data.ownerFarmId) then
        local fahrzeuge = {}
        for _, vehicle in ipairs(list) do
            if not V.istPalette(vehicle) then fahrzeuge[#fahrzeuge + 1] = vehicle end
        end
        local preis = tonumber(data.price) or 0
        -- mehrere Fahrzeuge in einem Kauf: Preis nach den Listenpreisen aufteilen, ohne Listenpreise gleichmaessig
        local liste, summe = {}, 0
        for i, vehicle in ipairs(fahrzeuge) do
            local ok, p = pcall(function() return vehicle:getPrice() end)
            liste[i] = math.max(0, ok and tonumber(p) or 0)
            summe = summe + liste[i]
        end
        for i, vehicle in ipairs(fahrzeuge) do
            V.fireBought(data.ownerFarmId, vehicle, summe > 0 and preis * liste[i] / summe or preis / #fahrzeuge)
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
    local max = math.max(1, (EconomyManager ~= nil and tonumber(EconomyManager.DIRECT_SELL_MULTIPLIER)) or 1.1)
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
    -- wer im Hof nicht verkaufen darf, bekommt die Antwort des Spiels - nicht die Zahlen der Finanzierung
    if vehicle ~= nil and V.sellCheck ~= nil and HW.state() == "normal"
        and HW.net.hasPermission(connection, ownerOf(vehicle), "SELL_VEHICLE") then
        local farmId = ownerOf(vehicle)
        local schaetzung = V.sellEstimate(vehicle, event)
        local okC, erlaubt, textKey, a, b, c = pcall(V.sellCheck, farmId, vehicle, schaetzung)
        if okC and erlaubt == false then
            HW.log("core", string.format("Verkauf abgelehnt: Hof %s (%s)", tostring(farmId), tostring(textKey)))
            -- Antwort auf einen Klick: nur an den Spieler, der verkaufen wollte
            if textKey ~= nil then HW.notifyTo(connection, farmId, "fenster", textKey, a, b, c) end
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

-- S: fn(farmId, betrag, statistik) bei jeder Buchung eines Hofs (z. B. Zweckbindung der Bank). Nur anmelden, nicht neu haken.
V.balance = {}
function V.onBalance(fn)
    if type(fn) ~= "function" then return false end
    V.balance[#V.balance + 1] = fn
    return true
end

local function balanceHook(orig, farm, amount, moneyType, ...)
    if V.balance[1] ~= nil and type(amount) == "number" and type(moneyType) == "table" and type(farm) == "table" then
        for i, fn in ipairs(V.balance) do
            local ok, err = pcall(fn, farm.farmId, amount, moneyType.statistic)
            if not ok then HW.warnOnce("veh:geld:" .. i, "Zuhoerer fuer Buchungen wirft: " .. tostring(err)) end
        end
    end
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
    -- der Dispo (Client und Server) haengt sich hier mit ein
    if HW.dispo ~= nil and type(HW.dispo.install) == "function" then
        local ok, err = pcall(HW.dispo.install)
        if not ok then HW.warnOnce("dispoinstall", "Dispo nicht angebunden: " .. tostring(err)) end
    end
    if V.hooked then return true end
    if not HW.isServer() then return false end
    local okB = type(BuyVehicleData) == "table" and HW.hooks.wrap(BuyVehicleData, "onBought", "vehicles", onBoughtHook,
        { label = "BuyVehicleData.onBought" })
    local okS = type(SellVehicleEvent) == "table" and HW.hooks.wrap(SellVehicleEvent, "run", "vehicles", sellHook,
        { label = "SellVehicleEvent.run" })
    local okF = type(Farm) == "table" and HW.hooks.wrap(Farm, "changeBalance", "vehicles", balanceHook,
        { label = "Farm.changeBalance", lean = true })
    V.hooked = (okB and okS and okF) == true
    -- finanzierter Kauf: Kauf-Ereignis und Ladebeginn
    local okE = type(BuyVehicleEvent) == "table" and type(BuyVehicleEvent.run) == "function"
        and HW.hooks.wrap(BuyVehicleEvent, "run", "vehicles", V.buyEventHook, { label = "BuyVehicleEvent.run" })
    local okL = type(BuyVehicleData) == "table" and type(BuyVehicleData.buy) == "function"
        and HW.hooks.wrap(BuyVehicleData, "buy", "vehicles", V.buyStartHook, { label = "BuyVehicleData.buy" })
    V.vorschussBereit = (okB and okE and okL) == true
    if not V.vorschussBereit then
        HW.log("core", string.format("Finanzierter Kauf nicht moeglich (Kauf=%s Ereignis=%s Laden=%s)",
            tostring(okB), tostring(okE), tostring(okL)))
    end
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
    -- der bewilligte Dispo zaehlt wie beim Kauf im Laden
    if preis > 0 and (tonumber(farm.money) or 0) < preis
        and (HW.dispo == nil or HW.dispo.pruefe(farmId, preis).art == "zuwenig") then return false, "geld" end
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
-- Im Spiel gesehen (0.3.94): Huelle und Fenster kommen. Das Spiel wartet nach dem Senden auf die Antwort des
-- Servers - bei Nein und bei "Geld reicht nicht" bekommt es sie deshalb von V.sellAbort.
function V.setSellConfirm(modulId, fn)
    if type(fn) ~= "function" then return false end
    V.sellConfirm = function(vehicle, erloes)
        if HW.state() ~= "normal" or (HW.modules[modulId] ~= nil and not HW.isModuleOn(modulId)) then return nil end
        return fn(vehicle, erloes)
    end
    if V.confirmGewuenscht then V.installSellConfirm() end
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
    V.confirmGewuenscht = true
    if V.sellConfirm == nil then return false end       -- erst wickeln, wenn ein Pruefer angemeldet ist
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

-- C: dem Spiel sagen, dass der angehaltene Verkauf NICHT stattfindet (Lauf 0.3.94: nach "Nein" blieb das
-- Warte-Fenster "Das Fahrzeug/Geraet wird verkauft ..." fuer immer stehen - das Spiel wartet auf die Antwort des
-- Servers, und die kam nie). Hier laeuft deshalb auf dem Spieler-PC dieselbe Antwort ab, die der Server bei einem
-- abgelehnten Verkauf schickt (SELL_NO_PERMISSION, fuenf Werte): Das Spiel raeumt sein Warte-Fenster dann selbst
-- weg. Im Spiel gesehen (0.3.95): Das klappt, kein Haenger mehr.
-- Das Spiel zeigt danach aber seine Meldung "keine Berechtigung ... zu verkaufen" - und zwar erst NACH dem Aufruf
-- (0.3.95: unser Tausch des Textes griff deshalb nicht, es kamen zwei Fenster). Deshalb bleibt der Tausch jetzt
-- kurze Zeit bestehen (V.ABSAGE_MS): Das erste Hinweisfenster in dieser Zeit bekommt unseren Text, und der Text
-- "keine Berechtigung" des Spiels wird schon beim Nachschlagen ersetzt. Kommt in der Zeit gar kein Fenster, zeigen
-- wir unseren Text selbst. So gibt es genau EIN Fenster mit dem richtigen Text.
-- UNGETESTET im Spiel: der Tausch (der Spielcode ist nicht einsehbar).
V.ABSAGE_MS = 1500
V.absage = nil

local function absageEnde(zeigen)
    local w = V.absage
    if w == nil then return end
    V.absage = nil
    if w.origShow ~= nil then InfoDialog.show = w.origShow end
    if w.guiGesetzt then g_gui.showInfoDialog = w.origGuiRoh end
    if w.textGesetzt then g_i18n.getText = w.origTextRoh end
    if zeigen and not w.gezeigt and w.text ~= nil then pcall(function() InfoDialog.show(tostring(w.text)) end) end
    HW.log("core", string.format("Verkauf nicht ausgefuehrt: Absage an das Spiel %s, Meldung %s", w.ok and "angenommen" or "gescheitert",
        w.gezeigt and ("vom Spiel mit unserem Text (" .. tostring(w.weg) .. ")") or "eigenes Fenster"))
end

function V.sellAbort(e, text)
    absageEnde(true)        -- eine noch offene Absage zuerst abschliessen
    local w = { text = text, zeit = 0, gezeigt = false, ok = false }
    V.absage = w
    local function treffer(weg)
        if not w.gezeigt then w.gezeigt, w.weg = true, weg end
    end
    if type(InfoDialog) == "table" and type(InfoDialog.show) == "function" then
        w.origShow = InfoDialog.show
        InfoDialog.show = function(t, ...)
            if V.absage ~= w or w.gezeigt then return w.origShow(t, ...) end
            treffer("Hinweisfenster")
            return w.origShow(w.text or t, ...)
        end
    end
    if type(g_gui) == "table" and type(g_gui.showInfoDialog) == "function" then
        local orig = g_gui.showInfoDialog
        w.origGuiRoh, w.guiGesetzt = rawget(g_gui, "showInfoDialog"), true
        g_gui.showInfoDialog = function(gui, args, ...)
            if V.absage == w and not w.gezeigt then
                treffer("Hinweisfenster der Oberflaeche")
                if w.text ~= nil and type(args) == "table" then args.text = w.text end
            end
            return orig(gui, args, ...)
        end
    end
    -- der Text "keine Berechtigung" des Spiels: beim Nachschlagen ersetzen (Schluessel enthaelt "permission")
    if type(g_i18n) == "table" and type(g_i18n.getText) == "function" and w.text ~= nil then
        local orig = g_i18n.getText
        w.origTextRoh, w.textGesetzt = rawget(g_i18n, "getText"), true
        g_i18n.getText = function(i18n, key, ...)
            if V.absage == w and type(key) == "string" and string.find(string.lower(key), "permission", 1, true) ~= nil then
                w.textTausch = key
                return tostring(w.text)
            end
            return orig(i18n, key, ...)
        end
    end
    local okA, errA = pcall(function()
        local state = SellVehicleEvent.SELL_NO_PERMISSION
        if state == nil or type(SellVehicleEvent.newServerToClient) ~= "function" then error("SELL_NO_PERMISSION/newServerToClient fehlt") end
        local vehicle = findVehicle(e.event)
        local owned = vehicle == nil or VehiclePropertyState == nil or vehicle.propertyState == VehiclePropertyState.OWNED
        local farmId = (vehicle ~= nil and ownerOf(vehicle)) or HW.net.ownFarmId() or 0
        local antwort = SellVehicleEvent.newServerToClient(state, 0, e.event.isDirectSell == true, owned, farmId)
        antwort:run(e.conn)
    end)
    w.ok = okA
    if not okA then
        HW.warnOnce("sellabort", "Verkauf abgebrochen: das Spiel nimmt die Absage nicht an (" .. tostring(errA) .. ") - Warte-Fenster wird direkt geschlossen")
        pcall(function() if type(MessageDialog.hide) == "function" then MessageDialog.hide() end end)
        pcall(function() if type(g_gui.closeDialogByName) == "function" then g_gui:closeDialogByName("MessageDialog") end end)
        absageEnde(true)        -- vom Spiel kommt nichts mehr: unser Fenster sofort
    end
    return okA
end

-- C, je Frame: Aufgaben, die erst NACH dem laufenden Aufruf des Spiels dran sind (das Spiel oeffnet sein
-- Warte-Fenster rund um das Senden des Verkaufs; eine Absage im selben Augenblick kaeme zu frueh)
V.later = {}
V.WACHHUND_MS = 500
V.frage = nil       -- offenes Bestaetigungsfenster: { e, erledigt, weg }

-- Das Spiel schliesst Fenster manchmal ohne Rueckruf (alle Dialoge zu, Bildschirmwechsel). Dann gilt das als Nein -
-- sonst haengt jeder weitere Verkauf in der Warteschlange (pk-05).
local function wachhund(dt)
    local f = V.frage
    if f == nil then return end
    local dlg = type(YesNoDialog) == "table" and YesNoDialog.INSTANCE or nil
    if type(dlg) ~= "table" or dlg.isOpen == nil then return end
    if dlg.isOpen == true then f.weg = 0 return end
    f.weg = f.weg + dt
    if f.weg < V.WACHHUND_MS then return end
    f.erledigt = true
    V.frage = nil
    HW.log("core", "Verkaufs-Bestaetigung: Fenster wurde ohne Antwort geschlossen - Verkauf abgebrochen")
    V.sellAbort(f.e, HW.menu.text("hw_core_verkauf_abbruch"))
    V.confirmNext()
end

-- je Frame auf Server und Spieler-PC
function V.update(dt)
    dt = tonumber(dt) or 0
    V.vorschussZeit(dt)
    if HW.shop ~= nil and type(HW.shop.update) == "function" then HW.shop.update(dt) end
    wachhund(dt)
    local w = V.absage
    if w ~= nil then
        w.zeit = w.zeit + dt
        if w.textTausch ~= nil and not w.gezeigt then w.gezeigt, w.weg = true, "Text " .. tostring(w.textTausch) end
        if w.zeit >= V.ABSAGE_MS then absageEnde(true) end
    end
    if #V.later == 0 then return end
    local list = V.later
    V.later = {}
    for _, fn in ipairs(list) do
        local ok, err = pcall(fn)
        if not ok then HW.warnOnce("sellater", "Verkaufs-Bestaetigung: " .. tostring(err)) end
    end
end

function V.confirmNext()
    local e = table.remove(V.confirmQueue, 1)
    if e == nil then
        V.confirmOpen = false
        return
    end
    V.confirmOpen = true
    if e.info.erlaubt == false then
        HW.log("core", "Verkauf angehalten: Geld reicht nicht fuer die Restsumme")
        V.later[#V.later + 1] = function()
            V.sellAbort(e, tostring(e.info.text))
            V.confirmNext()
        end
        return
    end
    local frage = { e = e, erledigt = false, weg = 0 }
    V.frage = frage
    YesNoDialog.show(function(yes)
        if frage.erledigt then return end
        frage.erledigt = true
        V.frage = nil
        if not yes then
            HW.log("core", "Verkauf abgebrochen (Bestaetigungsfenster)")
            V.sellAbort(e, HW.menu.text("hw_core_verkauf_abbruch"))
        else
            rawset(e.event, "hwBestaetigt", true)
            local okS, errS = pcall(e.orig, e.conn, e.event, unpackFn(e.rest))
            if not okS then
                HW.warnOnce("sellsend", "Verkauf nach der Bestaetigung nicht sendbar: " .. tostring(errS))
                V.sellAbort(e, HW.menu.text("hw_core_verkauf_fehler"))
            end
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

local function frage(vehicle, name, arg)
    local res = nil
    pcall(function() if type(vehicle[name]) == "function" then res = vehicle[name](vehicle, arg) end end)
    return res
end

-- alles, was zusammenhaengt: das Fahrzeug selbst, die Zugfahrzeuge darueber und alles, was daran haengt
local function gespann(vehicle)
    local liste, seen = {}, {}
    local function add(v)
        if type(v) ~= "table" or seen[v] or #liste >= 40 then return end
        seen[v] = true
        liste[#liste + 1] = v
        add(frage(v, "getAttacherVehicle"))
        local dran = frage(v, "getAttachedImplements")
        if type(dran) == "table" then
            for _, impl in pairs(dran) do
                if type(impl) == "table" then add(impl.object) end
            end
        end
    end
    add(vehicle)
    return liste
end

-- S: Sitzt jemand drin (auch ein anderer Spieler) oder faehrt ein Helfer - hier oder irgendwo im Gespann? Liefert
-- true/false und einen Grund fuers Log. Angehaengt allein ist KEIN Schutz (sonst liesse sich die Bank aushebeln).
-- getIsControlled gilt auf dem Server fuer jeden Spieler; getIsInUse(nil) deckt Mitfahrer und Helfer ab.
function V.inUse(vehicle)
    for _, v in ipairs(gespann(vehicle)) do
        if frage(v, "getIsControlled") == true then return true, "besetzt" end
        if frage(v, "getIsAIActive") == true then return true, "Helfer faehrt" end
        if frage(v, "getIsInUse", nil) == true then return true, "in Benutzung" end
    end
    return false
end

-- S: vor dem Entfernen abkuppeln - alles, was am Fahrzeug haengt, und das Fahrzeug von seinem Zugfahrzeug. Die
-- Geraete bleiben stehen und gehoeren weiter dem Hof. Liefert die Zahl der geloesten Kupplungen.
function V.freimachen(vehicle)
    local n = 0
    local function loesen(zug, geraet)
        local ok, err = pcall(function() zug:detachImplementByObject(geraet) end)
        if ok then n = n + 1 else HW.warnOnce("detach", "Abkuppeln gescheitert: " .. tostring(err)) end
    end
    local dran = frage(vehicle, "getAttachedImplements")
    if type(dran) == "table" then
        local objekte = {}      -- Kopie: das Spiel aendert die Liste beim Abkuppeln
        for _, impl in pairs(dran) do
            if type(impl) == "table" and impl.object ~= nil then objekte[#objekte + 1] = impl.object end
        end
        for _, geraet in ipairs(objekte) do loesen(vehicle, geraet) end
    end
    local zug = frage(vehicle, "getAttacherVehicle")
    if type(zug) == "table" then loesen(zug, vehicle) end
    return n
end

-- S: Fahrzeug aus der Welt nehmen (so entfernt auch RedTape seine Leihmaschinen). Liefert true bei Erfolg.
function V.remove(vehicle)
    local schon = false
    pcall(function() schon = vehicle:getIsBeingDeleted() == true end)
    if schon then return true end
    return (pcall(function() vehicle:delete() end))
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

-- SC: Dateipfad eines Ladenartikels so, dass ihn auch der andere Rechner versteht. Mod-Fahrzeuge liegen auf jedem
-- PC in einem anderen Ordner; das Spiel hat dafuer eine eigene Schreibweise (Lauf 0.3.94: Die Finanzierung eines
-- Geraets scheiterte mit "Fahrzeug oder Ausstattung unbekannt").
function V.netFilename(xmlFilename)
    local res = xmlFilename
    pcall(function()
        if NetworkUtil ~= nil and NetworkUtil.convertToNetworkFilename ~= nil then
            res = NetworkUtil.convertToNetworkFilename(xmlFilename) or xmlFilename
        end
    end)
    return res
end

local function tail(path)
    path = string.lower(string.gsub(tostring(path), "\\", "/"))
    return string.match(path, "/mods/(.+)$") or string.match(path, "^%$moddir%$(.+)$")
end

-- S: Ladenartikel zu einem Pfad finden: wie er ist, aus der Netz-Schreibweise, zuletzt ueber "Mod-Ordner/Datei".
function V.resolveItem(xmlFilename)
    if type(xmlFilename) ~= "string" then return nil end
    local item = nil
    pcall(function() item = g_storeManager:getItemByXMLFilename(xmlFilename) end)
    if item ~= nil then return item end
    pcall(function()
        if NetworkUtil ~= nil and NetworkUtil.convertFromNetworkFilename ~= nil then
            item = g_storeManager:getItemByXMLFilename(NetworkUtil.convertFromNetworkFilename(xmlFilename))
        end
    end)
    if item ~= nil then return item end
    local ende = tail(xmlFilename)
    if ende == nil then return nil end
    pcall(function()
        local items = (type(g_storeManager.getItems) == "function" and g_storeManager:getItems()) or g_storeManager.items or {}
        for _, kandidat in pairs(items) do
            if item == nil and type(kandidat) == "table" and tail(kandidat.xmlFilename or "") == ende then item = kandidat end
        end
    end)
    return item
end

-- Verbrauchsgut (BigBags, Paletten, Ballen, IBC) ist im Laden auch Art "Fahrzeug", taugt aber nicht als Sicherheit.
-- Ganze Kategorienamen vergleichen: Ballenpressen und Ballenwagen bleiben finanzierbar.
local VERBRAUCH = { bigbags = true, bigbagpallets = true, pallets = true, bales = true, ibc = true }

local function verbrauchsgut(item)
    local function ist(name) return type(name) == "string" and VERBRAUCH[string.lower(name)] == true end
    if ist(item.categoryName) then return true end
    for _, name in ipairs(type(item.categoryNames) == "table" and item.categoryNames or {}) do
        if ist(name) then return true end
    end
    return false
end

-- SC: nur Fahrzeuge aus dem Laden sind finanzierbar (MP-11b): Art Fahrzeug, kein Verbrauchsgut, neu gekauft nur
-- sichtbare Artikel
function V.finanzierbar(item, angebot)
    if type(item) ~= "table" or keinFahrzeugArtikel(item) or verbrauchsgut(item) then return false end
    if angebot == nil and item.showInStore == false then return false end
    return true
end

-- SC: Preis eines Fahrzeugs wie der Laden des Spiels (getBuyPrice, mit Ausstattung; angebot = Gebrauchtangebot).
-- nil, wenn es das Fahrzeug nicht gibt. Der Server rechnet immer selbst und nimmt nie einen Preis vom Spieler-PC.
-- streng = true (Server, vor einer Finanzierung): die Ausstattung muss aus Name -> ganze Zahl bestehen, und ein
-- Fehler der Preisberechnung fuehrt zu nil statt zum Grundpreis. Dritter Rueckgabewert bei nil: der Grund furs Log
-- ("artikel", "ausstattung", "preis").
function V.priceOf(xmlFilename, configurations, streng, angebot)
    local item, price = V.resolveItem(xmlFilename), nil
    if item == nil or (streng and not V.finanzierbar(item, angebot)) then return nil, nil, "artikel" end
    if streng and not V.configOk(item, configurations) then return nil, nil, "ausstattung" end
    local okP = pcall(function()
        local eco = g_currentMission ~= nil and g_currentMission.economyManager or nil
        if eco ~= nil and type(eco.getBuyPrice) == "function" then
            price = eco:getBuyPrice(item, configurations or {}, angebot)
        elseif angebot ~= nil then
            price = angebot.price
        elseif StoreItemUtil ~= nil and StoreItemUtil.getDefaultPrice ~= nil then
            price = StoreItemUtil.getDefaultPrice(item, configurations or {})
        end
    end)
    if streng and not okP and (angebot ~= nil or next(configurations or {}) ~= nil) then return nil, nil, "preis" end
    price = tonumber(price)
    if price == nil and angebot == nil then price = tonumber(item.price) end
    if price == nil then return nil, nil, "preis" end
    return math.floor(price + 0.5), item
end

-- S: Ist die Ausstattung der Form nach in Ordnung? Schluessel = Text, Wert = ganze Zahl ab 1, hoechstens 64 Stueck.
function V.configOk(item, configurations)
    if configurations == nil then return true end
    if type(configurations) ~= "table" then return false end
    local zahl = 0
    for key, v in pairs(configurations) do
        zahl = zahl + 1
        if zahl > 64 or type(key) ~= "string" or type(v) ~= "number" or v < 1 or v ~= math.floor(v) then return false end
    end
    return true
end

-- S: Ausstattung auf das beschraenken, was der Artikel kennt (Name bekannt, Zahl im Bereich). Liefert die bereinigte
-- Tabelle und die Namen, die wegfielen. Faellt etwas weg, das Geld kostet, weicht der Preis des Servers vom gezeigten
-- ab - und der Antrag wird deshalb abgelehnt ("Angebot hat sich geaendert"). Ein Rueckfall auf den Grundpreis bei
-- teurer Ausstattung ist so nicht moeglich.
function V.configClean(item, configurations)
    local sauber, weg = {}, {}
    local bekannt = type(item) == "table" and type(item.configurations) == "table" and item.configurations or nil
    for key, v in pairs(configurations or {}) do
        local liste = bekannt ~= nil and bekannt[key] or nil
        if bekannt == nil or (type(liste) == "table" and v <= #liste) then sauber[key] = v else weg[#weg + 1] = tostring(key) end
    end
    table.sort(weg)
    return sauber, weg
end

-- S: Verkaufswert, den das Spiel einem Fahrzeug direkt nach dem Kauf gaebe (ab 0.3.99, fuer die Sicherheit der Bank).
-- neupreis = Preis des Neufahrzeugs mit Ausstattung; angebot = Gebrauchtangebot (Alter, Betriebsstunden, Zustand) oder nil.
-- Liefert wert oder nil, wenn das Spiel die Rechnung nicht hergibt. UNGETESTET im Spiel (Vehicle.calculateSellPrice
-- und Wearable.calculateRepairPrice / calculateRepaintPrice ruft eine Mod im Archiv mit genau diesen Parametern).
function V.sellValue(item, neupreis, angebot)
    local wert = nil
    pcall(function()
        local alter, zeit, reparatur, lack = 0, 0, 0, 0
        if type(angebot) == "table" then
            alter, zeit = tonumber(angebot.age) or 0, tonumber(angebot.operatingTime) or 0
            if type(Wearable) == "table" then
                if type(Wearable.calculateRepairPrice) == "function" then reparatur = tonumber(Wearable.calculateRepairPrice(neupreis, tonumber(angebot.damage) or 0)) or 0 end
                if type(Wearable.calculateRepaintPrice) == "function" then lack = tonumber(Wearable.calculateRepaintPrice(neupreis, tonumber(angebot.wear) or 0)) or 0 end
            end
        end
        local w = Vehicle.calculateSellPrice(item, alter, zeit, neupreis, reparatur, lack)
        if type(w) == "number" and w == w and w >= 0 and w ~= math.huge then wert = w end
    end)
    return wert
end

-- S: aktueller Verkaufswert eines Fahrzeugs (0, wenn nicht lesbar)
function V.valueOf(vehicle)
    local wert = 0
    if vehicle == nil then return 0 end
    pcall(function() wert = math.floor(tonumber(vehicle:getSellPrice()) or 0) end)
    return wert
end

-- S: Gebrauchtangebot des Haendlers zu einem Artikel finden. wahl = { id, preis, op } vom Spieler-PC (nur zum
-- Wiederfinden; Preis und Zustand nimmt der Server aus SEINEM Angebot). Liefert das Angebot und seine Liste.
function V.findSale(item, wahl)
    local found, sys = nil, nil
    pcall(function()
        sys = g_currentMission.vehicleSaleSystem
        local preis, op = tonumber(wahl.preis), tonumber(wahl.op)
        for _, angebot in ipairs(sys.items or {}) do
            if found == nil and type(angebot) == "table" and V.resolveItem(angebot.xmlFilename) == item then
                local gleichId = wahl.id ~= nil and angebot.id ~= nil and tostring(angebot.id) == tostring(wahl.id)
                local gleichPreis = preis ~= nil and math.abs((tonumber(angebot.price) or -1e9) - preis) <= 1
                local gleichOp = op == nil or angebot.operatingTime == nil or math.abs(tonumber(angebot.operatingTime) - op) <= 1000
                if gleichPreis and gleichOp and (gleichId or wahl.id == nil or angebot.id == nil) then found = angebot end
            end
        end
    end)
    return found, sys
end

-- ------------------------------------------------------------------ Vorschuss (finanzierter Kauf)
-- Die Bank schreibt dem Hof den Kreditbetrag gut, der Spieler-PC loest danach den NORMALEN Kauf des Kauffensters aus
-- (Farbe und Kennzeichen wie gewaehlt, das Spiel meldet den Kauf selbst). Der Kern merkt sich die Gutschrift und
-- ordnet ihr genau EINEN Kauf zu:
--   HW.vehicles.vorschussOeffnen(def) -> p | nil, grund                                                     S
--     def = { farmId, betrag, art, item, preis, saleId, conn, nr, onKauf = fn(p, data, vehicles),
--             onAbbruch = fn(p, grund), vertrag = beliebig }
--     grund: "laeuft" (Hof hat schon einen) | "angebot" (Gebrauchtangebot schon vergeben) | "buchung" | "fehler"
--   onKauf: false oder ein Fehler -> Gutschrift zurueck (der Hof hat dann selbst bezahlt). Die Bank ruft KEIN
--   fireBought und nimmt kein Gebrauchtangebot aus der Liste (macht beides das Spiel bzw. der Kern).
-- Jeder Fehlerfall bucht die Gutschrift genau einmal zurueck (Ablehnung, kein Platz, Frist, Storno, Neustart).
V.vorschuss = { liste = {}, offen = {}, MS = 45000, NACH_START_MS = 60000 }
local VS = V.vorschuss

-- Gutschrift zurueckbuchen. false = noch nicht moeglich (dann spaeter noch einmal)
local function zurueck(farmId, betrag, art)
    local buche = HW.money.bookRueck or HW.money.book
    local ok, got = pcall(buche, farmId, -betrag, art)
    if ok and got == -betrag then return true end
    -- Hof geloescht: es gibt nichts mehr zurueckzubuchen
    return g_farmManager ~= nil and next(g_farmManager.farms or {}) ~= nil and g_farmManager:getFarmById(farmId) == nil
end

local function rueckbuchen(farmId, betrag, art, grund)
    if zurueck(farmId, betrag, art) then
        HW.log("core", string.format("Vorschuss: Hof %d, %d zurueckgebucht (%s)", farmId, betrag, tostring(grund)))
    else
        VS.offen[#VS.offen + 1] = { farmId = farmId, betrag = betrag, art = art }
        HW.log("core", string.format("WARNUNG Vorschuss: Hof %d, %d noch nicht zurueckbuchbar (%s) - neuer Versuch folgt",
            farmId, betrag, tostring(grund)))
    end
end

local function meldeAbbruch(p, grund)
    if type(p.onAbbruch) ~= "function" then return end
    local ok, err = pcall(p.onAbbruch, p, grund)
    if not ok then HW.warnOnce("vorschussabbruch", "Vorschuss: Rueckruf onAbbruch wirft: " .. tostring(err)) end
end

-- S: der Hof wurde geloescht: offene Vorschuesse verfallen. Seine Nummer wird neu vergeben, eine spaete
-- Rueckbuchung traefe sonst den neuen Hof.
function V.vorschussHofWeg(farmId)
    VS.liste[farmId] = nil
    for i = #VS.offen, 1, -1 do
        if VS.offen[i].farmId == farmId then table.remove(VS.offen, i) end
    end
end

-- S: hat der Hof gerade einen finanzierten Kauf offen?
function V.vorschussOffen(farmId)
    if VS.liste[farmId] ~= nil then return true end
    for _, e in ipairs(VS.offen) do
        if e.farmId == farmId then return true end
    end
    return false
end

function V.vorschussOeffnen(def)
    if not HW.isServer() or HW.state() ~= "normal" or not V.vorschussBereit then return nil, "fehler" end
    if type(def) ~= "table" or type(def.art) ~= "string" or type(def.onKauf) ~= "function" or type(def.item) ~= "table"
        or not V.isRealFarm(def.farmId) then return nil, "fehler" end
    local betrag, preis = math.floor((tonumber(def.betrag) or 0) + 0.5), tonumber(def.preis)
    if betrag <= 0 or preis == nil or preis <= 0 or betrag > preis + 1 then return nil, "fehler" end
    if V.vorschussOffen(def.farmId) then return nil, "laeuft" end
    if def.saleId ~= nil then
        for _, q in pairs(VS.liste) do
            if q.saleId ~= nil and tostring(q.saleId) == tostring(def.saleId) then return nil, "angebot" end
        end
    end
    local got = HW.money.book(def.farmId, betrag, def.art)
    if got ~= betrag then
        if type(got) == "number" and got ~= 0 then rueckbuchen(def.farmId, got, def.art, "Teilbetrag") end
        return nil, "buchung"
    end
    local p = { farmId = def.farmId, betrag = betrag, art = def.art, item = def.item, preis = preis, saleId = def.saleId,
        conn = def.conn, nr = tonumber(def.nr), onKauf = def.onKauf, onAbbruch = def.onAbbruch, vertrag = def.vertrag,
        rest = VS.MS, belegt = false, gestartet = false }
    VS.liste[def.farmId] = p
    HW.log("core", string.format("Vorschuss: Hof %d, %d gutgeschrieben fuer einen Kauf von %d", def.farmId, betrag, preis))
    return p
end

-- S: Kauf kam nicht zustande. Mehrfach aufrufbar (der zweite Aufruf tut nichts).
function V.vorschussAbbrechen(p, grund)
    if type(p) ~= "table" or VS.liste[p.farmId] ~= p then return false end
    VS.liste[p.farmId] = nil
    rueckbuchen(p.farmId, p.betrag, p.art, grund)
    meldeAbbruch(p, grund)
    return true
end

-- S: Kauf ist durch (Fahrzeuge geladen, Preis vom Spiel gebucht): die Bank legt jetzt den Vertrag an.
function V.vorschussErfuellt(p, data, vehicles)
    if type(p) ~= "table" or VS.liste[p.farmId] ~= p then return false end
    if type(vehicles) ~= "table" or #vehicles == 0 then
        V.vorschussAbbrechen(p, "kein Fahrzeug")
        return false
    end
    VS.liste[p.farmId] = nil
    local ok, res = pcall(p.onKauf, p, data, vehicles)
    if ok and res ~= false then return true end
    if not ok then HW.warnOnce("vorschussvertrag", "Vorschuss: Vertrag nicht angelegt: " .. tostring(res)) end
    rueckbuchen(p.farmId, p.betrag, p.art, "Vertrag nicht angelegt")
    meldeAbbruch(p, "Vertrag nicht angelegt")
    return false
end

-- S: der Spieler-PC meldet, dass er den Kauf nicht ausgeloest hat (Aktion fz_storno der Bank)
function V.vorschussStorno(farmId, nr, connection)
    local p = VS.liste[farmId]
    if p == nil or p.gestartet then return false end
    if p.nr ~= nil and tonumber(nr) ~= p.nr then return false end
    if p.conn ~= nil and connection ~= p.conn then return false end
    return V.vorschussAbbrechen(p, "Storno vom Spieler-PC")
end

-- S, je Frame: offene Rueckbuchungen und Fristen
function V.vorschussZeit(dt)
    if not HW.isServer() then return end
    if #VS.offen > 0 and V.hooked then
        local bleibt = {}
        for _, e in ipairs(VS.offen) do
            if zurueck(e.farmId, e.betrag, e.art) then
                HW.log("core", string.format("Vorschuss: Hof %d, %d nachtraeglich zurueckgebucht", e.farmId, e.betrag))
            else
                bleibt[#bleibt + 1] = e
            end
        end
        VS.offen = bleibt
    end
    local faellig = {}
    for _, p in pairs(VS.liste) do
        p.rest = p.rest - (tonumber(dt) or 0)
        if p.rest <= 0 then faellig[#faellig + 1] = p end
    end
    for _, p in ipairs(faellig) do V.vorschussAbbrechen(p, p.gestartet and "Fahrzeug laedt nicht" or "Frist") end
end

-- S: fuer den Spielstand (HWSave): was noch nicht eingeloest ist, wird nach dem Laden zurueckgebucht
function V.vorschussExport()
    local list = {}
    for farmId, p in pairs(VS.liste) do list[#list + 1] = { farmId = farmId, betrag = p.betrag, art = p.art } end
    for _, e in ipairs(VS.offen) do list[#list + 1] = { farmId = e.farmId, betrag = e.betrag, art = e.art } end
    table.sort(list, function(a, b) return a.farmId < b.farmId end)
    return list
end

function V.vorschussWiederherstellen(list)
    if not HW.isServer() then return end
    for _, e in ipairs(type(list) == "table" and list or {}) do
        if type(e) == "table" then
            local farmId, betrag = tonumber(e.farmId), tonumber(e.betrag)
            if farmId ~= nil and betrag ~= nil and betrag > 0 and betrag < 1e9 and type(e.art) == "string" then
                VS.offen[#VS.offen + 1] = { farmId = farmId, betrag = math.floor(betrag + 0.5), art = e.art }
                HW.log("core", string.format("Vorschuss: Hof %d, %d aus dem Spielstand - Neustart mitten im Kauf, wird zurueckgebucht",
                    farmId, betrag))
            end
        end
    end
end

-- passt der eingegangene Kauf zur Vormerkung? (Hof, Artikel, Preis des Servers, Gebrauchtangebot, Verbindung)
function V.vorschussPasst(p, data, connection)
    if type(data) ~= "table" or data.ownerFarmId ~= p.farmId or data.leaseVehicle == true or data.isFreeOfCharge == true then return false end
    local item = data.storeItem
    if type(item) ~= "table" or (item ~= p.item and item.xmlFilename ~= p.item.xmlFilename) then return false end
    if math.abs((tonumber(data.price) or -1e9) - p.preis) > 1 then return false end
    local saleId = type(data.saleItem) == "table" and data.saleItem.id or nil
    if (saleId == nil) ~= (p.saleId == nil) or (saleId ~= nil and tostring(saleId) ~= tostring(p.saleId)) then return false end
    return p.conn == nil or connection == p.conn
end

-- Haken BuyVehicleEvent.run (nur Server, nur Ereignisse eines Spieler-PCs)
function V.buyEventHook(orig, event, connection, ...)
    local data = type(event) == "table" and event.vehicleBuyData or nil
    local vomClient = connection ~= nil and not (type(connection.getIsServer) == "function" and connection:getIsServer())
    if not HW.isServer() or not vomClient or type(data) ~= "table" then return orig(event, connection, ...) end
    local p = VS.liste[data.ownerFarmId]
    if p == nil then return orig(event, connection, ...) end
    if not p.belegt and V.vorschussPasst(p, data, connection) then
        p.belegt = true
        data.hwVorschuss = p
        p.rest = math.max(p.rest, VS.NACH_START_MS)
        local res = { pcall(orig, event, connection, ...) }
        -- das Spiel hat abgelehnt (Geld, Recht, Ballen/Paletten voll) oder geworfen, bevor es laedt
        if VS.liste[p.farmId] == p and not p.gestartet then V.vorschussAbbrechen(p, res[1] and "Kauf abgelehnt" or "Fehler beim Kauf") end
        if not res[1] then error(res[2], 0) end
        return unpackFn(res, 2)
    end
    -- ein anderer Kauf desselben Hofs: nicht mit dem Vorschuss (beim Laden ist der finanzierte Preis noch offen)
    local farm = g_farmManager ~= nil and g_farmManager:getFarmById(p.farmId) or nil
    local reserve = p.gestartet and p.preis or p.betrag
    if farm ~= nil and (tonumber(farm.money) or 0) - reserve < (tonumber(data.price) or 0) then
        if type(BuyVehicleEvent.newServerToClient) == "function" and BuyVehicleEvent.STATE_NOT_ENOUGH_MONEY ~= nil then
            local ok, err = pcall(function()
                connection:sendEvent(BuyVehicleEvent.newServerToClient(BuyVehicleEvent.STATE_NOT_ENOUGH_MONEY, data))
            end)
            if not ok then HW.warnOnce("vorschussantwort", "Vorschuss: Absage an den Spieler-PC nicht sendbar: " .. tostring(err)) end
        end
        HW.log("core", string.format("Vorschuss: Kauf von Hof %d abgewiesen (reicht nur mit dem Geld der Bank)", p.farmId))
        return
    end
    return orig(event, connection, ...)
end

-- Haken BuyVehicleData.buy: das Spiel beginnt wirklich zu laden
function V.buyStartHook(orig, data, ...)
    if type(data) == "table" and data.hwVorschuss ~= nil then data.hwVorschuss.gestartet = true end
    return orig(data, ...)
end

-- ------------------------------------------------------------------ Verwertbarkeit (Bank)
local ZUG_KATEGORIE = { tractorss = true, tractorsm = true, tractorsl = true, trucks = true }
local KEIN_ZUG = { cars = true, miscdrivables = true, wheelloadervehicles = true, skidsteervehicles = true,
    frontloadervehicles = true, teleloadervehicles = true, forklifts = true, harvesters = true, forageharvesters = true,
    cottonharvesters = true, beetharvesters = true, vegetableharvesters = true, potatoharvesting = true,
    grapeharvesters = true, oliveharvesters = true, sugarcaneharvesters = true, riceharvesters = true, peaharvesters = true,
    greenbeanharvesters = true, spinachharvesters = true, sprayers = true, mowers = true, forestryharvesters = true,
    forestryforwarders = true, forestryexcavators = true, woodchippers = true }
local ZUG_KUPPLUNG = { "implement", "trailer", "trailerLow", "semitrailer" }

local function kategorien(vehicle)
    local kats = {}
    local item = nil
    pcall(function() item = g_storeManager:getItemByXMLFilename(vehicle.configFileName) end)
    if type(item) ~= "table" then return kats, nil end
    local function nimm(text)
        for wort in string.gmatch(string.lower(tostring(text or "")), "%S+") do kats[#kats + 1] = wort end
    end
    nimm(item.categoryName)
    for _, name in ipairs(type(item.categoryNames) == "table" and item.categoryNames or {}) do nimm(name) end
    return kats, item
end

local function hatZugkupplung(vehicle)
    local spec = vehicle.spec_attacherJoints
    if type(spec) ~= "table" or type(spec.attacherJoints) ~= "table" then return false end
    local gut = {}
    for _, name in ipairs(ZUG_KUPPLUNG) do
        gut[name] = true
        local wert = type(AttacherJoints) == "table" and AttacherJoints["JOINTTYPE_" .. string.upper(name)] or nil
        if wert ~= nil then gut[wert] = true end
    end
    for _, joint in pairs(spec.attacherJoints) do
        if type(joint) == "table" and joint.jointType ~= nil and gut[joint.jointType] then return true end
    end
    return false
end

-- SC: Zugfahrzeug (die Bank nimmt das letzte nie): motorisiert und fahrbar, dazu Traktor oder Lkw, oder eine
-- Anhaengekupplung / Dreipunkt. Radlader, Teleskoplader, Pkw, Quads und Erntemaschinen zaehlen nicht.
function V.istZugfahrzeug(vehicle)
    if type(vehicle) ~= "table" or vehicle.spec_motorized == nil or vehicle.spec_drivable == nil then return false end
    local kats = kategorien(vehicle)
    for _, kat in ipairs(kats) do
        if ZUG_KATEGORIE[kat] then return true end
    end
    for _, kat in ipairs(kats) do
        if KEIN_ZUG[kat] then return false end
    end
    return hatZugkupplung(vehicle)
end

-- SC: darf die Bank dieses Fahrzeug pfaenden bzw. als Sicherheit zaehlen? Eigentum eines echten Hofs, verkaufbar;
-- keine Palette, kein Ballen, kein Zug, nichts Geliehenes oder Gemietetes.
function V.verwertbar(vehicle)
    if type(vehicle) ~= "table" or V.istPalette(vehicle) then return false end
    if vehicle.spec_locomotive ~= nil or vehicle.spec_splineVehicle ~= nil or vehicle.trainSystem ~= nil then return false end
    local ok, res = pcall(function()
        if vehicle.isDeleted == true or (type(vehicle.getIsBeingDeleted) == "function" and vehicle:getIsBeingDeleted()) then return false end
        if not V.isRealFarm(ownerOf(vehicle)) then return false end
        if type(VehiclePropertyState) == "table" and vehicle.propertyState ~= nil and vehicle.propertyState ~= VehiclePropertyState.OWNED then return false end
        local _, item = kategorien(vehicle)
        if keinFahrzeugArtikel(item) then return false end
        if type(vehicle.getCanBeSold) == "function" and vehicle:getCanBeSold() == false then return false end
        return true
    end)
    return ok and res == true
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
