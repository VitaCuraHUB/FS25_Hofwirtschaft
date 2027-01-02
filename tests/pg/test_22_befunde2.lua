reloadMod{ pg = true }
-- Zweite Durchsicht der Seite "Foerderung": echte Angebote und Leihen (keine erfundenen Props)
local FRUECHTE = { "WHEAT", "BARLEY", "MAIZE", "SUGARBEET", "GRASS", "OILSEEDRADISH" }
local P1, P2, P3, P9, DIESEL = 1101, 1140, 1160, HWIds.get("PG_P9_TIERWOHL"), HWIds.get("PG_P11_AGRARDIESEL")
local P2_SAAT = 1173
local LISTE = { { id = "D1", kategorie = "drescher", stufen = "DCBA", datei = "vehicles/a/dr.xml", mod = "FS25_testmod", marke = "CLAAS", name = "Trion",
    preis = 329000, selbstfahrer = true, partner = { { mod = "FS25_testmod", datei = "vehicles/a/cutter.xml", name = "Schneidwerk", preis = 61000, fuer = "getreide" } } } }
local SHOP = { "mods/FS25_testmod/vehicles/a/dr.xml", "mods/FS25_testmod/vehicles/a/cutter.xml" }
for i, k in ipairs({ "schlepper", "boden", "saat", "gruenland" }) do
    LISTE[#LISTE + 1] = { id = "L" .. i, kategorie = k, stufen = "DCBA", datei = "g/" .. k .. ".xml", mod = "FS25_testmod", marke = "M", name = k, preis = 40000 }
    SHOP[#SHOP + 1] = "mods/FS25_testmod/g/" .. k .. ".xml"
end
local notices = {}
local function farm1() return g_farmManager:getFarmById(1) end
local function neu()
    Stub.pg.spawnScheitert, Stub.pg.keinPlatz = nil, nil
    reloadMod{ pg = true, afterCore = Stub.pgAfterCore }
    Stub.pgListe(LISTE); Stub.pgShop(SHOP); Stub.pgFruechte(FRUECHTE)
    MathUtil = { areaToHa = function(px, sqm) return px * sqm / 10000 end }
    g_currentMission.getFruitPixelsToSqm = function() return 1 end
    g_missionManager = { missions = {} }
    Stub.pgFlaechen(1, { { ha = 5 }, { ha = 5 } })
    for _, l in ipairs(g_farmlandManager.farmlands) do l.field = { getAreaHa = function() return 5 end } end
    Stub.start()
    PG.rnd = function() return 1 end
    notices = {}
    local orig = HW.notify
    HW.notify = function(f, s, key, ...) notices[#notices + 1] = key; return orig(f, s, key, ...) end
    HW.vehicles.remove = function(x) x.deleted = true; return true end
    PG.s.p3.jahr, PG.s.p3.cur, PG.s.p3.gemeldet = HW.yearOf(), "WHEAT", HW.yearOf()
    PG.kulturFlaeche = function() return 0 end
    PGR.flaecheMitFrucht = function() return 10 end
end
local function gemeldet(key) local n = 0; for _, m in ipairs(notices) do if m == key then n = n + 1 end end return n end
local function text(z) return HW.menu.cell(z) end
local function hat(z, teil) return string.find(text(z), teil, 1, true) ~= nil end
local function karte(id) return PG.karte(1, id) end
local function knopf(k, aktion) for _, kn in ipairs(k.knoepfe) do if kn.aktion == aktion then return kn end end end
local function monat() Stub.nextMonth(1); Stub.pgFlush() end
local function annehmen(index) return Stub.pgAnnehmen(Stub.pgAngebot(index, 3), 1) end
local function angebot(index)
    return Stub.pgAngebot(index, 1)       -- die Attrappe fuehrt offene Angebote nur in Stufe 1
end
local function kultur(wahl)
    HW.plan.get = function() return wahl end
    local offer = angebot(P3)
    return offer
end
local function geliefert()
    neu()
    while HW.monthOfYear() ~= 7 do monat() end
    PG.s.p3.jahr, PG.s.p3.cur, PG.s.p3.gemeldet = HW.yearOf(), "WHEAT", HW.yearOf()
    local sch = Stub.pgAnnehmen(kultur("mit"), 1)
    PG.kulturMaschinenStellen("hinweis")
    T.eq(#sch.vehicles, 2, "Drescher steht da")
    farm1().money = 1000000
    return sch
end
local function gesund(k)
    for _, feld in ipairs({ "titel", "bekommst", "tust", "bis", "ende" }) do
        local t = text(k[feld])
        T.ok(t ~= "" and not string.find(t, "hw_", 1, true) and not string.find(t, "%s", 1, true), k.id .. " " .. feld .. ": " .. t)
    end
    for _, kn in ipairs(k.knoepfe) do
        local t = text(kn.frage)
        T.ok(not string.find(t, "hw_", 1, true) and not string.find(t, "%s", 1, true), "Frage: " .. t)
    end
end

-- ------------------------------------------------------------------ Angebot einer Aufgabe: Ziel und Praemie vom Hof
neu()
local offer = angebot(P2)
T.ok(offer.props.ziel == nil and offer.props.stunden == nil, "echtes Angebot: weder Ziel noch Stunden")
local k = karte(offer.id)
T.ok(hat(k.tust, "4 ha") and not hat(k.tust, "Stunden"), "Ziel des Hofs: " .. text(k.tust))
T.ok(hat(k.ende, "2000"), "Praemie genannt: " .. text(k.ende))
T.ok(hat(knopf(k, "annehmen").frage, "4 ha"), "Rueckfrage nennt das Ziel: " .. text(knopf(k, "annehmen").frage))
gesund(k)

-- ------------------------------------------------------------------ laufende Aufgabe: Praemie auf Karte und in der Kauf-Frage
local auf = Stub.pgAnnehmen(offer, 1)
T.eq(tonumber(auf.props.ziel), 4, "Ziel wie angeboten")
k = karte(auf.id)
T.ok(hat(k.ende, "2000") and hat(k.ende, "28000") and hat(k.ende, "34000"), "Preis jetzt, Praemie, Preis danach: " .. text(k.ende))
local f = knopf(k, "kaufen").frage
T.ok(hat(f, "34000") and hat(f, "28000") and hat(f, "2000"), "Kauf-Frage warnt: " .. text(f))
gesund(k)
PG.s.run[auf.id].ha = { processPlowArea = 5 }
k = karte(auf.id)
T.ok(hat(k.ende, "2000") and hat(k.ende, "28000"), "geschafft: " .. text(k.ende))
T.ok(not hat(knopf(k, "kaufen").frage, "verzichtet"), "keine Warnung mehr")

-- ------------------------------------------------------------------ Kultur mit Maschine: Balken, Praemie, Fragen
local sch = geliefert()
k = karte(sch.id)
T.eq(k.balken.soll, 2.5, "Balken bis 2,5 ha"); T.eq(k.balken.ist, 0, "noch nichts angebaut")
T.ok(hat(k.tust, "2,5 ha") and not hat(k.tust, "Nichts"), text(k.tust))
T.ok(hat(k.bekommst, "ha") and hat(k.bekommst, "600"), "Praemie je ha: " .. text(k.bekommst))
T.ok(hat(k.titel, "Kultur des Jahres"), "Titel: " .. text(k.titel))
T.ok(hat(knopf(k, "zurueckgeben").frage, "Prämie bleibt"), text(knopf(k, "zurueckgeben").frage))
local frage = knopf(k, "kaufen").frage
T.ok(hat(frage, "2,5 ha") and hat(frage, "Prämie bleibt"), "vor 2,5 ha: guenstiger spaeter, Praemie bleibt: " .. text(frage))
gesund(k)
PG.kulturFlaeche = function() return 10 end
k = karte(sch.id)
T.eq(k.status, "geschafft", "geschafft"); T.ok(hat(k.ende, "6000"), "Praemie fuer 10 ha: " .. text(k.ende))
T.ok(hat(knopf(k, "kaufen").frage, "Prämie bleibt"), "Kauf-Frage"); gesund(k)
while HW.monthOfYear() ~= 12 do monat() end
k = karte(sch.id)
T.ok(hat(k.ende, "gezahlt") and hat(k.ende, "6000"), "nach der Auswertung: " .. text(k.ende)); gesund(k)

-- ------------------------------------------------------------------ Kultur ohne Geraet: nach der Auswertung
sch = geliefert()
PG.kulturFlaeche = function() return 10 end
T.ok(PG.zurueckgeben(1, sch.id), "Maschine zurueck"); Stub.pgFlush()
k = karte(sch.id)
T.eq(k.bilder, nil, "keine Bilder der zurueckgegebenen Maschine"); T.eq(k.bild, nil, "kein Bild")
T.eq(knopf(k, "beenden").titel, "hw_pgs_btn_beenden", "Beenden")
T.eq(knopf(k, "beenden").recht, nil, "ohne Geraet kein Kaufrecht")
T.ok(hat(k.ende, "6000"), "Stand der Praemie: " .. text(k.ende)); gesund(k)
while HW.monthOfYear() ~= 12 do monat() end
k = karte(sch.id)
T.ok(hat(k.ende, "Ausgezahlt") and hat(k.ende, "6000"), text(k.ende)); T.eq(#k.knoepfe, 0, "kein Knopf mehr")
T.eq(k.status, "gezahlt", "Status")
T.ok(not PG.beendenPerKnopf(1, sch.id), "auch der Server lehnt ab")
neu()
offer = kultur("ohne")
k = karte(offer.id)
T.eq(k.bilder, nil, "Angebot ohne Maschine: keine Bilder"); T.ok(hat(k.bekommst, "ohne Maschine"), text(k.bekommst)); gesund(k)

-- ------------------------------------------------------------------ zurueckgeben beendet die Kultur nie, Rechte
sch = geliefert()
local ohne = Stub.newConnection(1, false)
ohne.verboten = { buyVehicle = true }
local mit = Stub.newConnection(1, false)
local function tu(conn, aktion, id) return HW.net.runAction("pg", aktion, { id = id }, 1, false, conn) end
T.ok(tu(mit, "zurueckgeben", sch.id), "A gibt zurueck"); Stub.pgFlush()
T.ok(not tu(mit, "zurueckgeben", sch.id), "B bestaetigt die alte Rueckfrage"); Stub.pgFlush()
T.eq(#Stub.pgAktive(1), 1, "Teilnahme bleibt")
T.ok(not PG.zurueckgeben(1, sch.id), "auch die Logik lehnt ab"); Stub.pgFlush()
T.eq(#Stub.pgAktive(1), 1, "bleibt")
T.ok(tu(ohne, "beenden", sch.id), "Beenden ohne Geraet geht ohne Kaufrecht"); Stub.pgFlush()
T.eq(#Stub.pgAktive(1), 0, "beendet")

neu()
local die = annehmen(DIESEL)
k = karte(die.id)
T.eq(knopf(k, "beenden").recht, nil, "Geld: Knopf ohne Recht")
T.ok(tu(ohne, "beenden", die.id), "und der Server nimmt es an"); Stub.pgFlush()
T.eq(#Stub.pgAktive(1), 0, "beendet"); T.eq(gemeldet("hw_pg_msg_recht"), 0, "keine Absage")
local t = annehmen(P1)
local n = 0
local echt = HW.notifyTo
HW.notifyTo = function(c, farmId, stufe, key, ...) if key == "hw_pg_msg_recht" then n = n + 1 end return echt(c, farmId, stufe, key, ...) end
local antwort = PG.antwort
PG.antwort = function(c, farmId, key, ...) if key == "hw_pg_msg_recht" then n = n + 1 end return antwort(c, farmId, key, ...) end
g_currentMission.connectionsToPlayer = { [ohne] = { farmId = 1 } }
local ok, grund = PG.zurueckgeben(1, t.id, ohne)
T.ok(not ok, "Geraet: ohne Recht nicht"); T.eq(grund, nil, "Grund schon gemeldet"); T.eq(n, 1, "genau eine Meldung")
T.ok(not tu(ohne, "beenden", t.id), "Beenden gibt es bei Geraeten nicht")
T.ok(not PG.beendenPerKnopf(1, t.id), "auch nicht in der Logik"); T.eq(#Stub.pgAktive(1), 1, "laeuft")

-- ------------------------------------------------------------------ RedTapes Programm mit Fahrzeug (Winterdienst)
neu()
local v = Stub.pg.neuesFahrzeug("g/streuer.xml", 1)
g_currentMission.RedTape.SchemeSystem.activeSchemesByFarm[1] = { { id = "W1", schemeIndex = 8, farmId = 1, tier = 3, props = {}, vehicles = { v } } }
k = karte("W1")
T.eq(k.tust, "hw_pgs_rt8_tust", "Straßen streuen"); T.eq(k.ende, "hw_pgs_rt8_ende", "Verdienst genannt")
T.eq(#k.knoepfe, 1, "nur ein Knopf"); T.ok(hat(k.knoepfe[1].frage, "endet auch die Förderung"), text(k.knoepfe[1].frage))
T.eq(k.knoepfe[1].recht, "BUY_VEHICLE", "Geraet")

-- ------------------------------------------------------------------ nach dem Laden der Leihmaschine neu senden
neu()
local spawn = Stub.RT.RTScheme.spawnVehicles
Stub.RT.RTScheme.spawnVehicles = function(self) self.pendingVehicleLoadingData = { {} } end
local s = annehmen(P1)
HW.net.setState("pg", 1)
local rev = HW.net.states.pg[1].rev
k = karte(s.id)
T.eq(#k.knoepfe, 0, "waehrend des Ladens kein Knopf"); T.eq(k.ende, "hw_pgs_ende_laedt", "Satz dazu")
s.pendingVehicleLoadingData = {}
s.vehicles = { Stub.pg.neuesFahrzeug(s.props.vehicleToSpawn1, 1) }
s:onSpawnedVehicle(s.vehicles)
T.eq(HW.net.states.pg[1].rev, rev + 1, "neu gesendet")
T.ok(knopf(karte(s.id), "kaufen") ~= nil, "mit Kaufen")
neu()
Stub.RT.RTScheme.spawnVehicles = function(self) self.pendingVehicleLoadingData = { {} } end
while HW.monthOfYear() ~= 7 do monat() end
PG.s.p3.jahr, PG.s.p3.cur, PG.s.p3.gemeldet = HW.yearOf(), "WHEAT", HW.yearOf()
sch = Stub.pgAnnehmen(kultur("mit"), 1)
PG.kulturMaschinenStellen("hinweis")
k = karte(sch.id)
T.ok(k.status ~= "wartet" and #k.knoepfe == 0, "Kultur laedt: nicht 'wartet' mit Beenden")
Stub.RT.RTScheme.spawnVehicles = spawn

-- ------------------------------------------------------------------ nach dem ganzen Monatswechsel noch einmal senden
neu()
local stand = "vorher"
AMT = { bauKarten = function() return { { id = "bau:1", reiter = "zuschuss", titel = stand } } end }
HW.net.setState("pg", 1)
HW.monthRun.finish("m", HW.month())
stand = "verfallen"          -- Amt und Bank rechnen nach den Programmen
HW.monthRun.finish("b", HW.month())
T.eq(HW.codec.decode(HW.net.states.pg[1].text or "") ~= nil, true, "Zustand lesbar")
local alt = HW.net.states.pg[1].rev
HW.net.setState("pg", 1)
T.eq(HW.net.states.pg[1].rev, alt, "schon aktuell gesendet")

-- ------------------------------------------------------------------ Zwischenstand bei Tierwohl und Diesel
neu()
die = annehmen(DIESEL)
PG.s.diesel[1] = { [HW.month()] = 2000 }
k = karte(die.id)
T.ok(hat(k.ende, "2000") and hat(k.ende, "300"), "Tankkosten und Erstattung: " .. text(k.ende)); gesund(k)
local tw = annehmen(P9)
PG.hof(1).p9.monate = { { monat = 1, gut = true, tiere = true }, { monat = 2, gut = false, tiere = true } }
PG.lauf(tw, "tierwohl").start = 1
k = karte(tw.id)
T.eq(k.balken.ist, 1, "gute Monate"); T.eq(k.balken.soll, 2, "Monate mit Tieren"); T.ok(hat(k.balken.text, "1 von 2"), text(k.balken.text))
PG.s.run[tw.id].start = 2
k = karte(tw.id)
T.eq(k.balken.soll, 1, "Monate einer frueheren Teilnahme zaehlen nicht mit")

-- ------------------------------------------------------------------ Messung: Schlepper- und Saat-Aufgabe zugleich
neu()
local schl, saat = annehmen(P2), annehmen(P2_SAAT)
local zug, ger = schl.vehicles[1], saat.vehicles[1]
ger.getAttacherVehicle = function() return zug end
zug.getAttachedImplements = function() return { { object = ger } } end
PG.messScan()
PG.messBuchen(ger, { functionName = "processSowingMachineArea" }, 40000)
T.eq(PG.aufgabeStand(saat), 4, "Saat-Aufgabe"); T.eq(PG.aufgabeStand(schl), 4, "Schlepper-Aufgabe auch")
-- Wender und Schwader melden Quadratmeter, auch ohne Heu: zaehlen nicht
local function flaeche(fn)
    return { functionName = fn, processingFunction = function() return 40000, 40000 end }
end
local wender, schwader = flaeche("processTedderArea"), flaeche("processWindrowerArea")
ger.spec_workArea = { workAreas = { wender, schwader } }
PG.messScan()
wender.processingFunction(ger, wender, 16); schwader.processingFunction(ger, schwader, 16)
T.eq(PG.aufgabeStand(schl), 4, "Wenden und Schwaden zaehlen nicht")

-- ------------------------------------------------------------------ Nachfrist: Grund auf der Seite, ohne Grauschleier
local i = HWFoerder.inhalt({ id = "bau:1", reiter = "zuschuss", titel = "Stall", status = "wartet", grund = "Eigenanteil fehlt" })
T.eq(i.grund, "Eigenanteil fehlt", "Grund sichtbar"); T.ok(not i.gesperrt, "nicht grau")
i = HWFoerder.inhalt({ id = "x", titel = "x", status = "gesperrt", grund = "zu" })
T.ok(i.gesperrt and i.grund == "zu", "gesperrt bleibt grau")

-- ------------------------------------------------------------------ Maschinen-Zuschuss am Jahresdeckel
neu()
HW.vehicles.fireBought(1, { uniqueId = "t1", configFileName = "mods/x/t1.xml", getFullName = function() return "Traktor A" end }, 100000)
HW.money.deckel[1] = { [HW.yearOf()] = { praemie = HW.settings.get("core", "praemienJahrMax") - 5000 } }
k = karte("p8:t1")
T.eq(k.bekommst[1].geld, 5000, "der gekuerzte Betrag steht vorher da")
T.ok(hat(k.knoepfe[1].frage, "5000") and hat(k.knoepfe[1].frage, "20000"), "Rueckfrage: " .. text(k.knoepfe[1].frage))
HW.money.deckel[1][HW.yearOf()].praemie = HW.settings.get("core", "praemienJahrMax")
k = karte("p8:t1")
T.eq(k.status, "gesperrt", "nichts frei: gesperrt"); T.eq(#k.knoepfe, 0, "kein Knopf"); T.eq(k.grund, "hw_pg_msg_p8_deckel", "Grund")
T.ok(hat(PG.p8Karten(1)[1].grund, "") and text("hw_pg_msg_p8_deckel") ~= "hw_pg_msg_p8_deckel", "Grund hat Text")
T.ok(hat({ key = "hw_amtf_p8_info_bis", PG.monate(3) }, "nach dem Kauf"), "Deutsch: " .. text({ key = "hw_amtf_p8_info_bis", PG.monate(3) }))

-- ------------------------------------------------------------------ besetztes Leihgeraet: gleich nach dem Aussteigen
neu()
t = annehmen(P1)
local fz = t.vehicles[1]
local sitzt = true
HW.vehicles.inUse = function() return sitzt end
PG.leihSync()
PG.beende(t); Stub.pgFlush(); PG.leihAbholen()
T.ok(not fz.deleted, "besetzt: wartet")
PG.messTick(1000); T.ok(not fz.deleted, "noch drin")
sitzt = false
PG.messTick(1000); T.ok(fz.deleted, "nach dem Aussteigen abgeholt")

-- ------------------------------------------------------------------ Waisen-Bild und Texte ohne "Admin"
neu()
NetworkUtil = { convertToNetworkFilename = function(p) return (string.gsub(p, "^C:/s/mods/", "$moddir$")) end }
PG.waisen = function() return { { uid = "w1", name = "Valtra", pfad = "C:/s/mods/FS25_x/a.xml" } } end
k = karte("waise:w1")
T.eq(k.bild, "/mods/FS25_x/a.xml", "Pfad ohne den Ordner des Servers"); T.eq(k.bilder[1].pfad, k.bild, "auch in der Liste")
for _, key in ipairs({ "abbruch_fahrzeug", "kauf_nicht_moeglich", "kauf_abgelehnt", "kauf_sperre", "kauf_sperre_kurz" }) do
    local t2 = g_i18n.texts["FS25_Hofwirtschaft"]["hw_pg_msg_" .. key]
    T.ok(t2 ~= nil and not string.find(t2, "Admin", 1, true), key)
end
