-- FS25_Hofwirtschaft - Bank: Aktionen (nur Server). Hof und Verbindung kommen vom Kern (von der Verbindung geprueft),
-- nie vom Client. Antworten gehen nur an den Spieler, der gedrueckt hat; in der Bankpost steht, was den Hof angeht.
-- Jede Antwort ist ein Textschluessel - ohne Zahl, aus der sich eine verdeckte Regel ablesen liesse.
--
--   dispo_antrag, dispo_halbieren, dispo_kuendigen          Dispo (B3)
--   festgeld_neu { betrag, laufzeit }, festgeld_aufloesen { id }, festgeld_3 / _6 / _12 (Mindestbetrag)
--   fz_auskunft, fz_antrag, fz_storno { nr }                 Fahrzeugfinanzierung im Laden (BankFinanz.lua)
--   fz_sonder { id, betrag }, fz_abloesen { id }, fz_rueckstand, fz_rueckgabe, fz_pause, fz_strecken  (je { id })
--   hk_antrag { zweck, betrag, jahre }, hk_annehmen, hk_verwerfen                    Hofkredit (BankHofkredit.lua)
--   hk_sonder { id, betrag }, hk_abloesen { id }, hk_linie_zurueck { id, betrag }, hk_linie_schliessen { id }
--   test { fall }                                            nur Admin

local B = HWBank
local R = HWBankRegeln

local function antwort(st, key)
    st.antwort = key
    st.antwortMonat = HW.month()
    return key
end

-- ------------------------------------------------------------------ Festgeld (B4)

local function festgeldNeu(farmId, st, mgr, betrag, laufzeit)
    if not B.an("B4") then return antwort(st, "hw_bank_antwort_aus") end
    -- wartet die Bank auf Geld, legt sie keins fest (sonst laege es dort geschuetzt und verzinst)
    if B.darlehen.insolvent(st) or B.verzug.stufe(st) > 0 or B.verzug.rueckSumme(st) > 0 then
        return antwort(st, "hw_bank_antwort_fg_verzug")
    end
    local minimum = B.euroCfg("B4", "festgeldMin")
    betrag = math.floor(tonumber(betrag) or minimum)
    laufzeit = math.floor(tonumber(laufzeit) or 12)
    local satz = R.festgeldSatz(B.basisZins(mgr), B.cfg("B4", "abschlag"), laufzeit, B.festgeldBonus())
    if satz == nil then return antwort(st, "hw_bank_antwort_fg_laufzeit") end
    if betrag ~= betrag or betrag < minimum then return antwort(st, "hw_bank_antwort_fg_min") end
    if #st.festgeld >= B.MAX_FESTGELD then return antwort(st, "hw_bank_antwort_fg_viele") end
    if B.verfuegbar(farmId) < betrag then
        return antwort(st, B.kontostand(farmId) < betrag and "hw_bank_antwort_fg_geld" or "hw_bank_antwort_fg_wartet")
    end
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

local function festgeldAufloesen(farmId, st, id, connection)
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
        HW.notifyTo(connection, farmId, "hinweis", "hw_bank_post_abzug")
        B.post.brief(farmId, st, { key = "hw_bank_post_abzug" })
    end
    HW.log(B.ID, string.format("Hof %d: Festgeld %d vorzeitig aufgeloest (%d, ohne Zins)", farmId, fg.id, fg.betrag))
    return antwort(st, "hw_bank_antwort_fg_aufgeloest")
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

local function testFall(farmId, st, mgr, fall, connection)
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
end

-- ------------------------------------------------------------------ Verteiler

-- Geld und Vertraege des Hofs: nur mit dem Hof-Recht "Geld ueberweisen"
local BRAUCHT_GELD = {
    dispo_antrag = true, dispo_kuendigen = true, dispo_halbieren = true, festgeld_neu = true, festgeld_aufloesen = true,
    festgeld_3 = true, festgeld_6 = true, festgeld_12 = true, fz_sonder = true, fz_abloesen = true, fz_rueckstand = true,
    fz_rueckgabe = true, fz_pause = true, fz_strecken = true, hk_sonder = true, hk_abloesen = true, hk_linie_zurueck = true,
    hk_linie_schliessen = true,
}

local FZ_AKTIONEN = { fz_sonder = true, fz_abloesen = true, fz_rueckgabe = true, fz_pause = true, fz_strecken = true }

local function veraltet(st, name, args, connection)
    local gesehen = tonumber(args.stand)
    if name == "festgeld_neu" then return gesehen ~= nil and gesehen ~= (st.festgeldNr or 0) end
    if connection == nil or not FZ_AKTIONEN[name] then return false end
    for _, f in ipairs(st.fz or {}) do
        if f.id == tonumber(args.id) then
            return name == "fz_sonder" and gesehen ~= nil and gesehen ~= f.rest
        end
    end
    return true
end

