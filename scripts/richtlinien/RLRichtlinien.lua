-- FS25_Hofwirtschaft - Modul 1 Richtlinien (rl): Anbindung an RedTape (Wirkung) und an den Kern (Zustand, Menue).
-- Die Rechenlogik steht in RLRechnen.lua und RLStatus.lua; die Messung in RLDaten.lua.
-- Hier: Zustand und Speichern, eigene Richtlinien R2, R3, R4, R6 (registerPolicy), Schonfrist-Huelle um RedTapes
-- Originale (wrapEvaluate), Einstiegs-Hinweis, Menue-Zeilen, Marken in RedTapes Liste (Client).
-- IM SPIEL UNGETESTET: alles, was RedTape-Klassen oder Engine-Funktionen anfasst (siehe Kopf von RLDaten.lua).

local RL = HW.rl
local C = RL.calc
local D = RL.daten
RL.haken = {}

local function try(fn, ...)
    local ok, a, b = pcall(fn, ...)
    if ok then return a, b end
    return nil
end

-- ------------------------------------------------------------------ Einstellungen

RL.SETTINGS = {
    { "R1", "achtungProzent", 80, 50, 100 },
    { "R1", "schonMonate", 3, 0, 12 },
    { "R1", "rtSeiteZeigen", 0, 0, 1 },     -- 1: RedTapes eigene Seite wieder zeigen
    { "R2", "gabenProHa", 1.5, 0.5, 5 },
    { "R2", "literProGabe", 160, 10, 2000 },
    { "R2", "pruefmonat", 10, 1, 12 },
    { "R2", "punkteBelohnung", 20, 0, 100 },
    { "R2", "punkteAbzug", 20, 0, 200 },
    { "R2", "bussgeld", 0, 0, 5000 },
    { "R2", "bussgeldAb", 2, 1, 5 },
    { "R3", "minHa", 30, 1, 500 },
    { "R3", "minArten", 3, 1, 10 },
    { "R3", "maxAnteilProzent", 75, 30, 100 },
    { "R3", "pruefmonat", 7, 1, 12 },
    { "R3", "punkteBelohnung", 50, 0, 100 },
    { "R3", "punkteAbzug", 30, 0, 200 },
    { "R3", "bussgeld", 2000, 0, 5000 },
    { "R3", "bussgeldAb", 2, 1, 5 },
    { "R4", "maxNacktProzent", 40, 0, 100 },
    { "R4", "vorwarnMonat", 9, 1, 12 },
    { "R4", "pruefmonat", 12, 1, 12 },
    { "R4", "punkteBelohnung", 20, 0, 100 },
    { "R4", "punkteAbzug", 20, 0, 200 },
    { "R4", "bussgeldProHa", 100, 0, 2000 },
    { "R4", "bussgeldAb", 2, 1, 5 },
    { "R6", "schadenProzent", 50, 10, 100 },
    { "R6", "minPreis", 20000, 0, 1000000 },
    { "R6", "pruefmonat", 2, 1, 12 },
    { "R6", "bussgeldProzent", 2, 0.1, 10 },
    { "R6", "bussgeldMin", 250, 0, 10000 },
    { "R6", "bussgeldMax", 2500, 0, 20000 },
    { "R6", "jahresDeckel", 10000, 0, 100000 },
    { "R6", "huFreiMonate", 2, 0, 12 },
    { "R6", "punkteBelohnung", 50, 0, 100 },
}

-- Einstellungen als Tabelle s.R2.gabenProHa usw. (Server und Client: der Client bekommt die Werte vom Server)
function RL.einstellungen()
    local s = {}
    for _, e in ipairs(RL.SETTINGS) do
        s[e[1]] = s[e[1]] or {}
        s[e[1]][e[2]] = HW.settings.get(e[1], e[2]) or e[3]
    end
    return s
end

-- ------------------------------------------------------------------ Zustand (Server)

local function neuerZustand()
    return { bekannt = {}, zweig = {}, verstoss = {}, hu = {}, bussgeld = {}, gewarnt = {}, notiz = {}, pushZaehler = 0, online = {}, minuten = 0 }
end

RL.state = neuerZustand()
RL.client = {}     -- Client: farmId -> { rows = { [id] = Zeile }, monat }
RL.huHinweise = {} -- nur Tests: letzte Hinweise

local function tab(t, key)
    if t[key] == nil then t[key] = {} end
    return t[key]
end

function RL.huZustand(farmId)
    local st = tab(RL.state.hu, farmId)
    st.warn = st.warn or {}
    st.huFrei = st.huFrei or {}
    st.bestanden = st.bestanden or {}
    return st
end

-- ------------------------------------------------------------------ Anwesenheit (Bussgeld-Schonung)
-- Bussgelder gibt es nur, wenn in den letzten zwei Echttagen ein Mitglied des Hofs online war.

RL.ANWESEND_TAGE = 2
RL.ANWESEND_MINUTEN = 2880      -- Ersatz ohne Kalender: Minuten Server-Laufzeit

-- Tagesnummer des echten Kalenders (nil, wenn das Spiel kein getDate anbietet)
function RL.heute()
    local ok, s = pcall(function() return getDate("%Y/%m/%d") end)
    if not ok or type(s) ~= "string" then return nil end
    local y, m, d = string.match(s, "^(%d+)/(%d+)/(%d+)")
    if y == nil then return nil end
    y, m, d = tonumber(y), tonumber(m), tonumber(d)
    if m <= 2 then y = y - 1 end
    local era = math.floor(y / 400)
    local yoe = y - era * 400
    local tag = math.floor((153 * ((m + 9) % 12) + 2) / 5) + d - 1
    return era * 146097 + yoe * 365 + math.floor(yoe / 4) - math.floor(yoe / 100) + tag
end

