-- Dorfbrett: Messbausteine (Trog, Werkstatt, Tiere, Jungtiere, Betrieb), besonderer Zettel, Anzeige
local BR
local function setup(o)
    o = o or {}
    if g_currentMission ~= nil then g_currentMission.hofMenu, g_currentMission.hofPost, g_currentMission.hofBuchLiefert = nil, nil, nil end
    reloadMod{ dedicated = o.dedicated ~= false }
    BR = HW.brett
    BR.WERTE.besonders = false
    BR.WERTE.kleinUmsatz = 0
    Stub.feld(1, "WHEAT", "Katie")
    Stub.silo(1, { WHEAT = 90000, BOARDS = 90000, WOOL = 90000, GOATMILK = 90000, EGG = 90000 })
    W1 = Stub.stall(1, { tiere = 40, ware = "GOATMILK", futter = 8000 })
    W2 = Stub.stall(1, { tiere = 20, ware = "WOOL", futter = 8000 })
    Stub.station("Markt A", { WHEAT = 0.5, BOARDS = 1, WOOL = 1, GOATMILK = 1, EGG = 1, FABRIC = 3 })
    Stub.station("Markt B", { WHEAT = 0.9, BOARDS = 2, WOOL = 2, GOATMILK = 2, EGG = 2, FABRIC = 4 })
    W3 = Stub.betrieb(1, { { rein = { "WOOL" }, raus = { "FABRIC" }, aktiv = true }, { rein = { "GOATMILK" }, raus = { "CHEESE" } } })
    Stub.start()
    Stub.newConnection(1)
    Stub.update(10000)
end
local function farm() return g_farmManager:getFarmById(1) end
local function st() return BR.hof(1) end
local function notiz(kid, teile, o)
    o = o or {}
    local z = { id = kid .. "-n", kid = kid, revier = "tiere", wer = "amt", monat = HW.month(), wert = o.wert or 3000,
        teile = teile, zuschuss = o.zuschuss, bes = o.bes }
    for _, t in ipairs(teile) do t.stand = 0 end
    st().zettel = { z }
    T.ok(BR.annehmen(1, z.id), kid .. " angenommen")
    return z
end
local function takt() Stub.update(10000) end

-- ------------------------------------------------------------------ Trog
setup()
local z = notiz("T03", { { art = "trog", ziel = 5000 } })
takt()
T.eq(z.teile[1].stand, 0, "Futter von vorher zaehlt nicht")
W1.futter = 6000; takt()
T.eq(z.teile[1].stand, 0, "Verbrauch zaehlt nicht")
W1.futter = 9000; takt()
T.eq(z.teile[1].stand, 3000, "nachgefuellt")
W1.futter = 8000; takt()
T.eq(z.teile[1].stand, 3000, "der Stand faellt nie")
W1.futter = 10500; takt()
T.ok(not z.fertig, "Monatsbedingung: erst am Wechsel")
local geld = farm().money
Stub.nextMonth(); takt()
T.eq(farm().money, geld + 3000, "kein Trog leer und genug gefuellt: Dank")
setup()
z = notiz("T03", { { art = "trog", ziel = 2000 } })
W1.futter = 0; takt()
T.ok(z.gescheitert, "leerer Trog")
W1.futter = 9000; takt()
geld = farm().money
Stub.nextMonth(); takt()
T.eq(farm().money, geld, "kein Geld, keine Strafe")

-- ------------------------------------------------------------------ Gesundheit
setup()
W1.cluster.health = 40
z = notiz("T04", { { art = "gesund", ziel = 1 }, { art = "trog", ziel = 2000, darfLeer = true } })
W1.futter = 100; takt(); W1.futter = 5000; takt()
W1.cluster.health = 90
geld = farm().money
Stub.nextMonth(); takt()
T.eq(farm().money, geld + 3000, "Herden gesund und gefuettert")

-- ------------------------------------------------------------------ Werkstatt
setup()
local v1 = Stub.vehicle(1, "a.xml", 1000)
local v2 = Stub.vehicle(1, "b.xml", 1000)
v1.damage, v2.damage, v1.wear = 0.3, 0.05, 0.4
local tank = 100
function v1:getConsumerFillUnitIndex() return 1 end
function v1:getFillUnitFillLevel() return tank end
z = notiz("F04", { { art = "rep", ziel = 2 }, { art = "lack", ziel = 1 }, { art = "tank", ziel = 300 } })
takt()
v1.damage, v2.damage = 0, 0; takt()
T.eq(z.teile[1].stand, 1, "Reparatur erst ab 10 Prozent Schaden")
v1.wear = 0; tank = 250; takt()
T.eq(z.teile[2].stand, 1, "neu lackiert")
T.eq(z.teile[3].stand, 150, "getankt")
tank = 100; takt()
T.eq(z.teile[3].stand, 150, "Verbrauch zieht nichts ab")

