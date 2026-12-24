-- FS25_Hofwirtschaft - Bank: Bankpost, Meilensteine, Jahresgespraech, Dispo nach den neuen Regeln und die Auskunft
-- des Steuerberaters (ab 0.4.90). Nur Server. Regelwerk Abschnitt 8 und 13.
--   st.post     Liste der letzten Briefe { monat, text = Zelle } (juengster zuletzt), hoechstens POST_MAX;
--               ist sie voll, faellt zuerst der aelteste Routinebrief weg
--   st.einzug   { monat, raten, summe }: Raten des letzten Monatswechsels (Zeile auf "Konto und Dispo", kein Brief)
--   st.marken   gesetzte Meilenstein-Marken (jede je Hof nur einmal)
--   st.bon.abschluss / .gewinn / .q   Abschluss vom Steuerberater, im Jahresgespraech uebernommen
-- Briefe warten im Spielstand: Wer nicht online war, liest sie spaeter im Reiter "Bank und Vertraege" unter "Bankpost".
-- UNGETESTET im Spiel: alles hier.

local B = HWBank
local Q = HWBankBonitaet

local P = {}
B.post = P

local POST_MAX = 40
local DISPO_FAKTOR = { 0, 1.0, 2.0, 3.0, 4.0 }        -- je Einstufung 0..4: so viele Monatsumsaetze
local HK_MARKEN = { 400000, 300000, 200000, 100000, 0 }

local function round(x) return math.floor((tonumber(x) or 0) + 0.5) end

-- ------------------------------------------------------------------ Briefe

local function schluessel(zelle)
    return tostring(type(zelle) == "table" and zelle.key or zelle)
end

