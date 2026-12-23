-- Finanzierter Kauf (Weg B): Vorschuss, Kauf ueber das Kauf-Ereignis des Spiels, jeder Fehlerfall ohne Geldgewinn
-- oder -verlust; Ablauf auf dem Spieler-PC (Freigabe, Storno). Die Bank ist eine Attrappe.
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

local function absagen(conn)
    local n = 0
    for _, pk in ipairs(conn.sent) do
        if pk.event.state == BuyVehicleEvent.STATE_NOT_ENOUGH_MONEY then n = n + 1 end
    end
    return n
end

-- ------------------------------------------------------------------ Erfolg
setup()
T.ok(HW.vehicles.vorschussBereit, "Haken fuer den finanzierten Kauf gesetzt")
local c1 = verbindung(1)
local p = antrag(1, c1)
T.ok(p ~= nil, "Vorschuss geoeffnet"); T.eq(geld(1), 180000, "Kredit gutgeschrieben"); T.ok(HW.vehicles.vorschussOffen(1), "offen")
local data = kaufe(c1, 1)
T.ok(data.hwVorschuss == p and #laden == 1, "der passende Kauf laeuft")
fertig(data, true)
T.eq(geld(1), 80000, "Ende: nur die Anzahlung ist weg"); T.eq(#vertraege, 1, "Vertrag einmal angelegt")
T.ok(vertraege[1].preis == 100000 and vertraege[1].n == 1, "mit Preis und Fahrzeug")
T.eq(#gekauft, 1, "Kauf an die Zuhoerer gemeldet"); T.ok(not HW.vehicles.vorschussOffen(1), "nichts mehr offen")
T.eq(#HW.vehicles.vorschussExport(), 0, "nichts im Spielstand")
HW.vehicles.update(200000)
T.eq(geld(1), 80000, "keine spaete Rueckbuchung")
T.eq(HW.vehicles.vorschussAbbrechen(p, "nochmal"), false, "Abbruch nach Erfolg tut nichts")

-- ------------------------------------------------------------------ kein Platz beim Haendler
g_farmManager:getFarmById(1).money = 100000
vertraege, abbrueche = {}, {}
antrag(1, c1)
data = kaufe(c1, 1)
fertig(data, false)
T.eq(geld(1), 100000, "kein Platz: alles zurueck"); T.eq(#abbrueche, 1, "die Bank erfaehrt es"); T.eq(#vertraege, 0, "kein Vertrag")

-- ------------------------------------------------------------------ das Spiel lehnt ab (Anzahlung fehlt inzwischen)
g_farmManager:getFarmById(1).money = 1000
abbrueche = {}
antrag(1, c1)
data = kaufe(c1, 1)
T.eq(geld(1), 1000, "abgelehnt: sofort zurueck"); T.eq(#abbrueche, 1, "Abbruch gemeldet"); T.eq(#laden, 2, "nichts geladen")
T.eq(absagen(c1), 1, "die Absage des Spiels kam an")

-- ------------------------------------------------------------------ Frist, Verbindungsabbruch
g_farmManager:getFarmById(1).money = 100000
abbrueche = {}
antrag(1, c1)
Stub.update(44000)
T.ok(HW.vehicles.vorschussOffen(1), "vor der Frist offen")
g_currentMission.connectionsToPlayer[c1] = nil
Stub.update(2000)
T.eq(geld(1), 100000, "Verbindung weg, Frist vorbei: zurueckgebucht"); T.eq(abbrueche[1], "Frist", "Grund")

-- ------------------------------------------------------------------ Storno
c1 = verbindung(1)
antrag(1, c1, { nr = 7 })
T.ok(not HW.vehicles.vorschussStorno(1, 6, c1), "falsche Nummer: nichts")
T.ok(not HW.vehicles.vorschussStorno(1, 7, verbindung(1)), "fremde Verbindung: nichts")
T.ok(HW.vehicles.vorschussStorno(1, 7, c1), "Storno vom eigenen Spieler-PC"); T.eq(geld(1), 100000, "zurueck")
T.ok(not HW.vehicles.vorschussStorno(1, 7, c1), "zweites Storno tut nichts"); T.eq(geld(1), 100000, "nicht doppelt")
antrag(1, c1, { nr = 8 })
data = kaufe(c1, 1)
T.ok(not HW.vehicles.vorschussStorno(1, 8, c1), "laeuft der Kauf schon, hilft kein Storno")
fertig(data, true)
T.eq(geld(1), 80000, "Kauf normal zu Ende")

-- ------------------------------------------------------------------ anderer Kauf in der Frist, doppelte Kauf-Ereignisse
g_farmManager:getFarmById(1).money = 100000
vertraege = {}
c1 = verbindung(1)
antrag(1, c1)
local d2 = kaufe(c1, 1, { xml = ANDERS })
T.ok(d2.hwVorschuss == nil and laden[#laden] == d2, "anderes Fahrzeug mit eigenem Geld: erlaubt")
g_farmManager:getFarmById(1).money = 100000      -- (Laden laeuft, noch nichts gebucht)
local vorher = #laden
kaufe(c1, 1, { xml = ANDERS, preis = 25000 })
T.eq(#laden, vorher, "reicht es nur mit dem Geld der Bank: abgewiesen"); T.eq(absagen(c1), 1, "mit Meldung des Spiels")
T.ok(HW.vehicles.vorschussOffen(1), "der Vorschuss bleibt")
g_farmManager:getFarmById(1).money = 180000
data = kaufe(c1, 1)
vorher = #laden
local doppelt = kaufe(c1, 1)
T.ok(doppelt.hwVorschuss == nil and #laden == vorher, "zweites gleiches Ereignis: nicht noch einmal mit dem Kredit")
fertig(data, true)
T.eq(geld(1), 80000, "Geld stimmt"); T.eq(#vertraege, 1, "ein Vertrag")

-- ------------------------------------------------------------------ Vertrag scheitert
g_farmManager:getFarmById(1).money = 100000
abbrueche = {}
antrag(1, c1, { onKauf = function() error("kaputt") end })
data = kaufe(c1, 1)
fertig(data, true)
T.eq(geld(1), 0, "Vertrag gescheitert: die Gutschrift geht zurueck, der Hof hat selbst bezahlt"); T.eq(#abbrueche, 1, "Bank informiert")
g_farmManager:getFarmById(1).money = 100000
antrag(1, c1, { onKauf = function() return false end })
data = kaufe(c1, 1)
fertig(data, true)
T.eq(geld(1), 0, "onKauf meldet false: ebenso")

-- ------------------------------------------------------------------ zwei Spieler, zwei Hoefe, gleiches Modell
setup()
g_farmManager:getFarmById(2).money = 100000
c1, c2 = verbindung(1), verbindung(2)
antrag(1, c1); antrag(2, c2, { anzahlung = 40000 })
T.eq(geld(1), 180000, "Hof 1"); T.eq(geld(2), 160000, "Hof 2")
local db = kaufe(c2, 2)
local da = kaufe(c1, 1)
fertig(da, true); fertig(db, true)
T.eq(geld(1), 80000, "Hof 1 hat seine Anzahlung bezahlt"); T.eq(geld(2), 60000, "Hof 2 seine")
T.ok(#vertraege == 2 and vertraege[1].farmId == 1 and vertraege[2].farmId == 2, "je ein Vertrag beim richtigen Hof")
-- zwei Spieler desselben Hofs: nur ein Antrag zur Zeit; die Verbindung des anderen loest ihn nicht ein
g_farmManager:getFarmById(1).money = 300000
c1 = verbindung(1)
local c1b = verbindung(1)
antrag(1, c1)
T.eq(select(2, antrag(1, c1b)), "laeuft", "zweiter Antrag desselben Hofs wartet")
data = kaufe(c1b, 1)
T.ok(data.hwVorschuss == nil, "der Kauf des zweiten Spielers ist ein eigener Kauf")
fertig(data, true)
data = kaufe(c1, 1)
T.ok(data.hwVorschuss ~= nil, "der eigene Kauf loest ein")
fertig(data, true)
-- 300000 - 100000 (Kauf des zweiten) - 20000 (Anzahlung)
T.eq(geld(1), 180000, "Geld stimmt")
-- dasselbe Gebrauchtangebot: nur einer
local angebot = { id = 5, price = 61000 }
g_farmManager:getFarmById(1).money, g_farmManager:getFarmById(2).money = 100000, 100000
c1, c2 = verbindung(1), verbindung(2)
T.ok(antrag(1, c1, { angebot = angebot }) ~= nil, "Hof 1 finanziert das Angebot")
T.eq(select(2, antrag(2, c2, { angebot = angebot })), "angebot", "Hof 2 bekommt es nicht gleichzeitig")
T.eq(geld(2), 100000, "nichts gebucht")
data = kaufe(c1, 1, { angebot = angebot })
T.ok(data.hwVorschuss ~= nil, "Gebrauchtkauf passt (Preis und Angebot)")
fertig(data, true)
T.eq(geld(1), 80000, "Anzahlung beim Gebrauchten")

-- ------------------------------------------------------------------ Hof geloescht, falsche Eingaben
g_farmManager:getFarmById(2).money = 100000
antrag(2, c2)
local farm2 = g_farmManager.farmIdToFarm[2]
g_farmManager.farmIdToFarm[2] = nil
Stub.update(46000)
T.eq(#HW.vehicles.vorschussExport(), 0, "geloeschter Hof: nichts bleibt haengen")
g_farmManager.farmIdToFarm[2] = farm2
T.eq(select(2, HW.vehicles.vorschussOeffnen({ farmId = 1, betrag = -5, art = "bank_fz_auszahlung", item = {}, preis = 10, onKauf = print })), "fehler", "negativer Betrag")
T.eq(select(2, HW.vehicles.vorschussOeffnen({ farmId = 1, betrag = 50, art = "bank_fz_auszahlung", item = {}, preis = 10, onKauf = print })), "fehler", "mehr als der Preis")
T.eq(select(2, HW.vehicles.vorschussOeffnen({ farmId = 1, betrag = 5, art = "gibtsnicht", item = {}, preis = 10, onKauf = print })), "buchung", "unbekannte Art")

-- ------------------------------------------------------------------ Neustart mitten im Kauf
setup({ keepFiles = false })
g_farmManager:getFarmById(1).money = 100000
c1 = verbindung(1)
antrag(1, c1)
T.eq(geld(1), 180000, "gutgeschrieben")
Stub.save()
setup({ keepFiles = true })
g_farmManager:getFarmById(1).money = 180000      -- das Spiel hat den Stand mit Gutschrift gespeichert
Stub.update(16)
T.eq(geld(1), 100000, "nach dem Neustart zurueckgebucht")
Stub.update(16)
T.eq(geld(1), 100000, "nur einmal")
Stub.save()
setup({ keepFiles = true })
g_farmManager:getFarmById(1).money = 100000
Stub.update(16)
T.eq(geld(1), 100000, "und nach dem naechsten Speichern nicht noch einmal")

-- ------------------------------------------------------------------ Spieler-PC: Freigabe und Storno
local function clientSetup()
    setup({ server = false, dedicated = false })
    local screen = ShopConfigScreen.new()
    screen.storeItem = g_storeManager.items[XML]
    screen.totalPrice = 100000
    screen.kaeufe = {}
    screen.onCallback = function(s, lease) s.kaeufe[#s.kaeufe + 1] = lease end
    g_gui.currentGuiName = "ShopConfigScreen"
    g_farmManager:getFarmById(1).money = 10000
    Stub.toServer, Stub.info = {}, nil
    local ctx = { provider = { modul = "probe", aktion = "fz_antrag" }, screen = screen, preis = 100000, xml = XML, item = screen.storeItem }
    return screen, ctx
end
local function gesendet(name)
    local n = 0
    for _, s in ipairs(Stub.toServer) do
        if s.event.name == name then n = n + 1 end
    end
    return n
end

local screen, ctx = clientSetup()
local nr = HW.shop.sendeAntrag(ctx, 20, 60, 1700)
T.eq(gesendet("fz_antrag"), 1, "Antrag gesendet")
T.eq(HW.shop.freigabe({ nr = nr }), "warten", "Geld noch nicht da: warten")
T.eq(#screen.kaeufe, 0, "noch kein Kauf")
g_farmManager:getFarmById(1).money = 110000
Stub.update(100)
T.ok(#screen.kaeufe == 1 and screen.kaeufe[1] == false, "Geld da: der normale Kauf (kein Leasing)")
T.eq(HW.shop.freigabe({ nr = nr }), "doppelt", "doppelte Freigabe (Host) wird ignoriert")
T.eq(#screen.kaeufe, 1, "nur ein Kauf")
T.eq(gesendet("fz_storno"), 0, "noch kein Storno")
Stub.update(3100)
T.eq(gesendet("fz_storno"), 1, "Nachlauf-Storno (der Server ignoriert es, wenn der Kauf laeuft)")
T.eq(Stub.info, nil, "ohne Meldung")

screen, ctx = clientSetup()
nr = HW.shop.sendeAntrag(ctx, 20, 60, 1700)
g_gui.currentGuiName = "ShopMenu"
T.eq(HW.shop.freigabe({ nr = nr }), "storno", "Fenster gewechselt: kein Kauf")
T.ok(#screen.kaeufe == 0 and gesendet("fz_storno") == 1, "Storno an den Server")
T.ok(Stub.info ~= nil, "Meldung an den Spieler")

screen, ctx = clientSetup()
nr = HW.shop.sendeAntrag(ctx, 20, 60, 1700)
screen.totalPrice = 120000
T.eq(HW.shop.freigabe({ nr = nr }), "storno", "Ausstattung geaendert (anderer Preis): kein Kauf")

screen, ctx = clientSetup()
nr = HW.shop.sendeAntrag(ctx, 20, 60, 1700)
HW.shop.freigabe({ nr = nr })
Stub.update(6000)
T.ok(#screen.kaeufe == 0 and gesendet("fz_storno") == 1, "Geld kommt nicht an: nach der Wartezeit Storno")

screen, ctx = clientSetup()
local alt = HW.shop.sendeAntrag(ctx, 20, 60, 1700)
HW.shop.sendeAntrag(ctx, 20, 60, 1700)
T.eq(HW.shop.freigabe({ nr = alt }), "veraltet", "Freigabe eines alten Antrags: storniert")
T.eq(gesendet("fz_storno"), 1, "Storno")
T.eq(HW.shop.freigabe({ nr = 999 }), "fremd", "unbekannte Nummer: nichts")

-- die Antwort des Servers kommt ueber den Netzweg der Mod an
screen, ctx = clientSetup()
nr = HW.shop.sendeAntrag(ctx, 20, 60, 1700)
g_farmManager:getFarmById(1).money = 110000
HW.net.receiveNotice(1, "antwort", "fz_freigabe", HW.codec.encode({ nr = nr, preis = 100000 }))
T.eq(#screen.kaeufe, 0, "nicht mitten im Empfang kaufen")
Stub.update(16)
T.eq(#screen.kaeufe, 1, "im naechsten Frame: Kauf")
