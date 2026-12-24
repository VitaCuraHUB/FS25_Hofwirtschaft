-- FS25_Hofwirtschaft - Bank: Abschnitt "Startpaket" (Angebot, Vertrag in Zeilen, Fortschritt, Insolvenz).
-- Alle Zahlen kommen aus den Daten (BankPakete.lua) bzw. aus dem Vertrag des Hofs.
-- UNGETESTET im Spiel: alles hier.

local B = HWBank
local Q = HWBankBonitaet
local D = B.darlehen

local function round(x) return math.floor((tonumber(x) or 0) + 0.5) end

local function geldArt(k) return D.KRITERIEN[k.id] ~= nil and D.KRITERIEN[k.id].geld end

local function zahl(k, x)
    if geldArt(k) then return { geld = x } end
    return tostring(x)
end

-- "70 Kuehe", "Maschinen fuer 150.000"; allein = die Zahl fuer einen Spieler
local function zielText(k, allein)
    local x = allein and k.allein or k.wert
    if geldArt(k) then x = D.euro(x) end
    return { key = "hw_bank_gr_s_" .. D.kritName(k), zahl(k, x) }
end

local function mitAllein(k)
    if k.allein == nil or k.allein == k.wert then return zielText(k) end
    return { key = "hw_bank_gr_mit_allein", zielText(k), zielText(k, true) }
end

-- "60.000 bis 90.000 Strafe, je nach euren Einnahmen" bzw. der feste Betrag
function D.strafZelle(x)
    if x == nil then return "hw_bank_gr_f_keine" end
    if x.best == nil then return { key = "hw_bank_gr_f_strafe", { geld = x.betrag } } end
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

-- ------------------------------------------------------------------ Angebot

