-- FS25_Hofwirtschaft - Betrieb (btr): Menue-Zeilen. Berechnet auf dem SERVER und ueber den Kern-Zustand "menu"
-- zum Client geschickt (HW.menu). Zeilenformat (nur Zahlen, Texte, Wahrheitswerte):
--   { textKey = "hw_btr_...", args = { ... }, betrag = <Ganzzahl oder nil>, ampel = "gruen"|"gelb"|"rot"|nil }
-- Der Text steht in l10n (Kuerzel hw_btr_) und wird vom Menue mit string.format(text, unpack(args)) gebildet;
-- Geldbetraege in args sind schon fertig formatierte Texte ("12.340").

HWBtr = HWBtr or {}
HWBtr.Menu = {}
local M = HWBtr.Menu

local eur = function(n) return BtrCalc.eur(n) end

-- Uebersicht: genau EINE Lohn-Zeile (V2)
function M.uebersichtRows(farmId)
    local rows = {}
    if not HW.settings.isOn("V2") then return rows end
    local a = HWBtr.Lohn.anzeige(farmId)
    if a.einfuehrung then
        rows[#rows + 1] = { textKey = "hw_btr_row_lohn_einfuehrung", args = { eur(a.lohn), tostring(HW.settings.introEnd("V2")) },
            betrag = -a.lohn, ampel = "gruen" }
    else
        rows[#rows + 1] = { textKey = "hw_btr_row_lohn", args = { eur(a.lohn), BtrCalc.dezimal(a.stunden), eur(a.satz) },
            betrag = -a.lohn, ampel = a.ampel }
    end
    return rows
end

-- Bank und Vertraege: Versicherung, Pacht
function M.bankRows(farmId)
    local rows = {}
    if HW.settings.isOn("V1") then
        local f = HWBtr.Z.farms[farmId]
        local paket = f and f.paket or "keine"
        local wunsch = HWBtr.Vers.planPaket(farmId)
        -- feste Textschluessel je Paket und Zahlweise (kein Fachwort als Argument, damit die Uebersetzung stimmt)
        if paket == "keine" then
            if wunsch == "keine" then
                rows[#rows + 1] = { textKey = "hw_btr_row_vers_keine", args = {}, ampel = "gelb" }
            else
                rows[#rows + 1] = { textKey = "hw_btr_row_vers_start_" .. wunsch, args = {}, ampel = "gruen" }
            end
        else
            rows[#rows + 1] = { textKey = "hw_btr_row_vers_" .. paket .. "_" .. f.zahlweise,
                args = { eur(f.jahrespraemie), tostring(f.sf) }, ampel = "gruen" }
            -- Laufzeit und letzter Termin fuer Kuendigung oder Wechsel (Vertrag laeuft immer ein Jahr)
            rows[#rows + 1] = { textKey = "hw_btr_row_vers_laufzeit",
                args = { { monat = math.max((f.vertragBis or 0) - 1, 0) }, { monat = math.max(HWBtr.Vers.kuendbarBis(f), 0) } }, ampel = "gruen" }
            if wunsch ~= paket then
                rows[#rows + 1] = { textKey = "hw_btr_row_vers_wechsel_" .. wunsch, args = {}, ampel = "gelb" }
            end
        end
        if f ~= nil and f.ersparnis > 0 and f.ersparnisJahr == HW.yearOf() then
            rows[#rows + 1] = { textKey = "hw_btr_row_skonto", args = { eur(f.ersparnis) }, betrag = f.ersparnis, ampel = "gruen" }
        end
    end
    if HWBtr.Pacht.aktiv() then
        local a = HWBtr.Pacht.anzeige(farmId)
        if a.anzahl > 0 then
            rows[#rows + 1] = { textKey = a.vorab and "hw_btr_row_pacht_vorab" or "hw_btr_row_pacht",
                args = { a.anzahl, eur(a.monat) }, betrag = -a.monat, ampel = "gruen" }
            rows[#rows + 1] = { textKey = "hw_btr_row_pacht_sicherheit", args = { eur(a.sicherheitAbzug) }, ampel = "gelb" }
        end
    end
    return rows
end

-- Jahr: Wirtschaftsnachricht (V4)
function M.jahrRows(farmId)
    local rows = {}
    local a = HWBtr.Infl.anzeige()
    if not a.aktiv then return rows end
    if a.jahr >= 0 then
        rows[#rows + 1] = { textKey = "hw_btr_row_inflation", args = { BtrCalc.dezimal(a.rate), string.format("%.3f", a.index) }, ampel = "gruen" }
    end
    if a.leitzins and a.leitzins > 0 then
        rows[#rows + 1] = { textKey = "hw_btr_row_leitzins", args = { BtrCalc.zinsText(a.leitzins) }, ampel = "gruen" }
    end
    return rows
end

function M.register()
    HW.menu.registerSection("btr", { reiter = "uebersicht", titel = "hw_btr_titel_lohn", key = "btr:lohn", rows = M.uebersichtRows })
    HW.menu.registerSection("btr", { reiter = "bank", titel = "hw_btr_titel_vertraege", key = "btr:vertraege", rows = M.bankRows })
    HW.menu.registerSection("btr", { reiter = "jahr", titel = "hw_btr_titel_wirtschaft", key = "btr:wirtschaft", rows = M.jahrRows })
end
