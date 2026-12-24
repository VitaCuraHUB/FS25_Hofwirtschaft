-- Mehrere Spieler: geloeschter Hof mit offenem Vorschuss; Verkauf durch Spieler ohne Verkaufsrecht.
local P
local XML = "data/vehicles/test/traktor.xml"
local ANDERS = "data/vehicles/test/anderer.xml"
local vertraege, abbrueche, gekauft, laden

-- Kauf-Ereignis und Kaufdaten wie im Spiel: run prueft das Geld, buy laedt, onBought bucht
local function spielAttrappe()
    BuyVehicleEvent = { STATE_SUCCESS = 0, STATE_NOT_ENOUGH_MONEY = 4, className = "BuyVehicleEvent" }
    local mt = { __index = BuyVehicleEvent }
    function BuyVehicleEvent.new(data) return setmetatable({ vehicleBuyData = data }, mt) end
    function BuyVehicleEvent.newServerToClient(state, data) return setmetatable({ state = state, vehicleBuyData = data }, mt) end
    function BuyVehicleEvent:writeStream() end
    function BuyVehicleEvent:run(connection)
        local farm = g_farmManager:getFarmById(connection.farmId)
        if farm.money < self.vehicleBuyData.price then
            connection:sendEvent(BuyVehicleEvent.newServerToClient(BuyVehicleEvent.STATE_NOT_ENOUGH_MONEY, self.vehicleBuyData))
            return
        end
        self.vehicleBuyData:buy()
    end
    function BuyVehicleData:buy() laden[#laden + 1] = self end
    g_storeManager.items[XML] = { xmlFilename = XML, price = 100000, name = "Testtraktor", species = "vehicle" }
    g_storeManager.items[ANDERS] = { xmlFilename = ANDERS, price = 30000, name = "Anderer", species = "vehicle" }
end

local function setup(o)
    o = o or {}
    o.afterCore = function()
        P = Stub.probeModule()
        HW.registerModule(P)
        HW.money.registerKind("bank_fz_auszahlung", { eigen = true, stat = "hwBankFzAuszahlung", tax = "neutral", bonitaet = false,
            textKey = "hw_bank_fin_auszahlung" })
        HW.vehicles.onBought(function(farmId, vehicle, preis) gekauft[#gekauft + 1] = { farmId = farmId, preis = preis } end)
    end
    vertraege, abbrueche, gekauft, laden = {}, {}, {}, {}
    reloadMod(o)
    spielAttrappe()
    Stub.start()
end

local function geld(farmId) return g_farmManager:getFarmById(farmId).money end
local function verbindung(farmId) return Stub.newConnection(farmId) end

-- wie BankFinanz.antragIntern nach dem Umbau: Preis vom Server, Kredit = Preis - Anzahlung, Gutschrift
local function antrag(farmId, conn, opts)
    opts = opts or {}
    local preis, item = HW.vehicles.priceOf(opts.xml or XML, {}, true, opts.angebot)
    local anz = opts.anzahlung or 20000
    local p, warum = HW.vehicles.vorschussOeffnen({ farmId = farmId, betrag = preis - anz, art = "bank_fz_auszahlung", item = item,
        preis = preis, saleId = opts.angebot ~= nil and opts.angebot.id or nil, conn = conn, nr = opts.nr or 1,
        onKauf = opts.onKauf or function(p, data, vehicles) vertraege[#vertraege + 1] = { farmId = p.farmId, preis = p.preis, n = #vehicles } end,
        onAbbruch = function(_, grund) abbrueche[#abbrueche + 1] = grund end })
    return p, warum
end

-- der Spieler-PC schickt den normalen Kauf des Kauffensters
local function kaufe(conn, farmId, opts)
    opts = opts or {}
    local data = BuyVehicleData.new()
    data.storeItem = g_storeManager.items[opts.xml or XML]
    data.price = opts.preis or (opts.angebot ~= nil and opts.angebot.price or data.storeItem.price)
    data.ownerFarmId = farmId
    data.saleItem = opts.angebot
    BuyVehicleEvent.new(data):run(conn)
    return data
end

-- das Fahrzeug ist geladen (oder nicht): das Spiel bucht nur bei Erfolg
local function fertig(data, ok)
    local v = { configFileName = data.storeItem.xmlFilename, ownerFarmId = data.ownerFarmId, uniqueId = "kauf" .. #laden }
    if ok then g_currentMission:addMoney(-data.price, data.ownerFarmId, MoneyType.SHOP_VEHICLE_BUY) end
    data:onBought(ok and { v } or {}, ok and VehicleLoadingState.OK or VehicleLoadingState.ERROR, {})
end


-- ------------------------------------------------------------------ Hof geloescht, solange ein finanzierter Kauf offen ist
setup()
local c2 = verbindung(1)
T.ok(antrag(1, c2) ~= nil, "Vorschuss offen")
HW.onFarmDeleted(1)
T.ok(not HW.vehicles.vorschussOffen(1), "mit dem Hof ist auch der offene Vorschuss weg")
local vorher = geld(1)          -- die Hofnummer ist sofort neu vergeben (Attrappe: derselbe Eintrag)
HW.vehicles.update(200000)
T.eq(geld(1), vorher, "der neue Hof mit derselben Nummer bekommt keine alte Rueckbuchung")

-- ------------------------------------------------------------------ Verkaufspruefer: nur wer verkaufen darf, erfaehrt Zahlen
setup()
local gefragt = 0
HW.vehicles.setSellCheck("probe", function() gefragt = gefragt + 1 return false, "hw_bank_fin_verkauf_nein", { geld = 1 }, { geld = 1 }, { geld = 1 } end)
local v = Stub.vehicle(1, XML, 100000)
local darf = true
g_currentMission.getHasPlayerPermission = function() return darf end
local function hinweise(c)
    local n = 0
    for _, pk in ipairs(c.sent) do if pk.className == "HWNoticeEvent" then n = n + 1 end end
    return n
end
local c3 = verbindung(1)
SellVehicleEvent.new(v, 100):run(c3)
T.eq(gefragt, 1, "mit Verkaufsrecht wird der Pruefer gefragt")
T.eq(hinweise(c3), 1, "und der Spieler bekommt die Meldung")
darf = false
local c4 = verbindung(2)
SellVehicleEvent.new(v, 100):run(c4)
T.eq(gefragt, 1, "ohne Verkaufsrecht: kein Pruefer")
T.eq(hinweise(c4), 0, "und keine Zahlen eines fremden Hofs")
