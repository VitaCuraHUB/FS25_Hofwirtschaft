-- FS25_Hofwirtschaft - Bank (Modul 4): Fahrzeugfinanzierung (ab 0.3.91, seit 1.0 ueber den Originalkauf des Spiels).
-- Vorgaben von Alex:
--   * Knopf "Finanzieren" im Kauffenster: Anzahlung und Laufzeit waehlen; der Zins haengt von Anzahlung, Laufzeit
--     und Bonitaet ab; Rate und Gesamtzahlung stehen dabei.
--   * Weg B: Die Bank schreibt "Preis minus Anzahlung" gut (Vorschuss), dann kauft der Spieler-PC ganz normal im Laden
--     (Farbe, Kennzeichen, Ausstattung). Kommt der Kauf nicht zustande, holt die Bank den Vorschuss zurueck.
--   * Der Kredit gehoert der Hofwirtschaft und ist getrennt vom Hofkredit. Das Fahrzeug ist die Sicherheit.
--   * Uebersicht je Fahrzeug: Rate, Restlaufzeit, Restsumme; Sondertilgung oder komplett abloesen.
--   * Zinsen laufen auf die Restsumme. Nach einer Sondertilgung bleibt die RATE gleich, die LAUFZEIT wird kuerzer.
--   * Verkauf nur mit Zustimmung der Bank: Erloes und Konto muessen die Restsumme decken, sonst kein Verkauf.
--   * Die Haushaltspruefung bleibt verdeckt (MODULE-ANLEITUNG 7.2): keine Zahl der Regel in Texten oder Zeilen.
-- Zustand je Hof: st.fz = Liste { id, uid, name, xml, preis, anzahlung, betrag, rest, zins100, rate, monate,
--                                 start, gezahlt, verpasst, rueck, rueckZins, plan, ... } (Geld in ganzen Euro,
--                                 zins100 = Zins x 100)
-- Spieltests: Pruefbefehle 137 bis 175, 495 bis 622, 649 bis 659 und 701 bis 710 (Dedicated Server und Bild); mit echtem zweiten PC noch offen.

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

-- so viel Rundungsrest geht in der Rate davor mit (bis 1 % der Rate), sonst haengte die Laufzeit einen Monat an
function F.restKlein(rate)
    return math.max(2, math.floor((tonumber(rate) or 0) / 100))
end

-- ein Monat: Zins auf die Restsumme, der Rest der Rate tilgt. Liefert zins, tilgung, zahlung, restNeu.
-- Bleibt nur ein kleiner Rundungsrest (F.restKlein), geht er in dieser Rate mit (sonst kaeme ein Monat extra).
function F.monatsschritt(rest, zins, rate)
    local z = round(rest * zins / 100 / 12)
    local zahlung = math.min(rate, rest + z)
    local tilgung = zahlung - z
    if tilgung < 0 then tilgung = 0 end
    if tilgung > 0 and rest - tilgung <= F.restKlein(rate) then
        tilgung, zahlung = rest, rest + z
    end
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
-- sich die Akte. Nicht sauber: versteigert, Restschuldplan, Abbau.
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

-- ------------------------------------------------------------------ Pruefung (Server)
-- Die Entscheidung trifft die reine Rechenlogik (BankBonitaet.lua: Q.pruefe) mit der Lage des Hofs (BankAkte.lua).
-- Hier: Fahrzeug und Preis des SERVERS bestimmen, Lage sammeln, Antwort in Worte fassen, bei Zusage Vorschuss oeffnen.

local function stufeGueltig(pct, monate)
    for _, a in ipairs(F.ANZAHLUNGEN) do
        for _, m in ipairs(F.LAUFZEITEN) do
            if a == pct and m == monate then return true end
        end
    end
    return false
end

-- Fahrzeug, Preis, Ausstattung und Verkaufswert aus Sicht des Servers. Die Ausstattung ist die des Kauffensters (auch
-- beim Gebrauchten: Aufruestung), der Preis der, den das Spiel beim Kauf rechnet.
-- Liefert fzg = { item, xml, preis, cfg, angebot, gebraucht, wert, wertQuelle } oder nil, textschluessel, grund.
function F.fahrzeug(farmId, args)
    if type(args.xml) ~= "string" then return nil, "hw_bank_fin_fehler", "Eingabe" end
    local item = HW.vehicles.resolveItem(args.xml)
    if item == nil then return nil, "hw_bank_fin_unbekannt", "Fahrzeug im Laden des Servers nicht gefunden: " .. tostring(args.xml) end
    local gebraucht = type(args.sale) == "table"
    local angebot = nil
    if gebraucht then
        angebot = HW.vehicles.findSale(item, args.sale)
        if angebot == nil then return nil, "hw_bank_fin_angebot_weg", "Gebrauchtangebot nicht (mehr) da" end
    end
    -- Ausstattung der Form nach pruefen, Unbekanntes weglassen, Preis selbst rechnen
    local roh = type(args.cfg) == "table" and args.cfg or {}
    if not HW.vehicles.configOk(item, roh) then return nil, "hw_bank_fin_geaendert", "Ausstattung nicht lesbar" end
    local cfg, weg = HW.vehicles.configClean(item, roh)
    if #weg > 0 and not args.leise then
        HW.log(B.ID, string.format("Hof %d: Ausstattung, die der Server an %s nicht kennt, weggelassen: %s", farmId, tostring(args.xml), table.concat(weg, ", ")))
    end
    local preis, gefunden, grund = HW.vehicles.priceOf(args.xml, cfg, true, angebot)
    if preis == nil then return nil, "hw_bank_fin_geaendert", "Preis nicht berechenbar (" .. tostring(grund) .. ")" end
    item = gefunden
    if preis <= 0 then return nil, "hw_bank_fin_unbekannt", "kein Preis" end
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

