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
-- Im Spiel gesehen (0.3.94): Huelle und Fenster kommen. Das Spiel wartet nach dem Senden auf die Antwort des
-- Servers - bei Nein und bei "Geld reicht nicht" bekommt es sie deshalb von V.sellAbort.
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
function V.update(dt)
    local w = V.absage
    if w ~= nil then
        w.zeit = w.zeit + (tonumber(dt) or 0)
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
    YesNoDialog.show(function(yes)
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

-- S: Ist das Fahrzeug gerade in Benutzung? (besetzt, von einem Helfer gefahren, an etwas angehaengt, oder es haengt
-- etwas daran). Liefert true/false und einen Grund fuers Log. Kennt das Spiel eine Abfrage nicht, zaehlt sie als
-- "nein". UNGETESTET im Spiel (Namen der Abfragen wie in frueheren Spielversionen).
function V.inUse(vehicle)
    local function frage(name, ...)
        local res = nil
        local args = { ... }
        pcall(function() if type(vehicle[name]) == "function" then res = vehicle[name](vehicle, args[1]) end end)
        return res
    end
    -- getIsInUse(nil) deckt Fahrer, Mitfahrer, Helfer und das Zugfahrzeug ab (belegt, Recherche 20.12.2026)
    if frage("getIsInUse", nil) == true then return true, "in Benutzung" end
    if frage("getIsControlled") == true then return true, "besetzt" end
    if frage("getIsAIActive") == true then return true, "Helfer faehrt" end
    local zug = frage("getAttacherVehicle")
    if type(zug) == "table" then return true, "angehaengt" end
    local dran = frage("getAttachedImplements")
    if type(dran) == "table" and next(dran) ~= nil then return true, "Geraet haengt daran" end
    return false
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

-- SC: Preis eines neuen Fahrzeugs laut Laden, mit der gewaehlten Ausstattung. nil, wenn es das Fahrzeug nicht gibt.
-- Der Server rechnet immer selbst und nimmt nie einen Preis vom Spieler-PC.
-- streng = true (Server, vor einer Finanzierung): die Ausstattung muss aus Name -> ganze Zahl bestehen, und ein
-- Fehler der Preisberechnung fuehrt zu nil statt zum Grundpreis (Durchsicht M9). Dritter Rueckgabewert bei nil:
-- der Grund fuers Log ("artikel", "ausstattung", "preis").
function V.priceOf(xmlFilename, configurations, streng)
    local item, price = V.resolveItem(xmlFilename), nil
    if item == nil then return nil, nil, "artikel" end
    if streng and not V.configOk(item, configurations) then return nil, nil, "ausstattung" end
    local okP = pcall(function()
        if StoreItemUtil ~= nil and StoreItemUtil.getDefaultPrice ~= nil then
            price = StoreItemUtil.getDefaultPrice(item, configurations or {})
        end
    end)
    if streng and not okP and next(configurations or {}) ~= nil then return nil, nil, "preis" end
    price = tonumber(price) or tonumber(item.price)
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

-- S: Gebrauchtangebot aus der Liste des Haendlers nehmen (so macht es auch FS25_ServerRules mit eigenen Angeboten)
function V.removeSale(angebot)
    local ok = pcall(function()
        local sys = g_currentMission.vehicleSaleSystem
        if type(sys.removeSale) == "function" then
            sys:removeSale(angebot)
        else
            for i = #sys.items, 1, -1 do
                if sys.items[i] == angebot then table.remove(sys.items, i) end
            end
        end
    end)
    return ok
end

-- S: ein neues Fahrzeug fuer den Hof am Haendler bereitstellen, OHNE Buchung (die macht der Aufrufer).
-- Weg wie RedTapes Leihfahrzeuge (Scheme.lua:350-372): VehicleLoadingData mit Ladeplatz am Laden.
-- cb(ok, vehicles) kommt spaeter, wenn das Fahrzeug geladen ist (oder nicht, z. B. kein Platz am Haendler).
-- Liefert true, wenn das Laden begonnen hat. Im Spiel gesehen (0.3.94): Neufahrzeug steht beim Haendler.
-- angebot = Gebrauchtangebot des Haendlers: Das Fahrzeug bekommt dessen Zustand (Betriebsstunden, Alter, Schaden,
-- Lack). UNGETESTET im Spiel: der Zustand.
function V.deliver(farmId, xmlFilename, configurations, cb, angebot)
    if not HW.isServer() or HW.state() ~= "normal" or not V.isRealFarm(farmId) then return false end
    local _, item = V.priceOf(xmlFilename, nil)
    if item == nil or VehicleLoadingData == nil then return false end
    local function versuch(mitAngebot)
        local started = false
        local ok, err = pcall(function()
            local data = VehicleLoadingData.new()
            data:setFilename(item.xmlFilename or xmlFilename)
            if not data.isValid then return end
            local cfg = {}
            pcall(function() StoreItemUtil.loadSpecsFromXML(item) end)
            -- nur Name -> Zahl: alles andere (z. B. die Tabellen in boughtConfigurations eines Gebrauchtangebots) laesst
            -- das Spiel beim Laden abstuerzen (Lauf 0.3.95: Vehicle.lua:651 "attempt to compare number < table")
            for key, v in pairs(item.defaultConfigurationIds or {}) do if type(v) == "number" then cfg[key] = v end end
            for key, v in pairs(configurations or {}) do if type(v) == "number" then cfg[key] = v end end
            data:setConfigurations(cfg)
            data:setLoadingPlace(g_currentMission.storeSpawnPlaces, g_currentMission.usedStorePlaces)
            data:setPropertyState(VehiclePropertyState.OWNED)
            data:setOwnerFarmId(farmId)
            if mitAngebot and type(data.setSaleItem) == "function" then data:setSaleItem(angebot) end
            data:load(function(_, vehicles, state)
                local list = {}
                for _, vehicle in pairs(vehicles or {}) do list[#list + 1] = vehicle end
                local good = loadedOk(state) and #list > 0
                if not good then
                    for _, vehicle in ipairs(list) do pcall(function() vehicle:delete() end) end
                end
                if good and angebot ~= nil then
                    -- Mit setSaleItem setzt das Spiel Stunden, Alter, Schaden und Lack selbst (belegt: VehicleLoadingData,
                    -- Wearable.onSaleItemSet) - dann nichts dazutun, sonst zaehlt es doppelt. Ohne die Uebergabe selbst setzen.
                    -- setWearTotalAmount gibt es in LS25 nicht (Recherche 20.12.2026): Lack ueber addWearAmount.
                    for _, vehicle in ipairs(list) do
                        if not mitAngebot then
                            pcall(function() vehicle.operatingTime = tonumber(angebot.operatingTime) or 0 end)
                            pcall(function() vehicle.age = tonumber(angebot.age) or 0 end)
                            pcall(function() vehicle:setDamageAmount(tonumber(angebot.damage) or 0, true) end)
                            pcall(function() vehicle:addWearAmount(tonumber(angebot.wear) or 0, true) end)
                        end
                        local schaden, lack = nil, nil
                        pcall(function() schaden = vehicle:getDamageAmount() end)
                        pcall(function() lack = vehicle:getWearTotalAmount() end)
                        HW.log("core", string.format("Gebrauchtfahrzeug ausgeliefert (%s): Stunden %s (Angebot %s), Alter %s (%s), Schaden %s (%s), Lack %s (%s)",
                            mitAngebot and "Zustand vom Spiel gesetzt" or "Zustand selbst gesetzt",
                            tostring(math.floor((tonumber(vehicle.operatingTime) or 0) / 3600000 * 10) / 10), tostring(math.floor((tonumber(angebot.operatingTime) or 0) / 3600000 * 10) / 10),
                            tostring(vehicle.age), tostring(angebot.age), tostring(schaden), tostring(angebot.damage), tostring(lack), tostring(angebot.wear)))
                    end
                end
                local okCb, errCb = pcall(cb, good, list)
                if not okCb then HW.warnOnce("deliver", "Auslieferung: Rueckruf wirft: " .. tostring(errCb)) end
            end, V, {})
            started = true
        end)
        -- jedes Mal ins Log (nicht nur einmal je Sitzung): die Zeile ist der Beleg fuer die Ursache
        if not ok then HW.log("core", "WARNUNG Auslieferung nicht moeglich" .. (mitAngebot and " (mit Uebergabe des Gebrauchtangebots an das Spiel)" or "") .. ": " .. tostring(err)) end
        return started
    end
    -- Gebrauchtangebot: kennt das Spiel eine eigene Uebergabe (setSaleItem), zuerst damit; wirft das, ohne sie
    if angebot ~= nil and type(VehicleLoadingData.setSaleItem) == "function" and type(angebot.boughtConfigurations) == "table" then
        if versuch(true) then return true end
    end
    return versuch(false)
end

-- S: Ausstattung eines Gebrauchtangebots als Name -> Nummer (so laedt das Spiel). Ein Angebot fuehrt KEIN Feld
-- "configurations" (Recherche 20.12.2026): Es hat "boughtConfigurations" (Name -> { Nummer = gekauft }) und
-- "configSetIndex" (Ausstattungspaket des Artikels). Gebaut wie das Kauffenster des Spiels: erst das Paket, dann je
-- Name die gekaufte Nummer (bei mehreren die kleinste, damit das Ergebnis feststeht).
function V.saleConfig(angebot, item)
    local cfg = {}
    if type(angebot) ~= "table" then return cfg end
    local function nimm(quelle)
        for key, v in pairs(type(quelle) == "table" and quelle or {}) do
            if type(key) == "string" and type(v) == "number" and v >= 1 and v == math.floor(v) then cfg[key] = v end
        end
    end
    pcall(function() nimm(item.configurationSets[angebot.configSetIndex].configurations) end)
    nimm(angebot.configurations)        -- aeltere Spielversion oder Angebot einer anderen Mod
    for key, gekauft in pairs(type(angebot.boughtConfigurations) == "table" and angebot.boughtConfigurations or {}) do
        if type(key) == "string" and type(gekauft) == "table" then
            local nummer = nil
            for index, wert in pairs(gekauft) do
                if wert and type(index) == "number" and index >= 1 and (nummer == nil or index < nummer) then nummer = index end
            end
            if nummer ~= nil then cfg[key] = nummer end
        end
    end
    return cfg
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
