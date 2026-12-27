-- Regeln "2": Testen, Aufgabe (Messung mit dem Leihgeraet), Praemie, Nachlass, Sperre, Angebot verschwindet,
-- Weiterverkauf, RedTape-Angebote, Stilllegung, Monatsschleife
local GRUND, SHOP = {}, {}
for i, k in ipairs({ "schlepper", "boden", "saat", "gruenland", "pflege" }) do
    GRUND[i] = { id = "L" .. i, kategorie = k, stufen = "DCBA", datei = "g/" .. k .. ".xml", mod = "FS25_testmod", marke = "M", name = k, preis = 40000 }
    SHOP[i] = "mods/FS25_testmod/g/" .. k .. ".xml"
end
local P1, P2_SCHLEPPER, P2_SAAT = 1101, 1140, 1173
local notices = {}
local function farm1() return g_farmManager:getFarmById(1) end
local function neu(opts)
    Stub.pg.spawnScheitert, Stub.pg.keinPlatz = nil, nil
    reloadMod{ pg = true, afterCore = Stub.pgAfterCore }
    Stub.pgListe(GRUND); Stub.pgShop(SHOP)
    MathUtil = { areaToHa = function(px, sqm) return px * sqm / 10000 end }
    g_currentMission.getFruitPixelsToSqm = function() return 1 end
    g_missionManager = { missions = {} }
    Stub.pgFlaechen(1, { { ha = 5 }, { ha = 5 } })
    for _, l in ipairs(g_farmlandManager.farmlands) do l.field = { getAreaHa = function() return 5 end } end
    Stub.start()
    PG.rnd = function() return 1 end
    notices = {}
    local orig = HW.notify
    HW.notify = function(farmId, stufe, key, ...) notices[#notices + 1] = key; return orig(farmId, stufe, key, ...) end
end
local function gemeldet(key) local n = 0; for _, m in ipairs(notices) do if m == key then n = n + 1 end end return n end
local function anz() return #Stub.pgAktive(1) end
local function annehmen(index) return Stub.pgAnnehmen(Stub.pgAngebot(index, 3), 1) end
local function monat() Stub.nextMonth(1); Stub.pgFlush() end
-- ein Geraet mit einer Arbeitsflaeche, die je Aufruf <pixel> meldet
local function arbeitsflaeche(v, fn, pixel)
    local wa = { functionName = fn, processingFunction = function() return pixel, pixel end }
    v.spec_workArea = { workAreas = { wa } }
    return wa
end
local function geraet(vorn)
    local g = { uniqueId = "anbau" }
    function g:getAttacherVehicle() return vorn end
    vorn.getAttachedImplements = function() return { { object = g } } end
    return g
end

-- ------------------------------------------------------------------ Angebot und Annahme
neu()
T.eq(PGR.zielHa(1), 1, "Ziel mindestens 1 ha"); T.eq(PGR.zielHa(10), 4, "40 Prozent"); T.eq(PGR.zielHa(7), 3, "auf halbe ha gerundet")
T.eq(PGR.zielHa(100), 6, "hoechstens 6 ha")
local offer = Stub.pgAngebot(P1, 3)
T.eq(offer.props.regel, "2", "Angebot traegt die Marke"); T.eq(offer.props.rabatt, "15", "Testen: 15 Prozent, ohne Stufe")
T.ok(offer.props.geraet1 ~= nil and offer.props.vehicleToSpawn1 == nil, "Geraet steht im Angebot, ohne Lieferung")
T.eq(#PG.geraete(offer), 1, "PG.geraete nennt es"); T.ok(string.find(PG.geraete(offer)[1].pfad, "schlepper", 1, true) ~= nil, "mit Pfad")
T.ok(string.find(offer:getDescription(), "15 Prozent Nachlass", 1, true) ~= nil, offer:getDescription())
local sch = Stub.pgAnnehmen(offer, 1)
T.eq(tonumber(sch.props.endMonth), HW.month() + tonumber(sch.props.monate) + 1, "der angebrochene Monat zaehlt nicht")
local weg = true
for _, a in ipairs(PG.angebote(1)) do
    if a.scheme.id == offer.id then weg = false end
end
T.ok(weg, "angenommenes Angebot ist aus der Liste des Hofs")
StoreItemUtil = { loadSpecsFromXML = function() end }
T.eq(PG.grundausstattung({ defaultConfigurationIds = { motor = 1 } }).motor, 1, "Grundausstattung aus dem Haendler")

-- Kaufen: 15 Prozent, danach Weiterverkauf mit Gewinn
local geld = farm1().money
local fzg = sch.vehicles[1]
T.ok(PG.kaufen(sch, "hinweis"), "Kauf"); Stub.pgFlush()
T.eq(farm1().money, geld - 34000, "40.000 minus 15 Prozent")
T.ok(PG.s.rueck[fzg.uniqueId] ~= nil, "Weiterverkauf vorgemerkt")
geld = farm1().money
T.ok(PG.weiterverkauft(1, fzg, 37000), "Gewinn geht zurueck"); T.eq(farm1().money, geld - 3000, "Erloes minus gezahlt")
T.ok(not PG.weiterverkauft(1, fzg, 37000), "nur einmal")
PG.s.rueck.x = { hof = 1, nachlass = 6000, gezahlt = 34000, bis = HW.month() + 24, name = "x" }
geld = farm1().money
PG.weiterverkauft(1, { uniqueId = "x" }, 90000)
T.eq(farm1().money, geld - 6000, "hoechstens der Nachlass")
PG.s.rueck.y = { hof = 1, nachlass = 6000, gezahlt = 34000, bis = HW.month(), name = "y" }
geld = farm1().money
PG.weiterverkauft(1, { uniqueId = "y" }, 90000); T.eq(farm1().money, geld, "nach 24 Monaten frei")

-- Sperre derselben Art
T.ok(PG.gesperrtBis(1, PG.byProg.p1_schlepper) == HW.month() + 6, "6 Monate Sperre")
T.ok(PG.gesperrtBis(1, PG.byProg.p2_schlepper) ~= nil and PG.gesperrtBis(1, PG.byProg.p1_boden) == nil, "je Art")
annehmen(P1)
T.eq(anz(), 0, "gesperrt: nichts"); T.eq(gemeldet("hw_pgl_msg_gesperrt"), 1, "Grund genannt")

-- ------------------------------------------------------------------ Aufgabe: Messung, Praemie, Nachlass
neu()
local auf = annehmen(P2_SCHLEPPER)
T.eq(tonumber(auf.props.ziel), 4, "Ziel steht fest"); T.eq(tonumber(auf.props.endMonth), HW.month() + 3, "zwei volle Monate")
local v = auf.vehicles[1]
local g = geraet(v)
local wa = arbeitsflaeche(g, "processCultivatorArea", 15000)
PG.messScan()
T.eq(wa.processingFunction(g, wa, 16), 15000, "Rueckgabe des Spiels bleibt")
T.ok(math.abs(PG.aufgabeStand(auf) - 1.5) < 1e-6, "Geraet am Leihschlepper zaehlt")
local fremd = { uniqueId = "eigen" }
local wf = arbeitsflaeche(fremd, "processPlowArea", 50000)
PG.messBuchen(fremd, wf, 50000)
T.ok(math.abs(PG.aufgabeStand(auf) - 1.5) < 1e-6, "fremdes Geraet zaehlt nicht")
T.ok(not PG.aufgabeGeschafft(auf), "noch nicht")
for _ = 1, 3 do wa.processingFunction(g, wa, 16) end
T.ok(PG.aufgabeGeschafft(auf), "geschafft")
PG.zielPruefen(); PG.zielPruefen(); T.eq(gemeldet("hw_pgl_msg_geschafft"), 1, "einmal gemeldet")
T.eq(PG.preisJetzt(auf, PG.byProg.p2_schlepper, PG.s.run[auf.id]), 28000, "30 Prozent Nachlass")
T.eq(PG.leihen(1)[1].geschafft, true, "Lieferung an die Seite"); T.eq(PG.leihen(1)[1].einheit, "ha", "in Hektar")
geld = farm1().money
monat(); monat()
T.eq(anz(), 1, "laeuft zwei volle Monate"); monat()
T.eq(anz(), 0, "danach Ende"); T.eq(farm1().money, geld + 2000, "500 je ha Ziel, genau einmal")
T.ok(v.deleted, "Geraet abgeholt")

-- nicht geschafft kostet nichts
neu()
auf = annehmen(P2_SCHLEPPER)
geld = farm1().money
monat(); monat(); monat()
T.eq(anz(), 0, "beendet"); T.eq(farm1().money, geld, "keine Gebuehr, keine Praemie")

-- Saat-Aufgabe: Schneidwerk-Summe und Presse
neu()
auf = annehmen(P2_SAAT)
T.ok(auf ~= nil and anz() == 1, "neue Saat-Aufgabe")
v = auf.vehicles[1]
PG.messScan()
g_currentMission.time = 100
local cutter = { functionName = "processCutterArea" }
PG.messBuchen(v, cutter, 5000); PG.messBuchen(v, cutter, 9000)
T.ok(math.abs(PG.aufgabeStand(auf) - 0.9) < 1e-6, "Schneidwerk: Summe, nicht doppelt: " .. PG.aufgabeStand(auf))
g_fruitTypeManager.fruitTypes = { { windrowFillType = { index = 7 }, windrowLiterPerSqm = 4 } }
v.spec_baler = { fillEffectType = 7 }
PG.messBuchen(v, { functionName = "processBalerArea" }, 80000)
T.ok(math.abs(PG.aufgabeStand(auf) - 2) < 1e-6, "Presse: Liter in Hektar: " .. PG.aufgabeStand(auf))

-- Lohnauftrag: auf fremdem Land zaehlt nichts, der schon erreichte Stand bleibt
neu()
auf = annehmen(P2_SCHLEPPER)
v = Stub.pg.vehicles[#Stub.pg.vehicles]
local g2 = { uniqueId = "egge2", getAttacherVehicle = function() return v end, spec_workArea = { workAreas = {} } }
local wa2 = { functionName = "processPlowArea", processingFunction = function() return 10000, 10000 end, width = {}, height = {} }
g2.spec_workArea.workAreas[1] = wa2
function v:getAttachedImplements() return { { object = g2 } } end
PG.messScan()
local altOrt, altBesitz, altPunkt = g_farmlandManager.getFarmlandIdAtWorldPosition, g_farmlandManager.getFarmlandOwner, getWorldTranslation
local land = 1
g_farmlandManager.getFarmlandIdAtWorldPosition = function() return land end
g_farmlandManager.getFarmlandOwner = function(_, id) return id == 1 and 1 or 0 end
getWorldTranslation = function() return 0, 0, 0 end
wa2.processingFunction(g2, wa2, 16)
local eigen = PG.aufgabeStand(auf)
T.ok(eigen > 0, "eigenes Land zaehlt")
land = 2
T.eq(wa2.processingFunction(g2, wa2, 16), 10000, "das Spiel bekommt seine Werte")
T.eq(PG.aufgabeStand(auf), eigen, "Lohnauftrag auf fremdem Land zaehlt nicht")
g_farmlandManager.getFarmlandIdAtWorldPosition, g_farmlandManager.getFarmlandOwner, getWorldTranslation = altOrt, altBesitz, altPunkt

-- ------------------------------------------------------------------ RedTape
neu()
for _, id in ipairs({ 1, 2, 3, 6, 9 }) do
    Stub.RT.RTSchemes[id] = { id = id, availabilityProbability = 1, tiers = {}, duplicationKey = "D" .. id }
end
local ss = g_currentMission.RedTape.SchemeSystem
ss.availableSchemes[1] = { Stub.RT.RTScheme.new(1), Stub.RT.RTScheme.new(9), Stub.RT.RTScheme.new(P1) }
Stub.RT.RTSchemes[10] = { id = 10, tiers = { [1] = { bonusPerHa = 999 } }, selected = function() end,
    evaluate = function(def, scheme, tier) scheme.satz = def.tiers[tier].bonusPerHa end }
PG.rtAngeboteAus()
T.eq(Stub.RT.RTSchemes[9].availabilityProbability, 0, "keine neuen Angebote")
T.eq(#ss.availableSchemes[1], 1, "offene still entfernt")
T.eq(gemeldet("hw_pg_msg_abgeholt"), 0, "ohne Meldungen")
PG.stilllegungAnpassen()
local still = Stub.RT.RTScheme.new(10, 1)
Stub.RT.RTSchemes[10].evaluate(Stub.RT.RTSchemes[10], still, 1)
T.eq(still.satz, 999, "laufende Stilllegung: alter Satz")
Stub.RT.RTSchemes[10].selected(Stub.RT.RTSchemes[10], still, 1)
Stub.RT.RTSchemes[10].evaluate(Stub.RT.RTSchemes[10], still, 1)
T.eq(still.satz, 500, "neue Zusage Stufe A: 500"); T.eq(Stub.RT.RTSchemes[10].tiers[1].bonusPerHa, 999, "Tabelle zurueckgesetzt")

-- ------------------------------------------------------------------ Ende mitten in RedTapes Schleife
neu()
local a = annehmen(P1)
local b = annehmen(1103)
local ausgewertet = 0
local info = Stub.RT.RTSchemes[b.schemeIndex]
local alt = info.evaluate
info.evaluate = function(...) ausgewertet = ausgewertet + 1; return alt(...) end
-- wie im Spiel: das Ende wirkt sofort, auch mitten in der Schleife
function Stub.RT.RTSchemeEndedEvent.new(id, farmId)
    g_currentMission.RedTape.SchemeSystem:endActiveScheme(id, farmId)
    return { writeStream = function() end }
end
a.props.endMonth, b.props.endMonth = tostring(HW.month() + 1), tostring(HW.month() + 1)
monat()
T.eq(ausgewertet, 1, "das zweite Programm wird nicht uebersprungen"); T.eq(anz(), 0, "beide beendet")
