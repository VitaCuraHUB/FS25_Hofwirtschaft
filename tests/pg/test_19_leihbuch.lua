-- Leihliste und Abholung: offene Kennungen beim Speichern, Wiedereinhaengen, besetzte Geraete, Waisen
local GRUND = { { id = "L1", kategorie = "schlepper", stufen = "DCBA", datei = "g/a.xml", mod = "FS25_testmod", marke = "M", name = "S", preis = 40000 } }
local notices = {}
local function neu()
    reloadMod{ pg = true, afterCore = Stub.pgAfterCore }
    Stub.pgListe(GRUND); Stub.pgShop({ "mods/FS25_testmod/g/a.xml" })
    function Stub.RT.RTScheme:saveToXmlFile(liste)
        for _, v in pairs(self.vehicles) do liste[#liste + 1] = v.uniqueId end
    end
    g_missionManager = { missions = {} }
    g_currentMission.vehicleSystem.vehicles = Stub.pg.vehicles
    Stub.start()
    PG.rnd = function() return 1 end
    notices = {}
    local orig = HW.notify
    HW.notify = function(farmId, stufe, key, ...) notices[#notices + 1] = key; return orig(farmId, stufe, key, ...) end
end
local function gemeldet(key) local n = 0; for _, m in ipairs(notices) do if m == key then n = n + 1 end end return n end
local function annehmen() return Stub.pgAnnehmen(Stub.pgAngebot(1101, 3), 1) end

neu()
local sch = annehmen()
local v = sch.vehicles[1]
T.ok(PG.s.leih[v.uniqueId] ~= nil, "Leihe steht in der eigenen Liste")

-- beim Speichern noch nicht wiedergefunden: die Kennung wird trotzdem geschrieben
sch.vehicles, sch.pendingVehicleUniqueIds = {}, { "spaeter" }
local datei = {}
sch:saveToXmlFile(datei)
T.eq(table.concat(datei, ","), "spaeter", "offene Kennung wird gespeichert"); T.eq(#sch.vehicles, 0, "Programm unveraendert")

-- RedTape hat die Kennung verloren: aus der Liste wieder einhaengen
sch.vehicles, sch.pendingVehicleUniqueIds = {}, nil
PG.leihbuchStunde()
T.eq(sch.vehicles[1], v, "wieder eingehaengt")

-- Programm weg, Geraet noch da: abholen - aber nicht, solange jemand drin sitzt
g_currentMission.RedTape.SchemeSystem.activeSchemesByFarm[1] = {}
local besetzt = true
local inUse = HW.vehicles.inUse
HW.vehicles.inUse = function(x) if besetzt then return true, "besetzt" end return false end
local entfernt = {}
HW.vehicles.remove = function(x) x.deleted = true; entfernt[#entfernt + 1] = x; return true end
PG.leihbuchStunde(); PG.leihbuchStunde()
T.ok(not v.deleted, "besetzt: warten"); T.eq(gemeldet("hw_pgl_msg_warten"), 1, "einmal gesagt")
besetzt = false
PG.leihbuchStunde()
T.ok(v.deleted, "dann abgeholt"); T.eq(PG.s.leih[v.uniqueId], nil, "aus der Liste")

-- gekaufte Geraete werden nie abgeholt
neu()
sch = annehmen(); v = sch.vehicles[1]
v.propertyState = "OWNED"
g_currentMission.RedTape.SchemeSystem.activeSchemesByFarm[1] = {}
HW.vehicles.remove = function(x) x.deleted = true; return true end
PG.leihbuchStunde()
T.ok(not v.deleted, "gekauft bleibt"); T.eq(PG.s.leih[v.uniqueId], nil, "nicht mehr vorgemerkt")

-- Waisen: nur anzeigen, Feldauftrags- und Programmfahrzeuge ausnehmen, Rueckgabe per Knopf
neu()
HW.vehicles.remove = function(x) x.deleted = true; return true end
local waise = Stub.pg.neuesFahrzeug("g/waise.xml", 1)
local auftrag = Stub.pg.neuesFahrzeug("g/auftrag.xml", 1)
sch = annehmen()
g_missionManager.missions = { { vehicles = { auftrag } } }
PG.leihbuchStunde()
local liste = PG.waisen(1)
T.eq(#liste, 1, "genau die Waise"); T.eq(liste[1] and liste[1].uid, waise.uniqueId, "Kennung")
T.ok(not waise.deleted and not auftrag.deleted, "nie von selbst entfernt")
g_missionManager.missions = { { vehicles = {}, pendingVehicleLoadingData = { {} } } }
T.eq(#PG.waisen(1), 0, "solange etwas laedt: keine Aussage")
g_missionManager.missions = { { vehicles = { auftrag } } }
T.ok(not PG.zurueckgeben(1, "waise:" .. auftrag.uniqueId), "Auftragsfahrzeug nicht zurueckgebbar")
T.ok(PG.zurueckgeben(1, "waise:" .. waise.uniqueId), "Waise per Knopf zurueck"); T.ok(waise.deleted, "weg")

-- Seite: Angebote mit Grund, Annehmen und Zurueckgeben
T.eq(#PG.leihen(1), 1, "eine Leihe")
local angebot = Stub.pgAngebot(1101, 1)
g_currentMission.RedTape.SchemeSystem.availableSchemes = { { angebot } }
local a = PG.angebote(1)
T.eq(#a, 1, "ein offenes Angebot"); T.eq(a[1].grundKey, "hw_pg_msg_abbruch_gruppe", "mit Grund")
T.ok(PG.zurueckgeben(1, sch.id), "zurueckgeben"); Stub.pgFlush()
T.eq(#Stub.pgAktive(1), 0, "Programm beendet")
local ok, grund = PG.annehmen(1, angebot.id)
T.ok(not ok and grund == "hw_pgl_msg_gesperrt", "nach der Rueckgabe gesperrt: " .. tostring(grund))
PG.s.sperre = {}
T.ok(PG.annehmen(1, "gibtsnicht") == false, "unbekannte Kennung")

-- der neue Zustand uebersteht Speichern und Laden (Zahlen-Schluessel bleiben Zahlen)
local z = HW.codec.decode(HW.codec.encode({ sperre = { [1] = { HW_TEST_SAAT = 9 } }, leih = { veh1 = { hof = 1, prog = "S1" } },
    rueck = { veh2 = { hof = 1, nachlass = 5, gezahlt = 6, bis = 7, name = "n" } } }))
T.eq(z.sperre[1] and z.sperre[1].HW_TEST_SAAT, 9, "Sperre"); T.eq(z.leih.veh1.prog, "S1", "Leihliste"); T.eq(z.rueck.veh2.bis, 7, "Weiterverkauf")
