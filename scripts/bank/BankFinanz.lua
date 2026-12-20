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
local Q = HWBankBonitaet

local F = {}
B.finanz = F

F.ANZAHLUNGEN = { 0, 10, 20, 30, 40, 50 }
F.LAUFZEITEN = { 12, 24, 36, 48, 60, 72, 84 }
F.SONDER = { 1000, 2500, 5000, 10000, 25000, 50000 }

local function round(x) return math.floor((tonumber(x) or 0) + 0.5) end

-- ------------------------------------------------------------------ Rechnen (rein, S und C gleich)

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

-- sauber = die Finanzierung ist ordentlich zu Ende gebracht (abbezahlt, abgeloest, mit Abloesung verkauft): Das merkt
-- sich die Akte. Nicht sauber: versteigert, Abbau.
local function schliessen(farmId, st, index, grund, sauber)
    local f = st.fz[index]
    table.remove(st.fz, index)
    if sauber and f.pfand ~= 2 then B.akte.beendet(farmId, st, f) end
    HW.log(B.ID, string.format("Hof %d: Finanzierung %d (%s) beendet: %s", farmId, f.id, tostring(f.name), grund))
end

F.schliessen = schliessen

-- Zahl der Finanzierungen mit Rueckstand
function F.offen(st)
    local n = 0
    for _, f in ipairs((st and st.fz) or {}) do
        if (f.rueck or 0) > 0 then n = n + 1 end
    end
    return n
end

-- ------------------------------------------------------------------ Pruefung (Server, ab 0.3.99)
-- Die Entscheidung trifft die reine Rechenlogik (BankBonitaet.lua: Q.pruefe) mit der Lage des Hofs (BankAkte.lua).
-- Hier: Fahrzeug und Preis des SERVERS bestimmen, Lage sammeln, Antwort in Worte fassen, bei Zusage ausliefern.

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

local function stufeGueltig(pct, monate)
    for _, a in ipairs(F.ANZAHLUNGEN) do
        for _, m in ipairs(F.LAUFZEITEN) do
            if a == pct and m == monate then return true end
        end
    end
    return false
end

-- Fahrzeug, Preis, Ausstattung und Verkaufswert aus Sicht des Servers.
-- Liefert fzg = { item, xml, preis, cfg, angebot, gebraucht, wert, wertQuelle } oder nil, textschluessel, grund.
function F.fahrzeug(farmId, args)
    if type(args.xml) ~= "string" then return nil, "hw_bank_fin_fehler", "Eingabe" end
    local item = HW.vehicles.resolveItem(args.xml)
    if item == nil then return nil, "hw_bank_fin_unbekannt", "Fahrzeug im Laden des Servers nicht gefunden: " .. tostring(args.xml) end
    local gebraucht = type(args.sale) == "table"
    local preis, cfg, angebot = nil, nil, nil
    if gebraucht then
        -- Gebrauchtangebot: Preis, Ausstattung und Zustand kommen aus dem Angebot des SERVERS
        angebot = HW.vehicles.findSale(item, args.sale)
        if angebot == nil then return nil, "hw_bank_fin_angebot_weg", "Gebrauchtangebot nicht (mehr) da" end
        preis = round(angebot.price)
        cfg = HW.vehicles.saleConfig(angebot, item)
    else
        -- Neufahrzeug: Ausstattung der Form nach pruefen, Unbekanntes weglassen, Preis selbst rechnen
        local roh = type(args.cfg) == "table" and args.cfg or {}
        if not HW.vehicles.configOk(item, roh) then return nil, "hw_bank_fin_geaendert", "Ausstattung nicht lesbar" end
        local weg
        cfg, weg = HW.vehicles.configClean(item, roh)
        if #weg > 0 and not args.leise then
            HW.log(B.ID, string.format("Hof %d: Ausstattung, die der Server an %s nicht kennt, weggelassen: %s", farmId, tostring(args.xml), table.concat(weg, ", ")))
        end
        local grund
        preis, item, grund = HW.vehicles.priceOf(args.xml, cfg, true)
        if preis == nil then return nil, "hw_bank_fin_geaendert", "Preis nicht berechenbar (" .. tostring(grund) .. ")" end
    end
    if preis == nil or preis <= 0 then return nil, "hw_bank_fin_unbekannt", "kein Preis" end
    if args.preis ~= nil and math.abs((tonumber(args.preis) or -1e9) - preis) > 1 then
        return nil, "hw_bank_fin_geaendert", string.format("Preis weicht ab: gezeigt %s, Server %d", tostring(args.preis), preis)
    end
    -- Verkaufswert direkt nach dem Kauf: daraus rechnet die Bank ihre Sicherheit. Gebraucht: Neupreis als Grundlage,
    -- Alter und Betriebsstunden des Angebots; nie mehr als der bezahlte Preis.
    local neupreis = preis
    if gebraucht then neupreis = HW.vehicles.priceOf(item.xmlFilename or args.xml, cfg) or tonumber(item.price) or preis end
    local wert, quelle = HW.vehicles.sellValue(item, neupreis, angebot), "Spiel"
    if wert == nil then
        wert, quelle = preis * (B.cfg("B6", "bon_wertAnnahme") or 85) / 100, "Annahme"
    end
    wert = math.min(round(wert), preis)
    return { item = item, xml = item.xmlFilename or args.xml, preis = preis, cfg = cfg, angebot = angebot, gebraucht = gebraucht,
        wert = wert, wertQuelle = quelle }
