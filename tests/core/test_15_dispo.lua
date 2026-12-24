-- Einkaufen im Dispo-Rahmen: Kontostand nur waehrend der Pruefungen erhoeht, alle Stellen, Grenzen, Client-Fenster
local P, rahmen

-- Die Spielfunktionen, wie sie pruefen (Vorlage Dekompilat/entwurf-dispo-einkauf)
local function spielAttrappe()
    function FSBaseMission:getMoney(farmId)
        farmId = farmId or g_currentMission.ownFarmId
        local farm = g_farmManager:getFarmById(farmId)
        return farm ~= nil and farm.money or 0
    end
    g_currentMission.getMoney = function(self, farmId) return FSBaseMission.getMoney(self, farmId) end
    function Farm:getBalance() return self.money end
    function g_farmManager:getFarmByUserId(uid) return self:getFarmById(uid) end
    g_storeManager.items = {}
    local function ereignis(name, feld, preis)
        local k = {}
        function k.new(data) return setmetatable({ [feld] = data }, { __index = k }) end
        function k:run(connection)
            local d = self[feld]
            if g_currentMission:getMoney(connection.farmId) >= preis(d) then
                d.ok = true
                g_currentMission:addMoney(-preis(d), connection.farmId, MoneyType.OTHER)
            end
        end
        _G[name] = k
    end
    ereignis("BuyVehicleEvent", "vehicleBuyData", function(d) return d.price end)
    ereignis("BuyHandToolEvent", "handToolBuyData", function(d) return d.price end)
    ereignis("BuyPlaceableEvent", "placeableBuyData", function(d) return d.price + d.displacementCosts end)
    ChangeVehicleConfigEvent = {}
    function ChangeVehicleConfigEvent:run(connection)
        local farmId = self.vehicle:getOwnerFarmId()
        self.ok = g_currentMission:getMoney(farmId) >= self.preis
    end
    BuyExistingPlaceableEvent = {}
    function BuyExistingPlaceableEvent:run(connection) self.ok = g_currentMission:getMoney(connection.farmId) >= 25000 end
    BuyingStation = {}
    function BuyingStation:addFillLevelToFillableObject(obj)
        if g_currentMission:getMoney(obj:getActiveFarm()) > 0 then self.geliefert = (self.geliefert or 0) + 1 end
    end
    AIJob = {}
    function AIJob:updateCost(dt)
        self.pendingCost = self.pendingCost + dt
        local farm = g_farmManager:getFarmById(self.startedFarmId)
        if farm:getBalance() - self.pendingCost < 0 then self.gestoppt = true end
    end
    -- Spieler-PC
    ShopConfigScreen.onClickBuy = function(self) self.gekauft = g_currentMission:getMoney() >= self.totalPrice end
    ShopConfigScreen.onClickLease = function(self) self.geleast = g_currentMission:getMoney() >= self.initialLeasingCosts end
    ShopConfigScreen.onCallback = function(self) self.ruf = g_currentMission:getMoney() end
    ShopController = { canBeBought = function(self, item, price) return price <= g_currentMission:getMoney() end }
    ConstructionBrushPlaceable = { verifyPlacement = function(self) return g_currentMission:getMoney() >= 25000, "meldung" end }
    WorkshopScreen = { onYesNoRepairDialog = function(self, yes) self.ok = g_currentMission:getMoney() >= 25000 end,
        onYesNoRepaintDialog = function(self, yes) self.ok = g_currentMission:getMoney() >= 25000 end }
    RefillDialog = { onBuyYesNo = function(self) self.ok = g_currentMission:getMoney() >= 25000 end }
    PlaceablePalletBuyingStation = { shopCallback = function(self) self.ok = g_currentMission:getMoney() >= 25000 end }
end

local function setup(o)
    o = o or {}
    o.afterCore = function() P = Stub.probeModule(); HW.registerModule(P) end
    reloadMod(o)
    if HW.dispo == nil then loadFileFn(MOD_ROOT .. "scripts/core/HWDispo.lua") end
    spielAttrappe()
    Stub.start()
    local f = io.open(MOD_ROOT .. "dist/final/texte-kern-kauf.xml", "r")
    if f ~= nil then
        local block = string.match(f:read("*a"), '<texts lang="de">(.-)</texts>') or ""
        f:close()
        for name, text in string.gmatch(block, '<text name="([^"]+)" text="([^"]*)"') do
            g_i18n.texts.FS25_Hofwirtschaft[name] = (string.gsub(text, "&#10;", "\n"))
        end
    end
    rahmen = { [1] = 20000, [2] = 0 }
    HW.dispo.setProvider("probe", function(farmId) return rahmen[farmId] or 0 end)
    g_farmManager:getFarmById(1).money, g_farmManager:getFarmById(2).money = 10000, 10000
