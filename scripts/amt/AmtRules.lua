-- FS25_Hofwirtschaft - Amt (Modul 3): Rechenlogik als reine Funktionen. Kein Spielzugriff, kein HW-Zugriff.
-- Alles hier ist offline testbar (tests/amt/test_01_regeln.lua). Nur ASCII, gueltig fuer Lua 5.1 und Luau.
-- Monate sind fortlaufende Monate wie RedTape.getCumulativeMonth(): Monat = Jahr*12 + Kalendermonat (1..12).

HW.amt = HW.amt or {}
HW.amt.rules = {}
local R = HW.amt.rules

local floor = math.floor

local function moyOf(m) return ((m - 1) % 12) + 1 end
local function yearOf(m) return floor((m - 1) / 12) end

R.moyOf = moyOf
R.yearOf = yearOf

-- ------------------------------------------------------------------ Zeit

-- Steuerjahr laut RedTape: April bis Maerz. Gezaehlt wird nach dem Kalenderjahr, in dem es beginnt.
function R.taxYear(m)
    if moyOf(m) >= 4 then return yearOf(m) end
    return yearOf(m) - 1
end

-- RedTape erstellt den Bescheid im April ueber die zwoelf Monate davor: statement.month ist der April.
function R.statementTaxYear(statementMonth)
    return R.taxYear(statementMonth - 1)
end

-- kleinster Monat NACH "monat", dessen Kalendermonat "moy" ist
function R.nextMonthWith(monat, moy)
    local delta = (moy - moyOf(monat)) % 12
    if delta == 0 then delta = 12 end
    return monat + delta
end

-- ------------------------------------------------------------------ Gebaeudezuschuss, Regel 2 (neue Antraege)

-- 35 % der ersten 100.000 und 20 % vom Rest, hoechstens "max" (mit Preisniveau vom Aufrufer)
R.FOERDER = { minPreis = 50000, anteil1 = 35, grenze = 100000, anteil2 = 20, max = 50000, antwortMonate = 2,
    nachfristMonate = 1, bauMonate = 12, pauseMonate = 3, haltMonate = 24, eigenProzent = 25 }

function R.zuschussNeu(preis, max)
    local f = R.FOERDER
    preis = math.max(0, preis or 0)
    local b = floor((f.anteil1 * math.min(preis, f.grenze) + f.anteil2 * math.max(0, preis - f.grenze)) / 100)
    return math.min(b, max or f.max)
end

-- Abriss oder Verkauf vor Ende der Haltefrist: anteilig fuer die Restmonate (0 gehalten = alles)
function R.rueckforderung(betrag, haltMonate, gehalten)
    local halt = math.max(1, haltMonate or 24)
    local rest = halt - math.max(0, gehalten or 0)
    if rest <= 0 then return 0 end
    return floor((betrag or 0) * math.min(rest, halt) / halt + 0.5)
end

-- ------------------------------------------------------------------ A3: Nachweise