end

-- Entscheidung der Bank fuer eine Wahl. Liefert r (Q.pruefe), b (Akte).
function F.entscheide(farmId, st, fzg, pct, monate)
    local mgr = B.manager()
    local monat = HW.month()
    local b, l, p = B.akte.rechne(farmId, st, mgr, monat, false)
    local r = Q.pruefe({
        preis = fzg.preis, pct = pct, monate = monate, gebraucht = fzg.gebraucht, wertNeu = fzg.wert,
        stufe = b.stufe, n = b.n, sperre = B.akte.sperre(st), mahnStufe = st.mahn ~= nil and st.mahn.stufe or 0,
        auswegZahl = B.akte.auswegZahl(farmId, st), basisZins = B.basisZins(mgr) or 3.5,
        H = l.H, vertraege = l.vertraege, R = l.R, dispo = l.dispo, umsatz = l.umsatz, q = l.q,
        z1 = Q.zufall(b.saat, farmId, "", monat, "kulanz"), z2 = Q.zufall(b.saat, farmId, fzg.xml, monat, "gegen"),
        anzahlungen = F.ANZAHLUNGEN, laufzeiten = F.LAUFZEITEN,
    }, p)
    return r, b
end

-- Antwort der Bank als Text-Zelle (Textschluessel mit Platzhaltern; der Spieler-PC setzt sie in seiner Sprache zusammen).
-- Keine Zahl der Bank - nur das Angebot selbst.
function F.antwortText(r)
    if r.art == "zusage" then
        if r.ausweg then return { key = "hw_bank_bon_z_ausweg" } end
        if r.kulanz then return { key = "hw_bank_bon_z_kulanz" } end
        return { key = "hw_bank_bon_z_ok" }
    end
    if r.art == "gegen" then
        local andereLaufzeit = r.monate ~= r.wahl.monate
        if r.ausweg then
            if andereLaufzeit then return { key = "hw_bank_bon_a_ausweg_lz", r.monate, r.pct } end
            return { key = "hw_bank_bon_a_ausweg", r.pct }
        end
        if andereLaufzeit then return { key = "hw_bank_bon_a_lz", r.monate, r.pct } end
        return { key = "hw_bank_bon_a_anz", r.pct }
    end
    local knapp = r.knapp and "hw_bank_bon_knapp" or "hw_bank_bon_deutlich"
    local zellen = {}
    for i, g in ipairs(r.gruende) do zellen[i] = { key = "hw_bank_bon_g_" .. g, knapp } end
    if #zellen >= 2 then return { key = "hw_bank_bon_zwei", zellen[1], zellen[2] } end
    return zellen[1] or { key = "hw_bank_fin_nein" }
