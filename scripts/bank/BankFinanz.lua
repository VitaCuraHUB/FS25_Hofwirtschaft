-- FS25_Hofwirtschaft - Bank (Modul 4): Fahrzeugfinanzierung (ab 0.3.91). Ersetzt den frueheren Fahrzeugkredit
-- ueber BankCredit (B9). Vorgaben von Alex (20.12.2026):
--   * Knopf "Finanzieren" im Kauffenster: Anzahlung und Laufzeit waehlen; der Zins haengt von Anzahlung, Laufzeit
--     und Bonitaet ab; Rate und Gesamtzahlung stehen dabei.
--   * Die Bank bezahlt den Haendler direkt: Vom Hofkonto geht nur die Anzahlung ab, spaeter die Raten.
--   * Der Kredit gehoert der Hofwirtschaft und ist getrennt vom Hofkredit (BankCredit). Das Fahrzeug ist die Sicherheit.
--   * Uebersicht je Fahrzeug: Rate, Restlaufzeit, Restsumme; Sondertilgung oder komplett abloesen.
--   * Zinsen laufen auf die Restsumme. Nach einer Sondertilgung bleibt die RATE gleich, die LAUFZEIT wird kuerzer.
--   * Verkauf nur mit Zustimmung der Bank: Erloes und Konto muessen die Restsumme decken, sonst kein Verkauf.
--   * Sauber zu Ende gezahlt verbessert die Bonitaet, eine nicht abbuchbare Rate verschlechtert sie.
--   * Die Haushaltspruefung bleibt verdeckt (MODULE-ANLEITUNG 7.2): keine Zahl der Regel in Texten oder Zeilen.
--     Hofkredite und Fahrzeugfinanzierungen sehen sich gegenseitig (B.ratenBestand zaehlt beide).
-- Zustand je Hof: st.fz = Liste { id, uid, name, xml, preis, anzahlung, betrag, rest, zins100, rate, monate,
--                                 start, gezahlt, verpasst }   (Geld in ganzen Euro, zins100 = Zins x 100)
-- UNGETESTET im Spiel: alles hier.

local B = HWBank
local R = HWBankRegeln

local F = {}
B.finanz = F

F.ANZAHLUNGEN = { 0, 10, 20, 30, 50 }
F.LAUFZEITEN = { 12, 24, 36, 48, 60, 84 }
F.SONDER = { 1000, 2500, 5000, 10000, 25000, 50000 }

local function round(x) return math.floor((tonumber(x) or 0) + 0.5) end

-- ------------------------------------------------------------------ Rechnen (rein, S und C gleich)

-- Zins in Prozent pro Jahr. p = { basis, aufschlag, anzBonus (je 10 % Anzahlung), anzBonusMax, lzAufschlag (je Jahr ueber 2), scoreDelta }
function F.zins(anzahlungProzent, monate, p)
    local z = (p.basis or 0) + (p.aufschlag or 0)
    z = z - math.min((anzahlungProzent or 0) / 10 * (p.anzBonus or 0), p.anzBonusMax or 0)
    z = z + math.max(0, ((monate or 0) - 24) / 12) * (p.lzAufschlag or 0)
    z = z + (p.scoreDelta or 0)
    if z < 1 then z = 1 end
    return math.floor(z * 100 + 0.5) / 100
end

-- gleichbleibende Monatsrate (Annuitaet), ganze Euro, aufgerundet
function F.rate(betrag, zins, monate)
    if betrag <= 0 or monate <= 0 then return 0 end
    local i = zins / 100 / 12
    if i <= 0 then return math.ceil(betrag / monate) end
    return math.ceil(betrag * i / (1 - (1 + i) ^ (-monate)))
end

-- ein Monat: Zins auf die Restsumme, der Rest der Rate tilgt. Liefert zins, tilgung, zahlung, restNeu
function F.monatsschritt(rest, zins, rate)
    local z = round(rest * zins / 100 / 12)
    local zahlung = math.min(rate, rest + z)
    local tilgung = zahlung - z
    if tilgung < 0 then tilgung = 0 end
    return z, tilgung, zahlung, rest - tilgung
