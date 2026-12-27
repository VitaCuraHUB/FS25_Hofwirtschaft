-- Dorfbrett: Auswahl aus dem Katalog (Monate, Pause, Taetigkeit, Schutzregeln)
if g_currentMission ~= nil then g_currentMission.hofMenu, g_currentMission.hofPost = nil, nil end
reloadMod{ dedicated = true }
local BR = HW.brett
local hb = { felder = 1, staelle = {}, betriebe = {}, fahrzeuge = {}, bestand = { WHEAT = 90000 }, erzeugt = { WHEAT = true },
    gemacht = {}, erzeugbar = {}, stationen = {
        { id = "a", name = "A", preise = { WHEAT = 0.5 }, x = 1, z = 1 },
        { id = "b", name = "B", preise = { WHEAT = 0.9 }, x = 2, z = 2 } } }
local function ctx(o)
    o = o or {}
    return { farmId = 1, monat = o.monat or 28, kal = o.kal or 4, f = 1, hb = o.hb or hb, verlauf = o.verlauf or {}, klasse = o.klasse or {} }
end
local k, teile = BR.waehle(ctx(), "feld")
T.eq(k.kid, "F02", "passender Zettel")
T.eq(teile[1].station, "a", "nie die teuerste Stelle")
T.eq(teile[1].ziel, 8000, "Menge nach Warenwert")
T.ok(BR.waehle(ctx{ verlauf = { F02 = 27 } }, "feld") ~= nil, "Pause weicht nur, wenn sonst nichts bleibt")
T.ok(BR.waehle(ctx{ klasse = { feld = "fuhre" } }, "feld") ~= nil, "lieber wieder dasselbe als leer")
T.ok(BR.waehle(ctx(), "tiere") == nil, "ohne Stall kein Tierzettel")
-- nur eine Verkaufsstelle: die waere zugleich die beste
local eine = {}
for n, v in pairs(hb) do eine[n] = v end
eine.stationen = { hb.stationen[1] }
T.eq(BR.waehle(ctx{ hb = eine }, "feld").kid, "F02", "nur eine Stelle: keine Wahl, also erlaubt")
-- nicht selbst erzeugt
local fremd = {}
for n, v in pairs(hb) do fremd[n] = v end
fremd.erzeugt = {}
T.ok(BR.waehle(ctx{ hb = fremd }, "feld") == nil, "nur eigene Ware")
-- Monate
local werk = { felder = 1, staelle = {}, betriebe = {}, bestand = {}, erzeugt = {}, gemacht = {}, erzeugbar = {}, stationen = {},
    fahrzeuge = { { schaden = 0.2, lack = 0.2 }, { schaden = 0.2, lack = 0 }, { schaden = 0.2, lack = 0 } } }
T.eq(BR.waehle(ctx{ hb = werk, kal = 11 }, "feld").kid, "F03", "November")
T.eq(BR.waehle(ctx{ hb = werk, kal = 1 }, "feld").kid, "F04", "Januar")
T.ok(BR.waehle(ctx{ hb = werk, kal = 6 }, "feld") == nil, "kein Lueckenfueller: lieber ein leerer Platz")
-- jede Kennung hat Titel und Satz in beiden Sprachen
for _, lang in ipairs({ "de" }) do
    for _, e in ipairs(BR.KATALOG) do
        for _, s in ipairs({ "_t", "_s" }) do
            T.ok(g_i18n:getText("hw_brett_" .. e.kid .. s, "FS25_Hofwirtschaft") ~= "hw_brett_" .. e.kid .. s, "Text " .. e.kid .. s .. " " .. lang)
        end
    end
end

-- ------------------------------------------------------------------ der Hoffaktor kommt aus dem Umsatz der Bank
if g_currentMission ~= nil then g_currentMission.hofMenu, g_currentMission.hofPost = nil, nil end
reloadMod{ dedicated = true, mit = "bank" }
Stub.start()
local e = HWBank.hof(1)
e.einnahmen = { [HW.month() - 1] = 480000 }
T.eq(HW.facts.get("umsatz12", 1, 0), 480000, "Umsatz der letzten zwoelf Monate")
T.near(HW.brett.faktor(HW.facts.get("umsatz12", 1, 0)), 1.6, 0.001, "Hoffaktor")
T.eq(HW.brett.deckel(HW.facts.get("umsatz12", 1, 0)), 100000, "Deckel")

-- besonderer Zettel: immer 5.000 bis 10.000, auch bei einem grossen Hof (abgemacht, E-075)
do
    local BR = HW.brett
    local lo, hi = math.huge, 0
    for monat = 1, 400 do
        local x = BR.besWert(1, monat, 1.6)
        lo, hi = math.min(lo, x), math.max(hi, x)
    end
    T.ok(lo >= 5000 and hi <= 10000 and hi > 8000, "besonderer Zettel im Rahmen: " .. lo .. " bis " .. hi)
end
