-- FS25_Hofwirtschaft - Modul 1 Richtlinien (rl): Anzeige im Reiter "Mein Hof". Statt 14 einzelner Regeln ein Satz
-- "Euer Stand beim Amt" und sechs Gruppen mit sichtbaren Unterpunkten. Nur Anzeige: keine Regel aendert sich.
-- Gebaut wird aus den Zeilen von RLStatus (nur Spieler-PC). Nur ASCII.

local RL = HW.rl

-- Reihenfolge der Unterpunkte = Nummern der Zeilen (RLStatus.katalog)
RL.GRUPPEN = {
    { key = "hw_rl_g_stall", nrs = { 5, 3, 6, 7 } },
    { key = "hw_rl_g_guelle", nrs = { 4, 9, 2, 8, 11 } },
    { key = "hw_rl_g_wechsel", nrs = { 1, 12 } },
    { key = "hw_rl_g_winter", nrs = { 13 } },
    { key = "hw_rl_g_tuev", nrs = { 14 } },
    { key = "hw_rl_g_wald", nrs = { 10 } },
}

local TITEL = { "hw_rl_t_1", "hw_rl_t_2", "hw_rl_t_3", "hw_rl_t_4", "hw_rl_t_5", "hw_rl_t_6", "hw_rl_t_7",
    "hw_rl_t_8", "hw_rl_t_9", "hw_rl_t_10", "hw_rl_t_11", "hw_rl_t_12", "hw_rl_t_13", "hw_rl_t_14" }

-- ein Satz ohne Zahl und Stufe (RedTape: 1 = A ... 4 = D)
function RL.amtStandKey(stufe)
    if stufe == nil then return nil end
    if stufe <= 2 then return "hw_rl_stand_amt_gut" end
    if stufe == 3 then return "hw_rl_stand_amt_mittel" end
    return "hw_rl_stand_amt_start"
end

-- "achtung" | "passt" | "nicht"
function RL.unterStand(z)
    if z.status == "achtung" then return "achtung" end
    if z.kennt == false or z.status == "nicht" then return "nicht" end
    return "passt"
end

local WORT = { achtung = { "hw_rl_u_pruefen", "warnung" }, passt = { "hw_rl_u_passt", "gut" },
    nicht = { "hw_rl_u_nicht", "grau" } }

local function T(key, ...) return HW.menu.text(key, ...) end

local function unterpunkt(out, z, jetzt)
    local stand = RL.unterStand(z)
    local grau = stand == "nicht" and "grau" or nil
    local t = RL.zeileText(z, jetzt)
    local function zeile(label, wert, farbe)
        if wert ~= nil and wert ~= "" then out[#out + 1] = { c1 = T(label), c2 = wert, c3 = "", wert = true, farbe = farbe or grau } end
    end
    out[#out + 1] = { head = true, c1 = T(TITEL[z.nr]), c2 = "", c3 = "" }
    local wort = T(WORT[stand][1])
    if stand == "nicht" and z.nr == 9 and z.kennt ~= false then wort = T("hw_rl_u_beim_ausbringen") end
    zeile("hw_rl_u_stand", wort, WORT[stand][2])
    if stand ~= "nicht" and z.stand ~= nil then zeile("hw_rl_u_gezaehlt", t.stand) end
    zeile("hw_rl_u_verlangt", RL.text(z.verlangt))
    if stand ~= "nicht" then zeile("hw_rl_col_naechste", t.naechste) end
    local satz = RL.text(z.satz)
    if z.ersteVerwarnung then satz = RL.t("hw_rl_u_erst_verwarnung", satz) end
    zeile("hw_rl_u_droht", satz)
    -- was der Verstoss jetzt gerade kosten wuerde
    if stand == "achtung" and (z.droht or 0) > 0 and not z.ersteVerwarnung then
        zeile("hw_rl_u_gerade", HW.money.text(z.droht), "warnung")
    end
    zeile("hw_core_rl_schonfrist", t.schonfrist)
    local schritte = RL.hilfe(z)
    if #schritte > 0 then
        out[#out + 1] = { c1 = T(RL.HILFE_TITEL) .. ":", c2 = "", c3 = "" }
        for _, key in ipairs(schritte) do out[#out + 1] = { c1 = T(key), c2 = "", c3 = "" } end
    end
    return stand
end

local function eintrag(titel, status, gruppeKey)
    return { titel = titel, status = status or "", text = "", rows = {}, actions = {}, gruppeKey = gruppeKey,
        gruppe = gruppeKey ~= nil and T(gruppeKey) or nil }
end

-- Zeilen des Abschnitts "rl" -> Eintraege der linken Liste
function RL.gruppenEintraege(zeilen, monat, gruppeKey)
    local nachNr, amt = {}, nil
    for _, z in ipairs(zeilen or {}) do
        if type(z.nr) == "number" then nachNr[z.nr] = z end
        if z.amtStand ~= nil then amt = z.amtStand end
    end
    local out = {}
    if amt ~= nil then
        local e = eintrag(T("hw_rl_amt_titel"), "", gruppeKey)
        e.reihenfolge = 400
        e.text = T(amt)
        out[#out + 1] = e
    end
    for i, g in ipairs(RL.GRUPPEN) do
        local rows, gesamt, n = {}, "nicht", 0
        for _, nr in ipairs(g.nrs) do
            local z = nachNr[nr]
            if z ~= nil and z.status ~= "aus" then
                n = n + 1
                local s = unterpunkt(rows, z, monat or HW.month())
                if s == "achtung" or (s == "passt" and gesamt == "nicht") then gesamt = s end
            end
        end
        if n > 0 then
            local e = eintrag(T(g.key), T(WORT[gesamt][1]), gruppeKey)
            e.statusFarbe = WORT[gesamt][2]
            e.reihenfolge = 500 + i
            e.rows = rows
            out[#out + 1] = e
        end
    end
    return out
end
