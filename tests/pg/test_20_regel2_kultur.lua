-- Regeln "2": Kultur des Jahres mit Maschine - kommt erst zur Ernte, 30 Prozent nur bei genug Anbau, kein Geschenk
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

reloadMod{ pg = true, afterCore = Stub.pgAfterCore }
Stub.pgListe(liste(true)); Stub.pgShop(SHOP); Stub.pgFruechte(FRUECHTE)
Stub.start()
PG.rnd = function() return 1 end
PG.s.p3.jahr, PG.s.p3.cur, PG.s.p3.gemeldet = HW.yearOf(), "WHEAT", HW.yearOf()
local offer = Stub.pgAngebot(P3, 3)
T.eq(offer.props.regel, "2", "Marke"); T.eq(offer.props.rabatt, "15", "15 Prozent"); T.eq(offer.props.rabattGut, "30", "30 Prozent")
T.ok(offer.props.geraet1 ~= nil and offer.props.geraet2 ~= nil and offer.props.vehicleToSpawn1 == nil, "Geraete im Angebot, ohne Lieferung")
T.eq(#PG.geraete(offer), 2, "Drescher und Schneidwerk")
local lp = tonumber(offer.props.listenpreis)
offer.props.mit = "1"
local prog = PG.byProg.p3_kultur
PG.kulturFlaeche = function() return 0 end
T.eq(PG.preisJetzt(offer, prog, nil), PGR.kaufpreis(lp, 15), "zu wenig angebaut: 15 Prozent")
PG.kulturFlaeche = function() return 10 end
T.eq(PG.preisJetzt(offer, prog, nil), PGR.kaufpreis(lp, 30), "genug angebaut: 30 Prozent")
T.eq(PG.preisJetzt(offer, prog, { ausgewertet = true, erfuellt = false }), PGR.kaufpreis(lp, 15), "Auswertung zaehlt")
local _, geschenk = PG.preisJetzt(offer, prog, { ausgewertet = true, erfuellt = true })
T.ok(not geschenk and lp < 50000, "kein Geschenk, auch bei kleiner Maschine")
