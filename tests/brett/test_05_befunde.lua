-- Dorfbrett: Befunde aus dem Gegenlesen
local BR
local function setup(o)
    o = o or {}
    local m = g_currentMission
    if m ~= nil then m.hofMenu, m.hofPost, m.hofBuchLiefert, m.hofZettelGeschafft, m.hofNachbarn = nil, nil, nil, nil, nil end
    reloadMod{ dedicated = o.dedicated ~= false, mit = o.mit }
    BR = HW.brett
    BR.WERTE.besonders = false
    Stub.feld(1, "WHEAT", "Katie")
    Stub.silo(1, { WHEAT = 90000 })
    W1 = Stub.stall(1, { tiere = 40, ware = "GOATMILK", futter = 8000 })
    W2 = Stub.stall(1, { tiere = 20, ware = "WOOL", futter = 8000 })
    Stub.station("Markt A", { WHEAT = 0.5, BOARDS = 1, WOOL = 1, GOATMILK = 1 })
    Stub.station("Markt B", { WHEAT = 0.9, BOARDS = 2, WOOL = 2, GOATMILK = 2 })
    Stub.start()
    Stub.newConnection(1)
    Stub.update(10000)
end
local function st() return BR.hof(1) end
local function takt() Stub.update(10000) end
local function farm() return g_farmManager:getFarmById(1) end
local function neu(id, kid, teile, o)
    o = o or {}
    local z = { id = id, kid = kid, revier = "tiere", wer = "amt", monat = HW.month(), wert = o.wert or 3000,
        teile = teile, zuschuss = o.zuschuss, bes = o.bes }
    for _, t in ipairs(teile) do t.stand = 0 end
    st().zettel[#st().zettel + 1] = z
    return z
end
local function liefer(ziel) return { art = "liefer", ware = "WHEAT", ziel = ziel or 100, station = Stub.welt.stationen[1].id, sname = "Markt A" } end

-- 1: Kaeufe von vor dem Annehmen zaehlen nicht
setup()
st().zettel = {}
BR.tierGeld(1, 12000)
Stub.nextMonth()
local z = neu("K", "T05", { { art = "kauf", ziel = 6000 } }, { zuschuss = true })
BR.annehmen(1, "K")
BR.tierGeld(1, 10)
T.eq(z.teile[1].stand, 10, "nur der Kauf nach dem Annehmen zaehlt")
T.ok(not z.fertig, "nicht fertig")
-- Verkaeufe von davor mindern weiter
setup()
st().zettel = {}
BR.tierGeld(1, -2000)
z = neu("K", "T05", { { art = "kauf", ziel = 6000 } }, { zuschuss = true })
BR.annehmen(1, "K")
BR.tierGeld(1, 7000)
T.eq(z.teile[1].stand, 5000, "Verkauf von davor zieht ab")

-- 2: Troege: kein alter Stand, wenn zwischendurch kein Trog-Zettel laeuft
setup()
st().zettel = {}
neu("L", "F02", { liefer() })
local a = neu("A", "T07", { { art = "trog", ziel = 100 } })
BR.annehmen(1, "L"); BR.annehmen(1, "A")
W1.futter = 100; takt(); W1.futter = 300; takt()
T.ok(a.fertig, "erster Trog-Zettel geschafft")
takt()
W1.futter = 9000; takt()
z = neu("B", "BT2", { { art = "trog", ziel = 5000 } }, { bes = true })
BR.annehmen(1, "B")
takt()
T.eq(z.teile[1].stand, 0, "Futter von vorher zaehlt nicht")
T.ok(not z.fertig, "nicht geschenkt")

-- 3: Werkstatt: dasselbe
setup()
st().zettel = {}
local v1 = Stub.vehicle(1, "a.xml", 1000)
local v2 = Stub.vehicle(1, "b.xml", 1000)
v1.damage, v2.damage = 0.3, 0.3
neu("L", "F02", { liefer() })
a = neu("A", "F03", { { art = "rep", ziel = 1 } })
BR.annehmen(1, "L"); BR.annehmen(1, "A")
v1.damage = 0; takt()
T.ok(a.fertig, "erster Werkstatt-Zettel")
takt()
v1.damage = 0.3; takt()
v1.damage, v2.damage = 0, 0; takt()
v1.damage, v2.damage = 0.0, 0.0
z = neu("B", "F04", { { art = "rep", ziel = 2 } }, { bes = true })
BR.annehmen(1, "B")
takt()
T.eq(z.teile[1].stand, 0, "alte Reparaturen zaehlen nicht")
BR.letzte[1], BR.troege[1] = {}, {}
HW.modules.brett.onFarmDeleted(1)
T.ok(BR.letzte[1] == nil and BR.troege[1] == nil, "geloeschter Hof: nichts bleibt")

-- 4: leergeraeumte kranke Herde
local function t04(wie)
    setup()
    st().zettel = {}
    W1.cluster.health = 40
    local x = neu("G", "T04", { { art = "gesund", ziel = 1 }, { art = "trog", ziel = 100, darfLeer = true } })
    BR.annehmen(1, "G")
    W1.futter = 100; takt(); W1.futter = 9000; takt()
    wie()
    local geld = farm().money
    Stub.nextMonth(); takt()
    return farm().money - geld
end
T.eq(t04(function() W1.cluster.numAnimals = 0 end), 0, "kranke Herde verkauft: kein Geld")
T.eq(t04(function() W1.cluster.numAnimals = 10; W1.cluster.health = 90 end), 0, "Herde stark verkleinert: kein Geld")
T.eq(t04(function() W1.cluster.health = 90 end), 3000, "gesund gefuettert: Geld")
setup()
st().zettel = {}
z = neu("H", "T03", { { art = "trog", ziel = 100 } })
BR.annehmen(1, "H")
W1.futter = 100; takt(); W1.futter = 9000; takt()
W1.cluster.numAnimals, W1.futter = 0, 0
local geld = farm().money
Stub.nextMonth(); takt()
T.eq(farm().money, geld, "T03: leergeraeumter Stall zaehlt nicht")

-- 5: Jahresdeckel zaehlt angenommene Zettel mit
setup()
st().zettel = {}
st().zahlungen[HW.month()] = 19000
local n1 = neu("N", "F02", { liefer() })
local b1 = neu("BB", "BF2", { liefer() }, { bes = true, wert = 9000 })
BR.annehmen(1, "N")
T.ok(not n1.ohneGeld, "der erste passt noch")
BR.annehmen(1, "BB")
T.ok(b1.ohneGeld == true, "der zweite bekommt kein Geld mehr")

-- 6: offene Zettel haben kein "wer"
setup{ dedicated = false }
st().zettel = {}
neu("W", "F02", { liefer() })
local rows = BR.zeilen(1)
T.ok(rows[1].wer == nil, "offen: niemand macht es")
BR.annehmen(1, "W")
rows = BR.zeilen(1)
T.eq(rows[1].wer, "euer Hof", "angenommen ohne Namen")
st().zettel[1].macher = "Testperson"
T.eq(BR.zeilen(1)[1].wer, "Testperson", "angenommen: der Name")

-- 11: kein doppeltes Prozentzeichen
local x = { teile = { { art = "gesund", ziel = 1, stand = 0 } } }
T.ok(not string.find(BR.standText(x), "%%", 1, true), "Stand: " .. BR.standText(x))
T.ok(string.find(BR.standText(x), "80 %", 1, true), "die 80 steht drin")

-- 12: der Spieler-PC liest den Namen der Stelle selbst
setup()
st().zettel = {}
neu("S", "F02", { liefer() })
local stelle = Stub.welt.stationen[1]
NetworkUtil = { getObjectId = function(o) if o == stelle.owningPlaceable then return 77 end end,
    getObject = function(id) if id == 77 then return { getName = function() return "Mill (local)" end } end end }
local text = BR.encode(1)
local server = HW.isServer
HW.isServer = function() return false end
BR.apply(1, text)
rows = BR.zeilen(1)
T.eq(rows[1].ort, "Mill (local)", "Name in der Sprache des Spieler-PCs")
T.ok(string.find(BR.standText(BR.daten(1).zettel[1]), "Mill (local)", 1, true), "auch im Stand")
HW.isServer = server
NetworkUtil = nil
Stub.welt.stationen[1].owningPlaceable.spec_constructible = {}
T.eq(#BR.stationen({ WHEAT = true }), 1, "Baustelle ist kein Ziel")

-- 13: Zuschuss: "bis" und der Hinweis auf Verkaeufe
setup{ dedicated = false }
st().zettel = {}
neu("Z", "T05", { { art = "kauf", ziel = 6000 } }, { zuschuss = true })
rows = BR.zeilen(1)
T.ok(string.find(rows[1].rechts, "bis", 1, true), "rechts: " .. rows[1].rechts)
local zaehlt
for _, p in ipairs(rows[1].blatt) do if string.find(p[2], "Mach ich", 1, true) then zaehlt = p[2] end end
T.ok(string.find(zaehlt, "Tierverk", 1, true), "Verkaeufe erklaert")

-- ------------------------------------------------------------------ Katalog (reine Logik)
local function welt(o)
    local hb = { felder = 1, staelle = {}, betriebe = o.betriebe or {}, fahrzeuge = o.fahrzeuge or {}, bestand = o.bestand or {},
        erzeugt = o.erzeugt or {}, gemacht = o.gemacht or {}, erzeugbar = {}, stationen = o.stationen,
        zuwachs = o.zuwachs, verbrauch = o.verbrauch }
    return hb
end
local function stationen(waren)
    local a, b = {}, {}
    for w, p in pairs(waren) do a[w], b[w] = p, p * 1.5 end
    return { { id = "a", name = "A", preise = a, x = 1, z = 1 }, { id = "b", name = "B", preise = b, x = 2, z = 2 } }
end
local function ctx(hb, monat, o)
    o = o or {}
    return { farmId = 1, monat = monat, kal = o.kal or ((monat - 1) % 12 + 1), f = 1, hb = hb, verlauf = o.verlauf or {},
        klasse = o.klasse or {}, besonders = o.bes, euro = o.euro, belegt = o.belegt }
end
local function linie(rein, raus) return { inputs = rein, outputs = raus, aktiv = true } end
setup()

-- 7: nur Rezepte, deren Zutaten erreichbar sind
local web = { { linien = { linie({ "COTTON", "WOOL" }, { "FABRIC" }), linie({ "FABRIC", "WOOL" }, { "BLANKET" }),
    linie({ "WOOL" }, { "YARN" }), linie({ "YARN", "GOATMILK" }, { "TOY" }) } } }
local hb = welt{ betriebe = web, erzeugt = { WOOL = true, FABRIC = true, GOATMILK = true }, bestand = { WOOL = 9000 },
    stationen = stationen({ WOOL = 1, FABRIC = 2, BLANKET = 3, YARN = 2, TOY = 2 }) }
local gesehen = {}
for m = 1, 60 do
    local k, teile = BR.waehle(ctx(hb, m), "tiere")
    if k ~= nil and k.kid == "T06" then gesehen[teile[1].ware] = true end
    k, teile = BR.waehle(ctx(hb, m, { bes = true, euro = 6000 }), "tiere")
    if k ~= nil and k.kid == "BT1" then gesehen[teile[2].ware] = true end
end
T.ok(not gesehen.FABRIC and not gesehen.BLANKET, "ohne Baumwolle kein Stoff und keine Decke")
T.ok(gesehen.TOY and gesehen.YARN, "mehrstufig erreichbar geht")

-- 8: Menge nach Bestand und Erzeugung; nie zweimal dieselbe Ware
hb = welt{ erzeugt = { WOOL = true, GOATMILK = true }, bestand = { WOOL = 1500 }, zuwachs = { WOOL = 2000, GOATMILK = 2000 },
    verbrauch = { WOOL = 1000 }, stationen = stationen({ WOOL = 1, GOATMILK = 1 }) }
local function moeglich(w) return (hb.bestand[w] or 0) + math.max(0, hb.zuwachs[w] - (hb.verbrauch[w] or 0)) * 2 end
for m = 1, 30 do
    local k, teile = BR.waehle(ctx(hb, m, { bes = true, euro = 12000 }), "tiere")
    for _, t in ipairs(teile or {}) do
        if t.art == "liefer" then T.ok(t.ziel <= moeglich(t.ware), "erreichbar: " .. k.kid .. " " .. t.ware .. " " .. t.ziel) end
    end
    k, teile = BR.waehle(ctx(hb, m, { kal = 5, belegt = { WOOL = true } }), "tiere")
    for _, t in ipairs(teile or {}) do T.ok(t.ware ~= "WOOL", "belegte Ware nicht noch einmal: " .. k.kid) end
end
-- echtes Aufhaengen: zwei Liefer-Zettel nie mit derselben Ware
setup()
BR.WERTE.besonders = true
BR.besonderesJetzt = function() return true end
for _ = 1, 24 do
    Stub.nextMonth(); takt()
    local waren = {}
    for _, y in ipairs(st().zettel) do
        for _, t in ipairs(y.teile) do
            if t.art == "liefer" then
                T.ok(not waren[t.ware] or waren[t.ware] == y.id, "doppelt: " .. t.ware)
                waren[t.ware] = y.id
            end
        end
        if y.monat == HW.month() then BR.annehmen(1, y.id) end
    end
end

-- 8b: das Hofbild schaetzt die Erzeugung aus Tierzahl, Alter und Rezepten
setup()
W2.cluster.age = 12
Stub.betrieb(1, { { rein = { "WOOL" }, raus = { "FABRIC" }, aktiv = true } })
local pp = Stub.welt.betriebe[#Stub.welt.betriebe]
pp.productions[1].cyclesPerMonth, pp.productions[1].inputs[1].amount = 100, 5
local bild = BR.hofbild(1, {}, {})
T.eq(bild.zuwachs.GOATMILK, 40 * 25, "Ziegen: je Tier und Monat")
T.eq(bild.zuwachs.WOOL, 20 * 35, "junge Schafe geben weniger")
T.eq(bild.verbrauch.WOOL, 500, "die Werkstube verbraucht Wolle")
T.eq(bild.zuwachs.FABRIC, 100 * 100, "Betrieb: Laeufe mal Menge")

-- 9: ein Hof mit einem Feld sieht nicht jeden Monat denselben Zettel
setup()
local ein = welt{ betriebe = { { linien = { linie({ "WOOD" }, { "BOARDS" }), linie({ "WOOD" }, { "WOODBEAM" }),
    linie({ "BOARDS" }, { "MINERALFEED" }) } } }, fahrzeuge = { { schaden = 0.22, lack = 0 } },
    bestand = { BOARDS = 11000, WOODBEAM = 3600 }, erzeugt = { BOARDS = true, WHEAT = true },
    stationen = stationen({ BOARDS = 0.6, WOODBEAM = 1.5 }) }
local verlauf, klasse, vor, arten = {}, {}, {}, {}
for m = 25, 36 do
    for _, rev in ipairs({ "feld", "beide" }) do
        local k = BR.waehle(ctx(ein, m, { verlauf = verlauf, klasse = klasse }), rev)
        if k ~= nil then
            if rev == "feld" then
                T.ok(vor[rev] ~= k.kid, "Monat " .. m .. ": " .. rev .. " schon wieder " .. k.kid)
                arten[k.kid] = true
            end
            verlauf[k.kid], klasse[rev], vor[rev] = m, k.klasse, k.kid
        else
            vor[rev] = nil
        end
    end
end
local n = 0
for _ in pairs(arten) do n = n + 1 end
T.ok(n >= 3, "mindestens drei Feld-Zettel im Jahr: " .. n)
-- der gemeinsame Platz wechselt, auch wenn das neue Rezept niemand annimmt
setup()
ein.staelle = { { id = "s", tiere = 20, frei = 0, gesund = 100, verbrauch = 1000 } }
verlauf, klasse = {}, {}
local zuletzt
for m = 25, 36 do
    local k = BR.waehle(ctx(ein, m, { verlauf = verlauf, klasse = klasse }), "beide")
    T.ok(k ~= nil and k.kid ~= zuletzt, "Monat " .. m .. ": gemeinsam schon wieder " .. tostring(k and k.kid))
    zuletzt = k.kid
    verlauf[k.kid], klasse.beide = m, k.klasse
end
ein.staelle = {}
-- gleiche Kennung in Folgemonaten nur, wenn es nichts anderes gibt
local k = BR.waehle(ctx(ein, 40, { verlauf = { F01 = 39, F05 = 30, F06 = 30, F07 = 30 }, klasse = { feld = "fuhre" } }), "feld")
T.ok(k ~= nil and k.kid ~= "F01", "nicht gleich wieder " .. tostring(k and k.kid))

-- 10: nur eine Verkaufsstelle: die ist erlaubt
local nur = welt{ erzeugt = { GOATMILK = true }, stationen = { { id = "m", name = "M", preise = { GOATMILK = 2 }, x = 0, z = 0 } } }
local k2, teile2 = BR.waehle(ctx(nur, 3), "tiere")
T.ok(k2 ~= nil and k2.kid == "T02" and teile2[1].station == "m", "Molkerei als einzige Stelle")

-- 11b: kein "%%" in Texten ohne Platzhalter
for _, lang in ipairs({ "de", "en" }) do
    local f = assert(io.open(MOD_ROOT .. "l10n/parts/brett_" .. lang .. ".xml"))
    for name, t in string.gmatch(f:read("*a"), '<text name="([^"]+)" text="([^"]*)"') do
        if string.find(t, "%%", 1, true) then T.ok(string.find(t, "%s", 1, true), "Platzhalter fehlt: " .. lang .. " " .. name) end
    end
    f:close()
end

-- 14: Regeln: Gruppe und TUEV-Satz
for lang, wort in pairs({ de = { "D\195\188ngen", "m\195\188ssen" }, en = { "Fertilis", "must" } }) do
    local f = assert(io.open(MOD_ROOT .. "l10n/parts/rl_" .. lang .. ".xml"))
    local s = f:read("*a")
    f:close()
    T.ok(string.find(string.match(s, 'name="hw_rl_g_guelle" text="([^"]*)"'), wort[1], 1, true), "Gruppe " .. lang)
    T.ok(string.find(string.match(s, 'name="hw_rl_v_r6" text="([^"]*)"'), wort[2], 1, true), "TUEV " .. lang)
end

-- Server-Test 27.12.2026: ein besonderer Zettel nur fuers Fuettern ist zu leicht verdient
for _, k in ipairs(HW.brett.KATALOG) do if k.bes and k.klasse == "trog" then T.eq(#k.monate, 0, "Fuetter-Zettel haengt nie als besonderer") end end