end
local function geld(farmId) return g_farmManager:getFarmById(farmId).money end
local function kauf(klasse, feld, data, conn) klasse.new(data):run(conn) return data.ok == true end

setup()
T.ok(HW.dispo.installed and HW.dispo.gesetzt > 0, "Haken gesetzt")
T.eq(HW.dispo.extra(1), 20000, "freie Kaufkraft des Hofs"); T.eq(HW.dispo.extra(2), 0, "Hof 2 ohne Rahmen")
T.eq(HW.dispo.pruefe(1, 8000).art, "konto", "Konto reicht"); T.eq(HW.dispo.pruefe(1, 25000).art, "dispo", "mit Dispo")
T.eq(HW.dispo.pruefe(1, 25000).dispo, 15000, "davon Dispo"); T.eq(HW.dispo.pruefe(1, 31000).art, "zuwenig", "reicht auch so nicht")
T.eq(g_currentMission:getMoney(1), 10000, "ausserhalb: echter Kontostand"); T.eq(g_farmManager:getFarmById(1):getBalance(), 10000, "auch getBalance")

local c1, c2 = Stub.newConnection(1), Stub.newConnection(2)
c1.userId, c2.userId = 1, 2
T.ok(kauf(BuyVehicleEvent, "vehicleBuyData", { price = 25000, ownerFarmId = 1 }, c1), "Fahrzeug fuer 25000 bei 10000 Konto: geht")
T.eq(geld(1), -15000, "das Konto steht echt im Minus")
T.eq(g_currentMission:getMoney(1), -15000, "Anzeige zeigt den echten Stand"); T.eq(HW.dispo.tiefe, 0, "Fenster zu")
T.ok(not kauf(BuyVehicleEvent, "vehicleBuyData", { price = 6000, ownerFarmId = 1 }, c1), "jenseits des Rahmens: abgelehnt")
T.ok(kauf(BuyVehicleEvent, "vehicleBuyData", { price = 5000, ownerFarmId = 1 }, c1), "genau bis zum Rahmen: geht")
T.eq(geld(1), -20000, "Rahmen ausgeschoepft")
T.ok(not kauf(BuyVehicleEvent, "vehicleBuyData", { price = 25000, ownerFarmId = 2 }, c2), "Hof 2 ohne Rahmen")
T.eq(geld(2), 10000, "nichts gebucht")
T.ok(not kauf(BuyVehicleEvent, "vehicleBuyData", { price = 25000, ownerFarmId = 1 }, c2), "fremder Hof in den Daten: kein Dispo")

g_farmManager:getFarmById(1).money = 10000
T.ok(kauf(BuyHandToolEvent, "handToolBuyData", { price = 12000, ownerFarmId = 1 }, c1), "Handwerkzeug")
g_farmManager:getFarmById(1).money = 10000
T.ok(kauf(BuyPlaceableEvent, "placeableBuyData", { price = 25000, displacementCosts = 4000, ownerFarmId = 1 }, c1), "Gebaeude mit Erdarbeiten")
g_farmManager:getFarmById(1).money = 10000
local umbau = { vehicle = Stub.vehicle(1, "x", 1), preis = 25000 }
ChangeVehicleConfigEvent.run(umbau, c1); T.ok(umbau.ok, "Umbau in der Werkstatt")
umbau = { vehicle = Stub.vehicle(2, "x", 1), preis = 25000 }
ChangeVehicleConfigEvent.run(umbau, c1); T.ok(not umbau.ok, "Fahrzeug eines anderen Hofs: kein Dispo")
local karte = { placeable = {} }
BuyExistingPlaceableEvent.run(karte, c1); T.ok(karte.ok, "Gebaeude der Karte")
karte = { placeable = { buysFarmland = true } }
BuyExistingPlaceableEvent.run(karte, c1); T.ok(not karte.ok, "mit Land: nur echtes Geld")

local obj = { getActiveFarm = function() return 1 end }
local station = setmetatable({}, { __index = BuyingStation })
g_farmManager:getFarmById(1).money = -5000
station:addFillLevelToFillableObject(obj)
T.eq(station.geliefert, 1, "Einkaufsstation liefert im Dispo")
g_farmManager:getFarmById(1).money = -20000
station:addFillLevelToFillableObject(obj)
T.eq(station.geliefert, 1, "am Ende des Rahmens nicht mehr")

local job = setmetatable({ pendingCost = 0, startedFarmId = 1 }, { __index = AIJob })
g_farmManager:getFarmById(1).money = -5000
job:updateCost(100)
T.ok(not job.gestoppt, "Helfer arbeitet im Dispo weiter")
g_farmManager:getFarmById(1).money = -25000
job:updateCost(100)
T.ok(job.gestoppt, "jenseits des Rahmens stoppt er")

