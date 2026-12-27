-- 1.7.0: Aufgabe mit Leihgeraet erst ab 1.500 Praemie, Kultur ohne Flaeche grau, Zeilen fuer "Heute"
local P2 = 1140
local LISTE, SHOP = {}, {}
for i, k in ipairs({ "schlepper", "boden", "saat", "gruenland" }) do
    LISTE[#LISTE + 1] = { id = "L" .. i, kategorie = k, stufen = "DCBA", datei = "g/" .. k .. ".xml", mod = "FS25_testmod", marke = "M", name = k, preis = 40000 }
    SHOP[#SHOP + 1] = "mods/FS25_testmod/g/" .. k .. ".xml"
end
local function neu(ha)
    reloadMod{ pg = true, afterCore = Stub.pgAfterCore }
    Stub.pgListe(LISTE); Stub.pgShop(SHOP)
    g_missionManager = { missions = {} }
    Stub.pgFlaechen(1, { { ha = ha } })
    Stub.start()
    PG.rnd = function() return 1 end
    for t = 1, 4 do g_currentMission.RedTape.SchemeSystem.availableSchemes[t] = {} end
end
local function karte(id) for _, k in ipairs(PG.karten(1)) do if k.id == id then return k end end end
local function angebot() return Stub.pgAngebot(PG.byProg.p2_saat.id, 3) end

neu(2)
local o = angebot()
T.eq(o.props.ab, "1500", "neues Angebot traegt die Grenze")
T.ok(PG.istFrei(1, o), "kleiner Hof: freies Testen")
local k = karte(o.id)
T.eq(k.sorte, "testen", "Karte: Testen statt Aufgabe")
local sch = Stub.pgAnnehmen(o, 1)
T.eq(sch.props.frei, "1", "angenommen als Test")
T.eq(sch.props.ziel, nil, "ohne Ziel")
T.ok(not PG.istAufgabe(sch), "keine Aufgabe")
T.eq(PG.aktive(1)[1].prog.art, "test", "zaehlt als Test")

neu(12)
o = angebot()
T.ok(not PG.istFrei(1, o), "grosser Hof: Aufgabe")
sch = Stub.pgAnnehmen(o, 1)
T.ok(PG.istAufgabe(sch), "Aufgabe mit Praemie")
T.eq(PG.aktive(1)[1].prog.art, "auflage", "bleibt Aufgabe")

neu(2)
o = angebot()
o.props.ab = nil          -- vor 1.7.0 angeboten
sch = Stub.pgAnnehmen(o, 1)
T.ok(PG.istAufgabe(sch), "altes Angebot bleibt eine Aufgabe")

-- ------------------------------------------------------------------ Leihgeraet wird abgeholt: Muss sein
local function muss()
    for _, r in ipairs(PG.heuteZeilen(1)) do if r.block == "muss" then return r end end
end
neu(2)
sch = Stub.pgAnnehmen(angebot(), 1)
sch.props.endMonth = tostring(HW.month() + 3)
T.eq(muss(), nil, "noch Zeit: nicht in Muss sein")
sch.props.endMonth = tostring(HW.month() + 1)
T.ok(muss() ~= nil and muss().text.key == "hw_pg_heute_abholung", "letzter Monat: Muss sein")

-- ------------------------------------------------------------------ Kultur ohne genug Flaeche
neu(1)
PG.s.p3.jahr, PG.s.p3.cur, PG.s.p3.gemeldet = HW.yearOf(), "WHEAT", HW.yearOf()
local kultur = Stub.pgAngebot(PG.byProg.p3_kultur.id, 3)
local g = PG.angebotGrund(1, PG.byProg.p3_kultur, kultur)
T.ok(type(g) == "table" and g.key == "hw_pgs_grund_flaeche", "Grund: Flaeche")
T.eq(g[1], 2.5, "noetig"); T.eq(g[2], 1, "vorhanden")
k = karte(kultur.id)
T.eq(k.status, "gesperrt", "graue Karte"); T.eq(#k.knoepfe, 0, "ohne Annehmen")
local ok, key, a, b = PG.annehmen(1, kultur.id)
T.ok(not ok, "auch der Server nimmt nicht an"); T.eq(key, "hw_pgs_grund_flaeche", "Grund"); T.eq(a, 2.5, "Wert 1"); T.eq(b, 1, "Wert 2")