-- in: { verwarnungen = n, mahnstufe = n (0 = keine Mahnung), konto = Euro, rahmen = freier Kreditrahmen,
--       bausumme = Euro, flaecheHa = Hektar eigenes Land }
-- cfg: { anteilProzent = 50, mindestHa = 5 }
-- Ergebnis: Liste { {id=, ok=, ist=, soll=, ...} } in fester Reihenfolge
function R.nachweise(inp, cfg)
    local list = {}
    local verw = inp.verwarnungen or 0
    local mahn = inp.mahnstufe or 0
    list[#list + 1] = { id = "verwarnung", ok = (verw == 0 and mahn == 0), verwarnungen = verw, mahnstufe = mahn }

    local soll = math.ceil((inp.bausumme or 0) * (cfg.anteilProzent or 50) / 100)
    local ist = math.max(0, floor(inp.konto or 0)) + math.max(0, floor(inp.rahmen or 0))
    list[#list + 1] = { id = "eigenanteil", ok = ist >= soll, ist = ist, soll = soll }

    local ha = floor((inp.flaecheHa or 0) * 10 + 0.5) / 10
    local minHa = cfg.mindestHa or 0
    list[#list + 1] = { id = "flaeche", ok = ha >= minHa, ist = ha, soll = minHa }
    return list
end

function R.offene(checks)
    local ids = {}
    for _, c in ipairs(checks) do
        if not c.ok then ids[#ids + 1] = c.id end
    end
    return ids
end

-- Entscheidung ueber einen Antrag.
-- st: { nachfristBis = nil | Monat }, grant: { assessmentMonth = Monat }, cfg: { nachfristMonate = 1 }
-- Ergebnis: { typ = "warten" | "zusage" | "nachfrist" | "ablehnung", bis = Monat (nur nachfrist), offen = {ids} }
function R.entscheide(st, grant, checks, monat, cfg)
    local faellig = st.nachfristBis or grant.assessmentMonth or 0
    if monat < faellig then return { typ = "warten", offen = {} } end
    local offen = R.offene(checks)
    if #offen == 0 then return { typ = "zusage", offen = offen } end
    local frist = cfg.nachfristMonate or 1
    if st.nachfristBis == nil and frist > 0 then
        return { typ = "nachfrist", bis = monat + frist, offen = offen }
    end
    return { typ = "ablehnung", offen = offen }
end

-- ------------------------------------------------------------------ A3: Aussicht (Bau-Zuschuss)

R.AUSSICHT = { anteilProzent = 25, grund = 30, min = 10, max = 90, sicherAb = 90, bestandAb = 50, frueherMonate = 24 }
R.PCT_MIN, R.PCT_MAX = 0.25, 0.45
R.THEMEN = { "tier", "acker", "verarbeitung", "sonst" }

-- storeItem.categoryName (klein geschrieben)
local KATEGORIE = {
    animalpens = "tier", beehives = "tier",
    silos = "acker", siloextensions = "acker", sheds = "acker", storages = "acker", bunkersilos = "acker",
    productionpoints = "verarbeitung", greenhouses = "verarbeitung",
    farmhouses = "sonst", gardensheds = "sonst", placeablemisc = "sonst", misc = "sonst", decoration = "sonst",
    sellingpoints = "sonst", generators = "sonst", fences = "sonst",
}

local function clamp(v, a, b) return math.max(a, math.min(b, v)) end

-- Thema eines Gebaeudes; 2. Rueckgabe: false, wenn die Kategorie unbekannt ist
function R.thema(kategorie, hatTiere, hatFabrik)
    if hatTiere then return "tier", true end
    if hatFabrik then return "verarbeitung", true end
    local t = KATEGORIE[string.lower(tostring(kategorie or ""))]
    return t or "sonst", t ~= nil
end

function R.wort(prozent)
    if prozent >= 75 then return "sehrgut" elseif prozent >= 55 then return "gut" elseif prozent >= 35 then return "offen" end
    return "gering"
end

function R.rund5(v) return floor((v or 0) / 5 + 0.5) * 5 end

-- inp: { thema, tiere (Huehner schon als Fuenftel), ha, fabriken, alter (aktive Monate), konto, rahmen, bausumme,
--        bankStufe (0..4), fruehere (Zusagen der letzten 24 Monate), verwarnungen, mahnstufe }
function R.aussicht(inp)
    local A = R.AUSSICHT
    local bausumme = inp.bausumme or 0
    local geld = math.max(0, floor(inp.konto or 0)) + math.max(0, floor(inp.rahmen or 0))
    local t = {}
    if inp.thema == "tier" then
        t.thema = 30 * clamp((inp.tiere or 0) / 30, 0, 1)
    elseif inp.thema == "acker" then
        t.thema = 30 * clamp(((inp.ha or 0) - 1) / 9, 0, 1)
    elseif inp.thema == "verarbeitung" then
        local ha = inp.ha or 0
        t.thema = ((inp.fabriken or 0) >= 1 or ha >= 10) and 30 or (ha >= 3 and 15 or 5)
    else
        t.thema = 0      -- passt zu keinem Betriebszweig besonders
    end
    t.alter = clamp(floor(inp.alter or 0), 0, 10)
    t.eigen = bausumme > 0 and 20 * clamp(geld / bausumme, 0, 1) or 20
    local stufe = inp.bankStufe or 0
    t.bank = stufe >= 3 and 10 or (stufe == 2 and 5 or 0)
    t.frueher = -math.min(20, 10 * (inp.fruehere or 0))
    local summe = A.grund + t.thema + t.alter + t.eigen + t.bank + t.frueher
    local p = clamp(summe, A.min, A.max)

    local verw, mahn = inp.verwarnungen or 0, inp.mahnstufe or 0
    local soll = math.ceil(bausumme * A.anteilProzent / 100)
    local checks = {
        { id = "verwarnung", ok = (verw == 0 and mahn == 0), verwarnungen = verw, mahnstufe = mahn },
        { id = "eigenanteil", ok = geld >= soll, ist = geld, soll = soll },
    }
    -- sicher ab 90 Punkten (vor der Begrenzung), wenn die Pflicht erfuellt ist; der kleine Abzug faengt Rundungsreste
    local sperre = R.offene(checks)
    local sicher = #sperre == 0 and summe >= A.sicherAb - 0.000001
    return { prozent = p, wort = sicher and "sicher" or R.wort(p), sicher = sicher, teile = t, checks = checks, sperre = sperre,
        thema = inp.thema }
end

-- die zwei Teile, denen am meisten fehlt
function R.schwaechste(teile)
    local fehlt = {
        { id = "thema", v = 30 - teile.thema, n = 1 }, { id = "eigen", v = 20 - teile.eigen, n = 2 },
        { id = "alter", v = 10 - teile.alter, n = 3 }, { id = "bank", v = 10 - teile.bank, n = 4 },
        { id = "frueher", v = -teile.frueher, n = 5 },
    }
    table.sort(fehlt, function(a, b)
        if a.v ~= b.v then return a.v > b.v end
        return a.n < b.n
    end)
    local out = {}
    for i = 1, 2 do
        if fehlt[i].v > 0 then out[#out + 1] = fehlt[i].id end
    end
    return out
end

-- Foerderhoehe: RedTapes Satz +/- 5 Punkte, 25 bis 45 %. Bestandsantraege bekommen nie weniger als RedTapes Satz.
function R.foerderProzent(rtProzent, z, bestand)
    local pct = clamp((rtProzent or 0.33) + ((z or 0.5) - 0.5) * 0.10, R.PCT_MIN, R.PCT_MAX)
    if bestand then pct = math.max(rtProzent or 0, pct) end
    return pct
end

-- Prozentsatz der Zusage (RedTape: 30 bis 40 Prozent je Stufe). Rueckfall, falls RT keinen Wert liefert.
R.ZUSAGE_PROZENT = { [1] = 0.375, [2] = 0.355, [3] = 0.335, [4] = 0.325 }
function R.zusageBetrag(preis, prozent)
    return floor((preis or 0) * (prozent or 0.33))
end

-- Verfall einer Zusage. verfall = letzter Monat MIT Gueltigkeit + 1 (ab diesem Monat ist sie weg).
function R.verfallMonat(zusageMonat, gueltigMonate)
    return zusageMonat + gueltigMonate
end

-- "ok" | "warnung" (ein Monat vor Verfall) | "verfallen"
function R.verfallStatus(verfall, monat)
    if monat >= verfall then return "verfallen" end
    if monat >= verfall - 1 then return "warnung" end
    return "ok"
end

-- ------------------------------------------------------------------ S7: Vorauszahlungen

-- Mai, August, November, Februar: innerhalb des Steuerjahres, nie im April (Bescheid) oder September (Abbuchung)
R.VZ_TERMINE = { [5] = true, [8] = true, [11] = true, [2] = true }
R.VZ_RAETEN = 4

function R.vzTermin(moy)
    return R.VZ_TERMINE[moy] == true
end

-- Rate je Termin. Null = befreit. freibetrag ist schon mit dem Preisniveau multipliziert.
function R.vzRate(basis, prozent, freibetrag)
    basis = basis or 0
    if basis <= 0 or basis < (freibetrag or 0) then return 0 end
    return floor(basis * (prozent or 20) / 100)
end

-- Abrechnung im September: totalTax = Bescheid, gezahlt = Summe der Vorauszahlungen dieses Steuerjahres.
-- zahlen = was RedTape noch abbuchen soll, erstattung = was HW zurueckbucht, rest = Bescheid minus Vorauszahlungen.
function R.vzAbrechnung(totalTax, gezahlt)
    totalTax = totalTax or 0
    gezahlt = gezahlt or 0
    local rest = totalTax - gezahlt
    return { zahlen = math.max(0, rest), erstattung = math.max(0, -rest), rest = rest }
end

-- naechster Vorauszahlungstermin nach "monat" (fortlaufender Monat)
function R.naechsterVzTermin(monat)
    local best
    for moy in pairs(R.VZ_TERMINE) do
        local m = R.nextMonthWith(monat, moy)
        if best == nil or m < best then best = m end
    end
    return best
end

-- ------------------------------------------------------------------ S9: Steuerberater

-- Bescheid mit Berater: rabattProzent weniger. Liefert neue Steuer und den Nachlass.
function R.beraterSteuer(totalTax, rabattProzent)
    totalTax = totalTax or 0
    if totalTax <= 0 then return totalTax, 0 end
    local neu = floor(totalTax * (100 - (rabattProzent or 5)) / 100)
    return neu, totalTax - neu
end

-- Hochrechnung der Steuer des laufenden Steuerjahres.
-- steuerBisher = Steuer auf den Gewinn seit April (RedTape-Schaetzung), monate = Monate seit April inkl. aktuellem.
-- Grobe, gerade Hochrechnung; die Ernte ist ungleich verteilt, deshalb steht "Schaetzung" daneben.
function R.prognose(steuerBisher, monate, vorausGezahlt)
    steuerBisher = steuerBisher or 0
    monate = math.max(1, math.min(12, monate or 1))
    local jahr = floor(steuerBisher * 12 / monate)
    if jahr < 0 then jahr = 0 end
    local rest = jahr - (vorausGezahlt or 0)
    return { bisher = steuerBisher, hochgerechnet = jahr, rest = rest, monate = monate }
end

-- Monate seit April (April = 1) fuer einen Kalendermonat
function R.monateSeitApril(moy)
    return ((moy - 4) % 12) + 1
end

-- ------------------------------------------------------------------ S10: Jahresabschluss

-- Kategorien wie in RedTapes TaxSystem.lua:357-410 (Stand 1.0.3.0). Hier nur zur Anzeige, nie fuer die Steuer.
R.EXPENSE = {}
R.INCOME = {}
R.IGNORE = { policyFine = "bussgeld", schemePayout = "praemie", grantReceived = "praemie", taxCost = "steuer" }
for _, n in ipairs({ "newVehiclesCost", "constructionCost", "newHandtoolsCost", "wagePayment", "newAnimalsCost",
    "animalUpkeep", "purchaseSeeds", "purchaseFertilizer", "purchaseFuel", "purchaseSaplings", "purchaseWater",
    "purchaseBales", "purchasePallets", "purchaseConsumable", "fieldPurchase", "vehicleLeasingCost", "loanInterest",
    "vehicleRunningCost", "propertyMaintenance", "productionCosts", "grantApplicationCost", "invoiceExpense",
    "bankLoanInterest" }) do R.EXPENSE[n] = true end
for _, n in ipairs({ "soldVehicles", "soldBuildings", "soldHandtools", "soldMilk", "soldAnimals", "harvestIncome",
    "missionIncome", "fieldSelling", "propertyIncome", "soldProducts", "incomeBga", "soldWood", "soldBales",
    "expenses", "invoiceIncome" }) do R.INCOME[n] = true end
R.INTEREST = { bankLoanInterest = true, loanInterest = true }
-- Investitionen (Kaeufe und Verkaeufe): sind weder Umsatz noch laufende Kosten. Feld = Summe Kaeufe minus Verkaeufe.
-- Tiere stehen gesondert: Kaeufe zaehlen bis zur Hoehe der Verkaeufe als laufende Kosten, erst darueber als investiert.
R.ANLAGE = { fieldPurchase = "invLand", fieldSelling = "invLand", constructionCost = "invGebaeude",
    soldBuildings = "invGebaeude", newVehiclesCost = "invMaschinen", soldVehicles = "invMaschinen",
    newHandtoolsCost = "invMaschinen", soldHandtools = "invMaschinen" }

-- lineItems = { [monat] = { {statistic=, amount=}, ... } } eines Hofs, von/bis = fortlaufende Monate (einschliesslich)
-- eigene = { statistik = "einnahme"|"ausgabe"|"neutral" }: die eigenen Statistiken der Hofwirtschaft (Versicherung,
-- Schaeden, Guthabenzins, Pacht), die RedTape nicht kennt
-- Ergebnis: { umsatz, kosten, praemien, bussgeld, steuern (gezahlt, netto), zinsen, monate = Anzahl Monate mit Daten }
-- (ergebnis und gewinn zaehlen alle Kaeufe und Verkaeufe mit, wie RedTape)
-- dazu ohne Investitionen: betriebUmsatz, betriebKosten (ohne Zinsen), betriebsergebnis; die Investitionen als
-- invLand, invGebaeude, invMaschinen, invTiere (je Kaeufe minus Verkaeufe), tierKauf, tierVerkauf
function R.abschluss(lineItems, von, bis, eigene)
    local s = { umsatz = 0, kosten = 0, praemien = 0, bussgeld = 0, steuern = 0, zinsen = 0, monate = 0,
        invLand = 0, invGebaeude = 0, invMaschinen = 0, tierKauf = 0, tierVerkauf = 0, anlagenKauf = 0, anlagenErloes = 0 }
    for month, items in pairs(lineItems or {}) do
        if type(month) == "number" and month >= von and month <= bis and type(items) == "table" then
            local any = false
            for _, item in ipairs(items) do
                local stat, amount = item.statistic, item.amount or 0
                any = true
                local eigen = eigene ~= nil and eigene[stat] or nil
                if eigen == "einnahme" then
                    s.umsatz = s.umsatz + math.abs(amount)
                elseif eigen == "ausgabe" then
                    s.kosten = s.kosten + math.abs(amount)
                elseif eigen == "neutral" then
                    any = true      -- Geldumschichtung (z. B. Kreditauszahlung): kein Gewinn, keine Kosten
                elseif stat == "other" then
                    if amount >= 0 then s.umsatz = s.umsatz + amount else s.kosten = s.kosten - amount end
                elseif R.EXPENSE[stat] then
                    s.kosten = s.kosten - amount
                    if R.INTEREST[stat] then s.zinsen = s.zinsen - amount end
                    if stat == "newAnimalsCost" then s.tierKauf = s.tierKauf - amount end
                    if R.ANLAGE[stat] then
                        s[R.ANLAGE[stat]] = s[R.ANLAGE[stat]] - amount
                        s.anlagenKauf = s.anlagenKauf - amount
                    end
                elseif R.INCOME[stat] then
                    s.umsatz = s.umsatz + amount
                    if stat == "soldAnimals" then s.tierVerkauf = s.tierVerkauf + amount end
                    if R.ANLAGE[stat] then
                        s[R.ANLAGE[stat]] = s[R.ANLAGE[stat]] - amount
                        s.anlagenErloes = s.anlagenErloes + amount
                    end
                elseif R.IGNORE[stat] == "bussgeld" then
                    s.bussgeld = s.bussgeld - amount
                elseif R.IGNORE[stat] == "praemie" then
                    s.praemien = s.praemien + amount
                elseif R.IGNORE[stat] == "steuer" then
                    s.steuern = s.steuern - amount
                end
            end
            if any then s.monate = s.monate + 1 end
        end
    end
    for k, v in pairs(s) do s[k] = floor(v + 0.5) end
    s.ergebnis = s.umsatz - s.kosten + s.praemien - s.bussgeld      -- vor Steuern
    s.gewinn = s.ergebnis - s.steuern                                -- nach Steuern
    s.invTiere = s.tierKauf - s.tierVerkauf
    s.betriebUmsatz = s.umsatz - s.anlagenErloes
    s.betriebKosten = s.kosten - s.anlagenKauf - s.zinsen - math.max(0, s.invTiere)
    s.betriebsergebnis = s.betriebUmsatz - s.betriebKosten
    return s
end

-- Zwei Summen "durch Hofwirtschaft": arten = { art -> Summe }, ausgeschlossen = { art = true } (reine Steuer-Zeitverschiebung)
function R.hwSummen(arten, ausgeschlossen)
    local kosten, einnahmen = 0, 0
    for art, v in pairs(arten or {}) do
        if not (ausgeschlossen or {})[art] then
            if v < 0 then kosten = kosten - v else einnahmen = einnahmen + v end
        end
    end
    return kosten, einnahmen
end
