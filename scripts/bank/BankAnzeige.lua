-- FS25_Hofwirtschaft - Bank: Menue-Zeilen, Faelligkeiten (B12) und Jahreszeilen (S10).
-- Alles wird auf dem SERVER berechnet und reist als Menue-Zustand zum Client.
--
-- Zeilenformat: { text = "hw_bank_...", a = ..., b = ..., c = ..., stil = "ok" | "warn" | "rot" | nil }
--   text ist ein Textschluessel mit %s-Platzhaltern fuer a, b, c. Mit w (und w3) steht die Bezeichnung links und
--   der Wert rechts; kopf = true ist eine Ueberschrift. Die Farbe sagt die Lage, kein Wort wie "Gelb".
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

-- ------------------------------------------------------------------ Raten der naechsten Monatswechsel

-- Was die Bank an den naechsten n Monatswechseln einzieht: je Monat { hk, nHk, fz, nFz }. Hofkredite stehen bei
-- BankCredit, Fahrzeugfinanzierungen bei uns (in der Tilgungspause nur der Zins, am Ende die Schlussrate).
function B.ratenPlan(farmId, st, n)
    local plan = {}
    for v = 1, n do plan[v] = { hk = 0, nHk = 0, fz = 0, nFz = 0 } end
    local mgr = B.manager()
    for _, loan in pairs(B.kredite(farmId, mgr ~= nil and mgr.repository or nil)) do
        for v = 1, n do
            local rate = B.rateVon(loan, v)
            if rate > 0 then plan[v].hk, plan[v].nHk = plan[v].hk + rate, plan[v].nHk + 1 end
        end
    end
    for _, f in ipairs((st and st.fz) or {}) do
        local rest, pause = f.rest or 0, f.pause or 0
        for v = 1, n do
            if rest > 0 then
                local zins, _, zahlung, neu = B.finanz.monatsschritt(rest, (f.zins100 or 0) / 100, f.rate or 0)
                if pause > 0 then zahlung, neu, pause = zins, rest, pause - 1 end
                if zahlung > 0 then plan[v].fz, plan[v].nFz = plan[v].fz + zahlung, plan[v].nFz + 1 end
                rest = neu
            end
        end
    end
    return plan
end

-- Summe des naechsten Monatswechsels samt offenem Rueckstand (fuer die Kaufkraft aus dem Dispo)
function B.naechsteRaten(farmId)
    local st = B.farms[farmId]
    if st == nil then return 0 end
    local m = B.ratenPlan(farmId, st, 1)[1]
    return R.round(m.hk + m.fz + B.verzug.rueckSumme(st))
end

-- ------------------------------------------------------------------ Faelligkeiten (B12)

