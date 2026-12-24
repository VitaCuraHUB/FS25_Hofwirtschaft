-- FS25_Hofwirtschaft - Einkaufen im Dispo-Rahmen (Kern, "Pruef-Fenster").
-- Das Spiel prueft vor jedem Kauf "Preis <= Konto". Dieser Dienst erhoeht den gelesenen Kontostand NUR waehrend einer
-- solchen Pruefung um den freien Dispo - Anzeige, HUD, fremde Mods und die Buchung sehen immer das echte Konto.
--   HW.dispo.setProvider("bank", function(farmId) return euro end)   SC  Kaufkraft aus dem Dispo (0 = nichts)
--   HW.dispo.extra(farmId)            SC  freie Kaufkraft (0 bei abgeschaltetem Modul, ohne Anbieter, offenem Vorschuss)
--   HW.dispo.mit(farmId, fn, ...)     SC  fn mit offenem Pruef-Fenster ausfuehren (immer wieder geschlossen)
--   HW.dispo.pruefe(farmId, preis)    SC  { art = "konto"|"dispo"|"zuwenig", konto, preis, dispo } ohne Nebenwirkung
--   HW.dispo.install()                SC  Haken setzen (HW.vehicles.install ruft das)
-- Gilt fuer Fahrzeuge, Geraete, Handwerkzeug, Gebaeude, Umbau und Reparatur, Einkaufsstationen und Helferlohn.
-- NICHT fuer Land, Landschaftsbau, Zaeune, Baeume, Tiere, Ueberweisungen und Tilgungen.
-- Anzahlungen einer Finanzierung brauchen echtes Geld: solange ein Vorschuss offen ist, gibt es keinen Dispo.
-- UNGETESTET im Spiel.

HW.dispo = { tiefe = 0, hof = nil, provider = nil, providerId = nil, installed = false, gesetzt = 0 }

local D = HW.dispo
local unpackFn = unpack or table.unpack

local function pack(...)
    return { n = select("#", ...), ... }
end

function D.setProvider(modulId, fn)
    if type(fn) ~= "function" then return false end
    D.providerId, D.provider = modulId, fn
    return true
end

-- echtes Konto, nie erweitert
function D.konto(farmId)
    local farm = g_farmManager ~= nil and g_farmManager:getFarmById(farmId) or nil
    return farm ~= nil and tonumber(farm.money) or 0
end

function D.extra(farmId)
    if type(farmId) ~= "number" or D.provider == nil or HW.state() ~= "normal" then return 0 end
    if HW.modules[D.providerId] ~= nil and not HW.isModuleOn(D.providerId) then return 0 end
    if not HW.vehicles.isRealFarm(farmId) then return 0 end
    if HW.vehicles.vorschussOffen ~= nil and HW.vehicles.vorschussOffen(farmId) then return 0 end
    local ok, wert = pcall(D.provider, farmId)
    if not ok then
        HW.warnOnce("dispoprovider", "Dispo: Anbieter wirft: " .. tostring(wert))
        return 0
    end
    if type(wert) ~= "number" or wert ~= wert or wert <= 0 or wert == math.huge then return 0 end
    return math.floor(wert)
end

-- Fenster auf, fn ausfuehren, Fenster zu - auch wenn fn wirft. farmId = nil: kein Fenster.
function D.mit(farmId, fn, ...)
    if type(farmId) ~= "number" then return fn(...) end
    local tiefe, hof = D.tiefe, D.hof
    D.tiefe, D.hof = tiefe + 1, farmId
    local res = pack(pcall(fn, ...))
    D.tiefe, D.hof = tiefe, hof
    if not res[1] then error(res[2], 0) end
    return unpackFn(res, 2, res.n)
end

function D.pruefe(farmId, preis)
    local konto, p = D.konto(farmId), tonumber(preis) or 0
    local res = { konto = konto, preis = p, dispo = math.max(0, p - math.max(konto, 0)) }
    if p <= konto then res.art = "konto"
    elseif p <= konto + D.extra(farmId) then res.art = "dispo"
    else res.art = "zuwenig" end
    return res
end

-- wuerde die Pruefung des Spiels ohne Fenster scheitern, mit Fenster aber durchgehen?
local function noetig(farmId, preis)
    return type(farmId) == "number" and type(preis) == "number" and D.pruefe(farmId, preis).art == "dispo"
end

local function eigenerHof()
    return HW.net ~= nil and HW.net.ownFarmId() or nil
end

-- Hof des Spielers hinter einer Verbindung (wie BuyVehicleEvent.run des Spiels)
local function hofDerVerbindung(connection)
    local farmId = nil
    pcall(function()
        local userId = g_currentMission.userManager:getUserIdByConnection(connection)
        farmId = g_farmManager:getFarmByUserId(userId).farmId
    end)
    return farmId
end

local function vomClient(connection)
    return connection ~= nil and not (type(connection.getIsServer) == "function" and connection:getIsServer())
end

