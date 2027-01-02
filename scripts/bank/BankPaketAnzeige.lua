-- FS25_Hofwirtschaft - Bank: Abschnitt "Startpaket" (Angebot, Fortschritt, Insolvenz). Alle Zahlen kommen aus den
-- Daten (BankPakete.lua) bzw. aus dem Vertrag des Hofs.
-- Reihenfolge der Wahl: Wer bist du (ein Eintrag je Gesicht) -> Wie gross (Knopf) -> Was versprichst du (Fragen)
-- -> Vertrag und Rueckfrage (Text der Bestaetigung).
-- Spieltests: Pruefbefehle 137 bis 175, 495 bis 622, 649 bis 659 und 701 bis 710 (Dedicated Server und Bild); mit echtem zweiten PC noch offen.

local B = HWBank
local Q = HWBankBonitaet
local D = B.darlehen

local function round(x) return math.floor((tonumber(x) or 0) + 0.5) end

local function geldArt(k) return D.KRITERIEN[k.id] ~= nil and D.KRITERIEN[k.id].geld end

local function zahl(k, x)
    if geldArt(k) then return { geld = x } end
    return round((tonumber(x) or 0) * 100) / 100      -- als Zahl: die Seite setzt das Komma der Sprache (2,50 ha)
end

D.zahl = zahl

-- "70 Kuehe", "Maschinen fuer 150.000"; allein = die Zahl fuer einen Spieler
local function zielText(k, allein)
    local x = allein and k.allein or k.wert
    if geldArt(k) then x = D.euro(x) end
    if k.id == "maschinenNetto" then return { key = "hw_bank_gr_s_maschinenNetto", zahl(k, x), { geld = D.einkauf(x) } } end
    return { key = "hw_bank_gr_s_" .. D.kritName(k), zahl(k, x) }
end

-- Welche Monate zaehlen beim Einnahmenziel am Stichtag? Die Bank summiert die letzten 12 gespielten Monate; liegt der
-- Stichtag spaeter, faellt davor Verdientes wieder heraus. nil bei anderen Zielen und Stichtagen bis 12 Monate.
function D.fensterZeile(k, nach)
    if k.id ~= "einnahmen" or (nach or 0) <= 12 then return nil end
    if nach == 24 then return { text = "hw_bank_gr_z_fenster_jahr2" } end
    return { text = { key = "hw_bank_gr_z_fenster", nach - 11, nach } }
end