local function beginnt(key, anfang) return string.sub(key, 1, #anfang) == anfang end

-- Briefe, die man missen kann, wenn die Post voll ist
local ROUTINE = { "hw_bank_post_monat", "hw_bank_post_akte", "hw_bank_post_jahr_", "hw_bank_antwort_" }
local function istRoutine(zelle)
    local key = schluessel(zelle)
    for _, anfang in ipairs(ROUTINE) do
        if beginnt(key, anfang) then return true end
    end
    return false
end

function P.brief(farmId, st, zelle)
    -- ein bewilligter Dispo hat schon seinen Brief mit Betrag und Zins: die Antwort nicht ein zweites Mal
    if schluessel(zelle) == "hw_bank_antwort_dispo_ja" then return end
    st.post = st.post or {}
    st.post[#st.post + 1] = { monat = HW.month(), text = zelle }
    HW.log(B.ID, string.format("Bankpost Hof %d: Brief %s", farmId, schluessel(zelle)))
    while #st.post > POST_MAX do
        local weg = 1
        for i = 1, #st.post - 1 do
            if istRoutine(st.post[i].text) then weg = i break end
        end
        table.remove(st.post, weg)
    end
end

-- Meilenstein: Brief (und stiller Eintrag unter "Meldungen"), jede Marke je Hof nur einmal
function P.meilenstein(farmId, st, marke, zelle)
    st.marken = st.marken or {}
    if st.marken[marke] then return false end
    st.marken[marke] = true
    P.brief(farmId, st, zelle)
    HW.notify(farmId, "still", "hw_bank_bon_eins", zelle)
    return true
end

-- Betreff eines Briefs aus seinem Textschluessel
local BETREFF = {
    { "hw_bank_vz_", "mahnung" }, { "hw_bank_fin_", "finanzierung" }, { "hw_bank_post_zusage", "finanzierung" },
    { "hw_bank_post_ende", "finanzierung" }, { "hw_bank_post_jahr_", "jahr" }, { "hw_bank_post_note_", "einstufung" },
    { "hw_bank_post_akte", "einstufung" }, { "hw_bank_post_gefangen", "einstufung" }, { "hw_bank_post_dispo", "dispo" },
    { "hw_bank_antwort_dispo", "dispo" }, { "hw_bank_msg_dispo", "dispo" }, { "hw_bank_post_hk", "kredit" }, { "hw_bank_hk_", "kredit" },
    { "hw_bankv_hk_", "kredit" }, { "hw_bankv_vz_", "mahnung" }, { "hw_bankv_", "finanzierung" },
}
function P.betreff(zelle)
    local key = schluessel(zelle)
    for _, b in ipairs(BETREFF) do
        if beginnt(key, b[1]) then return "hw_bank_post_k_" .. b[2] end
    end
    return "hw_bank_post_k_konto"
end

-- Zeilen "Bankpost": juengster Brief zuerst
function P.zeilen(farmId)
    local zeilen = {}
    local st = B.farms[farmId]
    if st == nil then return zeilen end
    for i = #(st.post or {}), 1, -1 do
        local brief = st.post[i]
        -- je Brief eine Ueberschrift mit Betreff und Monat, darunter der Text
        zeilen[#zeilen + 1] = { text = P.betreff(brief.text), a = { monat = brief.monat }, kopf = true }
        zeilen[#zeilen + 1] = { text = "hw_bank_post_zeile", a = brief.text }
    end
    if #zeilen == 0 then zeilen[1] = { text = "hw_bank_post_leer" } end
    return zeilen
end

-- ------------------------------------------------------------------ Monatsbrief und Meilensteine

-- Saetze der Akte, die schon als Brief oder Mahnung kamen oder nur mit der Zeit wandern
local OHNE_BRIEF = { hw_bank_akte_leer = true, hw_bank_akte_kuendigung_offen = true, hw_bank_akte_kuendigung = true,
    hw_bank_akte_aufschub = true, hw_bank_akte_rueckgabe = true }

-- vorher = { stufe, saetze } vor dem Monatslauf; stat = Ergebnis des Raten-Einzugs
function P.monat(farmId, st, mgr, monat, vorher, stat)
    local b = st.bon
    if b == nil then return end
    -- Laeuft alles glatt, kommt kein Brief: die Zahlen stehen auf "Konto und Dispo". Ein Brief nur bei Geplatztem.
    if stat.raten ~= nil or stat.geplatzt ~= nil then
        st.einzug = { monat = monat, raten = stat.raten or 0, summe = stat.summe or 0 }
    end
    if (stat.geplatzt or 0) > 0 then
        P.brief(farmId, st, { key = "hw_bank_post_monat_geplatzt", tostring(stat.geplatzt), tostring(stat.raten or 0), { geld = stat.summe or 0 } })
    end
    if vorher.stufe ~= nil and b.stufe ~= vorher.stufe then
        local zelle = { key = b.stufe > vorher.stufe and "hw_bank_post_note_auf" or "hw_bank_post_note_ab",
            "hw_bank_note_" .. b.stufe, "hw_bank_note_" .. vorher.stufe }
        P.brief(farmId, st, zelle)
        HW.notify(farmId, "sammel", zelle.key, zelle[1], zelle[2])
        if b.stufe > vorher.stufe then
            st.marken = st.marken or {}
            st.marken["note:" .. b.stufe] = true
        end
    end
    -- neue Saetze der Akte: ein Brief fuer alle zusammen
    local alt, neu = {}, {}
    for _, key in ipairs(vorher.saetze or {}) do alt[key] = true end
    for _, key in ipairs(b.saetze or {}) do
        if not alt[key] and not OHNE_BRIEF[key] then neu[#neu + 1] = key end
    end
    if #neu == 1 then
        P.brief(farmId, st, { key = "hw_bank_post_akte", neu[1] })
    elseif #neu == 2 then
        P.brief(farmId, st, { key = "hw_bank_post_akte2", neu[1], neu[2] })
    elseif #neu >= 3 then
        P.brief(farmId, st, { key = "hw_bank_post_akte3", neu[1], neu[2], neu[3] })
    end
    for _, e in ipairs(b.eintraege or {}) do
        if e.gefangen then P.meilenstein(farmId, st, "gefangen", { key = "hw_bank_post_gefangen" }) end
    end
    -- Hofkredit-Marken: nur, wenn der Hof ueber der Marke angefangen hat
    local rest, altRest = b.hk[monat], b.hk[monat - 1]
    if type(rest) == "number" and type(altRest) == "number" then
        -- eine grosse Sondertilgung ueberspringt mehrere Marken: alle gelten als gemeldet, ein Brief nur fuer die letzte
        st.marken = st.marken or {}
        local letzte = nil
        for _, marke in ipairs(HK_MARKEN) do      -- absteigend
            if altRest > marke and rest <= marke then
                if letzte ~= nil then st.marken["hk:" .. letzte] = true end
                letzte = marke
            end
        end
        if letzte ~= nil then
            P.meilenstein(farmId, st, "hk:" .. letzte, { key = letzte == 0 and "hw_bank_post_hk_fertig" or "hw_bank_post_hk" })
        end
    end
end

-- ------------------------------------------------------------------ Dispo nach den neuen Regeln

function P.dispoRahmen(stufe, umsatz)
    local faktor = DISPO_FAKTOR[(stufe or 0) + 1] or 0
    local minimum, maximum = B.euroCfg("B3", "dispoMin"), B.euroCfg("B3", "dispoMax")
    local rahmen = math.floor((umsatz or 0) / 12 * faktor / 1000 + 0.5) * 1000
    if rahmen < minimum then rahmen = minimum end
    if rahmen > maximum then rahmen = maximum end
    return rahmen
end

-- Antrag (auch als Erhoehung). Liefert Textschluessel der Antwort.
function P.dispoAntrag(farmId, st, mgr)
    if not B.an("B3") then return "hw_bank_antwort_aus" end
    local monat = HW.month()
    local b, l, p = B.akte.rechne(farmId, st, mgr, monat, false)
    -- ein Antrag je Monat; nach einer Rueckgabe sechs Monate keiner (Durchsicht M7: sonst liesse sich der Dispo vor jeder
    -- Finanzierung zurueckgeben und danach neu holen)
    if monat < (st.dispo.sperrBis or 0) then return "hw_bank_antwort_dispo_gesperrt" end
    if (st.dispo.antragMonat or -1) == monat then return "hw_bank_antwort_dispo_sperrfrist" end
    st.dispo.antragMonat = monat
    local grund = "ok"
    local frisch = false
    for _, e in ipairs(b.eintraege) do
        if e.art == "k" and (e.t == nil or e.t < (B.cfg("B3", "dispoRuheMonate") or 6)) then frisch = true end
    end
    if b.stufe < 2 then
        grund = "historie"
    elseif B.akte.sperre(st) or B.verzug.stufe(st) > 0 or frisch then
        grund = "mahnung"
    elseif l.einnahmeMonate < (B.cfg("B3", "dispoUmsatzMonate") or 6) then
        grund = "umsatz"
    elseif l.umsatz < l.umsatzAlt or (l.umsatzAlt <= 0 and l.umsatz < p.umsatzMin) then
        grund = "entwicklung"
    end
    HW.log(B.ID, string.format("Hof %d: Dispo-Antrag -> %s (Einstufung %s, Monate mit Einnahmen %d, Umsatz %d, davor %d)", farmId, grund,
        Q.NOTEN[b.stufe + 1], l.einnahmeMonate, round(l.umsatz), round(l.umsatzAlt)))
    if grund ~= "ok" then return "hw_bank_antwort_dispo_" .. grund end
    local rahmen = P.dispoRahmen(b.stufe, l.umsatz)
    if st.dispo.bewilligt and rahmen <= (st.dispo.rahmen or 0) then return "hw_bank_antwort_dispo_schon" end
    st.dispo.bewilligt, st.dispo.rahmen, st.dispo.neu = true, rahmen, nil
    if (st.dispo.seit or 0) == 0 then st.dispo.seit = monat end
    P.brief(farmId, st, { key = "hw_bank_post_dispo", { geld = rahmen },
        B.prozent(B.basisZins(mgr) + (B.cfg("B3", "dispoAufschlag") or 0)) .. " %" })
    return "hw_bank_antwort_dispo_ja"
end

function P.halbZuKlein(st)
    local halb = math.floor((st.dispo.rahmen or 0) / 2 / 1000) * 1000
    return halb <= 0 or halb < B.euroCfg("B3", "dispoMin")
end

-- Dispo zurueckgeben ("kuendigen") oder halbieren: gibt Spielraum fuer Fahrzeuge zurueck
function P.dispoWeniger(farmId, st, art)
    if not st.dispo.bewilligt then return "hw_bank_antwort_dispo_keiner" end
    local geduldet = B.euroCfg("B3", "ueberzugMax")
    local neu = art == "halbieren" and math.floor((st.dispo.rahmen or 0) / 2 / 1000) * 1000 or 0
    -- "halbieren" kuendigt nie still: liegt die Haelfte unter dem kleinsten Rahmen, bleibt der Dispo, wie er ist
    if art == "halbieren" and P.halbZuKlein(st) then return "hw_bank_antwort_dispo_klein" end
    if -B.verfuegbar(farmId) > neu + geduldet then return "hw_bank_antwort_dispo_minus" end
    st.dispo.rahmen, st.dispo.neu = neu, nil
    st.dispo.sperrBis = HW.month() + 6
    if neu == 0 then st.dispo.bewilligt = false end
    HW.log(B.ID, string.format("Hof %d: Dispo auf Wunsch des Hofs %s, Rahmen jetzt %d", farmId, neu == 0 and "gekuendigt" or "halbiert", neu))
    return neu == 0 and "hw_bank_antwort_dispo_weg" or "hw_bank_antwort_dispo_halb"
end

-- je Monatswechsel: eine angekuendigte Kuerzung wird wirksam
function P.dispoMonat(farmId, st, monat)
    if st.dispo.bewilligt and st.dispo.neu ~= nil and monat >= (st.dispo.ab or 0) then
        st.dispo.rahmen, st.dispo.neu = st.dispo.neu, nil
        if st.dispo.rahmen <= 0 then st.dispo.bewilligt = false end
        P.brief(farmId, st, { key = "hw_bank_msg_dispo_weniger", { geld = st.dispo.rahmen } })
        HW.notify(farmId, "sammel", "hw_bank_msg_dispo_weniger", { geld = st.dispo.rahmen })
    end
end

-- ------------------------------------------------------------------ Jahresgespraech (einmal je Spieljahr)

local function staerkster(b, gut)
    local plus = { "hw_bank_akte_serie_lang", "hw_bank_akte_beendet", "hw_bank_akte_serie", "hw_bank_akte_waechst", "hw_bank_akte_hk_ab", "hw_bank_akte_ruecklage",
        "hw_bank_akte_stetig", "hw_bank_akte_alter", "hw_bank_akte_gewinn", "hw_bank_akte_unterlagen" }
    local minus = { "hw_bank_akte_kuendigung_offen", "hw_bank_akte_kuendigung", "hw_bank_akte_konto", "hw_bank_akte_sinkt", "hw_bank_akte_hk_auf", "hw_bank_akte_viele",
        "hw_bank_akte_verlust", "hw_bank_akte_rueckgabe", "hw_bank_akte_aufschub" }
    local hat = {}
    for _, key in ipairs(b.saetze or {}) do hat[key] = true end
    for _, key in ipairs(gut and plus or minus) do
        if hat[key] then return key end
    end
    return nil
end

function P.jahr(farmId, st, mgr, monat)
    local b = st.bon
    if b == nil or b.jahr == HW.yearOf(monat) then return end
    b.jahr = HW.yearOf(monat)
    -- Abschluss vom Steuerberater uebernehmen (Gewinnquote, Gewinn oder Verlust)
    local ab = HW.facts.get("abschluss", farmId, nil)
    if type(ab) == "table" then
        b.abschluss, b.gewinn, b.abUmsatz = ab.art, tonumber(ab.gewinn), tonumber(ab.umsatz)
        HW.log(B.ID, string.format("Hof %d: Abschluss vom Steuerberater (%s): Umsatz %s, Gewinn %s", farmId, tostring(ab.art), tostring(ab.umsatz), tostring(ab.gewinn)))
    else
        b.abschluss, b.gewinn, b.abUmsatz = nil, nil, nil
    end
    B.akte.rechne(farmId, st, mgr, monat, false)
    -- Dispo neu bemessen: Erhoehung sofort, Kuerzung mit Frist, bei "kritisch" Kuendigung
    local dispoText = nil
    if st.dispo.bewilligt then
        local ziel = b.stufe <= 0 and 0 or P.dispoRahmen(b.stufe, B.akte.lage(farmId, st, mgr, monat).umsatz)
        -- kein hoeherer Dispo, solange Zahlungen offen sind (BV-05): sonst waere der Verzug mit neuem Rahmen weg
        if ziel > st.dispo.rahmen and B.verzug.stufe(st) == 0 and not B.akte.sperre(st) then
            st.dispo.rahmen, st.dispo.neu = ziel, nil
            dispoText = { key = "hw_bank_post_dispo_mehr", { geld = ziel } }
        elseif ziel < st.dispo.rahmen then
            st.dispo.neu, st.dispo.ab = ziel, monat + (B.cfg("B3", "dispoKuerzFrist") or 2)
            dispoText = { key = ziel > 0 and "hw_bank_post_dispo_weniger" or "hw_bank_post_dispo_ende", { geld = ziel }, { monat = st.dispo.ab } }
        end
    end
    local gut, schlecht = staerkster(b, true), staerkster(b, false)
    local zelle = { key = (b.tendenz == "faellt" or b.stufe <= 1) and "hw_bank_post_jahr_schlecht" or "hw_bank_post_jahr_gut", "hw_bank_note_" .. b.stufe,
        gut or "hw_bank_post_jahr_nichts", schlecht or "hw_bank_post_jahr_nichts" }
    P.brief(farmId, st, zelle)
    if dispoText ~= nil then P.brief(farmId, st, dispoText) end
    HW.notify(farmId, "sammel", "hw_bank_msg_jahr")
    HW.log(B.ID, string.format("Hof %d: Jahresgespraech: Einstufung %s, gefaellt %s, stoert %s", farmId, Q.NOTEN[b.stufe + 1], tostring(gut), tostring(schlecht)))
end

-- ------------------------------------------------------------------ Auskunft des Steuerberaters ueber die Bank

-- Zeilen fuer den Abschnitt "Einstufung der Bank": nur mit aktivem Steuerberater. Amt: grobe Einschaetzung.
-- Kanzlei: dazu der schwaechste Punkt, die Luft fuer neue Raten und "kurz vor der naechsten Stufe". Keine Zahl.
local SCHWACH = { serie = 10, beendet = 16, alter = 6, umsatz = 6, konto = 0, vertraege = 0, ruecklage = 5, hofkredit = 5, unterlagen = 6, stetig = 2 }

function P.auskunft(farmId, st, mgr)
    local zeilen = {}
    local ab = HW.facts.get("abschluss", farmId, nil)
    local b = st.bon
    if b == nil or b.stufe == nil then return zeilen end
    local art = type(ab) == "table" and ab.art or b.abschluss
    if art == nil then
        -- bestellt, aber noch kein Abschluss (der Berater faengt im Januar an): das sagen, statt "mit einem Steuerberater ..."
        local wahl = HW.plan.get(farmId, "steuerberater")
        zeilen[1] = { text = (wahl == "ja" or wahl == "kanzlei") and "hw_bank_sb_bestellt" or "hw_bank_sb_ohne" }
        return zeilen
    end
    zeilen[#zeilen + 1] = { text = "hw_bank_sb_" .. (b.stufe >= 3 and "gut" or (b.stufe == 2 and "mittel" or "kritisch")) }
    if art ~= "kanzlei" then return zeilen end
    local _, _, p, x = B.akte.rechne(farmId, st, mgr, HW.month(), false)
    local schwach, abstand = nil, 0
    for name, best in pairs(SCHWACH) do
        local d = best - (x.faktoren[name] or 0)
        if d > abstand then schwach, abstand = name, d end
    end
    if x.faktoren.eintraege < 0 then schwach = "eintraege" end
    if schwach ~= nil then zeilen[#zeilen + 1] = { text = "hw_bank_sb_schwach", a = "hw_bank_sb_p_" .. schwach } end
    local grenze = b.stufe >= 1 and p.auslastung[b.stufe + 1] / 100 or 0
    local luft = "keine"
    if grenze > 0 then
        if x.A < grenze * 0.6 then luft = "reichlich" elseif x.A < grenze * 0.85 then luft = "etwas" elseif x.A < grenze then luft = "kaum" end
    end
    zeilen[#zeilen + 1] = { text = "hw_bank_sb_luft_" .. luft }
    if b.stufe < 4 and b.n >= p.schwellen[b.stufe + 2] - 4 and b.alter >= p.alter[b.stufe + 2] then zeilen[#zeilen + 1] = { text = "hw_bank_sb_nah" } end
    return zeilen
end

-- ------------------------------------------------------------------ Speichern und Laden

function P.save(xml, key, st)
    setXMLString(xml, key .. "#post", HW.codec.encode({ post = st.post or {}, marken = st.marken or {}, einzug = st.einzug }))
end

function P.load(xml, key, st)
    local text = getXMLString(xml, key .. "#post")
    local t = type(text) == "string" and HW.codec.decode(text) or nil
    st.post = type(t) == "table" and type(t.post) == "table" and t.post or {}
    st.marken = type(t) == "table" and type(t.marken) == "table" and t.marken or {}
    st.einzug = type(t) == "table" and type(t.einzug) == "table" and t.einzug or nil
end
