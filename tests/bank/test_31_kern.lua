-- Bank 1.2.0, Abschnitt KERN: laufende Kosten, sauberer Umsatz, Startpaket in der Lage, Zutrauen, Gruender und
-- fruehes Reden. Die Abnahme ueber Jahre steht in test_30_langzeit.lua.
loadFileFn(MOD_ROOT .. "tests/bank/kauf_attrappe.lua")
local B, A, Q, f1, st, conn
local XML = "data/vehicles/test/k31.xml"

local function setup(o)
    o = o or {}
    reloadMod({})
    if o.neueWelt then
        g_currentMission.missionInfo.isValid = false
        for _, farm in ipairs(g_farmManager.farms) do farm.players = o.players and o.players[farm.farmId] or { { uniqueUserId = farm.farmId == 1 and "spieler-a" or "spieler-b" } } end
    end
    VFS = {}
    Stub.start()
    B, A, Q, f1 = HWBank, HWBank.akte, HWBankBonitaet, Bank.farm(1)
    g_storeManager.items[XML] = { xmlFilename = XML, price = 30000, name = "Geraet", species = "vehicle" }
    f1.money = 500000
    conn = Stub.newConnection(1, false)
    st = B.hof(1)
    B.finanz.liste(1)
    HW.settings.on.B4 = true
end
local function buche(betrag, statistik, farmId)
    g_currentMission:addMoney(betrag, farmId or 1, MoneyType.register(statistik, statistik), true, true)
end
local function akte() return A.von(1, st) end
local function lage(plus) return A.lage(1, st, Bank.mgr(), HW.month() + (plus or 1)) end

-- ------------------------------------------------------------------ K3 laufende Kosten am Konto
setup()
T.ok(B.tierHaken, "Haken an der Einkommenszaehlung")
local m = HW.month()
buche(-1000, "wagePayment"); buche(-500, "purchaseFuel"); buche(-2000, "newVehiclesCost"); buche(-300, "bankLoanInterest")
buche(-4000, "fieldPurchase"); buche(-600, "taxCost"); buche(-700, "transfer"); buche(900, "purchaseFuel")
T.eq(akte().kosten[m], 1500, "nur laufende Betriebskosten, keine Kaeufe von Maschinen und Land, kein Kredit, keine Steuer")
T.eq(akte().kostenSeit, m, "seit diesem Monat bekannt")
buche(-800, "wagePayment", 2)
T.eq(akte().kosten[m], 1500, "je Hof getrennt")
T.eq(A.von(2, B.hof(2)).kosten[m], 800, "der andere Hof hat seine eigenen")
-- die Quote ohne Abschluss kommt erst mit sechs bekannten Monaten aus den Kosten
setup()
for i = 1, 4 do Bank.einnahme(1, 20000); buche(-14000, "purchaseSeeds"); Stub.nextMonth(1) end
T.near(lage(0).q, 0.5, "vier Monate Kosten: noch die feste Quote", 0.001)
setup()
for i = 1, 8 do Bank.einnahme(1, 20000); buche(-14000, "purchaseSeeds"); Stub.nextMonth(1) end
T.near(lage(0).q, 0.30, "Quote aus den Kosten (70 % Kosten)", 0.005)
setup()
for i = 1, 8 do Bank.einnahme(1, 20000); buche(-2000, "purchaseSeeds"); Stub.nextMonth(1) end
T.near(lage(0).q, 0.5, "niedrige Kosten heben die Quote ohne Abschluss nicht ueber 50 %", 0.001)
setup()
for i = 1, 8 do Bank.einnahme(1, 20000); buche(-30000, "purchaseSeeds"); Stub.nextMonth(1) end
T.near(lage(0).q, 0.25, "Boden 25 %", 0.001)

-- ------------------------------------------------------------------ K4 sauberer Umsatz
g_fillTypeManager = g_fillTypeManager or {}
local altName = g_fillTypeManager.getFillTypeNameByIndex
g_fillTypeManager.getFillTypeNameByIndex = function(_, i) return ({ "WHEAT", "SEEDS" })[i] or "UNKNOWN" end
local function palette(typ)
    return { configFileName = "data/objects/bigBag/x.xml", typeName = "bigBag", spec_bigBag = {},
        spec_fillUnit = { fillUnits = { { fillType = typ, fillLevel = 1000 } } } }
