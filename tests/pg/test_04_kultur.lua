-- Modul 2 (pg): P3 Kulturpraemie - Ziehung im Januar, Annahme, Auswertung im Dezember, Maschine zur Ernte, Kauf/Geschenk
-- Diese Datei prueft die ALTEN Konditionen: sie gelten weiter fuer alle Zusagen ohne Regel-Marke.
local neuLaden = reloadMod
local function reloadMod(o) o.alteRegeln = true return neuLaden(o) end
local FRUECHTE = { "WHEAT", "BARLEY", "MAIZE", "SUGARBEET", "GRASS", "OILSEEDRADISH" }
local P3 = 1160

local function liste(klein)
    local l = {
        { id = "D1", kategorie = "drescher", stufen = "DCBA", datei = "vehicles/a/dr.xml", mod = "FS25_testmod", marke = "CLAAS", name = "Trion",
          preis = 329000, selbstfahrer = true, partner = { { mod = "FS25_testmod", datei = "vehicles/a/cutter.xml", name = "Schneidwerk", preis = 61000, fuer = "getreide" } } },
        { id = "R1", kategorie = "ruebenroder", stufen = "DCBA", datei = "vehicles/a/rr.xml", mod = "FS25_testmod", marke = "GRIMME", name = "Rexor", preis = 739500 },
    }
    if klein then
        l[1] = { id = "D2", kategorie = "drescher", stufen = "DCBA", datei = "vehicles/a/klein.xml", mod = "FS25_testmod", marke = "NH", name = "Clayson",
            preis = 30000, selbstfahrer = true, partner = { { mod = "FS25_testmod", datei = "vehicles/a/kcut.xml", name = "Klein-Schneidwerk", preis = 10000, fuer = "getreide" } } }
    end
    return l
end
local SHOP = { "mods/FS25_testmod/vehicles/a/dr.xml", "mods/FS25_testmod/vehicles/a/cutter.xml", "mods/FS25_testmod/vehicles/a/rr.xml",
    "mods/FS25_testmod/vehicles/a/klein.xml", "mods/FS25_testmod/vehicles/a/kcut.xml" }