-- ------------------------------------------------------------------ Tierzuschuss
setup()
farm():changeBalance(-1000, MoneyType.NEW_ANIMALS_COST)      -- kurz vor der Annahme gekauft ...
farm():changeBalance(4000, MoneyType.SOLD_ANIMALS)           -- ... und dafuer verkauft
z = notiz("T05", { { art = "kauf", ziel = 6000 } }, { zuschuss = true, wert = 3000 })
farm():changeBalance(-8000, MoneyType.NEW_ANIMALS_COST)
T.eq(z.teile[1].stand, 5000, "Kaeufe minus Verkaeufe seit drei Monaten vorher")
farm():changeBalance(-3000, MoneyType.NEW_ANIMALS_COST)
T.ok(z.fertig, "Kaufziel erreicht")
geld = farm().money
Stub.nextMonth(); takt()
T.eq(farm().money, geld, "Zuschuss erst nach zwei Monaten")
Stub.nextMonth(); takt()
T.eq(farm().money, geld + 2000, "ein Viertel von 8000 netto")
setup()
z = notiz("T05", { { art = "kauf", ziel = 6000 } }, { zuschuss = true, wert = 3000 })
farm():changeBalance(-8000, MoneyType.NEW_ANIMALS_COST)
Stub.nextMonth(); takt()
farm():changeBalance(7000, MoneyType.SOLD_ANIMALS)
geld = farm().money
Stub.nextMonth(); takt()
T.eq(farm().money, geld, "wieder verkauft: kein Zuschuss")

-- ------------------------------------------------------------------ Jungtiere und Betrieb
setup()
z = notiz("T07", { { art = "jung", ziel = 3 } })
g_farmManager:updateFarmStats(1, "breedSheepCount", 2)
g_farmManager:updateFarmStats(1, "workedHectares", 9)
T.eq(z.teile[1].stand, 2, "Jungtiere gezaehlt")
g_farmManager:updateFarmStats(1, "breedGoatCount", 2)
T.ok(z.fertig, "drei erreicht")
setup()
z = notiz("Z03", { { art = "herstellen", ware = "CHEESE", ziel = 500 } })
W3.activeProductions[2] = W3.productions[2]
for _ = 1, 3 do W3:updateProduction() end
T.eq(z.teile[1].stand, 300, "Ausstoss am Betrieb gemessen")
W3.storage.levels[Stub.idx("CHEESE")] = 500; takt()
T.ok(z.fertig, "Rueckfall: mehr auf Lager")

-- ------------------------------------------------------------------ besonderer Zettel
setup()
BR.WERTE.besonders = true
local zahl, letzter, abstandMin, abstandMax, vorher = 0, 0, 99, 0, nil
for m = 1, 400 do
    if BR.besonderesJetzt(1, m, letzter) then
        local d = m - letzter
        abstandMin, abstandMax = math.min(abstandMin, d), math.max(abstandMax, d)
        letzter, zahl = m, zahl + 1
    end
end
T.ok(abstandMin >= 2, "nie zwei Monate hintereinander")
T.ok(abstandMax <= 6, "spaetestens nach sechs Monaten")
T.ok(zahl > 400 / 5 and zahl < 400 / 3, "im Schnitt etwa jeden vierten Monat: " .. zahl)
local klein, gross = 0, 0
for m = 1, 400 do
    local wert, minuten = BR.besWert(1, m, 1)
    T.ok(wert >= 5000 and wert <= 10000 and wert % 500 == 0 and minuten >= 30 and minuten <= 60, "Wert " .. wert)
    if wert <= 7000 then klein = klein + 1 else gross = gross + 1 end
