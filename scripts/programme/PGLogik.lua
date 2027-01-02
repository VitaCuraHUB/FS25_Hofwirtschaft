-- FS25_Hofwirtschaft - Modul 2 Programme: Laufzeit-Logik (Server) und Anzeige-Hilfen (beide Seiten).
-- Rechenregeln stehen in PGRechnen.lua (rein, offline getestet). Hier haengt alles am Spiel/RedTape und ist im Spiel
-- UNGETESTET. Geld nur ueber HW.money.book, Leihe/Kauf nur ueber HW.vehicles, Haken nur der Kern.
-- Nur ASCII.

PG = PG or {}
local unpack = unpack or table.unpack

-- ------------------------------------------------------------------ Zustand (Server, im Spielstand unter hofwirtschaft.pg)

function PG.neuerZustand()
    return {
        p3 = { drawn = {}, cur = nil, jahr = nil, letzte = nil, durchgang = 1, gemeldet = nil },
        diesel = {},     -- farmId -> fortlaufender Monat -> selbst gezaehlte Tankkosten (P11)
        run = {},        -- scheme.id -> { art, stunden, base = { uid = ms }, erfuellt, monate, start }
        zuletzt = {},    -- prog -> { leihId, ... } zuletzt angebotene Eintraege
        farm = {},       -- farmId -> { p8 = { halt = {}, kaeufe = {}, jahr = nil }, p9 = { monate = {} }, jahr = {} }
        kaufteile = {},  -- uniqueId -> true, nur waehrend eines Programm-Kaufs
        leih = {},       -- uniqueId -> { hof, prog = scheme.id, index }: eigene Leihliste (PGLeihbuch)
        rueck = {},      -- uniqueId -> { hof, nachlass, gezahlt, bis, name }: Weiterverkauf nach Leihkauf
        sperre = {},     -- farmId -> Gruppe -> Monat, bis zu dem es dieselbe Art nicht noch einmal gibt
        genommen = {},   -- farmId -> Angebots-Kennung -> true: angenommen, fuer diesen Hof ausgeblendet
    }
end

PG.s = PG.neuerZustand()

function PG.hof(farmId)
    local f = PG.s.farm[farmId]
    if f == nil then
        f = { p8 = { halt = {}, kaeufe = {}, jahr = nil }, p9 = { monate = {} }, jahr = {} }
        PG.s.farm[farmId] = f
    end
    return f
end

function PG.jahrZeile(farmId, jahr)
    local f = PG.hof(farmId)
    local z = f.jahr[jahr]
    if z == nil then
        z = { praemie = 0, gebuehr = 0, rueck = 0 }
        f.jahr[jahr] = z
    end
    return z
end

-- ------------------------------------------------------------------ kleine Helfer

function PG.rnd(n)
    return math.random(1, n)
end

function PG.cfg(baustein, name)
    return HW.settings.get(baustein, name)
end

function PG.T(key, ...)
    local raw = key
    pcall(function() raw = HW.monthShift(g_i18n:getText(key, HW.modName)) end)
    if select("#", ...) == 0 then return raw end
    local ok, text = pcall(string.format, raw, ...)
    if ok then return text end
    return raw
end

function PG.geld(betrag)
    return HW.money.text(betrag)
end

-- "1 Monat" / "3 Monate" als Argument fuer Texte, die der Client uebersetzt
function PG.monate(n)
    return HW.anzahl(n, "hw_pg_n_monat_1", "hw_pg_n_monate")
end

-- stufe: "sammel" (Monatsmeldung), "hinweis" (sofort), "still" (nur Liste). Zahlen und Zellen ({geld=},
-- {monat=}, "fillType_x") uebersetzt der Client.
function PG.melde(farmId, stufe, textKey, ...)
    return HW.notify(farmId, stufe, textKey, ...)
end

-- Antwort auf eine Aktion: nur an den Spieler, der geklickt hat (ohne Verbindung an den Hof)
function PG.antwort(connection, farmId, textKey, ...)
    if connection ~= nil and HW.notifyTo ~= nil then return HW.notifyTo(connection, farmId, "hinweis", textKey, ...) end
    return HW.notify(farmId, "hinweis", textKey, ...)
end

-- RedTape-Stufen: Tabelle A=1 .. D=4 (aus RT, sonst Standard)
function PG.tierTabelle()
    local ps = HW.access.env(HW.access.RT, "RTPolicySystem")
    if type(ps) == "table" and type(ps.TIER) == "table" then return ps.TIER end
    return { A = 1, B = 2, C = 3, D = 4 }
end

function PG.stufe(tier)
    return PGR.stufenBuchstabe(tier, PG.tierTabelle()) or "D"
end

function PG.schemeSystem()
    local rt = HW.access.rt()
    return rt ~= nil and rt.SchemeSystem or nil
end

-- Programm-Definition zu einem RedTape-schemeIndex
function PG.progFuerIndex(schemeIndex)
    return PG.byIndex ~= nil and PG.byIndex[schemeIndex] or nil
end

-- je Hof laeuft aus einer Gruppe nur ein Programm (Tests und Auflagen teilen sich die Gruppe)
function PG.gruppenSchluessel(p)
    return ((p.art == "test" or p.art == "auflage") and "HW_TEST_" or "HW_") .. p.gruppe
end

function PG.schonAktiv(farmId, prog)
    for _, a in ipairs(PG.aktive(farmId)) do
        if PG.gruppenSchluessel(a.prog) == PG.gruppenSchluessel(prog) then return true end
    end
    return false
end

