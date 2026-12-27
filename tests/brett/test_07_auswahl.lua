-- Dorfbrett Stufe 2: welche Zettel haengen (12.4, 12.5 und die Bedingungen aus 3.8)
local BR
local function setup()
    local m = g_currentMission
    if m ~= nil then m.hofMenu, m.hofPost, m.hofBuchLiefert, m.hofZettelGeschafft, m.hofNachbarn = nil, nil, nil, nil, nil end
    reloadMod{ dedicated = true }
    BR = HW.brett
    Stub.start()
end

setup()
local nach = {}
for _, k in ipairs(BR.KATALOG) do nach[k.kid] = k end
for _, kid in ipairs({ "F06", "F07", "Z04" }) do T.ok(nach[kid] == nil, "kein Lueckenfueller " .. kid) end
for _, kid in ipairs({ "F10", "F11", "F12", "F13", "F14", "F15", "F16", "F17", "F18", "F19", "F20", "F21", "F22",
    "T10", "T11", "T12", "T13", "Z10", "Z11", "Z12", "BF4", "BF5", "BT4", "BT5", "BZ3", "BZ4" }) do
    T.ok(nach[kid] ~= nil, "im Katalog: " .. kid)
end
for _, lang in ipairs({ "de", "en" }) do
    local f = assert(io.open(MOD_ROOT .. "l10n/parts/brett_" .. lang .. ".xml"))
    local s = f:read("*a")
    f:close()
    for _, k in ipairs(BR.KATALOG) do
        for _, e in ipairs({ "_t", "_s" }) do
            T.ok(string.find(s, 'name="hw_brett_' .. k.kid .. e .. '"', 1, true), "Text " .. lang .. " " .. k.kid .. e)
        end
        T.ok(string.find(s, 'name="hw_brett_wer_' .. k.wer .. '"', 1, true), "Absender " .. lang .. " " .. k.wer)
    end
    for _, k in ipairs({ "F21b", "F21c", "Z11b" }) do
        T.ok(string.find(s, 'name="hw_brett_' .. k .. '_t"', 1, true), "Fassung " .. lang .. " " .. k)
    end
end

-- ------------------------------------------------------------------ Bedingungen
local function feld(o)
    local f = { land = 1, ha = 2, x = 1500, z = 500 }
    for k, v in pairs(o) do f[k] = v end
    return f
end
local function welt(o)
    local hb = { felder = 1, staelle = o.staelle or {}, betriebe = {}, fahrzeuge = o.fahrzeuge or { { schaden = 0, lack = 0 } },
        bestand = o.bestand or {}, erzeugt = o.erzeugt or {}, gemacht = {}, erzeugbar = {}, zuwachs = {}, verbrauch = {},
        stationen = o.stationen or { { id = "a", name = "A", preise = { BOARDS = 1, WOOL = 2 }, x = 5, z = 5 } },
        felderInfo = o.felder or {}, geraete = o.geraete or {}, land = o.land ~= false, zaun = o.zaun, baeume = o.baeume or 0,
        acker = 0, wiese = 0, reichweite = o.reichweite, verbrauchFutter = o.futter }
    for _, f in ipairs(hb.felderInfo) do
        if f.gras then hb.wiese = hb.wiese + f.ha else hb.acker = hb.acker + f.ha end
    end
    return hb
end
local function teile(kid, hb, c)
    local ctx = c or {}
    ctx.farmId, ctx.monat, ctx.f, ctx.hb, ctx.kid, ctx.euro = 1, ctx.monat or 16, 1, hb, kid, ctx.euro or 6000
    return nach[kid].teile(hb, ctx)
end
local alles = { walze = true, striegel = true, steine = true, grubber = true, pflug = true, mulch = true, saat = true,
    mahd = true, presse = true, wickler = true, duengen = true, kalk = true }
local acker = { feld{ gesaet = true, bewuchs = true, unkraut = true, steine = true, stoppel = true, frei = true, kalk = true, duengen = true } }
for _, kid in ipairs({ "F10", "F11", "F12", "F13", "F14", "F15", "F16", "F17", "F18" }) do
    T.ok(teile(kid, welt{ felder = acker }) == nil, "ohne Geraet kein " .. kid)
    T.ok(teile(kid, welt{ geraete = alles }) == nil, "ohne passendes Feld kein " .. kid)
    local t = teile(kid, welt{ geraete = alles, felder = acker })
    T.ok(t ~= nil and t[1].art == "flaeche" and t[1].ziel > 0 and t[1].ziel <= 2, "mit Geraet und Feld: " .. kid)