end

local AMPEL = { zusage = "gruen", gegen = "gelb", nein = "rot" }

-- Vorab-Auskunft fuers Kauffenster: kostet nichts, zaehlt nirgends. Antwort geht nur an den Spieler, der fragt.
-- args = { xml, anzahlung, monate, cfg [, preis, sale, nr] }
function F.auskunft(farmId, args, connection)
    if not HW.isServer() then return false end
    local antwort = { nr = tonumber(args.nr) or 0, ampel = "rot" }
    local ok, err = pcall(function()
        local pct, monate = tonumber(args.anzahlung), tonumber(args.monate)
        if not B.an("B9") then antwort.text = { key = "hw_bank_fin_aus" } return end
        if not HW.net.hasPermission(connection, farmId, "BUY_VEHICLE") then antwort.text = { key = "hw_bank_fin_recht" } return end
        if not stufeGueltig(pct, monate) then antwort.text = { key = "hw_bank_fin_fehler" } return end
        args.leise = true
        local fzg, key = F.fahrzeug(farmId, args)
        if fzg == nil then antwort.text = { key = key } return end
        if not HW.vehicles.rulesAllow(farmId, fzg.item) then antwort.text = { key = "hw_bank_fin_regeln" } return end
        local _, st = F.liste(farmId)
        local r = F.entscheide(farmId, st, fzg, pct, monate)
        local w = r.wahl
        local _, summe = F.plan(w.betrag, w.zins, w.rate)
        antwort.ampel = AMPEL[r.art] or "rot"
        antwort.text = F.antwortText(r)
        antwort.anzahlung, antwort.betrag, antwort.zins, antwort.rate, antwort.gebuehr = w.anzahlung, w.betrag, w.zins, w.rate, w.gebuehr
        antwort.gesamt = w.anzahlung + summe + w.gebuehr
        -- Zusage, aber Anzahlung und Gebuehr sind nicht gedeckt: das sagt schon die Auskunft (Durchsicht K3)
        if r.art == "zusage" and B.kontostand(farmId) < w.anzahlung + w.gebuehr then
            antwort.ampel, antwort.text = "rot", { key = "hw_bank_fin_anzahlung" }
        end
    end)
    if not ok then
        HW.warnOnce("fzauskunft", "Vorab-Auskunft wirft: " .. tostring(err))
        antwort.text = { key = "hw_bank_fin_fehler" }
    end
    HW.net.reply(connection, farmId, "fz_auskunft", antwort)
    return true
end