-- Entscheidung der Bank fuer eine Wahl. Liefert r (Q.pruefe), b (Akte), pause (tilgungsfreie Monate, 0 = keine).
function F.entscheide(farmId, st, fzg, pct, monate)
    local mgr = B.manager()
    local monat = HW.month()
    local b, l, p = B.akte.rechne(farmId, st, mgr, monat, false)
    local pause = 0
    p, pause = B.gruender.fuerMaschinen(farmId, st, p)
    local r = Q.pruefe({
        preis = fzg.preis, pct = pct, monate = monate, gebraucht = fzg.gebraucht, wertNeu = fzg.wert,
        stufe = b.stufe, n = b.n, sperre = B.akte.sperre(st), mahnStufe = st.mahn ~= nil and st.mahn.stufe or 0,
        auswegZahl = B.akte.auswegZahl(farmId, st), basisZins = B.basisZins(mgr) or 3.5,
        H = l.H, vertraege = l.vertraege, maschinen = l.maschinen, R = l.R, dispo = l.dispo, umsatz = l.umsatz, q = l.q, schulden = l.schulden,
        maschSchulden = l.maschSchulden, deckelStufe = B.akte.deckelStufe(b), zweckfremd = l.zweckfremd,
        zweites = B.darlehen ~= nil and B.darlehen.zweitesKlein(st),
        z1 = Q.zufall(b.saat, farmId, "", monat, "kulanz"), z2 = Q.zufall(b.saat, farmId, fzg.xml, monat, "gegen"),
        anzahlungen = F.ANZAHLUNGEN, laufzeiten = F.LAUFZEITEN,
    }, p)
    return r, b, pause
end

-- Zins eines tilgungsfreien Monats (derselbe Schritt wie im Monatseinzug)
function F.zinsMonat(rest, zins)
    return round(rest * zins / 100 / 12)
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
    for i, g in ipairs(r.gruende) do
        local key, wert = Q.GRUND_KEY[g] or ("hw_bank_bon_g_" .. g), knapp
        -- bei diesen Gruenden steht ein Euro-Betrag im Text
        if g == "zweckfremd" then
            wert = { geld = r.zweckfremd }
        elseif g == "schulden" then
            if (r.frei or 0) > 0 then wert = { geld = r.frei } else key = key .. "_null" end
        end
        zellen[i] = { key = key, wert }
    end
    local zelle = zellen[1] or { key = "hw_bank_fin_nein" }
    if #zellen >= 2 then zelle = { key = "hw_bank_bon_zwei", zellen[1], zellen[2] } end
    -- ohne genanntes Gegenangebot: sagen, dass andere Zahlen anders ausgehen koennen
    if r.stumm then return { key = "hw_bank_bon_mehr", zelle, "hw_bank_bon_stumm" } end
    return zelle
end

local AMPEL = { zusage = "gruen", gegen = "gelb", nein = "rot" }

-- S: was beim Kauf sofort vom Konto geht: Anzahlung, Gebuehr der Bank und die Liefergebuehr einer Liefer-Mod (die
-- bucht das Spiel erst nach dem Kauf - gedeckt sein muss sie trotzdem). w = { anzahlung, gebuehr }
function F.sofort(w, preis)
    return w.anzahlung + w.gebuehr + HW.shop.lieferGebuehr(preis, HW.shop.lieferStand())
end

-- "Du brauchst jetzt X, du hast Y" (Betraege des Angebots, keine Zahl der Bank). w = { pct, anzahlung, gebuehr }
function F.geldText(farmId, w, preis)
    local konto = B.kontostand(farmId)
    local noetig = F.sofort(w, preis)
    local key = ((w.pct or 0) > 0 and konto >= noetig - w.anzahlung) and "hw_bank_fin_anzahlung" or "hw_bank_fin_anzahlung_ohne"
    return { key = key, { geld = noetig }, { geld = round(konto) } }
end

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
        if B.gruender.nurEins(farmId, st, "fz") then antwort.text = { key = "hw_bank_gr_nur_eins_fz" } return end
        local r, _, pause = F.entscheide(farmId, st, fzg, pct, monate)
        local w = r.wahl
        local _, summe = F.plan(w.betrag, w.zins, w.rate)
        if (pause or 0) > 0 then       -- Gruender: erst nur Zinsen, dann die Rate; die Laufzeit verlaengert sich um die Pause
            antwort.pause, antwort.zinsRate = pause, F.zinsMonat(w.betrag, w.zins)
            summe = summe + pause * antwort.zinsRate
        end
        antwort.ampel = AMPEL[r.art] or "rot"
        antwort.text = F.antwortText(r)
        if r.art == "zusage" then antwort.text = B.gruender.mitWarnung(farmId, st, antwort.text) end
        if r.art == "gegen" then antwort.gegenPct, antwort.gegenMonate = r.pct, r.monate end
        antwort.anzahlung, antwort.betrag, antwort.zins, antwort.rate, antwort.gebuehr = w.anzahlung, w.betrag, w.zins, w.rate, w.gebuehr
        antwort.gesamt = w.anzahlung + summe + w.gebuehr
        -- Zusage, aber Anzahlung und Gebuehr sind nicht gedeckt: das sagt schon die Auskunft (Durchsicht K3)
        if r.art == "zusage" and B.kontostand(farmId) < F.sofort(w, fzg.preis) then
            antwort.ampel, antwort.text = "rot", F.geldText(farmId, w, fzg.preis)
        end
        -- dasselbe beim Gegenangebot: nichts vorschlagen, was der Hof nicht bezahlen kann
        if r.art == "gegen" and B.kontostand(farmId) < F.sofort(r, fzg.preis) then
            antwort.ampel, antwort.gegenPct, antwort.gegenMonate = "rot", nil, nil
            antwort.text = { key = "hw_bank_fin_anzahlung_gegen", r.monate, r.pct, { geld = F.sofort(r, fzg.preis) },
                { geld = round(B.kontostand(farmId)) } }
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

