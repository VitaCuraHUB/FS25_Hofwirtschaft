-- FS25_Hofwirtschaft - Bank: Aktionen (nur Server). Hof und Admin-Recht kommen vom Kern (von der
-- Verbindung geprueft), nie vom Client. Jede Aktion hinterlaesst eine Antwort der Bank als Textschluessel
-- im Zustand (Zeile im Menue) - ohne Zahl, aus der sich eine verdeckte Regel ablesen liesse.
--
--   dispo_antrag                         echten Dispo beantragen (B3)
--   festgeld_neu { betrag, laufzeit }    Festgeld anlegen (B4); festgeld_3 / _6 / _12 = Mindestbetrag
--   festgeld_aufloesen { id }            vorzeitig aufloesen (kostet nur den Zins); ohne id das juengste
--   fahrzeugkredit { betrag, jahre }     Finanzierungszusage fuer ein Fahrzeug (B9)
--   test { fall }                        nur Admin: "g10", "status"
-- Dazu die Zuhoerer fuer Kauf und Verkauf (HW.vehicles) fuer den Fahrzeugkredit.

local B = HWBank
local R = HWBankRegeln

local LOAN_ANNUITY = 1      -- Loan.TYPE.ANNUITY (Loan.lua:6)

local function antwort(st, key)
    st.antwort = key
    st.antwortMonat = HW.month()
    return key
end

-- ------------------------------------------------------------------ Dispo (B3)

local function dispoAntrag(farmId, st, mgr)
    if not B.an("B3") then return antwort(st, "hw_bank_antwort_aus") end
    local monat = HW.month()
    local ok, grund = R.dispoAntrag({
        monat = monat, einnahmen = st.einnahmen, netto = st.netto,
        fenster = B.cfg("B3", "dispoFenster"), minUmsatzMonate = B.cfg("B3", "dispoUmsatzMonate"),
        mahnStufe = st.mahn.stufe, sperre = st.sperre,
        score = 100, minScore = 0,
        sperrBis = st.dispo.sperrBis, bewilligt = st.dispo.bewilligt,
    })
    -- ab 0.3.99: einen Dispo gibt es erst ab der Einstufung "solide" (die uebrigen Regeln des Antrags folgen in einer spaeteren Stufe)
    if ok and (B.akte.von(farmId, st).stufe or 1) < 2 then ok, grund = false, "historie" end
    HW.log(B.ID, string.format("Hof %d: Dispo-Antrag -> %s", farmId, grund))
    if ok then
        local minimum = B.euroCfg("B3", "ueberzugMax")
        st.dispo.bewilligt = true
        st.dispo.seit = monat
        st.dispo.rahmen = R.dispoRahmen(st.schnitt, B.cfg("B3", "dispoFaktor"), minimum, B.euroCfg("B3", "dispoMax"))
        return antwort(st, "hw_bank_antwort_dispo_ja")
    end
    if grund ~= "schon" and grund ~= "sperrfrist" then
        st.dispo.sperrBis = monat + (B.cfg("B3", "dispoSperrfrist") or 0)
    end
    return antwort(st, "hw_bank_antwort_dispo_" .. grund)
end

-- ------------------------------------------------------------------ Festgeld (B4)

local function festgeldNeu(farmId, st, mgr, betrag, laufzeit)
    if not B.an("B4") then return antwort(st, "hw_bank_antwort_aus") end
    local minimum = B.euroCfg("B4", "festgeldMin")
    betrag = math.floor(tonumber(betrag) or minimum)
    laufzeit = math.floor(tonumber(laufzeit) or 12)
    local satz = R.festgeldSatz(B.basisZins(mgr), B.cfg("B4", "abschlag"), laufzeit, B.festgeldBonus())
    if satz == nil then return antwort(st, "hw_bank_antwort_fg_laufzeit") end
    if betrag < minimum then return antwort(st, "hw_bank_antwort_fg_min") end
    if #st.festgeld >= B.MAX_FESTGELD then return antwort(st, "hw_bank_antwort_fg_viele") end
    if B.kontostand(farmId) < betrag then return antwort(st, "hw_bank_antwort_fg_geld") end
    local gebucht = HW.money.book(farmId, -betrag, "bank_festgeld")
    if gebucht ~= -betrag then
        if gebucht ~= 0 then HW.money.book(farmId, -gebucht, "bank_festgeld") end
        return antwort(st, "hw_bank_antwort_fehler")
    end
    local monat = HW.month()
    st.festgeldNr = st.festgeldNr + 1
    st.festgeld[#st.festgeld + 1] = { id = st.festgeldNr, betrag = betrag, laufzeit = laufzeit, start = monat,
        ende = monat + laufzeit, satz100 = R.round(satz * 100) }
    HW.log(B.ID, string.format("Hof %d: Festgeld %d angelegt (%d, %d Monate, %.2f %%)", farmId, st.festgeldNr, betrag, laufzeit, satz))
    return antwort(st, "hw_bank_antwort_fg_ja")
