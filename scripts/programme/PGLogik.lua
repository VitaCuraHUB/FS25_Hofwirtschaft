-- FS25_Hofwirtschaft - Modul 2 Programme: Laufzeit-Logik (Server) und Anzeige-Hilfen (beide Seiten).
-- Rechenregeln stehen in PGRechnen.lua (rein, offline getestet). Hier haengt alles am Spiel/RedTape und ist im Spiel
-- UNGETESTET. Geld nur ueber HW.money.book, Leihe/Kauf nur ueber HW.vehicles, Haken nur der Kern.
-- Nur ASCII.

PG = PG or {}
local unpack = unpack or table.unpack

-- ------------------------------------------------------------------ Zustand (Server, im Spielstand unter hofwirtschaft.pg)

function PG.neuerZustand()
    return {
        p3 = { drawn = {}, cur = nil, jahr = nil, letzte = nil, durchgang = 1 },
        run = {},        -- scheme.id -> { art, stunden, base = { uid = ms }, erfuellt, monate, start }
        zuletzt = {},    -- prog -> { leihId, ... } zuletzt angebotene Eintraege
        farm = {},       -- farmId -> { p8 = { halt = {}, kaeufe = {}, jahr = nil }, p9 = { monate = {} }, jahr = {} }
        kaufteile = {},  -- uniqueId -> true, nur waehrend eines Programm-Kaufs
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
    pcall(function() raw = g_i18n:getText(key, HW.modName) end)
    if select("#", ...) == 0 then return raw end
    local ok, text = pcall(string.format, raw, ...)
    if ok then return text end
    return raw
end

function PG.geld(betrag)
    local text = nil
    pcall(function() text = g_i18n:formatMoney(betrag, 0, true, true) end)
    return text or string.format("%d EUR", PGR.runden(betrag))
end

function PG.melde(farmId, stufe, textKey, ...)
    local args = {}
    for i = 1, select("#", ...) do args[#args + 1] = tostring((select(i, ...))) end
    return HW.notify(farmId, stufe, textKey, unpack(args))
end

function PG.istServer()
    return HW.isServer()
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

-- alle laufenden Programme (aktive Schemes) eines Hofs aus Modul pg: Liste { scheme, prog }
function PG.aktive(farmId)
    local liste = {}
    local ss = PG.schemeSystem()
    if ss == nil then return liste end
    local alle = ss.activeSchemesByFarm ~= nil and ss.activeSchemesByFarm[farmId] or {}
    for _, scheme in ipairs(alle) do
        local prog = PG.progFuerIndex(scheme.schemeIndex)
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
            local prog = PG.progFuerIndex(scheme.schemeIndex)
            if prog ~= nil then liste[#liste + 1] = { scheme = scheme, prog = prog, farmId = farmId } end
        end
    end
    return liste
end

-- Programm sauber beenden (RedTape entfernt die Leihfahrzeuge in endScheme)
function PG.beende(scheme)
    PG.s.run[scheme.id] = nil
    local ended = HW.access.env(HW.access.RT, "RTSchemeEndedEvent")
    if ended ~= nil and g_client ~= nil then
        g_client:getServerConnection():sendEvent(ended.new(scheme.id, scheme.farmId))
        return true
    end
    return false
end

-- Abbruch mit Meldung (Loesung steht im Text)
function PG.abbruch(scheme, grundKey, ...)
    HW.log("pg", string.format("Programm %s von Hof %s abgebrochen: %s", tostring(scheme.schemeIndex), tostring(scheme.farmId), grundKey))
    PG.melde(scheme.farmId, "wichtig", grundKey, ...)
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
        if PG.menueAnmelden ~= nil then PG.menueAnmelden() end
        run = { art = art or "test", stunden = 0, base = {}, start = HW.month() }
        PG.s.run[scheme.id] = run
    end
    return run
end

-- Betriebsstunden der Leihmaschine seit Annahme (die Basis wird erst gesetzt, wenn RedTape die Fahrzeug-
-- Betriebsstunden gesetzt hat, also sobald das Fahrzeug in scheme.vehicles steht). Helferstunden zaehlen mit.
function PG.messeStunden(scheme, art)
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
    local lp = tonumber(scheme.props.listenpreis) or 0
    local rabatt = tonumber(scheme.props.rabatt) or PGR.RABATT.D
    if prog.art == "auflage" then
        local stunden = PG.messeStunden(scheme, "test")
        local monate = tonumber(scheme.props.monate) or 1
        local erfuellt = PGR.p2Erfuellt(stunden, monate, PG.cfg("P2", "stundenJeMonat"))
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
function PG.kaufen(scheme)
    if not HW.isServer() or HW.state() ~= "normal" then return false end
    local prog = PG.progFuerIndex(scheme.schemeIndex)
    if prog == nil or (prog.art ~= "test" and prog.art ~= "auflage" and prog.art ~= "kultur") then return false end
    if #(scheme.vehicles or {}) == 0 then
        PG.melde(scheme.farmId, "wichtig", "hw_pg_msg_kauf_keine_maschine")
        return false
    end
    local run = PG.lauf(scheme, prog.art)
    local preis = PG.preisJetzt(scheme, prog, run)
    if type(HW.vehicles.buyLoan) ~= "function" then
        HW.warnOnce("pg:buyLoan", "HW.vehicles.buyLoan fehlt im Kern - Kauf der Leihmaschine nicht moeglich (KERN-WUNSCH.md)")
        PG.melde(scheme.farmId, "wichtig", "hw_pg_msg_kauf_nicht_moeglich")
        return false
    end
    PG.s.kaufteile = {}
    for _, v in ipairs(scheme.vehicles) do
        if v.uniqueId ~= nil then PG.s.kaufteile[v.uniqueId] = true end
    end
    local ok, grund = HW.vehicles.buyLoan(scheme, preis)
    PG.s.kaufteile = {}
    if not ok then
        local key = "hw_pg_msg_kauf_abgelehnt"
        if grund == "geld" then key = "hw_pg_msg_kauf_geld" elseif grund == "sperre" then key = "hw_pg_msg_kauf_sperre" end
        PG.melde(scheme.farmId, "wichtig", key, PG.geld(preis))
        return false
    end
    HW.log("pg", string.format("Leihmaschine gekauft: Hof %s, Programm %s, Preis %d", tostring(scheme.farmId), prog.prog, preis))
    if preis == 0 then
        PG.melde(scheme.farmId, "wichtig", "hw_pg_msg_geschenkt", scheme.props.titel or "")
    else
        PG.melde(scheme.farmId, "wichtig", "hw_pg_msg_gekauft", scheme.props.titel or "", PG.geld(preis))
    end
    PG.beende(scheme)
    return true
end

-- ------------------------------------------------------------------ P1/P2: Angebot, Annahme, Monatslauf

local function setzeFahrzeugProps(scheme, pfade)
    for i = 1, 8 do scheme.props["vehicleToSpawn" .. i] = nil end
    for i, pfad in ipairs(pfade) do scheme:setProp("vehicleToSpawn" .. i, pfad) end
end

-- initialise (Server): ein Eintrag aus der Leihliste, Dauer und Rabatt nach Stufe
function PG.angebotTest(prog, scheme)
    local stufe = PG.stufe(scheme.tier)
    PG.s.zuletzt[prog.prog] = PG.s.zuletzt[prog.prog] or {}
    local e = PGR.waehle(PGL.eintraege, prog.kategorien, stufe, PG.s.zuletzt[prog.prog], PG.rnd, PGL.istGueltig)
    if e == nil then
        scheme:setProp("leer", "1")
        HW.log("pg", string.format("Kein Leihmaschinen-Eintrag fuer %s in Stufe %s", prog.prog, stufe))
        return false
    end
    local vorsatz = e.selbstfahrer and "getreide" or nil
    local pfade, namen = PGL.pfade(e, vorsatz)
    local zl = PG.s.zuletzt[prog.prog]
    zl[#zl + 1] = e.id
    while #zl > 4 do table.remove(zl, 1) end
    local monate = PGR.dauer(stufe, prog.minMonate, PG.rnd)
    scheme:setProp("leihId", e.id)
    local titel = namen[1] or e.name
    scheme:setProp("titel", titel)
    scheme:setProp("namen", table.concat(namen, " + "))
    scheme:setProp("listenpreis", PGL.preis(e, vorsatz))
    scheme:setProp("monate", monate)
    scheme:setProp("rabatt", PGR.RABATT[stufe] or 15)
    scheme:setProp("stufe", stufe)
    if prog.art == "auflage" then
        scheme:setProp("stunden", PGR.p2Stunden(monate, PG.cfg("P2", "stundenJeMonat")))
    end
    scheme:setProp("expiryMonth", HW.month() + 2)
    return true
end

-- selected (Server): Props NEU aus der Leihliste (die Props des Clients werden nie benutzt), Pruefungen, Fahrzeuge stellen
function PG.annehmenTest(prog, scheme)
    local farmId = scheme.farmId
    if HW.state() ~= "normal" then return PG.abbruch(scheme, "hw_pg_msg_abbruch_ruht") end
    local e = PGL.byId[scheme.props.leihId]
    if e == nil or not PGL.istGueltig(e) then
        return PG.abbruch(scheme, "hw_pg_msg_abbruch_liste")
    end
    -- hoechstens 1 Test (P1/P2) je Hof
    for _, a in ipairs(PG.aktive(farmId)) do
        if a.scheme ~= scheme and (a.prog.art == "test" or a.prog.art == "auflage") then
            return PG.abbruch(scheme, "hw_pg_msg_abbruch_limit_test", a.scheme.props.titel or "")
        end
    end
    -- die Props kamen vom Client: Kategorie, Stufe, Dauer, Rabatt und Stunden werden hier vom Server neu bestimmt
    local stufe = PG.stufe(scheme.tier)
    local kategorieOk = false
    for _, k in ipairs(prog.kategorien) do
        if k == e.kategorie then kategorieOk = true end
    end
    if not kategorieOk or not PGR.stufeErlaubt(e, stufe) then
        return PG.abbruch(scheme, "hw_pg_msg_abbruch_liste")
    end
    local vorsatz = e.selbstfahrer and "getreide" or nil
    local pfade, namen, fehlt = PGL.pfade(e, vorsatz)
    local ok, fehlend = HW.vehicles.checkLoanList(pfade)
    if fehlt or not ok then
        HW.log("pg", "Leihmaschine nicht im Shop: " .. table.concat(fehlend or {}, ", "))
        return PG.abbruch(scheme, "hw_pg_msg_abbruch_fahrzeug")
    end
    setzeFahrzeugProps(scheme, pfade)
    local monate = tonumber(scheme.props.monate) or 1
    if not PGR.dauerErlaubt(stufe, prog.minMonate, monate) then monate = math.max(prog.minMonate, 1) end
    scheme:setProp("monate", monate)
    scheme:setProp("rabatt", PGR.RABATT[stufe] or 15)
    if prog.art == "auflage" then scheme:setProp("stunden", PGR.p2Stunden(monate, PG.cfg("P2", "stundenJeMonat"))) end
    scheme:setProp("titel", namen[1] or e.name)
    scheme:setProp("listenpreis", PGL.preis(e, vorsatz))
    scheme:setProp("endMonth", HW.month() + monate)
    local run = PG.lauf(scheme, prog.art)
    run.monate = monate
    scheme:spawnVehicles()
    HW.log("pg", string.format("Programm %s angenommen: Hof %s, %s, %d Monate", prog.prog, tostring(farmId), tostring(scheme.props.titel), monate))
    PG.melde(farmId, "sammel", "hw_pg_msg_angenommen", scheme.props.titel or "", monate)
    return true
end

-- Berichtszeilen fuer den Client (spaetere setProp erreichen den Client nicht - der Stand steht deshalb hier)
function PG.berichtTest(prog, scheme, run)
    local report = {}
    local ende = tonumber(scheme.props.endMonth) or 0
    local rest = math.max(0, ende - HW.month())
    local preis = PG.preisJetzt(scheme, prog, run)
    report[#report + 1] = { cell1 = PG.T("hw_pg_bericht_maschine"), cell2 = scheme.props.titel or "", cell3 = "" }
    report[#report + 1] = { cell1 = PG.T("hw_pg_bericht_rest"), cell2 = PG.T("hw_pg_bericht_monate", rest), cell3 = "" }
    if prog.art == "auflage" then
        local soll = tonumber(scheme.props.stunden) or 0
        local ist = run.stunden or 0
        report[#report + 1] = { cell1 = PG.T("hw_pg_bericht_stunden"), cell2 = PGR.stundenText(ist, soll),
            cell3 = PGR.p2Erfuellt(ist, tonumber(scheme.props.monate) or 1, PG.cfg("P2", "stundenJeMonat")) and PG.T("hw_pg_bericht_erfuellt") or PG.T("hw_pg_bericht_offen") }
    end
    report[#report + 1] = { cell1 = PG.T("hw_pg_bericht_kaufpreis"), cell2 = PG.geld(preis), cell3 = "" }
    return report
end

function PG.evaluateTest(prog, scheme)
    if scheme.failedToLoadVehicles then
        PG.abbruch(scheme, "hw_pg_msg_abbruch_laden")
        return {}
    end
    local run = PG.lauf(scheme, prog.art)
    local ende = tonumber(scheme.props.endMonth)
    if ende == nil then return {} end
    local jetzt = HW.month()
    if prog.art == "auflage" then PG.messeStunden(scheme, prog.art) end
    if jetzt >= ende then
        PG.testEnde(prog, scheme, run)
        return {}
    end
    if PGR.vorwarnung(ende, jetzt) then
        PG.melde(scheme.farmId, "wichtig", "hw_pg_msg_abholung", scheme.props.titel or "", PG.geld(PG.preisJetzt(scheme, prog, run)))
    end
    return PG.berichtTest(prog, scheme, run)
end

-- Ende: bei P2 mit nicht erfuellter Auflage die Leihgebuehr; dann geht die Maschine zurueck
function PG.testEnde(prog, scheme, run)
    local farmId = scheme.farmId
    if prog.art == "auflage" then
        local monate = tonumber(scheme.props.monate) or 1
        local stunden = PG.messeStunden(scheme, prog.art)
        local erfuellt = PGR.p2Erfuellt(stunden, monate, PG.cfg("P2", "stundenJeMonat"))
        local lp = tonumber(scheme.props.listenpreis) or 0
        if not erfuellt then
            if HW.intro("P2") then
                PG.melde(farmId, "wichtig", "hw_pg_msg_auflage_einfuehrung", scheme.props.titel or "", HW.settings.introEnd("P2"))
            else
                local gebuehr = PGR.p2Gebuehr(lp, monate, PG.cfg("P2", "gebuehrProzent"), PG.cfg("P2", "gebuehrMax"), HW.index())
                local gebucht = HW.money.book(farmId, -gebuehr, "pg_gebuehr")
                if gebucht ~= 0 then
                    PG.jahrZeile(farmId, HW.yearOf()).gebuehr = PG.jahrZeile(farmId, HW.yearOf()).gebuehr + gebucht
                    PG.melde(farmId, "wichtig", "hw_pg_msg_auflage_gebuehr", scheme.props.titel or "", PGR.stundenText(stunden, PGR.p2Stunden(monate, PG.cfg("P2", "stundenJeMonat"))), PG.geld(-gebucht))
                end
            end
        else
            PG.melde(farmId, "sammel", "hw_pg_msg_auflage_erfuellt", scheme.props.titel or "")
        end
    end
    PG.melde(farmId, "sammel", "hw_pg_msg_abgeholt", scheme.props.titel or "")
    PG.beende(scheme)
end

-- Kaufoption (RedTape-Knopf "Aktion"): Text und Preis aus den Props, der Server entscheidet beim Bestaetigen
function PG.kaufText(prog, scheme)
    local lp = tonumber(scheme.props.listenpreis)
    if lp == nil then return nil end
    local rabatt = tonumber(scheme.props.rabatt) or 15
    local titel = scheme.props.titel or ""
    local basis = PGR.kaufpreis(lp, rabatt)
    scheme:setProp("buyPrice", basis)
    if prog.art == "auflage" then
        local gut = PGR.kaufpreis(lp, PG.cfg("P2", "rabattErfuellt"))
        return PG.T("hw_pg_kauf_frage_auflage", titel, PG.geld(gut), PG.geld(basis))
    elseif prog.art == "kultur" then
        local preis, geschenkt = PGR.p3Kaufpreis(lp, PG.cfg("P3", "kaufProzent"), PG.cfg("P3", "schenkungUnter"), HW.index())
        scheme:setProp("buyPrice", math.max(preis, basis))
        return PG.T("hw_pg_kauf_frage_kultur", titel, PG.geld(preis), PG.geld(basis))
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

function PG.grasNamen()
    local set = { GRASS = true, MEADOW = true, ALFALFA = true, CLOVER = true }
    return set
end

-- ------------------------------------------------------------------ P3 Kulturpraemie

-- Feldfruechte der Karte (Name, allowsSeeding). UNGETESTET im Spiel.
function PG.kulturPoolSpiel()
    local fruechte = {}
    pcall(function()
        for _, ft in pairs(g_fruitTypeManager.fruitTypes) do
            fruechte[#fruechte + 1] = { name = ft.name, allowsSeeding = ft.allowsSeeding }
        end
    end)
    return PGR.kulturPool(fruechte)
end

-- Kultur des Jahres (einmal je Jahr, gleich fuer alle Hoefe). pool kann fuer Tests uebergeben werden.
function PG.p3Jahresziehung(jahr, pool)
    local p3 = PG.s.p3
    if p3.jahr == jahr and p3.cur ~= nil then return p3.cur, false end
    pool = pool or PG.kulturPoolSpiel()
    local kultur, drawn, neu = PGR.ziehung(pool, p3.drawn, p3.letzte, PG.rnd)
    if kultur == nil then return nil, false end
    p3.drawn, p3.cur, p3.jahr, p3.letzte = drawn, kultur, jahr, kultur
    if PG.menueAnmelden ~= nil then PG.menueAnmelden() end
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

-- initialise (Server): Kultur des Jahres, Maschine (falls es fuer die Frucht eine Leihmaschine gibt)
function PG.angebotKultur(prog, scheme)
    local jahr = HW.yearOf()
    local kultur = PG.p3Jahresziehung(jahr)
    if kultur == nil then scheme:setProp("leer", "1"); return false end
    local info = PGR.kulturInfo(kultur)
    local mj = HW.monthOfYear()
    scheme:setProp("fruitType", kultur)
    scheme:setProp("titelKultur", PG.kulturTitel(kultur))
    scheme:setProp("jahr", jahr)
    scheme:setProp("maschine", "0")
    scheme:setProp("expiryMonth", PGR.p3Annahmeschluss(HW.month(), mj, info.saatEnde))
    if info.maschine ~= nil then
        local stufe = PG.stufe(scheme.tier)
        PG.s.zuletzt[prog.prog] = PG.s.zuletzt[prog.prog] or {}
        local nurMitVorsatz = function(e)
            if not PGL.istGueltig(e) then return false end
            if info.vorsatz == "mais" then return PGL.hatVorsatz(e, "mais") end
            return true
        end
        local e = PGR.waehle(PGL.eintraege, { info.maschine }, stufe, PG.s.zuletzt[prog.prog], PG.rnd, nurMitVorsatz)
        if e ~= nil then
            scheme:setProp("maschine", "1")
            local _, namenK = PGL.pfade(e, info.vorsatz)
            scheme:setProp("leihId", e.id)
            scheme:setProp("titel", namenK[1] or e.name)
            scheme:setProp("listenpreis", PGL.preis(e, info.vorsatz))
            scheme:setProp("rabatt", PGR.RABATT[stufe] or 15)
            local zl = PG.s.zuletzt[prog.prog]
            zl[#zl + 1] = e.id
            while #zl > 4 do table.remove(zl, 1) end
        end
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
    for _, a in ipairs(PG.aktive(farmId)) do
        if a.scheme ~= scheme and a.prog.art == "kultur" then
            return PG.abbruch(scheme, "hw_pg_msg_abbruch_limit_kultur")
        end
    end
    local wahl = HW.plan.get(farmId, "p3_maschine")
    local mit = (wahl == "mit") and scheme.props.maschine == "1"
    if mit then
        -- Maschine muss zur Kultur und zur Stufe des Hofs passen (die Props kamen vom Client)
        local e0 = PGL.byId[scheme.props.leihId]
        local kinfo = PGR.kulturInfo(kultur)
        if e0 == nil or e0.kategorie ~= kinfo.maschine or not PGR.stufeErlaubt(e0, PG.stufe(scheme.tier)) then
            mit = false
            scheme:setProp("maschine", "0")
        else
            scheme:setProp("rabatt", PGR.RABATT[PG.stufe(scheme.tier)] or 15)
        end
    end
    local mj = HW.monthOfYear()
    local bisJanuar = ((1 - mj) % 12)
    if bisJanuar == 0 then bisJanuar = 12 end
    local info = PGR.kulturInfo(kultur)
    scheme:setProp("mit", mit and "1" or "0")
    scheme:setProp("endMonth", HW.month() + bisJanuar)
    local run = PG.lauf(scheme, "kultur")
    run.mit = mit
    run.monate = bisJanuar
    if mit then
        local e = PGL.byId[scheme.props.leihId]
        if e == nil or not PGL.istGueltig(e) then
            PG.melde(farmId, "wichtig", "hw_pg_msg_kultur_ohne_maschine")
            mit = false
            scheme:setProp("mit", "0")
            run.mit = false
        else
            local pfade = PGL.pfade(e, info.vorsatz)
            local ok = HW.vehicles.checkLoanList(pfade)
            if not ok then
                PG.melde(farmId, "wichtig", "hw_pg_msg_kultur_ohne_maschine")
                scheme:setProp("mit", "0")
                run.mit = false
                mit = false
            else
                setzeFahrzeugProps(scheme, pfade)
                scheme:setProp("listenpreis", PGL.preis(e, info.vorsatz))
                if PG.cfg("P3", "maschineBeiAnnahme") >= 1 then
                    scheme:spawnVehicles()
                    run.gestellt = true
                end
            end
        end
    end
    HW.log("pg", string.format("Kulturpraemie angenommen: Hof %s, %s, %s", tostring(farmId), kultur, mit and "mit Maschine" or "ohne Maschine"))
    PG.melde(farmId, "sammel", "hw_pg_msg_kultur_angenommen", scheme.props.titelKultur or kultur)
    return true
end

-- Monatsbeginn (Server): Maschinen der Kultur-Wahl B kommen im ersten Erntemonat
function PG.kulturMaschinenStellen()
    for _, a in ipairs(PG.alleAktiven()) do
        local scheme, prog = a.scheme, a.prog
        if prog.art == "kultur" and scheme.props.mit == "1" then
            local run = PG.lauf(scheme, "kultur")
            local info = PGR.kulturInfo(scheme.props.fruitType)
            if not run.gestellt and HW.monthOfYear() == info.ernte then
                scheme:spawnVehicles()
                run.gestellt = true
                PG.melde(scheme.farmId, "wichtig", "hw_pg_msg_kultur_maschine", scheme.props.titel or "")
                HW.log("pg", "Kultur-Maschine gestellt: Hof " .. tostring(scheme.farmId))
            end
        end
    end
end

function PG.evaluateKultur(prog, scheme)
    if scheme.failedToLoadVehicles then
        PG.abbruch(scheme, "hw_pg_msg_abbruch_laden")
        return {}
    end
    local run = PG.lauf(scheme, "kultur")
    local jetzt = HW.month()
    local ende = tonumber(scheme.props.endMonth) or (jetzt + 1)
    local farmId = scheme.farmId
    local report = {}
    local kultur = scheme.props.fruitType or ""
    if HW.monthOfYear() == 12 and not run.ausgewertet then
        run.ausgewertet = true
        local flaeche = PGR.flaecheMitFrucht(PG.farmlands(farmId), kultur, jetzt - 11, jetzt)
        local mit = run.mit == true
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
            PG.melde(farmId, "wichtig", "hw_pg_msg_kultur_erfuellt", PG.kulturTitel(kultur), string.format("%.1f", flaeche), PG.geld(gebucht))
        else
            PG.melde(farmId, "wichtig", "hw_pg_msg_kultur_verfehlt", PG.kulturTitel(kultur), string.format("%.1f", flaeche), PG.cfg("P3", "minHa"))
        end
    end
    if jetzt >= ende then
        -- Ende: kleine Maschinen werden verschenkt, grosse waren zu 30 % kaeuflich (Knopf in der Zwischenzeit)
        if run.erfuellt and run.mit and #(scheme.vehicles or {}) > 0 then
            local preis, geschenkt = PGR.p3Kaufpreis(tonumber(scheme.props.listenpreis) or 0, PG.cfg("P3", "kaufProzent"), PG.cfg("P3", "schenkungUnter"), HW.index())
            if geschenkt then
                PG.kaufen(scheme)
                return {}
            end
        end
        PG.melde(farmId, "sammel", "hw_pg_msg_abgeholt", scheme.props.titel or scheme.props.titelKultur or "")
        PG.beende(scheme)
        return {}
    end
    if PGR.vorwarnung(ende, jetzt) and run.mit and #(scheme.vehicles or {}) > 0 then
        PG.melde(farmId, "wichtig", "hw_pg_msg_abholung", scheme.props.titel or "", PG.geld(PG.preisJetzt(scheme, prog, run)))
    end
    report[#report + 1] = { cell1 = PG.T("hw_pg_bericht_kultur"), cell2 = PG.kulturTitel(kultur), cell3 = "" }
    report[#report + 1] = { cell1 = PG.T("hw_pg_bericht_wahl"), cell2 = run.mit and PG.T("hw_pg_bericht_mit") or PG.T("hw_pg_bericht_ohne"), cell3 = "" }
    if run.ausgewertet then
        report[#report + 1] = { cell1 = PG.T("hw_pg_bericht_flaeche"), cell2 = string.format("%.1f ha", run.flaeche or 0),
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
        return { { cell1 = PG.T("hw_pg_bericht_bis"), cell2 = PG.T("hw_pg_bericht_monate", ende - jetzt), cell3 = "" } }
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
        PG.melde(farmId, "wichtig", "hw_pg_msg_bluehstreifen_ok", string.format("%.1f", ha), PG.geld(gebucht))
    else
        PG.melde(farmId, "wichtig", "hw_pg_msg_bluehstreifen_nichts")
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
        stunden = 24 * (env.plannedDaysPerPeriod or env.daysPerPeriod or 30)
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
    liste[#liste + 1] = { monat = monat, gut = PGR.tierwohlMonat(daten), schnitt = PGR.tierSchnitt(daten.tierStunden, daten.stundenImMonat),
        tiere = daten.tierStunden > 0 }
    while #liste > 12 do table.remove(liste, 1) end
    return true
end

function PG.evaluateTierwohl(prog, scheme)
    local jetzt = HW.month()
    local farmId = scheme.farmId
    PG.p9Erfassen(farmId, jetzt - 1)         -- der gerade beendete Monat (RedTape setzt die Zaehler erst danach zurueck)
    local z = PG.hof(farmId).p9
    local mitTieren, gut = 0, 0
    for _, m in ipairs(z.monate) do
        if m.tiere then mitTieren = mitTieren + 1 end
        if m.gut then gut = gut + 1 end
    end
    local run = PG.lauf(scheme, "tierwohl")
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
            PG.melde(farmId, "wichtig", "hw_pg_msg_tierwohl_ok", tostring(guteMonate), PG.geld(gebucht))
        else
            PG.melde(farmId, "sammel", "hw_pg_msg_tierwohl_nichts")
        end
    end
    return { { cell1 = PG.T("hw_pg_bericht_tierwohl_monate"), cell2 = string.format("%d / %d", gut, mitTieren), cell3 = "" } }
end

-- ------------------------------------------------------------------ P11 Agrardiesel

function PG.evaluateDiesel(prog, scheme)
    local farmId = scheme.farmId
    local jetzt = HW.month()
    local rt = HW.access.rt()
    local lineItems = rt ~= nil and rt.TaxSystem ~= nil and rt.TaxSystem.lineItems ~= nil and rt.TaxSystem.lineItems[farmId] or nil
    local kosten = PGR.kraftstoffKosten(lineItems, jetzt - 11, jetzt)
    local erst = PGR.p11Erstattung(kosten, PG.cfg("P11", "prozent"), PG.cfg("P11", "max"), HW.index())
    local run = PG.lauf(scheme, "diesel")
    if HW.monthOfYear() == 12 and run.bezahltJahr ~= HW.yearOf() then
        run.bezahltJahr = HW.yearOf()           -- je Jahr genau einmal
        local gebucht = 0
        if erst > 0 then
            gebucht = HW.money.book(farmId, erst, "pg_praemie")
            local zz = PG.jahrZeile(farmId, HW.yearOf())
            zz.praemie = zz.praemie + gebucht
        end
        if gebucht > 0 then PG.melde(farmId, "wichtig", "hw_pg_msg_diesel_ok", PG.geld(kosten), PG.geld(gebucht)) end
    end
    return { { cell1 = PG.T("hw_pg_bericht_diesel_kosten"), cell2 = PG.geld(kosten), cell3 = "" },
             { cell1 = PG.T("hw_pg_bericht_diesel_erst"), cell2 = PG.geld(erst), cell3 = "" } }
end

-- ------------------------------------------------------------------ P8 Maschinen-Investitionszuschuss

function PG.p8Gekauft(farmId, vehicle, preis)
    if not HW.settings.isOn("P8") or farmId == nil or farmId == 0 then return false end
    local uid = vehicle ~= nil and vehicle.uniqueId or nil
    if uid == nil or PG.s.kaufteile[uid] then return false end
    if (preis or 0) < PGR.mal(PG.cfg("P8", "minPreis"), HW.index()) then return false end
    local name = "?"
    pcall(function() name = vehicle:getFullName() end)
    local liste = PG.hof(farmId).p8.kaeufe
    if PG.menueAnmelden ~= nil then PG.menueAnmelden() end
    liste[#liste + 1] = { uid = uid, name = name, preis = preis, monat = HW.month() }
    while #liste > 6 do table.remove(liste, 1) end
    PG.melde(farmId, "sammel", "hw_pg_msg_p8_moeglich", name, PG.geld(PGR.p8Zuschuss(preis, PG.cfg("P8", "prozent"), PG.cfg("P8", "max"), HW.index())))
    return true
end

-- Antrag (Aktion vom Menue). Liefert ok, grundKey
function PG.p8Antrag(farmId, uid)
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
    if not PGR.p8AntragOffen(kauf.monat, HW.month(), PG.cfg("P8", "antragMonate")) then return false, "hw_pg_msg_p8_frist" end
    local betrag = PGR.p8Zuschuss(kauf.preis, PG.cfg("P8", "prozent"), PG.cfg("P8", "max"), HW.index())
    local gebucht = HW.money.book(farmId, betrag, "pg_praemie")
    if gebucht <= 0 then return false, "hw_pg_msg_p8_deckel" end
    p8.jahr = jahr
    p8.halt[#p8.halt + 1] = { uid = uid, name = kauf.name, zuschuss = gebucht, bis = HW.month() + PG.cfg("P8", "haltefrist"), von = HW.month() }
    for i = #p8.kaeufe, 1, -1 do
        if p8.kaeufe[i].uid == uid then table.remove(p8.kaeufe, i) end
    end
    local z = PG.jahrZeile(farmId, jahr)
    z.praemie = z.praemie + gebucht
    PG.melde(farmId, "wichtig", "hw_pg_msg_p8_bewilligt", kauf.name, PG.geld(gebucht), PG.cfg("P8", "haltefrist"))
    HW.log("pg", string.format("P8 Zuschuss: Hof %d, %s, %d", farmId, tostring(kauf.name), gebucht))
    return true
end

function PG.p8Verkauft(farmId, vehicle, erloes)
    local uid = vehicle ~= nil and vehicle.uniqueId or nil
    if uid == nil or farmId == nil then return false end
    local p8 = PG.hof(farmId).p8
    for i = #p8.halt, 1, -1 do
        local h = p8.halt[i]
        if h.uid == uid then
            table.remove(p8.halt, i)
            local gehalten = HW.month() - (h.von or HW.month())
            local rueck = PGR.p8Rueckzahlung(h.zuschuss, PG.cfg("P8", "haltefrist"), gehalten)
            if rueck > 0 then
                local gebucht = HW.money.book(farmId, -rueck, "pg_rueckzahlung")
                local z = PG.jahrZeile(farmId, HW.yearOf())
                z.rueck = z.rueck + gebucht
                PG.melde(farmId, "wichtig", "hw_pg_msg_p8_rueckzahlung", h.name, PG.geld(-gebucht), PG.cfg("P8", "haltefrist") - gehalten)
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

-- Haltefristen abgelaufen / Antragsfristen abgelaufen (Monatsbeginn, Server)
function PG.p8Pflege(monat)
    for farmId, f in pairs(PG.s.farm) do
        for i = #f.p8.halt, 1, -1 do
            if f.p8.halt[i].bis <= monat then table.remove(f.p8.halt, i) end
        end
        for i = #f.p8.kaeufe, 1, -1 do
            if not PGR.p8AntragOffen(f.p8.kaeufe[i].monat, monat, PG.cfg("P8", "antragMonate")) then table.remove(f.p8.kaeufe, i) end
        end
    end
end