local function gerade(farmId)
    if HW.net ~= nil then
        for _, f in ipairs(HW.net.connectedFarms()) do
            if f == farmId then return true end
        end
    end
    local n = 0
    pcall(function() n = #g_farmManager:getFarmById(farmId).activeUsers end)
    return n > 0
end

-- Server: wer gerade da ist, wird gemerkt
function RL.anwesenheitMerken()
    for _, farmId in ipairs(D.hoefe()) do
        if gerade(farmId) then RL.state.online[farmId] = { tag = RL.heute(), minute = RL.state.minuten } end
    end
end

function RL.anwesend(farmId)
    if gerade(farmId) then return true end
    local z = RL.state.online[farmId]
    if z == nil then return false end
    local heute = RL.heute()
    if heute ~= nil and z.tag ~= nil then return heute - z.tag <= RL.ANWESEND_TAGE end
    return RL.state.minuten - (z.minute or 0) <= RL.ANWESEND_MINUTEN
end

-- ------------------------------------------------------------------ Wirkung auf RedTape (Punkte, Verwarnung, Bussgeld)

local X = {}
RL.fx = X

local function rtSystem()
    local rt = HW.access.rt()
    return rt ~= nil and rt.PolicySystem or nil
end

local function policyName(policy)
    local n = nil
    if policy ~= nil and policy.getName ~= nil then n = try(policy.getName, policy) end
    return n or "Hofwirtschaft"
end

function X.punkte(farmId, punkte, policy)
    if punkte == 0 then return false end
    local ev = HW.access.env(HW.access.RT, "RTPolicyPointsEvent")
    if ev == nil or g_client == nil then return false end
    g_client:getServerConnection():sendEvent(ev.new(farmId, punkte, policyName(policy)))
    return true
end

-- Verwarnung ohne Bussgeld (RedTape zaehlt sie mit und zeigt sie in der Liste)
function X.warnen(farmId, policyInfo, policy)
    local ps = rtSystem()
    if ps == nil then return false end
    ps:WarnAndFine(policyInfo, policy, farmId, 0, false)
    return true
end

-- Bussgeld sofort (ohne weitere Verwarnung)
function X.bussgeld(farmId, betrag, policyInfo, policy)
    local ps = rtSystem()
    if ps == nil or betrag <= 0 then return false end
    ps:WarnAndFine(policyInfo, policy, farmId, betrag, true)
    return true
end

function X.loeschen(farmId, policy)
    local ev = HW.access.env(HW.access.RT, "RTPolicyClearWarningsEvent")
    if ev == nil or g_client == nil or policy == nil then return false end
    g_client:getServerConnection():sendEvent(ev.new(farmId, policy.policyIndex))
    return true
end

-- Bussgeld-Buchfuehrung dieses Moduls (Jahresdeckel). HW.money.book kennt RedTapes Bussgelder nicht (KERN-WUNSCH.md).
function RL.bussgeldRest(farmId)
    local jahr = HW.yearOf()
    local used = ((RL.state.bussgeld[farmId] or {})[jahr] or {}).gesamt or 0
    local eigen = math.max(0, (HW.settings.get("core", "bussgeldJahrMax") or 25000) - used)
    -- gemeinsamer Jahresdeckel ueber alle Module (Kern, Vertrag v3)
    return math.min(eigen, HW.money.fineRest(farmId))
end

function RL.r6Rest(farmId, s)
    local jahr = HW.yearOf()
    local used = ((RL.state.bussgeld[farmId] or {})[jahr] or {}).r6 or 0
    local deckel = C.euro(s.R6.jahresDeckel, HW.index())
    return math.max(0, math.min(RL.bussgeldRest(farmId), deckel - used))
end

local function bussgeldBuchen(farmId, betrag, art)
    local jahr = HW.yearOf()
    local t = tab(tab(RL.state.bussgeld, farmId), jahr)
    t.gesamt = (t.gesamt or 0) + betrag
    if art == "r6" then t.r6 = (t.r6 or 0) + betrag end
    HW.money.fineBooked(farmId, betrag)      -- zaehlt im gemeinsamen Jahresdeckel mit
end

-- ------------------------------------------------------------------ Meldungen

local function namenListe(namen, max)
    max = max or 3
    local teil = {}
    for i = 1, math.min(#namen, max) do teil[#teil + 1] = tostring(namen[i]) end
    local text = table.concat(teil, ", ")
    if #namen > max then text = text .. " " .. RL.t("hw_rl_und_weitere", #namen - max) end
    return text
end

-- dasselbe als Meldungs-Argument: der Client uebersetzt "und %s weitere" in seiner Sprache
local function namenArg(namen, max)
    max = max or 3
    if #namen <= max then return namenListe(namen, max) end
    local teil = {}
    for i = 1, max do teil[#teil + 1] = tostring(namen[i]) end
    return { key = "hw_rl_liste_mehr", table.concat(teil, ", "), #namen - max }
end

local function melden(farmId, stufe, key, ...)
    if HW.state() ~= "normal" then return end
    HW.notify(farmId, stufe, key, ...)
end

-- Einstieg in einen Betriebszweig: Hinweis mit Monat
-- Bis 1.3.1 hiess die Meldung hw_rl_n_einstieg_* (mit Nummern). Diese Texte bleiben: gespeicherte Hinweise laufender
-- Spielstaende zeigen auf sie, mit ihren alten Werten.
RL.ALTE_MELDUNGEN = { "hw_rl_n_einstieg_tiere", "hw_rl_n_einstieg_mist", "hw_rl_n_einstieg_acker", "hw_rl_n_einstieg_wald",
    "hw_rl_n_einstieg_maschinen" }
local EINSTIEG_KEY = { tiere = "hw_rl_n_thema_tiere", mist = "hw_rl_n_thema_mist", acker = "hw_rl_n_thema_acker",
    wald = "hw_rl_n_thema_wald", maschinen = "hw_rl_n_thema_maschinen" }

-- statt Nummern hoechstens drei Stichworte in Alltagssprache (Stelle = Nummer der Richtlinie); der Rest steht unter "Mein Hof"
local STICHWORT = { "hw_rl_stich_1", "hw_rl_stich_2", "hw_rl_stich_3", "hw_rl_stich_4", "hw_rl_stich_5",
    "hw_rl_stich_6", "hw_rl_stich_7", "hw_rl_stich_8", "hw_rl_stich_9", "hw_rl_stich_10",
    "hw_rl_stich_11", "hw_rl_stich_12", "hw_rl_stich_13", "hw_rl_stich_14" }
local STICH_LISTE = { "hw_rl_stich_liste_1", "hw_rl_stich_liste_2", "hw_rl_stich_liste_3" }
local function stichworte(nrs)
    local n = math.min(#nrs, #STICH_LISTE)
    local teile = { key = STICH_LISTE[n] }
    for i = 1, n do teile[i] = STICHWORT[nrs[i]] end
    return teile
end

function RL.einstiegMelden(farmId, zweig, eintrag)
    local s = RL.einstellungen()
    if not HW.settings.isOn("R1") then return end
    local nrs = C.zweigRichtlinien(zweig)
    local bis = eintrag.seit + (s.R1.schonMonate or 3)
    HW.log("rl", string.format("Hof %s steigt in Zweig '%s' ein: Richtlinien %s, Schonfrist bis Monat %d", tostring(farmId), zweig,
        table.concat(nrs, ","), bis))
    melden(farmId, "still", EINSTIEG_KEY[zweig], stichworte(nrs), { monat = bis })
end

-- ------------------------------------------------------------------ Betriebszweige nachfuehren (Server)

-- m = Messung (mindestens tiere, mist, ackerHa, wald, fahrzeuge). Liefert true, wenn sich ein Zweig geaendert hat.
function RL.zweigeAktualisieren(farmId, m, s)
    s = s or RL.einstellungen()
    local st = RL.state
    local erstmals = not st.bekannt[farmId]
    local tabelle = tab(st.zweig, farmId)
    local geaendert = false
    for _, zweig in ipairs(C.ZWEIGE) do
      -- ein Zweig, dessen Daten nicht gemessen wurden (Fahrzeuge ausgelassen), wird nicht angefasst
      if not (zweig == "maschinen" and m.fahrzeugeGemessen == false) then
        local gilt = C.zweigGilt(zweig, m, s)
        local alt = tabelle[zweig]
        local neu, ereignis = C.zweigAktualisieren(alt, gilt, m.monat, erstmals)
        if (alt == nil) ~= (neu == nil) or (alt ~= nil and neu ~= nil and (alt.leerSeit ~= neu.leerSeit or alt.seit ~= neu.seit)) then
            geaendert = true
        end
        tabelle[zweig] = neu
        if ereignis == "einstieg" then RL.einstiegMelden(farmId, zweig, neu) end
      end
    end
    st.bekannt[farmId] = true
    return geaendert
end

-- ------------------------------------------------------------------ Zeilen fuer R1 (Menue und RedTape-Liste)

function RL.kontext(farmId, m, s)
    local st = RL.state
    local ctx = {
        zweig = tab(st.zweig, farmId), aus = {}, intro = {}, introEnd = {}, index = HW.index(),
        gewarnt = st.gewarnt[farmId], verstoss = tab(st.verstoss, farmId), info = D.rtInfos(), naechsteRT = m.naechste, warnungen = m.warnungen,
        hu = RL.huZustand(farmId), schonMonate = s.R1.schonMonate, r6DeckelRest = RL.r6Rest(farmId, s),
        aufzeichnung = RL.aufzeichnung(),
    }
    for _, b in ipairs({ "R2", "R3", "R4", "R6" }) do
        ctx.aus[b] = not HW.settings.isOn(b)
        ctx.intro[b] = HW.intro(b)
        ctx.introEnd[b] = HW.settings.introEnd(b)
    end
    return ctx
end

-- alle Zeilen eines Hofs (Server)
function RL.zeilenFuer(farmId)
    if not HW.settings.isOn("R1") then return {} end
    local s = RL.einstellungen()
    local kal = C.kal(HW.month())
    local winter = kal >= (s.R4.vorwarnMonat or 9) and kal <= (s.R4.pruefmonat or 12)
    local m = D.messung(farmId, { winter = winter })
    local rows = C.zeilen(m, s, RL.kontext(farmId, m, s))
    if rows[1] ~= nil then rows[1].amtStand = RL.amtStandKey(m.stufe) end
    return rows, m
end

function RL.pushHof(farmId)
    if HW.net == nil or not HW.isServer() then return end
    pcall(HW.net.setState, "rl", farmId)
    if HW.menu ~= nil then pcall(HW.menu.push, farmId) end
end

function RL.pushAlle()
    for _, farmId in ipairs(D.hoefe()) do RL.pushHof(farmId) end
end

-- Winterbedeckung und Hauptuntersuchung: wird beim naechsten Monatswechsel geprueft und wuerde jetzt etwas kosten
local OFFEN = {
    hw_rl_due_r4 = { name = "hw_rl_r4_name", text = "hw_rl_offen_r4", folge = "hw_rl_offen_r4_folge" },
    hw_rl_due_r6 = { name = "hw_rl_r6_name", text = "hw_rl_offen_r6", folge = "hw_rl_offen_r6_folge" },
}
function RL.offenMarkieren(farmId, rows, jetzt)
    local zeilen = nil
    for _, row in ipairs(rows) do
        for key, o in pairs(OFFEN) do
            if row.monat == jetzt + 1 and row.text == RL.t(key) then
                zeilen = zeilen or RL.zeilenFuer(farmId)
                for _, z in ipairs(zeilen) do
                    if z.name == o.name and z.status == "achtung" and not z.hinweis
                        and ((z.droht or 0) > 0 or (z.drohtPunkte or 0) < 0) then
                        row.offen = { bis = jetzt, text = o.text, folge = o.folge, ort = "hw_core_offen_ort_hof" }
                    end
                end
            end
        end
    end
end

-- ------------------------------------------------------------------ Berichte (Zeilen der RedTape-Berichtstabelle)

local function bericht(a, b, c) return { cell1 = tostring(a or ""), cell2 = tostring(b or ""), cell3 = tostring(c or "") } end

local function punkteZeile(punkte) return bericht(RL.t("hw_rl_rep_punkte"), punkte) end

local function hinweisZeile(text) return bericht(RL.t("hw_rl_rep_hinweis"), text) end

-- Schonfrist/Einfuehrung: nur Hinweis, nichts wird abgezogen
local function inHinweisModus(farmId, def, baustein, istPruef, monat, s)
    local eintrag = tab(RL.state.zweig, farmId)[def.zweig]
    if C.hinweisVerbrauchen(eintrag, def.takt, istPruef, monat, s.R1.schonMonate, def.nr) then return true, "schon" end
    if baustein ~= nil and HW.intro(baustein) then return true, "intro" end
    return false
end

local function hinweisText(grund, baustein)
    if grund == "intro" then
        return RL.t("hw_rl_rep_intro", RL.monatsName(HW.monthOfYear(HW.settings.introEnd(baustein))))
    end
    return RL.t("hw_rl_rep_schon")
end

-- Urteil anwenden (R2, R3, R4): Punkte, Verwarnung oder Bussgeld, Meldung, Zaehler der Verstossjahre
local function urteilAnwenden(farmId, baustein, u, verstoss, policyInfo, policy, report)
    local st = tab(RL.state.verstoss, farmId)
    if u.hinweis then
        return
    end
    st[baustein] = u.verstoesse
    X.punkte(farmId, u.punkte, policy)
    report[#report + 1] = punkteZeile(u.punkte)
    if not verstoss then
        X.loeschen(farmId, policy)
        return
    end
    local betrag = 0
    if (u.bussgeld or 0) > 0 then
        betrag = C.bussgeldKappen(C.euro(u.bussgeld, HW.index()), HW.settings.get("core", "bussgeldMax"), RL.bussgeldRest(farmId))
    end
    local name = "hw_rl_" .. string.lower(baustein) .. "_name"
    if betrag > 0 and not RL.anwesend(farmId) then
        X.warnen(farmId, policyInfo, policy)
        report[#report + 1] = bericht(RL.t("hw_rl_rep_verwarnung"), RL.t("hw_rl_rep_geschont"))
        melden(farmId, "sammel", "hw_rl_n_geschont", name)
    elseif betrag > 0 then
        X.bussgeld(farmId, betrag, policyInfo, policy)
        bussgeldBuchen(farmId, betrag, baustein)
        report[#report + 1] = bericht(RL.t("hw_rl_rep_bussgeld"), HW.money.text(betrag))
        melden(farmId, "sammel", "hw_rl_n_bussgeld", name, { geld = betrag })
    else
        X.warnen(farmId, policyInfo, policy)
        report[#report + 1] = bericht(RL.t("hw_rl_rep_verwarnung"), RL.t("hw_rl_rep_verwarnung_text"))
        melden(farmId, "sammel", "hw_rl_n_verwarnung", name)
    end
end

-- ------------------------------------------------------------------ R2 Duengeobergrenze

function RL.evaluateR2(policyInfo, policy, farmId, tier)
    local s = RL.einstellungen()
    local p = s.R2
    p.achtungProzent = s.R1.achtungProzent
    local m = D.messung(farmId, { fahrzeuge = false })
    RL.zweigeAktualisieren(farmId, m, s)
    local report = {}
    if m.ackerHa < 1 then
        report[1] = bericht(RL.t("hw_rl_rep_keine_aecker"))
        return report
    end
    local kal = C.kal(m.monat)
    local istPruef = kal == p.pruefmonat
    local bis = istPruef and (m.monat - 1) or m.monat
    local mess = C.r2Messen(m.ackerHa, C.r2Verbrauch(m.spray, bis, 12), p)
    report[#report + 1] = bericht(RL.t("hw_rl_rep_r2_verbrauch"), RL.zahlText(mess.verbrauch) .. " l")
    report[#report + 1] = bericht(RL.t("hw_rl_rep_r2_grenze"), RL.zahlText(mess.grenze) .. " l", string.format("%d %%", C.round(mess.prozent)))
    if not istPruef then
        if mess.stufe ~= "ok" then melden(farmId, "still", "hw_rl_n_r2_achtung", C.round(mess.prozent)) end
        return report
    end
    local def = RL.katalogNachNr[11]
    local hinweis, grund = inHinweisModus(farmId, def, "R2", true, m.monat, s)
    if hinweis then
        report[#report + 1] = hinweisZeile(hinweisText(grund, "R2"))
        report[#report + 1] = punkteZeile(0)
        return report
    end
    local u = C.urteil(mess.stufe == "ueber", { intro = false, vorher = tab(RL.state.verstoss, farmId).R2 or 0,
        belohnung = p.punkteBelohnung, abzug = p.punkteAbzug, bussgeld = p.bussgeld, bussgeldAb = p.bussgeldAb })
    urteilAnwenden(farmId, "R2", u, mess.stufe == "ueber", policyInfo, policy, report)
    return report
end

-- ------------------------------------------------------------------ R3 Fruchtvielfalt

-- Monate, die RedTapes Frucht-Aufzeichnung zurueckreicht (nil, wenn RedTape das nicht sagt)
function RL.aufzeichnung()
    local rtClass = HW.access.env(HW.access.RT, "RedTape")
    if type(rtClass) ~= "table" or type(rtClass.getElapsedMonths) ~= "function" then return nil end
    local ok, n = pcall(rtClass.getElapsedMonths)
    if ok and type(n) == "number" then return math.max(0, n) end
    return nil
end

function RL.evaluateR3(policyInfo, policy, farmId, tier)
    local s = RL.einstellungen()
    local p = s.R3
    local m = D.messung(farmId, { fahrzeuge = false })
    RL.zweigeAktualisieren(farmId, m, s)
    local report = {}
    local mess = C.r3Messen(m.felder, m.monat, 12)
    local gilt, verstoss, grund = C.r3Verstoss(mess, p)
    report[#report + 1] = bericht(RL.t("hw_rl_rep_r3_flaeche"), RL.t("hw_rl_rep_ha", C.fmtHa(mess.ackerHa)))
    if mess.gruenHa > 0 then
        report[#report + 1] = bericht(RL.t("hw_rl_rep_r3_gruen"), RL.t("hw_rl_rep_ha", C.fmtHa(mess.gruenHa)))
    end
    report[#report + 1] = bericht(RL.t("hw_rl_rep_r3_arten"), mess.arten .. " / " .. p.minArten)
    report[#report + 1] = bericht(RL.t("hw_rl_rep_r3_anteil"), C.round(mess.anteil * 100) .. " % / " .. p.maxAnteilProzent .. " %",
        mess.groesste or "")
    if C.kal(m.monat) ~= p.pruefmonat then return report end
    if not gilt then
        report[#report + 1] = hinweisZeile(grund == "gruenland" and RL.t("hw_rl_w_r3_gruen") or RL.t("hw_rl_rep_r3_klein", p.minHa))
        return report
    end
    -- erst mit einem vollen Jahr Aufzeichnung urteilen
    local monate = RL.aufzeichnung()
    if monate ~= nil and monate < 12 then
        report[#report + 1] = hinweisZeile(RL.t("hw_rl_rep_r3_kurz", monate))
        report[#report + 1] = punkteZeile(0)
        return report
    end
    local def = RL.katalogNachNr[12]
    local hinweis, g = inHinweisModus(farmId, def, "R3", true, m.monat, s)
    if hinweis then
        report[#report + 1] = hinweisZeile(hinweisText(g, "R3"))
        report[#report + 1] = punkteZeile(0)
        return report
    end
    local u = C.urteil(verstoss, { intro = false, vorher = tab(RL.state.verstoss, farmId).R3 or 0, belohnung = p.punkteBelohnung,
        abzug = p.punkteAbzug, bussgeld = p.bussgeld, bussgeldAb = p.bussgeldAb })
    urteilAnwenden(farmId, "R3", u, verstoss, policyInfo, policy, report)
    return report
end

-- ------------------------------------------------------------------ R4 Winterbedeckung

local function nackteFelderText(nackt)
    local nrs = {}
    for _, f in ipairs(nackt) do nrs[#nrs + 1] = tostring(f.nr) end
    return namenListe(nrs, 4)
end

function RL.evaluateR4(policyInfo, policy, farmId, tier)
    local s = RL.einstellungen()
    local p = s.R4
    local m = D.messung(farmId, { winter = true, fahrzeuge = false })
    RL.zweigeAktualisieren(farmId, m, s)
    local report = {}
    if m.ackerHa < 1 then
        report[1] = bericht(RL.t("hw_rl_rep_keine_aecker"))
        return report
    end
    local kal = C.kal(m.monat)
    local vor, pruef = p.vorwarnMonat, p.pruefmonat
    if kal < vor or kal > pruef then return report end
    local mess = C.r4Messen(m.felder)
    local ueber = mess.nacktProzent > p.maxNacktProzent
    report[#report + 1] = bericht(RL.t("hw_rl_rep_r4_nackt"), C.round(mess.nacktProzent) .. " % / " .. p.maxNacktProzent .. " %",
        RL.t("hw_rl_rep_ha", C.fmtHa(mess.nacktHa)))
    for i, f in ipairs(mess.nackt) do
        if i > 8 then break end
        report[#report + 1] = bericht(RL.t("hw_rl_rep_feld", f.nr), RL.t("hw_rl_rep_ha", C.fmtHa(f.ha)), RL.t("hw_rl_rep_nackt"))
    end
    if kal < pruef then
        -- Vorwarnung im Vorwarnmonat und einen Monat vor der Pruefung
        if ueber and (kal == vor or kal == pruef - 1) then
            local nrs = {}
            for _, f in ipairs(mess.nackt) do nrs[#nrs + 1] = tostring(f.nr) end
            melden(farmId, "sammel", "hw_rl_n_r4_vor", HW.anzahl(#mess.nackt, "hw_rl_n_feld_1", "hw_rl_n_felder"),
                { monat = m.monat + (pruef - kal) }, namenArg(nrs, 4))
        end
        return report
    end
    local def = RL.katalogNachNr[13]
    local hinweis, g = inHinweisModus(farmId, def, "R4", true, m.monat, s)
    if hinweis then
        report[#report + 1] = hinweisZeile(hinweisText(g, "R4"))
        report[#report + 1] = punkteZeile(0)
        return report
    end
    local u = C.urteil(ueber, { intro = false, vorher = tab(RL.state.verstoss, farmId).R4 or 0, belohnung = p.punkteBelohnung,
        abzug = p.punkteAbzug, bussgeld = (p.bussgeldProHa or 0) * mess.nacktHa, bussgeldAb = p.bussgeldAb })
    urteilAnwenden(farmId, "R4", u, ueber, policyInfo, policy, report)
    if ueber then
        report[#report + 1] = bericht(RL.t("hw_rl_rep_r4_felder"), nackteFelderText(mess.nackt))
    end
    return report
end

-- ------------------------------------------------------------------ R6 Maschinen-Hauptuntersuchung

local function fahrzeugNamen(liste)
    local namen = {}
    for _, v in ipairs(liste) do namen[#namen + 1] = tostring(v.name) end
    return namenListe(namen, 3)
end

local function fahrzeugArg(liste)
    local namen = {}
    for _, v in ipairs(liste) do namen[#namen + 1] = tostring(v.name) end
    return namenArg(namen, 3)
end

local function maschinen(n) return HW.anzahl(n, "hw_rl_n_maschine_1", "hw_rl_n_maschinen") end

function RL.evaluateR6(policyInfo, policy, farmId, tier)
    local s = RL.einstellungen()
    local p6 = s.R6
    local m = D.messung(farmId, {})
    RL.zweigeAktualisieren(farmId, m, s)
    local report = {}
    local st = RL.huZustand(farmId)
    local kal = C.kal(m.monat)
    local pruef = p6.pruefmonat
    local folgeKal = (pruef % 12) + 1
    local lauf = {
        schadenProzent = p6.schadenProzent, minPreis = p6.minPreis, pruefmonat = pruef, bussgeldProzent = p6.bussgeldProzent,
        bussgeldMin = p6.bussgeldMin, bussgeldMax = p6.bussgeldMax, belohnung = p6.punkteBelohnung, index = HW.index(),
        einzelMax = HW.settings.get("core", "bussgeldMax"), deckelRest = RL.r6Rest(farmId, s),
        schonen = not RL.anwesend(farmId),
    }
    local kand = C.r6Kandidaten(m.fahrzeuge, st, m.monat, lauf)
    local schlecht = C.r6Schlecht(kand, lauf)
    report[#report + 1] = bericht(RL.t("hw_rl_rep_r6_fahrzeuge"), #kand, RL.t("hw_rl_rep_r6_ueber", p6.schadenProzent, #schlecht))
    for i, v in ipairs(schlecht) do
        if i > 6 then break end
        report[#report + 1] = bericht(v.name, C.round(v.schaden * 100) .. " %", v.reparatur ~= nil and HW.money.text(C.round(v.reparatur)) or "")
    end
    if #kand == 0 then return report end

    local def = RL.katalogNachNr[14]
    local hinweisModus, grund = false, nil
    if kal == pruef or kal == folgeKal then
        hinweisModus, grund = inHinweisModus(farmId, def, "R6", kal == pruef, m.monat, s)
        if not hinweisModus and kal == folgeKal and HW.intro("R6") then hinweisModus, grund = true, "intro" end
    end
    if hinweisModus then
        report[#report + 1] = hinweisZeile(hinweisText(grund, "R6"))
        report[#report + 1] = punkteZeile(0)
        return report
    end

    local res = C.r6Lauf(m.fahrzeuge, st, m.monat, lauf)
    if #res.vorwarnung > 0 then
        melden(farmId, "sammel", "hw_rl_n_r6_vor", maschinen(#res.vorwarnung), { monat = m.monat + 1 }, fahrzeugArg(res.vorwarnung))
    end
    if #res.verwarnt > 0 then
        X.warnen(farmId, policyInfo, policy)
        report[#report + 1] = bericht(RL.t("hw_rl_rep_verwarnung"), RL.t("hw_rl_rep_r6_verwarnt", #res.verwarnt), fahrzeugNamen(res.verwarnt))
        melden(farmId, "sammel", "hw_rl_n_r6_verwarnt", maschinen(#res.verwarnt), fahrzeugArg(res.verwarnt))
    end
    if (res.geschont or 0) > 0 then
        report[#report + 1] = bericht(RL.t("hw_rl_rep_verwarnung"), RL.t("hw_rl_rep_geschont"))
        melden(farmId, "sammel", "hw_rl_n_geschont", "hw_rl_r6_name")
    end
    if #res.gebuesst > 0 then
        local namen = {}
        for _, g in ipairs(res.gebuesst) do namen[#namen + 1] = g end
        local stuecke = C.bussgeldStuecke(res.summe, lauf.einzelMax)
        for _, betrag in ipairs(stuecke) do X.bussgeld(farmId, betrag, policyInfo, policy) end
        if res.summe > 0 then
            bussgeldBuchen(farmId, res.summe, "r6")
            report[#report + 1] = bericht(RL.t("hw_rl_rep_bussgeld"), HW.money.text(res.summe), HW.anzahlText(#res.gebuesst, "hw_rl_n_maschine_1", "hw_rl_n_maschinen"))
            melden(farmId, "sammel", "hw_rl_n_r6_bussgeld", maschinen(#res.gebuesst), { geld = res.summe })
        else
            report[#report + 1] = hinweisZeile(RL.t("hw_rl_rep_r6_deckel"))
        end
    end
    if res.punkte ~= 0 then
        X.punkte(farmId, res.punkte, policy)
        X.loeschen(farmId, policy)
        report[#report + 1] = punkteZeile(res.punkte)
        report[#report + 1] = bericht(RL.t("hw_rl_rep_r6_bestanden"), RL.t("hw_rl_rep_r6_bestanden_text"))
    end
    return report
end

-- ------------------------------------------------------------------ Huelle um RedTapes Originale (Schonfrist)

local function huelle(def)
    return function(orig, policyInfo, policy, farmId, tier)
        if not HW.isServer() or HW.state() ~= "normal" or not HW.settings.isOn("R1") then
            return orig(policyInfo, policy, farmId, tier)
        end
        local s = RL.einstellungen()
        local monat = HW.month()
        local ok, hinweis = pcall(function()
            local m = D.messung(farmId, { fahrzeuge = false })
            RL.zweigeAktualisieren(farmId, m, s)
            local kal = C.kal(monat)
            local istPruef = def.pruef == nil or C.enthalten(def.pruef, kal)
            local eintrag = tab(RL.state.zweig, farmId)[def.zweig]
            return C.hinweisVerbrauchen(eintrag, def.takt, istPruef, monat, s.R1.schonMonate, def.nr)
        end)
        if ok and hinweis then
            return { bericht(RL.t("hw_rl_rep_hinweis"), RL.t("hw_rl_rep_schon_rt")) }
        end
        return orig(policyInfo, policy, farmId, tier)
    end
end

function RL.huellenSetzen()
    if RL.huellenFertig then return true end
    local alle = true
    for idx = 1, 10 do
        local def = RL.katalogNachIndex[idx]
        if RL.huellen == nil then RL.huellen = {} end
        if not RL.huellen[idx] then
            local ok = HW.rt.wrapEvaluate(idx, "rl", huelle(def))
            if ok then RL.huellen[idx] = true else alle = false end
        end
    end
    RL.huellenFertig = alle
    return alle
end

-- ------------------------------------------------------------------ Haken: Schonung, ruhige Meldungen, Kauf, neuer Hof

-- RedTapes eigene Richtlinien buessen ueber dieselbe Funktion:
--  * abwesende Hoefe bekommen nur die Verwarnung
--  * vor dem ersten Bussgeld kommt immer eine Verwarnung (auch bei Mist, Wald und "zu viele Verstoesse"),
--    gemerkt je Hof und Regel im Spielstand (RL.state.gewarnt). Danach gilt das Bussgeld unveraendert.
-- Unsere eigenen Regeln (ab 1000) warnen selbst zuerst und bleiben unberuehrt.
local function ersteRtRegel(farmId, policy)
    local idx = type(policy) == "table" and policy.policyIndex or nil
    if type(idx) ~= "number" or idx < 1 or idx > 10 then return nil end
    if not HW.vehicles.isRealFarm(farmId) then return nil end
    return idx
end

local function gewarntMerken(farmId, idx)
    if idx ~= nil then tab(RL.state.gewarnt, farmId)[idx] = true end
end

function RL.bussgeldHaken()
    if RL.haken.bussgeld then return true end
    local cls = HW.access.env(HW.access.RT, "RTPolicySystem")
    if type(cls) ~= "table" then return false end
    RL.haken.bussgeld = HW.hooks.wrap(cls, "WarnAndFine", "rl", function(orig, self, policyInfo, policy, farmId, fineIfDue, skipWarning)
        if not (HW.isServer() and HW.state() == "normal" and HW.vehicles.isRealFarm(farmId)) then
            return orig(self, policyInfo, policy, farmId, fineIfDue, skipWarning)
        end
        local betrag = math.abs(fineIfDue or 0)
        local idx = ersteRtRegel(farmId, policy)
        if betrag > 0 and not RL.anwesend(farmId) then
            melden(farmId, "sammel", "hw_rl_n_geschont", policyName(policy))
            gewarntMerken(farmId, idx)
            return orig(self, policyInfo, policy, farmId, 0, false)
        end
        if idx ~= nil then
            local ok, erstes = pcall(function()
                local zahl = policy:getWarningCount(farmId) or 0
                return betrag > 0 and zahl == 0 and not tab(RL.state.gewarnt, farmId)[idx]
                    and (skipWarning == true or zahl + 1 > (policyInfo.maxWarnings or 1))
            end)
            if not ok then erstes = false end
            if erstes or not skipWarning then gewarntMerken(farmId, idx) end
            if erstes then return orig(self, policyInfo, policy, farmId, 0, false) end
        end
        return orig(self, policyInfo, policy, farmId, fineIfDue, skipWarning)
    end, { label = "RTPolicySystem.WarnAndFine" }) == true
    return RL.haken.bussgeld
end

-- RedTape blendet jedes neue Programm und jede neue Richtlinie gross ein. Die Zeile bleibt im Ereignisprotokoll,
-- nur die Einblendung entfaellt.
RL.LEISE = { "POLICY_ACTIVATED", "SCHEME_ACTIVATED", "SCHEME_EXPIRED" }

function RL.ruheHaken()
    if RL.haken.ruhe then return true end
    local cls = HW.access.env(HW.access.RT, "RTEventLog")
    local item = HW.access.env(HW.access.RT, "RTEventLogItem")
    if type(cls) ~= "table" or type(item) ~= "table" or type(item.EVENT_TYPE) ~= "table" then return false end
    local leise = {}
    for _, name in ipairs(RL.LEISE) do
        if item.EVENT_TYPE[name] ~= nil then leise[item.EVENT_TYPE[name]] = true end
    end
    RL.haken.ruhe = HW.hooks.wrap(cls, "addEvent", "rl", function(orig, self, farmId, eventType, detail, sendNotification)
        if leise[eventType] then sendNotification = false end
        return orig(self, farmId, eventType, detail, sendNotification)
    end, { label = "RTEventLog.addEvent" }) == true
    return RL.haken.ruhe
end

-- gekaufte Maschinen sind zwei Monate HU-frei (auch gebraucht gekaufte mit Schaden)
function RL.kaufHaken()
    if RL.haken.kauf then return true end
    RL.haken.kauf = HW.vehicles.onBought(function(farmId, vehicle)
        if not HW.isModuleOn("rl") or type(vehicle) ~= "table" or vehicle.uniqueId == nil then return end
        RL.huFrei(farmId, vehicle.uniqueId)
    end) == true
    return RL.haken.kauf
end

-- ein neu gegruendeter Hof gilt sofort als gesehen: was er danach anschafft, ist ein Einstieg mit Schonfrist
function RL.hofHaken()
    if RL.haken.hof then return true end
    if type(FarmManager) ~= "table" or type(FarmManager.createFarm) ~= "function" then return false end
    RL.haken.hof = HW.hooks.wrap(FarmManager, "createFarm", "rl", function(orig, self, ...)
        local farm = orig(self, ...)
        if RL.gestartet and HW.isServer() and type(farm) == "table" and type(farm.farmId) == "number" then
            RL.state.bekannt[farm.farmId] = true
        end
        return farm
    end, { label = "FarmManager.createFarm" }) == true
    return RL.haken.hof
end

-- ------------------------------------------------------------------ eigene Richtlinien anmelden

local function richtlinie(nr, evalFn, wahrscheinlichkeit)
    local def = RL.katalogNachNr[nr]
    local kurz = string.lower(def.baustein)
    return {
        name = "hw_rl_" .. kurz .. "_name",
        description = "hw_rl_" .. kurz .. "_desc",
        report_description = "hw_rl_" .. kurz .. "_report",
        probability = wahrscheinlichkeit or 0.5,
        evaluationInterval = 1,
        maxWarnings = 1,
        activate = function(policyInfo, policy, farmId) end,
        evaluate = evalFn,
    }
end

function RL.richtlinienAnmelden()
    HW.rt.registerPolicy(HWIds.get("RL_R2_DUENGEOBERGRENZE"), richtlinie(11, RL.evaluateR2, 0.5))
    HW.rt.registerPolicy(HWIds.get("RL_R3_FRUCHTVIELFALT"), richtlinie(12, RL.evaluateR3, 0.5))
    HW.rt.registerPolicy(HWIds.get("RL_R4_WINTERBEDECKUNG"), richtlinie(13, RL.evaluateR4, 0.5))
    HW.rt.registerPolicy(HWIds.get("RL_R6_MASCHINEN_HU"), richtlinie(14, RL.evaluateR6, 0.5))
    HW.log("rl", string.format("Richtlinie %d/%d/%d/%d registriert (%s)", HWIds.get("RL_R2_DUENGEOBERGRENZE"),
        HWIds.get("RL_R3_FRUCHTVIELFALT"), HWIds.get("RL_R4_WINTERBEDECKUNG"), HWIds.get("RL_R6_MASCHINEN_HU"),
        HW.isServer() and "Server" or "Client"))
end

-- ------------------------------------------------------------------ Menue-Abschnitt, Faelligkeiten

function RL.menueAnmelden()
    HW.menu.registerSection("rl", {
        reiter = "hof", titel = "hw_rl_menu_titel",
        rows = function(farmId)
            -- abgeschaltete Richtlinien (z. B. R2 Duengeobergrenze, Entscheidung Alex) stehen nicht in der Tabelle
            local rows = {}
            for _, z in ipairs(RL.zeilenFuer(farmId)) do
                if z.status ~= "aus" then rows[#rows + 1] = z end
            end
            return rows
        end,
        actions = {},
    })
    HW.due.add("rl", function(farmId)
        local rows = {}
        if not HW.settings.isOn("R1") then return rows end
        local s = RL.einstellungen()
        local m = D.messung(farmId, { fahrzeuge = true })
        local jetzt = HW.month()
        local function eintrag(baustein, key, kalMonat, betrag)
            -- HW.due: monat = Monatswechsel, bei dem geprueft wird; der laufende Monat ist schon vorbei
            local monat = C.naechsterPruefMonat(jetzt, { kalMonat })
            if monat ~= nil and HW.settings.isOn(baustein) then
                rows[#rows + 1] = { monat = monat, text = RL.t(key), betrag = betrag or 0 }
            end
        end
        if m.ackerHa >= 1 then
            eintrag("R2", "hw_rl_due_r2", s.R2.pruefmonat)
            if m.ackerHa >= s.R3.minHa then eintrag("R3", "hw_rl_due_r3", s.R3.pruefmonat) end
            eintrag("R4", "hw_rl_due_r4", s.R4.pruefmonat)
        end
        if C.zweigGilt("maschinen", m, s) then eintrag("R6", "hw_rl_due_r6", s.R6.pruefmonat) end
        pcall(RL.offenMarkieren, farmId, rows, jetzt)
        return rows
    end)
end

-- ------------------------------------------------------------------ Marken in RedTapes Liste (Client)

-- RedTapes Liste "Aktive Richtlinien": hinter dem Namen der Status fuer den eigenen Hof
function RL.zelleMarkieren(renderer, index, cell)
    local policy = renderer.data ~= nil and renderer.data[index] or nil
    if policy == nil or cell == nil then return end
    local farmId = g_currentMission:getFarmId()
    local daten = RL.client[farmId]
    local z = daten ~= nil and daten.rows[policy.policyIndex] or nil
    -- einmal je Sitzung ins Log, was die Liste vorfindet (Lauf 0.3.91: die Kennzeichen waren nicht zu sehen)
    if not RL.markeGemeldet then
        RL.markeGemeldet = true
        local zahl = 0
        if daten ~= nil then for _ in pairs(daten.rows) do zahl = zahl + 1 end end
        HW.log("rl", string.format("Kennzeichen in RedTapes Liste: Hof %s, Richtlinie %s, Daten %s (%d Zeilen), Zeile %s",
            tostring(farmId), tostring(policy.policyIndex), daten ~= nil and "da" or "fehlen", zahl, z ~= nil and tostring(z.status) or "fehlt"))
    end
    if z == nil then return end
    local element = cell:getAttribute("name")
    if element == nil then return end
    -- kurze Marke VOR dem Namen (Lauf 0.2.92: der lange Status hinter dem Namen wurde abgeschnitten).
    -- Der volle Status steht im Detailfeld rechts (RL.detailErgaenzen) und in der Hofwirtschaft-Seite.
    local kurz = ({ achtung = "(!)", nicht = "(-)", aktiv = "(+)" })[z.status]
    if kurz == nil then return end
    if z.hinweis and z.status ~= "achtung" then kurz = "(i)" end
    element:setText(kurz .. " " .. tostring(policy:getName()))
end

-- RedTapes Detailfeld: darunter die sechs Spalten der Tabelle R1
function RL.detailErgaenzen(menu)
    local index = menu.activePoliciesTable ~= nil and menu.activePoliciesTable.selectedIndex or -1
    if index == nil or index == -1 then return end
    local policy = menu.activePoliciesRenderer.data[index]
    if policy == nil then return end
    local daten = RL.client[g_currentMission:getFarmId()]
    local z = daten ~= nil and daten.rows[policy.policyIndex] or nil
    if z == nil then return end
    menu.selectedPolicyDescription:setText(policy:getDescription() .. "\n\n" .. RL.zeileBlock(z, daten.monat))
end

function RL.clientHakenSetzen()
    if RL.clientHaken then return true end
    local renderer = HW.access.env(HW.access.RT, "RTActivePoliciesRenderer")
    local menu = HW.access.env(HW.access.RT, "MenuRedTape")
    if type(renderer) ~= "table" or type(menu) ~= "table" then return false end
    local a = HW.hooks.wrap(renderer, "populateCellForItemInSection", "rl", function(orig, self, list, section, index, cell)
        orig(self, list, section, index, cell)
        local ok, err = pcall(RL.zelleMarkieren, self, index, cell)
        if not ok then HW.warnOnce("rl:zelle", "Markierung in RedTapes Liste: " .. tostring(err)) end
    end, { label = "RTActivePoliciesRenderer.populateCellForItemInSection" })
    local b = HW.hooks.wrap(menu, "displaySelectedPolicy", "rl", function(orig, self, ...)
        orig(self, ...)
        local ok, err = pcall(RL.detailErgaenzen, self)
        if not ok then HW.warnOnce("rl:detail", "Detailfeld von RedTapes Richtlinien: " .. tostring(err)) end
    end, { label = "MenuRedTape.displaySelectedPolicy" })
    RL.clientHaken = (a == true and b == true)
    return RL.clientHaken
end

-- ------------------------------------------------------------------ Zustand zum Client

function RL.encodeState(farmId)
    local rows = {}
    local list, m = RL.zeilenFuer(farmId)
    for _, z in ipairs(list) do rows[z.id] = z end
    return HW.codec.encode({ rows = rows, monat = HW.month(), felder = RL.felderStand(m) })
end

function RL.applyState(farmId, text)
    local data = HW.codec.decode(text)
    if type(data) ~= "table" then return end
    data.rows = data.rows or {}
    data.felder = data.felder or {}
    RL.client[farmId] = data
end

-- ------------------------------------------------------------------ Callbacks des Moduls

function RL.onRegister(ctx)
    RL.richtlinienAnmelden()
    if not RL.huellenSetzen() then
        HW.log("rl", "Huellen um RedTapes Richtlinien: noch nicht alle gesetzt, neuer Versuch in Phase 3")
    end
    RL.menueAnmelden()
    if ctx.isClient then RL.clientHakenSetzen() end
    RL.ruheHaken()
    RL.postHaken()
    if ctx.isServer then
        RL.bussgeldHaken()
        RL.kaufHaken()
        RL.hofHaken()
    end
end

function RL.onStart(ctx)
    if not RL.huellenSetzen() then HW.log("rl", "WARNUNG: Huellen um RedTapes Richtlinien fehlen (Schonfrist wirkt nicht)") end
    if ctx.isClient and not RL.clientHakenSetzen() then
        HW.log("rl", "Marken in RedTapes Liste nicht gesetzt (RTActivePoliciesRenderer/MenuRedTape nicht erreichbar)")
    end
    if not RL.ruheHaken() then HW.log("rl", "RedTapes Ereignisprotokoll nicht erreichbar: seine Einblendungen bleiben") end
    RL.postHaken()
    if ctx.isClient then
        RL.bruecke()
        RL.seiteAusblenden()
    end
    if ctx.isServer then
        if not RL.bussgeldHaken() then HW.log("rl", "WARNUNG: Bussgeld-Schonung fuer RedTapes Richtlinien fehlt") end
        RL.anwesenheitMerken()
        for _, farmId in ipairs(D.hoefe()) do
            RL.zweigeAktualisieren(farmId, D.messung(farmId, { fahrzeuge = true }))
        end
        RL.gestartet = true
        RL.pushAlle()
    end
end

-- einmal je Echtminute: Anwesenheit merken, neue Hoefe frueh erfassen (sonst gibt es keine Schonfrist)
function RL.onMinute(ctx)
    RL.state.minuten = RL.state.minuten + 1
    RL.anwesenheitMerken()
    for _, farmId in ipairs(D.hoefe()) do
        if not RL.state.bekannt[farmId] then
            RL.zweigeAktualisieren(farmId, D.messung(farmId, { fahrzeuge = true }))
        end
    end
end

function RL.onMonth(ctx, monat)
    RL.anwesenheitMerken()
    for _, farmId in ipairs(D.hoefe()) do
        RL.zweigeAktualisieren(farmId, D.messung(farmId, { fahrzeuge = true }))
    end
    RL.pushAlle()
end

-- HU-Eintraege zu Fahrzeugen, die auch nach zwei Spielstunden noch fehlen (verkauft, Spielstand zurueckgespielt).
-- Nicht sofort: beim Laden stehen noch nicht alle Fahrzeuge bereit.
function RL.huAufraeumen()
    for fid, hu in pairs(RL.state.hu) do
        local liste = D.fahrzeuge(fid, D.rt())
        if #liste > 0 then
            local uids = {}
            for _, v in ipairs(liste) do uids[v.uid] = true end
            hu.fehlt = hu.fehlt or {}
            for _, art in ipairs({ "warn", "huFrei", "bestanden" }) do
                for uid in pairs(hu[art] or {}) do
                    if uids[uid] then
                        hu.fehlt[uid] = nil
                    else
                        hu.fehlt[uid] = hu.fehlt[uid] or RL.state.pushZaehler
                        if RL.state.pushZaehler - hu.fehlt[uid] >= 2 then
                            hu[art][uid] = nil
                            HW.log("rl", string.format("HU-Eintrag (%s) ohne Fahrzeug %s entfernt (Hof %s)", art, uid, tostring(fid)))
                        end
                    end
                end
            end
        end
    end
end

-- alle 3 Spielstunden die Betriebszweige pruefen (Einstieg melden), alle 6 den Zustand erneuern
function RL.onHour(ctx)
    RL.huAufraeumen()
    local st = RL.state
    st.pushZaehler = st.pushZaehler + 1
    if st.pushZaehler % 3 ~= 0 then return end
    local s = RL.einstellungen()
    for _, farmId in ipairs(D.hoefe()) do
        local geaendert = RL.zweigeAktualisieren(farmId, D.messung(farmId, { fahrzeuge = true }), s)
        if geaendert or st.pushZaehler % 6 == 0 then RL.pushHof(farmId) end
    end
end

-- ------------------------------------------------------------------ Speichern und Laden

function RL.onSave(xml, key)
    local st = RL.state
    local ids = {}
    local seen = {}
    for _, t in ipairs({ st.zweig, st.verstoss, st.hu, st.bussgeld }) do
        for fid in pairs(t) do
            if not seen[fid] then seen[fid] = true; ids[#ids + 1] = fid end
        end
    end
    for _, t in ipairs({ st.bekannt, st.online, st.gewarnt }) do
        for fid in pairs(t) do
            if not seen[fid] then seen[fid] = true; ids[#ids + 1] = fid end
        end
    end
    table.sort(ids)
    setXMLInt(xml, key .. "#minuten", st.minuten)
    for i, fid in ipairs(ids) do
        local fk = string.format("%s.hof(%d)", key, i - 1)
        setXMLInt(xml, fk .. "#id", fid)
        setXMLBool(xml, fk .. "#bekannt", st.bekannt[fid] == true)
        local gew = {}
        for idx in pairs(st.gewarnt[fid] or {}) do gew[#gew + 1] = idx end
        table.sort(gew)
        if #gew > 0 then setXMLString(xml, fk .. "#gewarnt", table.concat(gew, ",")) end
        local da = st.online[fid]
        if da ~= nil then
            if da.tag ~= nil then setXMLInt(xml, fk .. "#onlineTag", da.tag) end
            setXMLInt(xml, fk .. "#onlineMinute", da.minute or 0)
        end
        local v = st.verstoss[fid] or {}
        setXMLInt(xml, fk .. "#verstossR2", v.R2 or 0)
        setXMLInt(xml, fk .. "#verstossR3", v.R3 or 0)
        setXMLInt(xml, fk .. "#verstossR4", v.R4 or 0)
        local j = 0
        for _, zweig in ipairs(C.ZWEIGE) do
            local e = (st.zweig[fid] or {})[zweig]
            if e ~= nil then
                local zk = string.format("%s.zweig(%d)", fk, j)
                setXMLString(xml, zk .. "#name", zweig)
                setXMLInt(xml, zk .. "#seit", e.seit or 0)
                setXMLBool(xml, zk .. "#bestand", e.bestand == true)
                local nrs = {}
                for nr in pairs(e.verbraucht or {}) do nrs[#nrs + 1] = nr end
                table.sort(nrs)
                setXMLString(xml, zk .. "#verbraucht", table.concat(nrs, ","))
                setXMLInt(xml, zk .. "#leerSeit", e.leerSeit or -1)
                j = j + 1
            end
        end
        local hu = st.hu[fid]
        if hu ~= nil then
            local k = 0
            for _, art in ipairs({ "warn", "huFrei", "bestanden" }) do
                local uids = {}
                for uid in pairs(hu[art] or {}) do uids[#uids + 1] = uid end
                table.sort(uids)
                for _, uid in ipairs(uids) do
                    local hk = string.format("%s.hu(%d)", fk, k)
                    setXMLString(xml, hk .. "#art", art)
                    setXMLString(xml, hk .. "#uid", tostring(uid))
                    setXMLInt(xml, hk .. "#monat", hu[art][uid])
                    k = k + 1
                end
            end
            local z = hu.zyklus
            if z ~= nil then
                setXMLInt(xml, fk .. ".zyklus#kandidaten", z.kandidaten or 0)
                setXMLInt(xml, fk .. ".zyklus#verwarnt", z.verwarnt or 0)
                setXMLInt(xml, fk .. ".zyklus#gebuesst", z.gebuesst or 0)
            end
        end
        local jahre = {}
        for jahr in pairs(st.bussgeld[fid] or {}) do jahre[#jahre + 1] = jahr end
        table.sort(jahre)
        for n, jahr in ipairs(jahre) do
            local bk = string.format("%s.bussgeld(%d)", fk, n - 1)
            setXMLInt(xml, bk .. "#jahr", jahr)
            setXMLInt(xml, bk .. "#gesamt", st.bussgeld[fid][jahr].gesamt or 0)
            setXMLInt(xml, bk .. "#r6", st.bussgeld[fid][jahr].r6 or 0)
        end
    end
end

function RL.onLoad(xml, key, version)
    local st = neuerZustand()
    st.minuten = getXMLInt(xml, key .. "#minuten") or 0
    local i = 0
    while true do
        local fk = string.format("%s.hof(%d)", key, i)
        if not hasXMLProperty(xml, fk) then break end
        local fid = getXMLInt(xml, fk .. "#id")
        if fid ~= nil then
            st.bekannt[fid] = getXMLBool(xml, fk .. "#bekannt") == true
            for idx in string.gmatch(getXMLString(xml, fk .. "#gewarnt") or "", "%d+") do tab(st.gewarnt, fid)[tonumber(idx)] = true end
            local minute = getXMLInt(xml, fk .. "#onlineMinute")
            if minute ~= nil then st.online[fid] = { tag = getXMLInt(xml, fk .. "#onlineTag"), minute = minute } end
            st.verstoss[fid] = { R2 = getXMLInt(xml, fk .. "#verstossR2") or 0, R3 = getXMLInt(xml, fk .. "#verstossR3") or 0,
                R4 = getXMLInt(xml, fk .. "#verstossR4") or 0 }
            local zw = {}
            local j = 0
            while true do
                local zk = string.format("%s.zweig(%d)", fk, j)
                if not hasXMLProperty(xml, zk) then break end
                local name = getXMLString(xml, zk .. "#name")
                if name ~= nil then
                    local leer = getXMLInt(xml, zk .. "#leerSeit")
                    local verbraucht = {}
                    for nr in string.gmatch(getXMLString(xml, zk .. "#verbraucht") or "", "%d+") do verbraucht[tonumber(nr)] = true end
                    zw[name] = { seit = getXMLInt(xml, zk .. "#seit") or 0, bestand = getXMLBool(xml, zk .. "#bestand") == true,
                        verbraucht = verbraucht, leerSeit = (leer ~= nil and leer >= 0) and leer or nil }
                end
                j = j + 1
            end
            st.zweig[fid] = zw
            local hu = { warn = {}, huFrei = {}, bestanden = {}, bestandenLeer = nil }
            local k = 0
            while true do
                local hk = string.format("%s.hu(%d)", fk, k)
                if not hasXMLProperty(xml, hk) then break end
                local art, uid, monat = getXMLString(xml, hk .. "#art"), getXMLString(xml, hk .. "#uid"), getXMLInt(xml, hk .. "#monat")
                if art ~= nil and uid ~= nil and monat ~= nil and hu[art] ~= nil then hu[art][uid] = monat end
                k = k + 1
            end
            if hasXMLProperty(xml, fk .. ".zyklus") then
                hu.zyklus = { kandidaten = getXMLInt(xml, fk .. ".zyklus#kandidaten") or 0, verwarnt = getXMLInt(xml, fk .. ".zyklus#verwarnt") or 0,
                    gebuesst = getXMLInt(xml, fk .. ".zyklus#gebuesst") or 0 }
            end
            st.hu[fid] = hu
            local n = 0
            while true do
                local bk = string.format("%s.bussgeld(%d)", fk, n)
                if not hasXMLProperty(xml, bk) then break end
                local jahr = getXMLInt(xml, bk .. "#jahr")
                if jahr ~= nil then
                    tab(st.bussgeld, fid)[jahr] = { gesamt = getXMLInt(xml, bk .. "#gesamt") or 0, r6 = getXMLInt(xml, bk .. "#r6") or 0 }
                end
                n = n + 1
            end
        end
        i = i + 1
    end
    RL.state = st
end

-- Waisen aufloesen: Spielstand von RedTape, BankCredit und Hofwirtschaft koennen auseinanderlaufen.
function RL.reconcile(ctx)
    local st = RL.state
    local vorhanden = {}
    for _, farmId in ipairs(D.hoefe()) do vorhanden[farmId] = true end
    -- ein Hof, auf dem gerade niemand ist, besteht weiter und behaelt seinen Stand
    pcall(function()
        for _, farm in ipairs(g_farmManager:getFarms()) do
            if farm.isSpectator ~= true and farm.farmId ~= nil and farm.farmId ~= 0 then vorhanden[farm.farmId] = true end
        end
    end)
    local nF = 0
    if next(vorhanden) ~= nil then
        for _, t in ipairs({ st.zweig, st.verstoss, st.hu, st.bussgeld, st.bekannt, st.online, st.gewarnt }) do
            for fid in pairs(t) do
                if not vorhanden[fid] then
                    t[fid] = nil
                    nF = nF + 1
                end
            end
        end
    end
    if nF > 0 then HW.log("rl", string.format("reconcile: %d Eintraege zu nicht mehr vorhandenen Hoefen entfernt", nF)) end
end

-- Hof geloescht: alles zu seiner Nummer weg (sie wird neu vergeben)
function RL.onFarmDeleted(farmId)
    local st = RL.state
    for _, t in ipairs({ st.zweig, st.verstoss, st.hu, st.bussgeld, st.bekannt, st.online, st.gewarnt }) do t[farmId] = nil end
    RL.client[farmId] = nil
end

-- ------------------------------------------------------------------ Aktionen, Selbsttest, Abbau

function RL.onAction(farmId, name, args, isAdmin)
    if name == "test" and isAdmin then
        local fall = args ~= nil and args[1] or "status"
        if fall == "status" then
            local zeilen = RL.zeilenFuer(farmId)
            for _, z in ipairs(zeilen) do
                HW.log("rl", string.format("%d %s | %s", z.nr, RL.t(z.name), string.gsub(RL.zeileBlock(z), "\n", " | ")))
            end
            return true
        elseif fall == "messung" then
            -- schreibt die Acker-Messung und die Zeile der Fruchtfolge-Richtlinie ins Log (Lauf 0.2.92, Punkt 3c)
            RL.daten.diag = {}
            local rows, m = RL.zeilenFuer(farmId)
            HW.log("rl", string.format("Messung Hof %s: Acker %.2f ha, Felder %d, Tiere %d, Staelle %d, Zeilen %d", tostring(farmId),
                m and m.ackerHa or -1, m and #m.felder or -1, m and m.tiere or -1, m and m.staelle or -1, #rows))
            for _, farmland in pairs((g_farmlandManager and g_farmlandManager.farmlands) or {}) do
                if farmland.farmId == farmId then
                    local f = farmland.field
                    HW.log("rl", string.format("  Farmland %s: field=%s getAreaHa=%s areaHa=%s fieldArea=%s", tostring(farmland.id), type(f),
                        tostring(f ~= nil and type(f.getAreaHa)), tostring(f ~= nil and f.areaHa), tostring(f ~= nil and f.fieldArea)))
                end
            end
            return true
        elseif fall == "zweige" then
            for zweig, e in pairs(tab(RL.state.zweig, farmId)) do
                HW.log("rl", string.format("Zweig %s: seit %d bestand=%s", zweig, e.seit, tostring(e.bestand)))
            end
            return true
        elseif fall == "fahrzeuge" then
            local s = RL.einstellungen()
            for _, v in ipairs(D.fahrzeuge(farmId, D.rt())) do
                HW.log("rl", string.format("Fahrzeug %s '%s' Neupreis %s Schaden %d %%%s", v.uid, v.name, tostring(v.preis), C.round(v.schaden * 100),
                    v.preis >= s.R6.minPreis and " (HU)" or ""))
            end
            return true
        end
    end
    return false
end

function RL.selfTest(ctx)
    local g, p = C.r2Messen(10, 1000, { gabenProHa = 1.5, literProGabe = 160, achtungProzent = 80 }), nil
    if g.grenze ~= 2400 or g.stufe ~= "ok" then return false, "R2 Rechnung" end
    local u = C.urteil(true, { vorher = 0, abzug = 20, bussgeld = 2000, bussgeldAb = 2 })
    if u.punkte ~= -20 or u.bussgeld ~= 0 then return false, "Urteil" end
    if #RL.katalog ~= 14 then return false, "Katalog" end
    return true, ""
end

function RL.teardown(ctx)
    RL.gestartet = false
    RL.state = neuerZustand()
    RL.client = {}
end

-- ------------------------------------------------------------------ Dienste fuer andere Module (Modul btr, V1)

-- Fahrzeug fuer huFreiMonate Monate von der HU ausnehmen (nach einem Schadensereignis). S
function RL.huFrei(farmId, uid, monate)
    if not HW.isServer() then return false end
    local s = RL.einstellungen()
    local st = RL.huZustand(farmId)
    st.huFrei[tostring(uid)] = HW.month() + (monate or s.R6.huFreiMonate)
    st.warn[tostring(uid)] = nil
    return true
end

-- HU bestanden und noch gueltig (12 Monate)? S, fuer den Rabatt auf die Maschinenbruch-Praemie
function RL.huBestanden(farmId, uid)
    return C.huGueltig(RL.huZustand(farmId), tostring(uid), HW.month())
end
