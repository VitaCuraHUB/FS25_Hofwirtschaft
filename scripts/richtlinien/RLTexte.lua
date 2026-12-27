-- FS25_Hofwirtschaft - Modul 1 Richtlinien (rl): Texte. Verwandelt Text-Listen { schluessel, arg1, ... } in Anzeigetext.
-- Laeuft auf Server und Client. Alle Schluessel stehen in l10n/parts/rl_de.xml und rl_en.xml (Kuerzel hw_rl_).

local RL = HW.rl
local unpackFn = unpack or table.unpack

-- Zahl als Text; ganze Zahlen ab 1000 mit Tausenderpunkt des Spiels, wenn das Spiel das kann
local function zahlText(v)
    if type(v) ~= "number" then return tostring(v) end
    if v == math.floor(v) then
        local text = nil
        if math.abs(v) >= 1000 and g_i18n ~= nil and g_i18n.formatNumber ~= nil then
            local ok, t = pcall(g_i18n.formatNumber, g_i18n, v, 0)
            if ok and type(t) == "string" then text = t end
        end
        return text or string.format("%d", v)
    end
    local text = string.format("%.1f", v)
    if g_languageShort ~= "en" then text = string.gsub(text, "%.", ",") end
    return text
end
RL.zahlText = zahlText

-- einen Text holen. RedTape-Schluessel (rt_...) ohne Mod-Umgebung, eigene mit.
function RL.t(key, ...)
    if key == nil then return "" end
    local ok, raw = pcall(function()
        if string.sub(key, 1, 3) == "hw_" then return HW.monthShift(g_i18n:getText(key, HW.modName)) end
        -- RedTapes eigene Texte (Namen seiner zehn Richtlinien) liegen in RedTapes Mod-Umgebung (Lauf 0.2.92: "Missing ...")
        if string.sub(key, 1, 3) == "rt_" then return g_i18n:getText(key, HW.access.RT) end
        return g_i18n:getText(key)
    end)
    if not ok or type(raw) ~= "string" then return tostring(key) end
    local n = select("#", ...)
    if n == 0 then return raw end
    local args = { ... }
    for i = 1, n do
        local a = args[i]
        if type(a) == "table" and a.geld ~= nil then args[i] = HW.money.text(a.geld)
        elseif type(a) == "table" and a.kal ~= nil then args[i] = RL.monatsName(a.kal)
        elseif type(a) == "table" and a.key ~= nil then args[i] = RL.t(a.key, unpackFn(a))
        else args[i] = zahlText(a) end
    end
    local fine, text = pcall(string.format, raw, unpackFn(args, 1, n))
    if fine then return text end
    return raw
end

-- Text-Liste { schluessel, arg1, ... } -> Text
function RL.text(list)
    if type(list) ~= "table" or list[1] == nil then return "" end
    return RL.t(list[1], unpackFn(list, 2))
end

function RL.monatsName(kal)
    if kal == nil or kal < 1 or kal > 12 then return "?" end
    return HW.monthName(kal) or tostring(kal)
end

-- "in 3 Monaten (Juli)" / "naechsten Monat (Juli)" / "-" ; jetzt = aktueller fortlaufender Monat
function RL.naechsteText(naechste, jetzt)
    if naechste == nil or naechste <= 0 then return RL.t("hw_rl_naechste_keine") end
    local name = RL.monatsName(HW.monthOfYear(naechste))
    local d = naechste - (jetzt or HW.month())
    if d <= 0 then return RL.t("hw_rl_naechste_jetzt", name) end
    if d == 1 then return RL.t("hw_rl_naechste_eins", name) end
    return RL.t("hw_rl_naechste_n", d, name)
end

local STATUS_KEY = { aktiv = "hw_rl_st_aktiv", nicht = "hw_rl_st_nicht", achtung = "hw_rl_st_achtung", aus = "hw_rl_st_aus" }

function RL.statusText(status)
    return RL.t(STATUS_KEY[status] or "hw_rl_st_nicht")
end

-- Droht: "-" oder "250 Euro" / "-20 Punkte" / beides
function RL.drohtText(z)
    local teile = {}
    if (z.droht or 0) > 0 then teile[#teile + 1] = RL.t("hw_rl_droht_euro", { geld = z.droht }) end
    if (z.drohtPunkte or 0) < 0 then teile[#teile + 1] = RL.t("hw_rl_droht_punkte", z.drohtPunkte) end
    if #teile == 0 then return RL.t("hw_rl_droht_nichts") end
    return table.concat(teile, ", ")
end

-- Die sechs Spalten der Tabelle R1 als Texte: nr, name, status, warum, ausloeser, naechste, stand, droht, schonfrist
function RL.zeileText(z, jetzt)
    local t = {
        nr = z.nr,
        name = RL.t(z.name),
        status = RL.statusText(z.status),
        warum = RL.text(z.warum),
        ausloeser = RL.text(z.ausloeser),
        naechste = RL.naechsteText(z.naechste, jetzt),
        stand = z.stand ~= nil and RL.text(z.stand) or RL.t("hw_rl_stand_keiner"),
        droht = RL.drohtText(z),
    }
    if (z.schonBis or 0) > 0 then
        t.schonfrist = RL.t("hw_rl_schon", RL.monatsName(HW.monthOfYear(z.schonBis)))
    end
    return t
end

-- So geht es: Schritte zu einer Richtlinie (Wunsch von Alex, 27.12.2026: Wie pflanze ich Baeume nach?). Liefert Textschluessel.
RL.HILFE = { rt_policy_sustainable_forestry = { "hw_rl_hilfe_wald_1", "hw_rl_hilfe_wald_2", "hw_rl_hilfe_wald_3", "hw_rl_hilfe_wald_4", "hw_rl_hilfe_wald_5" } }
RL.HILFE_TITEL = "hw_rl_hilfe_titel"
function RL.hilfe(z) return RL.HILFE[z.name] or {} end

-- Textblock mit allen Spalten (fuer RedTapes Detailfeld und fuer hwTest)
function RL.zeileBlock(z, jetzt)
    local t = RL.zeileText(z, jetzt)
    local zeilen = {
        RL.t("hw_rl_col_status") .. ": " .. t.status,
        RL.t("hw_rl_col_warum") .. ": " .. t.warum,
        RL.t("hw_rl_col_ausloeser") .. ": " .. t.ausloeser,
        RL.t("hw_rl_col_naechste") .. ": " .. t.naechste,
        RL.t("hw_rl_col_stand") .. ": " .. t.stand,
        RL.t("hw_rl_col_droht") .. ": " .. t.droht,
    }
    if t.schonfrist ~= nil then zeilen[#zeilen + 1] = t.schonfrist end
    if #RL.hilfe(z) > 0 then zeilen[#zeilen + 1] = RL.t("hw_rl_hilfe_verweis") end
    return table.concat(zeilen, "\n")
end