end
T.ok(klein > gross, "kleine Betraege haeufiger")
T.eq(BR.besWert(1, 7, 1.6), BR.besWert(1, 7, 1.2), "Hoffaktor zaehlt beim besonderen Zettel nicht")
local je = {}
for _, k in ipairs(BR.KATALOG) do if k.bes then je[k.revier] = (je[k.revier] or 0) + 1 end end
T.ok(je.feld >= 2 and je.tiere >= 2 and je.beide >= 2, "je Revier zwei Fassungen und zwei gemeinsame")
BR.WERTE.besChance = 1
st().letzterBes = HW.month() - 3
Stub.nextMonth(); takt()
local bes
for _, x in ipairs(st().zettel) do if x.bes then bes = x end end
T.ok(bes ~= nil and #st().zettel == 4, "besonderer Zettel haengt zusaetzlich")
T.ok(BR.annehmen(1, bes.id), "angenommen")
local frei = 0
for _, x in ipairs(st().zettel) do if not x.bes and BR.annehmen(1, x.id) then frei = frei + 1 end end
T.eq(frei, 2, "er braucht keinen der zwei Plaetze")
st().letzterBes = HW.month() - 5
Stub.nextMonth(); takt()
local n = 0
for _, x in ipairs(st().zettel) do if x.bes then n = n + 1 end end
T.eq(n, 1, "hoechstens ein offener")
BR.WERTE.besonders = false
T.ok(not BR.besonderesJetzt(1, 100, 1), "Schalter")

-- ------------------------------------------------------------------ Anzeige (Spieler-PC)
setup{ dedicated = false }
local m = g_currentMission.hofMenu
T.ok(type(m.heute.hwBrett) == "function" and type(m.kopf.hwBrett) == "function", "beim Wirt angemeldet")
local rows = m.heute.hwBrett(1)
T.eq(#rows, 3, "drei Zeilen")
for _, r in ipairs(rows) do
    T.eq(r.block, "dorf", "Block Dorfbrett")
    T.eq(r.aktion.text, "Mach ich", "Knopf")
    local labels = {}
    for _, b in ipairs(r.blatt) do
        labels[#labels + 1] = b[1]
        T.ok(type(b[2]) == "string" and b[2] ~= "" and not string.find(b[2], "hw_brett", 1, true), "Text uebersetzt: " .. tostring(b[2]))
    end
    T.eq(table.concat(labels, ","), "Was,Stand,Bis,Dankeschön,Wenn nicht,Zählt,Wo,So geht's", "Blatt")
    T.ok(not string.find(r.text, "hw_brett", 1, true), "Titel uebersetzt")
end
T.ok(string.find(m.kopf.hwBrett(), "Im Dorf:", 1, true), "Kopfzeile")
rows[1].aktion.run()
takt()
rows = m.heute.hwBrett(1)
local nicht = 0
for _, r in ipairs(rows) do if r.aktion ~= nil and r.aktion.text == "Doch nicht" then nicht = nicht + 1 end end
T.eq(nicht, 1, "Klick kommt an")
-- Schlaf-Rueckfrage
local z2 = { id = "S1", kid = "F02", revier = "feld", wer = "lagerhaus", monat = HW.month() - 1, bis = HW.month(), an = true,
    angenommenIm = HW.month() - 1, wert = 2000, teile = { { art = "liefer", ware = "WHEAT", ziel = 600, stand = 0, station = "x", sname = "Markt A" } } }
st().zettel = { z2 }
T.eq(m.heute.hwBrett(1)[1].block, "dorf", "nichts angefangen: keine Warnung")
z2.teile[1].stand = 400
T.eq(m.heute.hwBrett(1)[1].block, "muss", "angefangen und laeuft ab: Muss sein")
local offen = g_currentMission.hofOffen.hwBrett(1)
T.ok(#offen == 1 and string.find(offen[1].text, "400 von 600", 1, true), "Zeile in der Schlaf-Rueckfrage")
-- Hofchronik und Uebersicht
table.insert(st().chronik, { monat = HW.month(), kid = "F02", wert = 2000, wer = "lagerhaus" })
T.eq(#BR.chronikZeilen(1), 1, "Chronik")
T.ok(#BR.uebersichtZeilen(1) >= 2, "Liste ohne ServerRules")

-- ------------------------------------------------------------------ Meldungen sind lesbar (auch nach dem Speichern)
setup()
z = notiz("F02", { { art = "liefer", ware = "WHEAT", ziel = 100, station = Stub.welt.stationen[1].id, sname = "Markt A" } })
Stub.welt.stationen[1]:sellFillType(1, 100, Stub.idx("WHEAT"))
Stub.nextMonth(); takt()
local alles = {}
for _, n in ipairs(HW.notices(1)) do alles[#alles + 1] = HW.net.noteText(n) end
alles = table.concat(alles, "\n")
T.ok(string.find(alles, "sagt Danke", 1, true) and string.find(alles, "3000", 1, true), "Dankeschoen in der Post: " .. alles)
T.ok(not string.find(alles, "hw_brett", 1, true) and not string.find(alles, "%%s"), "keine Schluessel in der Post: " .. alles)
