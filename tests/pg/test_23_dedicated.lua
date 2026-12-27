-- Dedicated Server: die Seite "Foerderung" nimmt ueber die Verbindung des Servers zu sich selbst an. Zu ihr gehoert ein Spieler
-- von Hof 0 (Test im Spiel am 27.12.2026: "Klick abgelehnt: Spieler von Hof 0 fuer Hof 1").
local GRUND = { { id = "L1", kategorie = "schlepper", stufen = "DCBA", datei = "g/a.xml", mod = "FS25_testmod", marke = "M", name = "S", preis = 40000 } }
reloadMod{ pg = true, afterCore = Stub.pgAfterCore }
Stub.pgListe(GRUND); Stub.pgShop({ "mods/FS25_testmod/g/a.xml" })
g_missionManager = { missions = {} }
g_currentMission.vehicleSystem.vehicles = Stub.pg.vehicles
Stub.start()
PG.rnd = function() return 1 end
local E, altClient = FS25_RedTape, g_client
local schleife = Stub.newConnection(0, false)
function schleife:sendEvent(ev) if ev.scheme ~= nil then E.RTSchemeSelectedEvent.run(ev, self) end end
g_client = { getServerConnection = function() return schleife end }
g_currentMission.connectionsToPlayer[schleife] = { farmId = 0 }
T.eq(PG.absender(schleife), 0, "der Server gilt als Spieler von Hof 0")

local spieler = Stub.newConnection(1, false)
local ss = g_currentMission.RedTape.SchemeSystem
local angebot = Stub.pgAngebot(1101, 1)
ss.availableSchemes = { { angebot } }
T.ok(PG.seitenAktion(1, "annehmen", tostring(angebot.id), spieler), "Knopf der Seite nimmt an"); Stub.pgFlush()
T.eq(#Stub.pgAktive(1), 1, "Programm laeuft"); T.eq(#Stub.pg.vehicles, 1, "Geraet geliefert"); T.eq(PG.eigeneAnnahme, nil, "Freigabe verbraucht")

-- die Freigabe gilt nur fuer dieses eine Angebot und diesen Hof
local zweites = Stub.pgAngebot(1101, 1)
ss.availableSchemes = { { zweites } }
E.RTSchemeSelectedEvent.run({ scheme = zweites, farmId = 1 }, schleife); Stub.pgFlush()
T.eq(#Stub.pgAktive(1), 1, "ohne Knopf lehnt der Server weiter ab")
PG.eigeneAnnahme = PG.annahmeSchluessel(1, zweites)
E.RTSchemeSelectedEvent.run({ scheme = zweites, farmId = 2 }, Stub.newConnection(1, false)); Stub.pgFlush()
T.eq(#Stub.pgAktive(2), 0, "fremder Hof nutzt die Freigabe nicht"); PG.eigeneAnnahme = nil

-- Praemien, die schon laufen, stehen nicht nochmal unter "Angebote"; fremde Hoefe sehen sie weiter
local tier = HWIds.get("PG_P9_TIERWOHL")
local laeuft, neu = Stub.pgAngebot(tier, 1), Stub.pgAngebot(tier, 1)
ss.availableSchemes = { { neu } }
T.eq(#PG.angebote(1), 1, "Tierwohl vorher angeboten")
Stub.pgAnnehmen(laeuft, 1)
T.eq(#PG.angebote(1), 0, "laeuft schon: kein zweites Angebot")
g_client = altClient

-- Kartenbilder: Server und Spieler-PC haben verschiedene Mod-Ordner
local altNetz = NetworkUtil
NetworkUtil = { convertToNetworkFilename = function(f) return (string.gsub(f, "^D:/ganz/anders/", "$moddir$")) end }
local altGeraete = PG.geraete
PG.geraete = function() return { { pfad = "D:/ganz/anders/FS25_testmod/g/a.xml", name = "S" } } end
PG.s.sperre = {}
local k = PG.karten(1)
local mit = 0
for _, x in ipairs(k) do if x.bilder ~= nil then mit = mit + 1; T.eq(x.bilder[1].pfad, "/mods/FS25_testmod/g/a.xml", "Bild ohne Server-Ordner"); T.eq(x.bild, x.bilder[1].pfad, "Hauptbild ebenso") end end
T.ok(mit >= 1, "mindestens eine Karte mit Bild")
PG.geraete, NetworkUtil = altGeraete, altNetz

-- Bilder: das ganze Bild zeigen, nicht den Farbpunkt des Grundprofils
do
    local bild = { visible = true, setVisible = function() end }
    function bild:setImageFilename(f) self.datei = f end
    function bild:setImageUVs(zustand, ...) self.uvs = { ... } end
    local f = HWFoerder.createFrame()
    f.hwfKarten = { { id = "z", sorte = "geld", revier = "feld", status = "neu", titel = "t" } }
    f:populateCellForItemInSection(nil, 1, 1, { getAttribute = function(_, n) return n == "bild" and bild or nil end })
    T.ok(bild.datei ~= nil, "Bild gesetzt"); T.eq(table.concat(bild.uvs or {}, " "), "0 0 0 1 1 0 1 1", "voller Ausschnitt")
end
-- Kauf aus einer aelteren Fassung ohne gespeicherten Pfad: Bild vom Fahrzeug
do
    local p8 = PG.hof(1).p8
    local altSys = g_currentMission.vehicleSystem.getVehicleByUniqueId
    g_currentMission.vehicleSystem.getVehicleByUniqueId = function(_, uid) return uid == "alt1" and { configFileName = "data/v/fliegl.xml" } or nil end
    p8.halt = { { uid = "alt1", name = "Fliegl", zuschuss = 100, von = HW.month(), bis = HW.month() + 5 } }
    local gefunden = nil
    for _, x in ipairs(PG.p8Karten(1)) do if x.id == "p8:alt1" then gefunden = x.bild end end
    T.eq(gefunden, "data/v/fliegl.xml", "Bild ohne gespeicherten Pfad")
    g_currentMission.vehicleSystem.getVehicleByUniqueId = altSys
end
