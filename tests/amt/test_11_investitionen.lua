-- Jahresabschluss und Bank ohne Investitionen (Wunsch 27.12.2026), mit den Zahlen aus Jahr 1 des Spielstands.
local function setup()
    reloadMod({})
    Stub.start()
    Stub.amt.useLoop()
    Stub.amt.endIntro()
    Stub.amt.setMonth(14)                           -- zweites Jahr, Monate 8 bis 12 sind Jahr 1
    g_farmManager:getFarmById(1).money = 1000000
end

local JAHR1 = { bankLoanInterest = -5831, bankLoanPrincipal = -9350, constructionCost = -172812, fieldPurchase = -277776,
    grantApplicationCost = -500, harvestIncome = 18989, hwBankFzAuszahlung = 309350, missionIncome = 86439,
    newAnimalsCost = -25311, newVehiclesCost = -42500, productionCosts = -1309, propertyIncome = 892,
    propertyMaintenance = -2085, purchaseBales = -6912, purchaseFertilizer = -7935, purchaseFuel = -692,
    purchaseSeeds = -5348, purchaseWater = -164, schemePayout = 4625, soldAnimals = 7180, soldBuildings = 23775,
    soldProducts = 9789, soldVehicles = 8499, vehicleLeasingCost = -4618, vehicleRunningCost = -100, wagePayment = -6167 }

local function buche(liste, monat)
    for stat, betrag in pairs(liste) do Stub.amt.item(1, monat, stat, betrag) end
end

local function geld(rows, key)
    for _, r in ipairs(rows) do
        if type(r[1]) == "table" and r[1].key == key then return type(r[2]) == "table" and r[2].geld or true end
    end
    return nil
end

setup()
buche(JAHR1, 10)
local eigene = { hwBankFzAuszahlung = "neutral" }
local z = HW.amt.rules.abschluss(Stub.RT.TaxSystemInstance().lineItems[1], 1, 12, eigene)
T.eq(z.betriebUmsatz, 123289, "Umsatz ohne Land-, Gebaeude- und Maschinenverkauf")
T.eq(z.invLand, 277776, "investiert: Land"); T.eq(z.invGebaeude, 149037, "Gebaeude, Verkauf gegengerechnet")
T.eq(z.invMaschinen, 34001, "Maschinen, Verkauf gegengerechnet"); T.eq(z.invTiere, 18131, "Tiere")
T.eq(z.betriebKosten, 43010, "laufende Kosten ohne Zinsen, Tiere bis zur Hoehe der Verkaeufe")
T.eq(z.betriebsergebnis, 80279, "Betriebsergebnis")
T.eq(z.umsatz, 155563, "bisheriges Feld umsatz unveraendert (mit Verkaeufen)")
T.eq(z.kosten, 560060, "bisheriges Feld kosten unveraendert")

local rows = HW.amt.report.rows(1)
T.eq(geld(rows, "hw_amt_r_ab_umsatz"), 123289, "Anzeige Umsatz")
T.eq(geld(rows, "hw_amt_r_ab_kosten"), -43010, "Anzeige laufende Kosten")
T.eq(geld(rows, "hw_amt_r_ab_betrieb"), 80279, "Anzeige Betriebsergebnis")
T.eq(geld(rows, "hw_amt_r_ab_inv_land"), 277776, "Anzeige Land"); T.eq(geld(rows, "hw_amt_r_ab_inv_tiere"), 18131, "Anzeige Tiere")
T.eq(geld(rows, "hw_amt_r_ab_zinsen"), -5831, "Zinsen")
T.eq(geld(rows, "hw_amt_r_ab_gewinn"), 79073, "bleibt nach Praemien, Zinsen, Steuern")
local hinweise = 0
for _, r in ipairs(rows) do
    if type(r[1]) == "table" and r[1].key == "hw_amt_r_ab_inv_steuer" then hinweise = hinweise + 1 end
    local text = HW.menu.cell(r[1])
    T.ok(string.find(text, "Verlust", 1, true) == nil, "kein Wort Verlust im Abschluss: " .. text)
end
T.eq(hinweise, 1, "der Hinweis auf den Steuer-Reiter steht einmal da")
local schnitt = {}
HW.amt.report.gewinnRows(1, schnitt)
T.eq(geld(schnitt, "hw_amt_r_prognose_gewinn_alt"), math.floor(80279 / 1 + 0.5), "Schnitt: Betriebsergebnis (ein Monat mit Buchungen)")

-- Bank: Tierkaeufe nur bis zur Hoehe der Verkaeufe
local bank = HW.amt.report.zahlen(1, 0, true)
T.eq(bank.umsatz, 123289, "Bank: Umsatz"); T.eq(bank.ergebnis, 79073, "Bank: Ergebnis (vorher 60942)")
HW.amt.beraterAktiv = function() return true end
local fakt = HW.facts.get("abschluss", 1, nil)
T.eq(fakt.gewinn, 79073, "Abschluss an die Bank"); T.eq(fakt.umsatz, 123289, "mit Umsatz")
local b = HW.facts.get("betriebszahlen", 1, nil)
T.eq(b.umsatz, 123289, "letzte zwoelf Monate: Umsatz"); T.eq(b.ergebnis, 80279, "und Betriebsergebnis")

-- RedTapes Posten bleiben, wie sie sind
local summe = 0
for _, item in ipairs(Stub.RT.TaxSystemInstance().lineItems[1][10]) do
    if item.statistic == "newAnimalsCost" or item.statistic == "fieldPurchase" then summe = summe + item.amount end
end
T.eq(summe, -303087, "Steuerposten unveraendert")

-- ein Ueberschuss aus dem Tierhandel zaehlt als Umsatz, nichts davon ist investiert
setup()
buche({ soldAnimals = 30000, newAnimalsCost = -10000 }, 10)
z = HW.amt.report.zahlen(1, 0, true)
T.eq(z.umsatz, 30000, "Verkaeufe im Umsatz"); T.eq(z.ergebnis, 20000, "Kaeufe bis zur Hoehe der Verkaeufe gegengerechnet")
T.eq(geld(HW.amt.report.rows(1), "hw_amt_r_ab_inv_tiere"), nil, "nichts investiert")

-- Tilgung und Kreditauszahlung: weder Umsatz noch Kosten
setup()
buche({ harvestIncome = 1000, bankLoanPrincipal = -9350, hwBankFzAuszahlung = 309350 }, 10)
Stub.amt.item(1, 10, "bankLoanPrincipal", 50000)
z = HW.amt.rules.abschluss(Stub.RT.TaxSystemInstance().lineItems[1], 1, 12, eigene)
T.eq(z.betriebUmsatz, 1000, "nur die Ernte"); T.eq(z.betriebKosten, 0, "keine Kosten")