end

local function festgeldAufloesen(farmId, st, id)
    id = tonumber(id)
    local pos = nil
    for i, fg in ipairs(st.festgeld) do
        if id == nil or fg.id == id then pos = i end      -- ohne id: das juengste
    end
    if pos == nil then return antwort(st, "hw_bank_antwort_fg_keins") end
    -- stuetzt sich ein laufender Vertrag auf die Ruecklage, bleibt das Festgeld gebunden (Durchsicht S3)
    if B.akte.gebunden(st) then return antwort(st, "hw_bank_antwort_fg_gebunden") end
    local fg = st.festgeld[pos]
    local gebucht = HW.money.book(farmId, fg.betrag, "bank_festgeld")
    if gebucht ~= fg.betrag then return antwort(st, "hw_bank_antwort_fehler") end
    table.remove(st.festgeld, pos)
    if B.akte.abzug(farmId, st) then
        HW.notify(farmId, "wichtig", "hw_bank_post_abzug")
        B.post.brief(farmId, st, { key = "hw_bank_post_abzug" })
    end
    HW.log(B.ID, string.format("Hof %d: Festgeld %d vorzeitig aufgeloest (%d, ohne Zins)", farmId, fg.id, fg.betrag))
    return antwort(st, "hw_bank_antwort_fg_aufgeloest")
end

-- ------------------------------------------------------------------ Fahrzeugkredit (B9)

local function offeneZusage(st)
    for _, kr in pairs(st.kredite) do
        if kr.fz and not kr.fertig and kr.uid == nil and (kr.bis or 0) > 0 then return true end
    end
    return false
end

-- Prueft wie BankCredit selbst (samt eigener Haken). Waehrend der Pruefung sichert das Fahrzeug einen
-- Teil seines Kredits (B.fzAntrag, siehe BankHaken.lua).
local function pruefen(mgr, farmId, betrag, monate)
    local check = mgr.loanService:canDisburse(farmId, betrag, LOAN_ANNUITY, monate)
    if type(check) ~= "table" then return { ok = false, reason = "fehler" } end
    return check
end

local function fahrzeugkredit(farmId, st, mgr, betrag, jahre)
    if not B.an("B9") then return antwort(st, "hw_bank_antwort_aus") end
    betrag = math.floor(tonumber(betrag) or 0)
    jahre = math.floor(tonumber(jahre) or 5)
    if betrag < B.euroCfg("B9", "fzMin") or betrag > math.min(B.euroCfg("B9", "fzMax"), R.FLOAT32_SICHER) or jahre < 1 or jahre > 20 then
        return antwort(st, "hw_bank_antwort_fzk_eingabe")
    end
    if offeneZusage(st) then return antwort(st, "hw_bank_antwort_fzk_offen") end
    local monate = jahre * 12
    local loan = nil
    local key = nil
    B.fzAntrag = { farmId = farmId, betrag = betrag }
    local ok, err = pcall(function()
        local check = pruefen(mgr, farmId, betrag, monate)
        local ev = check.evaluation
        if check.ok and ev ~= nil and ev.risk ~= nil and (ev.risk.amountCapRatio or 1) < 1 then
            -- BankCredit wuerde nur einen Teil auszahlen - fuer einen Fahrzeugkauf nutzlos
            check = { ok = false, reason = "limit_exceeded" }
        end
        if not check.ok then
            if check.hw == "sperre" then
                key = "hw_bank_antwort_fzk_sperre"
            elseif check.hw == "haushalt" then
                -- was stattdessen ginge: laengere Laufzeit? (ohne eine Zahl zu nennen)
                local laenger = jahre < 20 and pruefen(mgr, farmId, betrag, 20 * 12).ok
                key = laenger and "hw_bank_antwort_fzk_laufzeit" or "hw_bank_antwort_fzk_betrag"
            else
                key = "hw_bank_antwort_fzk_sicherheit"
            end
            return
        end
        loan = mgr.loanService:disburse(farmId, betrag, LOAN_ANNUITY, monate)
    end)
    B.fzAntrag = nil
    if not ok then
        HW.log(B.ID, "Fahrzeugkredit: Fehler bei der Pruefung: " .. tostring(err))
        return antwort(st, "hw_bank_antwort_fehler")
    end
    if key ~= nil then
        HW.log(B.ID, string.format("Hof %d: Fahrzeugkredit %d / %d Jahre abgelehnt (%s)", farmId, betrag, jahre, key))
        return antwort(st, key)
    end
    if loan == nil then return antwort(st, "hw_bank_antwort_fzk_sicherheit") end
    local monat = HW.month()
    local kr = B.kreditEintrag(loan, monat)
    kr.fz = true
    kr.bis = monat + (B.cfg("B9", "zusageMonate") or 1)
    st.kredite[loan.id] = kr
    HW.log(B.ID, string.format("Hof %d: Fahrzeugkredit %d ueber %d, %d Jahre ausgezahlt, Zusage bis Monat %d", farmId, loan.id, betrag, jahre, kr.bis))
    return antwort(st, "hw_bank_antwort_fzk_ja")
