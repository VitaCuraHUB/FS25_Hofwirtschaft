-- FS25_Hofwirtschaft - Modul 1 Richtlinien (rl): Katalog und Status-Tabelle R1 (reine Funktionen, kein Spielzugriff).
-- Je Richtlinie eine Zeile: Status (aktiv / nicht betroffen / Achtung), Warum, Ausloeser, naechste Pruefung,
-- Stand, Droht (Euro und Punkte), Schonfrist. Texte sind Listen { schluessel, arg1, arg2 ... } und werden erst
-- auf dem Client in Text verwandelt (HW.rl.text in RLTexte.lua).

local RL = HW.rl
local C = RL.calc
local liste = C.liste

-- ------------------------------------------------------------------ Katalog
-- nr    = Nummer in der Anzeige (RedTape 1..10, eigene 11..14)
-- index = Eintrag in RTPolicies (RedTape-Nummer bzw. feste HW-ID)
-- info  = Standardwerte von RedTape 1.0.3.0 (zum Rechnen ohne RedTape; im Spiel gelten die echten Werte aus RTPolicies)
RL.katalog = {
    { nr = 1, index = 1, rt = true, name = "rt_policy_croprotation", art = "fruchtwechsel", zweig = "acker", takt = "jaehrlich",
        info = { periodicPenalty = -200 } },
    { nr = 2, index = 2, rt = true, name = "rt_policy_sprayviolation", art = "monat", zweig = "acker", takt = "monatlich",
        zaehler = "sprayViol", norm = false, info = { finePerViolation = 100, warningThreshold = 10, maxWarnings = 1 } },
    { nr = 3, index = 3, rt = true, name = "rt_policy_empty_straw", art = "monat", zweig = "tiere", takt = "monatlich",
        zaehler = "strohLeer", norm = true, info = { finePerViolation = 50, warningThreshold = 24, maxWarnings = 1 } },
    { nr = 4, index = 4, rt = true, name = "rt_policy_full_slurry", art = "monat", zweig = "tiere", takt = "monatlich",
        zaehler = "guelleVoll", norm = true, info = { finePerViolation = 80, warningThreshold = 12, maxWarnings = 1 } },
    { nr = 5, index = 5, rt = true, name = "rt_policy_empty_food", art = "monat", zweig = "tiere", takt = "monatlich",
        zaehler = "futterLeer", norm = true, info = { finePerViolation = 100, warningThreshold = 6, maxWarnings = 1 } },
    { nr = 6, index = 6, rt = true, name = "rt_policy_animal_space", art = "monat", zweig = "tiere", takt = "monatlich",
        zaehler = "platz", norm = true, info = { finePerViolation = 50, warningThreshold = 24, maxWarnings = 1 } },
    { nr = 7, index = 7, rt = true, name = "rt_policy_animal_productivity", art = "monat", zweig = "tiere", takt = "monatlich",
        zaehler = "produktiv", norm = true, info = { finePerViolation = 100, warningThreshold = 24, maxWarnings = 1 } },
    { nr = 8, index = 8, rt = true, name = "rt_policy_manure_spreading", art = "mist", zweig = "mist", takt = "halbjaehrlich",
        pruef = { 5, 11 }, info = { finePerViolation = 5000, maxWarnings = 0 } },
    { nr = 9, index = 9, rt = true, name = "rt_policy_restricted_slurry", art = "monat", zweig = "tiere", takt = "monatlich",
        zaehler = "guelleRestr", norm = false, info = { finePerViolation = 5, warningThreshold = 50, maxWarnings = 1 } },
    { nr = 10, index = 10, rt = true, name = "rt_policy_sustainable_forestry", art = "wald", zweig = "wald", takt = "halbjaehrlich",
        pruef = { 6, 12 }, info = { excessCutFinePerTree = 250, penaltyPointsPerTree = -5, pointsPerNetTree = 1 } },
    { nr = 11, key = "RL_R2_DUENGEOBERGRENZE", rt = false, baustein = "R2", name = "hw_rl_r2_name", art = "r2", zweig = "acker",
        takt = "jaehrlich" },
    { nr = 12, key = "RL_R3_FRUCHTVIELFALT", rt = false, baustein = "R3", name = "hw_rl_r3_name", art = "r3", zweig = "acker",
        takt = "jaehrlich" },
    { nr = 13, key = "RL_R4_WINTERBEDECKUNG", rt = false, baustein = "R4", name = "hw_rl_r4_name", art = "r4", zweig = "acker",
        takt = "jaehrlich" },
    { nr = 14, key = "RL_R6_MASCHINEN_HU", rt = false, baustein = "R6", name = "hw_rl_r6_name", art = "r6", zweig = "maschinen",
        takt = "jaehrlich" },
}
RL.katalogNachNr = {}
RL.katalogNachIndex = {}
for _, d in ipairs(RL.katalog) do
    if not d.rt then d.index = HWIds.get(d.key) end      -- feste ID aus dem Kern
    RL.katalogNachNr[d.nr] = d
    RL.katalogNachIndex[d.index] = d
