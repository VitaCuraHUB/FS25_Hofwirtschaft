-- Dorfbrett: die Grundregeln aus Konzept 3.1 bis 3.5
local P, BR
local function setup(o)
    o = o or {}
    if g_currentMission ~= nil then g_currentMission.hofMenu, g_currentMission.hofPost, g_currentMission.hofBuchLiefert = nil, nil, nil end
    reloadMod{ dedicated = true }
    BR = HW.brett
    BR.WERTE.besonders = o.besonders == true
    if o.welt ~= false then
        Stub.feld(1, "WHEAT", "Katie")
        Stub.silo(1, { WHEAT = 90000, BOARDS = 90000, WOOL = 90000, GOATMILK = 90000, EGG = 90000 })
        Stub.stall(1, { tiere = 40, ware = "GOATMILK", futter = 8000 })
        Stub.stall(1, { tiere = 20, ware = "WOOL", futter = 8000 })
        Stub.vehicle(1, "a.xml", 1000)
        Stub.betrieb(1, { { rein = { "EGG" }, raus = { "CHEESE" } } })   -- ein neues Rezept fuer den gemeinsamen Platz
        Stub.station("Markt A", { WHEAT = 0.5, BOARDS = 1, WOOL = 1, GOATMILK = 1, EGG = 1 })
        Stub.station("Markt B", { WHEAT = 0.9, BOARDS = 2, WOOL = 2, GOATMILK = 2, EGG = 2 })
    end
    Stub.start()
    Stub.newConnection(1)
    Stub.update(10000)
end
local function farm(id) return g_farmManager:getFarmById(id or 1) end
local function st() return BR.hof(1) end
local function note(art)
    for _, z in ipairs(st().zettel) do if art == nil or z.teile[1].art == art then return z end end
end
local function notiz(z) st().zettel = { z } return z end
local function liefer(o)
    o = o or {}
    local monat = HW.month()
    local z = { id = o.id or ("X-" .. monat), kid = "F02", revier = "feld", wer = "lagerhaus", monat = monat,
        wert = o.wert or 2000, teile = { { art = "liefer", ware = "WHEAT", ziel = o.ziel or 1000, stand = 0,
            station = Stub.welt.stationen[1].id, sname = "Markt A" } } }
    return z
end
local function verkaufe(l, station) return (station or Stub.welt.stationen[1]):sellFillType(1, l, Stub.idx("WHEAT")) end

