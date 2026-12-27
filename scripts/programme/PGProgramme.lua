-- FS25_Hofwirtschaft - Modul 2 Programme: Katalog der Programme und ihre RedTape-Eintraege.
-- IDs kommen ausschliesslich aus HWIds (Kern). Registriert wird IMMER vollstaendig, auf Server und Client gleich.
-- Texte: l10n/parts/pg_de.xml / pg_en.xml, Schluessel hw_pg_<prog>_name / _beschr / _auflage / _folge / _bericht.
-- Nur ASCII.

PG = PG or {}
local unpack = unpack or table.unpack

-- art: "test" (P1), "auflage" (P2), "kultur" (P3), "bluehstreifen" (P4), "tierwohl" (P9), "diesel" (P11).
-- P8 (Investitionszuschuss) hat keinen RedTape-Eintrag: eigener Zustand, Antrag per Menue-Aktion.
PG.PROGRAMME = {
    { prog = "p1_schlepper",   key = "PG_P1_TEST_01", baustein = "P1", art = "test",    gruppe = "SCHLEPPER", kategorien = { "schlepper" },                                   offer = { 1, 2, 3, 4, 9, 10 }, minMonate = 1 },
    { prog = "p1_boden",       key = "PG_P1_TEST_02", baustein = "P1", art = "test",    gruppe = "BODEN",     kategorien = { "boden" },                                       offer = { 2, 3, 4, 8, 9 },     minMonate = 1 },
    { prog = "p1_saat",        key = "PG_P1_TEST_03", baustein = "P1", art = "test",    gruppe = "SAAT",      kategorien = { "saat" },                                        offer = { 2, 3, 4, 8, 9 },     minMonate = 1 },
    { prog = "p1_drescher",    key = "PG_P1_TEST_04", baustein = "P1", art = "test",    gruppe = "DRESCHER",  kategorien = { "drescher" },                                    offer = { 5, 6, 7 },           minMonate = 2 },
    { prog = "p1_hackfrucht",  key = "PG_P1_TEST_05", baustein = "P1", art = "test",    gruppe = "HACKFRUCHT", kategorien = { "ruebenroder", "kartoffelroder" },               offer = { 8, 9 },              minMonate = 2 },
    { prog = "p1_haecksler",   key = "PG_P1_TEST_06", baustein = "P1", art = "test",    gruppe = "HAECKSLER", kategorien = { "haecksler" },                                   offer = { 4, 5, 8, 9 },        minMonate = 2 },
    { prog = "p1_pflege",      key = "PG_P1_TEST_07", baustein = "P1", art = "test",    gruppe = "PFLEGE",    kategorien = { "pflege" },                                      offer = { 2, 3, 4, 5 },        minMonate = 1 },
    { prog = "p1_lader",       key = "PG_P1_TEST_08", baustein = "P1", art = "test",    gruppe = "LADER",     kategorien = { "lader" },                                       offer = { 10, 11, 12, 1 },     minMonate = 1 },
    { prog = "p2_schlepper",   key = "PG_P2_AUFLAGE_01", baustein = "P2", art = "auflage", gruppe = "SCHLEPPER", kategorien = { "schlepper" },                               offer = { 1, 2, 3, 9, 10 },    minMonate = 1 },
    { prog = "p2_ernte",       key = "PG_P2_AUFLAGE_02", baustein = "P2", art = "auflage", gruppe = "ERNTE",   kategorien = { "drescher", "ruebenroder", "kartoffelroder", "haecksler" }, offer = { 5, 6, 7, 8, 9 }, minMonate = 2 },
    { prog = "p2_boden",       key = "PG_P2_AUFLAGE_03", baustein = "P2", art = "auflage", gruppe = "BODEN",   kategorien = { "boden" },                                      offer = { 2, 3, 4, 8, 9 },     minMonate = 1 },
    -- ab Regeln "2": je eine Aufgabe fuer die Saat und fuers Gruenland (Texte in l10n/parts/pgl_*.xml)
    { prog = "p2_saat",        key = "PG_P2_AUFLAGE_21", baustein = "P2", art = "auflage", gruppe = "SAAT",    kategorien = { "saat" },                                       offer = { 2, 3, 4, 8, 9 },     minMonate = 2, texte = "hw_pgl_" },
    { prog = "p2_gruenland",   key = "PG_P2_AUFLAGE_22", baustein = "P2", art = "auflage", gruppe = "GRUENLAND", kategorien = { "gruenland" },                                offer = { 4, 5, 6, 7, 8 },     minMonate = 2, texte = "hw_pgl_" },
    { prog = "p3_kultur",      key = "PG_P3_KULTURPRAEMIE", baustein = "P3", art = "kultur", gruppe = "KULTUR", kategorien = {},                                           offer = { 1, 2, 3, 4, 5, 6, 7, 8, 9, 10 }, minMonate = 1 },
    { prog = "p4_bluehstreifen", key = "PG_P4_BLUEHSTREIFEN", baustein = "P4", art = "bluehstreifen", gruppe = "BLUEHSTREIFEN", kategorien = {},                              offer = { 3, 4 },              minMonate = 1 },
    { prog = "p9_tierwohl",    key = "PG_P9_TIERWOHL", baustein = "P9", art = "tierwohl", gruppe = "TIERWOHL", kategorien = {},                                              offer = nil,                   minMonate = 1 },
    { prog = "p11_diesel",     key = "PG_P11_AGRARDIESEL", baustein = "P11", art = "diesel", gruppe = "DIESEL", kategorien = {},                                              offer = nil,                   minMonate = 1 },
}

