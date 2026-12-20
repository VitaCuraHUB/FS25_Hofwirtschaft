-- FS25_Hofwirtschaft - Bank: Monatslauf. Nur Server, vom Kern nach BankCredits Rateneinzug gerufen
-- (onBankMonth, hinter LoanService.collectAll). Der Kern sorgt dafuer, dass jeder Monat genau einmal laeuft
-- und ausgelassene Monate einzeln nachgeholt werden (ctx.nachgeholt).
--
-- Reihenfolge je Hof:
--   1 Historie: Einnahmen des abgeschlossenen Monats aus BankCredits Zaehlung uebernehmen
--   2 Kredite beobachten: eingezogene Raten und getilgte Kredite -> Zahlungshistorie (B6)
--   3 Fahrzeugkredit-Zusagen ohne Kauf laufen ab (B9)
--   4 Festgeld wird faellig (B4)
--   5 Mahnleiter, dann Sollzins aufs Minus (B7, B3); bewilligten Dispo neu bemessen
--   6 Guthabenzins (B4)
--   7 Nettostand merken, Vorwarnung Steuer (B12), Zustand zum Client

local B = HWBank
local R = HWBankRegeln

local HISTORIE_MONATE = 24      -- so viele Monate Einnahmen und Nettostand bleiben gespeichert
local FERTIG_MONATE = 12        -- getilgte Kredite bleiben so lange in der Liste

local function kuerzen(reihe, monat)
    for m in pairs(reihe) do
        if m < monat - HISTORIE_MONATE then reihe[m] = nil end
    end
end

-- BankCredits Einkommenszaehlung eines Hofs: Periodenindex -> Betrag (IncomeTracker.lua:83-91), nil ohne Eintrag
local function bcHistorie(mgr, farmId)
    local h = nil
    pcall(function() h = mgr.incomeTracker.history[farmId] end)
    return type(h) == "table" and h or nil
end

-- Beim ersten Lauf: frueher gezaehlte Monate aus BankCredit uebernehmen, damit ein bestehender Hof nicht
-- bei null anfaengt. Monate vor dem aeltesten Eintrag bleiben unbekannt.
local function historieVorbelegen(st, hist, monat)
    st.gesaet = true
    if hist == nil then return 0 end
    local aeltester = nil
    for idx in pairs(hist) do
        if type(idx) == "number" and (aeltester == nil or idx < aeltester) then aeltester = idx end
    end
    if aeltester == nil then return 0 end
    local n = 0
    for m = math.max(aeltester - B.BC_INDEX_OFFSET, monat - 12), monat - 2 do
        if st.einnahmen[m] == nil then
            st.einnahmen[m] = R.round(hist[m + B.BC_INDEX_OFFSET] or 0)
            n = n + 1
        end
    end
    return n
end

local function scoreAendern(st, farmId, delta, grund)
    if delta == 0 then return end
    local alt = st.score
    st.score = R.scoreAendern(st.score, delta)
    if st.score ~= alt then
        HW.log(B.ID, string.format("Hof %d: Zahlungshistorie %d -> %d (%s)", farmId, alt, st.score, grund))
    end
end
B.scoreAendernHof = scoreAendern

-- ------------------------------------------------------------------ 2 Kredite beobachten (B6)

local function krediteBeobachten(st, farmId, mgr, monat, stand)
    local jahr = HW.yearOf(monat)
    if st.scoreJahr ~= jahr then
        st.scoreJahr = jahr
        st.scorePlus = 0
    end
    local b6 = B.an("B6")
    local tilgP = {
        klein = B.euroCfg("B6", "tilgKlein"), gross = B.euroCfg("B6", "tilgGross"),
        plusKlein = B.cfg("B6", "tilgPlusKlein"), plusGross = B.cfg("B6", "tilgPlusGross"),
        minRaten = B.cfg("B6", "tilgMinRaten"),
    }
    for _, loan in pairs(B.kredite(farmId, mgr.repository)) do
        local kr = st.kredite[loan.id]
        if kr == nil and not loan.paidOff then
            -- seit dem letzten Monatswechsel im Spiel aufgenommen: die erste Rate ist gerade eingezogen worden
            -- und wird unten wie jede andere gewertet
            kr = B.kreditEintrag(loan, monat)
            B.akte.vertrag(farmId, st, false)      -- ein neuer Hofkredit zaehlt als neuer Vertrag
            if kr.raten > 0 then
                kr.raten = kr.raten - 1
                kr.restD = kr.restD + 1
            end
            st.kredite[loan.id] = kr
        end
        if kr ~= nil and not kr.fertig then
            local rest = loan.restDuration or 0
            if loan.type ~= 3 then
                local planmaessig = rest < kr.restD and not (loan.paidOff and kr.restD > 1)
                if planmaessig then
                    kr.raten = kr.raten + 1
                    if b6 then
                        local plus = R.scoreRate(stand >= 0, st.scorePlus, B.cfg("B6", "ratenPlusJahr"))
                        if plus > 0 then
                            st.scorePlus = st.scorePlus + plus
                            scoreAendern(st, farmId, plus, "Rate puenktlich")
                        end
                    end
                end
            end
            kr.restD = rest
            if loan.paidOff then
                kr.fertig = true
                kr.fertigMonat = monat
                local bonus = b6 and R.scoreTilgung(kr.betrag, kr.raten, tilgP) or 0
                if bonus > 0 then
                    st.getilgt = st.getilgt + 1
                    scoreAendern(st, farmId, bonus, string.format("Kredit ueber %d sauber getilgt", kr.betrag))
                    HW.notify(farmId, "sammel", "hw_bank_msg_getilgt", B.euro(kr.betrag))
                end
            end
        end
    end
    for loanId, kr in pairs(st.kredite) do
        if kr.fertig and monat - (kr.fertigMonat or 0) > FERTIG_MONATE then st.kredite[loanId] = nil end
    end