-- args = { xml, anzahlung (Prozent), monate, cfg [, preis, rate, sale = { id, preis, op }, nr] }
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
    local _, st = F.liste(farmId)
    local pct, monate = tonumber(args.anzahlung), tonumber(args.monate)
    if not stufeGueltig(pct, monate) then return ablehnen(farmId, "hw_bank_fin_fehler", "Eingabe") end
    if HW.vehicles.vorschussOffen(farmId) then return ablehnen(farmId, "hw_bank_fin_wartet", "ein finanzierter Kauf laeuft noch") end
    if B.gruender.nurEins(farmId, st, "fz") then return ablehnen(farmId, "hw_bank_gr_nur_eins_fz", "Starthilfe: schon ein Hofdarlehen") end
    local fzg, key, grund = F.fahrzeug(farmId, args)
    if fzg == nil then
        if key == "hw_bank_fin_geaendert" then B.sende(farmId) end
        return ablehnen(farmId, key, grund)
    end
    local preis, gebraucht = fzg.preis, fzg.gebraucht
    -- Kaufsperre der Serverregeln gilt auch hier (nur gelesen, ServerRules bleibt unveraendert)
    if not HW.vehicles.rulesAllow(farmId, fzg.item) then return ablehnen(farmId, "hw_bank_fin_regeln", "Serverregeln sperren den Kauf") end

    local r, b, pause = F.entscheide(farmId, st, fzg, pct, monate)
    -- Messwert fuers Regelwerk und nachvollziehbare Entscheidung: steht NUR im Server-Log
    HW.log(B.ID, string.format("Hof %d: Antrag %s%s: Preis %d, Verkaufswert %d (%.0f %% vom Preis, Quelle %s), %d %% Anzahlung, %d Monate, Einstufung %s, Auslastung %.1f %% bei Grenze %.0f %% -> %s%s%s%s [%s]",
        farmId, tostring(fzg.xml), gebraucht and " (gebraucht)" or "", preis, fzg.wert, fzg.wert / preis * 100, fzg.wertQuelle, pct, monate,
        Q.NOTEN[b.stufe + 1], r.A == math.huge and 999 or r.A * 100, r.grenze * 100, r.art, r.ausweg and " (kleines Geschaeft)" or "",
        (r.kulanz and " (Kulanz)" or "") .. ((pause or 0) > 0 and " (Gruender)" or ""), r.stumm and " (Gegenangebot nicht genannt)" or "", table.concat(r.gruende, ", ")))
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
    -- Anzahlung und Gebuehr nur aus echtem Geld (kein Dispo)
    if B.kontostand(farmId) < F.sofort(a, preis) then
        local t = F.geldText(farmId, a, preis)
        return ablehnen(farmId, t.key, "Anzahlung und Gebuehr nicht gedeckt", t[1], t[2])
    end

    local wer, werId = HW.net.userOf(connection)
    local nr = tonumber(args.nr)
    local v = { a = a, fzg = fzg, pause = pause, monate = monate, brauchte = brauchte, conn = connection, wer = wer, werId = werId }
    local p, warum = HW.vehicles.vorschussOeffnen({
        farmId = farmId, betrag = preis - a.anzahlung, art = "bank_fz_auszahlung",
        item = fzg.item, preis = preis, saleId = fzg.angebot ~= nil and fzg.angebot.id or nil,
        conn = connection, nr = nr,
        onKauf = function(_, data, vehicles) return F.vertragAnlegen(farmId, v, vehicles) end,
        onAbbruch = function(_, grundAbbruch) F.vertragAbbruch(farmId, v, grundAbbruch) end })
    if p == nil then
        local schluessel = warum == "laeuft" and "hw_bank_fin_wartet" or warum == "angebot" and "hw_bank_fin_angebot_weg" or "hw_bank_fin_fehler"
        return ablehnen(farmId, schluessel, "Vorschuss: " .. tostring(warum))
    end
    -- der Spieler-PC loest jetzt den normalen Kauf des Spiels aus (Farbe, Kennzeichen, Ausstattung)
    HW.net.reply(connection, farmId, "fz_freigabe", { nr = nr, preis = preis, frist = HW.vehicles.vorschuss.MS })
    return true
end

-- S: der finanzierte Kauf kam nicht zustande (der Kern hat die Gutschrift schon zurueckgebucht)
function F.vertragAbbruch(farmId, v, grund)
    HW.log(B.ID, string.format("Hof %d: finanzierter Kauf nicht zustande gekommen (%s) - kein Vertrag", farmId, tostring(grund)))
    HW.notifyTo(v.conn, farmId, "fenster", "hw_bankv_fz_kein_kauf")
