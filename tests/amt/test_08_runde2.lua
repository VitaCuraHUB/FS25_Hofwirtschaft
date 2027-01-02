-- Runde 2: A10 (Summen gehen auf), C4 (Steuer positiv), C5/C6 (Ueberschriften, Tabelle), B8, A7 (glatte Betraege)
local function setup()
    reloadMod{}
    Stub.start()
    Stub.amt.useLoop()
    Stub.amt.endIntro()
    Stub.amt.setMonth(39)
    g_farmManager:getFarmById(1).money = 1000000
end
local function find(rows, key)
    for _, r in ipairs(rows) do
        if type(r[1]) == "table" and r[1].key == key then return r end
    end
end

-- A10 mit den Zahlen aus tests/daten/altstand-0.4.93 (savegame11, zweites Jahr)
setup()
local jahr = HW.yearOf()
for _, a in ipairs({ "bank_festgeld", "bank_fz_anzahlung", "bank_fz_gebuehr", "bank_fz_tilgung", "bank_fz_zins",
    "bank_zinsertrag", "btr_praemie_masch" }) do
    if HW.money.kinds[a] == nil then
        local neutral = a == "bank_festgeld" or a == "bank_zinsertrag"
        HW.money.registerKind(a, { stat = a == "bank_fz_tilgung" and "bankLoanPrincipal" or "x" .. a, eigen = neutral or nil,
            tax = neutral and (a == "bank_zinsertrag" and "einnahme" or "neutral") or nil, bonitaet = neutral and false or nil,
            textKey = neutral and "x" or nil })
    end
end
HW.money.registerKind("probe_kosten", { stat = "vehicleRunningCost" })
HW.money.registerKind("probe_gutschrift", { stat = "vehicleRunningCost" })
HW.money.jahr[1] = { [jahr] = { bank_festgeld = -25000, bank_fz_anzahlung = -84250, bank_fz_gebuehr = -225,
    bank_fz_tilgung = -225143, bank_fz_zins = -1245, bank_zinsertrag = 637, btr_praemie_masch = -1001,
    probe_gutschrift = 360, probe_kosten = -1700 } }
Stub.amt.item(1, HW.month(), "harvestIncome", 1000)
local rows = HW.amt.report.rows(1)
local kopfK, kopfE = find(rows, "hw_amt_r_ab_hw_kosten"), find(rows, "hw_amt_r_ab_hw_einnahmen")
T.ok(kopfK ~= nil and kopfE ~= nil, "beide Summen da")
T.eq(kopfK[2].geld, -88421, "Kosten durch Hofwirtschaft")
local summeK, summeE, in_, posten = 0, 0, false, 0
for _, r in ipairs(rows) do
    local key = type(r[1]) == "table" and r[1].key or r[1]
    if key == "hw_amt_r_ab_hw" then in_ = true
    elseif in_ and key ~= "hw_amt_r_ab_hw_kosten" and key ~= "hw_amt_r_ab_hw_einnahmen" and type(r[2]) == "table" and r[2].geld ~= nil then
        posten = posten + 1
        if r[2].geld < 0 then summeK = summeK + r[2].geld else summeE = summeE + r[2].geld end
    end
end
T.eq(summeK, kopfK[2].geld, "Einzelposten Kosten ergeben die Summe")
T.eq(summeE, kopfE[2].geld, "Einzelposten Einnahmen ergeben die Summe")
T.ok(posten >= 5, "Posten einzeln genannt")

-- C5: Zwischenueberschriften
T.ok(find(rows, "hw_amt_r_ab_kopf_laufend").kopf, "Jahresabschluss ist Ueberschrift")
T.ok(find(rows, "hw_amt_r_ab_hw").kopf, "'Durch Hofwirtschaft' ist Ueberschrift")

-- C6: Nachweise als Ueberschrift, Antragsfenster als Tabellenzeile; B8
local g = HW.amt.grants.rows(1)
T.ok(find(g, "hw_amt_r_amt_kopf").kopf, "Nachweise sind Ueberschrift")
T.ok(find(g, "hw_amt_r_fenster") == nil, "keine Antragsfenster mehr")
local hoehe = find(g, "hw_amtf_r_hoehe")
T.ok(hoehe ~= nil and hoehe[2].geld == 50000, "Hoechstbetrag als Tabellenzeile")
Stub.amt.mahn[1] = 0
local gather = HW.amt.grants.gather
HW.amt.grants.gather = function(f, p) local i = gather(f, p) i.verwarnungen, i.mahnstufe = 3, 0 return i end
g = HW.amt.grants.rows(1)
local warn = find(g, "hw_amt_r_nw_verwarnung_offen")
T.ok(warn ~= nil and warn[1][1] == 3, "B8: nennt, was verlangt ist und was du hast")
T.ok(string.find(g_i18n:getText("hw_amt_r_nw_verwarnung_offen", HW.modName), "Keine offenen Verwarnungen (ihr habt %s)", 1, true) ~= nil, "B8-Text")
HW.amt.grants.gather = gather

-- C4: Steuerbetraege positiv
HW.amt.S.berater[1] = { aktiv = true, jahr = 3, gezahlt = 1200, stufe = "ja" }
HW.amt.tax.prognose = function() return { bisher = 500, hochgerechnet = 1200, rest = 1000, monate = 5 } end
local p = HW.amt.report.prognoseRows(1)
T.eq(find(p, "hw_amt_r_prognose_bisher")[2].geld, 500, "bisher positiv")
T.eq(find(p, "hw_amt_r_prognose_jahr")[2].geld, 1200, "Jahr positiv")
T.eq(find(p, "hw_amt_r_prognose_rest")[2].geld, 1000, "Rest positiv")

-- A7: Honorar und Freibetrag mit Preisniveau glatt
HW.setIndex("btr", 1.024)
T.eq(HW.amt.tax.honorar("ja"), 1250, "Honorar 1229 -> 1250")
T.eq(HW.amt.tax.honorar("kanzlei"), 3050, "Honorar 3072 -> 3050")