end

local function fahrzeugKennung(vehicle)
    local uid, name = nil, nil
    pcall(function()
        uid = vehicle.uniqueId
        if uid == nil and type(vehicle.getUniqueId) == "function" then uid = vehicle:getUniqueId() end
    end)
    pcall(function()
        if type(vehicle.getFullName) == "function" then name = vehicle:getFullName() end
        if name == nil and type(vehicle.getName) == "function" then name = vehicle:getName() end
    end)
    return uid ~= nil and tostring(uid) or nil, name ~= nil and tostring(name) or nil
end

-- S, vom Kern nach einem abgeschlossenen Kauf: die offene Zusage wird an dieses Fahrzeug gebunden.
function B.onGekauft(farmId, vehicle, preis)
    if farmId == nil or farmId <= 0 or vehicle == nil then return end
    local st = B.farms[farmId]
    if st == nil then return end
    local uid, name = fahrzeugKennung(vehicle)
    if uid == nil then return end
    for _, loanId in ipairs(B.kreditIds(st)) do
        local kr = st.kredite[loanId]
        if kr.fz and not kr.fertig and kr.uid == nil and (kr.bis or 0) > 0 then
            if (preis or 0) >= kr.betrag * (B.cfg("B9", "fzKaufAnteil") or 0) / 100 then
                kr.uid, kr.name, kr.bis = uid, name or "?", 0
                HW.log(B.ID, string.format("Hof %d: Fahrzeugkredit %d gehoert jetzt zu %s", farmId, loanId, tostring(name)))
                B.sende(farmId)
            end
            return
        end
    end
end

-- S, vom Kern nach einem Verkauf: der Erloes geht zuerst an die Bank, ohne Vorfaelligkeitsgebuehr.
function B.onVerkauft(farmId, vehicle, erloes)
    if farmId == nil or farmId <= 0 or vehicle == nil then return end
    local st = B.farms[farmId]
    local mgr = B.manager()
    if st == nil or mgr == nil then return end
    local uid = fahrzeugKennung(vehicle)
    if uid == nil then return end
    for _, loanId in ipairs(B.kreditIds(st)) do
        local kr = st.kredite[loanId]
        if kr.fz and not kr.fertig and kr.uid == uid then
            local loan = mgr.repository:getById(loanId)
            if loan ~= nil and not loan.paidOff then
                local betrag = math.min(math.max(0, erloes or 0), loan.restAmount or 0)
                if betrag > 0 then
                    local gebuehr = mgr.loanService:earlyRepayment(loan, betrag)
                    if type(gebuehr) == "number" and gebuehr > 0 then
                        HW.money.book(farmId, gebuehr, "bank_erstattung")      -- BankCredits Gebuehr zurueck
                    end
                end
                HW.log(B.ID, string.format("Hof %d: Fahrzeug zu Kredit %d verkauft, %d an die Bank, Rest %d", farmId, loanId, R.round(betrag), R.round(loan.restAmount or 0)))
                if loan.paidOff then
                    HW.notify(farmId, "sammel", "hw_bank_msg_fzk_abgeloest", B.euro(betrag))
                else
                    HW.notify(farmId, "sammel", "hw_bank_msg_fzk_rest", B.euro(betrag), B.euro(loan.restAmount or 0))
                end
            end
            -- ohne Fahrzeug ist es ein normaler Kredit; die Tilgung selbst wertet der Monatslauf aus
            kr.fz, kr.uid = false, nil
            B.sende(farmId)
            return
        end
    end
end

