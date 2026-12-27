-- FS25_Hofwirtschaft - Amt (Modul 3): Jahresabschluss (S10) - nur lesen.
-- Quellen: RedTapes Steuerposten (taxSystem.lineItems, 24 Monate Historie), taxStatements, lossRollover,
-- BankCredit (Schulden, Kreditrahmen, Durchschnittseinnahme) und HW.money.total fuer die
-- Posten "durch Hofwirtschaft" (Summen und Einzelposten aus denselben Buchungsarten, sie gehen immer auf). Zeigt Kalenderjahre (Januar bis Dezember, wie RedTape sie zaehlt).
-- Zeilenformat des Kerns (Vertrag v2): { Zelle1, Zelle2, Zelle3 }.
-- UNGETESTET im Spiel: alle Zugriffe auf RedTape-Posten und BankCredit, die Darstellung auf der Seite.

HW.amt = HW.amt or {}
local A = HW.amt
local R = A.rules
local S = A.S

A.report = {}
local P = A.report

-- Buchungsarten, die nur Steuer zeitlich verschieben: gehoeren nicht in "Kosten/Einnahmen durch Hofwirtschaft"
P.AUSGESCHLOSSEN = { amt_vorauszahlung = true, amt_erstattung = true }

local row = A.row

-- Jahreszahl wie RedTape sie anzeigt (getActualYear)
function P.label(jahr) return jahr + 1 end

-- Anschaffungen und Verkaeufe von Anlagen (Fahrzeuge, Geraete, Gebaeude, Land): fuer die BANK weder Umsatz noch
-- laufende Kosten (ein Maschinenkauf ist kein schlechtes Jahr, ein Landverkauf kein gutes)
P.ANLAGEN = { newVehiclesCost = true, soldVehicles = true, newHandtoolsCost = true, soldHandtools = true,
    constructionCost = true, soldBuildings = true, fieldPurchase = true, fieldSelling = true }

local function ohneAnlagen(items)
    local out = {}
    for month, liste in pairs(items) do
        if type(liste) == "table" then
            local neu = {}
            for i, item in ipairs(liste) do
                neu[i] = P.ANLAGEN[item.statistic] and { statistic = "anlage", amount = 0 } or item
            end
            out[month] = neu
        end
    end
    return out
end

-- Zahlen aus RT-Steuerposten fuer die Monate von..bis; fuerBank = ohne Anlagen, Tierkaeufe nur bis zur Hoehe der
-- Tierverkaeufe desselben Zeitraums. Die Steuerposten selbst bleiben unveraendert (RedTape rechnet wie bisher).
function P.zeitraum(farmId, von, bis, fuerBank)
    local rt = HW.access.rt()
    if rt == nil or rt.TaxSystem == nil then return nil end
    local items = (rt.TaxSystem.lineItems or {})[farmId] or {}
    if fuerBank then items = ohneAnlagen(items) end
    local eigene = {}
    for stat, def in pairs((HW.money ~= nil and HW.money.ownStats) or {}) do eigene[stat] = def.tax end
    local z = R.abschluss(items, von, bis, eigene)
    if fuerBank then
        local drueber = math.max(0, z.invTiere)
        z.kosten, z.ergebnis, z.gewinn = z.kosten - drueber, z.ergebnis + drueber, z.gewinn + drueber
    end
    return z
end

-- dasselbe fuer ein Kalenderjahr (jahr = HW.yearOf)
function P.zahlen(farmId, jahr, fuerBank)
    return P.zeitraum(farmId, jahr * 12 + 1, jahr * 12 + 12, fuerBank)
end

-- Summen "durch Hofwirtschaft": nur angemeldete Geld-Arten (keine Reste aus Testversionen, ab-14), ohne
-- Vorauszahlungen und ohne reine Geldumschichtungen (Kreditauszahlung, Tilgung, Festgeld)
function P.hwArten(arten)
    local bekannt = {}
    for art, v in pairs(arten or {}) do
        local def = HW.money.kinds[art]
        local neutral = def ~= nil and ((def.eigen and def.tax == "neutral") or def.stat == "bankLoanPrincipal")
        if def ~= nil and not neutral and not P.AUSGESCHLOSSEN[art] then bekannt[art] = v end
    end
    return bekannt
end