end

-- S: der Kauf ist durch (Fahrzeug geladen, Preis vom Spiel gebucht): Vertrag anlegen. false = Vorschuss zurueckholen.
function F.vertragAnlegen(farmId, v, vehicles)
    local list, st = F.liste(farmId)
    local a, fzg = v.a, v.fzg
    local uid, name = HW.vehicles.identify(vehicles[1])
    name = tostring(name or fzg.xml)
    st.fzNr = (st.fzNr or 0) + 1
    local f = { id = st.fzNr, uid = uid or "", name = name, xml = fzg.xml, preis = fzg.preis,
        anzahlung = a.anzahlung, betrag = a.betrag, rest = a.betrag, zins100 = round(a.zins * 100), rate = a.rate,
        monate = v.monate, start = HW.month(), gezahlt = 0, verpasst = 0, offen = 0, ausweg = a.ausweg and 1 or 0,
        rueck = 0, rueckZins = 0, plan = 0, pause = v.pause or 0, gespraech = 0, brauchte = v.brauchte, wer = v.wer, werId = v.werId }
    list[#list + 1] = f
    B.gruender.merkeHilfe(farmId, st, "fz")
    if a.zweites then B.darlehen.zweitesGenutzt(st) end
    -- ab hier darf nichts mehr den Vertrag kippen: Gebuehr, Akte, Post und Meldung einzeln abgesichert
    local ok, err = pcall(function()
        local gebuehr = 0
        if a.gebuehr > 0 then gebuehr = -HW.money.book(farmId, -a.gebuehr, "bank_fz_gebuehr") end
        B.akte.vertrag(farmId, st, a.ausweg)
        local gemessen = 0
        for _, vehicle in ipairs(vehicles) do gemessen = gemessen + HW.vehicles.valueOf(vehicle) end
        HW.log(B.ID, string.format("Hof %d: Finanzierung %d angenommen: %s%s, Preis %d, Anzahlung %d, Kredit %d, %d Monate, Zins %.2f, Rate %d, Gebuehr %d, abgeschlossen von '%s'",
            farmId, f.id, name, fzg.gebraucht and " (gebraucht)" or "", fzg.preis, a.anzahlung, a.betrag, v.monate, a.zins, a.rate, gebuehr, tostring(v.wer)))
        HW.log(B.ID, string.format("Hof %d: Messwert: Verkaufswert des gelieferten Fahrzeugs laut Spiel %d = %.0f %% vom Preis (vorher gerechnet: %d)",
            farmId, gemessen, gemessen / math.max(1, fzg.preis) * 100, fzg.wert))
        if f.pause > 0 then
            local zins = { geld = F.zinsMonat(a.betrag, a.zins) }
            B.post.brief(farmId, st, { key = "hw_bankv_post_zusage_pause", name, f.pause, zins, { geld = a.rate }, v.monate, B.prozent(a.zins) })
            HW.notifyTo(v.conn, farmId, "hinweis", "hw_bankv_fz_vertrag_pause", name, f.pause, zins, { geld = a.rate }, v.monate)
        else
            B.post.brief(farmId, st, { key = "hw_bankv_post_zusage", name, { geld = a.rate }, v.monate, B.prozent(a.zins) })
            -- kein zweites Fenster: nur eine ruhige Zeile, das Spiel meldet den Kauf selbst
            HW.notifyTo(v.conn, farmId, "hinweis", "hw_bankv_fz_vertrag", name, { geld = a.rate }, v.monate)
        end
        B.sende(farmId)
    end)
    if not ok then HW.warnOnce("fzvertrag", "Finanzierung: Nacharbeit zum Vertrag wirft: " .. tostring(err)) end
    return true
end

-- ------------------------------------------------------------------ Zwangsversteigerung (Server)
-- Wird eine Finanzierung nicht bedient, holt die Bank das Fahrzeug und versteigert es mit Abschlag. Der Erloes wird gegen
-- die Finanzierung gerechnet; der Rest bleibt als Schuld in festen Raten (ohne Fahrzeug als Sicherheit).
-- f.pfand: 0 = nichts, 1 = die Bank will das Fahrzeug holen (wartet ggf., bis es frei ist), 2 = versteigert.
-- Nie das letzte Zugfahrzeug und nichts Unverkaeufliches: dann wird aus dem Rueckstand ein Ratenplan, das Fahrzeug bleibt.
-- Sitzt jemand drin oder faehrt ein Helfer (auch im ziehenden Fahrzeug), wartet die Bank und versucht es jede Minute
-- wieder. Angehaengtes wird vorher abgekuppelt. Kein "verkauft" an die Programme; ihren
-- anteiligen Zuschuss (P8) holen sie sich aber ueber ihre Huelle um HW.vehicles.remove.
-- Liefert true, wenn der Fall erledigt ist. UNGETESTET im Spiel.
function F.pfaenden(farmId, st, f)
    if f.pfand ~= 1 then return true end
    local V = B.verzug
    -- Rueckstand inzwischen ausgeglichen (gezahlt, eingezogen, gestreckt): die Bank holt nichts mehr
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
        -- finden): erst nach drei Versuchen in Folge aufgeben
        f.fehlt = (f.fehlt or 0) + 1
        if f.fehlt < 3 then return false end
        f.fehlt = nil
        B.akte.kuendigung(farmId, st)
        HW.log(B.ID, string.format("Hof %d: Finanzierung %d: Fahrzeug %s nicht mehr da - nichts zu versteigern, Restschuld %d bleibt", farmId, f.id, tostring(uid), f.rest))
        f.uid, f.pfand = "", 2
        V.zumPlan(f)
        V.melde(farmId, st, { key = "hw_bank_fin_pfand_weg", tostring(f.name), { geld = f.rest } }, "hw_bankv_s_pfand_weg", tostring(f.name))
        if not V.imMonatslauf() then V.pruefeFrei(farmId, st) end      -- im Monatswechsel erst beim naechsten
        B.sende(farmId)
        return true
    end
    f.fehlt = nil
    local belegt, grund = HW.vehicles.inUse(vehicle)
    if belegt then
        if not f.pfandGemeldet then
            f.pfandGemeldet = true
            HW.log(B.ID, string.format("Hof %d: Finanzierung %d: Fahrzeug gerade in Benutzung (%s) - die Bank wartet", farmId, f.id, tostring(grund)))
            V.melde(farmId, st, { key = "hw_bank_fin_pfand_wartet", tostring(f.name) }, "hw_bankv_s_pfand_wartet", tostring(f.name))
        end
        return false
    end
    local darf, warum = V.darfHolen(farmId, vehicle)
    if not darf then
        f.pfand, f.pfandGemeldet = 0, nil
        V.zumPlan(f)
        HW.log(B.ID, string.format("Hof %d: Finanzierung %d: Fahrzeug bleibt beim Hof (%s) - Restschuld %d als Plan mit Rate %d", farmId, f.id, tostring(warum), f.rest, f.rate))
        V.melde(farmId, st, { key = "hw_bankv_post_behalten", tostring(f.name), { geld = f.rate } }, "hw_bankv_s_behalten", tostring(f.name))
        if not V.imMonatslauf() then V.pruefeFrei(farmId, st) end      -- im Monatswechsel erst beim naechsten
        B.sende(farmId)
        return true
    end
    local wert = HW.vehicles.valueOf(vehicle)
    local erloes = round(wert * (100 - (B.cfg("B9", "fzPfandVerlust") or 50)) / 100)
    f.uid = ""
    HW.vehicles.freimachen(vehicle)      -- angehaengte Geraete bleiben stehen und gehoeren weiter dem Hof
    if not HW.vehicles.remove(vehicle) then
        f.uid = uid
        HW.warnOnce("pfand:" .. tostring(f.id), string.format("Hof %d: Finanzierung %d: Fahrzeug liess sich nicht entfernen - Versteigerung wird wiederholt", farmId, f.id))
        return false
    end
    local name, restVor = tostring(f.name), f.rest
    B.akte.kuendigung(farmId, st)      -- erst die Kuendigung hinterlaesst einen Eintrag (Entscheidung Alex 20.12.2026)
    local rest, ueber = V.nachVerwertung(farmId, st, f, erloes, "Fahrzeug versteigert", true)
    HW.log(B.ID, string.format("Hof %d: Finanzierung %d: Fahrzeug versteigert: Wert %d, Erloes %d, Restschuld %d -> %d", farmId, f.id, wert, erloes, restVor, rest))
    local brief = rest <= 0 and { key = "hw_bank_fin_pfand_fertig", name, { geld = erloes }, { geld = ueber } }
        or { key = "hw_bank_fin_pfand", name, { geld = erloes }, { geld = rest } }
    V.melde(farmId, st, brief, "hw_bankv_s_pfand", name)
    if not V.imMonatslauf() then V.pruefeFrei(farmId, st) end      -- im Monatswechsel erst beim naechsten
    B.sende(farmId)
    return true