-- alle laufenden Programme (aktive Schemes) eines Hofs aus Modul pg: Liste { scheme, prog }
function PG.aktive(farmId)
    local liste = {}
    local ss = PG.schemeSystem()
    if ss == nil then return liste end
    local alle = ss.activeSchemesByFarm ~= nil and ss.activeSchemesByFarm[farmId] or {}
    for _, scheme in ipairs(alle) do
        local prog = PG.progVon(farmId, scheme, PG.progFuerIndex(scheme.schemeIndex))
        if prog ~= nil then liste[#liste + 1] = { scheme = scheme, prog = prog } end
    end
    return liste
end

function PG.alleAktiven()
    local liste = {}
    local ss = PG.schemeSystem()
    if ss == nil then return liste end
    for farmId, schemes in pairs(ss.activeSchemesByFarm or {}) do
        for _, scheme in ipairs(schemes) do
            local prog = PG.progVon(farmId, scheme, PG.progFuerIndex(scheme.schemeIndex))
            if prog ~= nil then liste[#liste + 1] = { scheme = scheme, prog = prog, farmId = farmId } end
        end
    end
    return liste
end

-- Nach einem Neustart stehen die Leihfahrzeuge im Programm erst als IDs (pendingVehicleUniqueIds). Ohne Aufloesung
-- bliebe die Maschine beim Ende auf dem Hof haengen.
function PG.fahrzeugeNachladen(scheme)
    if scheme.pendingVehicleUniqueIds ~= nil and type(scheme.checkPendingVehicles) == "function" then
        pcall(scheme.checkPendingVehicles, scheme)
    end
end

-- Programm sauber beenden (RedTape entfernt die Leihfahrzeuge in endScheme)
-- Waehrend der Anmeldung erst danach (PG.schemeHaken): RedTape schickt das neue Programm NACH unserer Pruefung an die Spieler.
-- Kaeme das Ende vorher, stuende das Programm bei ihnen fuer immer unter "Aktiv" (Spielabend 27.12.2026).
function PG.beende(scheme)
    if PG.inAnnahme == scheme then
        scheme.hwEnde = true
        return true
    end
    PG.fahrzeugeNachladen(scheme)
    PG.s.run[scheme.id] = nil
    PG.eigenesEnde[scheme.id] = true      -- unser eigenes Ende: keine Gebuehr, keine Rechtepruefung
    local ended = HW.access.env(HW.access.RT, "RTSchemeEndedEvent")
    if ended ~= nil and g_client ~= nil then
        g_client:getServerConnection():sendEvent(ended.new(scheme.id, scheme.farmId))
        return true
    end
    return false
end

-- Abbruch mit Meldung (Loesung steht im Text). Beim Annehmen sofort, im Monatslauf in der Monatsmeldung.
function PG.abbruch(scheme, grundKey, stufe, ...)
    if scheme.hwAbbruch then return end      -- zwei Teile einer Maschine: nur eine Meldung
    scheme.hwAbbruch = true
    HW.log("pg", string.format("Programm %s von Hof %s abgebrochen: %s", tostring(scheme.schemeIndex), tostring(scheme.farmId), grundKey))
    PG.melde(scheme.farmId, stufe or "hinweis", grundKey, ...)
    PG.beende(scheme)
end

-- ------------------------------------------------------------------ Leihfahrzeuge: Messung, Preise

local function betriebsMs(vehicle)
    local ms = nil
    pcall(function()
        if vehicle.getOperatingTime ~= nil then ms = vehicle:getOperatingTime() else ms = vehicle.operatingTime end
    end)
    return tonumber(ms)
end

function PG.lauf(scheme, art)
    local run = PG.s.run[scheme.id]
    if run == nil then
        run = { art = art or "test", stunden = 0, base = {}, start = HW.month() }
        PG.s.run[scheme.id] = run
    end
    return run
end

-- Betriebsstunden der Leihmaschine seit Annahme (die Basis wird erst gesetzt, wenn RedTape die Fahrzeug-
-- Betriebsstunden gesetzt hat, also sobald das Fahrzeug in scheme.vehicles steht). Helferstunden zaehlen mit.
-- Soll eines Dauertests: das beim Annehmen gespeicherte oder das heutige, je nachdem was niedriger ist
function PG.p2Soll(scheme, monate)
    local neu = PGR.p2Stunden(monate, PG.cfg("P2", "stundenJeMonat"))
    local alt = tonumber(scheme.props.stunden)
    if alt ~= nil and alt < neu then return alt end
    return neu
end

function PG.p2Fertig(scheme, stunden, monate) return PGR.p2Erfuellt(stunden, 1, PG.p2Soll(scheme, monate)) end

-- Zellen: unter einer Stunde in Minuten
function PG.dauerZelle(h)
    if h < 1 - 1e-9 then return { key = "hw_pg_dauer_minuten", tostring(PGR.runden(h * 60)) } end
    if h < 1 + 1e-9 then return { key = "hw_pg_dauer_stunde_1" } end
    return { key = "hw_pg_dauer_stunden", PGR.zahl(h) }
end

function PG.standZelle(ist, soll)
    if soll < 1 - 1e-9 then
        return { key = "hw_pg_stand_minuten", tostring(math.floor(ist * 60 + 1e-6)), tostring(PGR.runden(soll * 60)) }
    end
    return { key = "hw_pg_stand_stunden", PGR.komma(ist), PGR.zahl(soll) }
end

function PG.messeStunden(scheme, art)
    PG.fahrzeugeNachladen(scheme)
    local run = PG.lauf(scheme, art)
    local bestes = 0
    for _, v in ipairs(scheme.vehicles or {}) do
        local ms = betriebsMs(v)
        local uid = v.uniqueId
        if ms ~= nil and uid ~= nil then
            if run.base[uid] == nil then run.base[uid] = ms end
            local h = (ms - run.base[uid]) / 3600000
            if h > bestes then bestes = h end
        end
    end
    if bestes > (run.stunden or 0) then run.stunden = bestes end
    return run.stunden or 0
end

-- Kaufpreis nach dem Stand auf dem SERVER (Client-Preis wird nie benutzt)
function PG.preisJetzt(scheme, prog, run)
    if scheme.props.frei == "1" then prog = PG.progVon(scheme.farmId, scheme, prog) end
    local lp = tonumber(scheme.props.listenpreis) or 0
    local rabatt = tonumber(scheme.props.rabatt) or PGR.RABATT.D
    if PG.istNeu(scheme) then
        local gut = (prog.art == "auflage" and PG.aufgabeGeschafft(scheme)) or (prog.art == "kultur" and PG.p3Geschafft(scheme, run))
        if gut then rabatt = tonumber(scheme.props.rabattGut) or PGR.NEU.rabattGut end
        return PGR.kaufpreis(lp, rabatt), false
    end
    if prog.art == "auflage" then
        local stunden = PG.messeStunden(scheme, "test")
        local monate = tonumber(scheme.props.monate) or 1
        local erfuellt = PG.p2Fertig(scheme, stunden, monate)
        return PGR.p2Kaufpreis(lp, erfuellt, rabatt, PG.cfg("P2", "rabattErfuellt")), false
    elseif prog.art == "kultur" then
        if run ~= nil and run.erfuellt then
            return PGR.p3Kaufpreis(lp, PG.cfg("P3", "kaufProzent"), PG.cfg("P3", "schenkungUnter"), HW.index())
        end
        return PGR.kaufpreis(lp, rabatt), false
    end
    return PGR.kaufpreis(lp, rabatt), false
end

-- Kauf der Leihmaschine (Server). Alles Eigentliche macht HW.vehicles.buyLoan (Kern, siehe KERN-WUNSCH.md).
function PG.kaufen(scheme, stufe)
    if not HW.isServer() or HW.state() ~= "normal" then return false end
    local prog = PG.progFuerIndex(scheme.schemeIndex)
    if prog == nil or (prog.art ~= "test" and prog.art ~= "auflage" and prog.art ~= "kultur") then return false end
    PG.fahrzeugeNachladen(scheme)
    if #(scheme.vehicles or {}) == 0 then
        PG.melde(scheme.farmId, "hinweis", "hw_pg_msg_kauf_keine_maschine")
        return false
    end
    local run = PG.lauf(scheme, prog.art)
    local preis = PG.preisJetzt(scheme, prog, run)
    if type(HW.vehicles.buyLoan) ~= "function" then
        HW.warnOnce("pg:buyLoan", "HW.vehicles.buyLoan fehlt im Kern - Kauf der Leihmaschine nicht moeglich (KERN-WUNSCH.md)")
        PG.melde(scheme.farmId, "hinweis", "hw_pg_msg_kauf_nicht_moeglich")
        return false
    end
    PG.s.kaufteile = {}
    local teile = {}
    for _, v in ipairs(scheme.vehicles) do
        if v.uniqueId ~= nil then PG.s.kaufteile[v.uniqueId] = true end
        teile[#teile + 1] = v
    end
    local ok, grund = HW.vehicles.buyLoan(scheme, preis)
    PG.s.kaufteile = {}
    if not ok then
        local key = "hw_pg_msg_kauf_abgelehnt"
        if grund == "geld" then key = "hw_pg_msg_kauf_geld" elseif grund == "sperre" then key = "hw_pg_msg_kauf_sperre" end
        PG.melde(scheme.farmId, "hinweis", key, { geld = preis })
        return false
    end
    HW.log("pg", string.format("Leihmaschine gekauft: Hof %s, Programm %s, Preis %d", tostring(scheme.farmId), prog.prog, preis))
    for _, v in ipairs(teile) do PG.s.leih[v.uniqueId or ""] = nil end
    if PG.istNeu(scheme) then
        PG.rueckMerken(scheme.farmId, teile, tonumber(scheme.props.listenpreis) or 0, preis)
        PG.praemieZahlen(scheme, "hinweis")
    end
    if preis == 0 then
        PG.melde(scheme.farmId, stufe or "hinweis", "hw_pg_msg_geschenkt", scheme.props.titel or "")
    else
        PG.melde(scheme.farmId, stufe or "hinweis", "hw_pg_msg_gekauft", scheme.props.titel or "", { geld = preis })
    end
    -- Regeln 2: die Teilnahme an der Kultur laeuft bis zur Auswertung im Dezember weiter, nur die Maschine ist weg
    if prog.art == "kultur" and PG.istNeu(scheme) and not run.ausgewertet then
        PG.kulturBehalten(scheme, run, "gekauft")
    else
        PG.beende(scheme)
    end
    return true
end

-- Die Kultur-Maschine verlaesst das Programm (gekauft oder zurueckgegeben). run.mit und run.gestellt bleiben: sie
-- bestimmen die Hoehe der Praemie und verhindern eine zweite Lieferung.
function PG.kulturBehalten(scheme, run, grund)
    scheme.props.mit = "0"
    scheme.spawnedVehicles = false
    run.gestellt = true
    run[grund] = true
    HW.net.setState("pg", scheme.farmId)
end

-- ------------------------------------------------------------------ P1/P2: Angebot, Annahme, Monatslauf

local function setzeFahrzeugProps(scheme, pfade)
    for i = 1, 8 do scheme.props["vehicleToSpawn" .. i] = nil end
    for i, pfad in ipairs(pfade) do scheme:setProp("vehicleToSpawn" .. i, pfad) end
end

-- ------------------------------------------------------------------ Bedingungen (Anmeldung und Anzeige)

local function istTest(prog) return prog.art == "test" or prog.art == "auflage" end

-- Geraetetests (P1 und P2 zusammen): je Art einer und hoechstens P1.maxTests gleichzeitig, sonst fehlt zur Saemaschine der
-- Schlepper. Kulturpraemie: eine je Hof. Liefert das Programm, das im Weg ist, und warum ("gruppe", "zahl" mit Anzahl) - oder nil.
function PG.belegtDurch(farmId, prog, scheme)
    if not istTest(prog) and prog.art ~= "kultur" then return nil end
    local n, erster = 0, nil
    for _, a in ipairs(PG.aktive(farmId)) do
        local maschine = istTest(prog) and a.prog.art == "kultur" and a.scheme.props.mit == "1" and PG.istNeu(scheme)
        if a.scheme ~= scheme and (a.prog.art == prog.art or (istTest(prog) and istTest(a.prog)) or maschine) then
            if PG.gruppenSchluessel(a.prog) == PG.gruppenSchluessel(prog) then return a, "gruppe" end
            n, erster = n + 1, erster or a
        end
    end
    local mitMaschine = istTest(prog)
    if prog.art == "kultur" and n == 0 and PG.istNeu(scheme) and scheme.props.maschine == "1"
        and HW.plan.get(farmId, "p3_maschine") == "mit" then
        mitMaschine = true
        for _, a in ipairs(PG.aktive(farmId)) do
            if a.scheme ~= scheme and istTest(a.prog) then n, erster = n + 1, erster or a end
        end
    end
    if mitMaschine and n >= PG.cfg("P1", "maxTests") then return erster, "zahl", n end
    return nil
end

-- Absage in Worten: Textschluessel und Wert
function PG.belegtGrund(prog, belegt, warum, n)
    if prog.art == "kultur" then
        if warum == "zahl" then return "hw_pgl_msg_kultur_zahl", tostring(n) end
        return "hw_pg_msg_abbruch_limit_kultur"
    end
    if warum == "zahl" then return "hw_pg_msg_abbruch_zahl", tostring(n) end
    return "hw_pg_msg_abbruch_gruppe", belegt.scheme.props.titel or ""
end

-- Haendler-Eintrag zu einem Pfad vom Server. Der Mod-Ordner liegt auf jedem PC woanders.
function PG.shopEintrag(pfad)
    if type(pfad) ~= "string" then return nil end
    local item = nil
    pcall(function()
        item = g_storeManager:getItemByXMLFilename(pfad)
        if item == nil then
            local mod, rest = string.match(pfad, "/mods/([^/]+)/(.+)$")
            local ordner = mod ~= nil and g_modNameToDirectory ~= nil and g_modNameToDirectory[mod] or nil
            if ordner ~= nil then item = g_storeManager:getItemByXMLFilename(ordner .. rest) end
        end
    end)
    return item
end

-- Spieler-PC, vor der Anmeldung: Was verhindert sie sicher? Liefert den fertigen Text mit der Loesung oder nil.
function PG.anmeldeSperre(farmId, prog, scheme)
    if scheme.props.leer == "1" then return PG.T("hw_pg_zeile_leer") end
    local belegt, warum, n = PG.belegtDurch(farmId, prog, scheme)
    if belegt ~= nil then
        local key, wert = PG.belegtGrund(prog, belegt, warum, n)
        return wert ~= nil and PG.T(key, wert) or PG.T(key)
    end
    if not istTest(prog) then return nil end
    local item = PG.shopEintrag(scheme.props.leihPfad)
    if item == nil then return nil end          -- der Server prueft noch einmal
    if not PG.rolleErlaubt(farmId, { pfad = item.xmlFilename }) then return PG.T("hw_pg_msg_abbruch_rolle") end
    if not PG.platzFuer({ item }) then return PG.T("hw_pg_msg_abbruch_platz") end
    return nil
end

-- Flaechen der eigenen Felder in Hektar (auch auf dem Spieler-PC lesbar)
function PG.eigeneFelder(farmId)
    local liste = {}
    pcall(function()
        for _, l in pairs(g_farmlandManager.farmlands) do
            if l.farmId == farmId and l.field ~= nil then liste[#liste + 1] = l.field:getAreaHa() or 0 end
        end
    end)
    return liste
end

function PG.eigeneHa(farmId)
    local ha = 0
    for _, a in ipairs(PG.eigeneFelder(farmId)) do ha = ha + a end
    return ha
end

-- Was fehlt dem Hof noch fuer dieses Programm? Liefert textSchluessel, wert - oder nil (passt).
function PG.passtNicht(farmId, prog, scheme)
    local gesperrt = PG.istNeu(scheme) and PG.gesperrtBis(farmId, prog) or nil
    if gesperrt ~= nil then return "hw_pgl_passt_gesperrt", HW.monthName(HW.monthOfYear(gesperrt)) end
    local belegt, warum, n = PG.belegtDurch(farmId, prog, scheme)
    if belegt ~= nil then
        if warum == "zahl" then return "hw_pg_passt_zahl", tostring(n) end
        if prog.art == "kultur" then return "hw_pg_passt_kultur" end
        return "hw_pg_passt_gruppe"
    end
    if prog.art == "test" or prog.art == "auflage" then
        local pfad = scheme.props.leihPfad
        local item = PG.shopEintrag(pfad)
        if pfad ~= nil and not PG.rolleErlaubt(farmId, { pfad = item ~= nil and item.xmlFilename or pfad }) then return "hw_pg_passt_rolle" end
    elseif prog.art == "kultur" then
        local min = PG.cfg("P3", "minHa")
        if PG.eigeneHa(farmId) + 1e-9 < min then return "hw_pg_passt_flaeche", PGR.zahl(min) end
    elseif prog.art == "bluehstreifen" then
        local max = PG.cfg("P4", "maxHa")
        local _, ha = PGR.p4Praemie(PG.eigeneFelder(farmId), PG.cfg("P4", "praemieHa"), max, HW.index())
        if ha <= 0 then return "hw_pg_passt_feld", PGR.zahl(max) end
    elseif prog.art == "tierwohl" then
        if (tonumber((HW.rl.daten.tiere(farmId))) or 0) <= 0 then return "hw_pg_passt_tiere" end
    end
    return nil
end

-- initialise (Server): ein Eintrag aus der Leihliste, Dauer und Rabatt nach Stufe
function PG.angebotTest(prog, scheme)
    PGL.sicher()
    local stufe = PG.stufe(scheme.tier)
    PG.s.zuletzt[prog.prog] = PG.s.zuletzt[prog.prog] or {}
    local e = PGR.waehle(PGL.eintraege, prog.kategorien, stufe, PG.s.zuletzt[prog.prog], PG.rnd, PGL.istGueltig)
    if e == nil then
        scheme:setProp("leer", "1")
        HW.log("pg", string.format("Kein Leihmaschinen-Eintrag fuer %s in Stufe %s", prog.prog, stufe))
        return false
    end
    local _, namen = PGL.pfade(e)
    local zl = PG.s.zuletzt[prog.prog]
    zl[#zl + 1] = e.id
    while #zl > 4 do table.remove(zl, 1) end
    local monate = PGR.dauer(stufe, prog.minMonate, PG.rnd)
    scheme:setProp("leihId", e.id)
    scheme:setProp("leihPfad", e.pfad)      -- der Spieler-PC prueft damit die Hofrolle
    local titel = namen[1] or e.name
    scheme:setProp("titel", titel)
    scheme:setProp("namen", table.concat(namen, " + "))
    scheme:setProp("listenpreis", PGL.preis(e))
    scheme:setProp("monate", monate)
    scheme:setProp("rabatt", PGR.RABATT[stufe] or 15)
    scheme:setProp("stufe", stufe)
    if prog.art == "auflage" then
        scheme:setProp("stunden", PGR.p2Stunden(monate, PG.cfg("P2", "stundenJeMonat")))
    end
    scheme:setProp("expiryMonth", HW.month() + 2)
    PG.angebotRegeln(prog, scheme, e)
    return true
end

-- Regeln "2": alle Konditionen und die Geraete stehen beim Angebot fest
function PG.angebotRegeln(prog, scheme, e, kultur)
    scheme:setProp("regel", PG.REGEL)
    scheme:setProp("rabattGut", PGR.NEU.rabattGut)
    scheme:setProp("rabatt", PGR.NEU.rabatt)
    if prog.art == "test" or prog.art == "auflage" then
        scheme.props.stunden = nil
        scheme:setProp("monate", prog.art == "auflage" and PGR.NEU.aufgabeMonate or math.max(prog.minMonate, PG.rnd(2)))
    end
    if prog.art == "auflage" then
        scheme:setProp("praemieHa", PGR.mal(PGR.NEU.praemieHa, HW.index()))
        scheme:setProp("ab", PG.AB_PRAEMIE)
    end
    if e ~= nil then
        local pfade, namen = PGL.pfade(e, kultur)
        PG.geraeteProps(scheme, pfade, namen)
    end
end

-- selected (Server): Props NEU aus der Leihliste (die Props des Clients werden nie benutzt), Pruefungen, Fahrzeuge stellen
function PG.annehmenTest(prog, scheme)
    local farmId = scheme.farmId
    if HW.state() ~= "normal" then return PG.abbruch(scheme, "hw_pg_msg_abbruch_ruht") end
    PGL.sicher()
    local e = PGL.byId[scheme.props.leihId]
    if e == nil or not PGL.istGueltig(e) then
        return PG.abbruch(scheme, "hw_pg_msg_abbruch_liste")
    end
    local belegt, warum, n = PG.belegtDurch(farmId, prog, scheme)
    if belegt ~= nil then
        local key, wert = PG.belegtGrund(prog, belegt, warum, n)
        return PG.abbruch(scheme, key, nil, wert)
    end
    local neu = PG.istNeu(scheme)
    local gesperrt = neu and PG.gesperrtBis(farmId, prog) or nil
    if gesperrt ~= nil then return PG.abbruch(scheme, "hw_pgl_msg_gesperrt", nil, { monat = gesperrt }) end
    -- die Props kamen vom Client: Kategorie, Stufe, Dauer, Rabatt und Stunden werden hier vom Server neu bestimmt
    local stufe = PG.stufe(scheme.tier)
    local kategorieOk = false
    for _, k in ipairs(prog.kategorien) do
        if k == e.kategorie then kategorieOk = true end
    end
    if not kategorieOk or not PGR.stufeErlaubt(e, stufe) then
        return PG.abbruch(scheme, "hw_pg_msg_abbruch_liste")
    end
    local pfade, namen, fehlt = PGL.pfade(e)
    local ok, fehlend = HW.vehicles.checkLoanList(pfade)
    if fehlt or not ok then
        HW.log("pg", "Leihmaschine nicht im Shop: " .. table.concat(fehlend or {}, ", "))
        return PG.abbruch(scheme, "hw_pg_msg_abbruch_fahrzeug")
    end
    if not PG.rolleErlaubt(farmId, e) then return PG.abbruch(scheme, "hw_pg_msg_abbruch_rolle") end
    setzeFahrzeugProps(scheme, pfade)
    if not PG.platzAmShop(scheme) then return PG.abbruch(scheme, "hw_pg_msg_abbruch_platz") end
    local monate = tonumber(scheme.props.monate) or 1
    scheme:setProp("titel", namen[1] or e.name)
    scheme:setProp("listenpreis", PGL.preis(e))
    PG.geraeteProps(scheme, pfade, namen)
    if neu and prog.art == "auflage" and PG.istFrei(farmId, scheme) then
        -- zu kleine Aufgabe: freies Testen, ohne Ziel und Praemie
        monate = PGR.NEU.aufgabeMonate
        scheme:setProp("frei", "1")
        scheme.props.ziel, scheme.props.praemieHa = nil, nil
        scheme:setProp("rabatt", PGR.NEU.rabatt)
        scheme:setProp("endMonth", HW.month() + monate + 1)
    elseif neu then
        if prog.art == "auflage" then
            monate = PGR.NEU.aufgabeMonate
            scheme:setProp("ziel", PG.zielHa(farmId))
            scheme:setProp("rabattGut", PGR.NEU.rabattGut)
            scheme:setProp("praemieHa", tonumber(scheme.props.praemieHa) or PGR.mal(PGR.NEU.praemieHa, HW.index()))
        elseif monate ~= 1 and monate ~= 2 then
            monate = math.max(prog.minMonate, 1)
        end
        monate = math.max(monate, prog.minMonate)
        scheme:setProp("rabatt", PGR.NEU.rabatt)
        scheme:setProp("endMonth", HW.month() + monate + 1)     -- der angebrochene Monat zaehlt nicht mit
    else
        if not PGR.dauerErlaubt(stufe, prog.minMonate, monate) then monate = math.max(prog.minMonate, 1) end
        scheme:setProp("rabatt", PGR.RABATT[stufe] or 15)
        if prog.art == "auflage" then scheme:setProp("stunden", PGR.p2Stunden(monate, PG.cfg("P2", "stundenJeMonat"))) end
        scheme:setProp("endMonth", HW.month() + monate)
    end
    scheme:setProp("monate", monate)
    local run = PG.lauf(scheme, prog.art)
    run.monate = monate
    scheme:spawnVehicles()
    if scheme.hwAbbruch then return end      -- schon beim Laden gescheitert und gemeldet
    HW.log("pg", string.format("Programm %s angenommen: Hof %s, %s, %d Monate", prog.prog, tostring(farmId), tostring(scheme.props.titel), monate))
    PG.messScan()
    PG.melde(farmId, "hinweis", "hw_pg_msg_angenommen", scheme.props.titel or "", PG.monate(monate))
    return true
end

-- Serverregeln (Betriebsrollen) gelten auch fuer Leihmaschinen
function PG.rolleErlaubt(farmId, e)
    if type(HW.vehicles.rulesAllow) ~= "function" then return true end
    local item = nil
    pcall(function() item = g_storeManager:getItemByXMLFilename(e.pfad) end)
    if item == nil then return true end
    return HW.vehicles.rulesAllow(farmId, item)
end

-- Berichtszeilen fuer den Client (spaetere setProp erreichen den Client nicht - der Stand steht deshalb hier)
function PG.berichtTest(prog, scheme, run)
    prog = PG.progVon(scheme.farmId, scheme, prog)
    local report = {}
    local ende = tonumber(scheme.props.endMonth) or 0
    local rest = math.max(0, ende - HW.month())
    local preis = PG.preisJetzt(scheme, prog, run)
    report[#report + 1] = { cell1 = PG.T("hw_pg_bericht_maschine"), cell2 = scheme.props.titel or "", cell3 = "" }
    report[#report + 1] = { cell1 = PG.T("hw_pg_bericht_rest"), cell2 = HW.anzahlText(rest, "hw_pg_n_monat_1", "hw_pg_n_monate"), cell3 = "" }
    if PG.istAufgabe(scheme) then
        local ist, soll = PG.aufgabeStand(scheme)
        report[#report + 1] = { cell1 = PG.T("hw_pgl_bericht_flaeche"), cell2 = PG.T("hw_pgl_stand_ha", PGR.komma(ist), PGR.zahl(soll)),
            cell3 = PG.aufgabeGeschafft(scheme) and PG.T("hw_pg_bericht_erfuellt") or PG.T("hw_pg_bericht_offen") }
    elseif prog.art == "auflage" then
        local soll = PG.p2Soll(scheme, tonumber(scheme.props.monate) or 1)
        local ist = run.stunden or 0
        local stand = PG.standZelle(ist, soll)
        report[#report + 1] = { cell1 = PG.T("hw_pg_bericht_stunden"), cell2 = PG.T(stand.key, stand[1], stand[2]),
            cell3 = PG.p2Fertig(scheme, ist, tonumber(scheme.props.monate) or 1) and PG.T("hw_pg_bericht_erfuellt") or PG.T("hw_pg_bericht_offen") }
    end
    report[#report + 1] = { cell1 = PG.T("hw_pg_bericht_kaufpreis"), cell2 = PG.geld(preis), cell3 = "" }
    return report
end

function PG.evaluateTest(prog, scheme)
    if scheme.failedToLoadVehicles then
        PG.abbruch(scheme, "hw_pg_msg_abbruch_laden", "sammel")
        return {}
    end
    local run = PG.lauf(scheme, prog.art)
    local ende = tonumber(scheme.props.endMonth)
    if ende == nil then return {} end
    local jetzt = HW.month()
    if prog.art == "auflage" and not PG.istNeu(scheme) then PG.messeStunden(scheme, prog.art) end
    if jetzt >= ende then
        PG.testEnde(prog, scheme, run)
        return {}
    end
    if PGR.vorwarnung(ende, jetzt) then
        PG.melde(scheme.farmId, "sammel", "hw_pg_msg_abholung", scheme.props.titel or "", { geld = PG.preisJetzt(scheme, prog, run) })
    end
    return PG.berichtTest(prog, scheme, run)
end

-- Fehlt die Leihmaschine (oder ein Teil davon)? Faellt ihre Mod aus dem Paket, bleibt sie nach dem Laden als Kennung
-- stehen; nach dem naechsten Speichern kennt RedTape auch die nicht mehr. Dann kostet die Auflage nichts.
function PG.leiheFehlt(scheme)
    PG.fahrzeugeNachladen(scheme)
    if scheme.pendingVehicleUniqueIds ~= nil then return true end
    local soll = 0
    while scheme.props["vehicleToSpawn" .. (soll + 1)] ~= nil do soll = soll + 1 end
    return #(scheme.vehicles or {}) < math.max(1, soll)
end

-- Ende: bei P2 mit nicht erfuellter Auflage die Leihgebuehr; dann geht die Maschine zurueck
function PG.testEnde(prog, scheme, run)
    local farmId = scheme.farmId
    local fehlt = false
    if PG.istNeu(scheme) then
        PG.praemieZahlen(scheme, "sammel")          -- nicht geschafft kostet nichts
    elseif prog.art == "auflage" then
        local monate = tonumber(scheme.props.monate) or 1
        local stunden = PG.messeStunden(scheme, prog.art)
        local erfuellt = PG.p2Fertig(scheme, stunden, monate)
        local lp = tonumber(scheme.props.listenpreis) or 0
        if not erfuellt then
            fehlt = PG.leiheFehlt(scheme)
            if fehlt then
                PG.melde(farmId, "sammel", "hw_pg_msg_leihe_weg", scheme.props.titel or "")
            elseif HW.intro("P2") then
                PG.melde(farmId, "sammel", "hw_pg_msg_auflage_einfuehrung", scheme.props.titel or "", { monat = HW.settings.introEnd("P2") })
            else
                local gebuehr = PGR.p2Gebuehr(lp, monate, PG.cfg("P2", "gebuehrProzent"), PG.cfg("P2", "gebuehrMax"), HW.index())
                local gebucht = HW.money.book(farmId, -gebuehr, "pg_gebuehr")
                if gebucht ~= 0 then
                    PG.jahrZeile(farmId, HW.yearOf()).gebuehr = PG.jahrZeile(farmId, HW.yearOf()).gebuehr + gebucht
                    PG.melde(farmId, "sammel", "hw_pg_msg_auflage_gebuehr", scheme.props.titel or "", { geld = -gebucht }, PG.standZelle(stunden, PG.p2Soll(scheme, monate)))
                end
            end
        else
            PG.melde(farmId, "still", "hw_pg_msg_auflage_erfuellt", scheme.props.titel or "")
        end
    end
    if not fehlt then PG.melde(farmId, "still", "hw_pg_msg_abgeholt", scheme.props.titel or "") end
    PG.beende(scheme)
end

-- ------------------------------------------------------------------ RedTapes Knoepfe (Server): Annehmen, Kauf, Beenden
-- RedTape prueft selbst weder Hof noch Recht und nimmt beides aus dem, was der Spieler-PC schickt.

PG.eigenesEnde = {}

-- Hof des Spielers, der geklickt hat. nil = der Server selbst.
function PG.absender(connection)
    if connection == nil or (type(connection.getIsServer) == "function" and connection:getIsServer()) then return nil end
    local player = nil
    pcall(function()
        player = g_currentMission.connectionsToPlayer ~= nil and g_currentMission.connectionsToPlayer[connection] or nil
        if player == nil and g_currentMission.getPlayerByConnection ~= nil then
            player = g_currentMission:getPlayerByConnection(connection)
        end
    end)
    if player == nil then return nil end
    return player.farmId or 0
end

-- Eigener Hof, und bei Programmen mit Maschine das Hofrecht "Fahrzeuge kaufen"
function PG.darf(connection, von, farmId, mitMaschine)
    if von ~= farmId or not HW.vehicles.isRealFarm(farmId) then
        HW.log("pg", string.format("Klick abgelehnt: Spieler von Hof %s fuer Hof %s", tostring(von), tostring(farmId)))
        return false
    end
    if mitMaschine and not HW.net.hasPermission(connection, farmId, "BUY_VEHICLE") then
        HW.notifyTo(connection, farmId, "hinweis", "hw_pg_msg_recht")
        return false
    end
    return true
end

local function aktivesProgramm(farmId, id)
    for _, a in ipairs(PG.aktive(farmId)) do
        if a.scheme.id == id then return a.scheme, a.prog end
    end
    return nil, nil
end

-- das offene Angebot des Servers zu dem, was der Spieler-PC angenommen hat
function PG.angebotVomServer(wunsch)
    local ss = PG.schemeSystem()
    for _, liste in pairs(ss ~= nil and ss.availableSchemes or {}) do
        for _, o in pairs(liste) do
            if o.id == wunsch.id and o.schemeIndex == wunsch.schemeIndex then return o end
        end
    end
    return nil
end

-- Dauertest vor Ablauf beendet: Gebuehr fuer die genutzten Monate. Sofort zurueck ohne Betriebsstunde kostet nichts.
function PG.vorzeitig(prog, scheme)
    if PG.istNeu(scheme) then
        PG.praemieZahlen(scheme, "hinweis")
        return
    end
    local run = PG.s.run[scheme.id]
    if prog.art ~= "auflage" or scheme.props.frei == "1" or run == nil or scheme.failedToLoadVehicles or HW.intro("P2") then return end
    local monate = tonumber(scheme.props.monate) or 1
    local stunden = PG.messeStunden(scheme, prog.art)
    if PG.p2Fertig(scheme, stunden, monate) then return end
    local genutzt = HW.month() - (tonumber(run.start) or HW.month())
    if genutzt <= 0 and stunden <= 0 then return end
    genutzt = math.max(1, math.min(genutzt, monate))
    if PG.leiheFehlt(scheme) then
        PG.melde(scheme.farmId, "hinweis", "hw_pg_msg_leihe_weg", scheme.props.titel or "")
        return
    end
    local gebuehr = PGR.p2Gebuehr(tonumber(scheme.props.listenpreis) or 0, genutzt, PG.cfg("P2", "gebuehrProzent"), PG.cfg("P2", "gebuehrMax"), HW.index())
    local gebucht = HW.money.book(scheme.farmId, -gebuehr, "pg_gebuehr")
    if gebucht == 0 then return end
    local zeile = PG.jahrZeile(scheme.farmId, HW.yearOf())
    zeile.gebuehr = zeile.gebuehr + gebucht
    PG.melde(scheme.farmId, "hinweis", "hw_pg_msg_auflage_gebuehr", scheme.props.titel or "", { geld = -gebucht },
        PG.standZelle(stunden, PG.p2Soll(scheme, monate)))
end

function PG.annahmeSchluessel(farmId, scheme) return tostring(farmId) .. "|" .. tostring(scheme ~= nil and scheme.id or nil) end

function PG.klickHaken()
    local function haken(name, fn)
        local ev = HW.access.env(HW.access.RT, name)
        if type(ev) ~= "table" then return false end
        return HW.hooks.wrap(ev, "run", "pg", function(orig, self, connection, ...)
            local von = PG.absender(connection)
            if not HW.isServer() or von == nil then return orig(self, connection, ...) end
            if fn(self, connection, von) == false then return end
            return orig(self, connection, ...)
        end, { label = name .. ".run" })
    end
    haken("RTSchemeSelectedEvent", function(self, connection, von)
        local prog = self.scheme ~= nil and PG.progFuerIndex(self.scheme.schemeIndex) or nil
        if prog == nil then return true end
        -- vom Knopf unserer Seite: PG.annehmen hat Hof, Recht und Angebot schon geprueft. Der Dedicated Server reicht die
        -- Annahme ueber seine eigene Verbindung weiter, und die gehoert zu Hof 0 (Test im Spiel 27.12.2026).
        if PG.eigeneAnnahme ~= nil and PG.eigeneAnnahme == PG.annahmeSchluessel(self.farmId, self.scheme) then
            PG.eigeneAnnahme = nil
            return true
        end
        local maschine = prog.art == "test" or prog.art == "auflage"
            or (prog.art == "kultur" and HW.plan.get(self.farmId, "p3_maschine") == "mit")
        if not PG.darf(connection, von, self.farmId, maschine) then return false end
        -- RedTape prueft das nur im Menue: ein zweiter Spieler kann noch den alten Dialog offen haben
        if PG.schonAktiv(self.farmId, prog) then
            PG.antwort(connection, self.farmId, "hw_pg_msg_schon_aktiv")
            return false
        end
        local angebot = PG.angebotVomServer(self.scheme)
        if angebot == nil or PG.genommen(self.farmId, angebot.id) then
            HW.log("pg", "Annahme ohne offenes Angebot abgelehnt: Hof " .. tostring(self.farmId))
            return false
        end
        self.scheme = angebot
        return true
    end)
    haken("RTSchemeBuyVehiclesEvent", function(self, connection, von)
        local scheme = aktivesProgramm(self.farmId, self.schemeId)
        if scheme == nil then return true end
        return PG.darf(connection, von, self.farmId, true)
    end)
    haken("RTSchemeEndedEvent", function(self, connection, von)
        local scheme, prog = aktivesProgramm(self.farmId, self.id)
        if scheme == nil then return true end
        if PG.eigenesEnde[self.id] then
            PG.eigenesEnde[self.id] = nil
            return true
        end
        local maschine = prog.art == "test" or prog.art == "auflage" or (prog.art == "kultur" and scheme.props.mit == "1")
        if not PG.darf(connection, von, self.farmId, maschine) then return false end
        PG.fahrzeugeNachladen(scheme)
        PG.vorzeitig(prog, scheme)
        PG.s.run[self.id] = nil
        return true
    end)
end

-- Stand der Leihmaschine der Kultur fuer die Rueckfrage: geliefert (true/false) und Auflage erfuellt (true/false,
-- nil = noch nicht gezaehlt). Der Spieler-PC kennt beides nur aus dem mitgeschickten Zustand; nil = unbekannt.
function PG.kulturStandKauf(scheme)
    if HW.isServer() then
        PG.fahrzeugeNachladen(scheme)
        local run = PG.s.run[scheme.id]
        local erfuellt = nil
        if run ~= nil and run.ausgewertet then erfuellt = run.erfuellt == true end
        return #(scheme.vehicles or {}) > 0, erfuellt
    end
    local c = PG.client ~= nil and PG.client[scheme.farmId] or nil
    if c == nil then return nil, nil end
    local geliefert, erfuellt = nil, nil
    if c.masch ~= nil then geliefert = c.masch == 1 end
    if c.erf ~= nil then erfuellt = c.erf == 1 end
    return geliefert, erfuellt
end

-- Kaufoption (RedTape-Knopf "Aktion"): Text und Preis aus den Props, der Server entscheidet beim Bestaetigen
function PG.kaufText(prog, scheme)
    if scheme.props.frei == "1" then prog = PG.progVon(scheme.farmId, scheme, prog) end
    local lp = tonumber(scheme.props.listenpreis)
    if lp == nil then return nil end
    local rabatt = tonumber(scheme.props.rabatt) or 15
    local titel = scheme.props.titel or ""
    local basis = PGR.kaufpreis(lp, rabatt)
    scheme:setProp("buyPrice", basis)
    if PG.istNeu(scheme) then
        local gut = PGR.kaufpreis(lp, tonumber(scheme.props.rabattGut) or PGR.NEU.rabattGut)
        local text
        if prog.art == "test" then
            text = PG.T("hw_pgl_kauf_test", titel, PG.geld(basis), rabatt)
        else
            local geschafft = nil
            if HW.isServer() then
                if prog.art == "kultur" then geschafft = PG.p3Geschafft(scheme, PG.s.run[scheme.id])
                else geschafft = PG.aufgabeGeschafft(scheme) end
            end
            if geschafft == true then
                scheme:setProp("buyPrice", gut)
                text = PG.T("hw_pgl_kauf_geschafft", titel, PG.geld(gut))
            else
                text = PG.T("hw_pgl_kauf_offen", titel, PG.geld(gut), PG.geld(basis))
            end
        end
        if prog.art == "kultur" then text = text .. " " .. PG.T("hw_pgl_kauf_praemie_bleibt") end
        return text .. " " .. PG.T("hw_pgl_kauf_weiterverkauf")
    end
    if prog.art == "auflage" then
        local gut = PGR.kaufpreis(lp, PG.cfg("P2", "rabattErfuellt"))
        return PG.T("hw_pg_kauf_frage_auflage", titel, PG.geld(gut), PG.geld(basis))
    elseif prog.art == "kultur" then
        local preis, geschenkt = PGR.p3Kaufpreis(lp, PG.cfg("P3", "kaufProzent"), PG.cfg("P3", "schenkungUnter"), HW.index())
        scheme:setProp("buyPrice", math.max(preis, basis))
        local geliefert, erfuellt = PG.kulturStandKauf(scheme)
        -- nur der Server weiss sicher, ob sie da ist (der Zustand am Spieler-PC kann eine Spielstunde alt sein). Ist nichts da,
        -- lehnt er beim Bestaetigen ab und bucht nichts.
        if geliefert == false and HW.isServer() then return PG.T("hw_pg_kauf_frage_kultur_keine", titel) end
        if erfuellt == true then
            if geschenkt then return PG.T("hw_pg_kauf_frage_kultur_geschenk", titel) end
            return PG.T("hw_pg_kauf_frage_kultur", titel, PG.geld(preis))
        end
        if erfuellt == false then return PG.T("hw_pg_kauf_frage_kultur_verfehlt", titel, PG.geld(basis)) end
        if geschenkt then return PG.T("hw_pg_kauf_frage_kultur_warte_geschenk", titel, PG.geld(basis)) end
        return PG.T("hw_pg_kauf_frage_kultur_warte", titel, PG.geld(basis), PG.geld(preis))
    end
    return PG.T("hw_pg_kauf_frage_test", titel, PG.geld(basis), rabatt)
end

function PG.kaufBestaetigt(scheme)
    if not HW.isServer() then return end     -- laeuft auch auf Clients: nur der Server entscheidet und bucht
    PG.kaufen(scheme)
end

-- ------------------------------------------------------------------ Zugriff auf Farmland-Daten (RedTape-Gatherer)

-- Liefert Liste { id, areaHa, history, lastGrassHarvest } der Farmlands eines Hofs. UNGETESTET im Spiel.
function PG.farmlands(farmId)
    local liste = {}
    local rt = HW.access.rt()
    if rt == nil or rt.InfoGatherer == nil then return liste end
    local keys = HW.access.env(HW.access.RT, "INFO_KEYS")
    if type(keys) ~= "table" then return liste end
    local gatherer = rt.InfoGatherer.gatherers[keys.FARMLANDS]
    if gatherer == nil or g_farmlandManager == nil then return liste end
    for _, farmland in pairs(g_farmlandManager.farmlands) do
        if farmland.farmId == farmId and farmland.field ~= nil then
            local d = gatherer:getFarmlandData(farmland.id)
            liste[#liste + 1] = { id = farmland.id, areaHa = d.areaHa or 0, history = d.fruitHistory or {},
                lastGrassHarvest = d.lastGrassHarvest }
        end
    end
    return liste
end

-- Flaeche mit der Kultur, gemessen wie in der Dezember-Pruefung: die zwoelf Monate bis zum naechsten Dezember, soweit
-- sie schon vorbei sind. RedTape schreibt die Frucht nur zum Monatswechsel fest.
function PG.kulturFlaeche(farmId, kultur)
    local jetzt = HW.month()
    local dezember = jetzt + (12 - HW.monthOfYear()) % 12
    return (PGR.flaecheMitFrucht(PG.farmlands(farmId), kultur, dezember - 11, jetzt))
end

function PG.grasNamen()
    local set = { GRASS = true, MEADOW = true, ALFALFA = true, CLOVER = true }
    return set
end

-- ------------------------------------------------------------------ P3 Kulturpraemie

-- Monate, in denen die Karte diese Frucht saeen bzw. ernten laesst; nil, wenn das Spiel nichts dazu sagt
function PG.kalenderMonate(ft)
    if ft == nil or ft.getIsPlantableInPeriod == nil or ft.getIsHarvestableInPeriod == nil then return nil end
    local mi = g_currentMission ~= nil and g_currentMission.missionInfo or nil
    if mi == nil or mi.growthMode == nil then return nil end
    local saat, ernte = {}, {}
    for periode = 1, 12 do
        local m = PGR.periodeZuMonat(periode)
        local okS, s = pcall(ft.getIsPlantableInPeriod, ft, mi.growthMode, periode)
        local okE, e = pcall(ft.getIsHarvestableInPeriod, ft, mi.growthMode, periode)
        if not okS or not okE then return nil end
        if s then saat[m] = true end
        if e then ernte[m] = true end
    end
    return saat, ernte
end

-- Saatende und Erntemonat der Frucht auf DIESER Karte
function PG.kulturInfo(name)
    local ft = nil
    pcall(function() ft = g_fruitTypeManager.nameToFruitType[string.upper(tostring(name))] end)
    local saat, ernte = PG.kalenderMonate(ft)
    return PGR.kalender(name, saat, ernte)
end

-- Feldfruechte der Karte: ohne Zwischenfruechte und ohne Fruechte, die man auf dieser Karte nie saeen kann
function PG.kulturPoolSpiel()
    local fruechte = {}
    pcall(function()
        for _, ft in pairs(g_fruitTypeManager.fruitTypes) do
            local saat = PG.kalenderMonate(ft)
            if ft.isCatchCrop ~= true and (saat == nil or next(saat) ~= nil) then
                fruechte[#fruechte + 1] = { name = ft.name, allowsSeeding = ft.allowsSeeding,
                    useForFieldMissions = ft.useForFieldMissions, seedRequiredFieldType = ft.seedRequiredFieldType }
            end
        end
    end)
    return PGR.kulturPool(fruechte)
end

-- Kultur des Jahres (einmal je Jahr, gleich fuer alle Hoefe). pool kann fuer Tests uebergeben werden.
function PG.p3Jahresziehung(jahr, pool)
    local p3 = PG.s.p3
    if p3.jahr == jahr and p3.cur ~= nil then return p3.cur, false end
    pool = pool or PG.kulturPoolSpiel()
    -- spaete Ziehung (Januar verpasst): nur Fruechte, die man jetzt noch saeen kann
    local moeglich = nil
    local mj = HW.monthOfYear()
    if jahr == HW.yearOf() and mj > 1 then
        moeglich = function(name) return PG.kulturInfo(name).saatEnde >= mj end
    end
    local kultur, drawn, neu = PGR.ziehung(pool, p3.drawn, p3.letzte, PG.rnd, moeglich)
    if kultur == nil then return nil, false end
    p3.drawn, p3.cur, p3.jahr, p3.letzte = drawn, kultur, jahr, kultur
    p3.gemeldet = p3.gemeldet or 0
    if neu then p3.durchgang = (p3.durchgang or 1) + 1 end
    HW.log("pg", string.format("Kultur des Jahres %d: %s (Durchgang %d, %d von %d gezogen)", jahr, kultur, p3.durchgang or 1, #drawn, #pool))
    return kultur, true
end

function PG.kulturTitel(name)
    local titel = nil
    pcall(function()
        local ft = g_fruitTypeManager.nameToFruitType[string.upper(name)]
        if ft ~= nil and ft.fillType ~= nil then titel = ft.fillType.title end
    end)
    return titel or name
end

-- Textschluessel der Frucht: der Client zeigt den Namen in seiner Sprache
function PG.kulturKey(name)
    local fill = name
    pcall(function()
        local ft = g_fruitTypeManager.nameToFruitType[string.upper(name)]
        if ft ~= nil and ft.fillType ~= nil and ft.fillType.name ~= nil then fill = ft.fillType.name end
    end)
    return "fillType_" .. string.lower(tostring(fill))
end

-- Leihmaschine zur Kultur: passende Kategorie und ein Geraet, das die Frucht wirklich erntet. Unbekannte Fruechte
-- nur, wenn Schneidwerk oder Roder sie ausdruecklich nennen.
function PG.kulturMaschinen(kultur)
    local info = PGR.kulturInfo(kultur)
    if info.maschine ~= nil then return { info.maschine }, false end
    return { "drescher", "ruebenroder", "kartoffelroder" }, true
end

function PG.kulturPasst(e, kultur, streng)
    if not streng then return PGL.kannFrucht(e, kultur) end
    local frucht = string.upper(tostring(kultur))
    if not e.selbstfahrer then return e.fruechte ~= nil and e.fruechte[frucht] == true end
    for _, p in ipairs(e.partner or {}) do
        if p.fruechte ~= nil and p.fruechte[frucht] == true then return true end
    end
    return false
end

-- initialise (Server): Kultur des Jahres, Maschine (falls es fuer die Frucht eine Leihmaschine gibt)
function PG.angebotKultur(prog, scheme)
    local jahr = HW.yearOf()
    local kultur = PG.p3Jahresziehung(jahr)
    if kultur == nil then scheme:setProp("leer", "1"); return false end
    PGL.sicher()
    local info = PG.kulturInfo(kultur)
    local mj = HW.monthOfYear()
    scheme:setProp("fruitType", kultur)
    scheme:setProp("titelKultur", PG.kulturTitel(kultur))
    scheme:setProp("jahr", jahr)
    scheme:setProp("maschine", "0")
    PG.angebotRegeln(prog, scheme)
    scheme:setProp("expiryMonth", PGR.p3Annahmeschluss(HW.month(), mj, info.saatEnde))
    local stufe = PG.stufe(scheme.tier)
    PG.s.zuletzt[prog.prog] = PG.s.zuletzt[prog.prog] or {}
    local kategorien, streng = PG.kulturMaschinen(kultur)
    local e = PGR.waehle(PGL.eintraege, kategorien, stufe, PG.s.zuletzt[prog.prog], PG.rnd, function(x)
        return PGL.istGueltig(x) and PG.kulturPasst(x, kultur, streng)
    end)
    if e ~= nil then
        scheme:setProp("maschine", "1")
        local _, namen = PGL.pfade(e, kultur)
        scheme:setProp("leihId", e.id)
        scheme:setProp("titel", namen[1] or e.name)
        scheme:setProp("listenpreis", PGL.preis(e, kultur))
        if PG.istNeu(scheme) then
            local pfade, alle = PGL.pfade(e, kultur)
            PG.geraeteProps(scheme, pfade, alle)
        else
            scheme:setProp("rabatt", PGR.RABATT[stufe] or 15)
        end
        local zl = PG.s.zuletzt[prog.prog]
        zl[#zl + 1] = e.id
        while #zl > 4 do table.remove(zl, 1) end
    end
    return true
end

-- selected (Server): Wahl "mit/ohne Maschine" aus der Jahresplanung; Maschine kommt erst im Erntemonat
function PG.annehmenKultur(prog, scheme)
    local farmId = scheme.farmId
    if HW.state() ~= "normal" then return PG.abbruch(scheme, "hw_pg_msg_abbruch_ruht") end
    -- Kultur und Jahr gelten vom Server, nicht vom Client
    local p3 = PG.s.p3
    local kultur = p3.cur
    if kultur == nil or scheme.props.fruitType ~= kultur then
        return PG.abbruch(scheme, "hw_pg_msg_abbruch_kultur")
    end
    local belegt, warum, n = PG.belegtDurch(farmId, prog, scheme)
    if belegt ~= nil then
        local key, wert = PG.belegtGrund(prog, belegt, warum, n)
        return PG.abbruch(scheme, key, nil, wert)
    end
    PGL.sicher()
    local wahl = HW.plan.get(farmId, "p3_maschine")
    local mit = (wahl == "mit") and scheme.props.maschine == "1"
    if mit then
        -- Maschine muss zur Kultur und zur Stufe des Hofs passen (die Props kamen vom Client)
        local e0 = PGL.byId[scheme.props.leihId]
        local kategorien, streng = PG.kulturMaschinen(kultur)
        local passt = false
        for _, k in ipairs(kategorien) do
            if e0 ~= nil and e0.kategorie == k then passt = true end
        end
        if not passt or not PG.kulturPasst(e0, kultur, streng) or not PGR.stufeErlaubt(e0, PG.stufe(scheme.tier)) then
            mit = false
            scheme:setProp("maschine", "0")
        else
            scheme:setProp("rabatt", PG.istNeu(scheme) and PGR.NEU.rabatt or PGR.RABATT[PG.stufe(scheme.tier)] or 15)
        end
    end
    local mj = HW.monthOfYear()
    local bisJanuar = ((1 - mj) % 12)
    if bisJanuar == 0 then bisJanuar = 12 end
    scheme:setProp("mit", mit and "1" or "0")
    scheme:setProp("endMonth", HW.month() + bisJanuar)
    local run = PG.lauf(scheme, "kultur")
    run.mit = mit
    run.monate = bisJanuar
    if mit then
        local e = PGL.byId[scheme.props.leihId]
        local pfade, _, fehlt = {}, nil, true
        if e ~= nil and PGL.istGueltig(e) then pfade, _, fehlt = PGL.pfade(e, kultur) end
        if fehlt or not HW.vehicles.checkLoanList(pfade) or not PG.rolleErlaubt(farmId, e) then
            PG.melde(farmId, "hinweis", "hw_pg_msg_kultur_ohne_maschine")
            scheme:setProp("mit", "0")
            run.mit = false
            mit = false
        else
            setzeFahrzeugProps(scheme, pfade)
            scheme:setProp("listenpreis", PGL.preis(e, kultur))
            -- laeuft die Ernte schon, steht die Maschine sofort da (nicht erst beim naechsten Monatswechsel)
            if (not PG.istNeu(scheme) and PG.cfg("P3", "maschineBeiAnnahme") >= 1) or PG.ernteLaeuft(kultur) then
                PG.kulturStellen(scheme, run, "hinweis")
            end
        end
    end
    HW.log("pg", string.format("Kulturpraemie angenommen: Hof %s, %s, %s", tostring(farmId), kultur, mit and "mit Maschine" or "ohne Maschine"))
    PG.melde(farmId, "hinweis", "hw_pg_msg_kultur_flaeche", PG.kulturKey(kultur), PGR.zahl(PG.cfg("P3", "minHa")),
        PGR.komma(PG.kulturFlaeche(farmId, kultur)))
    return true
end

-- Regeln 2: verdient die Kultur den grossen Nachlass? Nach der Auswertung das Ergebnis, vorher die Flaeche von jetzt
function PG.p3Geschafft(scheme, run)
    if run ~= nil and run.ausgewertet then return run.erfuellt == true end
    return PG.kulturFlaeche(scheme.farmId, scheme.props.fruitType or "") + 1e-9 >= PG.cfg("P3", "minHa")
end

-- Zeit fuer die Leihmaschine: ab dem Erntemonat bis November
function PG.ernteLaeuft(kultur)
    local mj = HW.monthOfYear()
    return mj >= PG.kulturInfo(kultur).ernte and mj < 12
end

-- Passt die Maschine an den Shop? Ohne Antwort von RedTape gilt ja (dann meldet es das Laden selbst)
function PG.platzAmShop(scheme)
    local ok, items = pcall(function() return scheme:getVehiclesToSpawn() end)
    return not ok or PG.platzFuer(items)
end

function PG.platzFuer(items)
    local ss = HW.access.env(HW.access.RT, "RTSchemeSystem")
    if type(ss) ~= "table" or type(ss.isSpawnSpaceAvailable) ~= "function" then return true end
    local ok, frei = pcall(ss.isSpawnSpaceAvailable, items)
    return not ok or frei ~= false
end

-- Server: RedTapes Programm-Klasse. "selected" = Anmeldung, "onSpawnedVehicle" = ein Fahrzeug ist geladen oder gescheitert.
function PG.schemeHaken()
    local klasse = HW.access.env(HW.access.RT, "RTScheme")
    if type(klasse) ~= "table" then return false end
    local gesetzt = type(klasse.selected) == "function" and HW.hooks.wrap(klasse, "selected", "guard", function(orig, self, ...)
        -- "guard": auch wenn die Mod ruht, lehnt sie Anmeldungen ab und muss sie bei den Spielern beenden
        PG.inAnnahme = self
        local ok, r = pcall(orig, self, ...)
        if HW.isServer() and HW.state() ~= "normal" and PG.progFuerIndex(self.schemeIndex) ~= nil then
            PG.abbruch(self, "hw_pg_msg_abbruch_ruht")      -- die Schutzschicht hat unsere Annahme uebersprungen
        end
        PG.inAnnahme = nil                    -- auch nach einem Fehler, sonst liesse sich das Programm nie beenden
        if self.hwEnde then
            self.hwEnde = nil
            PG.beende(self)
        end
        if not ok then error(r, 0) end
        return r
    end, { label = "RTScheme.selected" })
    if type(klasse.onSpawnedVehicle) == "function" then
        HW.hooks.wrap(klasse, "onSpawnedVehicle", "pg", function(orig, self, ...)
            local r = orig(self, ...)
            if HW.isServer() then PG.leihSyncScheme(self) end      -- auch RedTapes Leihen
            local fertig = self.failedToLoadVehicles or #(self.pendingVehicleLoadingData or {}) == 0
            local prog = HW.isServer() and PG.progFuerIndex(self.schemeIndex) or nil
            if prog ~= nil and istTest(prog) then
                if self.failedToLoadVehicles then
                    PG.abbruch(self, "hw_pg_msg_abbruch_laden")        -- sofort sagen, nicht erst zum Monatswechsel
                elseif #(self.pendingVehicleLoadingData or {}) == 0 then
                    HW.log("pg", string.format("Leihmaschine steht am Shop: Hof %s, %s", tostring(self.farmId), tostring(self.props.titel)))
                end
            end
            -- die Karten gingen vor dem Laden raus: jetzt mit Kaufen und Preis
            if HW.isServer() and fertig then PG.senden(self.farmId) end
            return r
        end, { label = "RTScheme.onSpawnedVehicle" })
    end
    PG.leihHaken()
    return gesetzt
end

-- Laden gescheitert (RedTape merkt sich das am Programm): aufraeumen, damit es spaeter noch einmal geht
function PG.kulturAufraeumen(scheme, run)
    if not scheme.failedToLoadVehicles then return false end
    pcall(function() scheme:removeVehicles() end)
    scheme.failedToLoadVehicles = false
    scheme.spawnedVehicles = false
    run.gestellt = false
    run.platzMonat = HW.month()
    run.platzTag = PG.spieltag()
    HW.log("pg", "Kultur-Maschine nicht geladen, neuer Versuch spaeter: Hof " .. tostring(scheme.farmId))
    PG.meldeNichtGeliefert(scheme, run)
    return true
end

function PG.spieltag()
    local env = g_currentMission ~= nil and g_currentMission.environment or {}
    return env.currentMonotonicDay or env.currentDay or HW.month()
end

-- dieselbe Meldung bei vollem Shop und gescheitertem Laden, einmal im Monat
function PG.meldeNichtGeliefert(scheme, run)
    if run.platzGemeldet == HW.month() or not PG.ernteLaeuft(scheme.props.fruitType) then return end
    run.platzGemeldet = HW.month()
    PG.melde(scheme.farmId, "hinweis", "hw_pg_msg_kultur_kein_platz")
end

-- Die Maschine genau einmal stellen (Server)
function PG.kulturStellen(scheme, run, stufe)
    if run.gestellt then return false end
    if scheme.pendingVehicleUniqueIds ~= nil or #(scheme.vehicles or {}) > 0 then
        run.gestellt = true          -- steht schon da (Stand ohne Merker)
        return false
    end
    local ok = PG.platzAmShop(scheme)
    if ok then
        run.gestellt = true
        local geladen, fehler = pcall(function() scheme:spawnVehicles() end)
        if not geladen then HW.log("pg", "Kultur-Maschine: " .. tostring(fehler)) end
        ok = geladen and not scheme.failedToLoadVehicles
        if not ok then
            scheme.failedToLoadVehicles = true
            PG.kulturAufraeumen(scheme, run)
        end
    end
    if not ok then
        PG.meldeNichtGeliefert(scheme, run)
        run.platzMonat = HW.month()
        run.platzTag = PG.spieltag()
        return false
    end
    PG.melde(scheme.farmId, stufe, "hw_pg_msg_kultur_maschine", scheme.props.titel or "")
    HW.log("pg", "Kultur-Maschine gestellt: Hof " .. tostring(scheme.farmId))
    return true
end

-- Monatsbeginn und jede Stunde (Server): Maschinen der Kultur-Wahl B kommen im ersten Erntemonat.
-- stuendlich: nach einem Fehlversuch erst im naechsten Monat wieder, im November (es gibt keinen mehr) am naechsten Tag
function PG.kulturMaschinenStellen(stufe, stuendlich)
    for _, a in ipairs(PG.alleAktiven()) do
        local scheme, prog = a.scheme, a.prog
        if prog.art == "kultur" and scheme.props.mit == "1" then
            local run = PG.lauf(scheme, "kultur")
            PG.kulturAufraeumen(scheme, run)
            local warten = stuendlich and run.platzMonat == HW.month()
                and (HW.monthOfYear() < 11 or run.platzTag == PG.spieltag())
            if not warten and PG.ernteLaeuft(scheme.props.fruitType) then
                PG.kulturStellen(scheme, run, stufe or "sammel")
            end
        end
    end
end

function PG.evaluateKultur(prog, scheme)
    local run = PG.lauf(scheme, "kultur")
    PG.kulturAufraeumen(scheme, run)      -- kein Abbruch: die Teilnahme bleibt, die Maschine kommt spaeter
    local jetzt = HW.month()
    local ende = tonumber(scheme.props.endMonth) or (jetzt + 1)
    local farmId = scheme.farmId
    local report = {}
    local kultur = scheme.props.fruitType or ""
    if HW.monthOfYear() == 12 and not run.ausgewertet then
        run.ausgewertet = true
        local flaeche = PGR.flaecheMitFrucht(PG.farmlands(farmId), kultur, jetzt - 11, jetzt)
        local mit = run.mit == true and run.gestellt == true      -- nie geliefert: volle Praemie
        local betrag, erfuellt = PGR.p3Praemie(flaeche, mit, PG.cfg("P3", "praemieHa"), PG.cfg("P3", "minHa"),
            PG.cfg("P3", "maxHa"), PG.cfg("P3", "mitMaschineProzent"), HW.index())
        run.erfuellt = erfuellt
        run.flaeche = flaeche
        local gebucht = 0
        if betrag > 0 then
            gebucht = HW.money.book(farmId, betrag, "pg_praemie")
            local z = PG.jahrZeile(farmId, HW.yearOf())
            z.praemie = z.praemie + gebucht
        end
        run.praemie = gebucht
        if erfuellt then
            PG.melde(farmId, "sammel", "hw_pg_msg_kultur_erfuellt", PG.kulturKey(kultur), PGR.komma(flaeche), { geld = gebucht })
        else
            PG.melde(farmId, "sammel", "hw_pg_msg_kultur_verfehlt", PG.kulturKey(kultur), PGR.komma(flaeche), PGR.zahl(PG.cfg("P3", "minHa")))
        end
    end
    if jetzt >= ende then
        -- Ende: kleine Maschinen werden verschenkt, grosse waren zu 30 % kaeuflich (Knopf in der Zwischenzeit)
        if not PG.istNeu(scheme) and run.erfuellt and run.mit and #(scheme.vehicles or {}) > 0 then
            local preis, geschenkt = PGR.p3Kaufpreis(tonumber(scheme.props.listenpreis) or 0, PG.cfg("P3", "kaufProzent"), PG.cfg("P3", "schenkungUnter"), HW.index())
            if geschenkt then
                PG.kaufen(scheme, "sammel")
                return {}
            end
        end
        if run.mit and not run.gekauft and not run.zurueck then
            PG.melde(farmId, "still", "hw_pg_msg_abgeholt", scheme.props.titel or "")
        end
        PG.beende(scheme)
        return {}
    end
    if PGR.vorwarnung(ende, jetzt) and run.mit and #(scheme.vehicles or {}) > 0 then
        PG.melde(farmId, "sammel", "hw_pg_msg_abholung", scheme.props.titel or "", { geld = PG.preisJetzt(scheme, prog, run) })
    end
    report[#report + 1] = { cell1 = PG.T("hw_pg_bericht_kultur"), cell2 = PG.kulturTitel(kultur), cell3 = "" }
    report[#report + 1] = { cell1 = PG.T("hw_pg_bericht_wahl"), cell2 = run.mit and PG.T("hw_pg_bericht_mit") or PG.T("hw_pg_bericht_ohne"), cell3 = "" }
    if run.ausgewertet then
        report[#report + 1] = { cell1 = PG.T("hw_pg_bericht_flaeche"), cell2 = PGR.komma(run.flaeche or 0) .. " ha",
            cell3 = run.erfuellt and PG.T("hw_pg_bericht_erfuellt") or PG.T("hw_pg_bericht_offen") }
        report[#report + 1] = { cell1 = PG.T("hw_pg_bericht_praemie"), cell2 = PG.geld(run.praemie or 0), cell3 = "" }
    end
    return report
end

-- ------------------------------------------------------------------ P4 Bluehstreifen

function PG.angebotBluehstreifen(prog, scheme)
    scheme:setProp("expiryMonth", HW.month() + 2)
end

function PG.annehmenBluehstreifen(prog, scheme)
    local mj = HW.monthOfYear()
    local bisSept = ((9 - mj) % 12)
    if bisSept == 0 then bisSept = 12 end
    scheme:setProp("endMonth", HW.month() + bisSept)
    PG.lauf(scheme, "bluehstreifen")
    return true
end

function PG.evaluateBluehstreifen(prog, scheme)
    local jetzt = HW.month()
    local ende = tonumber(scheme.props.endMonth) or jetzt
    local farmId = scheme.farmId
    if jetzt < ende then
        return { { cell1 = PG.T("hw_pg_bericht_bis"), cell2 = HW.anzahlText(ende - jetzt, "hw_pg_n_monat_1", "hw_pg_n_monate"), cell3 = "" } }
    end
    -- Pruefmonat: Mai bis August durchgehend Gras, kein Schnitt
    local liste, ids = PGR.grasFlaechen(PG.farmlands(farmId), PG.grasNamen(), jetzt - 4, jetzt - 1)
    local betrag, ha = PGR.p4Praemie(liste, PG.cfg("P4", "praemieHa"), PG.cfg("P4", "maxHa"), HW.index())
    local gebucht = 0
    if betrag > 0 then
        gebucht = HW.money.book(farmId, betrag, "pg_praemie")
        local z = PG.jahrZeile(farmId, HW.yearOf())
        z.praemie = z.praemie + gebucht
    end
    if gebucht > 0 then
        PG.melde(farmId, "sammel", "hw_pg_msg_bluehstreifen_ok", PGR.komma(ha), { geld = gebucht })
    else
        PG.melde(farmId, "still", "hw_pg_msg_bluehstreifen_nichts")
    end
    PG.beende(scheme)
    return {}
end

-- ------------------------------------------------------------------ P9 Tierwohl

-- Monatswerte aus RedTapes Farm-Zaehlern (S, vor dem Zuruecksetzen). UNGETESTET im Spiel.
function PG.tierZaehler(farmId)
    local rt = HW.access.rt()
    if rt == nil or rt.InfoGatherer == nil then return nil end
    local keys = HW.access.env(HW.access.RT, "INFO_KEYS")
    if type(keys) ~= "table" then return nil end
    local gatherer = rt.InfoGatherer.gatherers[keys.FARMS]
    if gatherer == nil then return nil end
    local d = gatherer:getFarmData(farmId)
    if d == nil then return nil end
    local stunden = 24 * 30
    pcall(function()
        local env = g_currentMission.environment
        stunden = 24 * (env.daysPerPeriod or env.plannedDaysPerPeriod or 30)
    end)
    return { tierStunden = d.monthlyAnimalHours or 0, leerStroh = d.monthlyEmptyStrawCount or 0, leerFutter = d.monthlyEmptyFoodCount or 0,
        wenigLeistung = d.monthlyLowProductivityHusbandry or 0, platzMangel = d.monthlyAnimalSpaceViolations or 0, stundenImMonat = stunden }
end

function PG.p9Erfassen(farmId, monat)
    local daten = PG.tierZaehler(farmId)
    if daten == nil then return false end
    local liste = PG.hof(farmId).p9.monate
    for _, m in ipairs(liste) do
        if m.monat == monat then return false end      -- schon erfasst
    end
    liste[#liste + 1] = { monat = monat, gut = PGR.tierwohlMonat(daten, PG.cfg("P9", "mangelStunden")), schnitt = PGR.tierSchnitt(daten.tierStunden, daten.stundenImMonat),
        tiere = daten.tierStunden > 0 }
    while #liste > 12 do table.remove(liste, 1) end
    return true
end

function PG.evaluateTierwohl(prog, scheme)
    local jetzt = HW.month()
    local farmId = scheme.farmId
    PG.p9Erfassen(farmId, jetzt - 1)         -- der gerade beendete Monat (RedTape setzt die Zaehler erst danach zurueck)
    local z = PG.hof(farmId).p9
    local run = PG.lauf(scheme, "tierwohl")
    for i = #z.monate, 1, -1 do         -- Monate einer frueheren, beendeten Teilnahme zaehlen nicht mit
        if (z.monate[i].monat or 0) < (tonumber(run.start) or 0) then table.remove(z.monate, i) end
    end
    local mitTieren, gut = 0, 0
    for _, m in ipairs(z.monate) do
        if m.tiere then mitTieren = mitTieren + 1 end
        if m.gut then gut = gut + 1 end
    end
    if HW.monthOfYear() == 12 and run.bezahltJahr ~= HW.yearOf() then
        run.bezahltJahr = HW.yearOf()           -- je Jahr genau einmal, auch wenn evaluate zweimal laeuft
        local betrag, guteMonate = PGR.p9Praemie(z.monate, PG.cfg("P9", "proTierMonat"), PG.cfg("P9", "max"), HW.index())
        local gebucht = 0
        if betrag > 0 then
            gebucht = HW.money.book(farmId, betrag, "pg_praemie")
            local zz = PG.jahrZeile(farmId, HW.yearOf())
            zz.praemie = zz.praemie + gebucht
        end
        z.monate = {}
        if gebucht > 0 then
            PG.melde(farmId, "sammel", "hw_pg_msg_tierwohl_ok", guteMonate, { geld = gebucht })
        elseif mitTieren > 0 then
            PG.melde(farmId, "still", "hw_pg_msg_tierwohl_nichts")
        end
    end
    return { { cell1 = PG.T("hw_pg_bericht_tierwohl_monate"), cell2 = string.format("%d / %d", gut, mitTieren), cell3 = "" } }
end

-- ------------------------------------------------------------------ P11 Agrardiesel

-- Jede Tankrechnung wird beim Bezahlen gezaehlt (RedTapes Aufstellung erfasst Tankstellen-Kaeufe nicht sauber)
function PG.dieselBuchen(farmId, betrag, moneyType)
    if not HW.settings.isOn("P11") or not HW.vehicles.isRealFarm(farmId) then return end
    if moneyType.statistic ~= "purchaseFuel" and moneyType.title ~= "finance_purchaseFuel" then return end
    local hof = PG.s.diesel[farmId]
    if hof == nil then
        hof = {}
        PG.s.diesel[farmId] = hof
    end
    local monat = HW.month()
    hof[monat] = (hof[monat] or 0) + math.abs(betrag)
end

-- Zaehlfenster: ab Annahme, hoechstens zwoelf Monate
function PG.dieselKosten(farmId, run, bis)
    return PGR.dieselSumme(PG.s.diesel[farmId], math.max(run.start or bis, bis - 11), bis)
end

function PG.evaluateDiesel(prog, scheme)
    local farmId = scheme.farmId
    local jetzt = HW.month()
    local run = PG.lauf(scheme, "diesel")
    local zahltag = HW.monthOfYear() == 12 and run.bezahltJahr ~= HW.yearOf()
    local kosten = PG.dieselKosten(farmId, run, zahltag and jetzt - 1 or jetzt)
    local erst = PGR.p11Erstattung(kosten, PG.cfg("P11", "prozent"), PG.cfg("P11", "max"), HW.index())
    if zahltag then
        run.bezahltJahr = HW.yearOf()           -- je Jahr genau einmal
        local gebucht = 0
        if erst > 0 then
            gebucht = HW.money.book(farmId, erst, "pg_praemie")
            local zz = PG.jahrZeile(farmId, HW.yearOf())
            zz.praemie = zz.praemie + gebucht
        end
        if gebucht > 0 then PG.melde(farmId, "sammel", "hw_pg_msg_diesel_ok", { geld = kosten }, { geld = gebucht }) end
    end
    return { { cell1 = PG.T("hw_pg_bericht_diesel_kosten"), cell2 = PG.geld(kosten), cell3 = "" },
             { cell1 = PG.T("hw_pg_bericht_diesel_erst"), cell2 = PG.geld(erst), cell3 = "" } }
end

-- ------------------------------------------------------------------ P8 Maschinen-Investitionszuschuss

-- Ein vorgemerkter Kauf mit regel = 2 traegt seine Konditionen selbst (prozent, max, halt, frist, xml). Eintraege
-- ohne regel (aeltere Fassung) laufen wie bisher: ihr Satz, Deckel und Fristen aus den Einstellungen.
function PG.p8Frist(kauf)
    return kauf.frist or PG.cfg("P8", "antragMonate")
end

function PG.p8Halt(eintrag)
    return eintrag.halt or eintrag.dauer or PG.cfg("P8", "haltefrist")
end

-- Zuschuss zu einem vorgemerkten Kauf. Eintraege ohne prozent (alte Fassung) behalten die 20 % der Einstellung.
function PG.p8Betrag(kauf)
    if kauf.regel == 2 then return PGR.p8Zuschuss(kauf.preis, kauf.prozent, kauf.max, 1) end
    return PGR.p8Zuschuss(kauf.preis, kauf.prozent or PG.cfg("P8", "prozent"), PG.cfg("P8", "max"), HW.index())
end

function PG.p8Gekauft(farmId, vehicle, preis)
    if not HW.settings.isOn("P8") or farmId == nil or not HW.vehicles.isRealFarm(farmId) then return false end
    local uid = vehicle ~= nil and vehicle.uniqueId or nil
    if uid == nil or PG.s.kaufteile[uid] then return false end
    if (preis or 0) < HW.preis(PG.cfg("P8", "minPreis"), HW.index()) then return false end
    local name = "?"
    pcall(function() name = vehicle:getFullName() end)
    local liste = PG.hof(farmId).p8.kaeufe
    local kauf = { uid = uid, name = name, preis = preis, monat = HW.month(), regel = 2,
        prozent = PG.cfg("P8", "prozent"), max = PGR.mal(PG.cfg("P8", "max"), HW.index()),
        halt = PG.cfg("P8", "haltefrist"), frist = PG.cfg("P8", "antragMonate"), xml = vehicle.configFileName }
    liste[#liste + 1] = kauf
    while #liste > 6 do table.remove(liste, 1) end
    PG.melde(farmId, "hinweis", "hw_pg_msg_p8_moeglich_bis", name, { geld = PG.p8Betrag(kauf) },
        { monat = HW.month() + kauf.frist - 1 })
    return true
end

-- Gehoert die vorgemerkte Maschine dem Hof nicht mehr? Nur "ja", wenn die Fahrzeugliste lesbar und nicht leer ist.
function PG.p8Weg(farmId, uid)
    local anzahl = 0
    pcall(function()
        for _ in pairs(g_currentMission.vehicleSystem.vehicles) do anzahl = anzahl + 1 end
    end)
    return anzahl > 0 and HW.vehicles.find(farmId, uid) == nil
end

-- Antrag (Aktion vom Menue). Liefert ok, grundKey
function PG.p8Antrag(farmId, uid, connection)
    if not HW.isServer() or HW.state() ~= "normal" then return false, "hw_pg_msg_abbruch_ruht" end
    if not HW.settings.isOn("P8") then return false, "hw_pg_msg_p8_aus" end
    local p8 = PG.hof(farmId).p8
    local jahr = HW.yearOf()
    if not PGR.p8JahrFrei(p8.jahr, jahr) then return false, "hw_pg_msg_p8_jahr" end
    local kauf = nil
    for _, k in ipairs(p8.kaeufe) do
        if k.uid == uid then kauf = k end
    end
    if kauf == nil then return false, "hw_pg_msg_p8_unbekannt" end
    if PG.p8Weg(farmId, uid) then return false, "hw_pg_msg_p8_weg" end
    if not PGR.p8AntragOffen(kauf.monat, HW.month(), PG.p8Frist(kauf)) then return false, "hw_pg_msg_p8_frist" end
    local betrag = PG.p8Betrag(kauf)
    local gebucht = HW.money.book(farmId, betrag, "pg_praemie")
    if gebucht <= 0 then return false, "hw_pg_msg_p8_deckel" end
    p8.jahr = jahr
    local dauer = PG.p8Halt(kauf)
    p8.halt[#p8.halt + 1] = { uid = uid, name = kauf.name, zuschuss = gebucht, bis = HW.month() + dauer, von = HW.month(),
        dauer = kauf.regel == 2 and dauer or nil, xml = kauf.xml }
    for i = #p8.kaeufe, 1, -1 do
        if p8.kaeufe[i].uid == uid then table.remove(p8.kaeufe, i) end
    end
    local z = PG.jahrZeile(farmId, jahr)
    z.praemie = z.praemie + gebucht
    PG.antwort(connection, farmId, "hw_pg_msg_p8_bewilligt", kauf.name, { geld = gebucht }, PG.monate(dauer))
    HW.log("pg", string.format("P8 Zuschuss: Hof %d, %s, %d", farmId, tostring(kauf.name), gebucht))
    return true
end

function PG.p8Verkauft(farmId, vehicle, erloes, meldung)
    local uid = vehicle ~= nil and vehicle.uniqueId or nil
    if uid == nil or farmId == nil then return false end
    local p8 = PG.hof(farmId).p8
    for i = #p8.halt, 1, -1 do
        local h = p8.halt[i]
        if h.uid == uid then
            table.remove(p8.halt, i)
            local gehalten = HW.month() - (h.von or HW.month())
            local rueck = PGR.p8Rueckzahlung(h.zuschuss, PG.p8Halt(h), gehalten)
            if rueck > 0 then
                local gebucht = HW.money.book(farmId, -rueck, "pg_rueckzahlung")
                local z = PG.jahrZeile(farmId, HW.yearOf())
                z.rueck = z.rueck + gebucht
                PG.melde(farmId, "hinweis", meldung or "hw_pg_msg_p8_rueckzahlung", h.name, { geld = -gebucht }, PG.monate(PG.p8Halt(h) - gehalten))
            end
            return true
        end
    end
    -- unbeantragter Kauf, der verkauft wird: Antrag erlischt
    for i = #p8.kaeufe, 1, -1 do
        if p8.kaeufe[i].uid == uid then table.remove(p8.kaeufe, i) end
    end
    return false
end

-- Die Bank nimmt Fahrzeuge ohne Verkauf (Rueckgabe, Abholung, Verwertung), alle ueber HW.vehicles.remove. Fuer den
-- Zuschuss gilt das wie ein Verkauf: Vormerkung weg, gezahlter Zuschuss anteilig zurueck.
function PG.bankHaken()
    return HW.hooks.wrap(HW.vehicles, "remove", "pg_p8", function(orig, vehicle, ...)
        local farmId, uid = nil, nil
        pcall(function()
            if vehicle.getOwnerFarmId ~= nil then farmId = vehicle:getOwnerFarmId() else farmId = vehicle.ownerFarmId end
            uid = vehicle.uniqueId
        end)
        local ok = orig(vehicle, ...)
        if ok and uid ~= nil and farmId ~= nil and HW.isServer() and HW.vehicles.isRealFarm(farmId) then
            PG.p8Verkauft(farmId, { uniqueId = uid }, 0, "hw_pg_msg_p8_rueckzahlung_bank")
        end
        return ok
    end, { label = "HW.vehicles.remove" })
end

-- Bild fuer die Karte: kauf.xml ist der Pfad des Servers. "/mods/<Mod>/<Datei>" findet die Seite ueber
-- PG.shopEintrag im Mod-Ordner des Spieler-PCs; Grundspiel und DLC bleiben unveraendert.
function PG.p8Bild(xml)
    local net = HW.vehicles.netFilename(xml)
    if type(net) == "string" and string.sub(net, 1, 8) == "$moddir$" then return "/mods/" .. string.sub(net, 9) end
    return xml
end

-- Kaeufe aus Fassungen vor 1.6.0 haben keinen Pfad gespeichert: dann vom Fahrzeug selbst
local function p8Pfad(eintrag)
    if eintrag.xml ~= nil then return eintrag.xml end
    local pfad = nil
    pcall(function() pfad = g_currentMission.vehicleSystem:getVehicleByUniqueId(eintrag.uid).configFileName end)
    return pfad
end

-- PG.p8Karten(farmId): Maschinen-Zuschuss fuer die Seite Foerderung (offene Kaeufe und laufende Haltefristen, Server)
function PG.p8Karten(farmId)
    local karten = {}
    if not HW.isServer() or not HW.settings.isOn("P8") then return karten end
    local p8, monat = PG.hof(farmId).p8, HW.month()
    local frei = PGR.p8JahrFrei(p8.jahr, HW.yearOf())
    local function karte(id, titel, bild, felder)
        local k = { id = "p8:" .. tostring(id), reiter = "zuschuss", sorte = "maschine", von = "hw_amtf_k_von", titel = titel,
            bild = bild, knoepfe = {} }
        for key, v in pairs(felder) do k[key] = v end
        karten[#karten + 1] = k
    end
    for _, kauf in ipairs(p8.kaeufe) do
        if PGR.p8AntragOffen(kauf.monat, monat, PG.p8Frist(kauf)) and not PG.p8Weg(farmId, kauf.uid) then
            local voll, ende, halt = PG.p8Betrag(kauf), kauf.monat + PG.p8Frist(kauf) - 1, PG.p8Halt(kauf)
            -- Jahresdeckel der Praemien: vorher sagen, was wirklich noch gezahlt wird
            local betrag = math.min(voll, PG.praemieRest(farmId))
            local offen = frei and betrag > 0
            local frage = { key = "hw_amtf_p8_frage", kauf.name, { geld = betrag }, PG.monate(halt) }
            if betrag < voll then
                frage = { key = "hw_amtf_p8_frage_rest", kauf.name, { geld = betrag }, { geld = voll }, PG.monate(halt) }
            end
            karte(kauf.uid, kauf.name, PG.p8Bild(p8Pfad(kauf)), {
                bekommst = { key = "hw_amtf_k_geld", { geld = betrag } }, tust = "hw_amtf_p8_tust",
                bis = { key = "hw_amtf_p8_bis", { monat = ende } },
                ende = { key = "hw_amtf_p8_info_ende", PG.monate(halt) },
                status = not offen and "gesperrt" or (ende <= monat and "endet" or "neu"),
                grund = not frei and "hw_pg_msg_p8_jahr" or (not offen and "hw_pg_msg_p8_deckel" or nil),
                knoepfe = offen and { { aktion = "p8_beantragen", titel = "hw_pg_btn_zuschuss", frage = frage } } or {} })
        end
    end
    for _, h in ipairs(p8.halt) do
        local rueck = PGR.p8Rueckzahlung(h.zuschuss, PG.p8Halt(h), monat - (h.von or monat))
        karte(h.uid, h.name, PG.p8Bild(p8Pfad(h)), {
            bekommst = { key = "hw_amtf_k_gezahlt", { geld = h.zuschuss } }, tust = "hw_amtf_k_tust_nichts",
            bis = { key = "hw_amtf_k_bis_halten", { monat = h.bis - 1 } },
            ende = { key = "hw_amtf_p8_ende_jetzt", { geld = rueck } }, status = "gezahlt" })
    end
    if #karten == 0 then
        karte("info", "hw_amtf_p8_titel", nil, {
            bekommst = { key = "hw_amtf_p8_info_bekommst", PG.cfg("P8", "prozent"), { geld = PGR.mal(PG.cfg("P8", "max"), HW.index()) } },
            tust = { key = "hw_amtf_p8_info_tust", { geld = PGR.mal(PG.cfg("P8", "minPreis"), HW.index()) } },
            bis = { key = "hw_amtf_p8_info_bis", PG.monate(PG.cfg("P8", "antragMonate")) },
            ende = { key = "hw_amtf_p8_info_ende", PG.monate(PG.cfg("P8", "haltefrist")) },
            status = frei and "neu" or "gesperrt", grund = not frei and "hw_pg_msg_p8_jahr" or nil })
    end
    return karten
end

-- Haltefristen abgelaufen / Antragsfristen abgelaufen (Monatsbeginn, Server)
function PG.p8Pflege(monat)
    for farmId, f in pairs(PG.s.farm) do
        for i = #f.p8.halt, 1, -1 do
            if f.p8.halt[i].bis <= monat then table.remove(f.p8.halt, i) end
        end
        for i = #f.p8.kaeufe, 1, -1 do
            if not PGR.p8AntragOffen(f.p8.kaeufe[i].monat, monat, PG.p8Frist(f.p8.kaeufe[i])) then table.remove(f.p8.kaeufe, i) end
        end
    end
    for _, hof in pairs(PG.s.diesel) do          -- aeltere Tankmonate braucht niemand mehr
        local alt = {}
        for m in pairs(hof) do
            if m < monat - 13 then alt[#alt + 1] = m end
        end
        for _, m in ipairs(alt) do hof[m] = nil end
    end
end

-- ------------------------------------------------------------------ Angebote nach einem Neustart, Hof geloescht

-- Offene Angebote, deren Geraet es im Haendler nicht mehr gibt (anderes Mod-Paket, Stand 0.4.x), neu fuellen.
-- Laeuft beim Start, bevor jemand verbunden ist.
function PG.angeboteAuffrischen()
    local ss = PG.schemeSystem()
    if ss == nil or not PGL.geladen then return 0 end
    local n = 0
    for _, offene in pairs(ss.availableSchemes or {}) do
        for _, scheme in ipairs(offene) do
            local prog = PG.progFuerIndex(scheme.schemeIndex)
            local props = scheme.props or {}
            if prog ~= nil and (prog.art == "test" or prog.art == "auflage" or prog.art == "kultur")
                and (props.leer == "1" or props.regel ~= PG.REGEL or (props.leihId ~= nil and PGL.byId[props.leihId] == nil)) then
                local ablauf = props.expiryMonth
                props.leer, props.leihId, props.leihPfad, props.titel, props.namen = nil, nil, nil, nil, nil
                if prog.art == "kultur" then PG.angebotKultur(prog, scheme) else PG.angebotTest(prog, scheme) end
                if ablauf ~= nil then props.expiryMonth = ablauf end
                n = n + 1
            end
        end
    end
    if n > 0 then HW.log("pg", string.format("%d offene Angebote neu aus dem Haendlerbestand gefuellt", n)) end
    return n
end

-- der Hof ist weg: seine Programme und Vormerkungen auch (die Nummer wird neu vergeben)
function PG.hofGeloescht(farmId)
    local ss = PG.schemeSystem()
    local liste = ss ~= nil and ss.activeSchemesByFarm ~= nil and ss.activeSchemesByFarm[farmId] or nil
    if liste ~= nil then
        for i = #liste, 1, -1 do
            if PG.progFuerIndex(liste[i].schemeIndex) ~= nil then
                local scheme = liste[i]
                PG.fahrzeugeNachladen(scheme)
                PG.s.run[scheme.id] = nil
                pcall(function() scheme:endScheme() end)
                table.remove(liste, i)
            end
        end
    end
    PG.s.farm[farmId] = nil
    PG.s.diesel[farmId] = nil
    PG.leihbuchHofWeg(farmId)
end
