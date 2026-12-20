-- FS25_Hofwirtschaft - Bank: Menue-Zeilen, Faelligkeiten (B12) und Jahreszeilen (S10).
-- Alles wird auf dem SERVER berechnet und reist als Menue-Zustand zum Client.
--
-- Zeilenformat: { text = "hw_bank_...", a = ..., b = ..., c = ..., stil = "ok" | "warn" | "rot" | nil }
--   text ist ein Textschluessel mit %s-Platzhaltern fuer a, b, c.
--   Platzhalter als ZAHL = Geldbetrag in ganzen Euro (der Client formatiert), als TEXT = wird eingesetzt;
--   beginnt der Text mit "hw_", ist er selbst ein Textschluessel.
--
-- Faelligkeiten: monat = der Monat, an dessen Monatswechsel gebucht wird ("diesen Monat faellig" ist also
-- HW.month() + 1), betrag negativ = Abfluss.
--
-- NICHT angezeigt (Alex, MODULE-ANLEITUNG 7.2): Quote und Rechenweg der Haushaltspruefung, "Einnahmen laut
-- Bank", freie Rate, Hoechstkredit, die Kriterien des Dispo-Antrags in Zahlen.

local B = HWBank
local R = HWBankRegeln

-- ------------------------------------------------------------------ Steuer (nur lesen, RedTape)

-- Offener Steuerbescheid von RedTape als Faelligkeit (TaxSystem.lua:5, 542-554): gebucht wird am
-- Monatswechsel in den Kalendermonat TAX_PAYMENT_MONTH. nil, wenn nichts offen oder RedTape fehlt.
function B.steuerZeile(farmId)
    local rt = HW.access.rt()
    local tax = type(rt) == "table" and rt.TaxSystem or nil
    if type(tax) ~= "table" or type(tax.taxStatements) ~= "table" then return nil end
    local klasse = HW.access.env(HW.access.RT, "RTTaxSystem")
    local zahlMonat = type(klasse) == "table" and tonumber(klasse.TAX_PAYMENT_MONTH) or 9
    for _, s in ipairs(tax.taxStatements) do
        if type(s) == "table" and s.farmId == farmId and not s.paid and (tonumber(s.totalTax) or 0) > 0 then
            local jetzt = HW.month()
            local diff = (zahlMonat - HW.monthOfYear(jetzt)) % 12
            if diff == 0 then diff = 12 end
            return { monat = jetzt + diff, text = "hw_bank_due_steuer", betrag = -R.round(s.totalTax) }
        end
    end
    return nil
end

-- ------------------------------------------------------------------ Faelligkeiten (B12)

