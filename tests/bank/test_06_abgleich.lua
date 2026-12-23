-- Bank: Server und Client rechnen dasselbe. BankCredits Kreditassistent rechnet Rahmen, Zins und Zusage auf
-- dem CLIENT (TakeLoanWizard.lua:212, 375), der Server rechnet beim Auszahlen neu und lehnt bei Abweichung
-- stumm ab (LoanRequestEvent.lua:74). Der Test spielt dieselbe Lage auf beiden Seiten durch; vom Server zum
-- Client reisen nur die Zustaende "core" und "bank" ueber die Leitung.

local ANFRAGEN = { { 100000, 60 }, { 100000, 120 }, { 50000, 60 }, { 450000, 60 }, { 20000, 12 }, { 600000, 240 } }

-- BankCredits eigener Bestand, wie BankCredit selbst ihn abgleicht (BankSyncEvent): auf beiden Seiten gleich
local function bcLage()
    Stub.assets[1] = 2000000
    Bank.kredit(1, 150000, 60)
    Bank.mgr().incomeTracker.history[1] = { [11] = 40000, [12] = 20000, [13] = 30000 }
end

-- alles, was der Kreditassistent anzeigt bzw. der Server beim Auszahlen prueft
local function rechne()
    local mgr = Bank.mgr()
    local res = {
        hofgrenze = mgr.bankService:getConcentrationLimit(),
        rahmen = mgr.creditService:getBorrowerLimit(1, mgr.repository),
        limit = mgr.creditService:getEffectiveLimit(1, mgr.bankService:getAvailableCapacity(), mgr.repository, mgr.bankService),
        sicherheiten = mgr.creditService:getLiquidatedAssets(1, mgr.repository),
    }
    for i, a in ipairs(ANFRAGEN) do
        local check = mgr.loanService:canDisburse(1, a[1], 1, a[2])
        res["ok" .. i] = check.ok
        res["grund" .. i] = check.reason or ""
        res["zins" .. i] = check.evaluation and check.evaluation.effectiveRate or -1
        res["betrag" .. i] = check.evaluation and check.evaluation.effectiveAmount or -1
    end
    return res
end

local function gleich(a, b, text)
    local n = 0
    for key, v in pairs(a) do
        T.eq(b[key], v, text .. ": " .. key)
        n = n + 1
    end
    for key in pairs(b) do
        if a[key] == nil then T.ok(false, text .. ": Feld nur auf einer Seite: " .. key) end
    end
    return n
end

