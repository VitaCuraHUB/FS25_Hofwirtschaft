-- FS25_Hofwirtschaft - Bank: Bankpost, Meilensteine, Jahresgespraech, Dispo nach den neuen Regeln und die Auskunft
-- des Steuerberaters (ab 0.4.90). Nur Server. Regelwerk Abschnitt 8 und 13.
--   st.post     Liste der letzten Briefe { monat, text = Zelle } (juengster zuletzt), hoechstens POST_MAX
--   st.marken   gesetzte Meilenstein-Marken (jede je Hof nur einmal)
--   st.bon.abschluss / .gewinn / .q   Abschluss vom Steuerberater, im Jahresgespraech uebernommen
-- Briefe warten im Spielstand: Wer nicht online war, liest sie spaeter im Reiter "Bank und Vertraege" unter "Bankpost".
-- UNGETESTET im Spiel: alles hier.

local B = HWBank
local Q = HWBankBonitaet

local P = {}
B.post = P

local POST_MAX = 12
local DISPO_FAKTOR = { 0, 0.5, 1.0, 1.5, 2.0 }        -- je Einstufung 0..4 (Regelwerk Abschnitt 4)
local HK_MARKEN = { 400000, 300000, 200000, 100000, 0 }

local function round(x) return math.floor((tonumber(x) or 0) + 0.5) end

-- ------------------------------------------------------------------ Briefe

function P.brief(farmId, st, zelle)
    st.post = st.post or {}
    st.post[#st.post + 1] = { monat = HW.month(), text = zelle }
    HW.log(B.ID, string.format("Bankpost Hof %d: Brief %s", farmId, tostring(type(zelle) == "table" and zelle.key or zelle)))
    while #st.post > POST_MAX do table.remove(st.post, 1) end
end

-- Meilenstein: Brief und Einblendung, jede Marke je Hof nur einmal
function P.meilenstein(farmId, st, marke, zelle)
    st.marken = st.marken or {}
    if st.marken[marke] then return false end
    st.marken[marke] = true
    P.brief(farmId, st, zelle)
    HW.notify(farmId, "wichtig", "hw_bank_bon_eins", zelle)
    return true
end

-- Zeilen "Bankpost": juengster Brief zuerst
function P.zeilen(farmId)
    local zeilen = {}
    local st = B.farms[farmId]
    if st == nil then return zeilen end
    for i = #(st.post or {}), 1, -1 do
        local brief = st.post[i]
        -- je Brief eine Ueberschrift mit dem Monat, darunter der Text (ab 0.4.92)
        zeilen[#zeilen + 1] = { text = "hw_bank_post_kopf", a = { monat = brief.monat }, kopf = true }
        zeilen[#zeilen + 1] = { text = "hw_bank_post_zeile", a = brief.text }
    end
    if #zeilen == 0 then zeilen[1] = { text = "hw_bank_post_leer" } end
    return zeilen
end

-- ------------------------------------------------------------------ Monatsbrief und Meilensteine

-- vorher = { stufe, saetze } vor dem Monatslauf; stat = Ergebnis des Raten-Einzugs
function P.monat(farmId, st, mgr, monat, vorher, stat)
    local b = st.bon
    if b == nil then return end
    -- Monatsbrief nur, wenn es etwas zu sagen gibt
    if (stat.raten or 0) > 0 or (stat.geplatzt or 0) > 0 then
        P.brief(farmId, st, { key = (stat.geplatzt or 0) > 0 and "hw_bank_post_monat_geplatzt" or "hw_bank_post_monat", stat.raten or 0, { geld = stat.summe or 0 }, stat.geplatzt or 0 })
    end
    if vorher.stufe ~= nil and b.stufe ~= vorher.stufe then
        local zelle = { key = b.stufe > vorher.stufe and "hw_bank_post_note_auf" or "hw_bank_post_note_ab", "hw_bank_note_" .. b.stufe }
        P.brief(farmId, st, zelle)
        HW.notify(farmId, "wichtig", "hw_bank_bon_eins", zelle)
        if b.stufe > vorher.stufe then
            st.marken = st.marken or {}
            st.marken["note:" .. b.stufe] = true
        end
    end
    local alt = {}
    for _, key in ipairs(vorher.saetze or {}) do alt[key] = true end
    for _, key in ipairs(b.saetze or {}) do
        if not alt[key] and key ~= "hw_bank_akte_leer" then P.brief(farmId, st, { key = "hw_bank_post_akte", key }) end
    end
    for _, e in ipairs(b.eintraege or {}) do
        if e.gefangen then P.meilenstein(farmId, st, "gefangen", { key = "hw_bank_post_gefangen" }) end
    end
    -- Hofkredit-Marken: nur, wenn der Hof ueber der Marke angefangen hat
    local rest, altRest = b.hk[monat], b.hk[monat - 1]
    if type(rest) == "number" and type(altRest) == "number" then
        for _, marke in ipairs(HK_MARKEN) do
            if altRest > marke and rest <= marke then
                P.meilenstein(farmId, st, "hk:" .. marke, { key = marke == 0 and "hw_bank_post_hk_fertig" or "hw_bank_post_hk" })
            end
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
    if (st.dispo.antragMonat or -1) == monat or monat < (st.dispo.sperrBis or 0) then return "hw_bank_antwort_dispo_sperrfrist" end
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
    P.brief(farmId, st, { key = "hw_bank_post_dispo", { geld = rahmen } })
    return "hw_bank_antwort_dispo_ja"
end

-- Dispo zurueckgeben ("kuendigen") oder halbieren: gibt Spielraum fuer Fahrzeuge zurueck
function P.dispoWeniger(farmId, st, art)
    if not st.dispo.bewilligt then return "hw_bank_antwort_dispo_keiner" end
    local geduldet = B.euroCfg("B3", "ueberzugMax")
    local neu = art == "halbieren" and math.floor((st.dispo.rahmen or 0) / 2 / 1000) * 1000 or 0
    if neu < B.euroCfg("B3", "dispoMin") then neu = 0 end
    if -B.kontostand(farmId) > neu + geduldet then return "hw_bank_antwort_dispo_minus" end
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
        HW.notify(farmId, "wichtig", "hw_bank_msg_dispo_weniger", B.euro(st.dispo.rahmen))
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
        if ziel > st.dispo.rahmen then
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
    HW.notify(farmId, "fenster", "hw_bank_bon_eins", zelle)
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
    setXMLString(xml, key .. "#post", HW.codec.encode({ post = st.post or {}, marken = st.marken or {} }))
end

function P.load(xml, key, st)
    local text = getXMLString(xml, key .. "#post")
    local t = type(text) == "string" and HW.codec.decode(text) or nil
    st.post = type(t) == "table" and type(t.post) == "table" and t.post or {}
    st.marken = type(t) == "table" and type(t.marken) == "table" and t.marken or {}
end
