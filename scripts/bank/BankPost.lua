-- FS25_Hofwirtschaft - Bank: Bankpost, Meilensteine, Jahresgespraech, Dispo nach den neuen Regeln und die Auskunft
-- des Steuerberaters (ab 0.4.90). Nur Server. Regelwerk Abschnitt 8 und 13.
--   st.post     Liste der letzten Briefe { monat, text = Zelle } (juengster zuletzt), hoechstens POST_MAX;
--               ist sie voll, faellt zuerst der aelteste Routinebrief weg
--   st.einzug   { monat, raten, summe }: Raten des letzten Monatswechsels (Zeile auf "Konto und Dispo", kein Brief)
--   st.marken   gesetzte Meilenstein-Marken (jede je Hof nur einmal)
--   st.postNr   laufende Nummer des juengsten Briefs; jeder Brief traegt seine Nummer (ab 1.2.0)
--   st.gesehen  je Spieler: bis zu welcher Briefnummer er Bescheid weiss (Hinweis beim Wiederkommen)
--   st.bon.abschluss / .gewinn / .q   Abschluss vom Steuerberater, im Jahresgespraech uebernommen
-- Briefe warten im Spielstand: Wer nicht online war, liest sie spaeter im Reiter "Bank und Vertraege" unter "Bankpost".
-- Spieltests: Pruefbefehle 137 bis 175, 495 bis 622, 649 bis 659 und 701 bis 710 (Dedicated Server und Bild); mit echtem zweiten PC noch offen.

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

-- ------------------------------------------------------------------ wer den Hof spielt

local function userKey(connection)
    local name, id = HW.net.userOf(connection)
    return id ~= "" and id or name
end