function B.kreditIds(st)
    local ids = {}
    for id in pairs(st.kredite) do ids[#ids + 1] = id end
    table.sort(ids)
    return ids
end

-- ------------------------------------------------------------------ Tests (nur Admin)

-- G10: Laesst sich das Konto ueber HW.money.book ins Minus buchen? Bucht den Kontostand plus 500 ab,
-- liest den Stand und bucht denselben Betrag zurueck. Ergebnis steht im Log und als Rueckgabe.
local function testG10(farmId)
    local vorher = B.kontostand(farmId)
    if vorher < 0 then return string.format("G10: Konto ist schon im Minus (%d) - ja, es geht", R.round(vorher)) end
    local betrag = math.floor(vorher) + 500
    local gebucht = HW.money.book(farmId, -betrag, "bank_sollzins")
    local mitte = B.kontostand(farmId)
    if gebucht ~= 0 then HW.money.book(farmId, -gebucht, "bank_erstattung") end
    local nachher = B.kontostand(farmId)
    local text = string.format("G10: vorher %d, nach Abbuchung von %d: %d (%s), zurueckgebucht: %d", R.round(vorher), betrag,
        R.round(mitte), mitte < 0 and "Konto KANN negativ werden" or "Konto wurde NICHT negativ", R.round(nachher))
    HW.log(B.ID, text)
    return text
end

local function testStatus(farmId, st)
    local b = B.akte.von(farmId, st)
    local text = string.format("Hof %d: Einstufung %s (Punkte %.1f, Kundenalter %d, Serie %d), Mahnstufe %d, Rueckstand %d, Dispo %s %d, Linie %d, Festgeld %d, Hofkredit-Spielraum %s, Antwort %s",
        farmId, HWBankBonitaet.NOTEN[(b.stufe or 1) + 1], b.n or 50, b.alter or 0, b.serie or 0, B.verzug.stufe(st), B.verzug.rueckSumme(st),
        st.dispo.bewilligt and "bewilligt" or "kein", st.dispo.rahmen, B.linie(st), B.festgeldSumme(st), tostring(b.hkStatus), st.antwort)
    HW.log(B.ID, text)       -- die Zahlen stehen nur im Server-Log
    return string.format("Hof %d: Einstufung %s, Mahnstufe %d, Rueckstand %s, Dispo %s, Festgeld %s. Einzelheiten im Server-Log.", farmId,
        HWBankBonitaet.NOTEN[(b.stufe or 1) + 1], B.verzug.stufe(st), B.verzug.rueckSumme(st) > 0 and "ja" or "nein",
        st.dispo.bewilligt and "ja" or "nein", B.festgeldSumme(st) > 0 and "ja" or "nein")
end

-- Lage des Hofs bei der Bank in Worten, ohne Punkte (fuer die Testhilfen)
function B.lageWorte(farmId, st)
    local b = B.akte.von(farmId, st)
    local noten = { [0] = "kritisch", "vorsichtig", "solide", "gut", "ausgezeichnet" }
    local tendenz = { steigt = "steigt", haelt = "haelt", faellt = "faellt" }
    local text = string.format("Einstufung %s (Tendenz %s), Mahnstufe %d", noten[b.stufe or 1] or "?", tendenz[b.tendenz or "haelt"] or "haelt", B.verzug.stufe(st))
    text = text .. (B.verzug.rueckSumme(st) > 0 and ", Rueckstand offen" or ", kein Rueckstand")
    text = text .. (st.dispo.bewilligt and ", Dispo ja" or ", kein Dispo")
    text = text .. ", Hofkredit-Spielraum " .. ({ frei = "frei", eng = "eng", zu = "ausgeschoepft" })[b.hkStatus or "zu"] .. "."
    return text
end

-- ------------------------------------------------------------------ Verteiler

function B.onAction(farmId, name, args, isAdmin, connection)
    if not HW.isServer() or farmId == nil or farmId <= 0 then return false end
    args = type(args) == "table" and args or {}
    local mgr = B.manager()
    if mgr == nil or mgr.repository == nil or mgr.loanService == nil then return false end
    local st = B.hof(farmId)
    local ergebnis
    if name == "dispo_antrag" or name == "dispo_kuendigen" or name == "dispo_halbieren" or name == "fz_rueckstand" or name == "fz_rueckgabe"
        or name == "fz_pause" or name == "fz_strecken" or name == "festgeld_neu" or name == "festgeld_aufloesen" then
        -- Geld und Vertraege des Hofs: nur mit dem Hof-Recht fuer Ueberweisungen
        if not HW.net.hasPermission(connection, farmId, "TRANSFER_MONEY") then
            HW.log(B.ID, string.format("Hof %d: %s abgelehnt (kein Recht 'Geld ueberweisen' im Hof)", farmId, name))
            HW.notifyTo(connection, farmId, "hinweis", "hw_bank_fin_recht_geld")
            return false
        end
    end
    if name == "dispo_antrag" then
        ergebnis = antwort(st, B.post.dispoAntrag(farmId, st, mgr))
        B.post.brief(farmId, st, { key = ergebnis })      -- die Antwort der Bank steht auch in der Bankpost
    elseif name == "dispo_kuendigen" or name == "dispo_halbieren" then
        ergebnis = antwort(st, B.post.dispoWeniger(farmId, st, name == "dispo_halbieren" and "halbieren" or "kuendigen"))
    elseif name == "fz_rueckstand" or name == "fz_rueckgabe" or name == "fz_pause" or name == "fz_strecken" then
        local ok
        if name == "fz_rueckstand" then ok = B.verzug.zahlen(farmId, st, args.id)
        elseif name == "fz_rueckgabe" then ok = B.verzug.rueckgabe(farmId, st, args.id)
        else ok = B.verzug.gespraech(farmId, st, args.id, name == "fz_pause" and "pause" or "strecken") end
        B.sende(farmId)
        return ok
    elseif name == "festgeld_neu" then
        ergebnis = festgeldNeu(farmId, st, mgr, args.betrag or args[1], args.laufzeit or args[2])
    elseif name == "festgeld_3" or name == "festgeld_6" or name == "festgeld_12" then
        ergebnis = festgeldNeu(farmId, st, mgr, args.betrag or args[1], tonumber(string.sub(name, 10)))
    elseif name == "festgeld_aufloesen" then
        ergebnis = festgeldAufloesen(farmId, st, args.id or args[1])
    elseif name == "fz_auskunft" then
        return B.finanz.auskunft(farmId, args, connection)
    elseif name == "fz_antrag" then
        return B.finanz.antrag(farmId, args, connection)
    elseif name == "fz_sonder" or name == "fz_abloesen" then
        -- Geld des Hofs an die Bank: nur mit dem Hof-Recht fuer Ueberweisungen (Durchsicht S6)
        if not HW.net.hasPermission(connection, farmId, "TRANSFER_MONEY") then
            HW.log(B.ID, string.format("Hof %d: %s abgelehnt (kein Recht 'Geld ueberweisen' im Hof)", farmId, name))
            HW.notify(farmId, "hinweis", "hw_bank_fin_recht_geld")
            return false
        end
        if name == "fz_sonder" then return B.finanz.sonder(farmId, args.id, args.betrag) end
        return B.finanz.abloesen(farmId, args.id)
    elseif name == "fahrzeugkredit" then
        ergebnis = fahrzeugkredit(farmId, st, mgr, args.betrag or args[1], args.jahre or args[2])
    elseif name == "test" then
        if not isAdmin then return false end
        local fall = tostring(args[1] or args.fall or "")
        -- Testhilfen gibt es nur in Testversionen (Durchsicht K6); "status" immer
        if fall ~= "status" and not HW.isTestVersion() then return "Testhilfen gibt es nur in Testversionen." end
        local text = nil
        if fall == "g10" then text = testG10(farmId)
        elseif fall == "status" then text = testStatus(farmId, st)
        elseif fall == "einnahmen" then text = B.akte.mitBrief(farmId, st, mgr, function() return B.akte.testEinnahmen(farmId, st) end)
        elseif fall == "alter" then text = B.akte.mitBrief(farmId, st, mgr, function() return B.akte.testAlter(farmId, st) end)
        elseif fall == "note" then text = B.akte.testNote(farmId, st, mgr)
        elseif fall == "verzug" then text = B.verzug.testVerzug(farmId, st)
        elseif fall == "mahn" then text = B.verzug.testMahn(farmId, st)
        elseif fall == "jahr" then text = B.akte.testJahr(farmId, st, mgr)
        elseif fall == "zurueck" then text = B.akte.testZurueck(farmId, st) end
        if text == nil then return "unbekannter Fall (status, einnahmen, alter, note, verzug, mahn, jahr, zurueck, g10)" end
        B.sende(farmId)
        -- sichtbare Rueckmeldung nach jedem Druck: was getan wurde und wo der Hof jetzt steht (Wunsch Alex 20.12.2026)
        if fall ~= "g10" then
            local lage = B.lageWorte(farmId, st)
            HW.notifyTo(connection, farmId, "fenster", "hw_core_konsole", (fall == "status") and lage or (text .. "\n\nJetzt: " .. lage))
        end
        return text
    else
        return false
    end
    B.sende(farmId)
    -- Antwort der Bank sofort als ruhige Einblendung (Lauf 0.2.92: ohne Rueckmeldung wurde Festgeld doppelt angelegt)
    if st.antwort ~= nil then HW.notify(farmId, "hinweis", st.antwort) end
    return ergebnis
end