local function versprechen(zeilen, def, sps)
    zeilen[#zeilen + 1] = { text = { key = "hw_bank_gr_kopf_versprechen", def.frist }, kopf = true }
    for _, sp in ipairs(sps) do
        local e = etappe(def.etappen[sp], "stichtag")
        for _, k in ipairs((e and e.k) or {}) do
            zeilen[#zeilen + 1] = { text = #sps > 1 and ("hw_bank_gr_sp_" .. sp) or "hw_bank_gr_z_pflicht", w = mitAllein(k) }
        end
    end
    local n = math.min(def.waehle or 0, #(def.liste or {}))
    if n > 0 then
        zeilen[#zeilen + 1] = { text = { key = "hw_bank_gr_kopf_waehlen", n }, kopf = true }
        for _, k in ipairs(def.liste) do zeilen[#zeilen + 1] = { text = "hw_bank_gr_z_waehlbar", w = mitAllein(k) } end
    end
    for _, sp in ipairs(sps) do
        for _, e in ipairs(def.etappen[sp] or {}) do
            local zins = folge(e.verfehlt, "zins")
            if e.id ~= "stichtag" then
                for _, k in ipairs(e.k) do
                    zeilen[#zeilen + 1] = { text = { key = "hw_bank_gr_z_pruefung", e.nach },
                        w = { key = "hw_bank_gr_pruefung_wert", zielText(k), tostring(zins ~= nil and zins.plus or 0) } }
                end
            end
        end
    end
end

local function folgenZeilen(zeilen, def, sp)
    local e = etappe(def.etappen[sp], "stichtag")
    if e == nil then return end
    zeilen[#zeilen + 1] = { text = "hw_bank_gr_kopf_folgen", kopf = true }
    local erlass = folge(e.geschafft, "schuldErlass")
    if erlass ~= nil then
        zeilen[#zeilen + 1] = { text = "hw_bank_gr_z_geschafft", w = { key = "hw_bank_gr_erlass", { geld = D.euro(erlass.betrag) } } }
    end
    if e.nachfrist ~= nil then
        zeilen[#zeilen + 1] = { text = { key = "hw_bank_gr_z_knapp", e.nachfrist.ab },
            w = { key = "hw_bank_gr_mehr_zeit", e.nachfrist.monate } }
    end
    local x = preisStrafe(folge(e.verfehlt, "strafe"))
    zeilen[#zeilen + 1] = { text = "hw_bank_gr_z_sonst", w = D.strafZelle(x) }
    if x ~= nil then zeilen[#zeilen + 1] = { text = "hw_bank_gr_z_raten", w = tostring(x.raten or 1) } end
    local zins = folge(e.verfehlt, "zins")
    if zins ~= nil then zeilen[#zeilen + 1] = { text = "hw_bank_gr_z_zinsplus", w = { key = "hw_bank_gr_f_zins", tostring(zins.plus) } } end
    local plan = folge(e.unter50, "rueckzahlplan")
    if plan ~= nil then
        zeilen[#zeilen + 1] = { text = "hw_bank_gr_z_unter50",
            w = { key = "hw_bank_gr_zurueck", tostring(plan.anteilRestschuld), plan.monate } }
    end
    zeilen[#zeilen + 1] = { text = "hw_bank_gr_z_pfand", w = "hw_bank_gr_pfand_text" }
    local spaet = def.gebuehrSpaet ~= nil and { geld = D.euro(def.gebuehrSpaet) } or "hw_bank_gr_volle_strafe"
    zeilen[#zeilen + 1] = { text = "hw_bank_gr_z_ausstieg",
        w = { key = "hw_bank_gr_ausstieg", { geld = D.euro(def.gebuehrHalb) }, spaet } }
    zeilen[#zeilen + 1] = { text = "hw_bank_gr_z_waehrend", w = "hw_bank_gr_keine_ueberweisung" }
end

local function angebot(def, p)
    local betrag = D.euro(def.betrag)
    local zins = D.zinsVon(def)
    local zeilen = {
        { text = "hw_bank_gr_z_sofort", w = { geld = betrag } },
        { text = "hw_bank_gr_z_zins", w = B.prozent(zins) .. " %" },
        { text = { key = "hw_bank_gr_z_pause", def.pause }, w = { geld = B.finanz.zinsMonat(betrag, zins) } },
        { text = "hw_bank_gr_z_rate", w = { geld = Q.rate(betrag, zins, def.laufzeit) } },
    }
    local sps = def.schwerpunkte or { "alle" }
    if def.schwerpunkte ~= nil then
        zeilen[#zeilen + 1] = { text = "hw_bank_gr_kopf_schwerpunkt", kopf = true }
        for _, sp in ipairs(sps) do zeilen[#zeilen + 1] = { text = "hw_bank_gr_sp_" .. sp, w = "hw_bank_gr_erkl_" .. sp } end
    end
    versprechen(zeilen, def, sps)
    folgenZeilen(zeilen, def, sps[1])

    local x = preisStrafe(D.strafEintrag(def.etappen[sps[1]]))
    local strafe = D.strafZelle(x)
    local titel = { key = "hw_bank_gr_paket_" .. def.id, { geld = betrag } }
    -- je Schwerpunkt ein Knopf mit seinen Fragen
    local aktionen = {}
    for _, sp in ipairs(sps) do
        local liste = D.liste(def, sp)
        local wahl, werte, namen = {}, {}, {}
        for i, k in ipairs(liste) do werte[i], namen[i] = D.kritName(k), zielText(k) end
        for i = 1, math.min(def.waehle or 0, #liste) do
            wahl[i] = { name = "v" .. i, titel = "hw_bank_gr_wahl_v", werte = werte, texte = namen }
        end
        aktionen[#aktionen + 1] = { name = "gr_waehlen",
            titel = def.schwerpunkte ~= nil and ("hw_bank_gr_btn_" .. sp) or "hw_bank_gr_btn",
            args = { paket = def.id, schwerpunkt = sp ~= "alle" and sp or nil }, wahl = #wahl > 0 and wahl or nil,
            confirm = true, recht = "TRANSFER_MONEY", aus = not D.freigegeben(def, p) and "hw_bank_gr_spaeter" or nil,
            folge = { key = "hw_bank_gr_folge_ziel", titel, def.frist, strafe } }
    end
    local kurz = x ~= nil and { key = "hw_bank_gr_kurz", def.frist, { geld = x.betrag } } or { key = "hw_bank_gr_ziel_nach", def.frist }
    return { titel, kurz, "hw_bank_gr_text", eintrag = true, zeilen = zeilen, aktionen = aktionen }
end

-- ------------------------------------------------------------------ Fortschritt

-- Hochrechnung bis zum Stichtag (nur Werte, die sich ueber 12 Monate summieren)
local function hochrechnung(d, e, k, ist)
    if (k.id ~= "einnahmen" and k.id ~= "auftraege") or d.aktiv < 1 then return nil end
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

local function etappeZeilen(zeilen, farmId, st, d, e)
    local rest = math.max(0, D.frist(e) - d.aktiv)
    local kopf = e.s == "nachfrist" and "hw_bank_gr_z_nachfrist"
        or (e.id == "stichtag" and "hw_bank_gr_z_noch" or "hw_bank_gr_z_pruefung_noch")
    zeilen[#zeilen + 1] = { text = { key = kopf, rest }, kopf = true }
    local alle = true
    for _, k in ipairs(e.k) do
        local soll = D.soll(d, k)
        local ist, ok = D.messen(farmId, st, d, k, soll)
        alle = alle and ok
        zeilen[#zeilen + 1] = { text = "hw_bank_gr_k_" .. D.kritName(k),
            w = { key = "hw_bank_gr_von", zahl(k, ist), zahl(k, soll), D.wort(d, e, k, ist, soll) } }
        if k.id == "einnahmen" and d.aktiv < 12 then
            zeilen[#zeilen + 1] = { text = "hw_bank_gr_z_bisher", w = { key = "hw_bank_gr_bisher", zahl(k, ist), d.aktiv } }
        end
        local hoch = hochrechnung(d, e, k, ist)
        if hoch ~= nil then zeilen[#zeilen + 1] = { text = "hw_bank_gr_z_tempo", w = { key = "hw_bank_gr_etwa", zahl(k, hoch) } } end
    end
    if e.id == "stichtag" and d.aktiv >= math.floor(e.nach / 2) then
        zeilen[#zeilen + 1] = { text = "hw_bank_gr_z_heute", w = alle and "hw_bank_gr_w_geschafft" or "hw_bank_gr_w_nicht" }
    end
    if e.id == "stichtag" then
        local erlass = folge(e.geschafft, "schuldErlass")
        if erlass ~= nil then
            zeilen[#zeilen + 1] = { text = "hw_bank_gr_z_geschafft", w = { key = "hw_bank_gr_erlass", { geld = erlass.betrag } } }
        end
        local x = D.strafEintrag(d.et)
        if x ~= nil then
            zeilen[#zeilen + 1] = { text = "hw_bank_gr_z_sonst",
                w = { key = "hw_bank_gr_strafe_heute", { geld = D.strafHoehe(d, x) }, { geld = x.betrag } } }
        end
    end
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
                w = { key = "hw_bank_gr_pfaendung", tostring(r.insolvenzAnteil), { geld = D.euro(r.insolvenzFreibetrag) } } },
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
    return zeilen
end

-- Abschnitt "Startpaket" im Reiter "Bank und Vertraege". Ohne Recht und ohne Paket: leer (erscheint nicht).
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
        { text = "hw_bank_gr_z_standard", w = "hw_bank_gr_standard" },
        { text = "hw_bank_gr_z_jahr", w = "hw_bank_gr_jahr" },
    }
    for _, def in ipairs(B.PAKETE) do rows[#rows + 1] = angebot(def, p) end
    return rows
end
