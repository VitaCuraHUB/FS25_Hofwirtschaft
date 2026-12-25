-- Gesamttest 1.0: alle Module, zwei Hoefe, vier Spieler mit verschiedenen Rechten, 24 Monate.
-- Finanzierung neu und gebraucht, Hofkredit, Dispo-Einkauf, Hagel, Zahlungsausfall bis zur Verwertung, Erholung,
-- Hofwechsel, Speichern/Laden mittendrin, Abbau. Geprueft wird nach jedem Monat: keine Lua-Fehler im Log, Geld auf
-- den Cent, je Hof hoechstens eine Sammelmeldung; am Ende auf dem Spieler-PC: nie zwei Fenster gleichzeitig.
loadFileFn(MOD_ROOT .. "tests/bank/kauf_attrappe.lua")

local NEU, GEBR, KLEIN, PFLUG = "data/vehicles/test/traktor.xml", "data/vehicles/test/gebraucht.xml",
    "data/vehicles/test/klein.xml", "data/vehicles/test/pflug.xml"

local B, V, mgr, f1, f2
local spieler = {}            -- name -> Verbindung
local sent = {}               -- alle Meldungen an alle Verbindungen (ueber den Neustart hinweg)
local start = {}              -- farmId -> Konto, ab dem jede Aenderung gebucht sein muss
local gebucht = {}            -- farmId -> Summe aller Buchungen ueber addMoney (auch vor dem Neustart)
local gelesenBis = {}         -- farmId -> Anzahl schon gezaehlter Buchungen der aktuellen Farm-Attrappe
local hwBuch = {}             -- farmId -> Summe aller HW.money.book / bookRueck (in Euro)

-- ------------------------------------------------------------------ Spiel-Attrappen
local function spielAttrappe()
    function FSBaseMission:getMoney(farmId)
        farmId = farmId or g_currentMission.ownFarmId
        local farm = g_farmManager:getFarmById(farmId)
        return farm ~= nil and farm.money or 0
    end
    g_currentMission.getMoney = function(self, farmId) return FSBaseMission.getMoney(self, farmId) end
    function Farm:getBalance() return self.money end
    BuyHandToolEvent = {}
    function BuyHandToolEvent.new(data) return setmetatable({ handToolBuyData = data }, { __index = BuyHandToolEvent }) end
    function BuyHandToolEvent:run(connection)
        local d = self.handToolBuyData
        if g_currentMission:getMoney(connection.farmId) >= d.price then
            d.ok = true
            g_currentMission:addMoney(-d.price, connection.farmId, MoneyType.OTHER)
        end
    end
end

local function artikel()
    g_storeManager.items[NEU] = { xmlFilename = NEU, price = 100000, name = "Testtraktor", species = "vehicle", categoryName = "tractorsm" }
    g_storeManager.items[GEBR] = { xmlFilename = GEBR, price = 80000, name = "Gebrauchttraktor", species = "vehicle", categoryName = "tractorsm" }
    g_storeManager.items[KLEIN] = { xmlFilename = KLEIN, price = 40000, name = "Kleintraktor", species = "vehicle", categoryName = "tractorss" }
    g_storeManager.items[PFLUG] = { xmlFilename = PFLUG, price = 10000, name = "Pflug", species = "vehicle", categoryName = "plows" }
end

local function fahrzeug(farmId, uid, xml, wert, motor)
    local v = { configFileName = xml, ownerFarmId = farmId, propertyState = VehiclePropertyState.OWNED, uniqueId = uid,
        sellPrice = wert, price = wert, damage = 0 }
    if motor then v.spec_motorized, v.spec_drivable = {}, {} end
    function v:getSellPrice() return self.sellPrice end
    function v:getPrice() return self.price end
    function v:getOwnerFarmId() return self.ownerFarmId end
    function v:getName() return g_storeManager.items[self.configFileName].name end
    function v:getFullName() return self:getName() end
    function v:getDamageAmount() return self.damage end
    function v:setDamageAmount(a) self.damage = a end
    function v:getRepairPrice() return self.sellPrice * 0.3 * self.damage end
    function v:delete()
        self.isDeleted = true
        for i, x in ipairs(g_currentMission.vehicleSystem.vehicles) do
            if x == self then table.remove(g_currentMission.vehicleSystem.vehicles, i) break end
        end
    end
    table.insert(g_currentMission.vehicleSystem.vehicles, v)
    return v