-- kein Rahmen: Anbieter wirft oder liefert Unsinn, Modul aus, Zustand nicht normal
g_farmManager:getFarmById(1).money = 10000
rahmen[1] = 0 / 0
T.eq(HW.dispo.extra(1), 0, "nan zaehlt nicht")
rahmen[1] = -5
T.eq(HW.dispo.extra(1), 0, "negativ zaehlt nicht")
HW.dispo.setProvider("probe", function() error("wirft") end)
T.eq(HW.dispo.extra(1), 0, "werfender Anbieter: 0"); T.ok(T.logHas("Dispo: Anbieter wirft"), "mit Warnung")
rahmen[1] = 20000
HW.dispo.setProvider("probe", function(f) return rahmen[f] or 0 end)
T.eq(HW.dispo.extra(14), 0, "kein echter Hof")
HW.moduleStatus.probe = "aus"
T.eq(HW.dispo.extra(1), 0, "Modul abgeschaltet: 0")
HW.moduleStatus.probe = "an"
-- Fehler im Original: das Fenster schliesst trotzdem, der Fehler bleibt
local ok = pcall(HW.dispo.mit, 1, function() error("x") end)
T.ok(not ok and HW.dispo.tiefe == 0, "Fenster nach Fehler zu")
T.eq(HW.dispo.mit(1, function() return g_currentMission:getMoney(2) end), 10000, "Fenster von Hof 1 erweitert Hof 2 nicht")
T.eq(HW.dispo.mit(1, function() return g_currentMission:getMoney(1) end), 30000, "nur Hof 1")

-- offener Vorschuss: Anzahlung nur aus echtem Geld, kein Dispo daneben
HW.money.registerKind("probe_vorschuss", { stat = "other" })
HW.vehicles.vorschuss.liste[1] = { farmId = 1, betrag = 1, art = "probe_vorschuss", preis = 1, rest = 1000 }
T.eq(HW.dispo.extra(1), 0, "offener Vorschuss: kein Dispo")
HW.vehicles.vorschuss.liste[1] = nil

-- ------------------------------------------------------------------ Spieler-PC
setup({ server = false, dedicated = false })
local screen = setmetatable({ totalPrice = 25000, initialLeasingCosts = 12000, storeItem = { allowLeasing = true } }, { __index = ShopConfigScreen })
Stub.dialog = nil
screen:onClickBuy()
T.ok(Stub.dialog ~= nil and screen.gekauft == nil, "zuerst das Fenster 'Kauf im Dispo'")
T.ok(string.find(Stub.dialog.text, "Danach ist dein Konto 15000 EUR im Minus", 1, true) ~= nil, "Minus nach dem Kauf: " .. Stub.dialog.text)
T.ok(string.find(Stub.dialog.text, "10000 EUR", 1, true) ~= nil and string.find(Stub.dialog.text, "25000 EUR", 1, true) ~= nil, "Konto und Preis")
Stub.dialog.cb(false)
T.eq(screen.gekauft, nil, "Nein: kein Kauf")
screen:onClickBuy(); Stub.dialog.cb(true)
T.eq(screen.gekauft, true, "Ja: die Pruefung des Spiels sieht Konto plus Dispo")
T.eq(g_currentMission:getMoney(), 10000, "danach wieder echt")
Stub.dialog = nil
screen:onClickLease()
T.ok(Stub.dialog ~= nil, "Leasing-Anzahlung im Dispo: Fenster"); Stub.dialog.cb(true); T.eq(screen.geleast, true, "Ja: Leasing geht")
screen.totalPrice = 8000; Stub.dialog = nil
screen:onClickBuy()
T.ok(Stub.dialog == nil and screen.gekauft == true, "Konto reicht: kein Fenster")
screen.totalPrice = 40000; Stub.dialog = nil
screen:onClickBuy()
T.ok(Stub.dialog == nil and screen.gekauft == false, "reicht auch mit Dispo nicht: Meldung des Spiels")
screen:onCallback()
T.eq(screen.ruf, 30000, "Kauf nach dem Ja sieht den Rahmen")
T.ok(ShopController.canBeBought({}, nil, 25000), "Objekte und Handwerkzeug im Laden")
local frei, text = ConstructionBrushPlaceable.verifyPlacement({})
T.ok(frei and text == "meldung", "Bau-Modus: beide Rueckgabewerte")
for _, k in ipairs({ { WorkshopScreen, "onYesNoRepairDialog" }, { WorkshopScreen, "onYesNoRepaintDialog" }, { RefillDialog, "onBuyYesNo" },
    { PlaceablePalletBuyingStation, "shopCallback" } }) do
    local s = {}
    k[1][k[2]](s, true)
    T.ok(s.ok, k[2] .. " im Dispo")
end