end
T.ok(B.istHandelsware(palette(1)), "Weizen ist Handelsware")
T.ok(not B.istHandelsware(palette(2)), "Saatgut ist Betriebsmittel")
T.ok(not B.istHandelsware({}), "ohne Fuellung: keine Handelsware")
setup()
m = HW.month()
for i = 1, #HW.vehicles.zukauf do HW.vehicles.zukauf[i](1, 3000, { palette(1), palette(1), palette(2) }) end
T.eq(akte().ware[m], 2000, "zugekaufter Weizen: vom Umsatz abziehen")
T.eq(akte().kosten[m], 1000, "das Saatgut zaehlt als laufende Kosten")
buche(-500, "purchasePallets"); buche(-250, "purchaseBales")
T.eq(akte().ware[m], 2750, "Paletten- und Ballenkauf am Konto")
T.eq(akte().kosten[m], 1000, "und nicht zugleich als Kosten")
st.einnahmen[m] = 10000
T.eq(A.netto(akte(), A.reihe(st), m, m), 7250, "Umsatz ohne die zugekaufte Ware")
buche(-20000, "purchaseBales")
T.eq(A.netto(akte(), A.reihe(st), m, m), 0, "nie unter 0")
g_fillTypeManager.getFillTypeNameByIndex = altName
-- Bau-Zuschuss ist kein Umsatz
setup()
m = HW.month()
Bank.einnahme(1, 10000)
buche(5000, "grantReceived")
T.eq(akte().zuschuss[m], 5000, "Zuschuss vermerkt")
st.einnahmen[m] = 15000            -- so steht es in BankCredits Zaehlung
T.eq(A.einnahmen(st)[m], 10000, "Zuschuss abgezogen")
-- Tierhandel: netto ueber den Zeitraum, der Kauf loescht keine anderen Einnahmen
akte().tier[m], akte().tierVk = 8000, { [m] = 3000 }
st.einnahmen[m] = 18000            -- darin 3.000 aus Tierverkaeufen
T.eq(A.netto(akte(), A.einnahmen(st), m, m), 10000, "mehr gekauft als verkauft: kein Abzug")
akte().tierVk[m], st.einnahmen[m] = 9000, 24000
T.eq(A.netto(akte(), A.einnahmen(st), m, m), 11000, "nur der Ueberschuss aus dem Tierhandel zaehlt")

-- ------------------------------------------------------------------ K8 Startpaket in der Lage
setup({ neueWelt = true })
local D = B.darlehen
local def = D.paket("mittel")
local liste = D.liste(def, "acker")
T.ok(D.waehlen(1, { paket = "mittel", schwerpunkt = "acker", v1 = D.kritName(liste[1]) }, conn), "Startpaket mittel")
local l = lage()
local pak = nil
for _, v in ipairs(l.vertraege) do if v.paket then pak = v end end
T.ok(pak ~= nil, "Paketvertrag in der Lage")
T.eq(pak.rate, st.fz[1].rate, "mit der vollen Rate, auch in der tilgungsfreien Zeit")
local u, raten, rest = Q.bestand({ pak }, A.p())
T.near(u, 0, "nicht als ungedeckte Schuld", 1); T.eq(raten, st.fz[1].rate, "Rate zaehlt"); T.eq(rest, 0, "nicht im Deckel")
T.eq(l.maschinen, 0, "und nicht als Maschine der Fruehphase")

-- ------------------------------------------------------------------ K9 Zutrauen und sein Weg zum Spieler-PC
setup()
for i = 1, 26 do Bank.einnahme(1, 30000); Stub.nextMonth(1) end
T.ok((akte().zutrauen or 0) >= 100000, "starker Hof: Zutrauen " .. tostring(akte().zutrauen))
T.eq(B.sicht(1).zutrauen, akte().zutrauen, "Sicht auf dem Server")
local text = B.encodeState(1)
B.applyState(2, text)
T.eq(B.client[2].zutrauen, akte().zutrauen, "kommt beim Spieler-PC an")
local alt = akte().zutrauen
Stub.save()
reloadMod({ keepFiles = true }); Stub.start(); B, A = HWBank, HWBank.akte; st = B.hof(1)
T.eq(akte().zutrauenAlt, alt, "und der zuletzt genannte Stand bleibt nach dem Laden")
akte().stufe = 0
st.mahn.stufe = 4
A.rechne(1, st, Bank.mgr(), HW.month(), false)
T.eq(akte().zutrauen, 0, "bei Kreditsperre: 0")
-- alter Spielstand ohne die neuen Felder
setup()
local altStand = HW.codec.encode({ alter = 14, serie = 3, stufe = 2, zaehler = 0, eintraege = {}, beendet = {}, vertraege = {}, konto = {}, hk = {}, fg = {}, tier = {}, nReihe = {} })
local lesen = getXMLString
getXMLString = function() return altStand end
A.load(0, "hof", st)
getXMLString = lesen
A.rechne(1, st, Bank.mgr(), HW.month(), false)
T.ok(st.bon.kosten ~= nil and st.bon.auftrag ~= nil and st.bon.abZaehler == 0, "alte Akte: fehlende Felder mit Startwerten")