-- ------------------------------------------------------------------ Kontostand lesen (nur im Fenster erhoeht)
-- schlank und ohne Fehlerquelle: diese Funktionen laufen sehr haeufig
local function moneyHook(orig, mission, farmId, ...)
    local geld = orig(mission, farmId, ...)
    if D.tiefe == 0 or type(geld) ~= "number" then return geld end
    local f = farmId
    if f == nil and g_localPlayer ~= nil then f = g_localPlayer.farmId end
    if f == nil then f = eigenerHof() end
    if f == nil or f ~= D.hof then return geld end
    return geld + D.extra(f)
end

local function balanceHook(orig, farm, ...)
    local geld = orig(farm, ...)
    if D.tiefe == 0 or type(geld) ~= "number" or type(farm) ~= "table" or farm.farmId ~= D.hof then return geld end
    return geld + D.extra(farm.farmId)
end

-- ------------------------------------------------------------------ Server: Kauf-Ereignisse
-- Ereignis mit lesbarem Preis: Fenster nur, wenn es ohne Dispo knapp nicht reicht
local function kaufHook(feld, preisVon, name)
    return function(orig, event, connection, ...)
        local data = type(event) == "table" and event[feld] or nil
        if not HW.isServer() or not vomClient(connection) then return orig(event, connection, ...) end
        if type(data) ~= "table" then
            HW.warnOnce("dispofeld:" .. feld, "Dispo: Kauf-Ereignis ohne Feld " .. feld .. " (" .. name .. ") - dort gilt nur das echte Geld")
            return orig(event, connection, ...)
        end
        local farmId = hofDerVerbindung(connection)
        if farmId == nil or (data.ownerFarmId ~= nil and data.ownerFarmId ~= farmId) then return orig(event, connection, ...) end
        local ok, preis = pcall(preisVon, data)
        if not ok or not noetig(farmId, tonumber(preis)) then return orig(event, connection, ...) end
        HW.log("core", string.format("Kauf im Dispo (%s): Hof %d, Preis %d, Konto %d", name, farmId, preis, D.konto(farmId)))
        return D.mit(farmId, orig, event, connection, ...)
    end
end

local function hofEreignis(hofVon)
    return function(orig, event, connection, ...)
        if not HW.isServer() or not vomClient(connection) then return orig(event, connection, ...) end
        local farmId = hofDerVerbindung(connection)
        local ok, ziel = pcall(hofVon, event, farmId)
        if not ok or ziel == nil or ziel ~= farmId then return orig(event, connection, ...) end
        return D.mit(farmId, orig, event, connection, ...)
    end
end

local configHook = hofEreignis(function(event) return event.vehicle:getOwnerFarmId() end)

local existingPlaceableHook = hofEreignis(function(event, farmId)
    -- mit Land im Preis bleibt es beim echten Geld
    if type(event.placeable) ~= "table" or event.placeable.buysFarmland then return nil end
    return farmId
end)

-- Einkaufsstation (Saatgut, Duenger, Diesel ...): liefert nur, solange das Konto ueber 0 ist
local function stationHook(orig, station, fillableObject, ...)
    local farmId = nil
    pcall(function()
        if type(fillableObject.getActiveFarm) == "function" then farmId = fillableObject:getActiveFarm() end
        if farmId == nil and type(fillableObject.getOwnerFarmId) == "function" then farmId = fillableObject:getOwnerFarmId() end
    end)
    if farmId == nil or D.konto(farmId) > 0 then return orig(station, fillableObject, ...) end
    return D.mit(farmId, orig, station, fillableObject, ...)
end

-- Helfer: das Spiel stoppt ihn, sobald Konto - offener Lohn < 0 (laeuft jedes Bild - nur bei knappem Konto oeffnen)
local function jobHook(orig, job, dt, ...)
    local farmId = type(job) == "table" and job.startedFarmId or nil
    if farmId == nil or D.konto(farmId) - (tonumber(job.pendingCost) or 0) > 2000 then return orig(job, dt, ...) end
    return D.mit(farmId, orig, job, dt, ...)
end

-- ------------------------------------------------------------------ Client: Fenster vor dem Kauf im Dispo
-- Kauffenster (Kaufen und Leasen): reicht nur der Dispo, fragt ein Fenster "davon ... Dispo"; erst nach Ja prueft das Spiel
local function frageHook(preisFeld)
    return function(orig, screen, ...)
        local farmId = eigenerHof()
        local preis = type(screen) == "table" and tonumber(screen[preisFeld]) or nil
        if preisFeld == "initialLeasingCosts" and (screen.vehicle ~= nil or (screen.storeItem ~= nil and screen.storeItem.allowLeasing == false)) then
            preis = nil
        end
        if farmId == nil or preis == nil then return orig(screen, ...) end
        local a = D.pruefe(farmId, preis)
        if a.art ~= "dispo" then return orig(screen, ...) end
        local rest = pack(...)
        -- Liefergebuehr (FS25_storeDeliveries) geht zusaetzlich ab und vergroessert das Minus
        local liefer = 0
        if screen.storeItem == nil or screen.storeItem.species == nil or type(StoreSpecies) ~= "table"
            or screen.storeItem.species == StoreSpecies.VEHICLE then liefer = HW.shop.lieferGebuehr(preis) end
        local minus = HW.menu.geld(a.preis + liefer - a.konto)
        local text
        if liefer > 0 then
            text = HW.menu.text("hw_core_dispo_frage_liefer", HW.menu.geld(a.konto), HW.menu.geld(a.preis), HW.menu.geld(liefer), minus)
        else
            text = HW.menu.text("hw_core_dispo_frage", HW.menu.geld(a.konto), HW.menu.geld(a.preis), minus)
        end
        YesNoDialog.show(function(yes)
            if yes then D.mit(farmId, orig, screen, unpackFn(rest, 1, rest.n)) end
        end, nil, text, HW.menu.text("hw_core_dispo_titel"))
    end
