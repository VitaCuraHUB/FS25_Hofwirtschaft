-- Wo und wie: Baum erst wenn er faellt (und beim Amt angemeldet), Stamm ab 50 kg in beliebiger Reihenfolge, Meldung
-- an der Abladestelle, Futterziel nie groesser als der Trog, Zaun faellt weg.
local BR
local gesagt
local function setup()
    local m = g_currentMission
    if m ~= nil then m.hofMenu, m.hofPost, m.hofBuchLiefert, m.hofZettelGeschafft, m.hofNachbarn, m.RedTape = nil, nil, nil, nil, nil, nil end
    reloadMod{ dedicated = true }
    BR = HW.brett
    BR.WERTE.besonders = false
    BR.WERTE.kleinUmsatz = 0
    Stub.feld(1, "WHEAT", "Katie", { ha = 2 })
    Stub.start()
    Stub.newConnection(1)
    Stub.update(10000)
    Stub.baeume = {}
    gesagt = {}
    HW.notifyTo = function(_, farmId, stufe, key, ...) gesagt[#gesagt + 1] = { farmId, stufe, key, ... } end
end
local function neu(teile, o)
    o = o or {}
    local z = { id = "A", kid = o.kid or "Z11", revier = "feld", wer = "amt", monat = HW.month(), wert = 2000, teile = teile }
    for _, t in ipairs(teile) do t.stand = 0 end
    BR.hof(1).zettel = { z }
    return z
end
local function nimm(z) T.ok(BR.annehmen(1, z.id), "angenommen") end
local function takt() Stub.update(10000) end

-- ------------------------------------------------------------------ Baum: erst zaehlen, wenn er weg ist
setup()
local amt = { biAnnualCutTrees = 2 }
g_currentMission.RedTape = { InfoGatherer = { gatherers = { farms = { getFarmData = function() return amt end } } } }
local z = neu({ { art = "faellen", ziel = 3 } })
nimm(z)
local b = Stub.baum(1500, 500)
BR.merkeBaum(b)
T.eq(z.teile[1].stand, 0, "angesetzt: noch nichts")
BR.update(600)
T.eq(z.teile[1].stand, 0, "Schnitt misslungen: zaehlt nicht")
T.eq(amt.biAnnualCutTrees, 2, "und am Amt aendert sich nichts")
BR.merkeBaum(b)
BR.update(200)
b.stehend = false
T.eq(z.teile[1].stand, 0, "noch keine halbe Sekunde")
BR.update(400)
T.eq(z.teile[1].stand, 1, "gefallen")
T.eq(amt.biAnnualCutTrees, 1, "angemeldet: einer weniger")
BR.gefaellt(b, 1500, 500)
T.ok(z.teile[1].stand == 1 and amt.biAnnualCutTrees == 1, "je Baum einmal")
amt.biAnnualCutTrees = 0
local c = Stub.baum(1510, 500)
BR.merkeBaum(c); c.weg = true; BR.update(600)
T.ok(z.teile[1].stand == 2 and amt.biAnnualCutTrees == 0, "nie unter null")
g_currentMission.RedTape = { InfoGatherer = { gatherers = { farms = { getFarmData = function() error("anders gebaut") end } } } }
local d = Stub.baum(1520, 500)
BR.merkeBaum(d); d.stehend = false; BR.update(600)
T.ok(z.fertig, "ein kaputtes Amt stoert nicht")

-- ------------------------------------------------------------------ Stamm: ab 50 kg, auch festgezurrt
local function anhaenger(x)
    local v = Stub.vehicle(1, "h.xml", 500)
    v.rootNode = { x = x, z = 500 }
    v.sitzt, v.tempo, v.gurte = true, 0, 0
    v.spec_fillUnit = { fillUnits = { { fillType = Stub.idx("BOARDS"), fillLevel = 0 } } }
    v.spec_tensionBelts = {}
    function v:setTensionBeltsActive() self.gurte = self.gurte + 1 end
    function v:addFillUnitFillLevel(_, i, delta) self.spec_fillUnit.fillUnits[i].fillLevel = self.spec_fillUnit.fillUnits[i].fillLevel + delta end
    function v:getIsControlled() return self.sitzt end
    function v:getLastSpeed() return self.tempo end
    return v
end
local function ortZettel(was, o)
    o = o or {}
    return neu({ { art = "ort", was = was, ziel = o.ziel or 1, waren = o.waren, x = 5000, z = 500, sname = "Markt A" } })
end
setup()
local h = anhaenger(5004)
z = ortZettel("stamm")
nimm(z)
local log = Stub.baum(5002, 500, false)
log.masse = 0.049
takt()
T.eq(z.teile[1].stand, 0, "49 kg sind zu leicht")
log.masse = 0.05
takt()
T.ok(z.fertig and log.weg, "ab 50 kg")
setup()
RigidBodyType.KINEMATIC = 3
local alt = getRigidBodyType
getRigidBodyType = function(n) return n.gezurrt and 3 or alt(n) end
h = anhaenger(5004)
z = ortZettel("stamm")
nimm(z)
log = Stub.baum(5002, 500, false)
log.gezurrt, log.masse = true, 0
takt()
T.ok(z.fertig and log.weg and h.gurte == 1, "festgezurrt: Gurte los, dann annehmen")
-- nur der angenommene Stamm kommt vom Gurt, die uebrige Ladung und der Nachbaranhaenger bleiben festgezurrt
local function mitGurten(v, teile)
    v.spec_tensionBelts = { isDynamic = false, objectsToJoint = {} }
    for _, n in ipairs(teile) do v.spec_tensionBelts.objectsToJoint[n] = { parent = {} } end
    v.neu, v.frei = 0, 0
    function v:freeTensionBeltObject(n, tab) self.frei = self.frei + 1 tab[n] = nil n.gezurrt = false end
    function v:refreshTensionBelts() self.neu = self.neu + 1 end
end
local function neuStarr()
    setup()
    RigidBodyType.KINEMATIC = 3
    local echt = getRigidBodyType
    getRigidBodyType = function(n) return n.gezurrt and 3 or echt(n) end
end
neuStarr()
h = anhaenger(5004)
local nachbar = anhaenger(5007)
z = ortZettel("stamm")
nimm(z)
log = Stub.baum(5002, 500, false)
log.gezurrt, log.masse = true, 0
local zweiter = Stub.baum(5300, 500, false)         -- weit weg, damit nur der erste in Frage kommt; haengt am selben Anhaenger
zweiter.gezurrt, zweiter.masse = true, 0
mitGurten(h, { log, zweiter })
mitGurten(nachbar, { { } })
takt()
T.ok(z.fertig and log.weg and not zweiter.weg, "ein Stamm angenommen")
T.ok(h.gurte == 0 and h.frei == 1 and h.neu == 1 and h.spec_tensionBelts.objectsToJoint[zweiter] ~= nil, "der Rest bleibt festgezurrt")
T.ok(nachbar.gurte == 0 and nachbar.frei == 0 and nachbar.neu == 0, "der Anhaenger daneben auch")
neuStarr()
h = anhaenger(5004)
z = ortZettel("stamm")
nimm(z)
log = Stub.baum(5002, 500, false)
log.gezurrt, log.masse = true, 0
mitGurten(h, { log })
takt()
T.ok(z.fertig and log.weg and h.gurte == 1 and h.neu == 0, "war es das letzte Stueck, gehen die Gurte auf")
getRigidBodyType, RigidBodyType.KINEMATIC = alt, nil

-- ------------------------------------------------------------------ Meldung an der Abladestelle
local function halte(sekunden) for _ = 1, sekunden do BR.update(1000) end end
local function grund(n) return gesagt[n] ~= nil and gesagt[n][3] or nil end
setup()
h = anhaenger(5010)
z = ortZettel("stamm")
nimm(z)
takt()          -- das Brett weiss jetzt, dass hier etwas offen ist
gesagt = {}
halte(3)
T.eq(#gesagt, 0, "unter vier Sekunden nichts")
halte(3)
T.eq(grund(1), "hw_brett_halt_stamm", "kein Stamm auf dem Anhaenger")
T.eq(gesagt[1][2], "quittung", "als Einblendung")
halte(10)
T.eq(#gesagt, 1, "je Halt einmal")
h.tempo = 20; halte(1); h.tempo = 0
halte(5)
T.eq(#gesagt, 2, "neuer Halt, neue Meldung")
local function neuerHalt() h.sitzt = false; halte(1); h.sitzt = true; gesagt = {}; halte(5) end
log = Stub.baum(5008, 500, false); log.masse = 0.02
neuerHalt()
T.ok(grund(1) == "hw_brett_halt_leicht" and gesagt[1][4] == 50, "zu leicht, ab 50 kg")
Stub.baeume = {}
h.rootNode.x = 5045
neuerHalt()
T.eq(grund(1), "hw_brett_halt_weit", "zu weit weg")
h.rootNode.x = 5070
neuerHalt()
T.eq(#gesagt, 0, "ueber 60 m geht niemanden etwas an")
h.rootNode.x = 5010
log = Stub.baum(5008, 500, false)
h.sitzt = false; halte(1); h.sitzt = true; gesagt = {}
halte(5)
T.ok(z.fertig and #gesagt == 0, "angenommen: keine Klage")
halte(5)
T.eq(#gesagt, 0, "nichts mehr offen")

setup()
h = anhaenger(5004)
z = ortZettel("ladung", { waren = { "BOARDS" }, ziel = 3000 })
nimm(z); takt(); gesagt = {}
halte(5)
T.ok(grund(1) == "hw_brett_halt_ware" and gesagt[1][4] == 3000 and gesagt[1][5] == "fillType_BOARDS", "Ware fehlt")
h.spec_fillUnit.fillUnits[1].fillLevel = 500
BR.zugekauft(1, "BOARDS", 2500)
h.sitzt = false; halte(1); h.sitzt = true; gesagt = {}
halte(5)
T.eq(grund(1), "hw_brett_halt_gekauft", "gekaufte Ware")
T.eq(h.spec_fillUnit.fillUnits[1].fillLevel, 500, "bleibt auf dem Anhaenger")

setup()
h = anhaenger(5004)
z = ortZettel("ballen", { waren = { "STRAW" }, ziel = 2 })
nimm(z); takt(); gesagt = {}
halte(5)
T.ok(grund(1) == "hw_brett_halt_ballen" and gesagt[1][4] == 2, "keine Ballen")
for _, k in ipairs({ "hw_brett_halt_stamm", "hw_brett_halt_staemme", "hw_brett_halt_leicht", "hw_brett_halt_stammLag", "hw_brett_halt_ware",
    "hw_brett_halt_waren", "hw_brett_halt_gekauft", "hw_brett_halt_ballen", "hw_brett_halt_steckt", "hw_brett_halt_ballenLag",
    "hw_brett_halt_ballenFremd", "hw_brett_halt_weit" }) do
    local text = HW.menu.text(k, 3, "x")
    T.ok(text ~= k and not string.find(text, "%s", 1, true), "Text " .. k)
end

-- ------------------------------------------------------------------ Futter: nie mehr, als in die Troege passt
setup()
local s = Stub.stall(1, { tiere = 10, futter = 9000, verbrauch = 1 })
s.getFoodCapacity = function() return 10000 end
z = neu({ { art = "trog", ziel = 8500, darfLeer = true } }, { kid = "F22" })
nimm(z)
local verbrauch = BR.stall(s).verbrauch
T.eq(z.teile[1].ziel, math.floor((1000 + verbrauch) / 100) * 100, "gekappt auf frei plus ein Monat")
setup()
s = Stub.stall(1, { tiere = 10, futter = 0 })
s.getFoodCapacity = function() return 100000 end
z = neu({ { art = "trog", ziel = 8500, darfLeer = true } }, { kid = "F22" })
nimm(z)
T.eq(z.teile[1].ziel, 8500, "genug Platz: bleibt")
setup()
Stub.stall(1, { tiere = 10, futter = 9000 })
z = neu({ { art = "trog", ziel = 8500, darfLeer = true } }, { kid = "F22" })
nimm(z)
T.eq(z.teile[1].ziel, 8500, "ohne Angabe des Spiels: bleibt")

-- ------------------------------------------------------------------ Zaun-Zettel im alten Spielstand
setup()
local alt = { farms = { [1] = { zettel = {
    { id = "a", kid = "T12", teile = { { art = "zaun", ziel = 40 } } },
    { id = "b", kid = "BT4", an = true, teile = { { art = "zaun", ziel = 90, stand = 10 } } },
    { id = "c", kid = "F11", teile = {} },
} } } }
local lies = getXMLString
getXMLString = function() return HW.codec.encode(alt) end
BR.load(nil, "k")
getXMLString = lies
local ids = {}
for _, x in ipairs(BR.s.farms[1].zettel) do ids[#ids + 1] = x.id end
T.eq(table.concat(ids, ","), "b,c", "offene Zaun-Zettel weg, angenommene bleiben")
T.eq(BR.s.farms[1].zettel[1].teile[1].ziel, 90, "unveraendert")

-- ------------------------------------------------------------------ eine erledigte Aufgabe (frueher Zaun)
setup()
local liste, fertig = {}, 0
BR.fremd.jahr = { liste = function() return liste end, fertig = function() fertig = fertig + 1 end }
local weg = { id = "jp:1", teile = { { art = "erledigt", ziel = 40 } } }
T.ok(BR.starten(1, weg), "gestartet")
liste[1] = weg
T.eq(weg.teile[1].stand, 40, "bleibt erledigt")
takt()
T.ok(weg.fertig and fertig == 1, "nur Zaun: die Aufgabe ist geschafft")

-- der Stamm gilt in der Zeile als angekommen, sobald er da ist, auch wenn andere Teile des Zettels noch fehlen
do
    local function key(stand, ziel, fertig)
        return BR.standZelle({ fertig = fertig }, { art = "ort", was = "stamm", ziel = ziel, stand = stand, sname = "Markt" }).key
    end
    T.eq(key(0, 1), "hw_brett_s_stamm", "noch offen")
    T.eq(key(1, 1), "hw_brett_s_stammDa", "angekommen")
    T.eq(key(0, 1, true), "hw_brett_s_stammDa", "Zettel fertig")
    T.eq(key(1, 2), "hw_brett_s_staemme", "einer von zweien")
end