-- die gerade verbundenen Mitglieder des Hofs (wer noch beim Beitreten ist, zaehlt nicht: er hat nichts gesehen)
local function mitglieder(farmId)
    local list = {}
    pcall(function()
        for conn, player in pairs(g_currentMission.connectionsToPlayer or {}) do
            if player ~= nil and player.farmId == farmId and HW.net.pendingJoin[conn] == nil then
                list[#list + 1] = userKey(conn)
            end
        end
    end)
    return list
end

-- wichtige Briefe: ihre Art fuer den Hinweis beim Wiederkommen; die Reihenfolge ist das Gewicht
local ARTEN = { "kuendigung", "mahnung", "warnung", "stufe", "vertrag", "startpaket" }
local ART = { hw_bankv_vz_4 = "kuendigung", hw_bankv_vz_still = "mahnung", hw_bankv_vz_verwertung = "mahnung",
    hw_bank_fin_fz_weg = "mahnung", hw_bank_gr_post_pfand = "mahnung", hw_bank_gr_post_pleite_bald = "mahnung",
    hw_bank_gr_post_insolvenz = "mahnung", hw_bank_post_vorwarnung = "warnung", hw_bankv_hk_ausgezahlt = "vertrag",
    hw_bank_gr_post_start = "startpaket",
    hw_bankv_vz_4_plan = "kuendigung", hw_bankv_vz_4_konto = "kuendigung", hw_bankv_vz_verwertung_plan = "mahnung",
    hw_bankv_vz_luecke = "vertrag", hw_bankv_vz_teil = "mahnung",
    hw_bankv_hk_bind_erinnerung = "warnung", hw_bankv_hk_bind_anders = "mahnung", hw_bankv_hk_bind_zurueck = "mahnung" }
local ART_ANFANG = { { "hw_bank_fin_pfand", "mahnung" }, { "hw_bank_post_note_", "stufe" }, { "hw_bank_post_sprosse_", "stufe" },
    { "hw_bankv_post_zusage", "vertrag" } }

function P.art(zelle)
    local key = schluessel(zelle)
    if ART[key] ~= nil then return ART[key] end
    if string.find(key, "^hw_bankv_vz_%d") then return "mahnung" end
    for _, a in ipairs(ART_ANFANG) do
        if beginnt(key, a[1]) then return a[2] end
    end
    return nil
end

-- zu zweit: was der eine unterschreibt oder abbezahlt, erfahren alle Verbundenen des Hofs (mit Namen)
local function melden(farmId, st, key, zelle)
    if beginnt(key, "hw_bankv_post_zusage") then
        local f = (st.fz or {})[#(st.fz or {})]
        if f == nil then return end
        if type(f.wer) == "string" and f.wer ~= "" then
            HW.notify(farmId, "hinweis", "hw_bank_msg_vertrag", f.wer, tostring(f.name), { geld = f.rate or 0 })
        else
            HW.notify(farmId, "hinweis", "hw_bank_msg_vertrag_ohne", tostring(f.name), { geld = f.rate or 0 })
        end
    elseif key == "hw_bankv_hk_ausgezahlt" then
        local neu, wer = -1, ""
        for id, kr in pairs(st.kredite or {}) do
            if type(id) == "number" and id > neu then neu, wer = id, tostring(kr.wer or "") end
        end
        if wer ~= "" then
            HW.notify(farmId, "hinweis", "hw_bank_msg_hk_neu", wer, zelle[1])
        else
            HW.notify(farmId, "hinweis", "hw_bank_msg_hk_neu_ohne", zelle[1])
        end
    elseif key == "hw_bankv_hk_abbezahlt" then
        HW.notify(farmId, "hinweis", "hw_bank_msg_hk_fertig")
    end
end

function P.brief(farmId, st, zelle)
    -- ein bewilligter Dispo hat schon seinen Brief mit Betrag und Zins: die Antwort nicht ein zweites Mal
    if schluessel(zelle) == "hw_bank_antwort_dispo_ja" then return end
    st.post = st.post or {}
    st.postNr = (st.postNr or 0) + 1
    st.post[#st.post + 1] = { monat = HW.month(), nr = st.postNr, text = zelle }
    HW.log(B.ID, string.format("Bankpost Hof %d: Brief %s", farmId, schluessel(zelle)))
    -- der Brief liegt auch in der Post der Liste "Heute"
    local args = {}
    if type(zelle) == "table" then
        for i, a in ipairs(zelle) do args[i] = a end
    end
    HW.heute.merk(farmId, schluessel(zelle), args, P.art(zelle) == "mahnung" and "achtung" or "info")
    while #st.post > POST_MAX do
        local weg = 1
        for i = 1, #st.post - 1 do
            if istRoutine(st.post[i].text) then weg = i break end
        end
        table.remove(st.post, weg)
    end
    -- wer gerade auf dem Server ist, erfaehrt Wichtiges sofort: fuer ihn ist es beim naechsten Beitritt nicht neu
    if P.art(zelle) ~= nil then
        st.gesehen = st.gesehen or {}
        for _, wer in ipairs(mitglieder(farmId)) do st.gesehen[wer] = st.postNr end
    end
    local ok, err = pcall(melden, farmId, st, schluessel(zelle), zelle)
    if not ok then HW.warnOnce("postmelden", "Bank: Meldung zum Brief wirft: " .. tostring(err)) end
end

-- Meilenstein: Brief (und stiller Eintrag unter "Meldungen"), jede Marke je Hof nur einmal
function P.meilenstein(farmId, st, marke, zelle)
    st.marken = st.marken or {}
    if st.marken[marke] then return false end
    st.marken[marke] = true
    P.brief(farmId, st, zelle)
    HW.notify(farmId, "still", "hw_bank_bon_eins", zelle)
    if schluessel(zelle) == "hw_bank_post_ende" then HW.notify(farmId, "hinweis", "hw_bank_msg_gehoert", zelle[1]) end
    return true
end

-- Betreff eines Briefs aus seinem Textschluessel
local BETREFF = {
    { "hw_bank_post_wunsch_", "finanzierung" }, { "hw_bank_post_ziel_", "jahr" }, { "hw_bank_vz_", "mahnung" }, { "hw_bank_fin_", "finanzierung" }, { "hw_bank_post_zusage", "finanzierung" },
    { "hw_bank_post_ende", "finanzierung" }, { "hw_bank_post_jahr_", "jahr" }, { "hw_bank_post_note_", "einstufung" },
    { "hw_bank_post_akte", "einstufung" }, { "hw_bank_post_gefangen", "einstufung" }, { "hw_bank_post_dispo", "dispo" },
    { "hw_bank_post_vorwarnung", "einstufung" }, { "hw_bank_post_sprosse_", "einstufung" },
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

-- Briefe aus alten Spielstaenden haben weniger Angaben als die Texte heute Platzhalter: leer auffuellen
function P.zelleAktuell(zelle)
    if type(zelle) ~= "table" then return zelle end
    local key = zelle.key
    if (key == "hw_bank_post_note_auf" or key == "hw_bank_post_note_ab") and #zelle < 4 then
        return { key = key, zelle[1], zelle[2], "", "" }
    end
    if (key == "hw_bank_post_jahr_gut" or key == "hw_bank_post_jahr_schlecht") and #zelle < 4 then
        return { key = key, zelle[1], "", zelle[2], zelle[3] }
    end
    if key == "hw_bank_post_monat" and tonumber(zelle[1]) == 1 then
        return { key = "hw_bank_post_monat_1", zelle[2] }
    end
    return zelle
end
HW.briefAktuell = P.zelleAktuell

-- Zeilen "Bankpost": juengster Brief zuerst
function P.zeilen(farmId)
    local zeilen = {}
    local st = B.farms[farmId]
    if st == nil then return zeilen end
    for i = #(st.post or {}), 1, -1 do
        local brief = st.post[i]
        local zelle = P.zelleAktuell(brief.text)
        -- je Brief eine Ueberschrift mit Betreff und Monat, darunter der Text; alte Briefe ohne Text oder Werte fehlen
        if HW.menu.vollstaendig(zelle) then
            zeilen[#zeilen + 1] = { text = P.betreff(brief.text), a = { monat = brief.monat }, kopf = true }
            zeilen[#zeilen + 1] = { text = "hw_bank_post_zeile", a = zelle }
        end
    end
    if #zeilen == 0 then zeilen[1] = { text = "hw_bank_post_leer" } end
    return zeilen
end

-- ------------------------------------------------------------------ der wichtigste Punkt

-- Was bringt den Hof jetzt am weitesten? Immer nur ein Punkt (Menue "Das bringt euch weiter" und Briefe).
-- rueckstand, zweck, konto, einnahmen, sinkt, kosten, finanzierung, festgeld, weiter
function P.punkt(farmId, st)
    local b = st.bon or {}
    if B.akte.sperre(st) or B.verzug.rueckSumme(st) > 0 or B.verzug.stufe(st) > 0 then return "rueckstand" end
    if B.hk ~= nil and B.hk.zweckfremd(farmId, st) > 0 then return "zweck" end
    local hat = {}
    for _, key in ipairs(b.saetze or {}) do hat[key] = true end
    if B.kontostand(farmId) < 0 or hat.hw_bank_akte_konto then return "konto" end
    local ok, lage = pcall(B.akte.lage, farmId, st, B.manager(), HW.month())
    if ok and type(lage) == "table" and ((lage.einnahmeMonate or 12) < 6 or (lage.umsatz or 1) <= 0) then return "einnahmen" end
    if hat.hw_bank_akte_sinkt then return "sinkt" end
    for _, key in ipairs(b.saetze or {}) do
        if string.find(key, "kosten") or string.find(key, "verlust") then return "kosten" end
    end
    if #(b.beendet or {}) == 0 and (#(st.fz or {}) > 0 or (b.stufe or 0) >= 2) then return "finanzierung" end
    if B.an("B4") and #(st.festgeld or {}) == 0 and B.kontostand(farmId) >= 2 * B.euroCfg("B4", "festgeldMin") then return "festgeld" end
    return "weiter"
end

-- der Grund, den die Einstufung nennt (b.warnung: Schluessel des schwaechsten Punkts), in einen der Punkte uebersetzt.
-- Die Reihenfolge zaehlt: "rueckgabe" und "ruecklage" enthalten "rueck".
local GRUND = { { "rueckgabe", "eintrag" }, { "ruecklage", "ruecklage" }, { "rueck", "rueckstand" }, { "mahn", "rueckstand" },
    { "sperr", "rueckstand" }, { "kost", "kosten" }, { "verlust", "kosten" }, { "konto", "konto" }, { "dispo", "konto" },
    { "eintrag", "eintrag" }, { "eintraege", "eintrag" }, { "kuendig", "eintrag" }, { "aufschub", "eintrag" }, { "paket", "eintrag" },
    { "vertr", "vertraege" }, { "viele", "vertraege" }, { "hofkredit", "schulden" }, { "_hk", "schulden" }, { "auslast", "schulden" },
    { "abzug", "ruecklage" }, { "sink", "sinkt" }, { "entwicklung", "sinkt" }, { "umsatz", "einnahmen" }, { "ertrag", "einnahmen" },
    { "einnahm", "einnahmen" }, { "stetig", "einnahmen" }, { "serie", "einnahmen" } }

function P.punktAus(grund)
    if type(grund) ~= "string" or grund == "" then return nil end
    for _, g in ipairs(GRUND) do
        if string.find(grund, g[1], 1, true) then return g[2] end
    end
    return nil
end

-- fuer "warum schlechter": Grund und Gegenmittel. Steht nichts Schwaches fest, heisst es allgemein.
local function grundUndMittel(farmId, st, grund)
    local code = P.punktAus(grund) or P.punkt(farmId, st)
    if code == "weiter" or code == "finanzierung" or code == "festgeld" then return "allgemein", "einnahmen" end
    return code, code
end

-- S: die Zahlen sind schwaecher geworden, noch ist die Stufe dieselbe (gerufen von der Einstufung)
function P.vorwarnung(farmId, st, grund)
    local g, m = grundUndMittel(farmId, st, grund)
    P.brief(farmId, st, { key = "hw_bank_post_vorwarnung", "hw_bank_grund_" .. g, "hw_bank_mittel_" .. m })
    HW.notify(farmId, "hinweis", "hw_bank_msg_vorwarnung")
end

-- S: die Bank geht mit hoeheren oder niedrigeren Kaufpreisen mit (gerufen von der Einstufung); alt, neu = Euro
function P.sprosse(farmId, st, alt, neu)
    neu = tonumber(neu) or 0
    if neu <= 0 then
        P.brief(farmId, st, { key = "hw_bank_post_sprosse_klein" })
        HW.notify(farmId, "hinweis", "hw_bank_msg_sprosse_klein")
    elseif neu > (tonumber(alt) or 0) then
        P.brief(farmId, st, { key = "hw_bank_post_sprosse_auf", { geld = neu } })
        HW.notify(farmId, "hinweis", "hw_bank_msg_sprosse_auf", { geld = neu })
    else
        P.brief(farmId, st, { key = "hw_bank_post_sprosse_ab", { geld = neu } })
        HW.notify(farmId, "hinweis", "hw_bank_msg_sprosse_ab", { geld = neu })
    end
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
    -- kommt im selben Lauf schon ein Mahnbrief, genuegt der (kein zweiter Brief "nicht alles eingezogen")
    if (stat.geplatzt or 0) > 0 and not stat.gemahnt then
        P.brief(farmId, st, { key = "hw_bank_post_monat_geplatzt", tostring(stat.geplatzt), tostring(stat.raten or 0), { geld = stat.summe or 0 } })
    end
    if vorher.stufe ~= nil and b.stufe ~= vorher.stufe then
        -- aufwaerts: was jetzt neu geht und was als Naechstes zaehlt; abwaerts: der Grund und was dagegen hilft
        local neuText, altText = "hw_bank_note_" .. b.stufe, "hw_bank_note_" .. vorher.stufe
        if b.stufe > vorher.stufe then
            P.brief(farmId, st, { key = "hw_bank_post_note_auf", neuText, altText,
                { key = "hw_bank_post_absatz", "hw_bank_neu_" .. b.stufe },
                { key = "hw_bank_post_als_naechstes", "hw_bank_mittel_" .. P.punkt(farmId, st) } })
            HW.notify(farmId, "hinweis", "hw_bank_msg_note_auf", neuText, altText)
        else
            local g, m = grundUndMittel(farmId, st, b.warnung)
            P.brief(farmId, st, { key = "hw_bank_post_note_ab", neuText, altText,
                { key = "hw_bank_post_grund", "hw_bank_grund_" .. g },
                { key = "hw_bank_post_hilft", "hw_bank_mittel_" .. m } })
            HW.notify(farmId, "hinweis", "hw_bank_msg_note_ab", neuText, altText)
        end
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

-- Einnahmen der letzten zwoelf Monate und der zwoelf davor (alt = nil: es gibt noch kein Vorjahr)
function P.jahresEinnahmen(st, monat)
    local b = st.bon or {}
    local reihe = B.akte.einnahmen(st)
    local function summe(von, bis)
        local s, vk, kauf = 0, 0, 0
        for m = von, bis do
            s = s + (reihe[m] or 0)
            vk, kauf = vk + ((b.tierVk or {})[m] or 0), kauf + ((b.tier or {})[m] or 0)
        end
        return s + math.max(0, vk - kauf)      -- Tierhandel zaehlt netto ueber das Jahr
    end
    local erster = nil
    for m in pairs(st.einnahmen or {}) do
        if erster == nil or m < erster then erster = m end
    end
    local alt = nil
    if erster ~= nil and erster <= monat - 22 then alt = summe(monat - 24, monat - 13) end
    if alt ~= nil and alt <= 0 then alt = nil end
    return summe(monat - 12, monat - 1), alt
end

-- die Saetze zum Jahr in Worten: Einnahmen gegenueber dem Vorjahr, Anteil Lohnarbeit ("" = nichts zu sagen)
local function jahresWorte(farmId, st, neu, alt)
    local herkunft = nil
    if type(B.akte.herkunft) == "function" then
        local ok, res = pcall(B.akte.herkunft, farmId, st)
        if ok and type(res) == "table" then herkunft = res end
    end
    local entwicklung = herkunft ~= nil and herkunft.entwicklung or nil
    if entwicklung == nil and alt ~= nil then
        entwicklung = neu > alt * 1.1 and "mehr" or (neu < alt * 0.9 and "weniger" or "gleich")
    end
    local eins = entwicklung ~= nil and ("hw_bank_jahr_ein_" .. entwicklung) or ""
    local zwei = ""
    local anteil = herkunft ~= nil and tonumber(herkunft.auftrag) or nil
    if anteil ~= nil and neu > 0 then
        zwei = "hw_bank_jahr_lohn_" .. (anteil < 0.125 and 0 or (anteil < 0.375 and 1 or (anteil < 0.625 and 2 or 3)))
    end
    if eins == "" and zwei == "" then return "" end
    return { key = "hw_bank_jahr_zusatz", eins, zwei }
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
    -- ein gutes Jahr: die Einnahmen sind gehalten (oder es gibt kein Vorjahr und sie sind solide) und nichts ist offen
    local neu, alt = P.jahresEinnahmen(st, monat)
    local offen = B.akte.sperre(st) or B.verzug.rueckSumme(st) > 0 or B.verzug.stufe(st) > 0
    local gehalten = false
    if alt ~= nil then gehalten = neu >= 0.9 * alt else gehalten = neu >= HW.preis(48000) end
    local gemahnt = b.mahnMonat ~= nil and monat - b.mahnMonat < 12
    local zelle = { key = (gehalten and not offen and not gemahnt) and "hw_bank_post_jahr_gut" or "hw_bank_post_jahr_schlecht", "hw_bank_note_" .. b.stufe,
        jahresWorte(farmId, st, neu, alt), gut or "hw_bank_post_jahr_nichts", schlecht or "hw_bank_post_jahr_nichts" }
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
    -- Nummer und "gesehen" erst, wenn es etwas zu merken gibt: ein alter Spielstand bleibt beim Speichern gleich
    local nr = (st.postNr or 0) > 0 and st.postNr or nil
    local gesehen = st.gesehen ~= nil and next(st.gesehen) ~= nil and st.gesehen or nil
    setXMLString(xml, key .. "#post", HW.codec.encode({ post = st.post or {}, marken = st.marken or {}, einzug = st.einzug,
        postNr = nr, gesehen = gesehen }))
end

function P.load(xml, key, st)
    local text = getXMLString(xml, key .. "#post")
    local t = type(text) == "string" and HW.codec.decode(text) or nil
    st.post = type(t) == "table" and type(t.post) == "table" and t.post or {}
    st.marken = type(t) == "table" and type(t.marken) == "table" and t.marken or {}
    st.einzug = type(t) == "table" and type(t.einzug) == "table" and t.einzug or nil
    st.postNr = type(t) == "table" and tonumber(t.postNr) or 0
    st.gesehen = type(t) == "table" and type(t.gesehen) == "table" and t.gesehen or {}
end

-- ------------------------------------------------------------------ Seit dem letzten Besuch

-- S: der Spieler hat die Bankpost vor sich
function P.gesehen(farmId, connection)
    local st = B.farms[farmId]
    if st == nil then return false end
    st.gesehen = st.gesehen or {}
    st.gesehen[userKey(connection)] = st.postNr or 0
    return true
end

-- S: nach dem Beitreten EIN Hinweis, wenn seit dem letzten Besuch Wichtiges kam (hoechstens zwei Punkte)
function P.willkommen(connection, farmId)
    local st = B.farms[farmId]
    if connection == nil or st == nil then return false end
    local wer = userKey(connection)
    st.gesehen = st.gesehen or {}
    local bis = st.gesehen[wer] or 0
    local hat = {}
    for _, brief in ipairs(st.post or {}) do
        if (brief.nr or 0) > bis then
            local art = P.art(brief.text)
            if art ~= nil then hat[art] = true end
        end
    end
    st.gesehen[wer] = st.postNr or 0
    local punkte = {}
    for _, art in ipairs(ARTEN) do
        if hat[art] and #punkte < 2 then punkte[#punkte + 1] = "hw_bank_neues_" .. art end
    end
    if #punkte == 0 then return false end
    if #punkte == 1 then
        HW.notifyTo(connection, farmId, "hinweis", "hw_bank_msg_neues", punkte[1])
    else
        HW.notifyTo(connection, farmId, "hinweis", "hw_bank_msg_neues2", punkte[1], punkte[2])
    end
    return true
end

-- C: die Seite "Bankpost" liegt offen vor dem Spieler -> dem Server sagen (einmal je Stand der Post)
function P.angeschaut(e)
    if HW.menu.hoerer.menu == nil or type(e) ~= "table" or e.titel ~= HW.menu.text("hw_bank_titel_post") then return false end
    local r = e.rows or {}
    local stand = #r .. "|" .. tostring(r[1] and (tostring(r[1].c1) .. tostring(r[1].c3))) .. "|" .. tostring(r[2] and r[2].c1)
    if stand == P.gemeldet then return false end
    P.gemeldet = stand
    HW.net.sendAction(B.ID, "post_gesehen", {})
    return true
end

-- Haken an Stellen, die anderen Dateien gehoeren (eigener Besitzer, damit sich nichts gegenseitig ersetzt)
local HAKEN = "bank_post"

function P.register()
    HW.hooks.wrap(HW.net, "joinSummary", HAKEN, function(orig, connection, farmId, bis)
        orig(connection, farmId, bis)
        if HW.isModuleOn(B.ID) then P.willkommen(connection, farmId) end
    end, { label = "HW.net.joinSummary (Bankpost)" })
    HW.hooks.wrap(B, "onAction", HAKEN, function(orig, farmId, name, args, isAdmin, connection)
        if name == "post_gesehen" then return P.gesehen(farmId, connection) end
        return orig(farmId, name, args, isAdmin, connection)
    end, { label = "HWBank.onAction (Bankpost)" })
    -- alles auf einmal bezahlt: die Meldung an alle, mit Namen
    HW.hooks.wrap(B.finanz, "sonder", HAKEN, function(orig, farmId, id, betrag, connection)
        local st = B.farms[farmId]
        local vertrag = nil
        for _, f in ipairs(st ~= nil and st.fz or {}) do
            if f.id == tonumber(id) then vertrag = f end
        end
        local ergebnis = orig(farmId, id, betrag, connection)
        if vertrag ~= nil and vertrag.plan ~= 1 then
            local offen = false
            for _, f in ipairs(st.fz or {}) do
                if f == vertrag then offen = true end
            end
            if not offen then
                local wer = HW.net.userOf(connection)
                if wer ~= "" then
                    HW.notify(farmId, "hinweis", "hw_bank_msg_abgeloest", wer, tostring(vertrag.name))
                else
                    HW.notify(farmId, "hinweis", "hw_bank_msg_gehoert", tostring(vertrag.name))
                end
            end
        end
        return ergebnis
    end, { label = "Bank: Sonderzahlung (Meldung an alle)" })
    HW.hooks.wrap(HW.menu, "displayRows", HAKEN, function(orig, e)
        local zeilen = orig(e)
        P.angeschaut(e)
        return zeilen
    end, { label = "HW.menu.displayRows (Bankpost)" })
end
