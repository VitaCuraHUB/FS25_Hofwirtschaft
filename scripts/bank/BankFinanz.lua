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
-- gebraucht = Gebrauchtangebot: etwas mehr Zins (Wunsch Alex 20.12.2026)
function F.parameter(farmId, gebraucht)
    local score = R.SCORE_START
    local sicht = B.sicht(farmId)
    if sicht ~= nil and type(sicht.score) == "number" then score = sicht.score end
    local delta = 0
    if B.b6Wirkt() then delta = R.scoreZinsDelta(score, B.scoreP()) or 0 end
    return {
        basis = B.basisZins(B.manager()) or 3.5,
        aufschlag = (B.cfg("B9", "fzAufschlag") or 2) + (gebraucht and (B.cfg("B9", "fzGebrauchtAufschlag") or 1) or 0),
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
    if not HW.isServer() then
        local sicht = B.client[farmId]
        return sicht ~= nil and tonumber(sicht.fzRaten) or 0      -- Spieler-PC: Summe aus dem Abgleich
    end
    local st = B.farms[farmId]
    local total = 0
    for _, f in ipairs((st and st.fz) or {}) do total = total + (f.rate or 0) end
    return total
end

function F.restSumme(farmId)
    if not HW.isServer() then
        local sicht = B.client[farmId]
        return sicht ~= nil and tonumber(sicht.fzRest) or 0
    end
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

-- Antworten der Bank auf einen Antrag gehen als Fenster mit OK an den Spieler, der gefragt hat (F.conn)
local function ablehnen(farmId, key, grund, ...)
    HW.log(B.ID, string.format("Hof %d: Finanzierung abgelehnt (%s)", farmId, grund))
    HW.notifyTo(F.conn, farmId, "fenster", key, ...)
    return false
end

-- ------------------------------------------------------------------ Risiko der Bank (Server)
-- Wunsch Alex (20.12.2026): keine starre Stueckzahl, sondern das Risiko bei Totalausfall ueber ALLE laufenden
-- Finanzierungen zusammen. Die Bank rechnet je Fahrzeug: Restsumme minus dem, was sie beim Verwerten sicher
-- wiederbekaeme (ein fester Teil des Kaufpreises, mit dem Alter etwas weniger). Was uebrig bleibt, ist ungedeckt.
-- Die Summe des Ungedeckten darf den Rahmen nicht uebersteigen, den die Bank dem Hof zutraut (Grundbetrag plus
-- einige durchschnittliche Monatseinnahmen, je nach Bonitaet). Die Zahlen bleiben verdeckt (kein Text nennt sie).

-- Verwertungswert eines finanzierten Fahrzeugs aus Sicht der Bank
function F.sicherheit(preis, monateAlt)
    local quote = (B.cfg("B9", "fzSicherheit") or 60) / 100
    local alter = math.max(0, monateAlt or 0)
    return round((preis or 0) * quote * math.max(0.5, 1 - (B.cfg("B9", "fzSicherheitMonat") or 1) / 100 * alter))
end

-- ungedeckter Teil aller laufenden Finanzierungen des Hofs
function F.ungedeckt(st, monat)
    local summe = 0
    for _, f in ipairs((st and st.fz) or {}) do
        local wert = (f.uid ~= nil and f.uid ~= "") and F.sicherheit(f.preis, (monat or 0) - (f.start or 0)) or 0
        summe = summe + math.max(0, (f.rest or 0) - wert)
    end
    return summe
end

-- so viel Ungedecktes traut die Bank dem Hof zu
function F.rahmen(st, score)
    local r = B.euroCfg("B9", "fzRisikoBasis") or 20000
    if (st.monate or 0) >= (B.cfg("B9", "minMonate") or 3) then
        r = r + (B.cfg("B9", "fzRisikoMonate") or 4) * math.max(0, tonumber(st.schnitt) or 0)
    end
    if B.b6Wirkt() and type(score) == "number" then
        r = r * math.max(0.5, math.min(1.5, score / math.max(1, R.SCORE_START)))
    end
    return round(r)
end

-- hoechste Zahl hintereinander nicht bezahlter Raten ueber alle Finanzierungen des Hofs
function F.offen(st)
    local max = 0
    for _, f in ipairs((st and st.fz) or {}) do max = math.max(max, f.offen or 0) end
    return max
end

-- Bonus fuer eine sauber beendete Finanzierung: wie beim Hofkredit erst ab einer Mindestzahl gezahlter Raten und
-- nach Groesse gestaffelt (Durchsicht M5: sonst liesse sich Bonitaet mit "finanzieren und sofort abloesen" kaufen)
local function bonus(st, farmId, f, grund)
    if (f.verpasst or 0) > 0 then return 0 end
    local punkte = R.scoreTilgung(f.betrag or 0, f.gezahlt or 0, {
        klein = B.euroCfg("B6", "tilgKlein"), gross = B.euroCfg("B6", "tilgGross"),
        plusKlein = B.cfg("B6", "tilgPlusKlein") or 0, plusGross = B.cfg("B6", "tilgPlusGross") or 0,
        minRaten = B.cfg("B6", "tilgMinRaten") or 0 })
    if punkte > 0 then B.scoreAendernHof(st, farmId, punkte, grund) end
    return punkte
end

-- Auslieferung laeuft? Die Sperre verfaellt nach 60 Sekunden, falls der Rueckruf des Spiels nie kommt.
local function laeuft()
    if F.laeuft == nil then return false end
    if g_time ~= nil and g_time - F.laeuft > 60000 then
        HW.log(B.ID, "WARNUNG: Auslieferung ohne Rueckmeldung seit ueber 60 Sekunden - Sperre aufgehoben")
        F.laeuft = nil
        return false
    end
    return true
end

-- args = { xml, anzahlung (Prozent), monate, cfg [, preis, rate, sale = { id, preis, op }] }
-- connection = wer den Antrag stellt (nil = Server/Test). sale = Gebrauchtangebot des Haendlers.
function F.antrag(farmId, args, connection)
    if not HW.isServer() then return false end
    F.conn = connection
    local ok, res = pcall(F.antragIntern, farmId, args, connection)
    F.conn = nil
    if not ok then
        HW.warnOnce("fzantrag", "Finanzierungsantrag wirft: " .. tostring(res))
        HW.notifyTo(connection, farmId, "fenster", "hw_bank_fin_fehler")
        return false
    end
    return res
end

function F.antragIntern(farmId, args, connection)
    if not B.an("B9") then return ablehnen(farmId, "hw_bank_fin_aus", "B9 aus") end
    -- dasselbe Hof-Recht wie beim normalen Kauf (Durchsicht S6)
    if not HW.net.hasPermission(connection, farmId, "BUY_VEHICLE") then return ablehnen(farmId, "hw_bank_fin_recht", "kein Recht 'Fahrzeuge kaufen' im Hof") end
    local list, st = F.liste(farmId)
    local pct, monate = tonumber(args.anzahlung), tonumber(args.monate)
    local okStufe = false
    for _, a in ipairs(F.ANZAHLUNGEN) do
        for _, m in ipairs(F.LAUFZEITEN) do
            if a == pct and m == monate then okStufe = true end
        end
    end
    if not okStufe or type(args.xml) ~= "string" then return ablehnen(farmId, "hw_bank_fin_fehler", "Eingabe") end
    if laeuft() then return ablehnen(farmId, "hw_bank_fin_wartet", "Auslieferung laeuft") end
    local item = HW.vehicles.resolveItem(args.xml)
    if item == nil then
        return ablehnen(farmId, "hw_bank_fin_unbekannt", "Fahrzeug im Laden des Servers nicht gefunden: " .. tostring(args.xml))
    end
    local gebraucht = type(args.sale) == "table"
    local preis, cfg, angebot = nil, nil, nil
    if gebraucht then
        -- Gebrauchtangebot: Preis, Ausstattung und Zustand kommen aus dem Angebot des SERVERS
        angebot = HW.vehicles.findSale(item, args.sale)
        if angebot == nil then return ablehnen(farmId, "hw_bank_fin_angebot_weg", "Gebrauchtangebot nicht (mehr) da") end
        preis = round(angebot.price)
        cfg = HW.vehicles.saleConfig(angebot)
    else
        -- Neufahrzeug: Ausstattung der Form nach pruefen, Unbekanntes weglassen, Preis selbst rechnen. Weicht er
        -- vom gezeigten ab, greift unten "Angebot hat sich geaendert" (kein Rueckfall auf den Grundpreis).
        local roh = type(args.cfg) == "table" and args.cfg or {}
        if not HW.vehicles.configOk(item, roh) then return ablehnen(farmId, "hw_bank_fin_geaendert", "Ausstattung nicht lesbar") end
        local weg
        cfg, weg = HW.vehicles.configClean(item, roh)
        if #weg > 0 then HW.log(B.ID, string.format("Hof %d: Ausstattung, die der Server an %s nicht kennt, weggelassen: %s", farmId, tostring(args.xml), table.concat(weg, ", "))) end
        local grund
        preis, item, grund = HW.vehicles.priceOf(args.xml, cfg, true)
        if preis == nil then return ablehnen(farmId, "hw_bank_fin_geaendert", "Preis nicht berechenbar (" .. tostring(grund) .. ")") end
    end
    if preis == nil or preis <= 0 then return ablehnen(farmId, "hw_bank_fin_unbekannt", "kein Preis") end
    -- Kaufsperre der Serverregeln gilt auch hier (nur gelesen, ServerRules bleibt unveraendert)
    if not HW.vehicles.rulesAllow(farmId, item) then return ablehnen(farmId, "hw_bank_fin_regeln", "Serverregeln sperren den Kauf") end
    if #list >= (B.cfg("B9", "fzAnzahlMax") or 8) then return ablehnen(farmId, "hw_bank_fin_viele", "zu viele") end

    local p, score = F.parameter(farmId, gebraucht)
    local a = F.angebot(preis, pct, monate, p)
    -- der Spieler hat Preis und Rate bestaetigt: rechnet der Server anders (Umbau, Angebot, veralteter Stand), ablehnen
    local gezeigt = (args.preis ~= nil and math.abs((tonumber(args.preis) or -1e9) - preis) > 1)
        or (args.rate ~= nil and tonumber(args.rate) ~= a.rate)
    if gezeigt then
        B.sende(farmId)
        HW.log(B.ID, string.format("Hof %d: Angebot weicht ab: gezeigt Preis %s / Rate %s, Server Preis %d / Rate %d", farmId,
            tostring(args.preis), tostring(args.rate), preis, a.rate))
        return ablehnen(farmId, "hw_bank_fin_geaendert", "Angebot weicht ab")
    end
    if a.betrag < (B.euroCfg("B9", "fzMin") or 0) then return ablehnen(farmId, "hw_bank_fin_klein", "Betrag zu klein") end
    -- Obergrenzen, unabhaengig von der Haushaltspruefung (Durchsicht S5)
    local max, summeMax = B.euroCfg("B9", "fzMax"), B.euroCfg("B9", "fzSummeMax")
    if max > 0 and a.betrag > max then return ablehnen(farmId, "hw_bank_fin_gross", "ueber dem Hoechstbetrag", { geld = max }) end
    if summeMax > 0 and F.restSumme(farmId) + a.betrag > summeMax then
        return ablehnen(farmId, "hw_bank_fin_summe", "Summe aller Finanzierungen zu hoch", { geld = summeMax })
    end
    -- Entscheidung "anhand der Bonitaet": Kreditsperre, offene Mahnung, offene Raten, schwache Zahlungshistorie
    if st.sperre or (st.mahn ~= nil and st.mahn.stufe >= 2) or F.offen(st) >= 2 then
        return ablehnen(farmId, "hw_bank_fin_nein_mahnung", "Sperre/Mahnung/offene Raten")
    end
    -- neuer Kunde (noch keine Einnahmen-Historie) oder Einfuehrungsphase: die Haushaltspruefung sagt dort immer Ja,
    -- deshalb verlangt die Bank eine Mindestanzahlung
    if HW.intro("B9") or (st.monate or 0) < (B.cfg("B9", "minMonate") or 3) then
        local minPct = B.cfg("B9", "fzNeuAnzahlung") or 30
        if pct < minPct then return ablehnen(farmId, "hw_bank_fin_neu", "neuer Kunde: Anzahlung zu klein", tostring(minPct)) end
    end
    if B.b6Wirkt() and score < (B.cfg("B9", "fzMinScore") or 30) then return ablehnen(farmId, "hw_bank_fin_nein", "Score") end
    -- Risiko ueber alle Finanzierungen zusammen (ersetzt "neuer Kunde: nur eine")
    local monatJetzt = HW.month()
    local bestand, neu = F.ungedeckt(st, monatJetzt), math.max(0, a.betrag - F.sicherheit(preis, 0))
    local rahmen = F.rahmen(st, score)
    if bestand + neu > rahmen then
        HW.log(B.ID, string.format("Hof %d: Risiko zu hoch: ungedeckt bisher %d + neu %d > Rahmen %d", farmId, bestand, neu, rahmen))
        return ablehnen(farmId, #list > 0 and "hw_bank_fin_risiko" or "hw_bank_fin_risiko_erste", "Gesamtrisiko")
    end
    -- verdeckte Haushaltsrechnung (Wunsch Alex 20.12.2026: sonst liessen sich endlos Kleingeraete finanzieren):
    -- alle Monatsraten des Hofs (Hofkredite + Finanzierungen + neu) gegen das, was der Hof tragen kann. Kennt die
    -- Bank die Einnahmen (Historie vorhanden, Einfuehrung vorbei): ein Anteil der durchschnittlichen Monatseinnahmen.
    -- Sonst: ein fester Betrag, den sie jedem neuen Hof zutraut - und dort zaehlen NUR die Fahrzeugfinanzierungen
    -- (Lauf 0.3.97: die Rate des Hofkredits, den jeder Hof aus dem Startdarlehen mitbringt, sperrte sonst jede
    -- Finanzierung). Die Zahlen nennt kein Text; die Texte sagen aber, WAS mitgerechnet wurde.
    do
        local mgr = B.manager()
        local kennt = not HW.intro("B9") and (st.monate or 0) >= (B.cfg("B9", "minMonate") or 3)
        local raten = kennt and B.ratenBestand(farmId, mgr and mgr.repository) or F.raten(farmId)
        local grenze = kennt and (tonumber(st.schnitt) or 0) * (B.cfg("B9", "quote") or 0) / 100 or (B.euroCfg("B9", "fzRatenNeu") or 0)
        if (kennt or grenze > 0) and raten + a.rate > grenze then
            -- was stattdessen ginge - ohne eine Zahl zu nennen
            local laenger = F.angebot(preis, pct, F.LAUFZEITEN[#F.LAUFZEITEN], p)
            local ginge = monate < F.LAUFZEITEN[#F.LAUFZEITEN] and raten + laenger.rate <= grenze
            HW.log(B.ID, string.format("Hof %d: Haushaltsrechnung: Raten bisher %d + neu %d > tragbar %d (%s)", farmId, round(raten), a.rate, round(grenze),
                kennt and "Einnahmen bekannt: Hofkredite und Finanzierungen" or "neuer Kunde: nur Finanzierungen"))
            local key = kennt and (ginge and "hw_bank_fin_nein_laufzeit" or "hw_bank_fin_nein_raten")
                or (ginge and "hw_bank_fin_nein_neu_laufzeit" or "hw_bank_fin_nein_neu_raten")
            return ablehnen(farmId, key, "Haushalt")
        end
    end
    if B.kontostand(farmId) < a.anzahlung then return ablehnen(farmId, "hw_bank_fin_anzahlung", "Anzahlung nicht gedeckt") end

    -- angenommen: Fahrzeug beim Haendler bereitstellen; gebucht wird erst, wenn es wirklich da ist
    F.laeuft = g_time or 0
    local xml = item.xmlFilename or args.xml
    local started = HW.vehicles.deliver(farmId, xml, cfg, function(ok, vehicles)
        F.laeuft = nil
        if not ok then
            HW.log(B.ID, string.format("Hof %d: Finanzierung angenommen, aber das Fahrzeug liess sich nicht bereitstellen", farmId))
            HW.notifyTo(connection, farmId, "fenster", "hw_bank_fin_kein_platz")
            return
        end
        -- waehrend das Fahrzeug lud, kann der Hof Geld ausgegeben haben; und die Buchung selbst kann scheitern.
        -- Ohne bezahlte Anzahlung gibt es kein Fahrzeug (Durchsicht M4).
        local bezahlt = a.anzahlung <= 0
        if not bezahlt and B.kontostand(farmId) >= a.anzahlung then
            bezahlt = HW.money.book(farmId, -a.anzahlung, "bank_fz_anzahlung") ~= 0
        end
        if not bezahlt then
            for _, vehicle in ipairs(vehicles) do pcall(function() vehicle:delete() end) end
            HW.log(B.ID, string.format("Hof %d: Anzahlung %d nicht buchbar - Fahrzeug zurueckgenommen, keine Finanzierung", farmId, a.anzahlung))
            HW.notifyTo(connection, farmId, "fenster", "hw_bank_fin_anzahlung")
            return
        end
        if angebot ~= nil then
            local okR = HW.vehicles.removeSale(angebot)
            HW.log(B.ID, string.format("Hof %d: Gebrauchtangebot aus der Liste des Haendlers genommen: %s", farmId, tostring(okR)))
        end
        local uid, name = HW.vehicles.identify(vehicles[1])
        st.fzNr = (st.fzNr or 0) + 1
        list[#list + 1] = { id = st.fzNr, uid = uid or "", name = name or tostring(args.xml), xml = xml, preis = preis,
            anzahlung = a.anzahlung, betrag = a.betrag, rest = a.betrag, zins100 = round(a.zins * 100), rate = a.rate,
            monate = monate, start = HW.month(), gezahlt = 0, verpasst = 0, offen = 0 }
        HW.log(B.ID, string.format("Hof %d: Finanzierung %d angenommen: %s%s, Preis %d, Anzahlung %d, Kredit %d, %d Monate, Zins %.2f, Rate %d",
            farmId, st.fzNr, tostring(name), gebraucht and " (gebraucht)" or "", preis, a.anzahlung, a.betrag, monate, a.zins, a.rate))
        HW.notifyTo(connection, farmId, "fenster", "hw_bank_fin_ja", tostring(name or ""), { geld = a.anzahlung }, { geld = a.rate }, monate)
        for _, vehicle in ipairs(vehicles) do HW.vehicles.fireBought(farmId, vehicle, preis / #vehicles) end
        B.sende(farmId)
    end, angebot)
    if not started then
        F.laeuft = nil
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
            -- die Restsumme sinkt nur, wenn wirklich gebucht wurde (Durchsicht M4)
            local zOk = z <= 0 or HW.money.book(farmId, -z, "bank_fz_zins") ~= 0
            local tOk = zOk and (tilgung <= 0 or HW.money.book(farmId, -tilgung, "bank_fz_tilgung") ~= 0)
            if zOk and tOk then
                f.rest = neu
                f.gezahlt = (f.gezahlt or 0) + 1
                f.offen = 0
                if f.pfand == 1 then
                    f.pfand = 0
                    HW.log(B.ID, string.format("Hof %d: Rate der Finanzierung %d bezahlt - die Bank holt das Fahrzeug nicht mehr ab", farmId, f.id))
                end
                if f.rest <= 0 then
                    bonus(st, farmId, f, "Finanzierung sauber abbezahlt")
                    HW.notify(farmId, "hinweis", "hw_bank_fin_fertig", tostring(f.name))
                    schliessen(farmId, st, i, "abbezahlt")
                end
            else
                HW.warnOnce("fzbuchung", string.format("Hof %d: Rate der Finanzierung %d nicht buchbar - Restsumme bleibt", farmId, f.id))
            end
        else
            -- Rate nicht abbuchbar: Zins laeuft auf die Restsumme auf, die Bonitaet leidet
            f.rest = f.rest + z
            f.verpasst = (f.verpasst or 0) + 1
            f.offen = (f.offen or 0) + 1
            B.scoreAendernHof(st, farmId, -(B.cfg("B9", "fzScoreVerpasst") or 10), "Rate der Finanzierung nicht abbuchbar")
            HW.log(B.ID, string.format("Hof %d: Rate der Finanzierung %d nicht abbuchbar (Konto %d, faellig %d, offen in Folge %d)", farmId, f.id,
                round(B.kontostand(farmId)), zahlung, f.offen))
            HW.notify(farmId, "wichtig", "hw_bank_fin_verpasst", tostring(f.name), { geld = zahlung })
            -- Folgen wie auf der Mahnleiter (Durchsicht S5, Zwangsversteigerung nach Vorgabe Alex 20.12.2026):
            -- zweite offene Rate in Folge = Mahnung und keine neue Finanzierung; dritte = Kreditsperre und letzte
            -- Warnung als Fenster; vierte (fzPfandRaten) = die Bank holt das Fahrzeug und versteigert es.
            local pfandAb = B.cfg("B9", "fzPfandRaten") or 4
            if f.offen == 2 then
                HW.notify(farmId, "wichtig", "hw_bank_fin_mahnung", tostring(f.name))
            elseif f.offen == 3 then
                if not st.sperre then
                    st.sperre = true
                    HW.log(B.ID, string.format("Hof %d: Kreditsperre (drei Raten der Finanzierung %d in Folge offen)", farmId, f.id))
                end
                HW.notify(farmId, "fenster", (pfandAb > 0 and f.uid ~= "") and "hw_bank_fin_sperre" or "hw_bank_fin_sperre_ohne", tostring(f.name))
            end
            if pfandAb > 0 and f.offen >= math.max(pfandAb, 3) and f.uid ~= "" and (f.pfand or 0) == 0 then
                f.pfand = 1
                HW.log(B.ID, string.format("Hof %d: Finanzierung %d: %d Raten in Folge offen - die Bank holt das Fahrzeug", farmId, f.id, f.offen))
            end
            if f.pfand == 1 then F.pfaenden(farmId, st, f) end
        end
    end
end

-- ------------------------------------------------------------------ Zwangsversteigerung (Server)
-- Vorgabe Alex (20.12.2026): Wird eine Finanzierung nicht bedient, holt die Bank das Fahrzeug und versteigert es
-- mit 50 % Verlust. Der Erloes wird gegen die Finanzierung gerechnet; der Rest bleibt als Schuld und wird mit
-- derselben Rate weiter abgezahlt (ohne Fahrzeug als Sicherheit).
-- f.pfand: 0 = nichts, 1 = die Bank will das Fahrzeug holen (wartet ggf., bis es frei ist), 2 = versteigert.
-- Besetzt, von einem Helfer gefahren, angehaengt oder mit angehaengtem Geraet: Die Bank wartet und versucht es jede
-- Minute wieder (onMinute) - nichts wird einem Spieler unter dem Hintern weggenommen. Ladung geht mit dem Fahrzeug.
-- Fahrzeug nicht mehr da: kein Erloes, die Schuld bleibt. Jeder Hof wird fuer sich behandelt.
-- Liefert true, wenn der Fall erledigt ist. UNGETESTET im Spiel (Entfernen des Fahrzeugs wie RedTape bei Leihmaschinen).
function F.pfaenden(farmId, st, f)
    if f.pfand ~= 1 then return true end
    local uid = f.uid
    local vehicle = uid ~= "" and HW.vehicles.find(farmId, uid) or nil
    if vehicle == nil then
        f.uid, f.pfand = "", 2
        HW.log(B.ID, string.format("Hof %d: Finanzierung %d: Fahrzeug %s nicht mehr da - nichts zu versteigern, Restschuld %d bleibt", farmId, f.id, tostring(uid), f.rest))
        HW.notify(farmId, "fenster", "hw_bank_fin_pfand_weg", tostring(f.name), { geld = f.rest })
        B.sende(farmId)
        return true
    end
    local belegt, grund = HW.vehicles.inUse(vehicle)
    if belegt then
        if not f.pfandGemeldet then
            f.pfandGemeldet = true
            HW.log(B.ID, string.format("Hof %d: Finanzierung %d: Fahrzeug gerade in Benutzung (%s) - die Bank wartet", farmId, f.id, tostring(grund)))
            HW.notify(farmId, "fenster", "hw_bank_fin_pfand_wartet", tostring(f.name))
        end
        return false
    end
    local wert = 0
    pcall(function() wert = math.floor(tonumber(vehicle:getSellPrice()) or 0) end)
    local erloes = round(wert * (100 - (B.cfg("B9", "fzPfandVerlust") or 50)) / 100)
    f.uid = ""          -- vor dem Entfernen: der Verkaufs-Zuhoerer der Bank darf hier keine Restsumme abbuchen
    HW.vehicles.fireSold(farmId, vehicle, 0)
    if not HW.vehicles.remove(vehicle) then
        f.uid = uid
        HW.warnOnce("pfand:" .. tostring(f.id), string.format("Hof %d: Finanzierung %d: Fahrzeug liess sich nicht entfernen - Versteigerung wird wiederholt", farmId, f.id))
        return false
    end
    f.pfand, f.pfandGemeldet = 2, nil
    local rest = f.rest
    f.rest = rest - erloes
    B.scoreAendernHof(st, farmId, -(B.cfg("B9", "fzScorePfand") or 20), "Fahrzeug von der Bank versteigert")
    HW.log(B.ID, string.format("Hof %d: Finanzierung %d: Fahrzeug versteigert: Wert %d, Erloes %d, Restschuld %d -> %d", farmId, f.id, wert, erloes, rest, math.max(0, f.rest)))
    if f.rest <= 0 then
        local ueber = -f.rest
        f.rest = 0
        if ueber > 0 then HW.money.book(farmId, ueber, "bank_fz_tilgung") end
        HW.notify(farmId, "fenster", "hw_bank_fin_pfand_fertig", tostring(f.name), { geld = erloes }, { geld = ueber })
        for i, g in ipairs(st.fz) do
            if g == f then schliessen(farmId, st, i, "Fahrzeug versteigert, Schuld gedeckt") break end
        end
    else
        HW.notify(farmId, "fenster", "hw_bank_fin_pfand", tostring(f.name), { geld = erloes }, { geld = f.rest })
    end
    B.sende(farmId)
    return true
end

-- S, jede Minute: Fahrzeuge holen, auf die die Bank noch wartet
function F.minute()
    for farmId, st in pairs(B.farms) do
        for _, f in ipairs(st.fz or {}) do
            if f.pfand == 1 then F.pfaenden(farmId, st, f) end
        end
    end
end

-- ------------------------------------------------------------------ Sondertilgung, Abloesen (Server)

function F.sonder(farmId, id, betrag)
    local f, index, list = finde(farmId, id)
    local _, st = F.liste(farmId)
    if f == nil then return false end
    -- nur gueltige, endliche Zahlen (Durchsicht S4: eine ungueltige Zahl rutschte durch alle Vergleiche)
    betrag = tonumber(betrag)
    if betrag == nil or betrag ~= betrag or betrag == math.huge then return false end
    betrag = math.min(round(betrag), f.rest)
    if betrag <= 0 then return false end
    if B.kontostand(farmId) < betrag then
        HW.notify(farmId, "hinweis", "hw_bank_fin_sonder_geld")
        return false
    end
    if HW.money.book(farmId, -betrag, "bank_fz_tilgung") == 0 then
        HW.log(B.ID, string.format("Hof %d: Sondertilgung %d auf Finanzierung %d nicht buchbar - Restsumme bleibt", farmId, betrag, f.id))
        return false
    end
    f.rest = f.rest - betrag
    HW.log(B.ID, string.format("Hof %d: Sondertilgung %d auf Finanzierung %d, Rest %d", farmId, betrag, f.id, f.rest))
    if f.rest <= 0 then
        bonus(st, farmId, f, "Finanzierung abgeloest")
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
-- erloes = geschaetzter Erloes MIT dem Faktor des Verkaufswegs (am Haendler mehr); fehlt er, der einfache Preis.
function F.verkaufFenster(vehicle, erloes)
    if vehicle == nil or not B.an("B9") then return nil end
    local farmId = HW.net.ownFarmId()
    local uid = HW.vehicles.identify(vehicle)
    local rest = nil
    if HW.isServer() then
        local f = zuFahrzeug(farmId, vehicle)       -- Einzelspieler / Host
        rest = f ~= nil and f.rest or nil
    else
        -- Spieler-PC: die Kennung (uniqueId) gibt es dort meist nicht - zuerst ueber die Objekt-Nummer suchen (Durchsicht S3)
        local sicht = B.client[farmId]
        local oid = HW.vehicles.objectId(vehicle)
        for key, e in pairs((sicht ~= nil and sicht.fz) or {}) do
            if type(e) == "table" and ((oid ~= nil and tonumber(e.oid) == oid) or (uid ~= nil and key == uid)) then
                rest = tonumber(e.rest)
            end
        end
    end
    if rest == nil or rest <= 0 then return nil end
    if type(erloes) ~= "number" then
        erloes = 0
        pcall(function() erloes = math.floor(tonumber(vehicle:getSellPrice()) or 0) end)
    end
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
    if rest > 0 and HW.money.book(farmId, -rest, "bank_fz_tilgung") == 0 then
        -- das Fahrzeug ist weg, die Schuld bleibt: ohne Sicherheit weiterfuehren statt sie zu erlassen
        f.uid = ""
        HW.log(B.ID, string.format("Hof %d: finanziertes Fahrzeug verkauft, Restsumme %d nicht buchbar - Finanzierung %d laeuft ohne Fahrzeug weiter", farmId, rest, f.id))
        B.sende(farmId)
        return
    end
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
        if f.pfand == 2 then zeilen[#zeilen + 1] = { "hw_bank_fin_z_pfand", "", "" } end
        if f.pfand == 1 then zeilen[#zeilen + 1] = { "hw_bank_fin_z_pfand_wartet", "", "" } end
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
        -- in der Zeile nur Name und Monatsrate (Lauf 0.3.95: mit der Restlaufzeit war sie abgeschnitten)
        rows[#rows + 1] = { f.name, { key = "hw_bank_fin_kurz", { geld = f.rate } }, "hw_bank_fin_text",
            eintrag = true, zeilen = zeilen, aktionen = aktionen }
    end
    -- ohne Finanzierung: sagen, wo man eine bekommt
    if st ~= nil and #rows == 0 then rows[1] = { "hw_bank_fin_keine", "", "" } end
    return rows
end

-- ------------------------------------------------------------------ Speichern, Laden, Abgleich, Abbau

local FELDER = { "id", "preis", "anzahlung", "betrag", "rest", "zins100", "rate", "monate", "start", "gezahlt", "verpasst", "offen", "pfand" }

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
        rechne = function(farmId, preis, pct, monate, gebraucht) return F.angebot(preis, pct, monate, (F.parameter(farmId, gebraucht))) end,
    })
    HW.vehicles.setSellCheck(B.ID, F.verkaufErlaubt)
    HW.vehicles.setSellConfirm(B.ID, F.verkaufFenster)
    HW.menu.registerSection(B.ID, { key = "bank:finanzierungen", reiter = "bank", titel = "hw_bank_fin_titel", gruppe = "hw_bank_fin_titel", rows = F.zeilen })
end
