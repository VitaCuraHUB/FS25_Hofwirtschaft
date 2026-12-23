-- Modul 2 (pg): Leihliste aus dem Haendlerbestand (kein leihliste.xml), je Frucht das passende Erntegeraet,
-- Paket ohne passende Maschine, Betriebsrolle
local function g(o) return o end
local P = "data/vehicles/"
local PAKET_A = {
    g{ kat = { "TRACTORSM" }, preis = 120000, name = "Arion 600", marke = 1, ps = 150, pfad = P .. "arion.xml" },
    g{ kat = { "TRACTORSL" }, preis = 250000, name = "Xerion 4500", marke = 1, ps = 450, pfad = P .. "xerion.xml" },
    g{ kat = { "TRACTORSL" }, preis = 255000, name = "Xerion 4500", marke = 1, ps = 450, pfad = "mods/FS25_xer/x.xml", mod = "FS25_xer" },
    g{ kat = { "TRACTORSS" }, preis = 40000, name = "Kleiner", marke = 2, ps = 70, pfad = P .. "klein.xml" },
    g{ kat = { "TRACTORSS" }, preis = 30000, name = "Versteckt", marke = 2, ps = 70, pfad = P .. "weg.xml", versteckt = true },
    g{ kat = { "HARVESTERS" }, preis = 329000, name = "Trion 750", marke = 1, ps = 450, pfad = P .. "trion.xml",
        combos = { { xmlFilename = P .. "c1.xml" }, { xmlFilename = P .. "m1.xml" }, { xmlFilename = P .. "sf.xml" } } },
    g{ kat = { "CUTTERS" }, preis = 61000, name = "Vario 900", marke = 1, pfad = P .. "c1.xml", fruechte = "WHEAT BARLEY OAT CANOLA SOYBEAN" },
    g{ kat = { "CORNHEADERS" }, preis = 40000, name = "Conspeed 8", marke = 1, pfad = P .. "m1.xml", fruechte = "MAIZE" },
    g{ kat = { "CUTTERS" }, preis = 45000, name = "Sunspeed", marke = 1, pfad = P .. "sf.xml", fruechte = "SUNFLOWER" },
    g{ kat = { "HARVESTERS" }, preis = 700000, name = "Anhaenge-Drescher", marke = 2, pfad = "mods/FS25_pull/p.xml", mod = "FS25_pull" },
    g{ kat = { "PLOWS" }, preis = 25000, name = "Juwel", marke = 3, pfad = P .. "juwel.xml" },
    g{ kat = { "TRACTORSM" }, preis = 0, name = "Ohne Preis", marke = 2, ps = 100, pfad = "mods/FS25_np/np.xml", mod = "FS25_np" },
}

local function neu(paket)
    reloadMod{ pg = true, afterCore = Stub.pgAfterCore }
    Stub.pgHaendler(paket)
    Stub.pgFruechte({ "WHEAT", "BARLEY", "MAIZE", "SUNFLOWER", "SUGARBEET", "SORGHUM" })
    Stub.start()
    PG.rnd = function(n) return 1 end
end
local function nach(name)
    for _, e in ipairs(PGL.eintraege) do if e.name == name then return e end end
end