-- Antworten der Bank auf einen Antrag gehen als Fenster mit OK an den Spieler, der gefragt hat (F.conn)
local function ablehnen(farmId, key, grund, ...)
    HW.log(B.ID, string.format("Hof %d: Finanzierung abgelehnt (%s)", farmId, grund))
    HW.notifyTo(F.conn, farmId, "fenster", key, ...)
    return false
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
    -- jeder mit dem Hof-Recht "Fahrzeuge kaufen" darf finanzieren (Entscheidung Alex 20.12.2026)
    if not HW.net.hasPermission(connection, farmId, "BUY_VEHICLE") then return ablehnen(farmId, "hw_bank_fin_recht", "kein Recht 'Fahrzeuge kaufen' im Hof") end
    local list, st = F.liste(farmId)
    local pct, monate = tonumber(args.anzahlung), tonumber(args.monate)
    if not stufeGueltig(pct, monate) then return ablehnen(farmId, "hw_bank_fin_fehler", "Eingabe") end
    if laeuft() then return ablehnen(farmId, "hw_bank_fin_wartet", "Auslieferung laeuft") end
    local fzg, key, grund = F.fahrzeug(farmId, args)
    if fzg == nil then
        if key == "hw_bank_fin_geaendert" then B.sende(farmId) end
        return ablehnen(farmId, key, grund)
    end
    local preis, gebraucht = fzg.preis, fzg.gebraucht
    -- Kaufsperre der Serverregeln gilt auch hier (nur gelesen, ServerRules bleibt unveraendert)
    if not HW.vehicles.rulesAllow(farmId, fzg.item) then return ablehnen(farmId, "hw_bank_fin_regeln", "Serverregeln sperren den Kauf") end

    local r, b = F.entscheide(farmId, st, fzg, pct, monate)
    -- Messwert fuers Regelwerk und nachvollziehbare Entscheidung: steht NUR im Server-Log
    HW.log(B.ID, string.format("Hof %d: Antrag %s%s: Preis %d, Verkaufswert %d (%.0f %% vom Preis, Quelle %s), %d %% Anzahlung, %d Monate, Einstufung %s, Auslastung %.1f %% bei Grenze %.0f %% -> %s%s%s%s [%s]",
        farmId, tostring(fzg.xml), gebraucht and " (gebraucht)" or "", preis, fzg.wert, fzg.wert / preis * 100, fzg.wertQuelle, pct, monate,
        Q.NOTEN[b.stufe + 1], r.A == math.huge and 999 or r.A * 100, r.grenze * 100, r.art, r.ausweg and " (kleines Geschaeft)" or "",
        r.kulanz and " (Kulanz)" or "", r.stumm and " (Gegenangebot nicht genannt)" or "", table.concat(r.gruende, ", ")))
    -- der Spieler hat eine Rate gesehen: rechnet der Server anders (veralteter Stand), ablehnen
    if args.rate ~= nil and tonumber(args.rate) ~= r.wahl.rate then
        B.sende(farmId)
        HW.log(B.ID, string.format("Hof %d: Angebot weicht ab: gezeigt Rate %s, Server Rate %d", farmId, tostring(args.rate), r.wahl.rate))
        return ablehnen(farmId, "hw_bank_fin_geaendert", "Angebot weicht ab")
    end
    if r.art ~= "zusage" then
        return ablehnen(farmId, "hw_bank_bon_eins", r.art == "gegen" and "Gegenangebot" or "Ablehnung", F.antwortText(r))
    end
    local a = r
    -- haette die Bank ohne die Ruecklage (Festgeld) abgelehnt? Dann merkt sich der Vertrag das (Regelwerk Abschnitt 9)
    local brauchte = 0
    if B.festgeldSumme(st) > 0 then
        local alt = st.festgeld
        st.festgeld = {}
        local okO, ohne = pcall(F.entscheide, farmId, st, fzg, pct, monate)
        st.festgeld = alt
        if okO and ohne.art ~= "zusage" then brauchte = 1 end
        B.akte.rechne(farmId, st, B.manager(), HW.month(), false)
    end
    if B.kontostand(farmId) < a.anzahlung + a.gebuehr then return ablehnen(farmId, "hw_bank_fin_anzahlung", "Anzahlung und Gebuehr nicht gedeckt") end

    -- angenommen: Fahrzeug beim Haendler bereitstellen; gebucht wird erst, wenn es wirklich da ist
    F.laeuft = g_time or 0
    local xml = fzg.xml
    local angebot = fzg.angebot
    local wer, werId = HW.net.userOf(connection)
    local started = HW.vehicles.deliver(farmId, xml, fzg.cfg, function(ok, vehicles)
        F.laeuft = nil
        if not ok then
            HW.log(B.ID, string.format("Hof %d: Finanzierung angenommen, aber das Fahrzeug liess sich nicht bereitstellen", farmId))
            HW.notifyTo(connection, farmId, "fenster", "hw_bank_fin_kein_platz")
            return
        end
        -- waehrend das Fahrzeug lud, kann der Hof Geld ausgegeben haben; und die Buchung selbst kann scheitern.
        -- Ohne bezahlte Anzahlung gibt es kein Fahrzeug (Durchsicht M4).
        local bezahlt = a.anzahlung <= 0
        if not bezahlt and B.kontostand(farmId) >= a.anzahlung + a.gebuehr then
            bezahlt = HW.money.book(farmId, -a.anzahlung, "bank_fz_anzahlung") ~= 0
        end
        if not bezahlt then
            for _, vehicle in ipairs(vehicles) do pcall(function() vehicle:delete() end) end
            HW.log(B.ID, string.format("Hof %d: Anzahlung %d nicht buchbar - Fahrzeug zurueckgenommen, keine Finanzierung", farmId, a.anzahlung))
            HW.notifyTo(connection, farmId, "fenster", "hw_bank_fin_anzahlung")
            return
        end
        local gebuehr = 0
        if a.gebuehr > 0 then gebuehr = -HW.money.book(farmId, -a.gebuehr, "bank_fz_gebuehr") end
        if angebot ~= nil then
            local okR = HW.vehicles.removeSale(angebot)
            HW.log(B.ID, string.format("Hof %d: Gebrauchtangebot aus der Liste des Haendlers genommen: %s", farmId, tostring(okR)))
        end
        local uid, name = HW.vehicles.identify(vehicles[1])
        st.fzNr = (st.fzNr or 0) + 1
        list[#list + 1] = { id = st.fzNr, uid = uid or "", name = name or tostring(args.xml), xml = xml, preis = preis,
            anzahlung = a.anzahlung, betrag = a.betrag, rest = a.betrag, zins100 = round(a.zins * 100), rate = a.rate,
            monate = monate, start = HW.month(), gezahlt = 0, verpasst = 0, offen = 0, ausweg = a.ausweg and 1 or 0,
            rueck = 0, plan = 0, pause = 0, gespraech = 0, brauchte = brauchte, wer = wer, werId = werId }
        B.akte.vertrag(farmId, st, a.ausweg)
        local gemessen = 0
        for _, vehicle in ipairs(vehicles) do gemessen = gemessen + HW.vehicles.valueOf(vehicle) end
        HW.log(B.ID, string.format("Hof %d: Finanzierung %d angenommen: %s%s, Preis %d, Anzahlung %d, Kredit %d, %d Monate, Zins %.2f, Rate %d, Gebuehr %d, abgeschlossen von '%s'",
            farmId, st.fzNr, tostring(name), gebraucht and " (gebraucht)" or "", preis, a.anzahlung, a.betrag, monate, a.zins, a.rate, gebuehr, tostring(wer)))
        HW.log(B.ID, string.format("Hof %d: Messwert: Verkaufswert des gelieferten Fahrzeugs laut Spiel %d = %.0f %% vom Preis (vorher gerechnet: %d)",
            farmId, gemessen, gemessen / math.max(1, preis) * 100, fzg.wert))
        B.post.brief(farmId, st, { key = "hw_bank_post_zusage", tostring(name or ""), { geld = a.rate }, monate })
        HW.notifyTo(connection, farmId, "fenster", "hw_bank_fin_ja", tostring(name or ""), { geld = a.anzahlung }, { geld = a.rate }, monate, { geld = gebuehr },
            F.antwortText(r))
        for _, vehicle in ipairs(vehicles) do HW.vehicles.fireBought(farmId, vehicle, preis / #vehicles) end
        B.sende(farmId)
    end, angebot)
    if not started then
        F.laeuft = nil
        return ablehnen(farmId, "hw_bank_fin_fehler", "Auslieferung nicht gestartet")
    end
    return true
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
    -- Rueckstand inzwischen ausgeglichen (gezahlt, eingezogen, gestreckt): die Bank holt nichts mehr (Durchsicht S1)
    if (f.rueck or 0) <= 0 then
        f.pfand, f.pfandGemeldet = 0, nil
        HW.log(B.ID, string.format("Hof %d: Finanzierung %d: Rueckstand ausgeglichen - die Bank holt das Fahrzeug nicht mehr", farmId, f.id))
        B.sende(farmId)
        return true
    end
    local uid = f.uid
    local vehicle = uid ~= "" and HW.vehicles.find(farmId, uid) or nil
    if vehicle == nil then
        -- ein einzelner Fehltreffer heisst noch nicht "weg" (beim Umbau in der Werkstatt ist das Fahrzeug kurz nicht zu
        -- finden): erst nach drei Versuchen in Folge aufgeben (Durchsicht K12)
        f.fehlt = (f.fehlt or 0) + 1
        if f.fehlt < 3 then return false end
        f.fehlt = nil
        f.uid, f.pfand, f.plan = "", 2, 1
        B.akte.kuendigung(farmId, st)
        HW.log(B.ID, string.format("Hof %d: Finanzierung %d: Fahrzeug %s nicht mehr da - nichts zu versteigern, Restschuld %d bleibt", farmId, f.id, tostring(uid), f.rest))
        HW.notify(farmId, "fenster", "hw_bank_fin_pfand_weg", tostring(f.name), { geld = f.rest })
        B.sende(farmId)
        return true
    end
    f.fehlt = nil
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
    local name, restVor = tostring(f.name), f.rest
    B.akte.kuendigung(farmId, st)      -- erst die Kuendigung hinterlaesst einen Eintrag (Entscheidung Alex 20.12.2026)
    local rest, ueber = B.verzug.nachVerwertung(farmId, st, f, erloes, "Fahrzeug versteigert", true)
    HW.log(B.ID, string.format("Hof %d: Finanzierung %d: Fahrzeug versteigert: Wert %d, Erloes %d, Restschuld %d -> %d", farmId, f.id, wert, erloes, restVor, rest))
    if rest <= 0 then
        HW.notify(farmId, "fenster", "hw_bank_fin_pfand_fertig", name, { geld = erloes }, { geld = ueber })
        B.post.brief(farmId, st, { key = "hw_bank_fin_pfand_fertig", name, { geld = erloes }, { geld = ueber } })
    else
        HW.notify(farmId, "fenster", "hw_bank_fin_pfand", name, { geld = erloes }, { geld = rest })
        B.post.brief(farmId, st, { key = "hw_bank_fin_pfand", name, { geld = erloes }, { geld = rest } })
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
    -- die Zahlung tilgt zuerst den Rueckstand; er ist nie groesser als die Restsumme (Durchsicht S3)
    f.rueck = math.max(0, (f.rueck or 0) - betrag)
    B.verzug.kappen(f)
    HW.log(B.ID, string.format("Hof %d: Sondertilgung %d auf Finanzierung %d, Rest %d", farmId, betrag, f.id, f.rest))
    if f.rest <= 0 then
        HW.notify(farmId, "hinweis", "hw_bank_fin_fertig", tostring(f.name))
        schliessen(farmId, st, index, "abgeloest", true)
    else
        local monate = F.plan(f.rest, f.zins100 / 100, f.rate)
        HW.notify(farmId, "hinweis", "hw_bank_fin_sonder_ok", { geld = betrag }, { geld = f.rest }, monate)
    end
    B.verzug.pruefeFrei(farmId, st)        -- nichts mehr offen: Mahnstufe und Sperre fallen sofort (Durchsicht M1)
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
    schliessen(farmId, st, index, "Fahrzeug verkauft", true)
    B.verzug.pruefeFrei(farmId, st)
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
        if (f.wer or "") ~= "" then zeilen[#zeilen + 1] = { "hw_bank_fin_z_wer", f.wer, "" } end
        if (f.ausweg or 0) == 1 then zeilen[#zeilen + 1] = { "hw_bank_fin_z_ausweg", "", "" } end
        if (f.rueck or 0) > 0 then zeilen[#zeilen + 1] = { "hw_bank_fin_z_rueck", { geld = f.rueck }, "" } end
        if (f.plan or 0) == 1 then zeilen[#zeilen + 1] = { "hw_bank_fin_z_plan", "", "" } end
        if (f.pause or 0) > 0 then zeilen[#zeilen + 1] = { "hw_bank_fin_z_pause", f.pause, "" } end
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
            zeilen[#zeilen + 1] = { text = "hw_bank_k_verkauf", kopf = true }
            zeilen[#zeilen + 1] = { "hw_bank_fin_z_verkauf", { geld = erloes }, "" }
            -- was Rueckgabe und Bankgespraech bedeuten, bevor man drueckt (Durchsicht K1)
            if B.verzug.stufe(st) <= 3 then
                zeilen[#zeilen + 1] = { "hw_bank_fin_z_rueckgabe_info", { geld = round(erloes * (B.cfg("B7", "rueckgabeAnteil") or 70) / 100) }, "" }
            end
            zeilen[#zeilen + 1] = { diff >= 0 and "hw_bank_fin_z_verkauf_plus" or "hw_bank_fin_z_verkauf_minus", { geld = math.abs(diff) }, "" }
        end
        local aktionen = { { name = "fz_abloesen", titel = "hw_bank_fin_btn_abloesen", args = { id = f.id }, confirm = true } }
        if #sonder > 0 then
            table.insert(aktionen, 1, { name = "fz_sonder", titel = "hw_bank_fin_btn_sonder", args = { id = f.id }, confirm = false,
                wahl = { { name = "betrag", titel = "hw_bank_fin_sonder_frage", werte = sonder, geld = true } } })
        end
        if (f.rueck or 0) > 0 then
            table.insert(aktionen, 1, { name = "fz_rueckstand", titel = "hw_bank_fin_btn_rueckstand", args = { id = f.id }, confirm = true })
        end
        if (f.plan or 0) ~= 1 and (f.gespraech or 0) ~= 1 and B.verzug.stufe(st) <= 2 then
            zeilen[#zeilen + 1] = { "hw_bank_fin_z_gespraech_info", "", "" }
            -- mit der Bank reden, einmal je Vertrag: Pause oder laengere Laufzeit
            aktionen[#aktionen + 1] = { name = "fz_pause", titel = "hw_bank_fin_btn_pause", args = { id = f.id }, confirm = true }
            aktionen[#aktionen + 1] = { name = "fz_strecken", titel = "hw_bank_fin_btn_strecken", args = { id = f.id }, confirm = true }
        end
        if (f.uid or "") ~= "" and B.verzug.stufe(st) <= 3 then
            aktionen[#aktionen + 1] = { name = "fz_rueckgabe", titel = "hw_bank_fin_btn_rueckgabe", args = { id = f.id }, confirm = true }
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

local FELDER = { "id", "preis", "anzahlung", "betrag", "rest", "zins100", "rate", "monate", "start", "gezahlt", "verpasst", "offen", "pfand", "ausweg", "rueck", "plan", "pause", "gespraech", "brauchte" }

function F.save(xml, key, st)
    setXMLInt(xml, key .. "#fzNr", st.fzNr or 0)
    for i, f in ipairs(st.fz or {}) do
        local k = string.format("%s.finanzierung(%d)", key, i - 1)
        for _, name in ipairs(FELDER) do setXMLInt(xml, k .. "#" .. name, round(f[name])) end
        setXMLString(xml, k .. "#uid", tostring(f.uid or ""))
        setXMLString(xml, k .. "#name", tostring(f.name or ""))
        setXMLString(xml, k .. "#xml", tostring(f.xml or ""))
        setXMLString(xml, k .. "#wer", tostring(f.wer or ""))
        setXMLString(xml, k .. "#werId", tostring(f.werId or ""))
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
        f.wer = getXMLString(xml, k .. "#wer") or ""
        f.werId = getXMLString(xml, k .. "#werId") or ""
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
        auskunft = "fz_auskunft",        -- Zins, Rate und Antwort der Bank kommen vom Server (Vorab-Auskunft)
    })
    HW.vehicles.setSellCheck(B.ID, F.verkaufErlaubt)
    HW.vehicles.setSellConfirm(B.ID, F.verkaufFenster)
    HW.menu.registerSection(B.ID, { key = "bank:finanzierungen", reiter = "bank", titel = "hw_bank_fin_titel", gruppe = "hw_bank_fin_titel", rows = F.zeilen })
end