end

-- Restlaufzeit in Monaten und Summe aller noch faelligen Zahlungen bei gleicher Rate
function F.plan(rest, zins, rate)
    local monate, summe = 0, 0
    while rest > 0 and monate < 600 do
        local z, tilgung, zahlung, neu = F.monatsschritt(rest, zins, rate)
        if tilgung <= 0 then return 600, summe end      -- Rate deckt nicht einmal den Zins
        monate = monate + 1
        summe = summe + zahlung
        rest = neu
    end
    return monate, summe
end

-- Angebot fuer einen Kaufpreis
function F.angebot(preis, anzahlungProzent, monate, p)
    local anzahlung = round(preis * anzahlungProzent / 100)
    local betrag = preis - anzahlung
    local zins = F.zins(anzahlungProzent, monate, p)
    local rate = F.rate(betrag, zins, monate)
    local _, summe = F.plan(betrag, zins, rate)
    return { anzahlung = anzahlung, betrag = betrag, zins = zins, rate = rate, gesamt = anzahlung + summe, monate = monate }
end

-- ------------------------------------------------------------------ Parameter (S und C)

-- Zins-Parameter fuer einen Hof. Die Bonitaet kommt aus der Zahlungshistorie (B6), auf dem Client aus dem Zustand.
function F.parameter(farmId)
    local score = R.SCORE_START
    local sicht = B.sicht(farmId)
    if sicht ~= nil and type(sicht.score) == "number" then score = sicht.score end
    local delta = 0
    if B.b6Wirkt() then delta = R.scoreZinsDelta(score, B.scoreP()) or 0 end
    return {
        basis = B.basisZins(B.manager()) or 3.5,
        aufschlag = B.cfg("B9", "fzAufschlag") or 2,
        anzBonus = B.cfg("B9", "fzAnzBonus") or 0.5,
        anzBonusMax = B.cfg("B9", "fzAnzBonusMax") or 1.5,
        lzAufschlag = B.cfg("B9", "fzLzAufschlag") or 0.25,
        scoreDelta = delta,
    }, score
end

function F.liste(farmId)
    local st = B.hof(farmId)
    st.fz = st.fz or {}
    return st.fz, st
end

-- Summe der Monatsraten aller laufenden Finanzierungen (fuer die Haushaltspruefung beider Kreditarten)
function F.raten(farmId)
    local st = B.farms[farmId]
    local total = 0
    for _, f in ipairs((st and st.fz) or {}) do total = total + (f.rate or 0) end
    return total
end

function F.restSumme(farmId)
    local st = B.farms[farmId]
    local total = 0
    for _, f in ipairs((st and st.fz) or {}) do total = total + (f.rest or 0) end
    return total
end

local function finde(farmId, id)
    local list = F.liste(farmId)
    for i, f in ipairs(list) do
        if f.id == tonumber(id) then return f, i, list end
    end
    return nil
end

local function schliessen(farmId, st, index, grund)
    local f = st.fz[index]
    table.remove(st.fz, index)
    HW.log(B.ID, string.format("Hof %d: Finanzierung %d (%s) beendet: %s", farmId, f.id, tostring(f.name), grund))
end

-- ------------------------------------------------------------------ Antrag (Server)

local function ablehnen(farmId, key, grund)
    HW.log(B.ID, string.format("Hof %d: Finanzierung abgelehnt (%s)", farmId, grund))
    HW.notify(farmId, "hinweis", key)
    return false
end

