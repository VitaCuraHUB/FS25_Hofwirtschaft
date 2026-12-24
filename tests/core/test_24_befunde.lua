-- Pruefbefunde Kern: Verbrauchsgut (1), Kodierer (14), Vorschuss bei Ladefehler (17), "Jetzt vom Konto" (20),
-- Minus im Dispo (22); dazu die Liefergebuehr der Mod FS25_storeDeliveries
local P
local FILE = "save/savegame9/hofwirtschaft.xml"
local XML = "data/vehicles/test/traktor.xml"
local function setup(o)
    o = o or {}
    o.afterCore = function()
        P = Stub.probeModule(); HW.registerModule(P)
        HW.money.registerKind("probe_vorschuss", { eigen = true, stat = "hwProbeVorschuss", tax = "neutral", bonitaet = false,
            textKey = "hw_bank_fin_auszahlung" })
    end
    reloadMod(o)
    -- Kauf-Ereignis, Kaufdaten und Kaufen-Klick wie im Spiel (nur so weit hier noetig)
    BuyVehicleEvent = { run = function() end }
    BuyVehicleData.buy = function() end
    ShopConfigScreen.onClickBuy = function() end
    local orig = g_gui.loadGui
    g_gui.loadGui = function(self, path, name, frame)
        orig(self, path, name, frame)
        if name ~= "HWFinanzDialog" then return end
        local function el() return { setText = function(e, t) e.text = t end, setVisible = function(e, v) e.visible = v end } end
        for i = 1, 9 do frame["hwfL" .. i], frame["hwfW" .. i] = el(), el() end
        frame.hwfHint, frame.hwfAnswer, frame.hwfSep9 = el(), el(), el()
    end
end

-- ------------------------------------------------------------------ Befund 1: Verbrauchsgut nicht finanzierbar
setup(); Stub.start()
local function artikel(extra)
    local it = { xmlFilename = XML, price = 9000, name = "x", species = "vehicle" }
    for k, v in pairs(extra) do it[k] = v end
    return it
end
for _, extra in ipairs({ { categoryName = "BIGBAGS" }, { categoryName = "pallets" }, { categoryName = "BIGBAGPALLETS" },
    { categoryName = "BALES" }, { categoryName = "IBC" }, { categoryNames = { "PALLETSEEDS", "BIGBAGS" } } }) do
    local it = artikel(extra)
    local name = it.categoryName or it.categoryNames[2]
    T.ok(not HW.vehicles.finanzierbar(it), "Verbrauchsgut nicht finanzierbar: " .. name)
    g_storeManager.items[XML] = it
    T.eq(HW.vehicles.priceOf(XML, {}, true), nil, "auch der Server lehnt ab: " .. name)
end
for _, kat in ipairs({ "BALERS", "BALETRAILERS", "TRACTORSS", "FRONTLOADERTOOLS" }) do
    T.ok(HW.vehicles.finanzierbar(artikel({ categoryName = kat })), "bleibt finanzierbar: " .. kat)
end

-- ------------------------------------------------------------------ Befund 14: praepariertes Paket
local function ohneHaenger(text)
    local haengt = false
    debug.sethook(function() haengt = true; error("HAENGT") end, "", 1000000)
    local v = HW.codec.decode(text)
    debug.sethook()
    T.ok(not haengt and v == nil, "abgewiesen ohne Schleife: " .. string.sub(text, 1, 30))
end
ohneHaenger("t100000000000;s-4:")
ohneHaenger("t100000000;t0;t0;")
ohneHaenger("s-4:")
ohneHaenger("s1.5:ab")
ohneHaenger("s10:ab")
ohneHaenger("t-1;")
ohneHaenger(string.rep("t1;s1:a", 100) .. "n1;")
local hin = HW.codec.decode(HW.codec.encode({ a = "", b = { c = { 1, 2, "xy" } }, d = true }))
T.ok(hin ~= nil and hin.a == "" and hin.b.c[3] == "xy" and hin.d == true, "normale Werte bleiben lesbar")

-- ------------------------------------------------------------------ Befund 17: Vorschuss nur einmal zurueck
local function geld() return g_farmManager:getFarmById(1).money end
setup(); Stub.start()
local konto = geld()
g_storeManager.items[XML] = artikel({})
T.ok(HW.vehicles.vorschussOeffnen({ farmId = 1, betrag = 80000, art = "probe_vorschuss", item = g_storeManager.items[XML],
    preis = 100000, nr = 1, onKauf = function() end, onAbbruch = function() end }) ~= nil, "Vorschuss offen")
T.eq(geld(), konto + 80000, "gutgeschrieben")
P.state.zaehler = 1
Stub.save()
local function neustart(kaputt)
    local stand = geld()
    setup({ keepFiles = true })
    if kaputt then P.onLoad = function() error("kaputt") end end
    g_farmManager:getFarmById(1).money = stand
    Stub.start()
    for _ = 1, 20 do Stub.update(10000) end
    Stub.save()