-- ------------------------------------------------------------------ Aufhaengen
setup()
T.eq(#st().zettel, 3, "drei Zettel")
local reviere = {}
for _, z in ipairs(st().zettel) do reviere[z.revier] = (reviere[z.revier] or 0) + 1 end
T.ok(reviere.feld == 1 and reviere.tiere == 1 and reviere.beide == 1, "je einer fuer Feld, Tiere, Beide")
T.eq(#(BR.hof(2).zettel), 0, "Hof ohne Spieler: kein Brett")
local ids = {}
for i, z in ipairs(st().zettel) do ids[i] = z.id end
for _, z in ipairs(st().zettel) do
    T.ok(z.wert >= 1500 and z.wert <= 3000, "Wert kleiner Hof: " .. z.wert)
    for _, t in ipairs(z.teile) do
        if t.station ~= nil then T.eq(t.station, Stub.welt.stationen[1].id, "nie die Stelle mit dem besten Preis") end
    end
end
BR.pruefen(); BR.pruefen()
T.eq(#st().zettel, 3, "im selben Monat nichts Neues")

-- fest aus Hof und Monat
setup()
for i, z in ipairs(st().zettel) do T.eq(z.id, ids[i], "Neuladen aendert die Auswahl nicht") end

-- leerer Hof
setup{ welt = false }
T.eq(#st().zettel, 0, "ohne Feld, Stall, Betrieb: kein Zettel")
T.ok(st().leer == true, "Hinweis statt Zettel")

-- ------------------------------------------------------------------ Werte
setup()
T.eq(BR.wert(10, 1), 1500, "Minimum")
T.eq(BR.wert(30, 1), 3000, "Maximum")
T.eq(BR.wert(20, 1.6), 3800, "Hoffaktor")
T.eq(BR.wert(20, 1), 2400, "120 Euro je Minute")
T.near(BR.faktor(0), 1, 0.001, "Faktor unten")
T.near(BR.faktor(270000), 1.5, 0.001, "Wurzel")
T.near(BR.faktor(9e9), 1.6, 0.001, "Faktor oben")
T.eq(BR.deckel(30000), 15000, "Deckel mindestens")
T.eq(BR.deckel(29999), 5000, "kleiner Hof")
T.eq(BR.deckel(100000), 30000, "Deckel 30 Prozent")
T.eq(BR.deckel(9e9), 100000, "Deckel hoechstens")

-- ------------------------------------------------------------------ Annehmen, zaehlen, zahlen
setup()
local z = notiz(liefer())
verkaufe(500)
T.eq(z.teile[1].stand, 0, "ohne Mach ich zaehlt nichts")
T.ok(BR.annehmen(1, z.id), "angenommen")
verkaufe(400)
T.eq(z.teile[1].stand, 400, "zaehlt ab Annahme")
verkaufe(100, Stub.welt.stationen[2])
T.eq(z.teile[1].stand, 400, "andere Stelle zaehlt nicht")
T.eq(Stub.welt.stationen[1].verkauft, 900, "der Verkauf selbst laeuft weiter")
local geld = farm().money
verkaufe(700)
T.eq(z.teile[1].stand, 1000, "nie mehr als das Ziel")
T.ok(z.fertig, "geschafft")
T.eq(farm().money, geld, "bei Erfuellung noch kein Geld")
Stub.nextMonth()
Stub.update(10000)
T.eq(farm().money, geld + 2000, "Dankeschoen am Morgen")
T.eq(st().chronik[1].wert, 2000, "Eintrag in der Chronik")
BR.pruefen(); BR.monatHof(1); Stub.update(10000)
T.eq(farm().money, geld + 2000, "genau einmal")
local b = farm().booked[#farm().booked]
T.eq(b.stat, "hwDorfbrett", "eigene Geldart")
T.ok(HW.money.ownStats.hwDorfbrett, "zaehlt nicht zum Einnahmenziel")

-- verpasst kostet nichts, unangenommene verschwinden
setup()
geld = farm().money
z = notiz(liefer())
Stub.nextMonth(); Stub.update(10000)
T.ok(BR.zettel(1, z.id) == nil, "nicht angenommen: weg am Monatswechsel")
z = notiz(liefer())
BR.annehmen(1, z.id)
Stub.nextMonth(); Stub.update(10000)
T.ok(BR.zettel(1, z.id) ~= nil, "angenommen: haengt bis Ende des Folgemonats")
Stub.nextMonth(); Stub.update(10000)
T.ok(BR.zettel(1, z.id) == nil, "danach abgehaengt")
T.eq(farm().money, geld, "verpasst kostet nichts und bringt nichts")

-- ------------------------------------------------------------------ zwei je Monat, drei offen, Doch nicht
setup()
st().zettel = {}
for i = 1, 3 do st().zettel[i] = liefer{ id = "A" .. i } end
T.ok(BR.annehmen(1, "A1") and BR.annehmen(1, "A2"), "zwei")
T.ok(not BR.annehmen(1, "A3"), "kein dritter im selben Monat")
T.ok(BR.abgeben(1, "A2"), "Doch nicht")
T.ok(BR.annehmen(1, "A3"), "ohne Fortschritt wird der Platz frei")
verkaufe(100)
T.ok(BR.abgeben(1, "A1"), "auch mit Fortschritt abgebbar")
T.ok(BR.zettel(1, "A1") == nil, "dann ist der Zettel weg")
T.ok(not BR.annehmen(1, "A2"), "und der Platz bleibt belegt")
-- hoechstens drei gleichzeitig offen
Stub.nextMonth(); Stub.update(10000)
st().zettel = { liefer{ id = "B1" }, liefer{ id = "B2" } }
for i = 1, 2 do st().zettel[#st().zettel + 1] = liefer{ id = "C" .. i } end
st().zettel[3].an, st().zettel[3].angenommenIm, st().zettel[4].an, st().zettel[4].angenommenIm = true, HW.month(), true, HW.month()
T.ok(BR.annehmen(1, "B1"), "dritter offener")
T.ok(not BR.annehmen(1, "B2"), "kein vierter offener")

-- ------------------------------------------------------------------ Klicks pruefen
setup()
z = notiz(liefer{ id = "K1" })
local fremd = Stub.newConnection(2)
T.ok(not BR.aktion(1, "annehmen", { "K1" }, fremd), "fremder Hof wird abgelehnt")
T.ok(not z.an, "nichts angenommen")
T.ok(not BR.aktion(0, "annehmen", { "K1" }, nil), "Zuschauer")
local eigen = Stub.newConnection(1)
eigen.uid = "Anna"
T.ok(BR.aktion(1, "annehmen", { "K1" }, eigen), "eigener Hof")
T.eq(z.macher, "Anna", "wer es macht")
T.ok(not BR.aktion(1, "annehmen", { "gibtsnicht" }, eigen), "veralteter Klick")

-- ------------------------------------------------------------------ Schutzregeln
-- Bestellung geht vor
setup()
z = notiz(liefer())
BR.annehmen(1, z.id)
g_currentMission.hofBuchLiefert = function() return true end
verkaufe(400)
T.eq(z.teile[1].stand, 0, "Lieferung fuer eine Bestellung zaehlt nicht")
g_currentMission.hofBuchLiefert = nil
-- zugekaufte Ware zaehlt nicht
BR.zugekauft(1, "WHEAT", 300)
verkaufe(400)
T.eq(z.teile[1].stand, 100, "nur verkauft minus zugekauft")
-- eine Ladung zaehlt nur einmal
setup()
st().zettel = { liefer{ id = "D1", ziel = 300 }, liefer{ id = "D2", ziel = 300 } }
BR.annehmen(1, "D1"); BR.annehmen(1, "D2")
verkaufe(400)
T.eq(st().zettel[1].teile[1].stand, 300, "erster Zettel")
T.eq(st().zettel[2].teile[1].stand, 100, "der Rest, nicht alles noch einmal")

-- ------------------------------------------------------------------ Jahresdeckel
setup()
st().zahlungen[HW.month()] = 14000          -- 70 % von 20000
T.eq(BR.plaetze(1), 1, "Bremse: nur noch einer")
st().zahlungen[HW.month()] = 20000
T.ok(BR.kasseLeer(1), "Dorfkasse leer")
z = notiz(liefer())
BR.annehmen(1, z.id)
geld = farm().money
verkaufe(1000)
Stub.nextMonth(); Stub.update(10000)
T.eq(farm().money, geld, "ueber dem Deckel nur Chronik")
T.eq(st().chronik[1].wert, 0, "Ehreneintrag")
st().zahlungen = { [HW.month() - 12] = 50000 }
T.ok(not BR.kasseLeer(1), "gleitend: nach zwoelf Monaten wieder frei")

-- ------------------------------------------------------------------ Speichern und Laden
setup()
z = notiz(liefer())
BR.annehmen(1, z.id)
verkaufe(600)
local xml = { }
local gesetzt = {}
local altSet, altGet = setXMLString, getXMLString
setXMLString = function(_, k, v) gesetzt[k] = v end
getXMLString = function(_, k) return gesetzt[k] end
BR.save(xml, "hofwirtschaft.brett")
BR.s = { farms = {} }
BR.load(xml, "hofwirtschaft.brett")
T.eq(st().zettel[1].teile[1].stand, 600, "Stand ueberlebt den Neustart")
T.ok(st().zettel[1].an and st().monat == HW.month(), "Annahme und Monat gespeichert")
gesetzt = { ["hofwirtschaft.brett#daten"] = "kaputt" }
BR.load(xml, "hofwirtschaft.brett")
T.ok(next(BR.s.farms) == nil, "kaputter Abschnitt sperrt nicht, faengt neu an")
setXMLString, getXMLString = altSet, altGet

-- Neustart nach der Zahlung: der Merker verhindert die zweite
setup()
z = notiz(liefer())
BR.annehmen(1, z.id)
verkaufe(1000)
geld = farm().money
z.bezahlt = true
Stub.nextMonth(); Stub.update(10000)
T.eq(farm().money, geld, "schon bezahlt heisst bezahlt")

-- ------------------------------------------------------------------ Schalter
setup()
z = notiz(liefer())
HW.settings.on.Z1 = false
T.ok(not BR.annehmen(1, z.id), "Dorfbrett aus")
T.eq(#BR.zeilen(1), 0, "keine Zeilen")