end

local function hofrechte()
    f1, f2 = g_farmManager:getFarmById(1), g_farmManager:getFarmById(2)
    f1.userIdToPlayer = { [11] = { isFarmManager = true }, [12] = { isFarmManager = false } }
    f2.userIdToPlayer = { [21] = { isFarmManager = true }, [22] = { isFarmManager = false } }
    function g_farmManager:getFarmByUserId(userId)
        for _, farm in ipairs({ f1, f2 }) do
            if farm.userIdToPlayer[userId] ~= nil then return farm end
        end
        return nil
    end
end

-- Anna: Hofleiterin Hof 1 (alle Rechte). Ben: Helfer Hof 1 ohne Geld, Kauf und Verkauf. Cora: Hofleiterin Hof 2.
-- Dirk: Hof 2, darf Geld ueberweisen, aber keine Fahrzeuge verkaufen. Keiner ist Server-Admin.
local RECHTE = {
    anna = { farm = 1, userId = 11 },
    ben = { farm = 1, userId = 12, verboten = { transferMoney = true, sellVehicle = true, buyVehicle = true } },
    cora = { farm = 2, userId = 21 },
    dirk = { farm = 2, userId = 22, verboten = { sellVehicle = true } },
}

local function verbinde(name)
    local r = RECHTE[name]
    local conn = Stub.newConnection(r.farm, false)
    conn.userId, conn.uid, conn.verboten = r.userId, name, r.verboten
    spieler[name] = conn
    Stub.join(conn)
    return conn
end

-- ------------------------------------------------------------------ Geld auf den Cent
local function haken()
    local function merke(farmId, betrag) hwBuch[farmId] = (hwBuch[farmId] or 0) + betrag end
    local book, rueck = HW.money.book, HW.money.bookRueck
    HW.money.book = function(farmId, betrag, art)
        local x = book(farmId, betrag, art)
        merke(farmId, x)
        return x
    end
    HW.money.bookRueck = function(farmId, betrag, art)
        local x = rueck(farmId, betrag, art)
        merke(farmId, x)
        return x
    end
end

local function zaehleBuchungen()
    for id = 1, 2 do
        local farm = g_farmManager:getFarmById(id)
        for i = (gelesenBis[id] or 0) + 1, #farm.booked do gebucht[id] = (gebucht[id] or 0) + farm.booked[i].amount end
        gelesenBis[id] = #farm.booked
    end
end

-- Konto fuer das Szenario setzen (zaehlt nicht als Buchung)
local function setze(farmId, betrag)
    zaehleBuchungen()
    local farm = g_farmManager:getFarmById(farmId)
    start[farmId] = start[farmId] + (betrag - farm.money)
    farm.money = betrag
end

local function summeHW(farmId)
    local s = 0
    for _, jahr in pairs(HW.money.jahr[farmId] or {}) do
        for art, v in pairs(jahr) do
            if type(v) == "number" then s = s + v end
        end
    end
    return s
end

local function pruefeGeld(wann)
    zaehleBuchungen()
    for id = 1, 2 do
        local ist = g_farmManager:getFarmById(id).money
        local soll = start[id] + (gebucht[id] or 0)
        T.ok(math.abs(ist - soll) < 0.005, string.format("%s: Hof %d Konto %.2f = Anfang + Buchungen %.2f", wann, id, ist, soll))
        T.ok(math.abs(summeHW(id) - (hwBuch[id] or 0)) < 0.005,
            string.format("%s: Hof %d Jahressummen %.2f = Buchungen der Mod %.2f", wann, id, summeHW(id), hwBuch[id] or 0))
    end
end