-- was bei Tieren und Staellen zaehlt (Werte aus den Daten); nil bei anderen Zielen
function D.zaehlRegel(k)
    if k.id == "staelle" then
        if k.mindestpreis == nil then return nil end
        return { text = "hw_bank_gr_z_stallpreis", w = { geld = k.mindestpreis } }
    end
    if k.id ~= "tiere" then return nil end
    local teile, ziegen = {}, false
    for _, art in ipairs(k.tier or {}) do
        if k.alter ~= nil and k.alter[art] ~= nil then teile[#teile + 1] = { key = "hw_bank_gr_alter_" .. art, k.alter[art] } end
        ziegen = ziegen or (art == "SHEEP" and k.ohne == "GOAT")
    end
    if #teile == 0 then return nil end
    local w = { key = "hw_bank_gr_alter_" .. #teile, teile[1], teile[2] }
    if ziegen then w = { key = "hw_bank_gr_ohne_ziegen", w } end
    return { text = "hw_bank_gr_z_gezaehlt", w = w }
end

local function mitAllein(k)
    if k.allein == nil or k.allein == k.wert then return zielText(k) end
    if geldArt(k) then return { key = "hw_bank_gr_mit_allein", zielText(k), zahl(k, D.euro(k.allein)) } end
    return { key = "hw_bank_gr_mit_allein", zielText(k), zielText(k, true) }
end

-- "60.000 bis 90.000 Strafe, je nach euren Einnahmen" bzw. der feste Betrag
function D.strafZelle(x)
    if x == nil then return "hw_bank_gr_f_keine" end
    if x.best == nil or (x.hoechstens or 0) <= x.betrag then return { key = "hw_bank_gr_f_strafe", { geld = x.betrag } } end
    return { key = "hw_bank_gr_f_spanne", { geld = x.betrag }, { geld = x.hoechstens } }
end

local function preisStrafe(x)
    if x == nil then return nil end
    return { betrag = D.euro(x.betrag), best = x.anteilBestesEinnahmenJahr, hoechstens = D.euro(x.hoechstens),
        raten = x.raten }
end

local function folge(liste, art)
    for _, x in ipairs(liste or {}) do
        if x.art == art then return x end
    end
    return nil
end

local function etappe(etappen, id)
    for _, e in ipairs(etappen or {}) do
        if e.id == id then return e end
    end
    return nil
end

local function hatGesicht(def, sp)
    for _, x in ipairs(def.schwerpunkte or { "alle" }) do
        if x == sp then return true end
    end
    return false
end

-- ------------------------------------------------------------------ Vertrag und Knopf

-- der Vertrag als Text der Rueckfrage
local function vertragsText(def, sp)
    local e = etappe(def.etappen[sp], "stichtag")
    local betrag = D.euro(def.betrag)
    local zins = D.zinsVon(def)
    local x = preisStrafe(folge(e.verfehlt, "strafe"))
    local erlass = folge(e.geschafft, "schuldErlass")
    local key = def.vorzeitig == "verfehlt" and "hw_bank_gr_vertrag_hart" or "hw_bank_gr_vertrag"
    local teile = { key = key,
        { geld = betrag }, { geld = B.finanz.zinsMonat(betrag, zins) }, { geld = Q.rate(betrag, zins, def.laufzeit) },
        def.frist, { geld = erlass ~= nil and D.euro(erlass.betrag) or 0 }, D.strafZelle(x) }
    if def.vorzeitig ~= "verfehlt" then
        teile[#teile + 1] = { geld = D.euro(def.gebuehrHalb) }
    end
    teile[#teile + 1] = { geld = D.euro(B.GRUENDER_REGELN.neuanfangGeld) }
    return teile
end

local function mutFrage(def)
    local werte, texte = { "keine" }, { "hw_bank_gr_mut_keine" }
    for _, k in ipairs(D.mutKarten()) do
        if k[def.id] ~= nil then
            werte[#werte + 1] = k.id
            local m = D.mutNeu(k.id, def.id, D.euro(def.betrag))
            local wert = (k.id == "winterfest" or k.id == "schuldenbremse") and { geld = m.wert } or tostring(m.wert)
            texte[#texte + 1] = { key = "hw_bank_gr_mutz_" .. k.id, wert }
        end
    end
    if #werte == 1 then return nil end
    return { name = "mut", titel = "hw_bank_gr_wahl_mut", werte = werte, texte = texte, still = 1 }
end

local function knopf(def, sp, p)
    local liste = D.liste(def, sp)
    local wahl, werte, namen = {}, {}, {}
    for i, k in ipairs(liste) do werte[i], namen[i] = D.kritName(k), zielText(k) end
    for i = 1, math.min(def.waehle or 0, #liste) do
        wahl[#wahl + 1] = { name = "v" .. i, titel = "hw_bank_gr_wahl_v", werte = werte, texte = namen }
    end
    wahl[#wahl + 1] = mutFrage(def)
    return { name = "gr_waehlen", titel = "hw_bank_gr_btn_" .. def.id,
        args = { paket = def.id, schwerpunkt = sp ~= "alle" and sp or nil }, wahl = #wahl > 0 and wahl or nil,
        confirm = true, recht = "TRANSFER_MONEY", aus = not D.freigegeben(def, p) and "hw_bank_gr_spaeter" or nil,
        folge = vertragsText(def, sp) }
end

-- ------------------------------------------------------------------ Angebot

-- die Zeilen einer Groesse bei diesem Gesicht
local function groesse(zeilen, def, sp)
    local betrag = D.euro(def.betrag)
    local zins = D.zinsVon(def)
    local e = etappe(def.etappen[sp], "stichtag")
    zeilen[#zeilen + 1] = { text = { key = "hw_bank_gr_kopf_" .. def.id, { geld = betrag }, def.frist }, kopf = true }
    for _, v in ipairs(def.etappen[sp]) do
        if v.id ~= "stichtag" then
            for _, k in ipairs(v.k) do
                zeilen[#zeilen + 1] = { text = { key = "hw_bank_gr_z_pruefung", v.nach }, w = mitAllein(k) }
                zeilen[#zeilen + 1] = D.zaehlRegel(k)
            end
        end
    end
    for _, k in ipairs(e.k) do
        local letztes = k.id == "einnahmen" and def.frist > 12
        zeilen[#zeilen + 1] = { text = letztes and "hw_bank_gr_z_pflicht_jahr" or "hw_bank_gr_z_pflicht", w = mitAllein(k) }
        zeilen[#zeilen + 1] = D.zaehlRegel(k)
        -- eine Kuh bringt im Jahr gut 2.000 Milchgeld
        if k.id == "einnahmen" and k.quelle == "milch" then
            zeilen[#zeilen + 1] = { text = "hw_bank_gr_z_kuehe", w = { key = "hw_bank_gr_kuehe", tostring(round(k.wert / 2000)) } }
        end
    end
    local liste = D.liste(def, sp)
    local n = math.min(def.waehle or 0, #liste)
    for i, k in ipairs(liste) do      -- "Dazu 1 davon", darunter "oder" ... : eine Auswahl, keine Liste von Pflichten
        zeilen[#zeilen + 1] = { text = i == 1 and { key = "hw_bank_gr_z_waehlbar", n } or "hw_bank_gr_z_oder", w = zielText(k) }
        zeilen[#zeilen + 1] = D.zaehlRegel(k)
    end
    zeilen[#zeilen + 1] = { text = "hw_bank_gr_z_kosten", w = { key = "hw_bank_gr_kosten",
        { geld = B.finanz.zinsMonat(betrag, zins) }, def.pause, { geld = Q.rate(betrag, zins, def.laufzeit) } } }
    local erlass = folge(e.geschafft, "schuldErlass")
    if erlass ~= nil then
        zeilen[#zeilen + 1] = { text = "hw_bank_gr_z_geschafft", w = { key = "hw_bank_gr_erlass", { geld = D.euro(erlass.betrag) } } }
    end
    zeilen[#zeilen + 1] = { text = "hw_bank_gr_z_sonst", w = D.strafZelle(preisStrafe(folge(e.verfehlt, "strafe"))) }
end

-- was bei dieser Groesse ausser der Strafe noch gilt: steht nur im Kleingedruckten (und im Vertrag)
local function einzelheiten(zeilen, def, sp)
    local e = etappe(def.etappen[sp], "stichtag")
    zeilen[#zeilen + 1] = { text = { key = "hw_bank_gr_kopf_" .. def.id, { geld = D.euro(def.betrag) }, def.frist }, kopf = true }
    local plan = folge(e.verfehlt, "rueckzahlplan") or folge(e.unter50, "rueckzahlplan")
    if plan ~= nil then
        local key = folge(e.verfehlt, "rueckzahlplan") ~= nil and "hw_bank_gr_z_auch" or "hw_bank_gr_z_unter50"
        zeilen[#zeilen + 1] = { text = key, w = { key = "hw_bank_gr_zurueck", tostring(plan.anteilRestschuld), plan.monate } }
    end
    local zusatz = folge(e.verfehlt, "zusatzrate")
    if zusatz ~= nil then
        zeilen[#zeilen + 1] = { text = "hw_bank_gr_z_auch",
            w = { key = "hw_bank_gr_zusatz", tostring(zusatz.prozent), { geld = D.euro(zusatz.freibetrag) }, zusatz.monate } }
    end
    if def.vorzeitig ~= "verfehlt" then
        local spaet = def.gebuehrSpaet ~= nil and { geld = D.euro(def.gebuehrSpaet) } or "hw_bank_gr_volle_strafe"
        zeilen[#zeilen + 1] = { text = "hw_bank_gr_z_ausstieg", w = { key = "hw_bank_gr_ausstieg", { geld = D.euro(def.gebuehrHalb) }, spaet } }
    end
end

local function regelZeilen(zeilen)
    zeilen[#zeilen + 1] = { text = "hw_bank_gr_kopf_regeln", kopf = true }
    for _, key in ipairs({ "besitz", "knapp", "pfand", "insolvenz", "frueher", "geld" }) do
        local w = "hw_bank_gr_rt_" .. key
        if key == "insolvenz" then w = { key = w, { geld = D.euro(B.GRUENDER_REGELN.neuanfangGeld) } } end
        zeilen[#zeilen + 1] = { text = "hw_bank_gr_r_" .. key, w = w }
    end
    local karten = D.mutKarten()
    if #karten > 0 then
        zeilen[#zeilen + 1] = { text = "hw_bank_gr_kopf_mut", kopf = true }
        for _, k in ipairs(karten) do
            local function w(g)
                local m = D.mutNeu(k.id, g, D.euro(150000))
                if k.id == "schuldenbremse" then return tostring(k[g]) end
                if k.id == "winterfest" then return { geld = m.wert } end
                return tostring(m.wert)
            end
            zeilen[#zeilen + 1] = { text = "hw_bank_gr_mut_" .. k.id,
                w = { key = "hw_bank_gr_mutr_" .. k.id, w("klein"), w("mittel"), w("gross") } }
        end
        local m = B.MUTKARTEN
        zeilen[#zeilen + 1] = { text = "hw_bank_gr_z_geschafft",
            w = { key = "hw_bank_gr_mut_bonus", { geld = D.euro(m.belohnung.klein) }, { geld = D.euro(m.belohnung.mittel) },
                { geld = D.euro(m.belohnung.gross) } } }
        zeilen[#zeilen + 1] = { text = "hw_bank_gr_z_gebrochen",
            w = { key = "hw_bank_gr_mut_strafe", { geld = D.euro(m.strafe.klein) }, { geld = D.euro(m.strafe.mittel) },
                { geld = D.euro(m.strafe.gross) }, m.raten } }
    end
end

local function gesicht(sp, p)
    -- nur auf der Auswahlseite: neue Pakete sagen, fuer welches Spieltempo sie gerechnet sind (ohne Betraege)
    local zeilen, aktionen = { { text = "hw_bank_gr_z_gerechnet", w = "hw_bank_gr_gerechnet" } }, {}
    for _, def in ipairs(B.PAKETE) do
        if hatGesicht(def, sp) then
            groesse(zeilen, def, sp)
            aktionen[#aktionen + 1] = knopf(def, sp, p)
        end
    end
    if #aktionen == 0 then return nil end
    return { "hw_bank_gr_sp_" .. sp, "hw_bank_gr_kurz_" .. sp,
        { key = sp == "lohn" and "hw_bank_gr_text_lohn" or "hw_bank_gr_text", "hw_bank_gr_zaehlt_" .. sp },
        eintrag = true, gruppe = "hw_bank_gr_g_mit", zeilen = zeilen, aktionen = aktionen }
end

-- Regeln, Folgen je Groesse und Mutkarten: ein Eintrag fuer alle Gesichter, am Ende der Liste
local function kleingedrucktes()
    local zeilen = { { text = "hw_bank_gr_z_jahr", w = "hw_bank_gr_jahr2" } }
    regelZeilen(zeilen)
    for _, def in ipairs(B.PAKETE) do
        for _, sp in ipairs(B.GESICHTER) do
            if hatGesicht(def, sp) then einzelheiten(zeilen, def, sp) break end
        end
    end
    return { "hw_bank_gr_klein_titel", "", "hw_bank_gr_klein_text", eintrag = true, gruppe = "hw_bank_gr_g_lesen", zeilen = zeilen, aktionen = {} }
end

local function normal()
    return { "hw_bank_gr_normal", "", "hw_bank_gr_normal_text", eintrag = true, gruppe = "hw_bank_gr_g_ohne",
        zeilen = { { text = "hw_bank_gr_z_hilfe", w = { key = "hw_bank_gr_standard",
            { geld = D.euro(B.GRUENDER_REGELN.standardDarlehen) }, { geld = D.euro(B.GRUENDER_REGELN.standardMaschinen) } } } },
        aktionen = { { name = "gr_normal", titel = "hw_bank_gr_btn_normal", args = {}, confirm = true,
            recht = "TRANSFER_MONEY", folge = "hw_bank_gr_folge_normal" } } }
end

-- ------------------------------------------------------------------ Fortschritt

-- Hochrechnung bis zum Stichtag (nur Werte, die sich ueber 12 Monate summieren)
local function hochrechnung(d, e, k, ist)
    if k.id ~= "einnahmen" or d.aktiv < 1 or e.s == "nachfrist" then return nil end
    return round(ist / math.min(d.aktiv, 12) * math.min(e.nach, 12))
end

-- geschafft / auf Kurs / knapp / in Gefahr
function D.wort(d, e, k, ist, soll)
    if ist >= soll then return "hw_bank_gr_w_geschafft" end
    local stand, ziel = ist / math.max(1, soll), math.min(1, d.aktiv / math.max(1, e.nach))
    local hoch = hochrechnung(d, e, k, ist)
    if hoch ~= nil then stand, ziel = hoch / math.max(1, soll), 1 end
    if stand >= ziel then return "hw_bank_gr_w_kurs" end
    if stand >= ziel * 0.8 then return "hw_bank_gr_w_knapp" end
    return "hw_bank_gr_w_gefahr"
end

-- Wort fuer die Seite: solange die Monate, die am Stichtag zaehlen, noch gar nicht begonnen haben, sagt "auf Kurs" nichts.
-- (D.wort bleibt, wie es ist: daran haengt die Halbzeit-Belohnung.)
function D.wortSeite(d, e, k, ist, soll)
    if k.id == "einnahmen" and e.id == "stichtag" and e.s == "offen" and (e.nach or 0) - 12 >= d.aktiv and (e.nach or 0) > 12 then
        return "hw_bank_gr_w_spaeter"
    end
    local wort = D.wort(d, e, k, ist, soll)
    -- vor drei gemessenen Monaten sagt der Stand noch nichts (nur Anzeige, D.wort rechnet wie immer)
    if d.aktiv < 3 and wort ~= "hw_bank_gr_w_geschafft" then return "hw_bank_gr_w_frueh" end
    return wort
end

-- Laeuft beim Einnahmenziel schon das Jahr, das am Stichtag zaehlt? Liefert die davon abgeschlossenen Monate (0 bis 12),
-- sonst nil. Nur Anzeige.
function D.fensterMonate(d, e, k)
    if k.id ~= "einnahmen" or e.id ~= "stichtag" or e.s ~= "offen" then return nil end
    local nach = e.nach or 0
    if nach <= 12 or d.aktiv < nach - 12 then return nil end
    -- zu selten gespielt: vor der Hoechstdauer nicht mehr zu erreichen. Dann wird nach Stand abgerechnet, also ueber die
    -- letzten 12 gespielten Monate wie ueberall sonst (D.monat).
    if nach * B.GRUENDER_REGELN.hoechstFaktor - (HW.month() - (d.start or HW.month())) < nach - d.aktiv then return nil end
    return math.min(12, d.aktiv - (nach - 12))
end

-- Wort fuer dieses Jahr: Stand aus n Monaten, hochgerechnet auf 12
function D.wortFenster(n, stand, soll)
    if stand >= soll then return "hw_bank_gr_w_geschafft" end
    if n < 3 then return "hw_bank_gr_w_frueh" end
    local x = stand / n * 12 / math.max(1, soll)
    if x >= 1 then return "hw_bank_gr_w_kurs" end
    if x >= 0.8 then return "hw_bank_gr_w_knapp" end
    return "hw_bank_gr_w_gefahr"
end

-- Stand, Ziel und Wort eines Versprechens, wie "Heute" und die Seite es zeigen (gewertet wird weiter mit D.kritStand).
-- Vierter Wert: abgeschlossene Monate des Wertungsjahrs, nil ausserhalb davon.
function D.anzeigeStand(farmId, st, d, e, k)
    local n = D.fensterMonate(d, e, k)
    if n ~= nil then
        local stand, soll = D.einnahmenLetzte(d, k.quelle, n), D.soll(d, k)
        return stand, soll, D.wortFenster(n, stand, soll), n
    end
    local ist, soll = D.kritStand(farmId, st, d, e, k)
    return ist, soll, D.wortSeite(d, e, k, ist, soll)
end

local function etappeZeilen(zeilen, farmId, st, d, e)
    local rest = math.max(0, D.frist(e) - d.aktiv)
    local kopf = e.s == "nachfrist" and "hw_bank_gr_z_nachfrist"
        or (e.id == "stichtag" and "hw_bank_gr_z_noch" or "hw_bank_gr_z_pruefung_noch")
    if kopf == "hw_bank_gr_z_noch" and #e.k > 1 then
        kopf = #e.k == 2 and "hw_bank_gr_z_noch_beide" or "hw_bank_gr_z_noch_alle"
    end
    zeilen[#zeilen + 1] = { text = { key = kopf, rest }, kopf = true }
    local alle, besitz, fenster = true, false, false
    for _, k in ipairs(e.k) do
        local ist, _, ok = D.kritStand(farmId, st, d, e, k)
        alle = alle and ok
        local zeigIst, soll, wort, n = D.anzeigeStand(farmId, st, d, e, k)
        local text = "hw_bank_gr_k_" .. D.kritName(k)
        if e.s == "nachfrist" and k.rest ~= nil then text = { key = "hw_bank_gr_k_neu", "hw_bank_gr_k_" .. D.kritName(k) } end
        zeilen[#zeilen + 1] = { text = text, w = { key = "hw_bank_gr_von", zahl(k, zeigIst), zahl(k, soll), wort } }
        -- Besitz: oben steht der gewertete Stand, darunter was der Hof heute wirklich hat
        if D.KRITERIEN[k.id] ~= nil and D.KRITERIEN[k.id].besitz then
            besitz = true
            local heute = D.kritStand(farmId, st, d, e, k, true)
            zeilen[#zeilen + 1] = { text = "hw_bank_gr_z_jetzt", w = zahl(k, heute) }
            local jung = D.zuJung(farmId, k)
            if jung > 0 then zeilen[#zeilen + 1] = { text = "hw_bank_gr_z_zujung", w = jung } end
        end
        zeilen[#zeilen + 1] = D.zaehlRegel(k)
        if e.id == "stichtag" and e.s ~= "nachfrist" then zeilen[#zeilen + 1] = D.fensterZeile(k, e.nach) end
        if n ~= nil then
            fenster = true
            zeilen[#zeilen + 1] = { text = "hw_bank_gr_z_fensterstand", w = { key = "hw_bank_gr_fenstermonat", math.min(12, n + 1) } }
            if n >= 3 then
                zeilen[#zeilen + 1] = { text = "hw_bank_gr_z_tempo", w = { key = "hw_bank_gr_etwa", zahl(k, round(zeigIst / n * 12)) } }
            end
            zeilen[#zeilen + 1] = { text = "hw_bank_gr_z_laufend", w = zahl(k, D.einnahmenLaufend(d, k.quelle)) }
        else
            if k.id == "einnahmen" and e.s ~= "nachfrist" and d.aktiv < 12 then
                zeilen[#zeilen + 1] = { text = "hw_bank_gr_z_bisher", w = { key = "hw_bank_gr_bisher", zahl(k, ist), d.aktiv } }
            end
            -- aus ein, zwei Monaten sagt die Hochrechnung noch nichts
            local hoch = d.aktiv >= 3 and hochrechnung(d, e, k, ist) or nil
            if hoch ~= nil then zeilen[#zeilen + 1] = { text = "hw_bank_gr_z_tempo", w = { key = "hw_bank_gr_etwa", zahl(k, hoch) } } end
        end
    end
    if besitz then
        zeilen[#zeilen + 1] = { text = { key = "hw_bank_gr_z_dreimonate", B.GRUENDER_REGELN.messMonate } }
    end
    -- laeuft das Wertungsjahr, widerspraeche "heute Stichtag" (mit Monaten aus dem Aufbaujahr) dem Stand darueber
    if not fenster and e.id == "stichtag" and e.s ~= "nachfrist" and d.aktiv >= math.floor(e.nach / 2) then
        zeilen[#zeilen + 1] = { text = "hw_bank_gr_z_heute", w = alle and "hw_bank_gr_w_geschafft" or "hw_bank_gr_w_nicht" }
    end
    if e.id == "stichtag" then
        local erlass = folge(e.geschafft, "schuldErlass")
        if erlass ~= nil and e.s ~= "nachfrist" then
            zeilen[#zeilen + 1] = { text = "hw_bank_gr_z_geschafft", w = { key = "hw_bank_gr_erlass", { geld = erlass.betrag } } }
        end
        local x = D.strafEintrag(d.et)
        if x ~= nil then
            local heute = D.strafHoehe(d, x)
            zeilen[#zeilen + 1] = { text = "hw_bank_gr_z_sonst", w = heute == x.betrag and { key = "hw_bank_gr_strafe_genau", { geld = heute } }
                or { key = "hw_bank_gr_strafe_heute", { geld = heute }, { geld = x.betrag } } }
        end
    end
end

local function mutZeile(zeilen, farmId, d)
    local k = d.mutkarte
    if k == nil then return end
    local w
    if k.s == "offen" then
        local ist = D.mutStand(farmId, d)
        local geld = k.id == "winterfest" or k.id == "schuldenbremse"
        w = { key = "hw_bank_gr_mut_von", geld and { geld = ist } or ist, geld and { geld = k.wert } or k.wert }
    else
        w = k.s == "ok" and "hw_bank_gr_w_geschafft" or "hw_bank_gr_w_nicht"
    end
    zeilen[#zeilen + 1] = { text = "hw_bank_gr_mut_" .. k.id, w = w }
end

local function fortschritt(farmId, st, d)
    if d.stand == "frei" then return { { text = "hw_bank_gr_ende_frei" } } end
    if d.stand == "befreit" then return { { text = "hw_bank_gr_ende_befreit" } } end
    if d.stand == "insolvent" then
        local r = B.GRUENDER_REGELN
        return {
            { text = { key = "hw_bank_gr_z_insolvenz", math.max(0, r.insolvenzMonate - d.ins.monate) }, kopf = true },
            { text = "hw_bank_gr_z_gezahlt", w = { key = "hw_bank_gr_gezahlt_von", { geld = d.ins.bezahlt }, { geld = d.ins.schuld } } },
            { text = "hw_bank_gr_z_pfaendung",
                w = { key = "hw_bank_gr_pfaendung", tostring(r.insolvenzAnteil), { geld = D.euro(r.insolvenzJahr) } } },
            { text = "hw_bank_gr_z_jahreskonto", w = { geld = math.max(0, (d.ins.jahr or 0) + (d.ins.ein or 0) - (d.ins.aus or 0)) } },
            { text = "hw_bank_gr_z_offen", w = { geld = d.ins.offen or 0 } },
        }
    end
    local zeilen = {}
    for _, e in ipairs(d.et) do
        if D.offen(e) and d.stand == "offen" then
            etappeZeilen(zeilen, farmId, st, d, e)
        elseif e.id == "stichtag" then
            zeilen[#zeilen + 1] = { text = "hw_bank_gr_ende_" .. e.s }
        end
    end
    mutZeile(zeilen, farmId, d)
    return zeilen
end

-- Reiter "Startpaket": waehlen oder den Stand sehen; ist alles abgerechnet, verschwindet er
function D.reiterZeilen(farmId)
    local st = B.farms[farmId]
    local d = st ~= nil and D.von(st) or nil
    if d ~= nil and d.stand ~= "offen" and d.stand ~= "insolvent" then return {} end
    return D.zeilen(farmId)
end

-- Inhalt des Reiters "Startpaket". Ohne Recht und ohne Paket: leer (erscheint nicht).
function D.zeilen(farmId)
    local st = B.farms[farmId]
    if st == nil or st.gruend == nil or B.manager() == nil then return {} end
    local d = D.von(st)
    if d ~= nil then return fortschritt(farmId, st, d) end
    local p = B.akte.p()
    if D.hindernis(farmId, st, p) ~= nil then return {} end
    local rows = {
        { text = "hw_bank_gr_waehlbar", w = { key = "hw_bank_fin_monate", B.gruender.wahlRest(farmId, st, p) } },
        { text = "hw_bank_gr_frage", w = { key = "hw_bank_gr_du_hast", { geld = round(B.kontostand(farmId)) } } },
        { text = "hw_bank_gr_z_ruhig", w = "hw_bank_gr_ruhig" },
        normal(),
    }
    for _, sp in ipairs(B.GESICHTER) do rows[#rows + 1] = gesicht(sp, p) end
    rows[#rows + 1] = kleingedrucktes()
    return rows
end

-- Reiter "Uebersicht": ein kurzer Eintrag mit dem Weg, solange gewaehlt werden kann
function D.zeilenHinweis(farmId)
    local st = B.farms[farmId]
    if st == nil or st.gruend == nil or B.manager() == nil then return {} end
    local p = B.akte.p()
    if D.hindernis(farmId, st, p) ~= nil then return {} end
    local n = B.gruender.wahlRest(farmId, st, p)
    return { { text = { key = n == 1 and "hw_bank_gr_ueber_1" or "hw_bank_gr_ueber", n }, w = "", w3 = "hw_bank_gr_ueber_weg",
        eintrag = true } }
end
