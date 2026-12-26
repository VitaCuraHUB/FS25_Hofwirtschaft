-- HW.vehicles: Kauf abgeschlossen, Verkauf mit Erloes, was NICHT gemeldet wird; Leihfahrzeug-Schutz
local P, bought, sold
local function setup(o)
    o = o or {}
    bought, sold = {}, {}
    o.afterCore = function()
        P = Stub.probeModule()
        HW.registerModule(P)
        HW.vehicles.onBought(function(farmId, vehicle, preis) bought[#bought + 1] = { farmId = farmId, vehicle = vehicle, preis = preis } end)
        HW.vehicles.onSold(function(farmId, vehicle, erloes) sold[#sold + 1] = { farmId = farmId, vehicle = vehicle, erloes = erloes } end)
    end
    reloadMod(o)
    Stub.start()
end

setup()
T.ok(HW.vehicles.hooked, "Andockstellen gesetzt (Server)")
local v = Stub.buy(1, 42500)
T.eq(#bought, 1, "Kauf abgeschlossen wird einmal gemeldet")
T.eq(bought[1].farmId, 1, "Hof"); T.eq(bought[1].preis, 42500, "gezahlter Preis"); T.eq(bought[1].vehicle, v, "Fahrzeug")
T.eq(T.count(Stub.log, "onBought orig"), 1, "Original laeuft genau einmal")

Stub.buy(1, 30000, { failed = true })
T.eq(#bought, 1, "gescheitertes Laden: nichts gemeldet")
Stub.buy(1, 30000, { lease = true })
T.eq(#bought, 1, "Leasing: nichts gemeldet")
Stub.buy(0, 30000)
T.eq(#bought, 1, "Hof 0 (Shop-Vorschau): nichts gemeldet")
Stub.buy(14, 30000)
T.eq(#bought, 1, "Zuschauer-Hof: nichts gemeldet")
g_farmManager.farmIdToFarm[2].money = 500000
Stub.buy(2, 90000, { count = 3 })
T.eq(#bought, 4, "Kauf mit drei Fahrzeugen: drei Meldungen")
T.eq(bought[2].preis, 30000, "Preis gleichmaessig aufgeteilt")
-- BigBags und Paletten kommen im Laden als Sammelartikel: Zukauf, kein Fahrzeug
do
    local data, n, zu = BuyVehicleData.new(), #bought, {}
    data.price, data.ownerFarmId = 2160, 2
    HW.vehicles.onZukauf(function(farmId, preis) zu[#zu + 1] = { farmId, preis } end)
    data:onBought({ { configFileName = "data/objects/bigBagPallet/seeds/multiPurchaseBigBagPallet_seeds.xml", typeName = "multipleItemPurchase", spec_multipleItemPurchase = {} } },
        VehicleLoadingState.OK, {})
    T.eq(#bought, n, "Sammelartikel ist kein Fahrzeugkauf")
    T.ok(#zu == 1 and zu[1][1] == 2 and zu[1][2] == 2160, "Sammelartikel zaehlt als Zukauf")
end
-- die Finanzart des Ladens kommt bei den Zuhoerern an (ohne Ladeneintrag: nil)
do
    local art = {}
    HW.vehicles.onZukauf(function(_, _, _, finanzart) art[#art + 1] = tostring(finanzart) end)
    local data = BuyVehicleData.new()
    data.price, data.ownerFarmId = 1536, 2
    local ballen = { { configFileName = "x.xml", typeName = "multipleItemPurchase" } }
    data.storeItem = { financeCategory = "PURCHASE_BALES" }
    data:onBought(ballen, VehicleLoadingState.OK, {})
    data.storeItem = nil
    data:onBought(ballen, VehicleLoadingState.OK, {})
    T.eq(table.concat(art, ","), "PURCHASE_BALES,nil", "Finanzart weitergereicht")
    T.eq(HW.vehicles.finanzStatistik("PURCHASE_BALES"), "purchaseBales", "Statistik dazu")
end
-- Maschinen, die nur "Pallet" im Typ- oder Mod-Namen haben, sind keine Paletten
for typ, soll in pairs({ pallet = true, bigBag = true, treeSaplingPallet = true, multipleItemPurchase = true, attachableCombinePalletFiller = false,
    ["FS25_TelehandlerPalletFork.dynamicMountAttacherForks"] = false, ["FS25_X.pallet"] = true, tractor = false }) do
    T.eq(HW.vehicles.istPalette({ typeName = typ }), soll, "Palette oder Maschine: " .. typ)
end
-- Buendel mit Listenpreisen (Tieflader 106.000 und Zugkopf 0): der Zugkopf darf nicht die Haelfte bekommen
do
    local data = BuyVehicleData.new()
    data.price, data.ownerFarmId = 106000, 2
    local n = #bought
    data:onBought({ { configFileName = "a.xml", getPrice = function() return 0 end }, { configFileName = "b.xml", getPrice = function() return 106000 end } }, VehicleLoadingState.OK, {})
    T.eq(#bought, n + 2, "Buendel: zwei Meldungen"); T.eq(bought[n + 1].preis, 0, "Teil ohne Preis: 0"); T.eq(bought[n + 2].preis, 106000, "der Rest auf dem teuren Teil")
    while #bought > n do table.remove(bought) end
end

-- Verkauf: Erloes aus der Buchung waehrend des Verkaufs
SellVehicleEvent.new(v, 36125):run(nil)
T.eq(#sold, 1, "Verkauf wird einmal gemeldet")
T.eq(sold[1].erloes, 36125, "Erloes"); T.eq(sold[1].farmId, 1, "Hof"); T.eq(sold[1].vehicle, v, "Fahrzeug")
T.eq(T.count(Stub.log, "sell orig"), 1, "Original laeuft genau einmal")
SellVehicleEvent.new({ configFileName = "x.xml", ownerFarmId = 1 }, 0):run(nil)
T.eq(#sold, 1, "Rueckgabe ohne Erloes-Buchung: nichts gemeldet")
-- eine Buchung mit soldVehicles AUSSERHALB eines Verkaufs zaehlt nicht
g_currentMission:addMoney(999, 1, MoneyType.SHOP_VEHICLE_SELL)
T.eq(#sold, 1, "soldVehicles ohne Verkauf: nichts gemeldet")
-- Verkauf wirft: Fehler bleibt der Fehler des Spiels, nichts gemeldet, Zustand sauber
Stub.sellThrows = true
local ok, err = pcall(function() SellVehicleEvent.new(v, 100):run(nil) end)
T.ok(not ok and string.find(tostring(err), "Verkauf wirft", 1, true) ~= nil, "Fehler des Spiels geht unveraendert weiter")
T.eq(HW.vehicles.sell, nil, "kein haengender Verkaufs-Zustand")
Stub.sellThrows = false

-- ein Zuhoerer wirft: die anderen laufen, das Spiel merkt nichts
HW.vehicles.onBought(function() error("Modul wirft") end)
HW.vehicles.onBought(function(farmId) P.spaeter = farmId end)
local okB = pcall(Stub.buy, 1, 1000)
T.ok(okB, "werfender Zuhoerer stoert den Kauf nicht"); T.eq(P.spaeter, 1, "spaeterer Zuhoerer laeuft")

-- Zustand schutz: nichts melden, Spiel laeuft
HW.setState("schutz", "Test")
local n = #bought
Stub.buy(1, 1000)
T.eq(#bought, n, "schutz: keine Meldung")

-- Client: keine Haken (Kauf/Verkauf und changeBalance laufen dort nicht, G0 Punkte 5 und 9)
setup({ server = false })
T.ok(not HW.vehicles.hooked, "Client: keine Andockstellen")
T.ok(not HW.hooks.isWrapped(BuyVehicleData, "onBought"), "Client: BuyVehicleData unberuehrt")

-- Leihliste
setup()
g_storeManager.items["data/a.xml"] = {}
local okL, fehlend = HW.vehicles.checkLoanList({ "data/a.xml", "data/fehlt.xml" })
T.ok(not okL and fehlend[1] == "data/fehlt.xml", "Leihliste: fehlender Pfad wird genannt")
T.ok(HW.vehicles.checkLoanList({ "data/a.xml" }), "Leihliste: alles da")
T.ok(not HW.vehicles.checkLoanList({}), "leere Leihliste ist nicht ok")

-- Leihfahrzeug laedt nicht: ohne Schutz wirft RedTape (table.clear(nil)), mit Schutz wird aufgeraeumt
local own = Stub.RT.RTScheme.new(1199, 1)
own.vehicles = { { id = 1 } }
local okS, errS = pcall(own.onSpawnedVehicle, own, { { id = 2 } }, VehicleLoadingState.ERROR, {})
T.ok(okS, "eigenes Programm, zweites Fahrzeug fehlt: kein Fehler: " .. tostring(errS))
T.eq(#own.vehicles, 0, "kein Fahrzeug bleibt stehen")
T.eq(own.spawnedVehicles, false, "Programm gilt als nicht ausgeliefert")
local foreign = Stub.RT.RTScheme.new(1, 1)
local okF = pcall(foreign.onSpawnedVehicle, foreign, {}, VehicleLoadingState.ERROR, {})
T.ok(not okF, "RedTapes eigene Programme bleiben unveraendert (dort wirft es wie bisher)")