-- P8 steht nur in der Textliste und im Menue (kein RedTape-Eintrag)
PG.P8 = { prog = "p8_zuschuss", baustein = "P8" }

-- Einstellungen (Bauplan 3 Modul 2, Startwerte). {baustein, name, vorgabe, min, max}
PG.EINSTELLUNGEN = {
    { "P1", "maxTests", 3, 1, 8 },
    { "P2", "rabattErfuellt", 35, 0, 80 }, { "P2", "stundenJeMonat", 0.5, 0.5, 20 }, { "P2", "gebuehrProzent", 1, 0, 10 }, { "P2", "gebuehrMax", 5000, 0, 50000 },
    { "P3", "praemieHa", 1000, 0, 10000 }, { "P3", "mitMaschineProzent", 60, 10, 100 }, { "P3", "minHa", 2.5, 0, 100 }, { "P3", "maxHa", 30, 1, 500 },
    { "P3", "kaufProzent", 30, 0, 100 }, { "P3", "schenkungUnter", 50000, 0, 500000 }, { "P3", "maschineBeiAnnahme", 0, 0, 1 },
    { "P4", "praemieHa", 800, 0, 10000 }, { "P4", "maxHa", 5, 1, 100 },
    { "P8", "prozent", 20, 0, 100 }, { "P8", "max", 40000, 0, 500000 }, { "P8", "haltefrist", 24, 1, 120 }, { "P8", "antragMonate", 3, 1, 12 }, { "P8", "minPreis", 5000, 0, 500000 },
    { "P9", "proTierMonat", 6, 0, 500 }, { "P9", "max", 6000, 0, 100000 }, { "P9", "mangelStunden", 2, 0, 100 },
    { "P11", "prozent", 15, 0, 100 }, { "P11", "max", 5000, 0, 100000 },
}

-- Seite "Foerderung": sorte = testen / aufgabe / geld, revier = feld / tiere / nil (beide)
local SORTE = { test = "testen", auflage = "aufgabe" }
local REVIER = { p1_boden = "feld", p1_saat = "feld", p1_drescher = "feld", p1_hackfrucht = "feld", p1_pflege = "feld",
    p2_ernte = "feld", p2_boden = "feld", p2_saat = "feld", p2_gruenland = "tiere", p3_kultur = "feld",
    p4_bluehstreifen = "feld", p9_tierwohl = "tiere" }

function PG.textSchluessel(p, teil)
    return (p.texte or "hw_pg_") .. p.prog .. "_" .. teil
end

-- Index nach schemeIndex (feste ID aus HWIds)
PG.byIndex = {}
PG.byProg = {}
for _, p in ipairs(PG.PROGRAMME) do
    p.id = HWIds.get(p.key)
    if p.id ~= nil then PG.byIndex[p.id] = p end
    PG.byProg[p.prog] = p
    p.sorte = SORTE[p.art] or "geld"
    p.revier = REVIER[p.prog]
