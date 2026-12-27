-- Dorfbrett: die gemeinsamen Zettel Z20 bis Z26 und die Muehe der besonderen Zettel
if g_currentMission ~= nil then g_currentMission.hofMenu, g_currentMission.hofPost = nil, nil end
reloadMod{ dedicated = true }
local BR = HW.brett
local nach = BR.byKid

local function welt(o)
    local hb = { felder = 1, staelle = o.staelle or {}, betriebe = o.betriebe or {}, fahrzeuge = o.fahrzeuge or { { schaden = 0, lack = 0 } },
        bestand = o.bestand or {}, erzeugt = o.erzeugt or {}, gemacht = {}, erzeugbar = {}, zuwachs = {}, verbrauch = {},
        stationen = o.stationen or { { id = "a", name = "A", preise = { BOARDS = 1, WOOL = 1, GOATMILK = 2, HM_WOODTOY = 4, WHEAT = 0.5 }, x = 5, z = 5 } },
        felderInfo = o.felder or {}, geraete = o.geraete or {}, land = o.land ~= false, baeume = o.baeume or 0,
        acker = 0, wiese = 0, belegt = o.belegt }
    for _, f in ipairs(hb.felderInfo) do
        if f.gras then hb.wiese = hb.wiese + f.ha else hb.acker = hb.acker + f.ha end
    end
    return hb
end
local function teile(kid, hb, c)
    local ctx = c or {}
    ctx.farmId, ctx.monat, ctx.f, ctx.hb, ctx.kid, ctx.euro = 1, ctx.monat or 16, 1, hb, kid, ctx.euro or 6000
    ctx.bes = nach[kid].bes
    return nach[kid].teile(hb, ctx)
end
local function menge(t) local s = {}; for _, x in ipairs(t) do s[x.ware or x.art] = x.ziel end return s end

local neu = { Z20 = { "gemeinde", 4, 5, 6, 7, 8, 9 }, Z21 = { "pfarrer", 11, 12 }, Z22 = { "nachbar", 12, 1, 2 },
    Z23 = { "nachbar", 5, 6, 7, 8, 9 }, Z24 = { "werkstatt", 3, 4 }, Z25 = { "pfarrer", 9, 10 }, Z26 = { "gemeinde", 1, 2 } }
local klassen = {}
for kid, soll in pairs(neu) do
    local k = nach[kid]
    T.ok(k ~= nil and k.revier == "beide" and not k.bes, "gemeinsamer Zettel " .. kid)
    T.eq(k.wer, soll[1], "Absender " .. kid)
    local m = {}
    for i = 2, #soll do m[#m + 1] = soll[i] end
    T.eq(table.concat(k.monate, ","), table.concat(m, ","), "Monate " .. kid)
    T.ok(k.min >= 20 and k.min <= 25, "20 bis 25 Minuten " .. kid)
    T.ok(not klassen[k.klasse], "eigene Taetigkeit " .. kid)
    klassen[k.klasse] = true
    T.ok(teile(kid, welt{ land = false }) == nil, "ohne alles kein " .. kid)
end
for _, lang in ipairs({ "de", "en" }) do
    local f = assert(io.open(MOD_ROOT .. "l10n/parts/brett_" .. lang .. ".xml"))
    local s = f:read("*a")
    f:close()
    for kid in pairs(neu) do
        for _, e in ipairs({ "_t", "_s" }) do
            T.ok(string.find(s, 'name="hw_brett_' .. kid .. e .. '"', 1, true), "Text " .. lang .. " " .. kid .. e)
        end
    end
    T.ok(string.find(s, 'name="hw_brett_wer_pfarrer"', 1, true), "Absender " .. lang)
end

local stall = { { id = "s", tiere = 10, frei = 0, gesund = 100, verbrauch = 500, frisst = {} } }
local eigen = { BOARDS = true, WOOL = true, GOATMILK = true, HM_WOODTOY = true }
local lager = { BOARDS = 20000, WOOL = 9000, GOATMILK = 5000, HM_WOODTOY = 3000 }
local web = { { name = "Webstube", linien = { { inputs = { "WOOL" }, outputs = { "HM_WOODTOY" } } } } }

