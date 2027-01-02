-- FS25_Hofwirtschaft - Betrieb (btr): Menue-Zeilen. Berechnet auf dem SERVER und ueber den Kern-Zustand "menu"
-- zum Client geschickt (HW.menu). Zeilenformat (nur Zahlen, Texte, Wahrheitswerte):
--   { textKey = "hw_btr_...", args = { ... }, betrag = <Ganzzahl oder nil>, ampel = "gelb"|"rot"|nil }
-- Der Text steht in l10n (Kuerzel hw_btr_). Geld geht als { geld = n } und Monate als { monat = n } zum Client, der
-- sie in seiner Sprache und Waehrung setzt. Ohne ampel bleibt die Zeile ungefaerbt.

HWBtr = HWBtr or {}
HWBtr.Menu = {}
local M = HWBtr.Menu

local function geld(n) return { geld = BtrCalc.rund(n or 0) } end

-- Uebersicht: genau EINE Lohn-Zeile (V2)
function M.uebersichtRows(farmId)
    local rows = {}
    if not HW.settings.isOn("V2") then return rows end
    local a = HWBtr.Lohn.anzeige(farmId)
    if a.einfuehrung then
        rows[#rows + 1] = { textKey = "hw_btr_row_lohn_einfuehrung", args = { geld(a.lohn) } }
    else
        rows[#rows + 1] = { textKey = "hw_btr_row_lohn", args = { geld(a.lohn), BtrCalc.dezimal(a.stunden), geld(a.satz) },
            ampel = a.ampel ~= "gruen" and a.ampel or nil }
    end
    return rows
end

-- Bank und Vertraege: Versicherung als Tabelle (Bezeichnung links, Wert rechts), darunter Pacht
function M.bankRows(farmId)
    local rows = {}
    local function wert(label, value, farbe) rows[#rows + 1] = { label, value, "", farbe = farbe } end
    if HW.settings.isOn("V1") then
        local f = HWBtr.Z.farms[farmId]
        local paket = f and f.paket or "keine"
        local wunsch = HWBtr.Vers.planPaket(farmId)
        -- feste Textschluessel je Paket (kein Fachwort als Argument, damit die Uebersetzung stimmt)
        if paket == "keine" then
            if wunsch == "keine" then
                rows[#rows + 1] = { textKey = "hw_btr_row_vers_keine", args = {}, ampel = "gelb" }
            else
                rows[#rows + 1] = { textKey = "hw_btr_row_vers_start_" .. wunsch, args = {} }
            end
        else
            wert("hw_btr_l_paket", "hw_btr_opt_" .. paket)
            wert("hw_btr_l_beitrag", geld(f.jahrespraemie))
            rows[#rows + 1] = { textKey = "hw_btr_row_vers_preis", args = {} }
            wert("hw_btr_l_zahlweise", "hw_btr_opt_" .. f.zahlweise)
            -- Laufzeit und letzter Termin fuer Kuendigung oder Wechsel (Vertrag laeuft immer ein Jahr)
            wert("hw_btr_l_bis", { monat = math.max((f.vertragBis or 0) - 1, 0) })
            wert("hw_btr_l_frist", { monat = math.max(HWBtr.Vers.kuendbarBis(f), 0) })
            wert("hw_btr_l_sf", tostring(f.sf))
            if wunsch ~= paket then
                rows[#rows + 1] = { textKey = "hw_btr_row_vers_wechsel_" .. wunsch, args = {}, ampel = "gelb" }
            end
        end
        if f ~= nil and f.ersparnis > 0 and f.ersparnisJahr == HW.yearOf() then
            wert("hw_btr_l_skonto", geld(f.ersparnis))
        end
        -- Unwetter: was es hier gibt (ehrlich, auch wenn es nichts gibt) und was zuletzt passiert ist
        local ok, lage = pcall(HWBtr.Wetter.lage)
        if ok then
            if lage.katastrophen == "aus" or lage.katastrophen == "sichtbar" then
                if lage.wetterAn == 1 then wert("hw_btr_l_unwetter", "hw_btr_w_aus") end
            elseif lage.hagel == "keiner" then
                wert("hw_btr_l_unwetter", "hw_btr_w_keinhagel")
            elseif lage.hagel == "rueckfall" then
                wert("hw_btr_l_unwetter", { key = "hw_btr_w_hagel", BtrCalc.dezimal(lage.nHagelWirk) })
            elseif lage.hagel == "wetter" then
                wert("hw_btr_l_unwetter", { key = "hw_btr_w_hagel", BtrCalc.dezimal(lage.nHagel) })
            end
        end
        local w = f ~= nil and f.letztesWetter or nil
        if w ~= nil and (w.art == "hagel" or w.art == "sturm") then
            rows[#rows + 1] = { textKey = "hw_btr_row_wetter_letztes_" .. w.art,
                args = { { monat = w.monat }, geld(w.schaden), geld(w.erstattung) } }
        end
    end
    if HWBtr.Pacht.aktiv() then
        local a = HWBtr.Pacht.anzeige(farmId)
        if a.anzahl > 0 then
            rows[#rows + 1] = { textKey = a.vorab and "hw_btr_row_pacht_vorab" or "hw_btr_row_pacht",
                args = { a.anzahl, geld(a.monat) } }
            rows[#rows + 1] = { textKey = "hw_btr_row_pacht_sicherheit", args = {}, ampel = "gelb" }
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
        rows[#rows + 1] = { textKey = "hw_btr_row_inflation", args = { BtrCalc.dezimal(a.rate) } }
    end
    if a.leitzins and a.leitzins > 0 then
        rows[#rows + 1] = { textKey = "hw_btr_row_leitzins", args = { BtrCalc.zinsText(a.leitzins) } }
    end
    return rows
end

function M.register()
    HW.menu.registerSection("btr", { reiter = "uebersicht", titel = "hw_btr_titel_lohn", key = "btr:lohn",
        gruppe = "hw_btr_g_laufend", rows = M.uebersichtRows })
    HW.menu.registerSection("btr", { reiter = "geld", key = "btr:vertraege", rows = M.bankRows,
        titel = function() return HW.settings.isOn("V3") and "hw_btr_titel_vertraege" or "hw_btr_titel_versicherung" end })
    HW.menu.registerSection("btr", { reiter = "jahr", titel = "hw_btr_titel_wirtschaft", key = "btr:wirtschaft",
        gruppe = "hw_amt_g_berichte", rows = M.jahrRows })
end