neu(PAKET_A)
T.eq(#PGL.eintraege, 5, "Paket A: 5 Eintraege (3 Schlepper, 1 Drescher, 1 Pflug): " .. #PGL.eintraege)
T.eq(PGL.anzahl({ "schlepper" }), 3, "3 Schlepper, Doppelter aus der Mod raus")
T.eq(PGL.bericht.doppelt, 1, "ein Doppelter"); T.eq(PGL.bericht.ohnePreis, 1, "einer ohne Preis"); T.eq(PGL.bericht.keinMotor, 1, "einer ohne Motor")
local dr = nach("Trion 750")
T.ok(dr ~= nil and #dr.partner == 3, "Drescher mit drei Vorsaetzen (Getreide, Mais, Sonnenblume)")
T.eq(dr.pfad, P .. "trion.xml", "Shop-Pfad")
T.eq(dr.gesamt, 329000 + 61000, "Gesamtpreis mit Standard-Schneidwerk")
for _, s in ipairs({ "A", "B", "C", "D" }) do T.ok(PGL.anzahl({ "drescher" }, s) == 1, "einziger Drescher ist in Stufe " .. s .. " waehlbar") end

-- je Frucht das passende Geraet
local function vorsatz(frucht) local p = PGL.partner(dr, frucht); return p and p.name end
T.eq(vorsatz("WHEAT"), "Vario 900", "Weizen: Getreideschneidwerk")
T.eq(vorsatz("MAIZE"), "Conspeed 8", "Mais: Pflueckvorsatz")
T.eq(vorsatz("SUNFLOWER"), "Sunspeed", "Sonnenblume: eigener Vorsatz")
T.eq(vorsatz("SUGARBEET"), nil, "Rueben: gar keiner")
T.eq(PGL.preis(dr, "MAIZE"), 369000, "Preis mit dem Maisvorsatz")

-- Kultur des Jahres: Maschine nur, wenn das Geraet die Frucht schafft
local P3 = HWIds.get("PG_P3_KULTURPRAEMIE")
local function kultur(name)
    PG.s.p3.cur, PG.s.p3.jahr = name, HW.yearOf()
    return Stub.pgAngebot(P3, 3)
end
local o = kultur("SUNFLOWER")
T.eq(o.props.maschine, "1", "Sonnenblume: Maschine"); T.ok(string.find(o.props.titel, "Trion", 1, true) ~= nil, "der Drescher")
HW.plan.set(1, "p3_maschine", "mit")
local sch = Stub.pgAnnehmen(o, 1)
T.eq(sch.props.vehicleToSpawn2, P .. "sf.xml", "gestellt wird der Sonnenblumen-Vorsatz")
T.eq(kultur("SORGHUM").props.maschine, "0", "Hirse: kein Vorsatz kann sie -> ohne Maschine")
T.eq(kultur("SUGARBEET").props.maschine, "0", "Rueben ohne Roder im Paket -> ohne Maschine")

-- Paket ohne passende Maschine: Programm der Kategorie wird nie angeboten, ein altes Angebot bricht sauber ab
local PAKET_B = {
    g{ kat = { "TRACTORSM" }, preis = 80000, name = "Mod-Trecker", marke = 3, ps = 120, pfad = "mods/FS25_b1/t.xml", mod = "FS25_b1" },
    g{ kat = { "BEETHARVESTERS" }, preis = 600000, name = "Rexor", marke = 3, ps = 400, pfad = "mods/FS25_b2/r.xml", mod = "FS25_b2", fruechte = "SUGARBEET" },
}
neu(PAKET_B)
T.eq(FS25_RedTape.RTSchemes[HWIds.get("PG_P1_TEST_04")].selectionProbability, 0, "kein Drescher im Paket -> Drescherwoche nie")
T.eq(FS25_RedTape.RTSchemes[HWIds.get("PG_P1_TEST_05")].selectionProbability, 1, "Roder da -> Hackfrucht-Hilfe")
local rr = nach("Rexor")
T.eq(rr.mod, "FS25_b2", "Modname"); T.eq(rr.datei, "r.xml", "Pfad in der Mod")
for _, s in ipairs({ "A", "B", "C", "D" }) do T.ok(PGL.anzahl({ "ruebenroder" }, s) == 1, "einziger Roder in Stufe " .. s) end
T.ok(PGL.kannFrucht(rr, "SUGARBEET"), "Roder kann Rueben"); T.ok(not PGL.kannFrucht(rr, "POTATO"), "keine Kartoffeln")
local o2 = kultur("SUGARBEET")
T.eq(o2.props.maschine, "1", "Rueben mit dem Roder aus dem Paket")
T.eq(kultur("WHEAT").props.maschine, "0", "Weizen ohne Drescher: ohne Maschine")
local alt = Stub.pgAngebot(HWIds.get("PG_P1_TEST_01"), 3)
alt.props.leihId = "L30c844f3"                                              -- Eintrag aus der alten Datei-Liste
sch = Stub.pgAnnehmen(alt, 1)
T.eq(#Stub.pgAktive(1), 0, "unbekannter Eintrag: sauberer Abbruch"); T.eq(#sch.vehicles, 0, "nichts gestellt")

-- offene Angebote mit unbekanntem Eintrag werden beim Start neu gefuellt
local offen = Stub.pgAngebot(HWIds.get("PG_P1_TEST_01"), 1)      -- Stufe A: die Attrappe fuehrt nur diese Liste
offen.props.leihId, offen.props.titel, offen.props.expiryMonth = "L00000000", "Alt", "99"
T.eq(PG.angeboteAuffrischen(), 1, "ein Angebot aufgefrischt")
T.ok(PGL.byId[offen.props.leihId] ~= nil, "jetzt ein Geraet aus dem Haendler"); T.eq(offen.props.titel, "Grimme Mod-Trecker", "Titel neu")
T.eq(offen.props.expiryMonth, "99", "Ablauf bleibt")

-- gleiche IDs ueber einen Neustart
neu(PAKET_A); local id1 = nach("Trion 750").id
neu(PAKET_A); T.eq(nach("Trion 750").id, id1, "Eintrags-ID bleibt ueber Neustarts gleich")

-- Betriebsrolle (ServerRules) gilt auch fuer Leihmaschinen
neu(PAKET_A)
HW.vehicles.rulesAllow = function() return false end
sch = Stub.pgAnnehmen(Stub.pgAngebot(HWIds.get("PG_P1_TEST_01"), 3), 1)
T.eq(#Stub.pgAktive(1), 0, "Rolle verbietet die Maschine -> Abbruch"); T.eq(#sch.vehicles, 0, "nichts gestellt")