end
T.eq(teile("F11", welt{ geraete = alles, felder = { feld{ gesaet = true, ha = 1 } } })[1].ziel, 0.5, "A: mindestens ein halber Hektar")
T.eq(teile("F11", welt{ geraete = alles, felder = { feld{ gesaet = true, ha = 40 } } })[1].ziel, 6, "A: hoechstens sechs")
T.eq(teile("F15", welt{ geraete = alles, felder = acker })[1].land, 1, "F15 nennt das Feld")
T.ok(teile("F18", welt{ geraete = alles, felder = acker })[1].zwischen, "F18 nur Zwischenfrucht")
T.ok(teile("F19", welt{ geraete = alles }) == nil and teile("F19", welt{ geraete = alles, felder = acker }) ~= nil, "F19 braucht Wiese oder Stroh")
T.ok(teile("F20", welt{}) == nil and teile("F20", welt{ geraete = alles }) ~= nil, "F20 nur mit Wickler")
T.ok(teile("F21", welt{ land = false }) == nil, "F21 braucht Land")
T.eq(teile("F21", welt{}, { monat = 16 })[1].ziel, 10, "April: zehn pflanzen")           -- Monat 16 = April
T.ok(teile("F21", welt{}, { monat = 19, patenwald = 0 }) == nil, "Juli nur mit Patenwald")
local juli = teile("F21", welt{}, { monat = 19, patenwald = 10 })
T.ok(juli[1].art == "stehen" and juli.satz == "F21b", "Juli: stehen noch alle")
T.eq(teile("F21", welt{}, { monat = 23 }).satz, "F21c", "November: die Waldregel")
T.ok(teile("F22", welt{ baeume = 4 }) == nil and teile("F22", welt{ baeume = 5 }) ~= nil, "F22 braucht Baeume")
local wiese = { feld{ land = 4, gras = true } }
T.ok(teile("T10", welt{ geraete = alles, felder = acker }) == nil and teile("T10", welt{ geraete = alles, felder = wiese }) ~= nil, "T10 nur Wiese")
T.ok(teile("T11", welt{ geraete = alles, felder = wiese }, { monat = 19 }) == nil, "T11 nur nach frueher Mahd")
T.ok(teile("T11", welt{ geraete = alles, felder = wiese }, { monat = 19, gemaeht = { ["4"] = 17 } }) ~= nil, "T11 nach Mahd im Mai")
local stall = { { id = "s", tiere = 10, frei = 0, gesund = 100, verbrauch = 500, frisst = {} } }
T.ok(teile("T12", welt{ staelle = stall }) == nil and teile("T12", welt{ staelle = stall, zaun = true }) ~= nil, "T12 nur mit Zaun")
T.ok(teile("T13", welt{ geraete = alles, felder = wiese, reichweite = 9, futter = 1000 }) == nil, "T13 nicht bei vollem Lager")
T.eq(teile("T13", welt{ geraete = alles, felder = wiese, reichweite = 3, futter = 1000 })[1].ziel, 2000, "T13: zwei Monatsbedarfe")
T.ok(teile("Z10", welt{ geraete = { saat = true }, felder = acker }) == nil, "Z10 braucht beide Geraete")
local z10 = teile("Z10", welt{ geraete = alles, felder = acker })
T.ok(z10[1].arbeit == "saat" and z10[2].arbeit == "walze" and z10[1].land == z10[2].land, "Z10: saeen und walzen auf demselben Feld")
local z11 = teile("Z11", welt{ baeume = 1 })
T.ok(z11[1].art == "faellen" and z11[2].was == "stamm", "Z11: faellen und bringen")
T.ok(teile("Z11", welt{ baeume = 1, stationen = {} }) == nil, "Z11 ohne Stelle nicht")
T.ok(teile("Z12", welt{ bestand = { BOARDS = 2000 }, erzeugt = { BOARDS = true } }) == nil, "Z12 nur mit genug Holz")
T.eq(teile("Z12", welt{ bestand = { BOARDS = 9000 }, erzeugt = { BOARDS = true } })[1].ziel, 3000, "Z12: eine Fuhre")
-- besondere: Aufwand waechst mit den ausgewuerfelten Minuten
T.eq(teile("BF4", welt{}, { min = 30 })[1].ziel, 24, "BF4 klein")
T.eq(teile("BF4", welt{}, { min = 60 })[1].ziel, 48, "BF4 gross")
T.eq(teile("BT4", welt{ staelle = stall, zaun = true }, { min = 45 })[1].ziel, 90, "BT4")
T.eq(teile("BZ4", welt{ baeume = 9 }, { min = 40 })[2].ziel, 8, "BZ4: doppelt so viele pflanzen")
T.ok(teile("BF5", welt{ geraete = alles, felder = acker }, { min = 24 })[2].arbeit == "walze", "BF5")
local bz3 = teile("BZ3", welt{ bestand = { BOARDS = 20000, WOOL = 9000 }, erzeugt = { BOARDS = true, WOOL = true } })
T.ok(bz3[1].was == "ladung" and bz3[2].was == "ladung" and bz3[1].station == bz3[2].station, "BZ3: zwei Fuhren an einen Platz")
T.ok(teile("BT5", welt{ bestand = { WOOL = 9000 }, erzeugt = { WOOL = true } }) ~= nil, "BT5")

-- ------------------------------------------------------------------ Hoechstzahl und Jahreszeit
local function ctx(hb, monat, o)
    o = o or {}
    return { farmId = 1, monat = monat, kal = (monat - 1) % 12 + 1, f = 1, hb = hb, verlauf = o.verlauf or {}, klasse = {},
        oft = o.oft, nurSaison = o.nurSaison, euro = 6000 }