end

-- stille Fenster (die Stelle hat schon ein eigenes Ja/Nein oder ist eine Anzeige "Platz moeglich")
local function still(orig, self, ...)
    local farmId = eigenerHof()
    if farmId == nil then return orig(self, ...) end
    return D.mit(farmId, orig, self, ...)
end

-- ShopController.canBeBought(storeItem, price): Objekte, Handwerkzeuge, Fahrzeuge ohne Kauffenster
local function canBeBoughtHook(orig, controller, storeItem, price, ...)
    local farmId = eigenerHof()
    if not noetig(farmId, tonumber(price)) then return orig(controller, storeItem, price, ...) end
    return D.mit(farmId, orig, controller, storeItem, price, ...)
end

-- ------------------------------------------------------------------ Installation
local fehlend = {}

local function haken(klasse, name, fn, label, opts)
    if type(klasse) ~= "table" or type(klasse[name]) ~= "function" then
        fehlend[#fehlend + 1] = label
        return false
    end
    opts = opts or {}
    opts.label = label
    local ok = HW.hooks.wrap(klasse, name, "dispo", fn, opts)
    if ok then D.gesetzt = D.gesetzt + 1 end
    return ok
end

local function hakenGeld()
    local klasse = nil
    if type(Mission00) == "table" and rawget(Mission00, "getMoney") ~= nil then klasse = Mission00
    elseif type(FSBaseMission) == "table" and type(FSBaseMission.getMoney) == "function" then klasse = FSBaseMission
    elseif type(g_currentMission) == "table" and type(g_currentMission.getMoney) == "function" then klasse = g_currentMission end
    haken(klasse, "getMoney", moneyHook, "FSBaseMission.getMoney", { lean = true })
    haken(Farm, "getBalance", balanceHook, "Farm.getBalance", { lean = true })
end

function D.install()
    if D.installed then return true end
    D.installed = true
    D.gesetzt, fehlend = 0, {}
    hakenGeld()
    if HW.isServer() then
        haken(BuyVehicleEvent, "run", kaufHook("vehicleBuyData", function(d) return d.price end, "Fahrzeug"), "BuyVehicleEvent.run")
        haken(BuyHandToolEvent, "run", kaufHook("handToolBuyData", function(d) return d.price end, "Handwerkzeug"), "BuyHandToolEvent.run")
        haken(BuyPlaceableEvent, "run", kaufHook("placeableBuyData", function(d) return d.price + (tonumber(d.displacementCosts) or 0) end,
            "Gebaeude"), "BuyPlaceableEvent.run")
        haken(ChangeVehicleConfigEvent, "run", configHook, "ChangeVehicleConfigEvent.run")
        haken(BuyExistingPlaceableEvent, "run", existingPlaceableHook, "BuyExistingPlaceableEvent.run")
        haken(BuyingStation, "addFillLevelToFillableObject", stationHook, "BuyingStation.addFillLevelToFillableObject")
        haken(AIJob, "updateCost", jobHook, "AIJob.updateCost")
    end
    if g_dedicatedServer == nil then
        haken(ShopConfigScreen, "onClickBuy", frageHook("totalPrice"), "ShopConfigScreen.onClickBuy")
        haken(ShopConfigScreen, "onClickLease", frageHook("initialLeasingCosts"), "ShopConfigScreen.onClickLease")
        haken(ShopConfigScreen, "onCallback", still, "ShopConfigScreen.onCallback")
        haken(ShopController, "canBeBought", canBeBoughtHook, "ShopController.canBeBought")
        haken(ConstructionBrushPlaceable, "verifyPlacement", still, "ConstructionBrushPlaceable.verifyPlacement")
        haken(WorkshopScreen, "onYesNoRepairDialog", still, "WorkshopScreen.onYesNoRepairDialog")
        haken(WorkshopScreen, "onYesNoRepaintDialog", still, "WorkshopScreen.onYesNoRepaintDialog")
        haken(RefillDialog, "onBuyYesNo", still, "RefillDialog.onBuyYesNo")
        haken(PlaceablePalletBuyingStation, "shopCallback", still, "PlaceablePalletBuyingStation.shopCallback")
    end
    HW.log("core", string.format("Dispo-Haken: %d gesetzt%s", D.gesetzt,
        #fehlend > 0 and (", ohne " .. table.concat(fehlend, ", ")) or ""))
    return true
end