-- Z20, Z21: Holz plus Stall, je halber Warenwert
local t = teile("Z20", welt{ bestand = lager, erzeugt = eigen })
T.ok(#t == 2 and t[1].ware == "BOARDS" and BR.istStallware[t[2].ware], "Z20: Holz und Stall")
T.eq(t[1].ziel, 2000, "Z20: halber Warenwert Holz")
T.ok(teile("Z20", welt{ erzeugt = { BOARDS = true } }) == nil and teile("Z20", welt{ erzeugt = { WOOL = true } }) == nil, "Z20 braucht beides")
t = teile("Z21", welt{ erzeugt = eigen })
T.ok(t[1].ware == "BOARDS" and t[2].ware == "WOOL", "Z21: Holz und Wolle")
T.ok(teile("Z21", welt{ erzeugt = { BOARDS = true, GOATMILK = true } }) == nil, "Z21 nur mit Wolle")

-- Z22: drei Baeume und Futter
t = teile("Z22", welt{ staelle = stall, baeume = 3 })
T.ok(t[1].art == "faellen" and t[1].ziel == 3 and t[2].art == "trog" and t[2].darfLeer, "Z22")
T.ok(not BR.amMonatsende({ kid = "Z22", teile = t }), "Z22 ist fertig, sobald alles getan ist")
T.ok(teile("Z22", welt{ staelle = stall, baeume = 2 }) == nil and teile("Z22", welt{ baeume = 3 }) == nil, "Z22 braucht Baeume und Stall")
T.ok(teile("Z22", welt{ staelle = stall, baeume = 3, land = false }) == nil, "Z22 braucht eigenes Land")
T.ok(teile("Z22", welt{ staelle = stall, baeume = 3, belegt = { TROG = true } }) == nil, "nicht zweimal dasselbe Futter")
T.ok(teile("Z22", welt{ staelle = stall, baeume = 9, belegt = { BAUM = true } }) == nil, "nicht zweimal dieselben Baeume")

-- Z23: kleiner maehen als beim Einzelzettel, dazu Futter
local wiese = { { land = 4, gras = true, ha = 5, x = 4500, z = 500 } }
local einzeln = teile("T10", welt{ geraete = { mahd = true }, felder = wiese })[1].ziel
t = teile("Z23", welt{ geraete = { mahd = true }, felder = wiese, staelle = stall })
T.ok(t[1].arbeit == "mahd" and t[1].ziel > 0 and t[1].ziel < einzeln and t[2].art == "trog" and t[2].darfLeer, "Z23")
T.ok(teile("Z23", welt{ felder = wiese, staelle = stall }) == nil, "Z23 nur mit Maehwerk")
T.ok(teile("Z23", welt{ geraete = { mahd = true }, staelle = stall }) == nil, "Z23 nur mit Wiese")
T.ok(teile("Z23", welt{ geraete = { mahd = true }, felder = wiese }) == nil, "Z23 nur mit Stall")

-- Z24: nur bei Bedarf
local kaputt = { { schaden = 0.2, lack = 0.2 }, { schaden = 0.2, lack = 0 } }
t = teile("Z24", welt{ fahrzeuge = kaputt, staelle = stall })
T.ok(t[1].art == "rep" and t[1].ziel == 2 and t[2].art == "lack" and t[2].ziel == 1 and t[3].art == "trog" and t[3].darfLeer, "Z24")
T.ok(teile("Z24", welt{ staelle = stall }) == nil and teile("Z24", welt{ fahrzeuge = kaputt }) == nil, "Z24 nur bei Bedarf")

-- Z25: drei kleine Gaben
t = teile("Z25", welt{ bestand = lager, erzeugt = eigen, betriebe = web })
T.eq(#t, 3, "Z25: drei Gaben")
T.ok(t[1].ware == "BOARDS" and BR.istStallware[t[2].ware] and t[3].ware == "HM_WOODTOY", "Z25: Holz, Stall, selbst gemacht")
T.ok(t[1].station == "a" and t[2].station == "a" and t[3].station == "a", "eine Stelle fuer alle")
T.eq(t[1].ziel, 1000, "Z25: kleine Gabe")
local getrennt = { { id = "h", name = "H", preise = { BOARDS = 1 }, x = 1, z = 1 }, { id = "m", name = "M", preise = { GOATMILK = 2 }, x = 2, z = 2 },
    { id = "s", name = "S", preise = { HM_WOODTOY = 4 }, x = 3, z = 3 } }
t = teile("Z25", welt{ bestand = lager, erzeugt = eigen, betriebe = web, stationen = getrennt })
T.ok(t[1].station == "h" and t[2].station == "m" and t[3].station == "s", "sonst je passende Stelle")
T.ok(teile("Z25", welt{ bestand = lager, erzeugt = eigen }) == nil, "Z25 braucht etwas selbst Hergestelltes")
t = teile("Z25", welt{ bestand = { WHEAT = 9000 }, erzeugt = { WHEAT = true, GOATMILK = true, HM_WOODTOY = true }, betriebe = web })
T.eq(t[1].ware, "WHEAT", "Z25: Feldware aus dem Lager")
T.ok(teile("Z25", welt{ bestand = { WHEAT = 100 }, erzeugt = { WHEAT = true, GOATMILK = true, HM_WOODTOY = true }, betriebe = web }) == nil,
    "Z25: Feldware nur, wenn sie da ist")

-- Z26: Holz plus Wolle oder Webstube
t = teile("Z26", welt{ erzeugt = { BOARDS = true, WOOL = true } })
T.ok(t[1].ware == "BOARDS" and t[2].ware == "WOOL", "Z26 mit Wolle")
t = teile("Z26", welt{ bestand = { WOOL = 100 }, erzeugt = { BOARDS = true }, betriebe = web })
T.eq(t[2].ware, "HM_WOODTOY", "Z26 mit Ware aus der Werkstube")
T.ok(teile("Z26", welt{ erzeugt = { BOARDS = true, GOATMILK = true } }) == nil, "Z26 ohne Wolle nicht")

-- das Aushaengen merkt sich Trog und Baeume
local f = assert(io.open(MOD_ROOT .. "scripts/brett/BRMotor.lua"))
local quelle = f:read("*a")
f:close()
T.ok(string.find(quelle, "belegt.TROG", 1, true) and string.find(quelle, "belegt.BAUM", 1, true), "Trog und Baeume werden belegt")

-- ------------------------------------------------------------------ besondere Zettel: Muehe waechst mit dem Betrag
local viele = {}
for i = 1, 8 do viele[i] = { schaden = 0.3, lack = 0.3 } end
local klein, gross = teile("BF3", welt{ fahrzeuge = viele }, { min = 30 }), teile("BF3", welt{ fahrzeuge = viele }, { min = 60 })
for i = 1, 3 do T.ok(gross[i].ziel > klein[i].ziel, "BF3 waechst: " .. klein[i].art) end
T.ok(teile("BF3", welt{ fahrzeuge = { viele[1], viele[2], viele[3], viele[4], viele[5] } }, { min = 60 }) == nil, "BF3 nur bei genug Bedarf")
local acker = { { land = 1, ha = 2, x = 1500, z = 500 } }
local g = { grubber = true, walze = true }
T.ok(teile("BF5", welt{ geraete = g, felder = acker }, { min = 60 }) == nil, "BF5 nicht, wenn der Acker fuer den Betrag zu klein ist")
T.eq(teile("BF5", welt{ geraete = g, felder = acker }, { min = 24 })[1].ziel, 2, "BF5")
-- eine grosse Fuhre darf nicht auf weniger als die Haelfte zusammenschrumpfen
local knapp = welt{ bestand = { WOOL = 3000, BOARDS = 20000 }, erzeugt = { WOOL = true, BOARDS = true } }
T.ok(teile("BT5", knapp, { euro = 6000 }) == nil, "BT5: halber Vorrat reicht nicht")
T.ok(teile("BZ3", welt{ bestand = { WOOL = 1500, BOARDS = 20000 }, erzeugt = { WOOL = true, BOARDS = true } }, { euro = 6000 }) == nil, "BZ3 ebenso")
-- reines Fuettern ist als besonderer Zettel gesperrt
for _, k in ipairs(BR.KATALOG) do
    if k.bes and #k.monate > 0 then
        local x = teile(k.kid, welt{ staelle = { stall[1], stall[1] }, fahrzeuge = viele, felder = acker, geraete = g,
            bestand = lager, erzeugt = eigen, betriebe = web, baeume = 20 }, { min = 24 })
        local nurTrog = x ~= nil
        for _, p in ipairs(x or {}) do if p.art ~= "trog" then nurTrog = false end end
        T.ok(not nurTrog, "nicht nur fuettern: " .. k.kid)
    end
end

-- ------------------------------------------------------------------ der gemeinsame Platz auf einem duennen Hof
-- "Etwas Neues" ist die Reserve: nur, wenn kein anderer gemeinsamer Zettel passt
local duenn = welt{ bestand = { WOOL = 9000, BOARDS = 20000 }, erzeugt = { WOOL = true, BOARDS = true }, betriebe = {
    { linien = { { inputs = { "WOOL" }, outputs = { "FABRIC" } } } } } }
local function ctx(monat, oft)
    return { farmId = 1, monat = monat, kal = (monat - 1) % 12 + 1, f = 1, hb = duenn, verlauf = {}, klasse = {}, oft = oft or {} }
end
T.ok(nach.Z03.reserve, "Z03 ist Reserve")
for m = 16, 16 + 12 * 8, 12 do                        -- April: Z20 passt
    T.eq(BR.waehle(ctx(m, { Z20 = { m - 2 } }), "beide").kid, "Z20", "erst der Zettel zur Jahreszeit")
end
T.eq(BR.waehle(ctx(15), "beide").kid, "Z03", "sonst die Reserve")        -- Maerz
-- das aufgesparte dritte Mal darf der gemeinsame Platz nehmen, statt leer zu bleiben
local kat = BR.KATALOG
BR.KATALOG = { nach.Z20, { kid = "F21", revier = "feld", wer = "amt", klasse = "x", monate = { 7 },
    teile = function() return { { art = "pflanz", ziel = 1 } } end } }
local wahl = BR.dreiZettel(ctx(19, { Z20 = { 16, 18 } }), function() end)
T.ok(wahl.beide ~= nil and wahl.beide.kat.kid == "Z20", "drittes Mal statt leer")
wahl = BR.dreiZettel(ctx(19, { Z20 = { 14, 16, 18 } }), function() end)
T.ok(wahl.beide == nil, "nie ein viertes Mal")
BR.KATALOG = kat