end
local hb = welt{ land = false, geraete = { walze = true }, felder = { feld{ gesaet = true } } }
local k = BR.waehle(ctx(hb, 16), "feld")                               -- April
T.eq(k.kid, "F11", "nur die Walze passt")
T.ok(BR.waehle(ctx(hb, 16, { oft = { F11 = { 6, 9, 12 } } }), "feld") == nil, "nie oefter als dreimal in zwoelf Monaten")
T.ok(BR.waehle(ctx(hb, 16, { oft = { F11 = { 4, 9, 12 } } }), "feld") ~= nil, "der vierte Monat davor zaehlt nicht mehr")
T.ok(BR.saison(nach.F11, 4) and not BR.saison(nach.F11, 6) and not BR.saison(nach.F04, 6) and BR.saison(nach.F04, 1), "Jahreszeit")
hb = welt{ geraete = { walze = true }, felder = { feld{ gesaet = true } }, fahrzeuge = { { schaden = 0.5, lack = 0 } } }
for m = 1, 8 do
    local kk = BR.waehle(ctx(hb, 12 * m + 4, { nurSaison = true }), "feld")
    T.ok(kk ~= nil and BR.saison(kk, 4), "nur Jahreszeit: " .. tostring(kk and kk.kid))
end
local function sparsam(oft)
    local c = ctx(welt{ land = false, geraete = { walze = true }, felder = { feld{ gesaet = true } } }, 16, { oft = oft })
    c.sparen = true
    return BR.waehle(c, "feld")
end
T.ok(sparsam({ F11 = { 9, 12 } }) == nil, "das dritte Mal bleibt fuer die Jahreszeit")
T.ok(sparsam({ F11 = { 12 } }) ~= nil, "das zweite Mal geht")
local st = BR.hof(1)
BR.merkeAushang(st, "F11", 3); BR.merkeAushang(st, "F11", 10); BR.merkeAushang(st, "F11", 16)
T.eq(BR.oft(st.oft, "F11", 17), 2, "nur die letzten zwoelf Monate zaehlen")
T.eq(HW.codec.decode(HW.codec.encode(BR.s)).farms[1].oft.F11[1], 16, "gespeichert")

-- ------------------------------------------------------------------ kleine Hoefe und offene Zusagen
T.ok(BR.klein(0) and BR.klein(29999) and not BR.klein(30000), "kleiner Hof")
T.eq(BR.deckel(10000), 5000, "kleiner Deckel")
local function haenge(umsatz)
    setup()
    Stub.feld(1, "WHEAT", "Katie")
    Stub.station("A", { WHEAT = 1, BOARDS = 1 })
    BR.besonderesJetzt = function() return true end
    HW.facts.get = function(name) if name == "umsatz12" then return umsatz end return nil end
    local gerufen = 0
    local alt = BR.waehle
    BR.waehle = function(c, revier) if c.besonders then gerufen = gerufen + 1 end return alt(c, revier) end
    Stub.newConnection(1)
    Stub.update(10000)
    BR.waehle = alt
    return gerufen
end
T.eq(haenge(1000), 0, "kleiner Hof: kein besonderer Zettel")
T.ok(haenge(100000) > 0, "sonst schon")

setup()
Stub.feld(1, "WHEAT", "Katie")
Stub.newConnection(1)
Stub.update(10000)
HW.facts.get = function(name) if name == "umsatz12" then return BR.WERTE.faktorBasis end return nil end
local s1 = BR.hof(1)
s1.zettel = {
    { id = "a", kid = "F04", revier = "feld", monat = HW.month(), wert = 10000, an = true, teile = { { art = "rep", ziel = 1, stand = 0 } } },
    { id = "b", kid = "F11", revier = "feld", monat = HW.month(), wert = 7000, teile = { { art = "flaeche", arbeit = "walze", ziel = 1 } } },
    { id = "c", kid = "F12", revier = "feld", monat = HW.month(), wert = 6000, teile = { { art = "flaeche", arbeit = "duengen", ziel = 1 } } },
}
local ok, grund = BR.annehmen(1, "b")
T.ok(not ok and grund == "genug", "mehr offener Dank als erlaubt: " .. tostring(grund))
T.ok(BR.annehmen(1, "c") == true, "bis zur Grenze geht es")
for _, z in ipairs(BR.sicht(1).zettel) do
    if z.id == "b" then T.ok(z.genug, "die Sicht sagt es") end
end

-- ------------------------------------------------------------------ Stellen mit Zufahrt
setup()
Stub.station("A", { WHEAT = 1 })
Stub.station("B", { WHEAT = 1 })
Stub.welt.stationen[1].unloadTriggers = {}
Stub.welt.stationen[2].unloadTriggers = { {} }
local liste = BR.stationen({ WHEAT = true })
T.ok(#liste == 1 and liste[1].name == "B", "ohne Abladestelle keine Zufahrt")

-- September: auch ohne Feldgeraete gibt es ausser der Wolle etwas zur Jahreszeit (12.5)
T.ok(BR.saison(nach.T03, 9), "Trog auch im September")