local function pakete(conn, modulId)
    local list = {}
    for _, p in ipairs(conn.sent) do
        if p.className == "HWStateEvent" and p.event.modulId == modulId then list[#list + 1] = p end
    end
    return list
end
local function letztes(conn, modulId) local l = pakete(conn, modulId); return l[#l] end

-- ================================================================== Server
reloadMod{}
Stub.start()
Bank.ohneEinfuehrung()
bcLage()
local B = HWBank
local st = B.hof(1)
-- Mit B9 gibt es neue Kredite nur bei unserer Bank (Haken lehnt BankCredits Antrag ab, unten geprueft). Fuer den
-- Abgleich der uebrigen Haken ist B9 hier aus.
HW.settings.setOn("B9", false)
Bank.kunde(1, 17777, 3)                 -- Einstufung gut; 17.777 Umsatz im Monat (auffaellige Zahl, siehe unten)
T.eq(st.bon.hkLuft, 4294, "Ausgangslage: Luft fuer neue Hofkredit-Raten")
st.festgeld[1] = { id = 1, betrag = 50000, laufzeit = 12, start = 3, ende = 15, satz100 = 250 }
local conn = Stub.newConnection(1, false)
local fremd = Stub.newConnection(2, false)
Stub.join(conn)
Stub.join(fremd)
B.sende(1)
T.ok(#pakete(conn, "bank") >= 1, "Hof 1 bekommt den Bank-Zustand")
for _, p in ipairs(pakete(fremd, "bank")) do
    T.ok(p.event.farmId ~= 1, "Hof 2 bekommt den Zustand von Hof 1 nicht")
end
local S1 = rechne()
T.ok(S1.ok1 == true, "Server: 100.000 auf 5 Jahre wird zugesagt")
T.ok(S1.zins1 < 3.5, "Server: Einstufung gut macht den Kredit guenstiger")
local W = { core1 = letztes(conn, "core"), bank1 = letztes(conn, "bank"), S1 = S1 }

-- die Regel reist nicht als lesbarer Text im Menue-Zustand
local menu = HW.menu.encode(1)
T.ok(string.find(menu, "17777", 1, true) == nil, "Menue-Zustand enthaelt die Einnahmen laut Bank nicht")
T.ok(string.find(menu, "4294", 1, true) == nil, "Menue-Zustand enthaelt die Luft fuer Hofkredite nicht")
T.ok(string.find(menu, "hw_bank_note_3", 1, true) ~= nil, "Menue-Zustand nennt die Einstufung in Worten")
-- die Zahlen der Bank reisen nicht mit den Einstellungen zum Spieler-PC
local kern = HW.settings.encodeCore()
T.ok(string.find(kern, "bon_", 1, true) == nil, "Zustand core enthaelt keine Einstellung der Bonitaet")
T.ok(string.find(kern, "ueberzugMax", 1, true) ~= nil or next(HW.settings.values) == nil, "andere Einstellungen reisen weiter mit")
T.ok(string.find(menu, "quote", 1, true) == nil, "Menue-Zustand nennt keine Quote")

-- Kreditsperre
st.mahn.stufe = 2
B.sende(1)
W.bank2, W.S2 = letztes(conn, "bank"), rechne()
T.ok(W.S2.ok1 == false, "Server: Kreditsperre lehnt ab")
st.mahn.stufe = 0
-- hwSet B6 aus (Zustand "core") - der Bank-Zustand bleibt, wie er ist
B.sende(1)
HW.settings.setOn("B6", false)
W.bank3, W.core3, W.S3 = letztes(conn, "bank"), letztes(conn, "core"), rechne()
T.near(W.S3.rahmen, 2000000 + 50000 * 0.8 - 150000 + Bank.mgr().incomeTracker:getSafeAvgIncome(1) * 24, "Server: B6 aus - Rahmen wie BankCredit (mit Festgeld als Sicherheit)")
-- Einstellung geaendert: Quote und Obergrenze
HW.settings.setOn("B6", true)
Bank.ohneEinfuehrung()
Bank.kunde(1, 40000, 3)
B.sende(1)
HW.settings.set("B1", "hofAnteil", 40)
W.bank4, W.core4, W.S4 = letztes(conn, "bank"), letztes(conn, "core"), rechne()
T.ok(W.S4.ok4 == true, "Server: mit mehr Umsatz geht der grosse Kredit")
T.eq(W.S4.hofgrenze, 2000000, "Server: Obergrenze 40 %")
-- negatives Konto
Bank.setzeKonto(1, -30000)
W.S5 = rechne()
T.eq(W.S5.sicherheiten, 2000000 + 40000 - 30000, "Server: Minus mindert die Sicherheiten")
WIRE_BANK = W

-- mit B9: BankCredits eigener Antrag wird abgelehnt (neue Kredite nur auf unserer Seite "Hofkredite")
HW.settings.setOn("B9", true)
local gesperrt = Bank.mgr().loanService:canDisburse(1, 20000, 1, 60)
T.ok(gesperrt.ok == false and gesperrt.hw == "neu_gesperrt", "Server: BankCredits eigener Antrag ist gesperrt")

-- ================================================================== Client
reloadMod{ server = false }
Stub.start()
bcLage()
B = HWBank
W = WIRE_BANK
T.ok(not HW.isServer(), "jetzt auf dem Client")
for _, h in ipairs(B.HAKEN) do
    T.ok(HW.hooks.isWrapped(Stub.BC[h[1]], h[2]), "Client: Haken sitzt: " .. h[1] .. "." .. h[2])
end
T.eq(B.sicht(1), nil, "Client vor dem ersten Zustand: keine Sicht")
local vorher = rechne()
T.ok(vorher.rahmen ~= W.S1.rahmen, "ohne Zustand rechnet der Client wie BankCredit (darum sendet der Server sofort beim Beitritt)")

Stub.deliver(W.core1, Stub.serverConnection)
Stub.deliver(W.bank1, Stub.serverConnection)
T.eq(B.sicht(1).stufe, 3, "Client: Einstufung angekommen"); T.eq(B.sicht(1).hkLuft, 4294, "Client: Luft fuer Hofkredite angekommen"); T.eq(B.sicht(1).festgeld, 50000, "Client: Festgeldsumme angekommen")
T.eq(next(B.farms), nil, "Client fuehrt keinen eigenen Hof-Zustand")
local n = gleich(W.S1, rechne(), "Lage 1 (Einstufung gut, Auslastung, Festgeld)")
T.ok(n >= 28, "Lage 1: " .. n .. " Werte verglichen")

Stub.deliver(W.bank2, Stub.serverConnection)
gleich(W.S2, rechne(), "Lage 2 (Kreditsperre)")

Stub.deliver(W.bank3, Stub.serverConnection)
Stub.deliver(W.core3, Stub.serverConnection)
gleich(W.S3, rechne(), "Lage 3 (hwSet B6 aus, ohne Neuverbinden)")

Stub.deliver(W.bank4, Stub.serverConnection)
Stub.deliver(W.core4, Stub.serverConnection)
gleich(W.S4, rechne(), "Lage 4 (mehr Umsatz, Obergrenze 40 %)")

Bank.setzeKonto(1, -30000)      -- der Kontostand wird vom Spiel selbst abgeglichen
gleich(W.S5, rechne(), "Lage 5 (Konto im Minus)")

-- der Client bucht und fuehrt nichts
T.eq(HW.money.book(1, -100, "bank_sollzins"), 0, "Client bucht nie")
local geld = Bank.farm(1).money
Stub.nextMonth(2)
T.eq(Bank.farm(1).money, geld, "Monatswechsel auf dem Client: keine Buchung")
T.eq(next(B.farms), nil, "weiterhin kein Hof-Zustand auf dem Client")
T.ok(not HW.net.runAction("bank", "dispo_antrag", {}, 1, false, nil) or next(B.farms) == nil, "Aktionen laufen nicht auf dem Client")
-- kaputter oder leerer Zustand wirft nicht
HW.call("bank", "applyState", 1, "kaputt")
HW.call("bank", "applyState", 1, HW.codec.encode({ v = 1 }))
T.eq(B.sicht(1), nil, "leerer Zustand: keine Sicht, Haken rechnen wie BankCredit")
HW.call("bank", "applyState", 0, HW.codec.encode({ v = 1 }))
T.ok(not T.logHas("wirft"), "nichts hat geworfen")
