-- FS25_Hofwirtschaft - Amt (Modul 3): Jahresabschluss (S10) - nur lesen.
-- Quellen: RedTapes Steuerposten (taxSystem.lineItems, 24 Monate Historie), taxStatements, lossRollover,
-- BankCredit (Schulden, Kreditrahmen, Durchschnittseinnahme) und HW.money.total / HW.report.collect fuer die
-- Posten "durch Hofwirtschaft". Zeigt Kalenderjahre (Januar bis Dezember, wie RedTape sie zaehlt).
-- UNGETESTET im Spiel: die Menue-Seite selbst (baut der Kern), alle Zugriffe auf BankCredit.

HW.amt = HW.amt or {}
local A = HW.amt
local R = A.rules
local S = A.S

A.report = {}
local P = A.report

-- Buchungsarten, die nur Steuer zeitlich verschieben: gehoeren nicht in "Kosten/Einnahmen durch Hofwirtschaft"
P.AUSGESCHLOSSEN = { amt_vorauszahlung = true, amt_erstattung = true }

local row = function(...) return A.row(...) end

-- Jahreszahl wie RedTape sie anzeigt (getActualYear)
function P.label(jahr) return jahr + 1 end

-- Zahlen aus RT-Steuerposten fuer ein Kalenderjahr (jahr = HW.yearOf)
function P.zahlen(farmId, jahr)
    local rt = HW.access.rt()
    if rt == nil or rt.TaxSystem == nil then return nil end
    local items = (rt.TaxSystem.lineItems or {})[farmId] or {}
    return R.abschluss(items, jahr * 12 + 1, jahr * 12 + 12)
end

function P.bank(farmId)
    local info = { schulden = nil, rahmen = nil, einnahmen = nil }
    pcall(function()
        local bc = HW.access.bc()
        if bc ~= nil then
            info.schulden = bc.creditService:getCurrentOutstanding(farmId, bc.repository)
            info.rahmen = bc.creditService:getBorrowerLimit(farmId, bc.repository)
            info.einnahmen = bc.incomeTracker:getSafeAvgIncome(farmId)
        end
    end)
    return info
end