-- Einzelposten "durch Hofwirtschaft": Geld-Art -> Textschluessel. Was hier fehlt, steht unter "Sonstiges".
P.POSTEN_ORDER = { "versicherung", "schaden", "lohn", "pacht", "anzahlung", "zinsen", "gebuehren", "berater",
    "programme", "leistung", "zinsertrag", "praemien", "sonstiges" }
local ART_POSTEN = {
    btr_praemie_masch = "versicherung", btr_praemie_sach = "versicherung", btr_schaden = "schaden",
    btr_lohn_neben = "lohn", btr_pacht_vorab = "pacht", btr_auszahlung = "leistung",
    bank_fz_anzahlung = "anzahlung", bank_fz_zins = "zinsen", bank_sollzins = "zinsen", bank_erstattung = "zinsen",
    bank_fz_gebuehr = "gebuehren", bank_hk_gebuehr = "gebuehren", bank_mahngebuehr = "gebuehren",
    bank_zinsertrag = "zinsertrag", amt_berater = "berater",
    pg_gebuehr = "programme", pg_rueckzahlung = "programme", pg_praemie = "praemien",
}

-- Zeilen je Posten, getrennt nach Vorzeichen: erst die Kosten (negativ) bzw. die Einnahmen (positiv)
function P.posten(arten, negativ)
    local summen = {}
    for art, v in pairs(arten) do
        if v ~= 0 and (v < 0) == negativ then
            local key = ART_POSTEN[art] or "sonstiges"
            summen[key] = (summen[key] or 0) + v
        end
    end
    local rows = {}
    for _, key in ipairs(P.POSTEN_ORDER) do
        if summen[key] ~= nil then rows[#rows + 1] = row("hw_amt_hw_" .. key, {}, { geld = summen[key] }) end
    end
    return rows
end

function P.bank(farmId)
    local info = { schulden = nil }
    pcall(function()
        local bc = HW.access.bc()
        if bc ~= nil then
            info.schulden = bc.creditService:getCurrentOutstanding(farmId, bc.repository)
        end
    end)
    -- BankCredit kennt nur seine eigenen Kredite: Hofdarlehen, Startpaket-Darlehen und finanzierte Maschinen fuehrt unsere Bank
    pcall(function() info.schulden = (info.schulden or 0) + HWBank.finanz.restSumme(farmId) end)
    return info
end

-- Zeilen des Abschlusses fuer ein Jahr: erst das Betriebsergebnis, getrennt davon das Investierte.
-- merk.erklaert: der Hinweis auf RedTapes Steuer-Reiter steht nur einmal auf der Seite.
function P.block(farmId, jahr, laufend, merk)
    local rows = {}
    local z = P.zahlen(farmId, jahr)
    rows[#rows + 1] = row(laufend and "hw_amt_r_ab_kopf_laufend" or "hw_amt_r_ab_kopf", { P.label(jahr) })
    rows[#rows].kopf = true
    if z == nil or z.monate == 0 then
        rows[#rows + 1] = row("hw_amt_r_ab_leer")
        return rows
    end
    rows[#rows + 1] = row("hw_amt_r_ab_umsatz", {}, { geld = z.betriebUmsatz })
    rows[#rows + 1] = row("hw_amt_r_ab_kosten", {}, { geld = -z.betriebKosten })
    rows[#rows + 1] = row("hw_amt_r_ab_betrieb", {}, { geld = z.betriebsergebnis })

    -- Investiert: eigener Block; ein Ueberschuss aus Tierhandel steht schon im Umsatz
    local investiert = {}
    for _, art in ipairs({ { "hw_amt_r_ab_inv_land", z.invLand }, { "hw_amt_r_ab_inv_gebaeude", z.invGebaeude },
        { "hw_amt_r_ab_inv_maschinen", z.invMaschinen }, { "hw_amt_r_ab_inv_tiere", math.max(0, z.invTiere) } }) do
        if art[2] ~= 0 then investiert[#investiert + 1] = row(art[1], {}, { geld = art[2] }) end
    end
    if #investiert > 0 then
        rows[#rows + 1] = row("hw_amt_r_ab_inv")
        rows[#rows].kopf = true
        for _, r in ipairs(investiert) do rows[#rows + 1] = r end
        if z.tierKauf > 0 and z.tierVerkauf > 0 then rows[#rows + 1] = row("hw_amt_r_ab_inv_tierinfo") end
        if (z.anlagenKauf > 0 or z.invTiere > 0) and not (merk or {}).erklaert then
            rows[#rows + 1] = row("hw_amt_r_ab_inv_steuer")
            if merk ~= nil then merk.erklaert = true end
        end
    end

    rows[#rows + 1] = row("hw_amt_r_ab_danach")
    rows[#rows].kopf = true
    if z.praemien ~= 0 then rows[#rows + 1] = row("hw_amt_r_ab_praemien", {}, { geld = z.praemien }) end
    if z.bussgeld ~= 0 then rows[#rows + 1] = row("hw_amt_r_ab_bussgeld", {}, { geld = -z.bussgeld }) end
    rows[#rows + 1] = row("hw_amt_r_ab_zinsen", {}, { geld = -z.zinsen })
    rows[#rows + 1] = row("hw_amt_r_ab_steuern", {}, { geld = -z.steuern })
    rows[#rows + 1] = row("hw_amt_r_ab_gewinn", {}, { geld = z.betriebsergebnis + z.praemien - z.bussgeld - z.zinsen - z.steuern })

    -- Bankkennzahlen (Stand heute, nicht je Jahr: BankCredit fuehrt keine Jahresstaende)
    if laufend then
        local b = P.bank(farmId)
        rows[#rows + 1] = row("hw_amt_r_ab_bank")
        rows[#rows].kopf = true
        if b.schulden ~= nil then
            rows[#rows + 1] = row("hw_amt_r_ab_schulden", {}, { geld = -b.schulden })
            -- wie die Bank: die letzten zwoelf abgeschlossenen Monate (ein angebrochenes Jahr ergaebe unsinnige Prozente)
            local monat = HW.month()
            local zwoelf = P.zeitraum(farmId, monat - 12, monat - 1)
            if zwoelf ~= nil and (zwoelf.monate or 0) >= 3 and zwoelf.betriebUmsatz > 0 then
                rows[#rows + 1] = row("hw_amt_r_ab_quote", { string.format("%.0f", b.schulden * 100 / zwoelf.betriebUmsatz) })
            end
        else
            rows[#rows + 1] = row("hw_amt_r_ab_keine_bank")
        end
        rows[#rows + 1] = row("hw_amt_r_ab_konto", {}, { geld = A.balance(farmId) })
        local rt = HW.access.rt()
        local verlust = rt ~= nil and rt.TaxSystem ~= nil and (rt.TaxSystem.lossRollover or {})[farmId] or 0
        if (verlust or 0) > 0 then
            rows[#rows + 1] = row("hw_amt_r_ab_verlust", {}, { geld = verlust })
        end
    end

    -- zwei Summen "durch Hofwirtschaft", darunter die Posten, aus denen sie bestehen
    local _, _, arten = HW.money.total(farmId, jahr)
    local hw = P.hwArten(arten)
    local kosten, einnahmen = R.hwSummen(hw, P.AUSGESCHLOSSEN)
    rows[#rows + 1] = row("hw_amt_r_ab_hw")
    rows[#rows].kopf = true
    rows[#rows + 1] = row("hw_amt_r_ab_hw_kosten", {}, { geld = -kosten })
    for _, r in ipairs(P.posten(hw, true)) do rows[#rows + 1] = r end
    rows[#rows + 1] = row("hw_amt_r_ab_hw_einnahmen", {}, { geld = einnahmen })
    for _, r in ipairs(P.posten(hw, false)) do rows[#rows + 1] = r end
    return rows
end

-- Reiter "jahr": letztes Jahr (falls Daten) und das laufende
function P.rows(farmId)
    local rows = {}
    if not HW.settings.isOn("S10") then
        rows[#rows + 1] = row("hw_amt_r_aus")
        return rows
    end
    local jahr = R.yearOf(HW.month())
    local merk = {}
    local alt = P.block(farmId, jahr - 1, false, merk)
    if #alt > 2 then
        for _, r in ipairs(alt) do rows[#rows + 1] = r end
    else
        merk.erklaert = nil
    end
    for _, r in ipairs(P.block(farmId, jahr, true, merk)) do rows[#rows + 1] = r end
    return rows
end

-- Gewinn-Prognose des Steuerberaters (Idee Alex 20.12.2026): durchschnittliches Betriebsergebnis je Monat (ohne
-- Investitionen) laut Jahresabschluss,
-- damit der Spieler abschaetzen kann, welche Raten sein Hof traegt. Nur lesen, dieselben Zahlen wie der Abschluss.
function P.gewinnRows(farmId, rows)
    local jahr = R.yearOf(HW.month())
    local n = 0
    local alt, neu = P.zahlen(farmId, jahr - 1), P.zahlen(farmId, jahr)
    if alt ~= nil and (alt.monate or 0) > 0 then
        rows[#rows + 1] = row("hw_amt_r_prognose_gewinn_alt", { P.label(jahr - 1) }, { geld = math.floor(alt.betriebsergebnis / alt.monate + 0.5) })
        n = n + 1
    end
    if neu ~= nil and (neu.monate or 0) > 0 then
        rows[#rows + 1] = row("hw_amt_r_prognose_gewinn", { HW.anzahl(neu.monate, "hw_amt_n_monat_1", "hw_amt_n_monate") }, { geld = math.floor(neu.betriebsergebnis / neu.monate + 0.5) })
        n = n + 1
    end
    rows[#rows + 1] = row(n > 0 and "hw_amt_r_prognose_gewinn_info" or "hw_amt_r_prognose_gewinn_keine")
    return rows
end

-- Steuerprognose (nur mit Steuerberater) - eigener Abschnitt im Reiter "jahr"
function P.prognoseRows(farmId)
    local rows = {}
    if not HW.settings.isOn("S9") then return rows end
    if not A.beraterAktiv(farmId) then
        -- der Berater faengt erst im Januar an (dann wird das Honorar gebucht). Ist er schon bestellt, steht das
        -- hier, und die Einschaetzung des Monatsgewinns gibt es sofort (Lauf 0.3.97: nach dem Bestellen stand
        -- weiter nur "Mit einem Steuerberater siehst du hier ...").
        if A.BERATER[HW.plan.get(farmId, "steuerberater")] ~= nil then
            rows[#rows + 1] = row("hw_amt_r_prognose_bestellt")
            pcall(P.gewinnRows, farmId, rows)
        else
            rows[#rows + 1] = row("hw_amt_r_prognose_ohne")
        end
        return rows
    end
    local p = A.tax.prognose(farmId)
    if p == nil then
        rows[#rows + 1] = row("hw_amt_r_prognose_keine")
    else
        rows[#rows + 1] = row("hw_amt_r_prognose_bisher", { HW.anzahl(p.monate, "hw_amt_n_monat_1", "hw_amt_n_monate") }, { geld = p.bisher })
        rows[#rows + 1] = row("hw_amt_r_prognose_jahr", {}, { geld = p.hochgerechnet })
        rows[#rows + 1] = row("hw_amt_r_prognose_rest", { A.monthCell(9) }, { geld = math.max(0, p.rest) })
        rows[#rows + 1] = row("hw_amt_r_prognose_info")
    end
    pcall(P.gewinnRows, farmId, rows)
    return rows
end

-- Tatsache fuer die Bank (Kern-Dienst HW.facts): Abschluss des letzten vollen Kalenderjahrs, wenn ein Steuerberater
-- aktiv ist. Liefert { art = "amt" | "kanzlei", gewinn, umsatz } oder nil. Die Bank nimmt daraus die Gewinnquote.
if HW.facts ~= nil then
    HW.facts.register("amt", "abschluss", function(farmId)
        if not A.beraterAktiv(farmId) then return nil end
        local z = P.zahlen(farmId, HW.yearOf(HW.month()) - 1, true)
        if type(z) ~= "table" or (z.monate or 0) <= 0 then return nil end
        local stufe = A.beraterStufe(farmId) or "ja"
        return { art = stufe == "kanzlei" and "kanzlei" or "amt", gewinn = z.ergebnis or 0, umsatz = z.umsatz or 0 }
    end)
    -- "Darauf schaut deine Bank": die letzten zwoelf abgeschlossenen Monate, gerechnet wie im Jahresabschluss
    HW.facts.register("amt", "betriebszahlen", function(farmId)
        local monat = HW.month()
        local z = P.zeitraum(farmId, monat - 12, monat - 1)
        if z == nil then return nil end
        return { umsatz = z.betriebUmsatz, ergebnis = z.betriebsergebnis, monate = z.monate }
    end)
end