end

-- S, jede Minute: Fahrzeuge holen, auf die die Bank noch wartet; Bindungen an verschwundene Fahrzeuge loesen (erst
-- nach drei Fehltreffern in Folge - beim Umbau ist ein Fahrzeug kurz nicht zu finden)
function F.minute()
    for farmId, st in pairs(B.farms) do
        for _, f in ipairs(st.fz or {}) do
            if f.pfand == 1 then
                F.pfaenden(farmId, st, f)
            elseif (f.uid or "") ~= "" then
                if F.fehlt(farmId, f) then
                    f.fehlt = (f.fehlt or 0) + 1
                    if f.fehlt >= 3 then
                        HW.log(B.ID, string.format("Hof %d, Finanzierung %d (%s): Fahrzeug %s nicht gefunden - laeuft ohne Sicherheit weiter",
                            farmId, f.id, tostring(f.name), tostring(f.uid)))
                        f.uid, f.fehlt, f.weg = "", nil, 1
                        B.verzug.melde(farmId, st, { key = "hw_bank_fin_fz_weg", tostring(f.name), { geld = f.rest } },
                            "hw_bankv_s_fz_weg", tostring(f.name))
                        B.sende(farmId)
                    end
                else
                    f.fehlt = nil
                end
            end
        end
    end
end

-- true nur, wenn die Fahrzeugliste lesbar und nicht leer ist und das Fahrzeug darin fehlt
function F.fehlt(farmId, f)
    local anzahl = 0
    local ok = pcall(function()
        for _ in pairs(g_currentMission.vehicleSystem.vehicles) do anzahl = anzahl + 1 end
    end)
    if not ok or anzahl == 0 then return false end
    return HW.vehicles.find(farmId, f.uid) == nil
end

-- ------------------------------------------------------------------ Sondertilgung, Abloesen (Server)

