-- Dorfbrett-Motor fuer Zettel anderer Module (BR.fremd), neue Messarten, BR.bau und BR.dorfFertig
local BR
local liste, gemeldet, fertig, post, geschafftRufe

local function setup(o)
    o = o or {}
    local m = g_currentMission
    if m ~= nil then m.hofMenu, m.hofPost, m.hofBuchLiefert, m.hofZettelGeschafft, m.hofNachbarn, m.itemSystem = nil, nil, nil, nil, nil, nil end
    reloadMod{ dedicated = o.dedicated ~= false }
    BR = HW.brett
    BR.WERTE.besonders = false
    BR.WERTE.kleinUmsatz = 0
    Stub.baeume = {}
    Stub.feld(1, "WHEAT", "Katie", { ha = 2 })          -- Land 1
    Stub.feld(0, "WHEAT", "Ben", { ha = 2 })            -- Land 2: Nachbar
    Stub.feld(1, "BARLEY", nil, { ha = 1 })             -- Land 3
    Stub.station("Markt A", { WHEAT = 0.5, BOARDS = 1, WOOL = 1 })
    liste, gemeldet, fertig, post, geschafftRufe = {}, 0, {}, 0, 0
    BR.fremd.jahr = { liste = function(farmId) return farmId == 1 and liste or {} end,
        fertig = function(_, z) fertig[#fertig + 1] = z.id end,
        geaendert = function() gemeldet = gemeldet + 1 end }
    Stub.start()
    Stub.newConnection(1)
    Stub.update(10000)
    BR.hof(1).zettel = {}
    local alt = HW.heute.post
    HW.heute.post = function(...) post = post + 1 return alt(...) end
    g_currentMission.hofZettelGeschafft = function() geschafftRufe = geschafftRufe + 1 end
end
local function st() return BR.hof(1) end
local function takt() Stub.update(10000) end
local function farm() return g_farmManager:getFarmById(1) end
local nr = 0
local function zettel(teile)
    nr = nr + 1
    return { id = "J" .. nr, fremd = "jahr", an = true, sofort = true, teile = teile }
end
-- in die Liste und starten (reihe: "vor" = erst in die Liste, sonst danach)
local function los(teile, danach)
    local z = zettel(teile)
    if not danach then liste = { z } end
    T.ok(BR.starten(1, z), "gestartet")
    if danach then liste = { z } end
    return z
end
local function dorfZettel(teile, kid)
    nr = nr + 1
    local z = { id = "D" .. nr, kid = kid or "F11", revier = "feld", wer = "amt", monat = HW.month(), wert = 2000, teile = teile }
    for _, t in ipairs(teile) do t.stand = 0 end
    st().zettel[#st().zettel + 1] = z
    T.ok(BR.annehmen(1, z.id), "Dorfzettel angenommen")
    return z
end
-- Serverneustart: der Anbieter laedt seinen Zettel aus dem Spielstand, der Motor faengt mit leeren Messstaenden an
local function neustart()
    liste = HW.codec.decode(HW.codec.encode(liste))
    local s = HW.codec.decode(HW.codec.encode(BR.s))
    BR.s = s
    BR.letzte, BR.troege, BR.gefallen = {}, {}, {}
    return liste[1]
end
local function ruhig(text)
    T.eq(post, 0, text .. ": keine Post")
    T.eq(geschafftRufe, 0, text .. ": kein hofZettelGeschafft")
    T.eq(#st().chronik, 0, text .. ": keine Chronik")
end

-- ------------------------------------------------------------------ Liefern: erst das Dorf, dann der fremde Zettel
setup()
local station = Stub.welt.stationen[1]
local sid = station.id
local d = dorfZettel({ { art = "liefer", ware = "WHEAT", ziel = 1000, station = sid, sname = "Markt A" } }, "F02")
post = 0
local z = los({ { art = "liefer", ware = "WHEAT", ziel = 800, station = sid, sname = "Markt A" } })
local money = farm().money
station:sellFillType(1, 600, Stub.idx("WHEAT"))
T.eq(d.teile[1].stand, 600, "Liter zuerst ans Dorf")
T.eq(z.teile[1].stand, 0, "fuer den fremden Zettel bleibt nichts")
T.eq(gemeldet, 0, "nichts geaendert, nichts gemeldet")
station:sellFillType(1, 700, Stub.idx("WHEAT"))
T.ok(d.fertig, "Dorf voll")
T.eq(z.teile[1].stand, 300, "der Rest geht weiter")
T.eq(gemeldet, 1, "geaendert einmal")
takt(); takt()
T.eq(gemeldet, 1, "Takte ohne Aenderung melden nichts")
neustart(); z = liste[1]
T.eq(z.teile[1].stand, 300, "Stand nach dem Laden")
post = 0
station:sellFillType(1, 900, Stub.idx("WHEAT"))
T.ok(z.fertig, "fremder Zettel fertig")
T.eq(#fertig, 1, "fertig einmal gerufen")
T.eq(z.teile[1].stand, 800, "nicht mehr als das Ziel")
T.eq(post, 0, "keine Post fuer den fremden Zettel")
T.eq(geschafftRufe, 1, "hofZettelGeschafft nur fuer den Dorfzettel")
station:sellFillType(1, 100, Stub.idx("WHEAT"))
takt()
T.eq(#fertig, 1, "kein zweites fertig")
Stub.nextMonth(); takt()
T.eq(farm().money, money + 2000, "nur der Dorfzettel bringt Geld")
T.eq(#liste, 1, "der Monatslauf ruehrt fremde Zettel nicht an")
for _, x in ipairs(st().chronik) do T.ok(x.kid ~= nil, "Chronik nur vom Dorf") end
T.eq(#st().chronik, 1, "eine Zeile in der Chronik")

-- Halbzeit: keine Meldung
setup()
z = los({ { art = "ballen", ziel = 10 } })
post = 0
g_farmManager:updateFarmStats(1, "baleCount", 1)
BR.pressZeit[1] = g_currentMission.time or 0
g_farmManager:updateFarmStats(1, "baleCount", 6)
T.eq(z.teile[1].stand, 6, "gepresst gezaehlt")
T.ok(not z.halb, "keine Halbzeit")
ruhig("Halbzeit")
neustart(); z = liste[1]
BR.pressZeit[1] = g_currentMission.time or 0
g_farmManager:updateFarmStats(1, "baleCount", 4)
T.ok(z.fertig, "Ballen gepresst fertig")

-- ------------------------------------------------------------------ Wickel, Jungtiere, Herstellen, Kauf
setup()
z = los({ { art = "wickel", ziel = 3 } }, true)
g_farmManager:updateFarmStats(1, "wrappedBales", 3)
T.ok(z.fertig, "Wickel (erst nach starten in der Liste)")
z = los({ { art = "jung", ziel = 3 } })
g_farmManager:updateFarmStats(1, "breedSheepCount", 2)
neustart(); z = liste[1]
g_farmManager:updateFarmStats(1, "breedGoatCount", 1)
T.ok(z.fertig, "Jungtiere")
setup()
local pp = Stub.betrieb(1, { { rein = { "WOOL" }, raus = { "FABRIC" }, aktiv = true, menge = 200 } })
pp.storage.levels[Stub.idx("FABRIC")] = 900
z = los({ { art = "herstellen", ware = "FABRIC", ziel = 500 } }, true)
takt()
T.eq(z.teile[1].stand, 0, "Lagerbestand von vorher zaehlt nicht")
pp:updateProduction()
T.eq(z.teile[1].stand, 200, "Ausstoss")
neustart(); z = liste[1]
pp:updateProduction(); pp:updateProduction()
T.ok(z.fertig, "hergestellt")
setup()
farm():changeBalance(-4000, MoneyType.NEW_ANIMALS_COST)
z = los({ { art = "kauf", ziel = 6000 } })
farm():changeBalance(-2000, MoneyType.NEW_ANIMALS_COST)
T.eq(z.teile[1].stand, 2000, "nur Kaeufe seit dem Start")
neustart(); z = liste[1]
farm():changeBalance(3000, MoneyType.SOLD_ANIMALS)
T.eq(z.teile[1].stand, 2000, "der Stand faellt nie")
farm():changeBalance(-8000, MoneyType.NEW_ANIMALS_COST)
T.ok(z.fertig, "Tiere gekauft")
ruhig("Kauf")

-- ------------------------------------------------------------------ Trog: leer schadet nie
setup()
local stall = Stub.stall(1, { tiere = 10, futter = 5000 })
z = los({ { art = "trog", ziel = 5000 } })
takt()
T.eq(z.teile[1].stand, 0, "Futter von vorher zaehlt nicht")
stall.futter = 0; takt()
T.ok(not z.gescheitert, "leerer Trog: nicht gescheitert")
stall.futter = 3000; takt()
T.eq(z.teile[1].stand, 3000, "nachgefuellt")
neustart(); z = liste[1]
takt()
stall.futter = 6000; takt()
T.ok(z.fertig, "nach dem Laden weitergezaehlt, sofort fertig")
ruhig("Trog")

-- starten rechnet den alten Stand zuerst ab: Nachgefuelltes von vorher zaehlt nicht fuer die neue Etappe
setup()
stall = Stub.stall(1, { tiere = 10, futter = 1000 })
local alt = los({ { art = "trog", ziel = 90000 } })
stall.futter = 7000                 -- noch nicht gemessen
local neu = zettel({ { art = "trog", ziel = 5000 } })
liste = { alt, neu }
T.ok(BR.starten(1, neu), "zweite Etappe")
T.eq(alt.teile[1].stand, 6000, "der laufende bekommt das Alte")
T.eq(neu.teile[1].stand, 0, "der neue nicht, auch wenn er schon in der Liste steht")
stall.futter = 8000; takt()
T.eq(neu.teile[1].stand, 1000, "ab jetzt zaehlt es")

-- ------------------------------------------------------------------ Werkstatt
setup()
local v = Stub.vehicle(1, "a.xml", 1000)
v.damage, v.wear = 0.3, 0.4
local tank = 100
function v:getConsumerFillUnitIndex() return 1 end
function v:getFillUnitFillLevel() return tank end
z = los({ { art = "rep", ziel = 1 }, { art = "lack", ziel = 1 }, { art = "tank", ziel = 300 } })
neustart(); z = liste[1]
takt()
v.damage, v.wear, tank = 0, 0, 450; takt()
T.ok(z.fertig, "repariert, lackiert, getankt")

-- ------------------------------------------------------------------ Bestand und Zaun (Zaun nur aufwaerts)
setup()
local silo = Stub.silo(1, { DRYGRASS_WINDROW = 1000 })
local maeher = Stub.geraet(1, "processMowerArea", { spec = "spec_mower", pixel = 500 })
z = los({ { art = "bestand", waren = { "DRYGRASS_WINDROW" }, ziel = 4000 } })
takt(); maeher.fahr(1); maeher.fahr(1)
silo.spec_silo.storages[1].levels[Stub.idx("DRYGRASS_WINDROW")] = 5000; takt()
T.ok(z.fertig, "Vorrat gewachsen")
setup()
local meter = 100
local s = Stub.stall(1, { tiere = 10 })
s.spec_husbandryFence = { fence = { getSegments = function() return { {
    getStartPos = function() return 0, 0, 0 end, getEndPos = function() return meter, 0, 0 end } } end } }
z = los({ { art = "zaun", ziel = 40 } })
meter = 125; takt()
T.eq(z.teile[1].stand, 25, "Zuwachs")
meter = 100; takt()
T.eq(z.teile[1].stand, 25, "fremder Zettel: Zaun faellt nicht zurueck")
neustart(); z = liste[1]
meter = 140; takt()
T.ok(z.fertig, "sofort fertig, nicht erst am Monatswechsel")

-- ------------------------------------------------------------------ Flaeche, auch "*"
setup()
local walze = Stub.geraet(1, "processRollerArea", { spec = "spec_roller", pixel = 5000 })
d = dorfZettel({ { art = "flaeche", arbeit = "walze", ziel = 2 } })
z = los({ { art = "flaeche", arbeit = "walze", ziel = 1 } })
walze.fahr(1)
T.ok(d.teile[1].stand == 0.5 and z.teile[1].stand == 0.5, "Dorf und fremd zaehlen dieselbe Fahrt")
setup()
z = los({ { art = "flaeche", arbeit = "*", ziel = 7 } })
walze = Stub.geraet(1, "processRollerArea", { spec = "spec_roller", pixel = 10000 })
local grub = Stub.geraet(1, "processCultivatorArea", { spec = "spec_cultivator", pixel = 10000 })
local presse = Stub.geraet(1, "processBalerArea", { spec = "spec_baler", pixel = 30000 })
local drusch = Stub.geraet(1, "processCutterArea", { pixel = 10000 })
takt()
for _ = 1, 5 do walze.fahr(1) end
T.eq(z.teile[1].stand, 2, "je Feld und Arbeit hoechstens die Feldgroesse")
grub.fahr(1); grub.fahr(1); grub.fahr(1)
T.eq(z.teile[1].stand, 4, "eine andere Arbeit zaehlt wieder")
walze.fahr(2)
T.eq(z.teile[1].stand, 4, "fremdes Land nie")
presse.fahr(1)
T.eq(z.teile[1].stand, 4, "Pressen zaehlt nicht")
g_currentMission.time = 100
drusch.fahr(3)
T.eq(z.teile[1].stand, 5, "Ernte zaehlt mit")
neustart(); z = liste[1]
takt()
walze.fahr(1)
T.eq(z.teile[1].stand, 5, "Deckel haelt auch nach dem Laden")
walze.fahr(3)
T.eq(z.teile[1].stand, 6, "Feld 3")
grub.fahr(3)
T.ok(z.fertig, "7 ha")
ruhig("Flaeche")

-- ------------------------------------------------------------------ Baeume: Dorf zuerst, voller Dorfteil sperrt nicht
setup()
g_currentMission.removeKnownSplitShape = function(self, x)
    FSBaseMission.removeKnownSplitShape(self, x)
    HW.brett.update(600)
end
d = dorfZettel({ { art = "faellen", ziel = 1 }, { art = "pflanz", ziel = 5 } }, "BZ4")
z = los({ { art = "faellen", ziel = 2 }, { art = "pflanz", ziel = 2 } })
local b1, b2, b3 = Stub.baum(1500, 500), Stub.baum(1510, 500), Stub.baum(1520, 500)
g_currentMission:removeKnownSplitShape(b1)
T.ok(d.teile[1].stand == 1 and z.teile[1].stand == 0, "ein Baum, ein Zettel: das Dorf")
g_currentMission:removeKnownSplitShape(b2)
g_currentMission:removeKnownSplitShape(b2)
T.eq(z.teile[1].stand, 1, "Dorf voll: der fremde, je Baum einmal")
neustart(); z = liste[1]
g_currentMission:removeKnownSplitShape(b3)
T.eq(z.teile[1].stand, 2, "nach dem Laden weiter")
local function pflanze(x) g_treePlantManager:plantTree(1, x, 0, 500, 0, 0, 0, 1, 1, true) end
for i = 1, 5 do pflanze(1600 + i * 5) end
T.eq(z.teile[2].stand, 0, "Setzlinge zuerst ans Dorf")
pflanze(1700); pflanze(1710)
T.ok(z.fertig, "dann an den fremden")
T.eq(#z.teile[2].orte, 2, "Pflanzstellen fuer den Anbieter gemerkt")

-- ------------------------------------------------------------------ Orte: nur bei stehendem Fahrzeug mit Spieler
local function anhaenger(x, liter, ware)
    local h = Stub.vehicle(1, "h.xml", 500)
    h.rootNode = { x = x, z = 500 }
    h.spec_fillUnit = { fillUnits = { { fillType = Stub.idx(ware or "BOARDS"), fillLevel = liter } } }
    function h:addFillUnitFillLevel(farmId, i, delta) self.spec_fillUnit.fillUnits[i].fillLevel = self.spec_fillUnit.fillUnits[i].fillLevel + delta end
    h.sitzt, h.speed = true, 0
    function h:getIsControlled() return self.sitzt end
    function h:getLastSpeed() return self.speed end
    return h
end
setup()
local h = anhaenger(5010, 5000)
d = dorfZettel({ { art = "ort", was = "ladung", waren = { "BOARDS" }, ziel = 3000, x = 5000, z = 500, sname = "Markt A" } }, "Z12")
z = los({ { art = "ort", was = "ladung", waren = { "BOARDS" }, ziel = 3000, x = 5000, z = 500, sname = "Markt A" } })
h.speed = 12
takt()
T.ok(d.fertig, "Dorf wie bisher, auch in Fahrt")
T.eq(z.teile[1].stand, 0, "fremd: nicht im Vorbeifahren")
h.speed = 0.2
takt()
T.eq(z.teile[1].stand, 2000, "steht: der Rest nach dem Dorf")
T.eq(h.spec_fillUnit.fillUnits[1].fillLevel, 0, "genau die Ladung ist weg")
neustart(); z = liste[1]
h.spec_fillUnit.fillUnits[1].fillLevel = 4000
h.sitzt = false
takt()
T.eq(z.teile[1].stand, 2000, "ohne Spieler nichts")
h.sitzt = true
takt()
T.ok(z.fertig, "abgegeben")
T.eq(h.spec_fillUnit.fillUnits[1].fillLevel, 3000, "nur was fehlte")

-- zwei Wege am selben Ort, einer reicht: nimmt der Anbieter den anderen weg (oder ersetzt ihn), bleibt die Ladung da
for _, wie in ipairs({ "weg", "aus", "neu" }) do
    setup()
    h = anhaenger(5010, 5000)
    h.sitzt = false
    local function weg(ziel) return { { art = "ort", was = "ladung", waren = { "BOARDS" }, ziel = ziel, x = 5000, z = 500, sname = "Markt A" } } end
    local a, b = zettel(weg(1000)), zettel(weg(2000))
    liste = { a }
    T.ok(BR.starten(1, a), "Weg A")
    liste = { a, b }
    T.ok(BR.starten(1, b), "Weg B")
    BR.fremd.jahr.fertig = function()
        if wie == "weg" then liste = {}
        elseif wie == "aus" then b.an = false
        else
            b.teile = weg(2000)
            b.teile[1].waren = { "WHEAT" }     -- die neue Etappe will etwas anderes
            T.ok(BR.starten(1, b), "naechste Etappe")
        end
    end
    h.sitzt = true
    takt()
    T.ok(a.fertig, "Weg A fertig")
    T.eq(h.spec_fillUnit.fillUnits[1].fillLevel, 4000, wie .. ": nur die Ladung fuer A ist weg")
end

-- Staemme: je Stamm +1
setup()
h = anhaenger(5004, 0)
local schonDa = Stub.baum(5001, 500, false)
z = los({ { art = "ort", was = "stamm", ziel = 3, x = 5000, z = 500, sname = "Markt A" } })
h.speed = 5
local s1, s2 = Stub.baum(5003, 500, false), Stub.baum(5006, 500, false)
takt()
T.eq(z.teile[1].stand, 0, "erst anhalten")
h.speed = 0
takt()
T.eq(z.teile[1].stand, 2, "beide Staemme")
T.ok(s1.weg and s2.weg and not schonDa.weg, "der vorher liegende bleibt")
neustart(); z = liste[1]
local s3, s4 = Stub.baum(5008, 500, false), Stub.baum(5009, 500, false)
takt()
T.ok(z.fertig, "drei Staemme")
T.ok((s3.weg and not s4.weg) or (s4.weg and not s3.weg), "nicht mehr als noetig")

-- ------------------------------------------------------------------ Ballen an einem Ort
local items, ballenNr
local function ballen(x, o)
    o = o or {}
    ballenNr = ballenNr + 1
    local b = { fillType = Stub.idx(o.ware or "DRYGRASS_WINDROW"), fillLevel = o.l or 4000, ownerFarmId = o.farm or 1,
        nodeId = { x = x, z = 500 }, uniqueId = (not o.ohneId) and ("ballen" .. ballenNr) or nil, isMissionBale = o.auftrag }
    function b:delete() self.weg = true for i, e in ipairs(items) do if e == self then table.remove(items, i) break end end end
    items[#items + 1] = b
    return b
end
local function ballenSetup()
    setup()
    items, ballenNr = {}, 0
    g_currentMission.itemSystem = { itemsToSave = items }
end
local function ortBallen(ziel)
    return { { art = "ort", was = "ballen", waren = { "DRYGRASS_WINDROW", "STRAW" }, ziel = ziel, x = 5000, z = 500, sname = "Markt A" } }
end
ballenSetup()
h = anhaenger(5010, 0)
local vorher, vorherOhne = ballen(5002), ballen(5003, { ohneId = true })
z = los(ortBallen(4))
takt()
T.eq(z.teile[1].stand, 0, "was schon dort lag, zaehlt nicht")
vorher.nodeId.x = 5020
takt()
T.eq(z.teile[1].stand, 0, "auch nicht verschoben")
local weit, fremdBallen, silage, auftrag = ballen(5100), ballen(5001, { farm = 2 }), ballen(5001, { ware = "SILAGE" }), ballen(5001, { auftrag = true })
local gut = ballen(5001)
h.speed = 8; takt()
T.eq(z.teile[1].stand, 0, "nicht im Vorbeifahren")
h.speed, h.sitzt = 0, false; takt()
T.eq(z.teile[1].stand, 0, "ohne Spieler nichts")
h.sitzt = true; takt()
T.eq(z.teile[1].stand, 1, "ein mitgebrachter Ballen")
T.ok(gut.weg and not vorher.weg and not vorherOhne.weg and not weit.weg and not fremdBallen.weg and not silage.weg and not auftrag.weg,
    "nur der passende ist weg")
T.eq(gemeldet, 1, "gemeldet")
neustart(); z = liste[1]
takt()
T.eq(z.teile[1].stand, 1, "nach dem Laden: die alten zaehlen weiter nicht")
-- auf dem Anhaenger: mit Spanngurt, in einer Halterung
local gurt = anhaenger(5006, 0)
gurt.sitzt = false
gurt.spec_tensionBelts = {}
local b1 = ballen(5006)
local gurte = 0
function gurt:setTensionBeltsActive(an) gurte = gurte + 1 if not an then b1.mountObject = nil end end
b1.mountObject = gurt
local halter = anhaenger(5007, 0)
halter.sitzt = false
local geloest = 0
function halter:removeDynamicMountedObject() geloest = geloest + 1 end
local b2 = ballen(5007)
b2.dynamicMountObject = halter
function b2:unmountDynamic() self.dynamicMountObject = nil end
takt()
T.eq(z.teile[1].stand, 3, "auch vom Anhaenger")
T.ok(b1.weg and b2.weg and gurte == 1 and geloest == 1 and b2.dynamicMountObject == nil, "erst geloest, dann weg")
-- Ballenladewagen und Presse behalten ihre Ballen, ein fahrendes Fahrzeug auch
local lader = anhaenger(5008, 0)
lader.sitzt, lader.spec_baleLoader = false, {}
local b3 = ballen(5008)
b3.mountObject = lader
local fahrend = anhaenger(5009, 0)
fahrend.sitzt, fahrend.speed = false, 10
local b4 = ballen(5009)
b4.mountObject = fahrend
takt()
T.ok(not b3.weg and not b4.weg and z.teile[1].stand == 3, "Ladewagen und fahrend: bleiben")
b3.mountObject = nil
ballen(5011)
takt()
T.ok(z.fertig, "vier Ballen")
T.eq(#fertig, 1, "fertig gerufen")
local rest = 0
for _, b in ipairs(items) do if b.nodeId.x == 5011 or b == b3 then rest = rest + 1 end end
T.eq(rest, 1, "nicht mehr als noetig genommen")
ruhig("Ballen am Ort")

-- gekaufte Ballen zaehlen nicht und bleiben liegen
ballenSetup()
h = anhaenger(5010, 0)
z = los(ortBallen(5))
BR.zugekauft(1, "DRYGRASS_WINDROW", 8000)
ballen(5001); ballen(5002); ballen(5003)
takt()
T.eq(z.teile[1].stand, 1, "zwei von drei gelten als gekauft")
T.eq(#items, 2, "sie bleiben liegen")

-- ------------------------------------------------------------------ Anbieter mit Fehler, Brett aus
setup()
BR.fremd.kaputt = { liste = function() error("peng") end }
z = los({ { art = "wickel", ziel = 2 } })
BR.fremd.jahr.geaendert = function() error("peng") end
g_farmManager:updateFarmStats(1, "wrappedBales", 2)
T.ok(z.fertig and #fertig == 1, "Fehler eines Anbieters stoeren nicht")
HW.settings.on.Z1 = false
T.ok(not BR.starten(1, zettel({ { art = "wickel", ziel = 2 } })), "Brett aus: nicht gestartet")
HW.settings.on.Z1 = true
T.ok(not BR.starten(1, nil), "ohne Zettel")

-- ------------------------------------------------------------------ Bausteine
setup()
for _, n in ipairs({ "liefer", "einLiefern", "korb", "platz", "ortTeil", "fuhreNachWert", "feldArbeit", "felderHa",
    "futterTeil", "tierStaelle", "eigeneWaren", "vorraetig", "werkstubenWare", "hergestellteWare", "fahrzeuge", "baeume",
    "hat", "erzeugt", "runde", "trogZiel", "menge" }) do
    T.eq(type(BR.bau[n]), "function", "BR.bau." .. n)
end
local teil = BR.bau.ortTeil({ id = "s", name = "Platz", x = 1, z = 2 }, "ballen", { "STRAW" }, 6)
T.ok(teil.art == "ort" and teil.was == "ballen" and teil.ziel == 6 and teil.x == 1, "ortTeil")

-- ------------------------------------------------------------------ Texte
setup{ dedicated = false }
local function text(t) return BR.standText({ teile = { t } }) end
T.ok(string.find(text({ art = "flaeche", arbeit = "*", ziel = 3 }), "Feldarbeit", 1, true), "Flaeche *: " .. text({ art = "flaeche", arbeit = "*", ziel = 3 }))
for _, t in ipairs({ { art = "ort", was = "ballen", ziel = 6, sname = "Markt A" }, { art = "ort", was = "stamm", ziel = 3, sname = "Markt A" } }) do
    local x = text(t)
    T.ok(string.find(x, "0 von " .. t.ziel, 1, true) and not string.find(x, "hw_", 1, true), "Stand: " .. x)
end
local sicht = BR.teilSicht({ art = "ort", was = "ballen", waren = { "STRAW", "SILAGE" }, ziel = 6, stand = 2 })
T.ok(sicht.waren == "STRAW SILAGE" and sicht.stand == 2 and sicht.was == "ballen", "teilSicht")