local notices
local function neu(klein)
    reloadMod{ pg = true, afterCore = Stub.pgAfterCore }
    Stub.pgListe(liste(klein))
    Stub.pgShop(SHOP)
    Stub.pgFruechte(FRUECHTE)
    Stub.start()
    PG.rnd = function(n) return 1 end
    notices = {}
    local orig = HW.notify
    HW.notify = function(farmId, stufe, key, ...) notices[#notices + 1] = stufe .. ":" .. key; return orig(farmId, stufe, key, ...) end
end
local function farm1() return g_farmManager:getFarmById(1) end
local function monateWeiter(n) for _ = 1, n do Stub.nextMonth() end end
local function bisMonatImJahr(ziel)       -- weiter, bis der Kalendermonat erreicht ist
    local n = 0
    repeat Stub.nextMonth(); n = n + 1 until HW.monthOfYear() == ziel or n > 24
end
local function lebende()
    local n = 0
    for _, v in ipairs(Stub.pg.vehicles) do if not v.deleted then n = n + 1 end end
    return n
end

-- ------------------------------------------------------------------ Ziehung ueber mehrere Jahre (ohne Zuruecklegen)
neu()
T.eq(FS25_RedTape.RTSchemes[5].availabilityProbability, 0, "RedTapes eigene Kulturfoerderung ist stillgelegt")
local pool = PGR.kulturPool({ { name = "WHEAT" }, { name = "BARLEY" }, { name = "MAIZE" }, { name = "SUGARBEET" }, { name = "GRASS" }, { name = "OILSEEDRADISH" } })
T.eq(#pool, 4, "vier Feldfruechte auf der Karte (Gras und Zwischenfrucht nicht)")
local gezogen, ordnung = {}, {}
PG.s.p3.jahr, PG.s.p3.cur, PG.s.p3.gemeldet = HW.yearOf(), "GRASS", HW.yearOf()      -- dieses Jahr gilt als gezogen
bisMonatImJahr(1)
for jahr = 1, 8 do
    T.eq(HW.monthOfYear(), 1, "Januar")
    local k = PG.s.p3.cur
    T.ok(k ~= nil, "Januar " .. jahr .. ": Kultur des Jahres gezogen: " .. tostring(k))
    ordnung[#ordnung + 1] = k
    if jahr <= 4 then
        T.ok(not gezogen[k], "Jahr " .. jahr .. " " .. tostring(k) .. " war noch nicht dran"); gezogen[k] = true
    else
        T.ok(k ~= ordnung[jahr - 1], "nach dem Neumischen nicht dieselbe zweimal hintereinander")
    end
    if jahr < 8 then bisMonatImJahr(1) end
end
local anz = 0
for _ in pairs(gezogen) do anz = anz + 1 end
T.eq(anz, 4, "nach 4 Jahren war jede Feldfrucht genau einmal dran: " .. table.concat(ordnung, ","))
T.eq(PG.s.p3.durchgang, 2, "Durchgang 2 laeuft")
T.ok(T.logHas("Kultur des Jahres"), "Log nennt die Kultur")

-- im selben Jahr wird nicht noch einmal gezogen
local cur = PG.s.p3.cur
local kultur2, neu2 = PG.p3Jahresziehung(HW.yearOf())
T.eq(kultur2, cur, "im selben Jahr bleibt die Kultur"); T.ok(not neu2, "keine neue Ziehung")

-- Angebotsfenster: Januar bis Ende des Saatfensters der Kultur, danach wird die Kultur nicht mehr angeboten
neu()
bisMonatImJahr(1)
PG.s.p3.cur, PG.s.p3.jahr = "OAT", HW.yearOf()
PG.registriereAlle(); HW.rt.refresh()
T.eq(FS25_RedTape.RTSchemes[P3].availabilityProbability, 1, "Hafer: im Januar wird die Kultur angeboten")
bisMonatImJahr(6)
T.eq(FS25_RedTape.RTSchemes[P3].availabilityProbability, 0, "Hafer: nach dem Saatfenster (Mai) nicht mehr")
bisMonatImJahr(12); bisMonatImJahr(1)
T.eq(FS25_RedTape.RTSchemes[P3].availabilityProbability, 1, "im naechsten Januar wieder")

-- ------------------------------------------------------------------ Ankuendigung an alle Hoefe
neu()
PG.s.p3.jahr, PG.s.p3.cur = HW.yearOf(), "GRASS"          -- dieses Jahr gilt als gezogen
PG.s.p3.gemeldet = HW.yearOf()
bisMonatImJahr(1)
local anzahlAnk = 0
for _, n in ipairs(notices) do if n == "sammel:hw_pg_msg_kultur_des_jahres" then anzahlAnk = anzahlAnk + 1 end end
T.eq(anzahlAnk, 2, "Ankuendigung im Januar an beide Hoefe")

-- ------------------------------------------------------------------ Annahme ohne Maschine, Auswertung im Dezember
neu()
bisMonatImJahr(1)
PG.s.p3.cur, PG.s.p3.jahr = "WHEAT", HW.yearOf()
local offer = Stub.pgAngebot(P3, 3)
T.eq(offer.props.fruitType, "WHEAT", "Angebot nennt die Kultur"); T.eq(offer.props.maschine, "1", "es gibt eine Leihmaschine fuer Weizen")
T.ok(tonumber(offer.props.expiryMonth) > HW.month(), "Annahmeschluss liegt in der Zukunft")
local beschr = offer:getDescription()
T.ok(string.find(beschr, "WHEAT-Titel", 1, true) ~= nil, "Beschreibung nennt die Kultur: " .. beschr)
local sch = Stub.pgAnnehmen(offer, 1)
T.eq(sch.props.mit, "0", "ohne Wahl: ohne Maschine"); T.eq(#sch.vehicles, 0, "keine Maschine ohne Wahl")
T.eq(tonumber(sch.props.endMonth), HW.month() + 12, "Ende im naechsten Januar")
local start = HW.month()
Stub.pgFlaechen(1, { { ha = 10, history = { [start + 4] = { name = "WHEAT" } } }, { ha = 5, history = { [start + 3] = { name = "BARLEY" } } } })
bisMonatImJahr(12)
T.eq(farm1().money, 100000 + 10000, "Dezember: 10 ha x 1.000 EUR gutgeschrieben")
T.eq(PG.hof(1).jahr[HW.yearOf()].praemie, 10000, "Jahreszeile")
local rpt = sch:evaluate()
T.ok(type(rpt) == "table" and #rpt >= 3, "Bericht fuer den Client: Kultur, Wahl, Flaeche, Praemie")
Stub.nextMonth()
T.eq(#Stub.pgAktive(1), 0, "im Januar ist das Programm zu")
T.ok(string.find(table.concat(notices, ","), "sammel:hw_pg_msg_kultur_erfuellt", 1, true) ~= nil, "Meldung: erfuellt")

-- unter 2,5 Hektar: keine Praemie, keine Strafe
neu()
bisMonatImJahr(1)
PG.s.p3.cur, PG.s.p3.jahr = "BARLEY", HW.yearOf()
sch = Stub.pgAnnehmen(Stub.pgAngebot(P3, 3), 1)
start = HW.month()
Stub.pgFlaechen(1, { { ha = 2.4, history = { [start + 5] = { name = "BARLEY" } } } })
bisMonatImJahr(12)
T.eq(farm1().money, 100000, "unter 2,5 ha: keine Praemie"); T.ok(string.find(table.concat(notices, ","), "hw_pg_msg_kultur_verfehlt", 1, true) ~= nil, "Meldung nennt die Mindestflaeche")

-- Jahresdeckel Praemien 60.000: der Rest wird gekuerzt
neu()
bisMonatImJahr(1)
PG.s.p3.cur, PG.s.p3.jahr = "WHEAT", HW.yearOf()
sch = Stub.pgAnnehmen(Stub.pgAngebot(P3, 3), 1)
start = HW.month()
Stub.pgFlaechen(1, { { ha = 30, history = { [start + 5] = { name = "WHEAT" } } } })
HW.money.deckel[1] = { [HW.yearOf()] = { praemie = 45000 } }
bisMonatImJahr(12)
T.eq(farm1().money, 100000 + 15000, "Deckel 60.000 im Jahr: nur noch 15.000 gutgeschrieben")

-- ------------------------------------------------------------------ mit Leihmaschine: kommt erst im Erntemonat
neu(true)
bisMonatImJahr(1)
PG.s.p3.cur, PG.s.p3.jahr = "WHEAT", HW.yearOf()
HW.plan.set(1, "p3_maschine", "mit")
offer = Stub.pgAngebot(P3, 3)
T.eq(offer.props.leihId, "D2", "kleine Maschine fuer die Kultur")
sch = Stub.pgAnnehmen(offer, 1)
T.eq(sch.props.mit, "1", "mit Maschine"); T.eq(#sch.vehicles, 0, "bei Annahme steht noch keine Maschine da")
T.eq(lebende(), 0, "nichts auf dem Hof im Januar")
bisMonatImJahr(7)
T.eq(#sch.vehicles, 2, "im ersten Erntemonat (Juli) kommt die Maschine mit Vorsatz")
T.ok(string.find(table.concat(notices, ","), "sammel:hw_pg_msg_kultur_maschine", 1, true) ~= nil, "Meldung: Maschine ist da")
start = HW.month()
Stub.pgFlaechen(1, { { ha = 10, history = { [start + 1] = { name = "WHEAT" } } } })
bisMonatImJahr(12)
T.eq(farm1().money, 100000 + 6000, "mit Maschine 60 Prozent der Praemie (6.000)")
T.eq(#Stub.pgAktive(1), 1, "bis Januar bleibt die Maschine zum Kauf da")
-- Kaufoption nennt beide Preise
local info = FS25_RedTape.RTSchemes[P3]
local text = info.action.description(info, sch)
T.ok(text ~= nil and string.find(text, "kostet nichts", 1, true) ~= nil, "Auflage erfuellt, kleine Maschine: geschenkt: " .. tostring(text))
-- Januar: unter 50.000 Listenpreis -> geschenkt
local geld = farm1().money
Stub.nextMonth()
T.eq(#Stub.pgAktive(1), 0, "Programm zu")
T.eq(farm1().money, geld, "geschenkt: nichts gebucht")
T.eq(Stub.pg.bought ~= nil and Stub.pg.bought[1].propertyState or "", "OWNED", "Maschine gehoert dem Hof")
T.ok(string.find(table.concat(notices, ","), "sammel:hw_pg_msg_geschenkt", 1, true) ~= nil, "Meldung: geschenkt")
T.eq(#PG.hof(1).p8.kaeufe, 0, "Geschenk gibt keinen P8-Zuschuss")

-- grosse Maschine: zu 30 Prozent kaufen
neu()
bisMonatImJahr(1)
PG.s.p3.cur, PG.s.p3.jahr = "WHEAT", HW.yearOf()
HW.plan.set(1, "p3_maschine", "mit")
sch = Stub.pgAnnehmen(Stub.pgAngebot(P3, 3), 1)
bisMonatImJahr(7)
start = HW.month()
Stub.pgFlaechen(1, { { ha = 10, history = { [start + 1] = { name = "WHEAT" } } } })
bisMonatImJahr(12)
farm1().money = 500000
info = FS25_RedTape.RTSchemes[P3]
info.action.confirm(info, sch, 1)
Stub.pgFlush()
T.eq(farm1().money, 500000 - math.floor(390000 * 0.30 + 0.5), "Kauf zu 30 Prozent des Listenpreises (117.000)")
T.eq(#Stub.pgAktive(1), 0, "nach dem Kauf zu")

-- Auflage nicht erfuellt: normaler Testpreis
neu()
bisMonatImJahr(1)
PG.s.p3.cur, PG.s.p3.jahr = "WHEAT", HW.yearOf()
HW.plan.set(1, "p3_maschine", "mit")
sch = Stub.pgAnnehmen(Stub.pgAngebot(P3, 3), 1)
bisMonatImJahr(7)
Stub.pgFlaechen(1, { { ha = 1, history = {} } })
bisMonatImJahr(12)
farm1().money = 500000
info.action.confirm(info, sch, 1)
Stub.pgFlush()
T.eq(farm1().money, 500000 - PGR.kaufpreis(390000, 18), "Auflage verfehlt: normaler Testpreis (18 Prozent Rabatt)")

-- Mais braucht einen Maisvorsatz: ohne ihn kein Maschinenangebot, Teilnahme ohne Maschine
neu()
bisMonatImJahr(1)
PG.s.p3.cur, PG.s.p3.jahr = "MAIZE", HW.yearOf()
offer = Stub.pgAngebot(P3, 3)
T.eq(offer.props.maschine, "0", "Mais ohne Maisvorsatz in der Liste: keine Maschine")
HW.plan.set(1, "p3_maschine", "mit")
sch = Stub.pgAnnehmen(offer, 1)
T.eq(sch.props.mit, "0", "wird ohne Maschine angenommen")
-- Zuckerrueben: Roder aus der Liste
PG.s.p3.cur = "SUGARBEET"
offer = Stub.pgAngebot(P3, 4)
T.eq(offer.props.maschine, "1", "Ruebe: Roder vorhanden"); T.eq(offer.props.leihId, "R1", "Rexor")

-- veraltetes Angebot (Kultur hat gewechselt) und zweite Teilnahme
neu()
bisMonatImJahr(1)
PG.s.p3.cur, PG.s.p3.jahr = "WHEAT", HW.yearOf()
offer = Stub.pgAngebot(P3, 3)
PG.s.p3.cur = "BARLEY"
Stub.pgAnnehmen(offer, 1)
T.eq(#Stub.pgAktive(1), 0, "veraltetes Angebot wird abgelehnt")
PG.s.p3.cur = "WHEAT"
Stub.pgAnnehmen(Stub.pgAngebot(P3, 3), 1)
Stub.pgAnnehmen(Stub.pgAngebot(P3, 3), 1)
T.eq(#Stub.pgAktive(1), 1, "nur eine Teilnahme je Jahr")

-- Test (P1) und Kultur-Leihe zusammen: erlaubt (hoechstens 1 Test plus 1 Kultur-Leihe)
neu()
bisMonatImJahr(1)
PG.s.p3.cur, PG.s.p3.jahr = "WHEAT", HW.yearOf()
HW.plan.set(1, "p3_maschine", "mit")
HW.settings.set("P3", "maschineBeiAnnahme", 1)
Stub.pgAnnehmen(Stub.pgAngebot(P3, 3), 1)
Stub.pgAnnehmen(Stub.pgAngebot(1104, 3), 1)
T.eq(#Stub.pgAktive(1), 2, "ein Test plus eine Kultur-Leihe gleichzeitig")
T.eq(lebende(), 4, "beide Maschinen mit Vorsatz stehen da (Rueckfall: Maschine bei Annahme)")