end

-- ------------------------------------------------------------------ Texte

local function txt(key, ...)
    return PG.T(key, ...)
end

local function nameKey(p) return PG.textSchluessel(p, "name") end

-- Euro-Wert mit Preisniveau fuer Texte (Zahlen kommen aus den Einstellungen, nie fest im Text)
local function euro(baustein, name)
    return PG.geld(PGR.mal(PG.cfg(baustein, name), HW.index()))
end

local function zahl(baustein, name)
    return PGR.zahl(PG.cfg(baustein, name))
end

-- Platzhalter fuer Auflage und Folge je Programmart
local function werte(p, pr)
    if p.art == "auflage" then
        local stunden = "?"
        if tonumber(pr.stunden) ~= nil then
            local z = PG.dauerZelle(PG.p2Soll({ props = pr }, tonumber(pr.monate) or 1))
            stunden = txt(z.key, z[1])
        end
        return { stunden, HW.anzahlText(tonumber(pr.monate) or "?", "hw_pg_n_monat_1", "hw_pg_n_monate") },
            { zahl("P2", "rabattErfuellt"), zahl("P2", "gebuehrProzent"), euro("P2", "gebuehrMax") }
    elseif p.art == "kultur" then
        return { zahl("P3", "minHa"), zahl("P3", "maxHa") },
            { euro("P3", "praemieHa"), zahl("P3", "mitMaschineProzent"), zahl("P3", "kaufProzent"), euro("P3", "schenkungUnter") }
    elseif p.art == "bluehstreifen" then
        return { zahl("P4", "maxHa") }, { euro("P4", "praemieHa") }
    elseif p.art == "tierwohl" then
        return { zahl("P9", "mangelStunden") }, { euro("P9", "proTierMonat"), euro("P9", "max") }
    elseif p.art == "diesel" then
        return {}, { zahl("P11", "prozent"), euro("P11", "max") }
    end
    return {}, {}
end

local function mitWerten(key, w)
    if #w == 0 then return txt(key) end
    return txt(key, unpack(w))
end

-- "Passt zu eurem Hof" nur bei offenen Angeboten und nur, wo der Hof eine Bedingung erfuellen muss
function PG.passtZeile(p, scheme, farmId)
    if p.art == "diesel" or scheme == nil or (tonumber(scheme.farmId) or 0) > 0 then return nil end
    if farmId == nil then pcall(function() farmId = g_currentMission:getFarmId() end) end
    if farmId == nil or farmId <= 0 then return nil end
    local ok, key, wert = pcall(PG.passtNicht, farmId, p, scheme)
    if not ok then return nil end
    if key == nil then return txt("hw_pg_passt_ja") end
    return txt("hw_pg_passt_nein", wert ~= nil and txt(key, wert) or txt(key))
end

-- Auflage und Folge nach den Regeln "2": alles aus den Props des Angebots
local function regelZeilen(p, scheme)
    local pr = scheme.props
    local rabatt, gut = tostring(pr.rabatt or PGR.NEU.rabatt), tostring(pr.rabattGut or PGR.NEU.rabattGut)
    if p.art == "test" then
        return { txt("hw_pgl_test_auflage"), txt("hw_pgl_test_folge", rabatt) }
    elseif p.art == "kultur" then
        return { txt("hw_pg_p3_kultur_auflage", zahl("P3", "minHa"), zahl("P3", "maxHa")),
            txt("hw_pgl_kultur_folge", euro("P3", "praemieHa"), zahl("P3", "mitMaschineProzent"), gut, rabatt) }
    end
    local ziel = tonumber(pr.ziel)
    if ziel == nil then
        local farmId = nil
        pcall(function() farmId = g_currentMission:getFarmId() end)
        ziel = PG.zielHa(farmId or 0)
    end
    local auflage = p.prog == "p2_gruenland" and "hw_pgl_gruenland_auflage"
        or (p.prog == "p2_schlepper" and "hw_pgl_schlepper_auflage" or "hw_pgl_aufgabe_auflage")
    return { txt(auflage, PGR.zahl(ziel)),
        txt("hw_pgl_aufgabe_folge", PG.geld(ziel * (tonumber(pr.praemieHa) or 0)), gut, rabatt) }