function B.faellig(farmId)
    local zeilen = {}
    if not B.an("B12") then return zeilen end
    local mgr = B.manager()
    local st = B.farms[farmId]
    if mgr == nil or st == nil then return zeilen end
    local jetzt = HW.month()

    -- Kreditraten der naechsten drei Monatswechsel (BankCredit bucht stumm, LoanService.lua:276-279)
    for voraus = 1, 3 do
        local hof, fz, nHof, nFz = 0, 0, 0, 0
        for _, loan in pairs(B.kredite(farmId, mgr.repository)) do
            local rate = B.rateVon(loan, voraus)
            if rate > 0 then
                local kr = st.kredite[loan.id]
                if kr ~= nil and kr.fz then
                    fz, nFz = fz + rate, nFz + 1
                else
                    hof, nHof = hof + rate, nHof + 1
                end
            end
        end
        if nHof > 0 then
            zeilen[#zeilen + 1] = { monat = jetzt + voraus, text = nHof == 1 and "hw_bank_due_rate_1" or "hw_bank_due_raten", betrag = -R.round(hof), a = tostring(nHof) }
        end
        if nFz > 0 then
            zeilen[#zeilen + 1] = { monat = jetzt + voraus, text = "hw_bank_due_fzraten", betrag = -R.round(fz), a = tostring(nFz), kenn = "fahrzeug" }
        end
    end

    -- Sollzins, wenn das Konto jetzt im Minus ist
    local stand = B.kontostand(farmId)
    if B.an("B3") and stand < 0 and not HW.intro("B3") then
        local geduldet = B.cfg("B3", "ueberzugZins") or 0
        local zinsRahmen = st.dispo.bewilligt and (B.basisZins(mgr) + (B.cfg("B3", "dispoAufschlag") or 0)) or geduldet
        local zins = R.sollzins(-stand, B.grenze(st), zinsRahmen, math.max(zinsRahmen, geduldet))
        zeilen[#zeilen + 1] = { monat = jetzt + 1, text = "hw_bank_due_sollzins", betrag = -zins }
    end

    -- Festgeld wird frei oder verlaengert sich
    local verlaengern = B.an("B4") and HW.plan.get(farmId, "bank_festgeld") ~= "auslaufen"
    for _, fg in ipairs(st.festgeld) do
        local zins = R.festgeldZins(fg.betrag, fg.satz100 / 100, fg.laufzeit)
        if verlaengern then
            zeilen[#zeilen + 1] = { monat = fg.ende, text = "hw_bank_due_festgeld_zins", betrag = zins }
        else
            zeilen[#zeilen + 1] = { monat = fg.ende, text = "hw_bank_due_festgeld_frei", betrag = fg.betrag + zins }
        end
    end

    -- Finanzierungszusage laeuft ab
    for _, kr in pairs(st.kredite) do
        if kr.fz and not kr.fertig and kr.uid == nil and (kr.bis or 0) > 0 then
            zeilen[#zeilen + 1] = { monat = kr.bis + 1, text = "hw_bank_due_zusage", betrag = 0 }
        end
    end

    local steuer = B.steuerZeile(farmId)
    if steuer ~= nil then zeilen[#zeilen + 1] = steuer end
    return zeilen
end

-- ------------------------------------------------------------------ Reiter "Uebersicht": Liquiditaet

local AMPEL_STIL = { gruen = "ok", gelb = "warn", rot = "rot" }

function B.zeilenLiquiditaet(farmId)
    local zeilen = {}
    if not B.an("B12") then return zeilen end
    local st = B.farms[farmId]
    if st == nil then return zeilen end
    local jetzt = HW.month()
    local faellig = HW.due.collect(farmId)      -- alle Module
    local stand = B.kontostand(farmId)
    local farbe, rest = R.ampel(stand, faellig, jetzt + 1, jetzt + 3, B.cfg("B12", "puffer"))
    zeilen[#zeilen + 1] = { text = "hw_bank_row_ampel_" .. farbe, a = R.round(math.abs(rest)), stil = AMPEL_STIL[farbe] }
    zeilen[#zeilen + 1] = { text = "hw_bank_row_faellig_monat", a = R.faelligSumme(faellig, jetzt + 1, jetzt + 1) }
    zeilen[#zeilen + 1] = { text = "hw_bank_row_faellig_3", a = R.faelligSumme(faellig, jetzt + 1, jetzt + 3) }

    -- Achtung
    if st.mahn.stufe > 0 then
        zeilen[#zeilen + 1] = { text = "hw_bank_row_stufe_" .. math.min(5, st.mahn.stufe), a = B.verzug.rueckSumme(st) + (st.ueber or 0), stil = st.mahn.stufe >= 2 and "rot" or "warn" }
    elseif st.warn then
        zeilen[#zeilen + 1] = { text = "hw_bank_row_achtung_grenze", a = B.grenze(st), stil = "warn" }
    end
    for _, z in ipairs(faellig) do
        if z.modul == B.ID and z.monat == jetzt + 1 and z.text == "hw_bank_due_steuer" then
            zeilen[#zeilen + 1] = { text = "hw_bank_row_achtung_steuer", a = -z.betrag, stil = "warn" }
        end
    end
    return zeilen
end

-- ------------------------------------------------------------------ Reiter "Bank & Vertraege": Konto

local KLASSE_TEXT = { sehrgut = "hw_bank_klasse_sehrgut", gut = "hw_bank_klasse_gut", mittel = "hw_bank_klasse_mittel",
    schwach = "hw_bank_klasse_schwach" }

function B.zeilenKonto(farmId)
    local zeilen = {}
    local st = B.farms[farmId]
    local mgr = B.manager()
    if st == nil or mgr == nil then return zeilen end
    local jetzt = HW.month()

    -- letzte Antwort der Bank auf einen Antrag (drei Monate lang): Ueberschrift, darunter der Satz
    if st.antwort ~= "" and jetzt - st.antwortMonat <= 3 then
        zeilen[#zeilen + 1] = { text = "hw_bank_k_antwort", kopf = true }
        zeilen[#zeilen + 1] = { text = "hw_bank_row_antwort", a = st.antwort }
    end

    -- Dispo und Ueberzug (B3): links die Bezeichnung, rechts der Wert (ab 0.4.92)
    if B.an("B3") then
        zeilen[#zeilen + 1] = { text = "hw_bank_k_dispo", kopf = true }
        local zinsUeber = B.prozent(B.cfg("B3", "ueberzugZins"))
        if st.dispo.bewilligt then
            local zinsDispo = B.prozent(B.basisZins(mgr) + (B.cfg("B3", "dispoAufschlag") or 0))
            zeilen[#zeilen + 1] = { text = "hw_bank_row_dispo", a = st.dispo.rahmen, b = zinsDispo,
                w = { key = "hw_bank_w_dispo", { geld = st.dispo.rahmen }, zinsDispo } }
            zeilen[#zeilen + 1] = { text = "hw_bank_row_ueberzug_dazu", a = B.euroCfg("B3", "ueberzugMax"), b = zinsUeber,
                w = { key = "hw_bank_w_ueberzug", { geld = B.euroCfg("B3", "ueberzugMax") }, zinsUeber } }
            if st.dispo.neu ~= nil then
                zeilen[#zeilen + 1] = { text = "hw_bank_row_dispo_kuerzung", a = st.dispo.neu, b = tostring(math.max(0, (st.dispo.ab or 0) - jetzt)),
                    w = { key = "hw_bank_w_kuerzung", { geld = st.dispo.neu }, tostring(math.max(0, (st.dispo.ab or 0) - jetzt)) } }
            end
        else
            zeilen[#zeilen + 1] = { text = "hw_bank_row_dispo_keiner", w = "hw_bank_w_keiner" }
            zeilen[#zeilen + 1] = { text = "hw_bank_row_ueberzug", a = B.grenze(st), b = zinsUeber,
                w = { key = "hw_bank_w_ueberzug", { geld = B.grenze(st) }, zinsUeber } }
            if st.dispo.sperrBis > jetzt then
                zeilen[#zeilen + 1] = { text = "hw_bank_row_dispo_sperrfrist", a = tostring(st.dispo.sperrBis - jetzt),
                    w = { key = "hw_bank_w_sperrfrist", tostring(st.dispo.sperrBis - jetzt) } }
            end
        end
        if st.zinsSoll > 0 then
            zeilen[#zeilen + 1] = { text = HW.intro("B3") and "hw_bank_row_sollzins_hinweis" or "hw_bank_row_sollzins", a = st.zinsSoll, w = { geld = st.zinsSoll } }
        end
    end

    -- Guthabenzins (B4): dieselbe Bezeichnung, rechts der Betrag oder der kurze Grund
    if B.an("B4") then
        zeilen[#zeilen + 1] = { text = "hw_bank_k_guthaben", kopf = true }
        if st.zinsHaben > 0 then
            zeilen[#zeilen + 1] = { text = "hw_bank_row_guthabenzins", a = st.zinsHaben, w = { geld = st.zinsHaben } }
        elseif st.zinsHabenGrund == "schulden" then
            zeilen[#zeilen + 1] = { text = "hw_bank_row_guthabenzins_schulden", w = "hw_bank_w_gz_schulden" }
        elseif st.zinsHabenGrund == "satz" then
            zeilen[#zeilen + 1] = { text = "hw_bank_row_guthabenzins_satz", w = "hw_bank_w_gz_satz" }
        else
            zeilen[#zeilen + 1] = { text = "hw_bank_row_guthabenzins_null", w = "hw_bank_w_gz_null" }
        end
    end
    for _, fg in ipairs(st.festgeld) do
        local zins = B.prozent(fg.satz100 / 100)
        zeilen[#zeilen + 1] = { text = "hw_bank_row_festgeld", a = fg.betrag, b = zins, c = tostring(math.max(0, fg.ende - jetzt)), nr = fg.id,
            w = { key = "hw_bank_w_festgeld", { geld = fg.betrag }, zins }, w3 = { key = "hw_bank_w_monate", tostring(math.max(0, fg.ende - jetzt)) } }
    end
    if #st.festgeld > 0 then
        zeilen[#zeilen + 1] = { text = HW.plan.get(farmId, "bank_festgeld") == "auslaufen" and "hw_bank_row_festgeld_auslaufen"
            or "hw_bank_row_festgeld_verlaengern" }
    end

    -- Kredite: Fahrzeugkredite einzeln, Hofkredite als Summe
    local hofRest, hofZahl = 0, 0
    for _, loan in pairs(B.kredite(farmId, mgr.repository)) do
        if not loan.paidOff then
            local kr = st.kredite[loan.id]
            if kr ~= nil and kr.fz then
                if kr.uid ~= nil then
                    zeilen[#zeilen + 1] = { text = "hw_bank_row_fzk", a = kr.name or "?", b = R.round(loan.restAmount or 0),
                        c = tostring(loan.restDuration or 0), nr = loan.id }
                else
                    zeilen[#zeilen + 1] = { text = "hw_bank_row_fzk_zusage", a = R.round(loan.amount or 0),
                        b = tostring(math.max(0, (kr.bis or 0) + 1 - jetzt)), nr = loan.id, stil = "warn" }
                end
            else
                hofRest, hofZahl = hofRest + (loan.restAmount or 0), hofZahl + 1
            end
        end
    end
    if hofZahl > 0 then
        zeilen[#zeilen + 1] = { text = "hw_bank_row_hofkredite", a = tostring(hofZahl), b = R.round(hofRest),
            w = { key = "hw_bank_w_hofkredite", tostring(hofZahl), { geld = R.round(hofRest) } } }
    end
    return zeilen
end

-- Die Zeilen des Kontos nach Thema (0.3.93): "konto" | "historie" | "festgeld" | "kredite"
local TEIL = { { "hw_bank_row_score", "historie" }, { "hw_bank_row_festgeld", "festgeld" },
    { "hw_bank_row_hofkredite", "kredite" }, { "hw_bank_row_fzk", "kredite" } }

function B.teilVon(text)
    for _, t in ipairs(TEIL) do
        if string.sub(tostring(text), 1, #t[1]) == t[1] then return t[2] end
    end
    return "konto"
end

function B.zeilenTeil(farmId, teil)
    local zeilen = {}
    for _, z in ipairs(B.zeilenKonto(farmId)) do
        if B.teilVon(z.text) == teil then zeilen[#zeilen + 1] = z end
    end
    if teil == "kredite" and #zeilen == 0 and B.farms[farmId] ~= nil then
        zeilen[1] = { text = "hw_bank_row_hofkredite_keine" }
    end
    return zeilen
end

-- ------------------------------------------------------------------ Jahreszeilen (S10)

function B.jahreszeilen(farmId, jahr)
    local zeilen = {}
    local _, _, arten = HW.money.total(farmId, jahr)
    local zins = (arten["bank_sollzins"] or 0) + (arten["bank_erstattung"] or 0)
    if zins ~= 0 then zeilen[#zeilen + 1] = { text = "hw_bank_rep_sollzins", betrag = zins, hw = true } end
    if (arten["bank_mahngebuehr"] or 0) ~= 0 then
        zeilen[#zeilen + 1] = { text = "hw_bank_rep_mahngebuehr", betrag = arten["bank_mahngebuehr"], hw = true }
    end
    if (arten["bank_zinsertrag"] or 0) ~= 0 then
        zeilen[#zeilen + 1] = { text = "hw_bank_rep_zinsertrag", betrag = arten["bank_zinsertrag"], hw = true }
    end
    return zeilen
end

-- ------------------------------------------------------------------ Anmeldung beim Kern

function B.registerAnzeige()
    HW.due.add(B.ID, B.faellig)
    HW.report.add(B.ID, B.jahreszeilen)
    HW.menu.registerSection(B.ID, { key = "bank:liquiditaet", reiter = "uebersicht", titel = "hw_bank_titel_liquiditaet",
        rows = B.zeilenLiquiditaet, actions = {} })
    -- Reiter "Bank und Vertraege" (ab 0.3.93 in Themen geteilt, Lauf 0.3.91: "alles in einem Kasten")
    HW.menu.registerSection(B.ID, { key = "bank:konto", reiter = "bank", titel = "hw_bank_titel_konto",
        rows = function(farmId) return B.zeilenTeil(farmId, "konto") end,
        actions = { { name = "dispo_antrag", titel = "hw_bank_btn_dispo_antrag", confirm = true },
            { name = "dispo_halbieren", titel = "hw_bank_btn_dispo_halbieren", confirm = true },
            { name = "dispo_kuendigen", titel = "hw_bank_btn_dispo_kuendigen", confirm = true },
            { name = "fz_rueckstand", titel = "hw_bank_btn_rueckstand_alle", confirm = true } } })
    HW.menu.registerSection(B.ID, { key = "bank:post", reiter = "bank", titel = "hw_bank_titel_post", beschreibung = "hw_bank_text_post",
        rows = function(farmId) return B.post.zeilen(farmId) end, actions = {} })
    HW.menu.registerSection(B.ID, { key = "bank:historie", reiter = "bank", titel = "hw_bank_titel_historie",
        beschreibung = "hw_bank_text_historie",
        rows = function(farmId) return B.akte.zeilen(farmId) end, actions = {} })
    HW.menu.registerSection(B.ID, { key = "bank:festgeld", reiter = "bank", titel = "hw_bank_titel_festgeld",
        beschreibung = "hw_bank_text_festgeld",
        rows = function(farmId) return B.zeilenTeil(farmId, "festgeld") end,
        actions = {
            -- ein Knopf: Betrag und Laufzeit werden nacheinander gewaehlt (die drei festen Knoepfe gibt es seit 0.3.93 nicht mehr)
            { name = "festgeld_neu", titel = "hw_bank_btn_festgeld_neu", confirm = false, wahl = {
                { name = "betrag", titel = "hw_bank_wahl_betrag", werte = { 25000, 50000, 100000, 250000, 500000 }, geld = true },
                { name = "laufzeit", titel = "hw_bank_wahl_laufzeit", werte = { 3, 6, 12 }, einheit = "hw_bank_wahl_monate" } } },
            { name = "festgeld_aufloesen", titel = "hw_bank_btn_festgeld_aufloesen", confirm = true },
        } })
    HW.menu.registerSection(B.ID, { key = "bank:hofkredite", reiter = "bank", titel = "hw_bank_titel_hofkredite",
        beschreibung = "hw_bank_text_hofkredite",
        rows = function(farmId) return B.zeilenTeil(farmId, "kredite") end, actions = {} })
    -- Fahrzeuge werden seit 0.3.91 im Kauffenster des Ladens finanziert (BankFinanz.lua)
end