function F.sonder(farmId, id, betrag, connection)
    local f, index = finde(farmId, id)
    local _, st = F.liste(farmId)
    if f == nil then return false end
    -- nur gueltige, endliche Zahlen (eine ungueltige Zahl rutschte sonst durch alle Vergleiche)
    betrag = tonumber(betrag)
    if betrag == nil or betrag ~= betrag or betrag == math.huge then return false end
    betrag = math.min(round(betrag), f.rest)
    if betrag <= 0 then return false end
    if B.verfuegbar(farmId) < betrag then
        HW.notifyTo(connection, farmId, "hinweis", B.kontostand(farmId) < betrag and "hw_bank_fin_sonder_geld" or "hw_bank_fin_wartet")
        return false
    end
    -- Ausstieg aus dem Startpaket: die Gebuehr muss mit gedeckt sein (gebucht wird sie beim Schliessen)
    local gebuehr = (f.gr or 0) == 1 and betrag >= f.rest and B.darlehen.gebuehr(B.darlehen.von(st)) or 0
    if gebuehr > 0 and B.verfuegbar(farmId) < betrag + gebuehr then
        HW.notifyTo(connection, farmId, "hinweis", "hw_bank_gr_ausstieg_geld", { geld = betrag + gebuehr })
        return false
    end
    -- die Zahlung tilgt zuerst den Rueckstand (samt Zinsanteil), dann die Restsumme
    local gebucht = B.verzug.bezahle(farmId, f, betrag)
    if (f.gr or 0) == 1 and gebucht > 0 then B.darlehen.mutSonder(farmId, math.min(gebucht, f.rest)) end
    if gebucht <= 0 then
        HW.log(B.ID, string.format("Hof %d: Sondertilgung %d auf Finanzierung %d nicht buchbar - Restsumme bleibt", farmId, betrag, f.id))
        HW.notifyTo(connection, farmId, "hinweis", "hw_bank_fin_fehler")
        return false
    end
    HW.log(B.ID, string.format("Hof %d: Sondertilgung %d auf Finanzierung %d, Rest %d", farmId, gebucht, f.id, f.rest))
    if f.rest <= 0 then
        HW.notifyTo(connection, farmId, "hinweis", "hw_bank_fin_fertig", tostring(f.name))
        -- die Abloesung eines Restschuldplans ist keine sauber beendete Finanzierung
        schliessen(farmId, st, index, "abgeloest", (f.plan or 0) ~= 1)
    else
        local monate = F.plan(f.rest, f.zins100 / 100, f.rate)
        HW.notifyTo(connection, farmId, "hinweis", "hw_bank_fin_sonder_ok", { geld = gebucht }, { geld = f.rest }, monate + (f.pause or 0))
    end
    B.verzug.pruefeFrei(farmId, st)        -- nichts mehr offen: Mahnstufe und Sperre fallen sofort
    if (f.gr or 0) == 1 then B.darlehen.pruefeAbgeloest(farmId, st) end
    B.sende(farmId)
    return true
end

function F.abloesen(farmId, id, connection)
    local f = finde(farmId, id)
    if f == nil then return false end
    return F.sonder(farmId, id, f.rest, connection)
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
-- (auch bei abgeschaltetem B9: der schaltet nur neue Antraege ab, offene Vertraege laufen weiter)
function F.verkaufErlaubt(farmId, vehicle, erloes)
    if not HW.vehicles.isRealFarm(farmId) then return true end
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
    if vehicle == nil then return nil end
    local farmId = HW.net.ownFarmId()
    local uid = HW.vehicles.identify(vehicle)
    local rest = nil
    if HW.isServer() then
        local f = zuFahrzeug(farmId, vehicle)       -- Einzelspieler / Host
        rest = f ~= nil and f.rest or nil
    else
        -- Spieler-PC: die Kennung (uniqueId) gibt es dort meist nicht - zuerst ueber die Objekt-Nummer suchen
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
    if rest > 0 then
        B.verzug.bezahle(farmId, f, rest)
        if f.rest > 0 then
            -- das Fahrzeug ist weg, die Schuld bleibt: ohne Sicherheit weiterfuehren statt sie zu erlassen
            f.uid = ""
            HW.log(B.ID, string.format("Hof %d: finanziertes Fahrzeug verkauft, Restsumme %d nicht buchbar - Finanzierung %d laeuft ohne Fahrzeug weiter", farmId, f.rest, f.id))
            B.sende(farmId)
            return
        end
    end
    HW.log(B.ID, string.format("Hof %d: finanziertes Fahrzeug verkauft (Finanzierung %d): Erloes %d, an die Bank %d", farmId, f.id, round(erloes), rest))
    local bleibt = round(erloes) - rest
    HW.notify(farmId, "hinweis", bleibt >= 0 and "hw_bank_fin_verkauf_ok" or "hw_bank_fin_verkauf_diff", { geld = round(erloes) }, { geld = rest },
        { geld = math.abs(bleibt) })
    schliessen(farmId, st, index, "Fahrzeug verkauft", (f.plan or 0) ~= 1)
    B.verzug.pruefeFrei(farmId, st)
    B.sende(farmId)
end

-- ------------------------------------------------------------------ Anzeige