end

-- Beschreibung mit den Werten dieses Angebots (Props, auf Server und Client gleich)
local function beschreibung(p, scheme)
    local pr = scheme ~= nil and scheme.props or {}
    local neu = scheme ~= nil and PG.istNeu(scheme)
    local beschrKey = PG.textSchluessel(p, "beschr")
    if neu and p.art == "auflage" and p.texte == nil then beschrKey = "hw_pgl_" .. p.prog .. "_beschr" end
    local basis = txt(beschrKey)
    if pr.leer == "1" then return basis .. "\n" .. txt("hw_pg_zeile_leer") end
    local zusatz = {}
    local aw, fw = werte(p, pr)
    local key = "hw_pg_" .. (p.art == "kultur" and "p3_kultur" or p.prog)
    if p.art == "test" or p.art == "auflage" then
        if pr.titel ~= nil then
            zusatz[#zusatz + 1] = txt("hw_pg_zeile_maschine", pr.namen or pr.titel, HW.anzahlText(tonumber(pr.monate) or "?", "hw_pg_n_monat_1", "hw_pg_n_monate"), PG.geld(tonumber(pr.listenpreis) or 0),
                tostring(pr.rabatt or "?"))
        end
    elseif p.art == "kultur" then
        zusatz[#zusatz + 1] = txt("hw_pg_zeile_kultur", pr.titelKultur or "?")
        if pr.maschine == "1" then
            zusatz[#zusatz + 1] = txt("hw_pg_zeile_kultur_maschine", pr.titel or "?")
            if pr.mit ~= "0" then zusatz[#zusatz + 1] = txt("hw_pg_zeile_kultur_wann", PG.ernteName(pr.fruitType)) end
        end
    end
    if neu and (p.art == "test" or p.art == "auflage" or p.art == "kultur") then
        for _, z in ipairs(regelZeilen(p, scheme)) do zusatz[#zusatz + 1] = z end
    else
        zusatz[#zusatz + 1] = mitWerten(key .. "_auflage", aw)
        zusatz[#zusatz + 1] = mitWerten(key .. "_folge", fw)
    end
    zusatz[#zusatz + 1] = PG.passtZeile(p, scheme)
    return basis .. "\n" .. table.concat(zusatz, "\n")
end

-- Name des Monats, in dem die Leihmaschine der Frucht kommt
function PG.ernteName(kultur)
    local m = PG.kulturInfo(kultur).ernte
    return HW.monthName(m) or tostring(m)
end

-- ------------------------------------------------------------------ Meldung nach der Anmeldung (Spieler-PC)
-- RedTape zeigt nach jeder Anmeldung fest "Holen Sie alle Fahrzeuge im Shop ab". Bei unseren Programmen steht dort
-- stattdessen, was wirklich passiert. Faellt ein Haken aus, bleibt RedTapes Meldung.

local RT_MELDUNG = "rt_info_scheme_selected"
local RT_OHNE_MASCHINE = { bluehstreifen = "hw_pg_angemeldet_bluehstreifen", tierwohl = "hw_pg_angemeldet_tierwohl",
    diesel = "hw_pg_angemeldet_diesel" }

function PG.anmeldeText(scheme, farmId)
    local p = PG.progFuerIndex(scheme.schemeIndex)
    if p ~= nil and scheme.props.frei == "1" then p = PG.progVon(scheme.farmId, scheme, p) end
    if p == nil then return nil end
    local pr = scheme.props
    if p.art == "test" or p.art == "auflage" then
        if pr.titel == nil then return nil end
        return txt("hw_pg_angemeldet_maschine", pr.namen or pr.titel)
    elseif p.art == "kultur" then
        if pr.maschine ~= "1" or HW.plan.get(farmId, "p3_maschine") ~= "mit" then
            return txt("hw_pg_angemeldet_ohne", pr.titelKultur or "?", zahl("P3", "minHa"))
        end
        if (not PG.istNeu(scheme) and PG.cfg("P3", "maschineBeiAnnahme") >= 1) or PG.ernteLaeuft(pr.fruitType) then return txt("hw_pg_angemeldet_ernte") end
        if HW.monthOfYear() < PG.kulturInfo(pr.fruitType).ernte then
            return txt("hw_pg_angemeldet_kommt", PG.ernteName(pr.fruitType))
        end
        return txt("hw_pg_angemeldet_spaet")
    end
    if RT_OHNE_MASCHINE[p.art] == nil then return nil end
    return txt(RT_OHNE_MASCHINE[p.art])
end

local function istRtMeldung(text)
    for _, lies in ipairs({
        function() return HW.access.env(HW.access.RT, "g_i18n"):getText(RT_MELDUNG) end,
        function() return g_i18n:getText(RT_MELDUNG, HW.access.RT) end,
    }) do
        local ok, rt = pcall(lies)
        if ok and text == rt then return true end
    end
    return false
end

function PG.meldungHaken()
    local ev = HW.access.env(HW.access.RT, "RTSchemeSelectedEvent")
    if type(ev) ~= "table" or type(ev.new) ~= "function" or type(InfoDialog) ~= "table" then return false end
    HW.hooks.wrap(ev, "new", "pg", function(orig, scheme, farmId, ...)
        PG.gewaehlt = nil
        if scheme ~= nil and farmId == g_currentMission:getFarmId() then PG.gewaehlt = { scheme = scheme, farmId = farmId } end
        return orig(scheme, farmId, ...)
    end, { label = "RTSchemeSelectedEvent.new" })
    return HW.hooks.wrap(InfoDialog, "show", "pg", function(orig, text, ...)
        local w = PG.gewaehlt
        PG.gewaehlt = nil
        if w ~= nil and istRtMeldung(text) then text = PG.anmeldeText(w.scheme, w.farmId) or text end
        return orig(text, ...)
    end, { label = "InfoDialog.show" })
end

-- Vor der Anmeldung (Spieler-PC): geht sie sicher nicht, sagt ein Fenster warum, und es wird nichts abgeschickt
local function menueSperre(menu)
    local arten = HW.access.env(HW.access.RT, "MenuRedTape").SCHEME_LIST_TYPE
    if menu.schemeDisplaySwitcher:getState() ~= arten.AVAILABLE then return nil end
    local scheme = menu.schemesRenderer.data[arten.AVAILABLE][menu.schemesRenderer.selectedRow]
    local prog = scheme ~= nil and PG.progFuerIndex(scheme.schemeIndex) or nil
    if prog ~= nil and scheme.props.frei == "1" then prog = PG.progVon(scheme.farmId, scheme, prog) end
    if prog == nil then return nil end
    return PG.anmeldeSperre(g_currentMission:getFarmId(), prog, scheme)
end

function PG.anmeldeHaken()
    local menu = HW.access.env(HW.access.RT, "MenuRedTape")
    if type(menu) ~= "table" or type(menu.onSelectOrEndScheme) ~= "function" then return false end
    return HW.hooks.wrap(menu, "onSelectOrEndScheme", "pg", function(orig, self, ...)
        local ok, text = pcall(menueSperre, self)
        if ok and text ~= nil then
            InfoDialog.show(text)
            return
        end
        return orig(self, ...)
    end, { label = "MenuRedTape.onSelectOrEndScheme" })
end

-- ------------------------------------------------------------------ RedTape-Eintrag bauen

local function tiersFuer(p)
    local tiers = {}
    local tabelle = PG.tierTabelle()
    for buchstabe, tier in pairs(tabelle) do
        tiers[tier] = { stufe = buchstabe, band = PGR.BAND[buchstabe] }
    end
    return tiers
end

-- Angebotsfenster der Kultur des Jahres: von Januar bis zum Ende des Saatfensters der gezogenen Frucht. RedTape
-- erzeugt die Angebote beim Monatswechsel VOR unserem Monatslauf, deshalb gilt die Registrierung fuer den naechsten Monat.
local function kulturFensterOffen()
    local naechster = HW.month() + 1
    local p3 = PG.s ~= nil and PG.s.p3 or {}
    if p3.cur == nil or p3.jahr ~= HW.yearOf(naechster) then return true end     -- neues Jahr: beim Angebot gezogen
    return HW.monthOfYear(naechster) <= PG.kulturInfo(p3.cur).saatEnde
end

local function wahrscheinlichkeit(p)
    -- Kein Geraet der Kategorie im Haendler -> Programm wird nie angeboten
    if p.art == "test" or p.art == "auflage" then
        if PGL.anzahl(p.kategorien) == 0 then return 0 end
        -- fuer das Tier-Revier gibt es nur dieses eine Leihprogramm: oefter anbieten
        return p.prog == "p2_gruenland" and 5 or 1
    elseif p.art == "kultur" then
        return 5          -- die Kultur des Jahres soll in ihrem Fenster sicher unter den Angeboten sein
    end
    return 1
end

function PG.baueDef(p)
    local def = {
        name = nameKey(p),
        description = PG.textSchluessel(p, "beschr"),
        report_description = PG.textSchluessel(p, "bericht"),
        duplicationKey = PG.gruppenSchluessel(p),
        autoTierTransition = false,
        tiers = tiersFuer(p),
        selectionProbability = wahrscheinlichkeit(p),
        availabilityProbability = (p.art == "kultur" and not kulturFensterOffen()) and 0 or 1,
        offerMonths = p.offer,
        descriptionFunction = function(info, scheme) return beschreibung(p, scheme) end,
        getNextEvaluationMonth = function(info, scheme)
            local ende = tonumber(scheme.props.endMonth)
            if ende ~= nil then return HW.monthOfYear(ende) end
            return HW.monthOfYear(HW.month() + 1)
        end,
        getExpiryMonth = function(info, scheme) return tonumber(scheme.props.expiryMonth) end,
    }
    if p.art == "test" or p.art == "auflage" then
        def.initialise = function(info, scheme) return PG.angebotTest(p, scheme) end
        def.selected = function(info, scheme, tier) return PG.annehmenTest(p, scheme) end
        def.evaluate = function(info, scheme, tier) return PG.evaluateTest(p, scheme) end
        def.action = {
            description = function(info, scheme) return PG.kaufText(p, scheme) end,
            confirm = function(info, scheme, price) return PG.kaufBestaetigt(scheme) end,
        }
    elseif p.art == "kultur" then
        def.initialise = function(info, scheme) return PG.angebotKultur(p, scheme) end
        def.selected = function(info, scheme, tier) return PG.annehmenKultur(p, scheme) end
        def.evaluate = function(info, scheme, tier) return PG.evaluateKultur(p, scheme) end
        def.action = {
            description = function(info, scheme)
                if scheme.props.mit ~= "1" then return nil end
                return PG.kaufText(p, scheme)
            end,
            confirm = function(info, scheme, price) return PG.kaufBestaetigt(scheme) end,
        }
    elseif p.art == "bluehstreifen" then
        def.initialise = function(info, scheme) return PG.angebotBluehstreifen(p, scheme) end
        def.selected = function(info, scheme, tier) return PG.annehmenBluehstreifen(p, scheme) end
        def.evaluate = function(info, scheme, tier) return PG.evaluateBluehstreifen(p, scheme) end
    elseif p.art == "tierwohl" then
        def.initialise = function(info, scheme) end
        def.selected = function(info, scheme, tier) PG.lauf(scheme, "tierwohl") return true end
        def.evaluate = function(info, scheme, tier) return PG.evaluateTierwohl(p, scheme) end
    elseif p.art == "diesel" then
        def.initialise = function(info, scheme) end
        def.selected = function(info, scheme, tier) PG.lauf(scheme, "diesel") return true end
        def.evaluate = function(info, scheme, tier) return PG.evaluateDiesel(p, scheme) end
    end
    return def
end

-- onRegister (SC): alle IDs des Moduls anmelden. Der Server hat vorher die Leihliste geladen.
function PG.registriereAlle()
    local n = 0
    for _, p in ipairs(PG.PROGRAMME) do
        if p.id ~= nil then
            if HW.rt.registerScheme(p.id, PG.baueDef(p)) then n = n + 1 end
        end
    end
    return n
end