function B.onAction(farmId, name, args, isAdmin, connection)
    if not HW.isServer() or farmId == nil or farmId <= 0 then return false end
    args = type(args) == "table" and args or {}
    local mgr = B.manager()
    if mgr == nil or mgr.repository == nil or mgr.loanService == nil then return false end
    local st = B.hof(farmId)
    if BRAUCHT_GELD[name] and not HW.net.hasPermission(connection, farmId, "TRANSFER_MONEY") then
        HW.log(B.ID, string.format("Hof %d: %s abgelehnt (kein Recht 'Geld ueberweisen' im Hof)", farmId, name))
        HW.notifyTo(connection, farmId, "fenster", "hw_bank_fin_recht_geld")      -- Antwort auf den Klick (MP-12a)
        return false
    end
    -- Mehrere Spieler: der Knopf schickt mit, welchen Stand er gezeigt hat (args.stand). Hat inzwischen ein anderer
    -- gedrueckt (oder gibt es den Vertrag nicht mehr), wird nichts ausgefuehrt und genau dieser Spieler erfaehrt es.
    if veraltet(st, name, args, connection) then
        HW.notifyTo(connection, farmId, "hinweis", antwort(st, "hw_bank_antwort_stand"))
        B.sende(farmId)
        return false
    end
    if name == "fz_auskunft" then return B.finanz.auskunft(farmId, args, connection) end
    if name == "fz_antrag" then return B.finanz.antrag(farmId, args, connection) end
    if name == "fz_storno" then return HW.vehicles.vorschussStorno(farmId, tonumber(args.nr), connection) end
    if name == "fz_sonder" then return B.finanz.sonder(farmId, args.id, args.betrag, connection) end
    if name == "fz_abloesen" then return B.finanz.abloesen(farmId, args.id, connection) end
    if name == "fz_rueckstand" or name == "fz_rueckgabe" or name == "fz_pause" or name == "fz_strecken" then
        if name == "fz_rueckgabe" and not HW.net.hasPermission(connection, farmId, "SELL_VEHICLE") then
            HW.log(B.ID, string.format("Hof %d: Rueckgabe abgelehnt (kein Recht 'Fahrzeuge verkaufen' im Hof)", farmId))
            HW.notifyTo(connection, farmId, "hinweis", "hw_bankv_recht_verkauf")
            return false
        end
        local ok
        if name == "fz_rueckstand" then ok = B.verzug.zahlen(farmId, st, args.id, connection)
        elseif name == "fz_rueckgabe" then ok = B.verzug.rueckgabe(farmId, st, args.id, connection)
        else ok = B.verzug.gespraech(farmId, st, args.id, name == "fz_pause" and "pause" or "strecken", connection) end
        B.sende(farmId)
        return ok
    end
    if name == "gr_waehlen" or name == "gr_normal" then
        local ok
        if name == "gr_normal" then ok = B.darlehen.normal(farmId, connection)
        else ok = B.darlehen.waehlen(farmId, args, connection) end
        B.sende(farmId)
        return ok
    end
    if string.sub(name, 1, 3) == "hk_" then
        if B.hk == nil then return false end
        local ok = false
        if name == "hk_antrag" then ok = B.hk.antrag(farmId, args, connection)
        elseif name == "hk_annehmen" then ok = B.hk.annehmen(farmId, connection, args)
        elseif name == "hk_verwerfen" then ok = B.hk.verwerfen(farmId, connection, args)
        elseif name == "hk_sonder" then ok = B.hk.sonder(farmId, args.id, args.betrag, connection, args.stand)
        elseif name == "hk_abloesen" then ok = B.hk.abloesen(farmId, args.id, connection)
        elseif name == "hk_linie_zurueck" then ok = B.hk.linieZurueck(farmId, args.id, args.betrag, connection, args.stand)
        elseif name == "hk_linie_schliessen" then ok = B.hk.linieSchliessen(farmId, args.id, connection)
        end
        B.sende(farmId)
        return ok
    end
    if name == "test" then
        if not isAdmin then return false end
        local fall = tostring(args[1] or args.fall or "")
        -- Testhilfen gibt es nur in Testversionen (Durchsicht K6); "status" immer
        if fall ~= "status" and not HW.isTestVersion() then return "Testhilfen gibt es nur in Testversionen." end
        return testFall(farmId, st, mgr, fall, connection)
    end

    local ergebnis
    if name == "dispo_antrag" then
        ergebnis = antwort(st, B.post.dispoAntrag(farmId, st, mgr))
        B.post.brief(farmId, st, { key = ergebnis })      -- die Antwort der Bank steht auch in der Bankpost
        HW.notifyTo(connection, farmId, "fenster", ergebnis)
    else
        if (name == "dispo_kuendigen" or name == "dispo_halbieren") and tonumber(args.stand) ~= nil
            and tonumber(args.stand) ~= st.dispo.rahmen then
            -- MP-05: der Knopf hat einen anderen Rahmen gesehen (zweiter Spieler, Doppelklick): nichts doppelt tun
            ergebnis = antwort(st, "hw_bank_antwort_stand")
        elseif name == "dispo_kuendigen" or name == "dispo_halbieren" then
            ergebnis = antwort(st, B.post.dispoWeniger(farmId, st, name == "dispo_halbieren" and "halbieren" or "kuendigen"))
        elseif name == "festgeld_neu" then
            ergebnis = festgeldNeu(farmId, st, mgr, args.betrag or args[1], args.laufzeit or args[2])
        elseif name == "festgeld_3" or name == "festgeld_6" or name == "festgeld_12" then
            ergebnis = festgeldNeu(farmId, st, mgr, args.betrag or args[1], tonumber(string.sub(name, 10)))
        elseif name == "festgeld_aufloesen" then
            ergebnis = festgeldAufloesen(farmId, st, args.id or args[1], connection)
        else
            return false
        end
        -- Antwort der Bank sofort als ruhige Einblendung (sonst wurde Festgeld doppelt angelegt)
        if ergebnis == "hw_bank_antwort_fg_min" then
            HW.notifyTo(connection, farmId, "hinweis", ergebnis, { geld = B.euroCfg("B4", "festgeldMin") })
        else
            HW.notifyTo(connection, farmId, "hinweis", ergebnis)
        end
    end
    B.sende(farmId)
    return ergebnis
end
