-- Attrappen fuer das Jahresprogramm: Dorfbrett (BR.fremd, starten), Auftragsketten (hofMaschine, hofBesonderes)
-- und vier kleine Beispiel-Vorhaben (geschenk, kauf, fest, anzahl). Aufgebaut wird erst nach reloadMod.
JStub = {}

local function zeile(ware, notnagel)
    return { seite = "feld", notnagel = notnagel, teile = function(_, c)
        return { { art = "liefer", ware = ware, ziel = math.floor(c.euro / 10), station = 1, sname = "Markt", x = 10, z = 20 } }
    end }
end

function JStub.daten(JP)
    JP.ZEILEN = {
        JF_a = zeile("WHEAT"), JF_b = zeile("BARLEY"), JF_not = zeile("STRAW", true), JF_c = zeile("WOOL"),
        JF_nie = { seite = "feld", teile = function() return nil end },
        JF_trog = { seite = "tiere", teile = function() return { { art = "monat", pruef = "trog", ziel = 2 } } end },
        JF_ges = { seite = "tiere", teile = function() return { { art = "monat", pruef = "gesund", ziel = 1 } } end },
        JF_baum = { seite = "feld", teile = function() return { { art = "pflanz", ziel = 3 } } end },
        JF_steh = { seite = "feld", teile = function() return { { art = "monat", pruef = "stehen", ziel = 1 } } end },
        JF_vor = { seite = "tiere", teile = function() return { { art = "monat", pruef = "vorrat", ziel = 1 } } end },
    }
    local function v(id, art, schwer, tags, etappen, extra)
        local d = { id = id, kapitel = 1, art = art, schwer = schwer, tags = tags, wer = "nachbarin", zustand = "gebraucht",
            faecher = { feld = { "traktor" }, tiere = { "lader" }, beide = { "traktor" } }, etappen = etappen }
        for k, w in pairs(extra or {}) do d[k] = w end
        return d
    end
    local function e(id, rechnung, extra)
        local t = { id = id, rechnung = rechnung, regel = "eine", feld = { "JF_a", "JF_not" }, tiere = { "JF_c" }, min = 50, warten = 0 }
        for k, w in pairs(extra or {}) do t[k] = w end
        return t
    end
    JP.VORHABEN = {
        v("scheune", "geschenk", "feld", { "bau" }, { e(1, 0.3, { freude = "waschen" }), e(2, 0.3, { freude = "rabatt", warten = 1 }),
            e(3, 0.4) }),
        v("herdbuch", "geschenk", "tiere", { "tier" }, { e(1, 0.5, { regel = "beide", tiere = { "JF_trog" } }), e(2, 0.5) }),
        v("nachbar", "kauf", "beide", { "dorf" }, { e(1, 0, { ab = { 3, 4, 5 }, bis = 5 }), e(2, 0, { ab = { 9 }, bis = 10 }) },
            { nachlass = 0.15, wer = "nachbar" }),
        v("fest", "fest", "beide", { "fest" }, { e(1, 0, { regel = "beide" }) }, { zustand = "neu" }),
        v("lehrjahr", "geschenk", "beide", { "lehre" }, { e(1, 1, { regel = "anzahl", n = 2, aus = { "JF_a", "JF_b", "JF_c", "JF_nie" },
            feld = {}, tiere = {} }) }),
    }
end

function JStub.maschine(i, seite)
    return { seite = seite, files = { "m" .. i .. ".xml" }, name = "Marke " .. i, neu = 150000, wert = 100000, age = 30,
        hours = 400, damage = 0.1, wear = 0.1 }
end

-- nach reloadMod: Attrappen einhaengen
function JStub.einbauen()
    local J = JStub
    J.gestartet, J.geliefert, J.lieferErg, J.spaeter, J.fund, J.umsatz = {}, {}, true, false, nil, 300000
    J.lieferGrund, J.fertig, J.bes, J.bauStehen, J.vorratL, J.hb = nil, nil, nil, {}, 0, { staelle = {}, verbrauchFutter = 1000 }
    J.liste = { J.maschine(1, "feld"), J.maschine(2, "tiere") }
    HW.brett = { fremd = {}, dorfFertig = {},
        laeuft = function() return true end,
        starten = function(farmId, z) z.an = true J.gestartet[#J.gestartet + 1] = { farmId = farmId, z = z } return true end,
        hofbild = function() return J.hb end,
        standZelle = function(_, t) return { key = "hw_brett_s_liefer", math.floor(t.stand or 0), t.ziel, "fillType_" .. tostring(t.ware), "Markt" } end,
        nachbarn = function() return { "Bauer Kurz" } end,
        baumSteht = function(x) return J.bauStehen[x] == true end,
        vorrat = function() return J.vorratL end,
    }
    g_currentMission.hofMaschine = { api = 1,
        kandidaten = function(_, w) J.wunsch = w return J.liste end,
        liefern = function(farmId, m, o, fertig)
            if J.lieferErg ~= true then return false, J.lieferGrund end
            J.geliefert[#J.geliefert + 1] = { farmId = farmId, m = m, o = o }
            J.fertig = fertig
            if not J.spaeter then fertig(true) end
            return true
        end,
        letzterGrosserFund = function() return J.fund end,
    }
    g_currentMission.hofBesonderes = function(name, anbieter) J.bes, J.besName = anbieter, name end
    local get = HW.facts.get
    HW.facts.get = function(key, farmId, fallback)
        if key == "umsatz12" then return J.umsatz end
        return get(key, farmId, fallback)
    end
    JStub.daten(HW.jahr)
end

-- Neuer Lauf: Hof 1 mit Spieler, alt genug fuer ein Angebot
function JStub.setup(o)
    o = o or {}
    if g_currentMission ~= nil then
        g_currentMission.hofMenu, g_currentMission.hofText, g_currentMission.hofJahr = nil, nil, nil
        g_currentMission.hofMaschine, g_currentMission.hofBesonderes = nil, nil
    end
    reloadMod{ dedicated = o.dedicated ~= false, keepFiles = o.keepFiles }
    JStub.einbauen()
    if o.vorStart ~= nil then o.vorStart() end
    Stub.start()
    Stub.newConnection(1)
    local JP = HW.jahr
    if not o.keepFiles then
        JP.hof(1).start = HW.month() - (o.alter or 6)
        g_farmManager:getFarmById(1).money = o.geld or 500000
    end
    JStub.takt()
    return JP
end

function JStub.takt() Stub.update(6000) end
function JStub.monat(n)
    for _ = 1, n or 1 do
        Stub.nextMonth(1)
        JStub.takt()
    end
end
function JStub.geld(id) return g_farmManager:getFarmById(id or 1).money end
function JStub.karte(key)
    for _, k in ipairs(HW.jahr.karten(1)) do
        if k.key == key or (string.sub(key, -1) == ":" and string.sub(k.key, 1, #key) == key) then return k end
    end
    return nil
end
function JStub.knopf(key, id) return JStub.bes.action(1, key, id, nil) end
-- alle Wege der laufenden Etappe melden wie das Dorfbrett
function JStub.liefereAlles(farmId)
    local anbieter = HW.brett.fremd.jahr
    for _, z in ipairs(anbieter.liste(farmId or 1)) do
        local monat = false
        for _, t in ipairs(z.teile) do
            if t.art == "monat" then monat = true else t.stand = t.ziel end
        end
        if not monat then
            z.fertig = true
            anbieter.fertig(farmId or 1, z)
        end
    end
end