end

-- ------------------------------------------------------------------ 3 Zusagen (B9)

local function zusagenPruefen(st, farmId, monat)
    for _, kr in pairs(st.kredite) do
        if kr.fz and not kr.fertig and kr.uid == nil and (kr.bis or 0) > 0 and monat > kr.bis then
            kr.fz, kr.bis = false, 0
            HW.notify(farmId, "sammel", "hw_bank_msg_zusage_abgelaufen")
            HW.log(B.ID, string.format("Hof %d: Finanzierungszusage ohne Kauf abgelaufen, Kredit laeuft als Hofkredit weiter", farmId))
        end
    end
end

-- ------------------------------------------------------------------ 4 Festgeld (B4)

local function bonusTabelle()
    return { [3] = B.cfg("B4", "bonus3"), [6] = B.cfg("B4", "bonus6"), [12] = B.cfg("B4", "bonus12") }
end
B.festgeldBonus = bonusTabelle

local function festgeldFaellig(st, farmId, mgr, monat)
    local bleibt = {}
    local verlaengern = B.an("B4") and HW.plan.get(farmId, "bank_festgeld") ~= "auslaufen"
    for _, fg in ipairs(st.festgeld) do
        if fg.ende > monat then
            bleibt[#bleibt + 1] = fg
        else
            local zins = R.festgeldZins(fg.betrag, fg.satz100 / 100, fg.laufzeit)
            if zins > 0 then HW.money.book(farmId, zins, "bank_zinsertrag") end
            local satz = verlaengern and R.festgeldSatz(B.basisZins(mgr), B.cfg("B4", "abschlag"), fg.laufzeit, bonusTabelle()) or nil
            if satz ~= nil then
                fg.start, fg.ende, fg.satz100 = monat, monat + fg.laufzeit, R.round(satz * 100)
                bleibt[#bleibt + 1] = fg
                HW.notify(farmId, "sammel", "hw_bank_msg_festgeld_verlaengert", B.euro(fg.betrag), B.euro(zins))
            else
                HW.money.book(farmId, fg.betrag, "bank_festgeld")
                HW.notify(farmId, "sammel", "hw_bank_msg_festgeld_frei", B.euro(fg.betrag), B.euro(zins))
            end
        end
    end
    st.festgeld = bleibt
end

-- ------------------------------------------------------------------ 5 Mahnleiter, Sollzins, Dispo (B7, B3)

local function lagerwert(mgr, farmId)
    local wert = 0
    pcall(function() wert = mgr.creditService:getInventoryValue(farmId) end)
    return type(wert) == "number" and wert or 0
end

local function mahnGebuehr(farmId)
    local gebuehr = B.euroCfg("B7", "mahnGebuehr")
    if gebuehr <= 0 then return 0 end
    return -HW.money.book(farmId, -gebuehr, "bank_mahngebuehr")
end

local function dispoEntziehen(st, farmId, monat)
    if not st.dispo.bewilligt then return end
    st.dispo.bewilligt, st.dispo.rahmen = false, 0
    st.dispo.sperrBis = monat + (B.cfg("B3", "dispoSperrfrist") or 0)
    HW.log(B.ID, string.format("Hof %d: Dispo entzogen (Mahnstufe 3)", farmId))
end

local function ueberzugMonat(st, farmId, mgr, monat, stand)
    local grenze = B.grenze(st)
    if stand < 0 and not st.minusGesehen then
        st.minusGesehen = true
        HW.log(B.ID, string.format("G10: Hof %d hat am Monatswechsel einen negativen Kontostand (%d) - das Konto KANN ins Minus gehen", farmId, R.round(stand)))
    end

    -- Mahnleiter
    local ereignis = stand < 0 and "im_rahmen" or "ruhe"
    local vorher = st.mahn.stufe
    st.warn = false
    if B.an("B7") then
        local neu
        neu, ereignis = R.mahnSchritt(st.mahn, { stand = stand, grenze = grenze, lagerwert = lagerwert(mgr, farmId),
            einfuehrung = HW.intro("B7"), warnAb = B.cfg("B7", "warnAb") })
        st.mahn = neu
    elseif stand >= 0 then
        st.mahn = { stufe = 0, minusMonate = 0 }
    end
    local ueber = math.max(0, -stand - grenze)
    st.ueber = R.round(ueber)
    -- drei offene Raten einer Fahrzeugfinanzierung halten die Sperre, auch wenn das Konto im Plus ist
    if stand >= 0 and st.sperre and B.finanz.offen(st) < 3 then
        st.sperre = false
        HW.log(B.ID, string.format("Hof %d: Kreditsperre aufgehoben (Konto ausgeglichen)", farmId))
    end
    if ereignis == "frei" then
        if vorher > 0 then HW.notify(farmId, "sammel", "hw_bank_msg_mahn_frei") end
    elseif ereignis == "warn" then
        st.warn = true
        HW.notify(farmId, "sammel", "hw_bank_msg_warn_grenze", B.euro(grenze))
    elseif ereignis == "hinweis" then
        HW.notify(farmId, "sammel", "hw_bank_msg_mahn_hinweis", B.euro(ueber), tostring(HW.settings.introEnd("B7")))
    elseif ereignis == "stufe1" then
        HW.notify(farmId, "wichtig", "hw_bank_msg_mahn_1", B.euro(ueber))
    elseif ereignis == "stufe2" or ereignis == "stufe2_lager" then
        local gebuehr = mahnGebuehr(farmId)
        if vorher < 2 and B.an("B6") then scoreAendern(st, farmId, -(B.cfg("B7", "scoreStufe2") or 0), "Mahnstufe 2") end
        HW.notify(farmId, "wichtig", ereignis == "stufe2" and "hw_bank_msg_mahn_2" or "hw_bank_msg_mahn_2_lager",
            B.euro(ueber), B.euro(gebuehr))
    elseif ereignis == "stufe3" or ereignis == "stufe3_weiter" then
        local gebuehr = mahnGebuehr(farmId)
        if ereignis == "stufe3" then
            st.sperre = true
            if B.an("B6") then scoreAendern(st, farmId, -(B.cfg("B7", "scoreStufe3") or 0), "Mahnstufe 3") end
            dispoEntziehen(st, farmId, monat)
            grenze = B.grenze(st)
            ueber = math.max(0, -stand - grenze)
            st.ueber = R.round(ueber)
            HW.log(B.ID, string.format("Hof %d: Kreditsperre (Mahnstufe 3)", farmId))
        end
        HW.notify(farmId, "wichtig", "hw_bank_msg_mahn_3", B.euro(ueber), B.euro(gebuehr))
    end

    -- Sollzins aufs Minus
    st.zinsSoll = 0
    if B.an("B3") and stand < 0 then
        local geduldetZins = B.cfg("B3", "ueberzugZins") or 0
        local zinsRahmen = geduldetZins
        if st.dispo.bewilligt then zinsRahmen = B.basisZins(mgr) + (B.cfg("B3", "dispoAufschlag") or 0) end
        local zinsUeber = math.max(zinsRahmen, geduldetZins)
        if st.mahn.stufe >= 2 then zinsUeber = zinsUeber + (B.cfg("B7", "verzugZins") or 0) end
        local zins = R.sollzins(-stand, grenze, zinsRahmen, zinsUeber)
        if HW.intro("B3") then
            st.zinsSoll = zins      -- Einfuehrung: nur zeigen
            HW.notify(farmId, "sammel", "hw_bank_msg_sollzins_hinweis", B.euro(zins), tostring(HW.settings.introEnd("B3")))
        else
            st.zinsSoll = -HW.money.book(farmId, -zins, "bank_sollzins")
        end
    end

    -- bewilligter Dispo waechst mit der Wirtschaft des Hofs
    if B.an("B3") and st.dispo.bewilligt then
        local minimum = B.euroCfg("B3", "ueberzugMax")
        local ziel = R.dispoRahmen(st.schnitt, B.cfg("B3", "dispoFaktor"), minimum, B.euroCfg("B3", "dispoMax"))
        local neu = R.dispoNeuBemessen(st.dispo.rahmen, ziel, B.cfg("B3", "dispoSchrumpf"), minimum)
        if neu ~= st.dispo.rahmen then
            HW.notify(farmId, "sammel", neu > st.dispo.rahmen and "hw_bank_msg_dispo_mehr" or "hw_bank_msg_dispo_weniger", B.euro(neu))
            st.dispo.rahmen = neu
        end
    end
end

-- ------------------------------------------------------------------ 6 Guthabenzins (B4)

local function guthabenMonat(st, farmId, mgr, stand)
    st.zinsHaben, st.zinsHabenGrund = 0, ""
    if not B.an("B4") then return end
    local schulden = B.restschuld(farmId, mgr.repository)
    local satz = R.guthabenSatz(B.basisZins(mgr), B.cfg("B4", "abschlag"))
    local zins = R.guthabenzins(stand, schulden, satz)
    if zins > 0 then
        st.zinsHaben = HW.money.book(farmId, zins, "bank_zinsertrag")
    elseif stand <= schulden then
        st.zinsHabenGrund = "schulden"
    elseif satz <= 0 then
        st.zinsHabenGrund = "satz"
    else
        st.zinsHabenGrund = "klein"
    end
end

-- ------------------------------------------------------------------ der Lauf

function B.monatHof(mgr, farmId, monat, nachgeholt)
    local st = B.hof(farmId)

    -- 1 Historie
    local hist = bcHistorie(mgr, farmId)
    if not st.gesaet then
        local n = historieVorbelegen(st, hist, monat)
        if n > 0 then HW.log(B.ID, string.format("Hof %d: %d fruehere Monate aus BankCredits Einkommenszaehlung uebernommen", farmId, n)) end
    end
    st.einnahmen[monat - 1] = R.round(hist ~= nil and hist[monat - 1 + B.BC_INDEX_OFFSET] or 0)
    kuerzen(st.einnahmen, monat)
    kuerzen(st.netto, monat)
    if nachgeholt then return end       -- ausgelassener Monat: nur die Historie nachtragen, nichts buchen

    st.schnitt, st.monate = R.einkommenSchnitt(st.einnahmen, monat, B.cfg("B9", "fenster"))

    local stand = B.kontostand(farmId)      -- nach BankCredits Einzug, vor den eigenen Buchungen
    krediteBeobachten(st, farmId, mgr, monat, stand)
    B.finanz.monat(farmId, st, monat)      -- Raten der Fahrzeugfinanzierungen (BankFinanz.lua)
    zusagenPruefen(st, farmId, monat)
    festgeldFaellig(st, farmId, mgr, monat)
    stand = B.kontostand(farmId)
    ueberzugMonat(st, farmId, mgr, monat, stand)
    guthabenMonat(st, farmId, mgr, stand)

    B.akte.monat(farmId, st, mgr, monat)       -- Kundenalter, Serie, Eintraege, Einstufung (BankAkte.lua)

    st.netto[monat] = R.round(B.kontostand(farmId) - B.restschuld(farmId, mgr.repository) - B.finanz.restSumme(farmId) + B.festgeldSumme(st))

    -- Vorwarnung einen Monat vor RedTapes Steuerabbuchung
    if B.an("B12") then
        local steuer = B.steuerZeile(farmId)
        if steuer ~= nil and steuer.monat == monat + 1 and st.steuerGewarnt ~= steuer.monat then
            st.steuerGewarnt = steuer.monat
            HW.notify(farmId, "wichtig", "hw_bank_msg_steuer_vorwarnung", B.euro(-steuer.betrag))
        end
    end
end

function B.onBankMonth(ctx, monat)
    if not HW.isServer() then return end
    local mgr = B.manager()
    if mgr == nil or mgr.repository == nil then
        HW.warnOnce("bankmonat", "Bank: BankCredit-Bestand nicht erreichbar - Monatslauf ausgelassen")
        return
    end
    local nachgeholt = ctx ~= nil and ctx.nachgeholt == true
    for _, farmId in ipairs(B.hofIds()) do
        local ok, err = pcall(B.monatHof, mgr, farmId, monat, nachgeholt)
        if not ok then
            HW.warnOnce("bankmonat:" .. farmId, string.format("Bank: Monatslauf fuer Hof %d gescheitert: %s", farmId, tostring(err)))
        end
        if not nachgeholt then B.sende(farmId) end
    end
end