end

-- Richtlinien (Nummern) eines Zweigs, fuer den Einstiegs-Hinweis "gelten ab Monat X"
function C.zweigRichtlinien(zweig)
    local nrs = {}
    for _, d in ipairs(RL.katalog) do
        if d.zweig == zweig then nrs[#nrs + 1] = d.nr end
    end
    return nrs
end

-- Gilt der Zweig fuer den Hof? m = Messung (nur die benoetigten Felder)
function C.zweigGilt(zweig, m, s)
    if zweig == "tiere" then return (m.tiere or 0) > 0 end
    if zweig == "mist" then return (m.mistLiter or 0) > 0 or (m.mistProduziert6 or 0) > 0 end
    if zweig == "acker" then return (m.ackerHa or 0) > 0 end
    if zweig == "wald" then
        local w = m.wald or {}
        return (w.gefaellt or 0) + (w.gepflanzt or 0) > 0
    end
    if zweig == "maschinen" then
        local minPreis = ((s or {}).R6 or {}).minPreis or 20000
        local n = 0
        for _, v in ipairs(m.fahrzeuge or {}) do
            if (v.preis or 0) >= minPreis then n = n + 1 end
        end
        return n > 0
    end
    return false
end

-- ------------------------------------------------------------------ Texte je Zweig

local function zweigWarum(zweig, m, s, gilt)
    if zweig == "tiere" then
        if gilt then return liste("hw_rl_w_tiere", m.tiere or 0, m.staelle or 0) end
        return liste("hw_rl_w_tiere_nicht")
    elseif zweig == "acker" then
        if gilt then return liste("hw_rl_w_acker", #(m.felder or {}), C.fmtHa(m.ackerHa)) end
        return liste("hw_rl_w_acker_nicht")
    elseif zweig == "mist" then
        if gilt then return liste("hw_rl_w_mist", C.round(m.mistLiter or 0)) end
        return liste("hw_rl_w_mist_nicht")
    elseif zweig == "wald" then
        local w = m.wald or {}
        if gilt then return liste("hw_rl_w_wald", w.gepflanzt or 0, w.gefaellt or 0) end
        return liste("hw_rl_w_wald_nicht")
    end
    return liste("hw_rl_w_maschinen_nicht", { geld = (s.R6 or {}).minPreis or 20000 })
end

local function zweigAusloeser(def, s)
    if def.art == "r3" then return liste("hw_rl_a_r3", (s.R3 or {}).minHa or 30) end
    if def.art == "r6" or def.zweig == "maschinen" then return liste("hw_rl_a_maschinen", { geld = (s.R6 or {}).minPreis or 20000 }) end
    if def.art == "r2" then return liste("hw_rl_a_r2") end
    if def.art == "r4" then return liste("hw_rl_a_r4") end
    return liste("hw_rl_a_" .. def.zweig)
end

-- ------------------------------------------------------------------ eine Zeile je Richtlinie
-- ctx = { zweig = {name=Eintrag}, aus = {Baustein=true}, intro = {B=bool}, introEnd = {B=Monat}, index = Preisniveau,
--         verstoss = {B=Zahl}, info = {index=RT-Info}, naechsteRT = {index=Monat}, warnungen = {index=Zahl},
--         hu = R6-Zustand, schonMonate, achtungProzent }
-- Rueckgabe: Tabelle, die ueber HW.codec reisen kann (nur Zahlen, Texte, Wahrheitswerte, Listen)

local function infoVon(def, ctx)
    local info = ((ctx.info or {})[def.index]) or {}
    local merged = {}
    for k, v in pairs(def.info or {}) do merged[k] = v end
    for k, v in pairs(info) do
        if type(v) == "number" then merged[k] = v end
    end
    return merged
end

local function r2Param(s)
    local p = {}
    for k, v in pairs(s.R2 or {}) do p[k] = v end
    p.achtungProzent = (s.R1 or {}).achtungProzent or 80
    return p
end

-- ------------------------------------------------------------------ was verlangt wird und was droht (echte Betraege)

local function satzGeld(key, betrag, ...) return liste(key, { geld = math.floor(betrag + 0.5) }, ...) end

local V_RT = { [2] = "hw_rl_v_2", [3] = "hw_rl_v_3", [4] = "hw_rl_v_4", [5] = "hw_rl_v_5", [6] = "hw_rl_v_6",
    [7] = "hw_rl_v_7", [9] = "hw_rl_v_9" }
local S_RT = { [3] = "hw_rl_s_3", [4] = "hw_rl_s_4", [5] = "hw_rl_s_5", [6] = "hw_rl_s_6", [7] = "hw_rl_s_7" }

-- verlangt und satz sind Text-Listen; die Betraege kommen aus RTPolicies (RT-Regeln) und unseren Einstellungen
function C.vorgaben(def, m, s, ctx)
    local index = ctx.index or 1
    local info = infoVon(def, ctx)
    local tage = math.max(1, m.tageProMonat or 1)
    if def.art == "monat" then
        local verlangt = liste(V_RT[def.index])
        if def.index == 2 or def.index == 9 then return verlangt, satzGeld("hw_rl_s_verstoss", info.finePerViolation or 0) end
        return verlangt, satzGeld(S_RT[def.index], (info.finePerViolation or 0) / tage)
    elseif def.art == "fruchtwechsel" then
        return liste("hw_rl_v_1"), liste("hw_rl_s_keinGeld")
    elseif def.art == "mist" then
        return liste("hw_rl_v_8", C.round(m.mistLagerGrenze or 5000)), satzGeld("hw_rl_s_8", info.finePerViolation or 0)
    elseif def.art == "wald" then
        return liste("hw_rl_v_10"), satzGeld("hw_rl_s_10", info.excessCutFinePerTree or 0)
    elseif def.art == "r2" then
        local p = s.R2 or {}
        local geld = C.euro(p.bussgeld or 0, index)
        return liste("hw_rl_v_r2", p.literProGabe or 160, p.gabenProHa or 1.5),
            geld > 0 and satzGeld("hw_rl_s_zweit", geld) or liste("hw_rl_s_keinGeld")
    elseif def.art == "r3" then
        local p = s.R3 or {}
        local geld = C.euro(p.bussgeld or 0, index)
        return liste("hw_rl_v_r3", p.minHa or 30, p.minArten or 3, p.maxAnteilProzent or 75, { kal = p.pruefmonat or 7 }),
            geld > 0 and satzGeld("hw_rl_s_zweit", geld) or liste("hw_rl_s_keinGeld")
    elseif def.art == "r4" then
        local p = s.R4 or {}
        return liste("hw_rl_v_r4", p.maxNacktProzent or 40, { kal = p.pruefmonat or 12 }),
            satzGeld("hw_rl_s_r4", C.euro(p.bussgeldProHa or 100, index))
    elseif def.art == "r6" then
        local p = s.R6 or {}
        return liste("hw_rl_v_r6", { kal = p.pruefmonat or 2 }, { geld = p.minPreis or 20000 }, p.schadenProzent or 50),
            liste("hw_rl_s_r6", p.bussgeldProzent or 2, { geld = C.euro(p.bussgeldMin or 250, index) },
                { geld = C.euro(p.bussgeldMax or 2500, index) }, { geld = C.euro(p.jahresDeckel or 10000, index) })
    end
end

-- kennt der Stall des Hofs das Thema? m.stall = { stroh, futter, guelle } oder nil (dann nicht raten)
function C.stallKennt(def, m)
    local st = m.stall
    if st == nil or not def.rt then return true end
    if def.index == 3 then return st.stroh == true end
    if def.index == 4 then return st.guelle == true end
    if def.index == 5 then return st.futter == true end
    if def.index == 8 then return st.stroh == true or (m.mistLiter or 0) > 0 or (m.mistProduziert6 or 0) > 0 end
    return true
end

function C.zeile(def, m, s, ctx)
    s = s or {}
    ctx = ctx or {}
    local achtungProzent = (s.R1 or {}).achtungProzent or ctx.achtungProzent or 80
    local index = ctx.index or 1
    local z = { nr = def.nr, id = def.index or 0, rt = def.rt, name = def.name, zweig = def.zweig, status = "nicht",
        droht = 0, drohtPunkte = 0, naechste = 0, schonBis = 0, hinweis = false }
    z.ausloeser = zweigAusloeser(def, s)

    if not def.rt and (ctx.aus or {})[def.baustein] then
        z.status = "aus"
        z.warum = liste("hw_rl_w_aus")
        return z
    end

    local achtung = false
    local pruefKal = def.pruef
    local ownBaustein = def.baustein

    if def.art == "fruchtwechsel" then
        local gilt = C.zweigGilt("acker", m, s)
        z.gilt = gilt
        z.warum = zweigWarum("acker", m, s, gilt)
        if gilt then
            local gesamt, schlecht = C.rtFruchtwechsel(m.felder, m.rtSkip)
            local info = infoVon(def, ctx)
            -- RedTape zaehlt nur Felder mit Erntegeschichte: "0.0 ha von 0.0 ha" sagt dem Spieler nichts (Lauf 0.3.91)
            if gesamt <= 0 then
                z.stand = liste("hw_rl_stand_fruchtwechsel_keine")
            else
                z.stand = liste("hw_rl_stand_fruchtwechsel", C.fmtHa(schlecht), C.fmtHa(gesamt))
            end
            if schlecht > 0 then
                achtung = true
                z.drohtPunkte = math.floor((info.periodicPenalty or -200) * (schlecht / gesamt))
            end
        else
            z.stand = nil
        end

    elseif def.art == "monat" then
        local gilt = C.zweigGilt(def.zweig, m, s)
        z.gilt = gilt
        z.warum = zweigWarum(def.zweig, m, s, gilt)
        if gilt then
            local info = infoVon(def, ctx)
            local zaehler = ((m.rt or {})[def.zaehler]) or 0
            local warn = ((ctx.warnungen or {})[def.index]) or 0
            local r = C.rtMonatlich(zaehler, info, def.norm, m.tageProMonat, warn)
            z.stand = liste("hw_rl_stand_monat", C.fmtHa(r.n), C.round(r.schwelle), warn, r.maxW)
            if r.n > 0 or warn > 0 or r.nahe >= achtungProzent then achtung = true end
            z.droht = r.droht
        end

    elseif def.art == "mist" then
        local gilt = C.zweigGilt("mist", m, s)
        z.gilt = gilt
        z.warum = zweigWarum("mist", m, s, gilt)
        if gilt then
            local info = infoVon(def, ctx)
            local grenze = C.rtMistGrenze(m.mistProduziert6, m.mistLagerGrenze)
            local proz = C.prozent(m.mistLiter or 0, grenze)
            z.stand = liste("hw_rl_stand_mist", C.round(m.mistLiter or 0), C.round(grenze))
            if proz >= achtungProzent then achtung = true end
            if proz > 100 then z.droht = info.finePerViolation or 5000 end
        end

    elseif def.art == "wald" then
        local gilt = C.zweigGilt("wald", m, s)
        z.gilt = gilt
        z.warum = zweigWarum("wald", m, s, gilt)
        if gilt then
            local info = infoVon(def, ctx)
            local w = m.wald or {}
            local netto = (w.gepflanzt or 0) - (w.gefaellt or 0)
            z.stand = liste("hw_rl_stand_wald", w.gepflanzt or 0, w.gefaellt or 0)
            if netto < 0 then
                achtung = true
                z.droht = (info.excessCutFinePerTree or 250) * math.abs(netto)
                z.drohtPunkte = (info.penaltyPointsPerTree or -5) * math.abs(netto)
            end
        end

    elseif def.art == "r2" then
        local p = r2Param(s)
        local gilt = (m.ackerHa or 0) >= 1
        z.gilt = gilt
        pruefKal = { p.pruefmonat or 10 }
        if not gilt then
            z.warum = liste("hw_rl_w_acker_nicht")
        else
            z.warum = zweigWarum("acker", m, s, true)
            local mess = C.r2Messen(m.ackerHa, C.r2Verbrauch(m.spray, m.monat, 12), p)
            z.stand = liste("hw_rl_stand_r2", mess.verbrauch, mess.grenze, C.round(mess.prozent))
            if mess.stufe ~= "ok" then achtung = true end
            if mess.stufe == "ueber" then
                z.drohtPunkte = -(p.punkteAbzug or 20)
                local vorher = (ctx.verstoss or {}).R2 or 0
                if vorher + 1 >= (p.bussgeldAb or 2) then z.droht = C.euro(p.bussgeld or 0, index) end
            end
        end

    elseif def.art == "r3" then
        local p = s.R3 or {}
        pruefKal = { p.pruefmonat or 7 }
        local mess = C.r3Messen(m.felder, m.monat, 12)
        local gilt, verstoss, grund = C.r3Verstoss(mess, p)
        local kurz = ctx.aufzeichnung ~= nil and ctx.aufzeichnung < 12
        z.gilt = gilt
        if grund == "gruenland" then
            z.warum = liste("hw_rl_w_r3_gruen")
        elseif not gilt then
            if mess.ackerHa >= (p.minHa or 30) * achtungProzent / 100 and mess.ackerHa > 0 then
                achtung = true
                z.warum = liste("hw_rl_w_r3_bald", C.fmtHa(mess.ackerHa), p.minHa or 30)
            else
                z.warum = liste("hw_rl_w_r3_nicht", C.fmtHa(mess.ackerHa), p.minHa or 30)
            end
        else
            z.warum = liste("hw_rl_w_r3", C.fmtHa(mess.ackerHa), p.minHa or 30)
            if kurz then
                z.stand = liste("hw_rl_stand_r3_kurz", ctx.aufzeichnung)
            else
                z.stand = liste("hw_rl_stand_r3", mess.arten, p.minArten or 3, C.round(mess.anteil * 100), p.maxAnteilProzent or 75)
            end
            if verstoss and not kurz then
                achtung = true
                z.drohtPunkte = -(p.punkteAbzug or 30)
                local vorher = (ctx.verstoss or {}).R3 or 0
                if vorher + 1 >= (p.bussgeldAb or 2) then z.droht = C.euro(p.bussgeld or 0, index) end
            end
        end

    elseif def.art == "r4" then
        local p = s.R4 or {}
        pruefKal = { p.pruefmonat or 12 }
        local gilt = (m.ackerHa or 0) >= 1
        z.gilt = gilt
        if not gilt then
            z.warum = liste("hw_rl_w_acker_nicht")
        else
            z.warum = zweigWarum("acker", m, s, true)
            local vor, pruef = p.vorwarnMonat or 9, p.pruefmonat or 12
            local kal = C.kal(m.monat)
            if kal >= vor and kal <= pruef then
                local mess = C.r4Messen(m.felder)
                z.stand = liste("hw_rl_stand_r4", C.round(mess.nacktProzent), p.maxNacktProzent or 40, C.fmtHa(mess.nacktHa))
                if mess.nacktProzent > (p.maxNacktProzent or 40) then
                    achtung = true
                    z.drohtPunkte = -(p.punkteAbzug or 20)
                    local vorher = (ctx.verstoss or {}).R4 or 0
                    if vorher + 1 >= (p.bussgeldAb or 2) then
                        z.droht = C.euro((p.bussgeldProHa or 100) * mess.nacktHa, index)
                    end
                elseif mess.nacktProzent >= (p.maxNacktProzent or 40) * achtungProzent / 100 then
                    achtung = true
                end
            else
                z.stand = liste("hw_rl_stand_r4_ruhe", p.vorwarnMonat or 9)
            end
        end

    elseif def.art == "r6" then
        local p = s.R6 or {}
        pruefKal = { p.pruefmonat or 2 }
        local st = ctx.hu or {}
        local alle = {}
        for _, v in ipairs(m.fahrzeuge or {}) do
            if (v.preis or 0) >= (p.minPreis or 20000) then alle[#alle + 1] = v end
        end
        local gilt = #alle > 0
        z.gilt = gilt
        if not gilt then
            z.warum = liste("hw_rl_w_maschinen_nicht", { geld = p.minPreis or 20000 })
        else
            z.warum = liste("hw_rl_w_maschinen", #alle, { geld = p.minPreis or 20000 })
            local kand = C.r6Kandidaten(m.fahrzeuge, st, m.monat, p)
            local schlecht = C.r6Schlecht(kand, p)
            z.stand = liste("hw_rl_stand_r6", #schlecht, #kand, p.schadenProzent or 50)
            local pruef = p.pruefmonat or 2
            local kal = C.kal(m.monat)
            local vorKal = ((pruef - 2) % 12) + 1
            local folgeKal = (pruef % 12) + 1
            local imFenster = (kal == vorKal or kal == pruef or kal == folgeKal)
            if #schlecht > 0 then
                achtung = imFenster         -- ausserhalb der Pruefzeit nur ansagen, was droht
                local summe = 0
                for _, v in ipairs(schlecht) do summe = summe + C.euro(C.r6Bussgeld(v.preis, p), index) end
                z.droht = C.bussgeldKappen(summe, nil, ctx.r6DeckelRest)
            end
        end
    end

    z.verlangt, z.satz = C.vorgaben(def, m, s, ctx)
    z.kennt = C.stallKennt(def, m)
    -- RedTapes Regeln: vor dem ersten Bussgeld kommt immer einmal nur eine Verwarnung (RL.bussgeldHaken)
    if def.rt and def.art ~= "fruchtwechsel" and def.index ~= 0 then
        z.ersteVerwarnung = not ((ctx.gewarnt or {})[def.index]) and (((ctx.warnungen or {})[def.index]) or 0) == 0
    end

    if z.gilt then
        z.status = achtung and "achtung" or "aktiv"
    else
        z.status = achtung and "achtung" or "nicht"
    end

    -- naechste Pruefung
    if def.rt and (ctx.naechsteRT or {})[def.index] ~= nil and def.takt ~= "halbjaehrlich" then
        z.naechste = ctx.naechsteRT[def.index]
    elseif pruefKal ~= nil then
        z.naechste = C.naechsterPruefMonat(m.monat, pruefKal) or 0
    elseif (ctx.naechsteRT or {})[def.index] ~= nil then
        z.naechste = ctx.naechsteRT[def.index]
    elseif def.takt == "monatlich" then
        z.naechste = m.monat + 1
    end

    -- Schonfrist (Einstieg in den Betriebszweig) und Einfuehrungsphase
    local bis = nil
    if z.gilt then
        local _, b = C.schonfrist((ctx.zweig or {})[def.zweig], def.takt, m.monat, ctx.schonMonate or (s.R1 or {}).schonMonate or 3,
            z.naechste ~= 0 and z.naechste or nil, def.nr)
        bis = b
    end
    if ownBaustein ~= nil and (ctx.intro or {})[ownBaustein] then
        local e = (ctx.introEnd or {})[ownBaustein]
        if e ~= nil and (bis == nil or e > bis) then bis = e end
    end
    if bis ~= nil then
        z.schonBis = bis
        z.hinweis = true
        z.droht = 0
        z.drohtPunkte = 0
    end
    return z
end

-- alle Zeilen eines Hofs (Reihenfolge des Katalogs)
function C.zeilen(m, s, ctx)
    local rows = {}
    for _, def in ipairs(RL.katalog) do
        rows[#rows + 1] = C.zeile(def, m, s, ctx)
    end
    return rows
end