-- Zeilen des Abschlusses fuer ein Jahr
function P.block(farmId, jahr, laufend)
    local rows = {}
    local z = P.zahlen(farmId, jahr)
    rows[#rows + 1] = row("kopf", laufend and "hw_amt_r_ab_kopf_laufend" or "hw_amt_r_ab_kopf", { P.label(jahr) })
    if z == nil or z.monate == 0 then
        rows[#rows + 1] = row("hinweis", "hw_amt_r_ab_leer")
        return rows
    end
    rows[#rows + 1] = row("zeile", "hw_amt_r_ab_umsatz", { A.money(z.umsatz) }, z.umsatz)
    rows[#rows + 1] = row("zeile", "hw_amt_r_ab_kosten", { A.money(z.kosten) }, -z.kosten)
    if z.praemien ~= 0 then rows[#rows + 1] = row("zeile", "hw_amt_r_ab_praemien", { A.money(z.praemien) }, z.praemien) end
    if z.bussgeld ~= 0 then rows[#rows + 1] = row("zeile", "hw_amt_r_ab_bussgeld", { A.money(z.bussgeld) }, -z.bussgeld) end
    rows[#rows + 1] = row("summe", "hw_amt_r_ab_ergebnis", { A.money(z.ergebnis) }, z.ergebnis)
    rows[#rows + 1] = row("zeile", "hw_amt_r_ab_steuern", { A.money(z.steuern) }, -z.steuern)
    rows[#rows + 1] = row("summe", "hw_amt_r_ab_gewinn", { A.money(z.gewinn) }, z.gewinn)

    -- Bankkennzahlen (Stand heute, nicht je Jahr: BankCredit fuehrt keine Jahresstaende)
    if laufend then
        local b = P.bank(farmId)
        rows[#rows + 1] = row("kopf", "hw_amt_r_ab_bank")
        rows[#rows + 1] = row("zeile", "hw_amt_r_ab_zinsen", { A.money(z.zinsen) }, -z.zinsen)
        if b.schulden ~= nil then
            rows[#rows + 1] = row("zeile", "hw_amt_r_ab_schulden", { A.money(b.schulden) }, -b.schulden)
            if z.umsatz > 0 then
                rows[#rows + 1] = row("zeile", "hw_amt_r_ab_quote", { string.format("%.0f", b.schulden * 100 / z.umsatz) })
            end
            rows[#rows + 1] = row("zeile", "hw_amt_r_ab_rahmen", { A.money(b.rahmen or 0) }, b.rahmen or 0)
        else
            rows[#rows + 1] = row("hinweis", "hw_amt_r_ab_keine_bank")
        end
        rows[#rows + 1] = row("zeile", "hw_amt_r_ab_konto", { A.money(A.balance(farmId)) }, A.balance(farmId))
        local rt = HW.access.rt()
        local verlust = rt ~= nil and rt.TaxSystem ~= nil and (rt.TaxSystem.lossRollover or {})[farmId] or 0
        if (verlust or 0) > 0 then
            rows[#rows + 1] = row("zeile", "hw_amt_r_ab_verlust", { A.money(verlust) }, verlust)
        end
    end

    -- zwei Summen "durch Hofwirtschaft"
    local _, _, arten = HW.money.total(farmId, jahr)
    local kosten, einnahmen = R.hwSummen(arten, P.AUSGESCHLOSSEN)
    rows[#rows + 1] = row("kopf", "hw_amt_r_ab_hw")
    rows[#rows + 1] = row("zeile", "hw_amt_r_ab_hw_kosten", { A.money(kosten) }, -kosten)
    rows[#rows + 1] = row("zeile", "hw_amt_r_ab_hw_einnahmen", { A.money(einnahmen) }, einnahmen)
    for _, r in ipairs(HW.report.collect(farmId, jahr)) do
        if type(r.text) == "string" and type(r.betrag) == "number" then
            rows[#rows + 1] = { t = "posten", key = "", a = {}, text = r.text, v = r.betrag, modul = r.modul }
        end
    end
    return rows
end

-- Reiter "jahr": letztes Jahr (falls Daten) und das laufende
function P.rows(farmId)
    local rows = {}
    if not HW.settings.isOn("S10") then
        rows[#rows + 1] = row("hinweis", "hw_amt_r_aus")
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

-- Steuerprognose (nur mit Steuerberater) - eigener Abschnitt im Reiter "jahr"
function P.prognoseRows(farmId)
    local rows = {}
    if not HW.settings.isOn("S9") then return rows end
    rows[#rows + 1] = row("kopf", "hw_amt_r_prognose")
    if not A.beraterAktiv(farmId) then
        rows[#rows + 1] = row("hinweis", "hw_amt_r_prognose_ohne")
        return rows
    end
    local p = A.tax.prognose(farmId)
    if p == nil then
        rows[#rows + 1] = row("hinweis", "hw_amt_r_prognose_keine")
        return rows
    end
    rows[#rows + 1] = row("zeile", "hw_amt_r_prognose_bisher", { A.money(p.bisher), p.monate }, -p.bisher)
    rows[#rows + 1] = row("zeile", "hw_amt_r_prognose_jahr", { A.money(p.hochgerechnet) }, -p.hochgerechnet)
    rows[#rows + 1] = row("zeile", "hw_amt_r_prognose_rest", { A.money(math.max(0, p.rest)), A.monthName(9) }, -math.max(0, p.rest))
    rows[#rows + 1] = row("hinweis", "hw_amt_r_prognose_info")
    return rows
end

-- Posten, die dieses Modul zu S10 beisteuert (Berater-Honorar). Die zwei Summen kommen aus HW.money.total.
function P.provider(farmId, jahr)
    local list = {}
    local _, _, arten = HW.money.total(farmId, jahr)
    local v = (arten or {}).amt_berater
    if v ~= nil and v ~= 0 then
        list[#list + 1] = { text = A.text("hw_amt_report_berater"), betrag = v, hw = true }
    end
    return list
end