-- ------------------------------------------------------------------ K11 Gruender
local function mitglieder(a, b) return { [1] = { { uniqueUserId = a }, b and { uniqueUserId = b } or nil }, [2] = { { uniqueUserId = "spieler-z" } } } end
local function gruender(players, adminUid)
    setup({ neueWelt = true, players = players })
    if adminUid ~= nil then
        local c = Stub.newConnection(1, true)
        c.uid = adminUid
    end
    st.gruend.wer, st.gruend.nein = "", nil
    B.gruenderKonten = {}
end
gruender(mitglieder("admin-a", "frau-b"), "admin-a")
B.gruender.kennen(1, st)
T.eq(st.gruend.wer, "frau-b", "ein Admin ohne Geschaeft zaehlt nicht als Gruender")
T.eq(B.gruenderKonten["admin-a"], nil, "sein Recht bleibt ihm")
gruender(mitglieder("admin-a"), "admin-a")
B.gruender.kennen(1, st)
T.eq(st.gruend.wer, "", "nur der Admin auf dem Hof: noch niemand festgehalten")
gruender(mitglieder("admin-a", "frau-b"), "admin-a")
st.fz = { { id = 1, gr = 0, rest = 1000, rate = 100, name = "x" } }
B.gruender.kennen(1, st)
T.eq(st.gruend.wer, "admin-a,frau-b", "nach dem ersten Geschaeft zaehlen alle")
gruender(mitglieder("mann-a", "frau-b"))
B.gruenderKonten["mann-a"] = true
B.gruender.kennen(1, st)
T.eq(st.gruend.wer, "frau-b", "der eine hatte es schon: der Hof bekommt es ueber den anderen"); T.ok(not st.gruend.nein, "mit Recht")
gruender(mitglieder("mann-a", "frau-b"))
B.gruenderKonten["mann-a"], B.gruenderKonten["frau-b"] = true, true
B.gruender.kennen(1, st)
T.eq(st.gruend.nein, true, "beide hatten es schon: nichts")
-- zwei Hoefe, zwei Personen: jeder bekommt sein Startpaket
setup({ neueWelt = true })
D = B.darlehen
def = D.paket("mittel")
liste = D.liste(def, "acker")
local args = { paket = "mittel", schwerpunkt = "acker", v1 = D.kritName(liste[1]) }
local conn2 = Stub.newConnection(2, false)
conn.uid, conn2.uid = "spieler-a", "spieler-b"
T.ok(D.waehlen(1, args, conn), "Hof 1: Startpaket")
T.ok(D.waehlen(2, args, conn2), "Hof 2: eigenes Startpaket, ohne Admin")

-- ------------------------------------------------------------------ K12 frueh reden
setup()
A.gespraech(1, st)
T.eq(akte().gespraech[#akte().gespraech].frueh, true, "nichts offen: frueh geredet")
local p = A.p()
local _, frueh = Q.punkte({ gespraech = { { t = 0, frueh = true } } }, p)
local _, spaet = Q.punkte({ gespraech = { { t = 0 } } }, p)
T.near(frueh.gespraech, spaet.gespraech / 2, "kostet halb so viel", 0.001)
st.mahn.stufe = 1
A.gespraech(1, st)
T.eq(akte().gespraech[#akte().gespraech].frueh, nil, "mit Mahnung: voller Preis")
local function kuendigung(offenMonate)
    setup()
    Stub.nextMonth(1)
    A.kuendigung(1, st)
    local sperre = A.sperre
    A.sperre = function() return true end
    for i = 1, offenMonate do A.monat(1, st, Bank.mgr(), HW.month() + i - 1, true) end
    A.sperre = function() return false end
    A.monat(1, st, Bank.mgr(), HW.month() + offenMonate, true)
    A.sperre = sperre
    for _, e in ipairs(akte().eintraege) do if e.art == "k" then return e.frist end end
end
T.eq(kuendigung(1), 24, "Rueckstand schnell ausgeglichen: die Kuendigung verblasst in 24 Monaten")
T.eq(kuendigung(5), 36, "sonst 36")