-- args = { xml, anzahlung (Prozent), monate, cfg }
function F.antrag(farmId, args)
    if not HW.isServer() then return false end
    if not B.an("B9") then return ablehnen(farmId, "hw_bank_fin_aus", "B9 aus") end
    local list, st = F.liste(farmId)
    local pct, monate = tonumber(args.anzahlung), tonumber(args.monate)
    local okStufe = false
    for _, a in ipairs(F.ANZAHLUNGEN) do
        for _, m in ipairs(F.LAUFZEITEN) do
            if a == pct and m == monate then okStufe = true end
        end
    end
    if not okStufe or type(args.xml) ~= "string" then return ablehnen(farmId, "hw_bank_fin_fehler", "Eingabe") end
    if F.laeuft then return ablehnen(farmId, "hw_bank_fin_wartet", "Auslieferung laeuft") end
    local cfg = type(args.cfg) == "table" and args.cfg or {}
    local preis = HW.vehicles.priceOf(args.xml, cfg)
    if preis == nil or preis <= 0 then return ablehnen(farmId, "hw_bank_fin_fehler", "Fahrzeug unbekannt") end
    if #list >= (B.cfg("B9", "fzAnzahlMax") or 8) then return ablehnen(farmId, "hw_bank_fin_viele", "zu viele") end

    local p, score = F.parameter(farmId)
    local a = F.angebot(preis, pct, monate, p)
    if a.betrag < (B.euroCfg("B9", "fzMin") or 0) then return ablehnen(farmId, "hw_bank_fin_klein", "Betrag zu klein") end
    -- Entscheidung "anhand der Bonitaet": Kreditsperre, offene Mahnung, schwache Zahlungshistorie
    if st.sperre or (st.mahn ~= nil and st.mahn.stufe >= 2) then return ablehnen(farmId, "hw_bank_fin_nein_mahnung", "Sperre/Mahnung") end
    if B.b6Wirkt() and score < (B.cfg("B9", "fzMinScore") or 30) then return ablehnen(farmId, "hw_bank_fin_nein", "Score") end
    -- verdeckte Haushaltspruefung: alle Raten des Hofs (Hofkredite + Finanzierungen + neu) gegen die Einnahmen
    if not HW.intro("B9") then
        local mgr = B.manager()
        local okH = R.haushalt({ schnitt = st.schnitt, monate = st.monate, minMonate = B.cfg("B9", "minMonate"),
            raten = B.ratenBestand(farmId, mgr and mgr.repository), rateNeu = a.rate, quote = B.cfg("B9", "quote") })
        if not okH then
            -- was stattdessen ginge - ohne eine Zahl zu nennen
            local laenger = F.angebot(preis, pct, F.LAUFZEITEN[#F.LAUFZEITEN], p)
            local ginge = monate < F.LAUFZEITEN[#F.LAUFZEITEN] and R.haushalt({ schnitt = st.schnitt, monate = st.monate,
                minMonate = B.cfg("B9", "minMonate"), raten = B.ratenBestand(farmId, mgr and mgr.repository), rateNeu = laenger.rate,
                quote = B.cfg("B9", "quote") })
            return ablehnen(farmId, ginge and "hw_bank_fin_nein_laufzeit" or "hw_bank_fin_nein", "Haushalt")
        end
    end
    if B.kontostand(farmId) < a.anzahlung then return ablehnen(farmId, "hw_bank_fin_anzahlung", "Anzahlung nicht gedeckt") end

    -- angenommen: Fahrzeug beim Haendler bereitstellen; gebucht wird erst, wenn es wirklich da ist
    F.laeuft = true
    local started = HW.vehicles.deliver(farmId, args.xml, cfg, function(ok, vehicles)
        F.laeuft = false
        if not ok then
            HW.log(B.ID, string.format("Hof %d: Finanzierung angenommen, aber das Fahrzeug liess sich nicht bereitstellen", farmId))
            HW.notify(farmId, "wichtig", "hw_bank_fin_kein_platz")
            return
        end
        if a.anzahlung > 0 then HW.money.book(farmId, -a.anzahlung, "bank_fz_anzahlung") end
        local uid, name = HW.vehicles.identify(vehicles[1])
        st.fzNr = (st.fzNr or 0) + 1
        list[#list + 1] = { id = st.fzNr, uid = uid or "", name = name or tostring(args.xml), xml = args.xml, preis = preis,
            anzahlung = a.anzahlung, betrag = a.betrag, rest = a.betrag, zins100 = round(a.zins * 100), rate = a.rate,
            monate = monate, start = HW.month(), gezahlt = 0, verpasst = 0 }
        HW.log(B.ID, string.format("Hof %d: Finanzierung %d angenommen: %s, Preis %d, Anzahlung %d, Kredit %d, %d Monate, Zins %.2f, Rate %d",
            farmId, st.fzNr, tostring(name), preis, a.anzahlung, a.betrag, monate, a.zins, a.rate))
        HW.notify(farmId, "hinweis", "hw_bank_fin_ja", tostring(name or ""), { geld = a.rate }, monate)
        for _, vehicle in ipairs(vehicles) do HW.vehicles.fireBought(farmId, vehicle, preis / #vehicles) end
        B.sende(farmId)
    end)
    if not started then
        F.laeuft = false
        return ablehnen(farmId, "hw_bank_fin_fehler", "Auslieferung nicht gestartet")
    end
    return true
end

-- ------------------------------------------------------------------ Monatslauf (Server)

function F.monat(farmId, st, monat)
    if not B.an("B9") then return end
    local list = st.fz or {}
    for i = #list, 1, -1 do
        local f = list[i]
        local zinsSatz = f.zins100 / 100
        local z, tilgung, zahlung, neu = F.monatsschritt(f.rest, zinsSatz, f.rate)
        if B.kontostand(farmId) >= zahlung then
            if z > 0 then HW.money.book(farmId, -z, "bank_fz_zins") end
            if tilgung > 0 then HW.money.book(farmId, -tilgung, "bank_fz_tilgung") end
            f.rest = neu
            f.gezahlt = (f.gezahlt or 0) + 1
            if f.rest <= 0 then
                local saubere = (f.verpasst or 0) == 0
                if saubere then B.scoreAendernHof(st, farmId, B.cfg("B9", "fzScoreFertig") or 5, "Finanzierung sauber abbezahlt") end
                HW.notify(farmId, "hinweis", "hw_bank_fin_fertig", tostring(f.name))
                schliessen(farmId, st, i, "abbezahlt")
            end
        else
            -- Rate nicht abbuchbar: Zins laeuft auf die Restsumme auf, die Bonitaet leidet
            f.rest = f.rest + z
            f.verpasst = (f.verpasst or 0) + 1
            B.scoreAendernHof(st, farmId, -(B.cfg("B9", "fzScoreVerpasst") or 10), "Rate der Finanzierung nicht abbuchbar")
            HW.log(B.ID, string.format("Hof %d: Rate der Finanzierung %d nicht abbuchbar (Konto %d, faellig %d)", farmId, f.id, round(B.kontostand(farmId)), zahlung))
            HW.notify(farmId, "wichtig", "hw_bank_fin_verpasst", tostring(f.name), { geld = zahlung })
        end
    end
end

-- ------------------------------------------------------------------ Sondertilgung, Abloesen (Server)

function F.sonder(farmId, id, betrag)
    local f, index, list = finde(farmId, id)
    local _, st = F.liste(farmId)
    if f == nil then return false end
    betrag = math.min(round(betrag), f.rest)
    if betrag <= 0 then return false end
    if B.kontostand(farmId) < betrag then
        HW.notify(farmId, "hinweis", "hw_bank_fin_sonder_geld")
        return false
    end
    HW.money.book(farmId, -betrag, "bank_fz_tilgung")
    f.rest = f.rest - betrag
    HW.log(B.ID, string.format("Hof %d: Sondertilgung %d auf Finanzierung %d, Rest %d", farmId, betrag, f.id, f.rest))
    if f.rest <= 0 then
        if (f.verpasst or 0) == 0 then B.scoreAendernHof(st, farmId, B.cfg("B9", "fzScoreFertig") or 5, "Finanzierung abgeloest") end
        HW.notify(farmId, "hinweis", "hw_bank_fin_fertig", tostring(f.name))
        schliessen(farmId, st, index, "abgeloest")
    else
        local monate = F.plan(f.rest, f.zins100 / 100, f.rate)
        HW.notify(farmId, "hinweis", "hw_bank_fin_sonder_ok", { geld = betrag }, { geld = f.rest }, monate)
    end
    B.sende(farmId)
    return true
end

function F.abloesen(farmId, id)
    local f = finde(farmId, id)
    if f == nil then return false end
    return F.sonder(farmId, id, f.rest)
end

-- ------------------------------------------------------------------ Verkauf (Server)

local function zuFahrzeug(farmId, vehicle)
    local uid = HW.vehicles.identify(vehicle)
    if uid == nil then return nil end
    local list = F.liste(farmId)
    for i, f in ipairs(list) do
        if f.uid == uid then return f, i end
    end
    return nil
end

-- Pruefer des Kerns vor jedem Verkauf: finanziertes Fahrzeug nur, wenn Erloes und Konto die Restsumme decken
function F.verkaufErlaubt(farmId, vehicle, erloes)
    if not B.an("B9") or not HW.vehicles.isRealFarm(farmId) then return true end
    local f = zuFahrzeug(farmId, vehicle)
    if f == nil then return true end
    local fehlt = f.rest - erloes - math.max(0, B.kontostand(farmId))
    if fehlt > 0 then
        return false, "hw_bank_fin_verkauf_nein", { geld = f.rest }, { geld = erloes }, { geld = fehlt }
    end
    return true
end

-- C: Inhalt des Bestaetigungsfensters vor dem Verkauf. nil = Fahrzeug ist nicht finanziert.
function F.verkaufFenster(vehicle)
    if vehicle == nil or not B.an("B9") then return nil end
    local farmId = HW.net.ownFarmId()
    local uid = HW.vehicles.identify(vehicle)
    local rest = nil
    if HW.isServer() then
        local f = zuFahrzeug(farmId, vehicle)       -- Einzelspieler / Host
        rest = f ~= nil and f.rest or nil
    else
        local sicht = B.client[farmId]
        local e = sicht ~= nil and uid ~= nil and sicht.fz ~= nil and sicht.fz[uid] or nil
        rest = e ~= nil and tonumber(e.rest) or nil
    end
    if rest == nil or rest <= 0 then return nil end
    local erloes = 0
    pcall(function() erloes = math.floor(tonumber(vehicle:getSellPrice()) or 0) end)
    local konto = math.floor(B.kontostand(farmId) or 0)
    local diff = erloes - rest
    local geld = function(n) return HW.menu.cell({ geld = n }) end
    local t = HW.menu.text
    local kopf = t("hw_bank_fin_vf_kopf", geld(rest), geld(erloes))
    if diff >= 0 then
        return { erlaubt = true, text = kopf .. "\n" .. t("hw_bank_fin_vf_plus", geld(diff)) .. "\n" .. t("hw_bank_fin_vf_konto", geld(konto)) .. "\n\n" .. t("hw_bank_fin_vf_frage") }
    end
    local fehlt = -diff - math.max(0, konto)
    if fehlt > 0 then
        return { erlaubt = false, text = kopf .. "\n" .. t("hw_bank_fin_vf_minus", geld(-diff)) .. "\n" .. t("hw_bank_fin_vf_konto", geld(konto)) .. "\n\n" .. t("hw_bank_fin_vf_fehlt", geld(fehlt)) }
    end
    return { erlaubt = true, text = kopf .. "\n" .. t("hw_bank_fin_vf_minus", geld(-diff)) .. "\n" .. t("hw_bank_fin_vf_konto", geld(konto)) .. "\n\n" .. t("hw_bank_fin_vf_frage") }
end

-- nach dem Verkauf: die Restsumme geht an die Bank (der Erloes steht schon auf dem Konto)
function F.verkauft(farmId, vehicle, erloes)
    local f, index = zuFahrzeug(farmId, vehicle)
    if f == nil then return end
    local _, st = F.liste(farmId)
    local rest = f.rest
    if rest > 0 then HW.money.book(farmId, -rest, "bank_fz_tilgung") end
    HW.log(B.ID, string.format("Hof %d: finanziertes Fahrzeug verkauft (Finanzierung %d): Erloes %d, an die Bank %d", farmId, f.id, round(erloes), rest))
    local bleibt = round(erloes) - rest
    HW.notify(farmId, "hinweis", bleibt >= 0 and "hw_bank_fin_verkauf_ok" or "hw_bank_fin_verkauf_diff", { geld = round(erloes) }, { geld = rest },
        { geld = math.abs(bleibt) })
    schliessen(farmId, st, index, "Fahrzeug verkauft")
    B.sende(farmId)
end

-- ------------------------------------------------------------------ Anzeige

-- Zeilen fuer den Reiter "Bank und Vertraege": je Finanzierung ein eigener Eintrag mit Knoepfen
function F.zeilen(farmId)
    local rows = {}
    local st = B.farms[farmId]
    for _, f in ipairs((st and st.fz) or {}) do
        local restMonate = F.plan(f.rest, f.zins100 / 100, f.rate)
        local sonder = {}
        for _, b in ipairs(F.SONDER) do
            if b < f.rest then sonder[#sonder + 1] = b end
        end
        local zeilen = {
            { "hw_bank_fin_z_rest", { geld = f.rest }, "" },
            { "hw_bank_fin_z_rate", { geld = f.rate }, "" },
            { "hw_bank_fin_z_laufzeit", { key = "hw_bank_fin_monate", restMonate }, "" },
            { "hw_bank_fin_z_zins", string.format("%.2f %%", f.zins100 / 100), "" },
            { "hw_bank_fin_z_kauf", { geld = f.preis }, { monat = f.start } },
            { "hw_bank_fin_z_anzahlung", { geld = f.anzahlung }, "" },
        }
        if (f.verpasst or 0) > 0 then zeilen[#zeilen + 1] = { "hw_bank_fin_z_verpasst", f.verpasst, "" } end
        -- was ein Verkauf jetzt bedeuten wuerde (die Bank muss zustimmen)
        local vehicle = HW.vehicles.find(farmId, f.uid)
        if vehicle ~= nil then
            local erloes = 0
            pcall(function() erloes = math.floor(tonumber(vehicle:getSellPrice()) or 0) end)
            local diff = erloes - f.rest
            -- Bezeichnung links, Betrag in der Spalte (Lauf 0.3.91: Platzhalter standen roh im Text)
            zeilen[#zeilen + 1] = { "hw_bank_fin_z_verkauf", { geld = erloes }, "" }
            zeilen[#zeilen + 1] = { diff >= 0 and "hw_bank_fin_z_verkauf_plus" or "hw_bank_fin_z_verkauf_minus", { geld = math.abs(diff) }, "" }
        end
        local aktionen = { { name = "fz_abloesen", titel = "hw_bank_fin_btn_abloesen", args = { id = f.id }, confirm = true } }
        if #sonder > 0 then
            table.insert(aktionen, 1, { name = "fz_sonder", titel = "hw_bank_fin_btn_sonder", args = { id = f.id }, confirm = false,
                wahl = { { name = "betrag", titel = "hw_bank_fin_sonder_frage", werte = sonder, geld = true } } })
        end
        rows[#rows + 1] = { f.name, { key = "hw_bank_fin_kurz", { geld = f.rate }, restMonate }, "hw_bank_fin_text",
            eintrag = true, zeilen = zeilen, aktionen = aktionen }
    end
    -- ohne Finanzierung: sagen, wo man eine bekommt
    if st ~= nil and #rows == 0 then rows[1] = { "hw_bank_fin_keine", "", "" } end
    return rows
end

-- ------------------------------------------------------------------ Speichern, Laden, Abgleich, Abbau

local FELDER = { "id", "preis", "anzahlung", "betrag", "rest", "zins100", "rate", "monate", "start", "gezahlt", "verpasst" }

function F.save(xml, key, st)
    setXMLInt(xml, key .. "#fzNr", st.fzNr or 0)
    for i, f in ipairs(st.fz or {}) do
        local k = string.format("%s.finanzierung(%d)", key, i - 1)
        for _, name in ipairs(FELDER) do setXMLInt(xml, k .. "#" .. name, round(f[name])) end
        setXMLString(xml, k .. "#uid", tostring(f.uid or ""))
        setXMLString(xml, k .. "#name", tostring(f.name or ""))
        setXMLString(xml, k .. "#xml", tostring(f.xml or ""))
    end
end

function F.load(xml, key, st)
    st.fzNr = getXMLInt(xml, key .. "#fzNr") or 0
    st.fz = {}
    local i = 0
    while true do
        local k = string.format("%s.finanzierung(%d)", key, i)
        if not hasXMLProperty(xml, k) then break end
        local f = {}
        for _, name in ipairs(FELDER) do f[name] = getXMLInt(xml, k .. "#" .. name) or 0 end
        f.uid = getXMLString(xml, k .. "#uid") or ""
        f.name = getXMLString(xml, k .. "#name") or ""
        f.xml = getXMLString(xml, k .. "#xml") or ""
        if f.id > 0 and f.rest > 0 and f.rate > 0 then st.fz[#st.fz + 1] = f end
        i = i + 1
    end
end

-- Waisen: Finanzierung ohne Fahrzeug (aelteres Backup der Fahrzeugdatei). Der Kredit bleibt bestehen - die Schuld
-- verschwindet nicht mit dem Fahrzeug -, aber er ist an kein Fahrzeug mehr gebunden. Jede Aufloesung wird geloggt.
function F.reconcile(farmId, st)
    for _, f in ipairs(st.fz or {}) do
        if f.uid ~= "" and HW.vehicles.find(farmId, f.uid) == nil then
            HW.log(B.ID, string.format("reconcile: Hof %d, Finanzierung %d (%s): Fahrzeug %s nicht gefunden - laeuft ohne Sicherheit weiter",
                farmId, f.id, tostring(f.name), tostring(f.uid)))
            f.uid = ""
        end
    end
end

-- Abbau: die Restsummen werden abgebucht (ohne Hofwirtschaft gaebe es niemanden mehr, der die Raten einzieht)
function F.teardown(farmId, st)
    for i = #(st.fz or {}), 1, -1 do
        local f = st.fz[i]
        if f.rest > 0 then HW.money.book(farmId, -f.rest, "bank_fz_tilgung") end
        HW.notify(farmId, "hinweis", "hw_bank_fin_abbau", tostring(f.name), { geld = f.rest })
        schliessen(farmId, st, i, "Abbau, Restsumme abgebucht")
    end
end

-- ------------------------------------------------------------------ Anmeldung

function F.register()
    HW.shop.setProvider(B.ID, {
        aktion = "fz_antrag",
        moeglich = function(storeItem) return B.an("B9") end,
        stufen = function(farmId, preis) return { anzahlungen = F.ANZAHLUNGEN, laufzeiten = F.LAUFZEITEN } end,
        rechne = function(farmId, preis, pct, monate) return F.angebot(preis, pct, monate, (F.parameter(farmId))) end,
    })
    HW.vehicles.setSellCheck(B.ID, F.verkaufErlaubt)
    HW.vehicles.setSellConfirm(B.ID, F.verkaufFenster)
    HW.menu.registerSection(B.ID, { key = "bank:finanzierungen", reiter = "bank", titel = "hw_bank_fin_titel", gruppe = "hw_bank_fin_titel", rows = F.zeilen })
end
