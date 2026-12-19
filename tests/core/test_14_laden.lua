-- Knopf "Finanzieren" im Kauffenster, Dialog in drei Schritten, Auslieferung, Verkaufs-Pruefer
local P
local function setup(o)
    o = o or {}
    o.afterCore = function() P = Stub.probeModule(o.extra); HW.registerModule(P) end
    reloadMod(o)
    Stub.start()
end
local XML = "data/vehicles/test/traktor.xml"
local item = { xmlFilename = XML, price = 100000, name = "Testtraktor", species = "vehicle" }
local function provider()
    return { aktion = "fz_antrag",
        stufen = function() return { anzahlungen = { 0, 20 }, laufzeiten = { 24, 48 } } end,
        rechne = function(farmId, preis, pct, monate)
            local betrag = preis * (100 - pct) / 100
            return { anzahlung = preis - betrag, betrag = betrag, zins = 5 - pct / 20, rate = math.floor(betrag / monate), gesamt = preis + monate * 10 }
        end }
end

-- Client: Knopf entsteht beim Oeffnen des Kauffensters, einmal, neben "Kaufen"
setup({ server = false, dedicated = false })
g_storeManager.items[XML] = item
T.ok(HW.shop.installed, "Kauffenster wird beim Start erweitert")
local screen = ShopConfigScreen.new()
T.eq(screen:setStoreItem(item), "orig", "das Kauffenster arbeitet wie vorher (Ergebnis des Originals bleibt)")
local btn = screen.hwFinanceButton
T.ok(btn ~= nil and btn.parent == screen.buyButton.parent, "Knopf neben dem Kaufen-Knopf")
T.eq(btn.text, "Finanzieren", "beschriftet"); T.eq(btn.visible, false, "ohne Anbieter (Bank-Modul) bleibt er unsichtbar")
T.ok(HW.shop.setProvider("probe", provider()), "Anbieter angemeldet")
screen:setStoreItem(item)
T.eq(#screen.buyButton.parent.children, 1, "beim zweiten Fahrzeug kein zweiter Knopf")
T.eq(btn.visible, true, "mit Anbieter sichtbar"); T.eq(btn.disabled, false, "und aktiv")
screen:setStoreItem({ xmlFilename = XML, price = 5, species = "vehicle", saleItem = {} })
T.eq(btn.disabled, true, "Gebrauchtmarkt-Angebot: keine Finanzierung")
screen:setStoreItem({ xmlFilename = "x", price = 5, species = "handTool" })
T.eq(btn.disabled, true, "kein Fahrzeug: keine Finanzierung")

-- Dialog: Anzahlung -> Laufzeit (mit Zins, Rate, Gesamtzahlung je Zeile) -> Zusammenfassung -> Aktion
screen.configurations = { motor = 2, farbe = "rot", objekt = {} }
screen:setStoreItem(item)
local fragen = {}
OptionDialog = { show = function(cb, title, text, options) fragen[#fragen + 1] = { cb = cb, text = text, options = options } end }
Stub.toServer = {}
btn.onClickCallback()
T.eq(#fragen, 1, "erste Frage: Anzahlung"); T.eq(fragen[1].options[2], "20 % Anzahlung (20000 EUR)", "Anzahlung in Prozent und Euro")
fragen[1].cb(2)
T.eq(#fragen, 2, "zweite Frage: Laufzeit")
T.eq(fragen[2].options[1], "24 Monate: Zins 4.00 %, Rate 3333 EUR, gesamt 100240 EUR", "jede Laufzeit zeigt Zins, Rate und Gesamtzahlung fuer die gewaehlte Anzahlung")
T.ok(fragen[2].options[2] ~= fragen[2].options[1], "andere Laufzeit, andere Zahlen")
fragen[2].cb(2)
T.ok(string.find(Stub.dialog.text, "Testtraktor", 1, true) ~= nil and string.find(Stub.dialog.text, "80000 EUR", 1, true) ~= nil, "Zusammenfassung nennt Fahrzeug und den Betrag, den die Bank zahlt")
T.eq(#Stub.toServer, 0, "vor der Bestaetigung geht nichts zum Server")
Stub.dialog.cb(true)
local sent = HW.codec.decode(Stub.toServer[1].event.argText)
T.ok(sent.xml == XML and sent.anzahlung == 20 and sent.monate == 48, "Antrag mit Fahrzeug, Anzahlung und Laufzeit")
T.ok(sent.cfg.motor == 2 and sent.cfg.farbe == "rot" and sent.cfg.objekt == nil, "gewaehlte Ausstattung reist mit (nur einfache Werte)")
T.eq(sent.preis, nil, "kein Preis vom Spieler-PC - den rechnet der Server")
fragen = {}; Stub.toServer = {}
btn.onClickCallback(); fragen[1].cb(0)
T.eq(#fragen, 1, "Abbruch bei der Anzahlung: keine weitere Frage"); T.eq(#Stub.toServer, 0, "nichts gesendet")
-- Kauffenster ohne Kaufen-Knopf: Warnung statt Fehler
local kaputt = ShopConfigScreen.new(); kaputt.buyButton = nil
T.ok(pcall(kaputt.setStoreItem, kaputt, item), "fehlt der Kaufen-Knopf, laeuft das Fenster trotzdem")
T.ok(T.logHas("Kaufen-Knopf nicht gefunden"), "und es steht im Log")
-- Laden-Probe liest nur in Testversionen mit und veraendert nichts
T.ok(HWShopProbe.installed, "Laden-Probe aktiv (Testversion, Client)")

-- Dedicated Server: kein Knopf, keine Probe
setup()
T.ok(not HW.shop.installed and not HWShopProbe.installed, "Server: Kauffenster unberuehrt")

-- Server: Preis und Auslieferung
g_storeManager.items[XML] = item
T.eq(HW.vehicles.priceOf(XML, { extra = 2500 }), 102500, "Preis mit Ausstattung"); T.eq(HW.vehicles.priceOf("fehlt.xml"), nil, "unbekanntes Fahrzeug: nil")
local res
T.ok(HW.vehicles.deliver(1, XML, { motor = 2 }, function(ok, vehicles) res = { ok = ok, vehicles = vehicles } end), "Auslieferung gestartet")
T.ok(res.ok and #res.vehicles == 1 and res.vehicles[1].ownerFarmId == 1, "Fahrzeug fuer den Hof bereitgestellt")
T.eq(g_farmManager:getFarmById(1).money, 100000, "die Auslieferung selbst bucht nichts")
T.eq(res.vehicles[1].propertyState, VehiclePropertyState.OWNED, "als Eigentum")
Stub.deliverFails = true
HW.vehicles.deliver(1, XML, {}, function(ok, vehicles) res = { ok = ok, vehicles = vehicles } end)
T.ok(not res.ok, "kein Platz beim Haendler: Rueckruf meldet den Fehlschlag")
Stub.deliverFails = false
T.ok(not HW.vehicles.deliver(1, "fehlt.xml", {}, function() end), "unbekanntes Fahrzeug: nicht gestartet")
T.ok(not HW.vehicles.deliver(14, XML, {}, function() end), "kein echter Hof: nicht gestartet")
T.ok(not HW.vehicles.isRealFarm(14) and not HW.vehicles.isRealFarm(9) and HW.vehicles.isRealFarm(8), "echte Hoefe sind 1 bis 8 (Lauf 0.2.92: Hof 14 wurde mitgebucht)")

-- Verkaufs-Pruefer: ohne Zustimmung findet der Verkauf nicht statt
local v = Stub.vehicle(1, XML, 100000)
local gefragt
HW.vehicles.setSellCheck("probe", function(farmId, vehicle, erloes) gefragt = erloes; return false, "hw_core_titel" end)
local sold = 0
HW.vehicles.onSold(function() sold = sold + 1 end)
Stub.log = {}
SellVehicleEvent.new(v, 80000):run(nil)
T.eq(gefragt, 80000, "der Pruefer bekommt den geschaetzten Erloes")
T.eq(T.count(Stub.log, "sell orig"), 0, "abgelehnt: das Spiel verkauft nicht"); T.eq(sold, 0, "kein 'verkauft' an die Module")
HW.vehicles.setSellCheck("probe", function() return true end)
SellVehicleEvent.new(v, 80000):run(nil)
T.eq(T.count(Stub.log, "sell orig"), 1, "erlaubt: Verkauf laeuft"); T.eq(sold, 1, "Module erfahren den Verkauf")
HW.vehicles.setSellCheck("probe", function() error("wirft") end)
SellVehicleEvent.new(Stub.vehicle(1, XML, 5), 4):run(nil)
T.eq(T.count(Stub.log, "sell orig"), 2, "werfender Pruefer blockiert keinen Verkauf")
