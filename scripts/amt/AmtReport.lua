-- FS25_Hofwirtschaft - Amt (Modul 3): Jahresabschluss (S10) - nur lesen.
-- Quellen: RedTapes Steuerposten (taxSystem.lineItems, 24 Monate Historie), taxStatements, lossRollover,
-- BankCredit (Schulden, Kreditrahmen, Durchschnittseinnahme) und HW.money.total / HW.report.collect fuer die
-- Posten "durch Hofwirtschaft". Zeigt Kalenderjahre (Januar bis Dezember, wie RedTape sie zaehlt).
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

-- Zahlen aus RT-Steuerposten fuer ein Kalenderjahr (jahr = HW.yearOf)
function P.zahlen(farmId, jahr)
    local rt = HW.access.rt()
    if rt == nil or rt.TaxSystem == nil then return nil end
    local items = (rt.TaxSystem.lineItems or {})[farmId] or {}
    local eigene = {}
    for stat, def in pairs((HW.money ~= nil and HW.money.ownStats) or {}) do eigene[stat] = def.tax end
    return R.abschluss(items, jahr * 12 + 1, jahr * 12 + 12, eigene)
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

function P.bank(farmId)
    local info = { schulden = nil }
    pcall(function()
        local bc = HW.access.bc()
        if bc ~= nil then
            info.schulden = bc.creditService:getCurrentOutstanding(farmId, bc.repository)
        end
    end)
    return info
end

-- Zeilen des Abschlusses fuer ein Jahr
function P.block(farmId, jahr, laufend)
    local rows = {}
    local z = P.zahlen(farmId, jahr)
    rows[#rows + 1] = row(laufend and "hw_amt_r_ab_kopf_laufend" or "hw_amt_r_ab_kopf", { P.label(jahr) })
    if z == nil or z.monate == 0 then
        rows[#rows + 1] = row("hw_amt_r_ab_leer")
        return rows
    end
    rows[#rows + 1] = row("hw_amt_r_ab_umsatz", {}, { geld = z.umsatz })
    rows[#rows + 1] = row("hw_amt_r_ab_kosten", {}, { geld = -z.kosten })
    if z.praemien ~= 0 then rows[#rows + 1] = row("hw_amt_r_ab_praemien", {}, { geld = z.praemien }) end
    if z.bussgeld ~= 0 then rows[#rows + 1] = row("hw_amt_r_ab_bussgeld", {}, { geld = -z.bussgeld }) end
    rows[#rows + 1] = row("hw_amt_r_ab_ergebnis", {}, { geld = z.ergebnis })
    rows[#rows + 1] = row("hw_amt_r_ab_steuern", {}, { geld = -z.steuern })
    rows[#rows + 1] = row("hw_amt_r_ab_gewinn", {}, { geld = z.gewinn })

    -- Bankkennzahlen (Stand heute, nicht je Jahr: BankCredit fuehrt keine Jahresstaende)
    if laufend then
        local b = P.bank(farmId)
        rows[#rows + 1] = row("hw_amt_r_ab_bank")
        rows[#rows + 1] = row("hw_amt_r_ab_zinsen", {}, { geld = -z.zinsen })
        if b.schulden ~= nil then
            rows[#rows + 1] = row("hw_amt_r_ab_schulden", {}, { geld = -b.schulden })
            if z.umsatz > 0 then
                rows[#rows + 1] = row("hw_amt_r_ab_quote", { string.format("%.0f", b.schulden * 100 / z.umsatz) })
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

    -- zwei Summen "durch Hofwirtschaft"
    local _, _, arten = HW.money.total(farmId, jahr)
    local kosten, einnahmen = R.hwSummen(P.hwArten(arten), P.AUSGESCHLOSSEN)
    rows[#rows + 1] = row("hw_amt_r_ab_hw")
    rows[#rows + 1] = row("hw_amt_r_ab_hw_kosten", {}, { geld = -kosten })
    rows[#rows + 1] = row("hw_amt_r_ab_hw_einnahmen", {}, { geld = einnahmen })
    for _, r in ipairs(HW.report.collect(farmId, jahr)) do
        if r.text ~= nil and type(r.betrag) == "number" then
            rows[#rows + 1] = { r.text, { geld = r.betrag }, "" }
        end
    end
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
    local alt = P.block(farmId, jahr - 1, false)
    if #alt > 2 then
        for _, r in ipairs(alt) do rows[#rows + 1] = r end
    end
    for _, r in ipairs(P.block(farmId, jahr, true)) do rows[#rows + 1] = r end
    return rows
end

-- Gewinn-Prognose des Steuerberaters (Idee Alex 20.12.2026): durchschnittlicher Monatsgewinn laut Jahresabschluss,
-- damit der Spieler abschaetzen kann, welche Raten sein Hof traegt. Nur lesen, dieselben Zahlen wie der Abschluss.
function P.gewinnRows(farmId, rows)
    local jahr = R.yearOf(HW.month())
    local n = 0
    local alt, neu = P.zahlen(farmId, jahr - 1), P.zahlen(farmId, jahr)
    if alt ~= nil and (alt.monate or 0) > 0 then
        rows[#rows + 1] = row("hw_amt_r_prognose_gewinn_alt", { P.label(jahr - 1), alt.monate }, { geld = math.floor(alt.gewinn / alt.monate + 0.5) })
        n = n + 1
    end
    if neu ~= nil and (neu.monate or 0) > 0 then
        rows[#rows + 1] = row("hw_amt_r_prognose_gewinn", { neu.monate }, { geld = math.floor(neu.gewinn / neu.monate + 0.5) })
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
        rows[#rows + 1] = row("hw_amt_r_prognose_bisher", { p.monate }, { geld = -p.bisher })
        rows[#rows + 1] = row("hw_amt_r_prognose_jahr", {}, { geld = -p.hochgerechnet })
        rows[#rows + 1] = row("hw_amt_r_prognose_rest", { A.monthCell(9) }, { geld = -math.max(0, p.rest) })
        rows[#rows + 1] = row("hw_amt_r_prognose_info")
    end
    pcall(P.gewinnRows, farmId, rows)
    return rows
end

-- Posten, die dieses Modul zu S10 beisteuert (Berater-Honorar). Die zwei Summen kommen aus HW.money.total.
-- text ist ein Schluessel (der Client uebersetzt).
function P.provider(farmId, jahr)
    local list = {}
    local _, _, arten = HW.money.total(farmId, jahr)
    local v = (arten or {}).amt_berater
    if v ~= nil and v ~= 0 then
        list[#list + 1] = { text = "hw_amt_report_berater", betrag = v, hw = true }
    end
    return list
end

-- Tatsache fuer die Bank (Kern-Dienst HW.facts): Abschluss des letzten vollen Kalenderjahrs, wenn ein Steuerberater
-- aktiv ist. Liefert { art = "amt" | "kanzlei", gewinn, umsatz } oder nil. Die Bank nimmt daraus die Gewinnquote.
if HW.facts ~= nil then
    HW.facts.register("amt", "abschluss", function(farmId)
        if not A.beraterAktiv(farmId) then return nil end
        local z = P.zahlen(farmId, HW.yearOf(HW.month()) - 1)
        if type(z) ~= "table" or (z.monate or 0) <= 0 then return nil end
        local stufe = A.beraterStufe(farmId) or "ja"
        return { art = stufe == "kanzlei" and "kanzlei" or "amt", gewinn = z.ergebnis or 0, umsatz = z.umsatz or 0 }
    end)
end