function B.faellig(farmId)
    local zeilen = {}
    if not B.an("B12") then return zeilen end
    local mgr = B.manager()
    local st = B.farms[farmId]
    if mgr == nil or st == nil then return zeilen end
    local jetzt = HW.month()

    -- Raten der naechsten drei Monatswechsel (BankCredit bucht stumm, LoanService.lua:276-279)
    for voraus, m in ipairs(B.ratenPlan(farmId, st, 3)) do
        if m.nHk > 0 then
            zeilen[#zeilen + 1] = { monat = jetzt + voraus, text = m.nHk == 1 and "hw_bank_due_rate_1" or "hw_bank_due_raten", betrag = -R.round(m.hk), a = tostring(m.nHk) }
        end
        if m.nFz > 0 then
            zeilen[#zeilen + 1] = { monat = jetzt + voraus, text = m.nFz == 1 and "hw_bank_due_fzrate_1" or "hw_bank_due_fzraten", betrag = -R.round(m.fz),
                a = tostring(m.nFz), kenn = "fahrzeug" }
        end
    end
    local rueck = R.round(B.verzug.rueckSumme(st))
    if rueck > 0 then zeilen[#zeilen + 1] = { monat = jetzt + 1, text = "hw_bank_due_rueck", betrag = -rueck } end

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

    local steuer = B.steuerZeile(farmId)
    if steuer ~= nil then zeilen[#zeilen + 1] = steuer end
    return zeilen
end

-- ------------------------------------------------------------------ Reiter "Uebersicht": Liquiditaet

local AMPEL_STIL = { gruen = "ok", gelb = "warn", rot = "rot" }

local function abbuchung(zeilen, faellig, von, bis, text, textPlus)
    local summe = R.faelligSumme(faellig, von, bis)
    zeilen[#zeilen + 1] = { text = summe > 0 and textPlus or text, w = { geld = math.abs(summe) } }
end

-- Verzug: ab der Kuendigung sagt die Zeile, was offen ist (Restbetrag, Rate, Rueckstand) und ob wirklich
-- Fahrzeuge geholt werden. Die Zahlen liefert der Verzug selbst; ohne sie bleibt die kurze Zeile wie bisher.
local function verzugZeilen(zeilen, farmId, st)
    local stufe = math.min(5, st.mahn.stufe)
    local lage = nil
    if stufe >= 4 and type(B.verzug.kurzlage) == "function" then
        local ok, res = pcall(B.verzug.kurzlage, farmId, st)
        if ok and type(res) == "table" then lage = res end
    end
    local kurz = { text = "hw_bank_row_stufe_" .. stufe, a = B.verzug.rueckSumme(st) + (st.ueber or 0), stil = stufe >= 2 and "rot" or "warn" }
    if lage == nil then
        zeilen[#zeilen + 1] = kurz
        return
    end
    -- ohne Vertrag (nur das Konto) gibt es keinen Restbetrag und keine Rate zu nennen
    local vertrag = (lage.restschuld or 0) > 0
    if stufe >= 5 or not vertrag then zeilen[#zeilen + 1] = kurz end
    if vertrag then
        zeilen[#zeilen + 1] = { text = "hw_bank_row_gekuendigt", a = R.round(lage.restschuld or 0), b = R.round(lage.rate or 0),
            c = R.round(lage.offen or 0), stil = "rot" }
    end
    if lage.holt == true then zeilen[#zeilen + 1] = { text = "hw_bank_row_holt", stil = "rot" } end
end

function B.zeilenLiquiditaet(farmId)
    local zeilen = {}
    if not B.an("B12") then return zeilen end
    local st = B.farms[farmId]
    if st == nil then return zeilen end
    local jetzt = HW.month()
    local faellig = HW.due.collect(farmId)      -- alle Module
    local stand = B.kontostand(farmId)
    local farbe, rest = R.ampel(stand, faellig, jetzt + 1, jetzt + 3, B.cfg("B12", "puffer"))

    -- offene Zahlungen zuerst
    if st.mahn.stufe > 0 then
        verzugZeilen(zeilen, farmId, st)
    elseif st.warn then
        zeilen[#zeilen + 1] = { text = "hw_bank_row_achtung_grenze", a = B.grenze(st), stil = "warn" }
    end
    zeilen[#zeilen + 1] = { text = "hw_bank_row_ampel_" .. farbe, a = R.round(math.abs(rest)), stil = AMPEL_STIL[farbe] }
    abbuchung(zeilen, faellig, jetzt + 1, jetzt + 1, "hw_bank_row_faellig_monat", "hw_bank_row_zufluss_monat")
    abbuchung(zeilen, faellig, jetzt + 1, jetzt + 3, "hw_bank_row_faellig_3", "hw_bank_row_zufluss_3")
    zeilen[#zeilen + 1] = { text = "hw_bank_text_ampel" }
    -- eine Zeile fuer alles, was die Bank am naechsten Monatswechsel an Raten einzieht (mit Hofkredit)
    local m = B.ratenPlan(farmId, st, 1)[1]
    local vertraege = m.nHk + m.nFz
    if vertraege > 0 then
        zeilen[#zeilen + 1] = { text = vertraege == 1 and "hw_bank_row_raten_alle_1" or "hw_bank_row_raten_alle",
            a = R.round(m.hk + m.fz), b = tostring(vertraege) }
    end
    for _, z in ipairs(faellig) do
        if z.modul == B.ID and z.monat == jetzt + 1 and z.text == "hw_bank_due_steuer" then
            zeilen[#zeilen + 1] = { text = "hw_bank_row_achtung_steuer", a = -z.betrag, stil = "warn" }
        end
    end
    return zeilen
end

-- ------------------------------------------------------------------ Reiter "Bank & Vertraege": Konto und Festgeld

local function prozent(satz) return B.prozent(satz) .. " %" end

local function istFestgeldAntwort(key)
    return string.sub(key or "", 1, 19) == "hw_bank_antwort_fg_"
end

-- letzte Antwort der Bank auf einen Antrag (drei Monate lang), je Seite nur die passenden
local function antwortZeilen(zeilen, st, festgeld)
    if st.antwort ~= "" and HW.month() - st.antwortMonat <= 3 and istFestgeldAntwort(st.antwort) == festgeld then
        zeilen[#zeilen + 1] = { text = "hw_bank_k_antwort", kopf = true }
        local a = st.antwort
        if a == "hw_bank_antwort_fg_min" then a = { key = a, { geld = B.euroCfg("B4", "festgeldMin") } } end
        zeilen[#zeilen + 1] = { text = "hw_bank_row_antwort", a = a }
    end
end

function B.zeilenKonto(farmId)
    local zeilen = {}
    local st = B.farms[farmId]
    local mgr = B.manager()
    if st == nil or mgr == nil then return zeilen end
    local jetzt = HW.month()
    antwortZeilen(zeilen, st, false)

    local gruender = B.gruender.wahlRest(farmId, st)
    if gruender > 0 and B.darlehen.hindernis(farmId, st, B.akte.p()) == nil then
        local key = gruender == 1 and "hw_bank_gr_hinweis_1" or "hw_bank_gr_hinweis"
        zeilen[#zeilen + 1] = { text = key, a = tostring(gruender) }
    end

    local stand = R.round(B.kontostand(farmId))
    local linie = B.grenze(st)
    zeilen[#zeilen + 1] = { text = "hw_bank_k_konto", kopf = true }
    zeilen[#zeilen + 1] = { text = "hw_bank_row_stand", w = { geld = stand }, stil = stand < -linie and "rot" or (stand < 0 and "warn" or nil) }
    if B.an("B3") then
        local zinsUeber = prozent(B.cfg("B3", "ueberzugZins") or 0)
        if st.dispo.bewilligt then
            local zinsDispo = prozent(B.basisZins(mgr) + (B.cfg("B3", "dispoAufschlag") or 0))
            zeilen[#zeilen + 1] = { text = "hw_bank_row_dispo", w = { key = "hw_bank_w_dispo", { geld = st.dispo.rahmen }, zinsDispo } }
            if stand < 0 then zeilen[#zeilen + 1] = { text = "hw_bank_row_genutzt", w = { geld = -stand }, stil = "warn" } end
            zeilen[#zeilen + 1] = { text = "hw_bank_row_ueberzug_dazu", w = { key = "hw_bank_w_ueberzug", { geld = B.euroCfg("B3", "ueberzugMax") }, zinsUeber } }
            if st.dispo.neu ~= nil then
                zeilen[#zeilen + 1] = { text = "hw_bank_row_dispo_kuerzung", w = { key = "hw_bank_w_kuerzung", { geld = st.dispo.neu }, { monat = st.dispo.ab or jetzt } },
                    stil = "warn" }
            end
            zeilen[#zeilen + 1] = { text = "hw_bank_row_einkaufen", w = { geld = math.max(0, stand + B.dispoKaufkraft(farmId)) } }
        else
            zeilen[#zeilen + 1] = { text = "hw_bank_row_dispo", w = "hw_bank_w_keiner" }
            zeilen[#zeilen + 1] = { text = "hw_bank_row_ueberzug", w = { key = "hw_bank_w_ueberzug", { geld = linie }, zinsUeber } }
            if st.dispo.sperrBis > jetzt then
                zeilen[#zeilen + 1] = { text = "hw_bank_row_dispo_sperrfrist", w = { monat = st.dispo.sperrBis } }
            end
        end
        if st.zinsSoll > 0 and not HW.intro("B3") then
            zeilen[#zeilen + 1] = { text = "hw_bank_row_sollzins", w = { geld = st.zinsSoll }, stil = "warn" }
        end
    end

    -- Guthabenzins (B4): rechts der Betrag oder der kurze Grund
    if B.an("B4") then
        local w = "hw_bank_w_gz_null"
        if st.zinsHaben > 0 then w = { geld = st.zinsHaben }
        elseif st.zinsHabenGrund == "schulden" then w = "hw_bank_w_gz_schulden"
        elseif st.zinsHabenGrund == "satz" then w = "hw_bank_w_gz_satz" end
        zeilen[#zeilen + 1] = { text = "hw_bank_row_guthabenzins", w = w }
    end
    -- statt eines Briefs jeden Monat: was zuletzt eingezogen wurde
    local e = st.einzug
    if type(e) == "table" and (e.raten or 0) > 0 and jetzt - (e.monat or 0) <= 1 then
        local w = { key = "hw_bank_w_einzug", tostring(e.raten), { geld = e.summe or 0 } }
        if tonumber(e.raten) == 1 then w = { key = "hw_bank_w_einzug_1", { geld = e.summe or 0 } } end
        zeilen[#zeilen + 1] = { text = "hw_bank_row_einzug", w = w }
    end
    if B.an("B3") then zeilen[#zeilen + 1] = { text = "hw_bank_text_dispo" } end
    return zeilen
end

function B.zeilenFestgeld(farmId)
    local zeilen = {}
    local st = B.farms[farmId]
    if st == nil then return zeilen end
    local jetzt = HW.month()
    antwortZeilen(zeilen, st, true)
    if #st.festgeld == 0 then
        zeilen[#zeilen + 1] = { text = "hw_bank_row_festgeld_keins" }
        return zeilen
    end
    zeilen[#zeilen + 1] = { text = "hw_bank_k_festgeld", kopf = true }
    for _, fg in ipairs(st.festgeld) do
        zeilen[#zeilen + 1] = { text = "hw_bank_row_festgeld", nr = fg.id,
            w = { key = "hw_bank_w_festgeld", { geld = fg.betrag }, prozent(fg.satz100 / 100) }, w3 = { monat = fg.ende } }
    end
    zeilen[#zeilen + 1] = { text = HW.plan.get(farmId, "bank_festgeld") == "auslaufen" and "hw_bank_row_festgeld_auslaufen"
        or "hw_bank_row_festgeld_verlaengern" }
    return zeilen
end

-- Hofkredite als Uebersicht, solange BankHofkredit.lua keine eigenen Eintraege liefert
function B.zeilenHofkredite(farmId)
    local zeilen = {}
    local st = B.farms[farmId]
    local mgr = B.manager()
    if st == nil or mgr == nil then return zeilen end
    local rest, zahl, raten = 0, 0, 0
    for _, loan in pairs(B.kredite(farmId, mgr.repository)) do
        if not loan.paidOff then
            rest, zahl, raten = rest + (loan.restAmount or 0), zahl + 1, raten + B.rateVon(loan, 1)
        end
    end
    if zahl == 0 then return zeilen end      -- ohne Darlehen steht nur "Neues Hofdarlehen" in der Liste
    zeilen[1] = { text = "hw_bank_row_hofkredite", w = { key = "hw_bank_w_hofkredite", tostring(zahl), { geld = R.round(rest) } } }
    zeilen[2] = { text = "hw_bank_row_hofraten", w = { geld = R.round(raten) } }
    return zeilen
end

-- ------------------------------------------------------------------ Aktionen: Folgen und Gruende

local function ausDispoAntrag(farmId)
    if not B.an("B3") then return "hw_bank_antwort_aus" end
    local st = B.farms[farmId]
    if st == nil then return nil end
    local monat = HW.month()
    if monat < (st.dispo.sperrBis or 0) then return { key = "hw_bank_aus_dispo_bis", { monat = st.dispo.sperrBis } } end
    if (st.dispo.antragMonat or -1) == monat then return "hw_bank_aus_dispo_frist" end
    return nil
end

local function ausOhneDispo(farmId)
    local st = B.farms[farmId]
    if st == nil or not st.dispo.bewilligt then return "hw_bank_aus_kein_dispo" end
    return nil
end

local function ausHalbieren(farmId)
    local grund = ausOhneDispo(farmId)
    if grund ~= nil then return grund end
    if B.post.halbZuKlein(B.farms[farmId]) then return "hw_bank_aus_dispo_klein" end
    return nil
end

-- MP-05: der Knopf schickt mit, was der Spieler gesehen hat
local function argsDispo(farmId)
    local st = B.farms[farmId]
    return st ~= nil and { stand = st.dispo.rahmen } or nil
end

local function argsFestgeld(farmId)
    local st = B.farms[farmId]
    local fg = st ~= nil and st.festgeld[#st.festgeld] or nil
    return fg ~= nil and { id = fg.id } or nil
end

-- welchen Stand der Knopf "Festgeld anlegen" gezeigt hat (zwei Spieler zugleich legen nicht zwei an)
local function argsFestgeldNeu(farmId)
    local st = B.farms[farmId]
    return st ~= nil and { stand = st.festgeldNr or 0 } or nil
end

local function ausRueckstand(farmId)
    local st = B.farms[farmId]
    if st == nil or B.verzug.rueckSumme(st) <= 0 then return "hw_bank_aus_kein_rueckstand" end
    return nil
end

local function ausFestgeldNeu()
    if not B.an("B4") then return "hw_bank_antwort_aus" end
    return nil
end

local function ausFestgeldAuf(farmId)
    local st = B.farms[farmId]
    if st == nil or #st.festgeld == 0 then return "hw_bank_aus_kein_festgeld" end
    if B.akte.gebunden(st) then return "hw_bank_aus_gebunden" end
    return nil
end

-- ------------------------------------------------------------------ Festgeld: Auswahl und Rueckfrage

local FESTGELD_WERTE = { 25000, 50000, 100000, 250000, 500000 }

-- nur Betraege anbieten, die auch angenommen werden (der Mindestbetrag steigt mit dem Preisniveau); zu jeder Laufzeit
-- der Zins, den es gerade gaebe (saetze100 reist mit zum Spieler-PC, fuer die Rueckfrage)
local function festgeldWahl(betrag, laufzeit)
    local minimum = B.euroCfg("B4", "festgeldMin")
    local werte = { minimum }
    for _, x in ipairs(FESTGELD_WERTE) do
        if x > minimum then werte[#werte + 1] = x end
    end
    betrag.werte = werte
    local mgr = B.manager()
    if mgr == nil then return end
    local texte, saetze = {}, {}
    for i, monate in ipairs(laufzeit.werte) do
        local satz = R.festgeldSatz(B.basisZins(mgr), B.cfg("B4", "abschlag"), monate, B.festgeldBonus()) or 0
        saetze[i] = R.round(satz * 100)
        texte[i] = { key = "hw_bank_wahl_laufzeit_zins", monate, prozent(saetze[i] / 100) }
    end
    laufzeit.texte, laufzeit.saetze100 = texte, saetze
end

-- C: die Rueckfrage nennt Betrag, Laufzeit und den Zinsertrag der getroffenen Wahl
local function festgeldFrage(orig, a, antworten)
    local action = type(a) == "table" and a.action or nil
    if action ~= nil and action.modul == B.ID and action.name == "festgeld_neu" and action.wahl ~= nil and antworten ~= nil then
        local betrag = action.wahl[1].werte[antworten[1] or 0]
        local monate = action.wahl[2].werte[antworten[2] or 0]
        local satz = (action.wahl[2].saetze100 or {})[antworten[2] or 0]
        if betrag ~= nil and monate ~= nil and satz ~= nil then
            local kopie = {}
            for k, v in pairs(action) do kopie[k] = v end
            kopie.folge = { key = "hw_bank_folge_festgeld_ertrag", { geld = betrag }, monate,
                { geld = R.festgeldZins(betrag, satz / 100, monate) } }
            return orig({ titel = a.titel, action = kopie }, antworten)
        end
    end
    return orig(a, antworten)
end

-- ------------------------------------------------------------------ Anmeldung beim Kern

-- ------------------------------------------------------------------ Reiter "Bank": Einstufung der Bank

-- was die Bank zurzeit mitgeht, was am meisten weiterbringt (immer nur ein Punkt) und was ueberhaupt zaehlt
local function einstufungZusatz(farmId, st)
    local zeilen = {}
    local zutrauen = st.bon ~= nil and tonumber(st.bon.zutrauen) or nil
    if zutrauen ~= nil and zutrauen < 0 then
        -- zurzeit kein Preis: ein ganzer Satz sagt, was zuerst kommt
        for name, wert in pairs(B.akte.ZUTRAUEN) do
            if wert == zutrauen then zeilen[#zeilen + 1] = { text = "hw_bank_row_zutrauen_" .. name } end
        end
    elseif zutrauen ~= nil then
        zeilen[#zeilen + 1] = { text = "hw_bank_row_zutrauen",
            w = zutrauen > 0 and { key = "hw_bank_w_zutrauen", { geld = zutrauen } } or "hw_bank_w_zutrauen_klein" }
    end
    local weg = B.akte.zeilenWeg(st)
    zeilen[#zeilen + 1] = { text = (#weg > 0 and ((st.bon or {}).stufe or 0) < 4) and "hw_bank_row_weiter" or "hw_bank_row_weiter_oben", a = "hw_bank_mittel_" .. B.post.punkt(farmId, st) }
    zeilen[#zeilen + 1] = { text = "hw_bank_row_zaehlt" }
    for _, z in ipairs(weg) do zeilen[#zeilen + 1] = z end
    return zeilen
end

-- die Zeilen der Akte (BankAkte), davor "Aus deiner Akte" eingeschoben, was der Hof wissen will. Die allgemeinen
-- Saetze "was hilft" der Akte ersetzt der eine Punkt.
local ERSETZT = { hw_bank_row_hilft = true, hw_bank_row_hk_hilft = true }
function B.zeilenEinstufung(farmId)
    local akte = B.akte.zeilen(farmId)
    local st = B.farms[farmId]
    if st == nil or #akte == 0 then return akte end
    local zeilen, fertig = {}, false
    local function zusatz()
        for _, z in ipairs(einstufungZusatz(farmId, st)) do zeilen[#zeilen + 1] = z end
        fertig = true
    end
    for _, z in ipairs(akte) do
        if z.text == "hw_bank_k_akte" and not fertig then zusatz() end
        if not ERSETZT[z.text] then zeilen[#zeilen + 1] = z end
    end
    if not fertig then zusatz() end
    return zeilen
end

-- "Darauf schaut deine Bank": Umsatz und Betriebsergebnis der letzten zwoelf Monate, ohne Investitionen. Die Zahlen
-- kommen vom Amt (dieselbe Rechnung wie im Jahresabschluss); ohne Amt oder RedTape gibt es den Eintrag nicht.
function B.zeilenSchaut(farmId)
    local z = HW.facts.get("betriebszahlen", farmId, nil)
    if type(z) ~= "table" or B.farms[farmId] == nil then return {} end
    if (z.monate or 0) <= 0 then return { { text = "hw_bankv_row_schaut_leer" } } end
    return {
        { text = "hw_bankv_row_schaut_umsatz", w = { geld = z.umsatz } },
        { text = "hw_bankv_row_schaut_ergebnis", w = { geld = z.ergebnis } },
        { text = "hw_bankv_row_schaut_info" },
    }
end

-- Zeilen fuer die Liste "Heute": Rueckstand (Muss), Startpaket, Jahresziel
B.HEUTE_ENDSPURT = 6      -- im Rueckstand UND in den letzten Monaten: Muss (fragt vor dem Schlafen nach)

local function heuteStartpaket(farmId, st, rows)
    local D = B.darlehen
    local d = st.gruend ~= nil and st.gruend.d or nil
    if d == nil then
        if #D.zeilenHinweis(farmId) == 0 then return end
        local n = B.gruender.wahlRest(farmId, st, B.akte.p())
        rows[#rows + 1] = { block = "lang", key = "bank:startpaket", text = "hw_bank_heute_sp_waehlen",
            rechts = { key = "hw_core_heute_noch_monate", n }, ort = "hw_core_heute_ort_start", ziel = "hwStart" }
        return
    end
    if d.stand ~= "offen" then return end
    local rest, rueck, blatt = nil, false, {}
    for _, e in ipairs(d.et or {}) do
        if e.s == "offen" or e.s == "nachfrist" then
            local r = math.max(0, D.frist(e) - d.aktiv)
            rest = math.min(rest or r, r)
            if e.s == "nachfrist" then rueck = true end
            for _, k in ipairs(e.k) do
                local ist, soll, wort = D.anzeigeStand(farmId, st, d, e, k)      -- dieselbe Rechnung wie die Seite
                if wort == "hw_bank_gr_w_knapp" or wort == "hw_bank_gr_w_gefahr" then rueck = true end
                -- jedes offene Ziel mit seinen Zahlen: die Zeile sagt, was fehlt
                blatt[#blatt + 1] = { "hw_bank_gr_k_" .. D.kritName(k), { key = "hw_bank_gr_von", D.zahl(k, ist), D.zahl(k, soll), wort } }
            end
        end
    end
    if rest == nil then return end
    local muss = rueck and rest <= B.HEUTE_ENDSPURT
    rows[#rows + 1] = { block = muss and "muss" or "lang", key = "bank:startpaket",
        text = rueck and "hw_bank_heute_sp_rueck" or "hw_bank_heute_sp", rechts = { key = "hw_core_heute_noch_monate", rest },
        folge = rueck and "hw_bank_heute_sp_folge" or nil, zeilen = blatt, ort = "hw_core_heute_ort_start", ziel = "hwStart" }
end

function B.heuteZeilen(farmId)
    local rows = {}
    local st = B.farms[farmId]
    if st == nil then return rows end
    if st.mahn ~= nil and (st.mahn.stufe or 0) > 0 then
        rows[#rows + 1] = { block = "muss", key = "bank:rueckstand", text = "hw_bank_heute_rueckstand",
            folge = "hw_bank_heute_rueckstand_folge", rechts = "hw_core_heute_monatsende", ort = "hw_core_heute_ort_bank", ziel = "hwBank" }
    end
    heuteStartpaket(farmId, st, rows)
    local z = st.ziel
    if z ~= nil and z.ids ~= nil then
        if z.wahl ~= nil then
            rows[#rows + 1] = { block = "lang", key = "bank:ziel", text = "hw_bank_ziel_titel", rechts = B.ziel.stand(farmId, st, z),
                bis = { monat = z.ab + 12 }, ort = "hw_core_heute_ort_bank", ziel = "hwBank" }
        elseif #B.ziel.zeilen(farmId) > 0 and B.ziel.zeilen(farmId)[1].text == "hw_bank_ziel_frage" then
            rows[#rows + 1] = { block = "lang", key = "bank:ziel", text = "hw_bank_heute_ziel_frage", ort = "hw_core_heute_ort_bank", ziel = "hwBank" }
        end
    end
    return rows
end

function B.registerAnzeige()
    HW.due.add(B.ID, B.faellig)
    HW.heute.add(B.ID, B.heuteZeilen)
    HW.menu.registerSection(B.ID, { key = "bank:liquiditaet", reiter = "uebersicht", titel = "hw_bank_titel_liquiditaet",
        rows = B.zeilenLiquiditaet, actions = {} })
    -- Reiter "Bank und Vertraege" (ab 0.3.93 in Themen geteilt)
    local geld = "TRANSFER_MONEY"
    local wahlBetrag = { name = "betrag", titel = "hw_bank_wahl_betrag", werte = FESTGELD_WERTE, geld = true }
    local wahlLaufzeit = { name = "laufzeit", titel = "hw_bank_wahl_laufzeit", werte = { 3, 6, 12 }, einheit = "hw_bank_wahl_monate" }
    HW.hooks.wrap(HW.menu, "confirmText", B.ID, festgeldFrage, { label = "HW.menu.confirmText (Bank)" })
    B.post.register()      -- Haken der Bankpost: Beitritt, Seite gelesen, Meldungen an alle
    HW.menu.registerSection(B.ID, { key = "bank:konto", reiter = "geld", titel = "hw_bank_titel_konto", reihenfolge = 10,
        rows = B.zeilenKonto,
        actions = {
            { name = "dispo_antrag", titel = "hw_bank_btn_dispo_antrag", folge = "hw_bank_folge_dispo_antrag", aus = ausDispoAntrag, recht = geld },
            { name = "dispo_halbieren", titel = "hw_bank_btn_dispo_halbieren", folge = "hw_bank_folge_dispo_weniger", aus = ausHalbieren, recht = geld, args = argsDispo },
            { name = "dispo_kuendigen", titel = "hw_bank_btn_dispo_kuendigen", folge = "hw_bank_folge_dispo_weniger", aus = ausOhneDispo, recht = geld, args = argsDispo },
            { name = "fz_rueckstand", titel = "hw_bank_btn_rueckstand_alle", folge = "hw_bank_folge_rueckstand", aus = ausRueckstand, recht = geld } } })
    -- eigener Reiter, nur solange gewaehlt werden kann oder ein Paket laeuft (HWMenu blendet leere Startpaket-Reiter aus)
    HW.menu.registerSection(B.ID, { key = "bank:gruender", reiter = "start", gruppe = "hw_bank_gr_g_info", reihenfolge = 15,
        titel = function(farmId) return B.darlehen.von(B.farms[farmId]) ~= nil and "hw_bank_gr_euer" or "hw_bank_gr_worum" end,
        rows = function(farmId) return B.darlehen.reiterZeilen(farmId) end, actions = {} })
    -- dazu, solange gewaehlt werden kann, ein kurzer Hinweis mit dem Weg in der Uebersicht
    HW.menu.registerSection(B.ID, { key = "bank:startpaket_hinweis", reiter = "uebersicht", titel = "hw_bank_gr_titel", nurOhneWirt = true,
        rows = function(farmId) return B.darlehen.zeilenHinweis(farmId) end, actions = {} })
    HW.menu.registerSection(B.ID, { key = "bank:post", reiter = "geld", nurOhneWirt = true, titel = "hw_bank_titel_post", beschreibung = "hw_bank_text_post",
        reihenfolge = 35, rows = function(farmId) return B.post.zeilen(farmId) end, actions = {} })
    HW.menu.registerSection(B.ID, { key = "bank:schaut", reiter = "jahr", titel = "hw_bankv_titel_schaut",
        reihenfolge = 25, rows = B.zeilenSchaut, actions = {} })
    HW.menu.registerSection(B.ID, { key = "bank:historie", reiter = "jahr", titel = "hw_bank_titel_historie",
        beschreibung = "hw_bank_text_historie", reihenfolge = 30,
        rows = B.zeilenEinstufung, actions = {} })
    HW.menu.registerSection(B.ID, { key = "bank:festgeld", reiter = "geld", gruppe = "hw_core_g_sparen", titel = "hw_bank_titel_festgeld",
        beschreibung = "hw_bank_text_festgeld", reihenfolge = 40,
        rows = function(farmId)
            festgeldWahl(wahlBetrag, wahlLaufzeit)      -- der Kern liest die Wahl erst nach den Zeilen
            return B.zeilenFestgeld(farmId)
        end,
        actions = {
            -- ein Knopf: Betrag und Laufzeit werden nacheinander gewaehlt
            { name = "festgeld_neu", titel = "hw_bank_btn_festgeld_neu", folge = "hw_bank_folge_festgeld_neu", aus = ausFestgeldNeu, recht = geld, args = argsFestgeldNeu, wahl = { wahlBetrag, wahlLaufzeit } },
            { name = "festgeld_aufloesen", titel = "hw_bank_btn_festgeld_aufloesen", folge = "hw_bank_folge_festgeld_auf", aus = ausFestgeldAuf, recht = geld, args = argsFestgeld },
        } })
    -- Seite "Hofkredite": BankHofkredit.lua (nutzt B.zeilenHofkredite fuer die Summenzeilen)
    -- Fahrzeuge werden seit 0.3.91 im Kauffenster des Ladens finanziert (BankFinanz.lua)
end
