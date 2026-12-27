-- Zwei gleiche Hoefe, einer kauft fuer 560.000 Land, Gebaeude und Maschinen: gleiche Einstufung.
-- Dazu der Eintrag "Darauf schaut deine Bank".
local function lauf(investiert)
    reloadMod({ mit = "amt" })
    Stub.start()
    Stub.amt.useLoop()
    Stub.amt.endIntro()
    local farm = Bank.farm(1)
    farm.money = 2000000
    HW.plan.set(1, "steuerberater", "ja")
    local function buche(stat, betrag)
        farm:changeBalance(betrag, { statistic = stat })
        Stub.amt.item(1, HW.month(), stat, betrag)
    end
    for i = 1, 26 do
        Bank.einnahme(1, 10000)
        Stub.amt.item(1, HW.month(), "harvestIncome", 10000)
        buche("vehicleRunningCost", -4000)
        if investiert and i == 3 then
            buche("fieldPurchase", -277776)
            buche("constructionCost", -239724)
            buche("newVehiclesCost", -42500)
        end
        Stub.nextMonth(1)
    end
    local st = HWBank.farms[1]
    local m = HW.month()
    local l = HWBank.akte.lage(1, st, Bank.mgr(), m)
    return { stufe = st.bon.stufe, n = st.bon.n, umsatz = l.umsatz, kosten = l.kosten, gewinn = st.bon.gewinn,
        abUmsatz = st.bon.abUmsatz, zeilen = HWBank.zeilenSchaut(1) }
end

local ohne, mit = lauf(false), lauf(true)
T.ok(ohne.gewinn ~= nil and ohne.gewinn > 0, "der Abschluss ist bei der Bank angekommen: " .. tostring(ohne.gewinn))
for _, k in ipairs({ "stufe", "n", "umsatz", "kosten", "gewinn", "abUmsatz" }) do
    T.eq(mit[k], ohne[k], "mit Investitionen gleich: " .. k)
end
T.eq(mit.zeilen[1].text, "hw_bankv_row_schaut_umsatz", "Eintrag: Umsatz")
T.eq(mit.zeilen[1].w.geld, ohne.zeilen[1].w.geld, "gleicher Umsatz")
T.ok(mit.zeilen[2].w.geld > 0, "Betriebsergebnis trotz Investitionen im Plus")
T.eq(mit.zeilen[2].w.geld, ohne.zeilen[2].w.geld, "gleiches Betriebsergebnis")

-- der Eintrag reist mit dem Menue zum Spieler-PC
reloadMod({ mit = "amt" })
Stub.start()
Stub.amt.useLoop()
Stub.amt.item(1, HW.month() - 1, "harvestIncome", 5000)
Stub.amt.item(1, HW.month() - 1, "fieldPurchase", -90000)
local conn = Stub.newConnection(1, false)
Stub.nextMonth(1)
HW.menu.push(1)
local paket = nil
for _, p in ipairs(conn.sent) do
    if p.className == "HWStateEvent" and p.event.modulId == "menu" then paket = p end
end
T.ok(paket ~= nil, "Menue-Zustand geht an den Spieler")
local WIRE = paket
reloadMod({ mit = "amt", server = false })
Stub.start()
Stub.deliver(WIRE, Stub.serverConnection)
local sek = nil
for _, s in ipairs(HW.menu.get(1).sections) do
    if s.key == "bank:schaut" then sek = s end
end
T.ok(sek ~= nil, "Abschnitt kommt an")
T.eq(sek.reiter, "bank", "auf der Bankseite")
for _, r in ipairs(sek.rows) do T.ok(g_i18n.texts["FS25_Hofwirtschaft"][r.text] ~= nil, "Text vorhanden: " .. r.text) end
T.eq(sek.rows[1].w.geld, 5000, "Umsatz"); T.eq(sek.rows[2].w.geld, 5000, "Landkauf zaehlt nicht als Verlust")

-- ohne Amt gibt es den Eintrag nicht (nur Werte, die der Server wirklich hat)
reloadMod({})
Stub.start()
T.eq(#HWBank.zeilenSchaut(1), 0, "ohne Zahlen kein Eintrag")