end
neustart(true); neustart(true)
T.eq(HW.state(), "schutz", "Ladefehler: schutz")
T.eq(geld(), konto + 80000, "gesperrte Datei: nichts abgebucht")
neustart(false)
T.eq(geld(), konto, "nach der Reparatur genau einmal zurueck")
neustart(false)
T.eq(geld(), konto, "und nicht noch einmal")

-- ------------------------------------------------------------------ Befund 20 und Liefergebuehr
local function liefermod(an)
    g_modIsLoaded.FS25_storeDeliveries = true
    FS25_storeDeliveries = { StoreDeliveries = { isLoaded = an, money = { delivery = { rate = 0.025, maxCharge = 5000 } } } }
end
local function provider()
    return { aktion = "fz_antrag", stufen = function() return { anzahlungen = { 30 }, laufzeiten = { 24 } } end,
        rechne = function(_, preis) return { anzahlung = preis * 0.3, betrag = preis * 0.7, zins = 4, rate = 100, gebuehr = 100, gesamt = preis + 100 } end }
end
local function fenster(preis)
    HW.shop.setProvider("probe", provider())
    T.ok(HW.shop.start({ xmlFilename = XML, name = "Quad" }, preis, {}, nil, {}), "Fenster startet")
    return HW.shop.dialog
end

local SP = { dedicated = false }     -- Server und Spieler in einem (Einzelspiel): die Antwort kommt sofort an
setup(SP); Stub.start()
local d = fenster(7500)
T.eq(d.hwfL6.text, "Gebühr (sofort, einmalig)", "Gebuehr: Faelligkeit genannt")
T.eq(d.hwfL8.text, "Jetzt vom Konto", "ohne Liefer-Mod: eine Zeile")
T.eq(d.hwfW8.text, "2350 EUR", "Anzahlung plus Gebuehr")
T.eq(d.hwfL9.text, "", "keine weitere Zeile"); T.eq(d.hwfSep9.visible, false, "keine Linie")

setup(SP); liefermod(true); Stub.start()
d = fenster(7500)
T.eq(d.hwfL8.text, "Liefergebühr (sofort)", "Liefer-Mod: eigene Zeile")
T.eq(d.hwfW8.text, "188 EUR", "2,5 % vom Preis")
T.eq(d.hwfL9.text, "Jetzt vom Konto", "Summe darunter"); T.eq(d.hwfW9.text, "2538 EUR", "mit Liefergebuehr")
d = fenster(400000)
T.eq(d.hwfW8.text, "5000 EUR", "hoechstens 5000")
T.eq(HW.shop.lieferGebuehr(25), 0, "bis 25 keine Gebuehr")

setup(SP); liefermod(false); Stub.start()
d = fenster(7500)
T.eq(d.hwfL8.text, "Jetzt vom Konto", "kein Lieferort gesetzt: keine Gebuehr"); T.eq(d.hwfW8.text, "2350 EUR", "ohne")

setup(); liefermod(true); FS25_storeDeliveries.StoreDeliveries.money = nil; Stub.start()
T.eq(HW.shop.lieferStand().an, false, "Mod anders gebaut: ohne Fehler aus")

-- Spieler-PC fragt, Server antwortet
setup({ server = false, dedicated = false }); liefermod(false); Stub.start()
Stub.toServer = {}
HW.shop.lieferFragen()
T.ok(Stub.toServer[1] ~= nil and Stub.toServer[1].event.name == "lieferinfo", "Spieler-PC fragt den Server")
setup(); liefermod(true); Stub.start()
local antwort
HW.net.reply = function(conn, farmId, name, daten) antwort = { name = name, daten = daten } end
HW.net.runAction("core", "lieferinfo", {}, 1, false, Stub.newConnection(1))
T.ok(antwort ~= nil and antwort.name == "hw_liefer" and antwort.daten.an == true and antwort.daten.satz == 0.025, "Server nennt den Stand")

-- ------------------------------------------------------------------ Befund 22: Minus nach dem Kauf
local function frage(kontostand, preis, mitMod)
    setup({ server = false, dedicated = false })
    if mitMod then liefermod(false) end
    Stub.start()
    HW.dispo.setProvider("probe", function() return 100000 end)
    g_farmManager:getFarmById(1).money = kontostand
    if mitMod then HW.shop.lieferAntwort({ an = true, satz = 0.025, max = 5000 }) end
    local screen = setmetatable({ totalPrice = preis, storeItem = { species = "vehicle" } }, { __index = ShopConfigScreen })
    Stub.dialog = nil
    screen:onClickBuy()
    return Stub.dialog ~= nil and Stub.dialog.text or "keine Frage"
end
local t = frage(10000, 25000)
T.ok(string.find(t, "Danach ist dein Konto 15000 EUR im Minus", 1, true) ~= nil, "Minus danach: " .. t)
t = frage(-2000, 5000)
T.ok(string.find(t, "Danach ist dein Konto 7000 EUR im Minus", 1, true) ~= nil, "schon im Minus: gesamtes Minus: " .. t)
t = frage(10000, 20000, true)
T.ok(string.find(t, "500 EUR Liefergebühr", 1, true) ~= nil and string.find(t, "Konto 10500 EUR im Minus", 1, true) ~= nil, "mit Liefergebuehr: " .. t)
FS25_storeDeliveries = nil