local function pruefeLog(wann)
    for zeile in string.gmatch(modLog(), "[^\n]+") do
        local schlecht = string.find(zeile, "wirft", 1, true) or string.find(zeile, "attempt to", 1, true)
            or string.find(zeile, "stack traceback", 1, true)
        if schlecht then T.ok(false, wann .. ": Fehler im Log: " .. zeile) return end
    end
    T.eq(HW.state(), "normal", wann .. ": Zustand normal")
end

-- neue Meldungen aller Verbindungen einsammeln
local function sammle(monat)
    for name, conn in pairs(spieler) do
        for i = (conn.gelesen or 0) + 1, #conn.sent do
            local p = conn.sent[i]
            if p.className == "HWNoticeEvent" then
                sent[#sent + 1] = { wer = name, farm = p.event.farmId, stufe = p.event.stufe, key = p.event.textKey,
                    packet = p, monat = monat }
            end
        end
        conn.gelesen = #conn.sent
    end
end

local monatsFenster = {}      -- Fenster, die WAEHREND eines Monatswechsels kamen
local schritt = 0
local function monat(einnahme1, einnahme2)
    schritt = schritt + 1
    if einnahme1 then Bank.einnahme(1, einnahme1) end
    if einnahme2 then Bank.einnahme(2, einnahme2) end
    sammle(schritt - 1)
    Stub.nextMonth(1)
    Stub.update(16)
    local vorher = #sent
    sammle(schritt)
    local zaehler = {}
    for i = vorher + 1, #sent do
        local s = sent[i]
        if s.stufe == "sammel" then
            zaehler[s.wer] = (zaehler[s.wer] or 0) + 1
        elseif s.stufe == "fenster" then
            monatsFenster[#monatsFenster + 1] = s.key
        end
    end
    for wer, n in pairs(zaehler) do T.ok(n <= 1, "Monat " .. schritt .. ": hoechstens eine Sammelmeldung fuer " .. wer .. " (" .. n .. ")") end
    pruefeGeld("Monat " .. schritt)
    pruefeLog("Monat " .. schritt)
end

local function aktion(wer, name, args)
    local conn = spieler[wer]
    return AktionMitKauf(conn.farmId, name, args or {}, conn)
end
-- ueber das echte Ereignis vom Spieler-PC: Hof und Recht kommen aus der Verbindung
local function ereignis(wer, modul, name, args)
    local conn = spieler[wer]
    HWActionEvent.new(modul, name, HW.codec.encode(args or {})):run(conn)
end

-- BankCredit nimmt die Vorfaelligkeitsgebuehr aus den Bank-Einstellungen (LoanService.lua:325)
local function bcWieImSpiel()
    local LS = Stub.BC.LoanService
    local alt = LS.earlyRepayment
    function LS:earlyRepayment(loan, amount)
        Stub.bcPenalty = g_currentMission.bankSettings.earlyRepaymentPenalty
        return alt(self, loan, amount)
    end
    g_currentMission.bankSettings = { earlyRepaymentPenalty = 3.0 }
end

local function laden(o)
    o.alle, o.rl, o.pg, o.neueVorgaben = true, true, true, true
    o.testVersion = false      -- wie die fertige Version: keine Testhilfen
    o.beforeMod = spielAttrappe
    reloadMod(o)
    bcWieImSpiel()
end

local function hallo()
    g_currentMission.getMoney = function(self, farmId) return FSBaseMission.getMoney(self, farmId) end
    B, V, mgr = HWBank, HWBank.verzug, Bank.mgr()
    haken()
    for _, name in ipairs({ "anna", "ben", "cora", "dirk" }) do verbinde(name) end
end

-- ------------------------------------------------------------------ Aufbau
laden({})
artikel()
hofrechte()
Stub.start()
artikel()
hallo()
Bank.ohneEinfuehrung()
Stub.einfuehrungAus()
HW.settings.setOn("B4", false)
Bank.kunde(1, 30000, 3)
Bank.kunde(2, 10000, 3)
g_currentMission.vehicleSystem.vehicles = {}
local ackerTraktor = fahrzeug(1, "v1", NEU, 90000, true)
fahrzeug(2, "c1", KLEIN, 30000, true)
fahrzeug(2, "c2", KLEIN, 25000, true)
local letzterTraktor = fahrzeug(2, "c3", NEU, 70000, true)
fahrzeug(2, "c4", PFLUG, 8000, false)
g_farmlandManager = g_farmlandManager or { farmlands = {} }
g_farmlandManager.getFarmlands = function() return { [1] = { id = 1, price = 400000 } } end
g_farmlandManager.getFarmlandOwner = function(_, id) return id == 1 and 1 or 0 end
f1.money, f2.money = 400000, 90000
start[1], start[2] = f1.money, f2.money
f1.booked, f2.booked = {}, {}
monat(30000, 10000)

-- ------------------------------------------------------------------ Finanzierung neu, Rechte
local vorBen = f1.money
T.ok(not aktion("ben", "fz_antrag", { xml = NEU, anzahlung = 20, monate = 48, cfg = {} }), "Ben darf nicht finanzieren")
T.eq(f1.money, vorBen, "und es wurde nichts gebucht")
local vorNeu = f1.money
T.ok(aktion("anna", "fz_antrag", { xml = NEU, anzahlung = 20, monate = 48, cfg = {} }), "Anna finanziert neu")
local st1 = B.hof(1)
T.eq(#st1.fz, 1, "ein Vertrag")
T.ok(math.abs((vorNeu - f1.money) - (20000 + (st1.fz[1].preis == 100000 and 0 or 0))) <= 1500, "vom Konto gehen nur Anzahlung und Gebuehr: " .. (vorNeu - f1.money))
T.eq(st1.fz[1].betrag, 80000, "Kredit 80.000")
pruefeGeld("nach Finanzierung neu")

-- Hof 2 finanziert einen kleinen Traktor
T.ok(aktion("cora", "fz_antrag", { xml = KLEIN, anzahlung = 30, monate = 36, cfg = {} }), "Cora finanziert")
local st2 = B.hof(2)
T.eq(#st2.fz, 1, "Vertrag Hof 2")
monat(30000, 10000)

-- ------------------------------------------------------------------ gebraucht
g_currentMission.vehicleSaleSystem.items = { { id = 7, xmlFilename = GEBR, price = 52000, configurations = {}, boughtConfigurations = {},
    age = 20, damage = 0.2, wear = 0.3, operatingTime = 3600000, isGenerated = true } }
T.ok(aktion("anna", "fz_antrag", { xml = GEBR, anzahlung = 30, monate = 36, cfg = {}, sale = { id = 7, preis = 52000, op = 3600000 } }), "gebraucht finanziert")
T.eq(#st1.fz, 2, "zweiter Vertrag")
T.eq(st1.fz[2] and st1.fz[2].preis, 52000, "Preis des Angebots")
T.eq(#g_currentMission.vehicleSaleSystem.items, 0, "Angebot weg")
monat(30000, 10000)

-- ------------------------------------------------------------------ Hofkredit
-- DARLEHEN 1.2.0: Zweck Maschinen (2) gibt es nicht mehr; Betriebsmittel hat keine Zweckbindung
T.ok(aktion("anna", "hk_antrag", { zweck = 3, betrag = 50000, jahre = 3 }), "Hofkredit beantragt")
local vorHk = f1.money
aktion("ben", "hk_annehmen")
T.eq(f1.money, vorHk, "Ben kann nicht annehmen")
T.ok(aktion("anna", "hk_annehmen"), "Anna nimmt an")
T.ok(f1.money > vorHk + 45000 and f1.money <= vorHk + 50000, "Auszahlung abzueglich Gebuehr: " .. (f1.money - vorHk))
local hkNeu = 0
for _, loan in pairs(B.kredite(1, mgr.repository)) do if loan.amount == 50000 and not loan.paidOff then hkNeu = hkNeu + 1 end end
T.eq(hkNeu, 1, "der Hofkredit steht in BankCredits Bestand")
pruefeGeld("nach Hofkredit")
monat(30000, 10000)

-- ------------------------------------------------------------------ Dispo beim Einkaufen
HW.net.runAction("bank", "dispo_antrag", {}, 1, false, spieler.anna)
T.ok(st1.dispo.bewilligt, "Dispo bewilligt: " .. tostring(st1.antwort))
setze(1, 2000)
local kauf = BuyHandToolEvent.new({ price = 5000, ownerFarmId = 1 })
kauf:run(spieler.anna)
T.ok(kauf.handToolBuyData.ok, "Einkauf im Dispo geht")
T.eq(f1.money, -3000, "Konto echt im Minus")
T.eq(g_currentMission:getMoney(1), -3000, "ausserhalb der Pruefung der echte Stand")
pruefeGeld("nach Dispo-Kauf")
setze(1, 300000)
monat(30000, 10000)

-- ------------------------------------------------------------------ Versicherung und Hagel
ereignis("ben", "core", "plan", { "btr_versicherung", "voll" })
T.ok(HW.plan.get(1, "btr_versicherung") ~= "voll", "Ben darf keine Versicherung waehlen")
ereignis("anna", "core", "plan", { "btr_versicherung", "voll" })
T.eq(HW.plan.get(1, "btr_versicherung"), "voll", "Anna waehlt Voll")
Stub.addFarmland(1, 1, 400000)
Stub.addFeld(1, 20, 3, 8, 600, 100, 12)
g_farmlandManager.farmlands = g_farmlandManager.farmlands or {}
monat(30000, 10000)
local function artSumme(art)
    local x = 0
    for _, jahr in pairs(HW.money.jahr[1] or {}) do x = x + (tonumber(jahr[art]) or 0) end
    return x
end
do
    local schadenVor = artSumme("btr_schaden")
    -- die Fruchtarten der Wetter-Attrappe (die RedTape-Attrappe ueberschreibt sie mit Gras)
    g_fruitTypeManager = { getFruitTypeByIndex = function(_, i) return Stub.fruechte[i] end }
    HW.settings.set("V1", "hagelTreffer", 100)     -- jedes empfindliche Feld wird getroffen
    local tag = (g_currentMission.environment.currentMonotonicDay or 10) + 40
    g_currentMission.environment.weather.forecastItems = {}
    Stub.wetterZeit(tag, 8)
    Stub.wetterInstanz("SUN", tag, 0, 14, 1)
    Stub.wetterInstanz("HAIL", tag, 14, 2, 3)
    Stub.wetterInstanz("SUN", tag, 16, 8, 1)
    HWBtr.Wetter.start()
    Stub.wetterVor(tag, 14.5)
    Stub.update(16)
    Stub.update(5000)
    T.ok(artSumme("btr_schaden") < schadenVor, "Hagel kostet Geld: " .. (artSumme("btr_schaden") - schadenVor))
    T.ok(artSumme("btr_auszahlung") > 0, "Versicherung Voll erstattet: " .. artSumme("btr_auszahlung"))
    pruefeGeld("nach Hagel")
end
monat(30000, 10000)

-- ------------------------------------------------------------------ Hofwechsel
local ben = spieler.ben
g_currentMission.connectionsToPlayer[ben].farmId = 2
ben.farmId = 2
Stub.update(16)
local vorZwei = f2.money
T.ok(not aktion("ben", "fz_rueckstand"), "Ben (ohne Geldrecht) nach Hofwechsel: nichts")
T.eq(f2.money, vorZwei, "nichts gebucht")
monat(30000, 10000)
g_currentMission.connectionsToPlayer[ben].farmId = 1
ben.farmId = 1
Stub.update(16)
monat(30000, 10000)

-- ------------------------------------------------------------------ Zahlungsausfall Hof 2 bis zur Verwertung
local restVorher = st2.fz[1].rest
setze(2, -60000)
for _ = 1, 3 do monat(30000) end
T.ok(V.stufe(st2) >= 2, "Mahnung: Stufe " .. V.stufe(st2))
T.ok(HW.facts.get("kreditsperre", 2), "kein neues Geschaeft")
T.ok(not aktion("cora", "fz_antrag", { xml = KLEIN, anzahlung = 50, monate = 36, cfg = {} }), "Antrag abgelehnt")

-- ------------------------------------------------------------------ Speichern und Laden mittendrin
do
    sammle(schritt)
    zaehleBuchungen()
    Stub.save()
    local monatJetzt, repo = HW.month(), mgr.repository
    local darlehen, ids = {}, repo.nextId
    for _, l in pairs(repo:getActive()) do darlehen[#darlehen + 1] = l end
    local hist = mgr.incomeTracker.history
    local fahrzeuge, verkauf = g_currentMission.vehicleSystem.vehicles, g_currentMission.vehicleSaleSystem.items
    local geld1, geld2 = f1.money, f2.money
    local vertraege1, rest1 = #B.hof(1).fz, B.hof(1).fz[1].rest
    local stufe2, plan = V.stufe(B.hof(2)), HW.plan.get(1, "btr_versicherung")
    local wichtig = #HW.notices(2)
    local fm = g_farmlandManager
    laden({ keepFiles = true })
    g_currentMission.environment.currentPeriod = ((monatJetzt - 3) % 12) + 1
    g_currentMission.environment.currentYear = math.floor((monatJetzt - 3) / 12) + 1
    g_currentMission.vehicleSystem.vehicles = fahrzeuge
    g_currentMission.vehicleSaleSystem.items = verkauf
    g_farmlandManager = fm
    hofrechte()
    f1.money, f2.money = geld1, geld2
    gelesenBis = {}
    local vorherLaden = Mission00.loadMission00Finished
    Mission00.loadMission00Finished = function(...)
        vorherLaden(...)
        local r = g_currentMission.bankManager.repository
        for _, l in ipairs(darlehen) do r:add(l) end
        r.nextId = ids
        g_currentMission.bankManager.incomeTracker.history = hist
    end
    artikel()
    Stub.start()
    artikel()
    spieler = {}
    hallo()
    st1, st2 = B.hof(1), B.hof(2)
    T.eq(HW.month(), monatJetzt, "gleicher Monat")
    T.eq(#st1.fz, vertraege1, "Vertraege Hof 1 da")
    T.eq(st1.fz[1].rest, rest1, "Restschuld gleich")
    T.eq(V.stufe(st2), stufe2, "Mahnstufe Hof 2 gleich")
    T.eq(HW.plan.get(1, "btr_versicherung"), plan, "Jahresplanung gleich")
    T.eq(#HW.notices(2), wichtig, "gespeicherte Meldungen gleich")
    pruefeGeld("nach dem Laden")
    pruefeLog("nach dem Laden")
end

for _ = 1, 5 do monat(30000) end
local verwertet = 0
for _, name in ipairs({ "c1", "c2", "c4" }) do
    if HW.vehicles.find(2, name) == nil then verwertet = verwertet + 1 end
end
T.ok(verwertet >= 1, "Verwertung: mindestens ein nicht finanziertes Fahrzeug abgeholt (" .. verwertet .. ")")
local zug = 0
for _, v in ipairs(g_currentMission.vehicleSystem.vehicles) do
    if v.ownerFarmId == 2 and HW.vehicles.istZugfahrzeug(v) then zug = zug + 1 end
end
T.ok(zug >= 1, "das letzte Zugfahrzeug bleibt (" .. zug .. ")")

-- ------------------------------------------------------------------ Erholung
setze(2, 200000)
monat(30000, 10000)
aktion("dirk", "fz_rueckstand")
for _ = 1, 3 do monat(30000, 15000) end
T.eq(V.stufe(st2), 0, "erholt: Mahnstufe 0")
T.ok(V.rueckSumme(st2) == 0, "kein Rueckstand")
T.ok(f2.money >= 0, "Konto Hof 2 im Plus: " .. f2.money)

-- Sondertilgung und Abloesung (Hof 1), kostenlos
local hk = nil
for _, loan in pairs(B.kredite(1, mgr.repository)) do
    if loan.type ~= 3 and not loan.paidOff then hk = loan end
end
if hk ~= nil then
    setze(1, 200000)
    local vorSonder, restSonder = f1.money, hk.restAmount
    T.ok(aktion("anna", "hk_sonder", { id = hk.id, betrag = 5000 }), "Sondertilgung")
    T.ok(math.abs((vorSonder - f1.money) - 5000) < 0.01, "genau 5.000, keine Gebuehr: " .. (vorSonder - f1.money))
    T.ok(math.abs((restSonder - hk.restAmount) - 5000) < 0.01, "Restschuld sinkt genau um 5.000")
    pruefeGeld("nach Sondertilgung")
end
while schritt < 24 do monat(30000, 12000) end
T.eq(schritt, 24, "24 Monate")

-- ------------------------------------------------------------------ Meldungen und Fenster
for _, key in ipairs(monatsFenster) do
    T.ok(string.find(key, "hw_bankv_vz_3", 1, true) == 1, "Fenster am Monatswechsel nur bei der letzten Warnung: " .. tostring(key))
end

-- ------------------------------------------------------------------ Abbau
local minusVor = { f1.money < 0, f2.money < 0 }
local text = HW.main.teardown()
T.ok(type(text) == "string" or type(text) == "table", "Abbau laeuft")
zaehleBuchungen()
T.ok((f1.money >= 0 or minusVor[1]) and (f2.money >= 0 or minusVor[2]), "der Abbau bringt kein Konto ins Minus")
for id = 1, 2 do
    local ist = g_farmManager:getFarmById(id).money
    T.ok(math.abs(ist - (start[id] + (gebucht[id] or 0))) < 0.005, "nach dem Abbau stimmt Hof " .. id)
end
for zeile in string.gmatch(modLog(), "[^\n]+") do
    if string.find(zeile, "attempt to", 1, true) or string.find(zeile, "stack traceback", 1, true) then T.ok(false, "Abbau: " .. zeile) end
end
sammle(schritt + 1)

-- ------------------------------------------------------------------ Spieler-PC: nie zwei Fenster gleichzeitig
do
    local pakete = {}
    for _, s in ipairs(sent) do
        if s.wer == "cora" or s.wer == "anna" then pakete[#pakete + 1] = s end
    end
    reloadMod({ server = false, dedicated = false, alle = true })
    local offen, doppelt, gezeigt = false, 0, 0
    InfoDialog = { INSTANCE = { isOpen = false } }
    InfoDialog.show = function()
        if InfoDialog.INSTANCE.isOpen then doppelt = doppelt + 1 end
        InfoDialog.INSTANCE.isOpen = true
        offen = true
        gezeigt = gezeigt + 1
    end
    Stub.start()
    local fensterNeu = 0
    for i, s in ipairs(pakete) do
        if s.stufe == "fenster" then fensterNeu = fensterNeu + 1 end
        g_currentMission.ownFarmId = s.farm > 0 and s.farm or 1
        Stub.deliver(s.packet, Stub.serverConnection)
        Stub.update(16)
        if i % 7 == 0 and offen then InfoDialog.INSTANCE.isOpen, offen = false, false; Stub.update(16) end
    end
    for _ = 1, 100 do
        InfoDialog.INSTANCE.isOpen = false
        Stub.update(16)
    end
    T.eq(doppelt, 0, "nie zwei Fenster gleichzeitig")
    T.ok(fensterNeu == 0 or gezeigt >= 1, "Fenster werden gezeigt: " .. gezeigt .. " von " .. fensterNeu)
    T.eq(#HW.net.windows, 0, "die Warteschlange ist am Ende leer")
    for zeile in string.gmatch(modLog(), "[^\n]+") do
        if string.find(zeile, "wirft", 1, true) then T.ok(false, "Spieler-PC: " .. zeile) end
    end
end