-- "Abgeschlossen von" nur, wenn es etwas sagt: der Hof hat mehrere Mitglieder, oder jemand anders als das einzige
-- Mitglied hat unterschrieben. Ohne Mitgliederliste des Spiels steht der Name immer da.
local function unterschriftZeigen(farmId, f)
    if (f.wer or "") == "" then return false end
    local ids, n = {}, 0
    local function nimm(id)
        id = tostring(id or "")
        if id ~= "" and not ids[id] then ids[id], n = true, n + 1 end
    end
    local bekannt = pcall(function()
        for _, player in pairs(g_farmManager:getFarmById(farmId).players) do nimm(player.uniqueUserId) end
    end)
    if not bekannt then return true end
    pcall(function()
        for conn, player in pairs(g_currentMission.connectionsToPlayer or {}) do
            if player.farmId == farmId then
                local _, id = HW.net.userOf(conn)
                nimm(id)
            end
        end
    end)
    return n ~= 1 or not ids[f.werId or ""]
end

-- Zeilen fuer den Reiter "Bank und Vertraege": je Finanzierung ein eigener Eintrag mit Knoepfen
function F.zeilen(farmId)
    local rows = {}
    local st = B.farms[farmId]
    local konto = B.kontostand(farmId)
    for _, f in ipairs((st and st.fz) or {}) do
        local pause = f.pause or 0
        local restMonate = F.plan(f.rest, f.zins100 / 100, f.rate) + pause      -- die Pause kommt obendrauf
        local jetztRate = pause > 0 and F.zinsMonat(f.rest, f.zins100 / 100) or f.rate
        local stufe = B.verzug.stufe(st)
        local sonder = {}
        for _, betrag in ipairs(F.SONDER) do
            if betrag < f.rest then sonder[#sonder + 1] = betrag end
        end
        local gr = (f.gr or 0) == 1
        local zeilen = {
            { "hw_bank_fin_z_rest", { geld = f.rest }, "" },
            { "hw_bank_fin_z_rate", { geld = jetztRate }, "" },
            { "hw_bank_fin_z_laufzeit", { key = "hw_bank_fin_monate", restMonate }, "" },
            { "hw_bank_fin_z_zins", B.prozent(f.zins100 / 100) .. " %", "" },
        }
        if unterschriftZeigen(farmId, f) then zeilen[#zeilen + 1] = { "hw_bank_fin_z_wer", f.wer, "" } end
        if (f.weg or 0) == 1 then zeilen[#zeilen + 1] = { "hw_bank_fin_z_fz_weg", "", "" } end
        if (f.ausweg or 0) == 1 then zeilen[#zeilen + 1] = { "hw_bank_fin_z_ausweg", "", "" } end
        if (f.rueck or 0) > 0 then zeilen[#zeilen + 1] = { "hw_bank_fin_z_rueck", { geld = f.rueck }, "" } end
        if (f.plan or 0) == 1 then
            zeilen[#zeilen + 1] = { (f.uid or "") ~= "" and "hw_bankv_fz_z_plan_fz" or "hw_bank_fin_z_plan", "", "" }
        end
        if pause > 0 then
            zeilen[#zeilen + 1] = { "hw_bank_fin_z_pause", pause, "" }
            zeilen[#zeilen + 1] = { "hw_bank_fin_z_rate_danach", { geld = f.rate }, "" }
        end
        if f.pfand == 2 then zeilen[#zeilen + 1] = { "hw_bank_fin_z_pfand", "", "" } end
        if f.pfand == 1 then zeilen[#zeilen + 1] = { "hw_bank_fin_z_pfand_wartet", "", "" } end
        -- was ein Verkauf jetzt bedeuten wuerde (die Bank muss zustimmen)
        local vehicle = (f.uid or "") ~= "" and HW.vehicles.find(farmId, f.uid) or nil
        if vehicle ~= nil then
            local erloes = HW.vehicles.valueOf(vehicle)
            local diff = erloes - f.rest
            zeilen[#zeilen + 1] = { text = "hw_bank_k_verkauf", kopf = true }
            zeilen[#zeilen + 1] = { "hw_bank_fin_z_verkauf", { geld = erloes }, "" }
            -- was Rueckgabe und Bankgespraech bedeuten, bevor man drueckt
            if stufe <= 3 then
                zeilen[#zeilen + 1] = { "hw_bank_fin_z_rueckgabe_info", { geld = round(erloes * (B.cfg("B7", "rueckgabeAnteil") or 70) / 100) }, "" }
            end
            zeilen[#zeilen + 1] = { diff >= 0 and "hw_bank_fin_z_verkauf_plus" or "hw_bank_fin_z_verkauf_minus", { geld = math.abs(diff) }, "" }
        end
        local aktionen = { { name = "fz_abloesen", titel = "hw_bank_fin_btn_abloesen", args = { id = f.id }, confirm = true,
            folge = { key = "hw_bankv_folge_abloesen", { geld = f.rest } }, aus = konto < f.rest and "hw_bankv_aus_geld" or nil,
            recht = "TRANSFER_MONEY" } }
        local gebuehr = gr and B.darlehen.gebuehr(B.darlehen.von(st)) or 0
        if gebuehr > 0 then
            aktionen[1].folge = { key = "hw_bank_gr_folge_ausstieg", { geld = f.rest }, { geld = gebuehr } }
            aktionen[1].aus = konto < f.rest + gebuehr and "hw_bankv_aus_geld" or nil
        end
        local paket = gr and B.darlehen.von(st) or nil
        if paket ~= nil and paket.stand == "offen" and paket.vorzeitig == "verfehlt" then
            aktionen[1].folge = { key = "hw_bank_gr_folge_verfehlt", { geld = f.rest } }
        end
        if #sonder > 0 then
            table.insert(aktionen, 1, { name = "fz_sonder", titel = "hw_bank_fin_btn_sonder", args = { id = f.id, stand = f.rest },
                folge = "hw_bankv_folge_sonder", recht = "TRANSFER_MONEY",
                wahl = { { name = "betrag", titel = "hw_bank_fin_sonder_frage", werte = sonder, geld = true } } })
        end
        if (f.rueck or 0) > 0 then
            table.insert(aktionen, 1, { name = "fz_rueckstand", titel = "hw_bank_fin_btn_rueckstand", args = { id = f.id }, confirm = true,
                folge = "hw_bankv_folge_rueckstand", aus = konto < f.rueck and "hw_bankv_aus_geld" or nil, recht = "TRANSFER_MONEY" })
        end
        if (f.plan or 0) ~= 1 and (f.gespraech or 0) ~= 1 and stufe <= 2 then
            zeilen[#zeilen + 1] = { "hw_bank_fin_z_gespraech_info", "", "" }
            -- mit der Bank reden, einmal je Vertrag: Pause (nur ohne Rueckstand) oder laengere Laufzeit
            aktionen[#aktionen + 1] = { name = "fz_pause", titel = "hw_bank_fin_btn_pause", args = { id = f.id }, confirm = true,
                folge = "hw_bankv_folge_pause",
                aus = (f.rueck or 0) > 0 and "hw_bank_vz_pause_rueck" or (pause > 0 and "hw_bank_vz_pause_laeuft") or nil, recht = "TRANSFER_MONEY" }
            aktionen[#aktionen + 1] = { name = "fz_strecken", titel = "hw_bank_fin_btn_strecken", args = { id = f.id }, confirm = true,
                folge = "hw_bankv_folge_strecken", recht = "TRANSFER_MONEY" }
        end
        if (f.uid or "") ~= "" and stufe <= 3 then
            aktionen[#aktionen + 1] = { name = "fz_rueckgabe", titel = "hw_bank_fin_btn_rueckgabe", args = { id = f.id }, confirm = true,
                folge = "hw_bankv_folge_rueckgabe", recht = "SELL_VEHICLE" }
        end
        -- in der Zeile nur Name und Monatsrate (Lauf 0.3.95: mit der Restlaufzeit war sie abgeschnitten)
        rows[#rows + 1] = { f.name, { key = "hw_bank_fin_kurz", { geld = jetztRate } }, "hw_bank_fin_text",
            eintrag = true, zeilen = zeilen, aktionen = aktionen }
    end
    -- ohne Finanzierung: sagen, wo man eine bekommt
    if st ~= nil and #rows == 0 then rows[1] = { "hw_bank_fin_keine", "", "" } end
    return rows
end

-- ------------------------------------------------------------------ Speichern, Laden, Abgleich, Abbau

local FELDER = { "id", "preis", "anzahlung", "betrag", "rest", "zins100", "rate", "monate", "start", "gezahlt", "verpasst", "offen",
    "pfand", "ausweg", "rueck", "rueckZins", "plan", "pause", "gespraech", "brauchte", "zinsOffen", "weg", "gr" }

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
        f.rueckZins = math.max(0, math.min(f.rueckZins, f.rueck))
        if f.id > 0 and f.rest > 0 and f.rate > 0 then st.fz[#st.fz + 1] = f end
        i = i + 1
    end
end

-- Nach dem Laden: Finanzierung ohne Fahrzeug (aelteres Backup der Fahrzeugdatei). Nicht sofort loesen - die Fahrzeuge
-- koennen beim Start noch fehlen; die Minuten-Pruefung (F.minute) loest die Bindung nach drei Fehltreffern.
-- Alte Markierungen "Fahrzeugkredit" (BankCredit, vor 1.0) werden zu normalen Hofkrediten.
function F.reconcile(farmId, st)
    for _, f in ipairs(st.fz or {}) do
        if (f.uid or "") ~= "" and F.fehlt(farmId, f) then
            f.fehlt = (f.fehlt or 0) + 1
            HW.log(B.ID, string.format("reconcile: Hof %d, Finanzierung %d (%s): Fahrzeug %s noch nicht gefunden", farmId, f.id, tostring(f.name), tostring(f.uid)))
        end
    end
    for loanId, kr in pairs(st.kredite or {}) do
        if kr.fz then
            kr.fz, kr.uid, kr.bis = false, nil, 0
            HW.log(B.ID, string.format("reconcile: Hof %d, Kredit %d: alte Fahrzeug-Bindung aufgehoben - laeuft als Hofkredit", farmId, loanId))
        end
    end
    if B.hk ~= nil then B.hk.reconcile(farmId, st) end
end

-- Abbau: ohne Hofwirtschaft zieht niemand mehr Raten ein. Abgebucht wird nur, was das Konto hergibt; der Rest wird
-- erlassen - nie ein Minus durch den Abbau.
function F.teardown(farmId, st)
    for i = #(st.fz or {}), 1, -1 do
        local f = st.fz[i]
        local zahlen = math.min(f.rest, math.max(0, math.floor(B.kontostand(farmId))))
        local gebucht = zahlen > 0 and B.verzug.bezahle(farmId, f, zahlen) or 0
        HW.notify(farmId, "hinweis", "hw_bankv_fz_abbau", tostring(f.name), { geld = gebucht }, { geld = math.max(0, f.rest) })
        schliessen(farmId, st, i, string.format("Abbau: %d abgebucht, %d erlassen", gebucht, math.max(0, f.rest)))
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
