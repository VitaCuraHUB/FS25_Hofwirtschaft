-- Spielabend 27.12.2026: Saemaschine angenommen, waehrend eine Schlepper-Probefahrt lief. Abgelehnt, trotzdem "steht am Shop"
-- gemeldet und fuer immer unter "Aktiv". Jetzt: mehrere Geraete, Absage vor der Anmeldung, Lieferung oder Grund sofort.
local GRUND, SHOP = {}, {}
for i, k in ipairs({ "schlepper", "boden", "saat", "pflege", "lader" }) do
    GRUND[i] = { id = "L" .. i, kategorie = k, stufen = "DCBA", datei = "g/" .. k .. ".xml", mod = "FS25_testmod", marke = "M", name = k, preis = 40000 }
    SHOP[i] = "mods/FS25_testmod/g/" .. k .. ".xml"
end
local notices = {}
local function neu()
    Stub.pg.spawnScheitert, Stub.pg.keinPlatz, Stub.pg.gesendet = nil, nil, {}
    reloadMod{ pg = true, afterCore = Stub.pgAfterCore }
    Stub.pgListe(GRUND); Stub.pgShop(SHOP); Stub.start()
    PG.rnd = function() return 1 end
    notices = {}
    local orig = HW.notify
    HW.notify = function(farmId, stufe, key, ...) notices[#notices + 1] = key; return orig(farmId, stufe, key, ...) end
end
local function anz() return #Stub.pgAktive(1) end
local function lebt() local n = 0; for _, v in ipairs(Stub.pg.vehicles) do if not v.deleted then n = n + 1 end end return n end
local function annehmen(index) return Stub.pgAnnehmen(Stub.pgAngebot(index, 3), 1) end
local function gemeldet(key) local n = 0; for _, m in ipairs(notices) do if m == key then n = n + 1 end end return n end
local function stelle(was) for i, x in ipairs(Stub.pg.gesendet) do if x == was then return i end end return 0 end

neu()
local v0 = lebt()
local schlepper = annehmen(1101)
local saat = annehmen(1103)
T.eq(anz(), 2, "Schlepper und Saemaschine laufen zusammen"); T.eq(lebt() - v0, 2, "beide stehen sofort da")
T.eq(PG.cfg("P1", "maxTests"), 3, "drei Geraete gleichzeitig")

-- dieselbe Art noch einmal: Absage, und das Ende geht erst NACH dem neuen Programm an die Spieler
Stub.pg.gesendet = {}
local zweiter = annehmen(1101)
T.eq(anz(), 2, "kein zweiter Schlepper"); T.eq(gemeldet("hw_pg_msg_abbruch_gruppe"), 1, "Grund genannt")
T.ok(stelle("aktiv:" .. zweiter.id) > 0 and stelle("ende:" .. zweiter.id) > stelle("aktiv:" .. zweiter.id), "kein Geistereintrag: " .. table.concat(Stub.pg.gesendet, " "))

annehmen(1102)
T.eq(anz(), 3, "drittes Geraet geht")
annehmen(1107)
T.eq(anz(), 3, "viertes nicht"); T.eq(gemeldet("hw_pg_msg_abbruch_zahl"), 1, "Grund genannt")

-- kein Platz am Shop: sofort sagen, nichts bleibt aktiv
neu(); Stub.pg.keinPlatz = true
annehmen(1103)
T.eq(anz(), 0, "ohne Platz kein Programm"); T.eq(gemeldet("hw_pg_msg_abbruch_platz"), 1, "Platz genannt")

-- Laden scheitert: sofort sagen, nicht erst zum Monatswechsel, und nur einmal
neu(); Stub.pg.spawnScheitert = true
annehmen(1103)
T.eq(anz(), 0, "gescheiterte Lieferung beendet das Programm"); T.eq(gemeldet("hw_pg_msg_abbruch_laden"), 1, "eine Meldung")
T.eq(gemeldet("hw_pg_msg_angenommen"), 0, "nicht zugleich 'angenommen'")

-- die Mod ruht: abgelehnt, und auch dann kein Geistereintrag
neu()
local zustandAlt = HW.state
HW.state = function() return "ruht" end
Stub.pg.gesendet = {}
local ruht = annehmen(1103)
T.eq(anz(), 0, "im Ruhezustand abgelehnt"); T.eq(gemeldet("hw_pg_msg_abbruch_ruht"), 1, "Grund genannt, einmal")
T.ok(stelle("ende:" .. ruht.id) > stelle("aktiv:" .. ruht.id) and stelle("aktiv:" .. ruht.id) > 0, "Ende nach dem Start: " .. table.concat(Stub.pg.gesendet, " "))
HW.state = zustandAlt

-- ein Fehler in der Annahme haelt das Programm nicht fuer immer offen
neu()
local spawn = Stub.RT.RTScheme.spawnVehicles
Stub.RT.RTScheme.spawnVehicles = function() error("Probe") end
pcall(annehmen, 1103)
Stub.RT.RTScheme.spawnVehicles = spawn
T.eq(PG.inAnnahme, nil, "Merker nach einem Fehler geloescht")
local offen = Stub.pgAktive(1)[1]
if offen ~= nil then PG.beende(offen); Stub.pgFlush() end
T.eq(anz(), 0, "laesst sich danach beenden")

-- Fenster VOR der Anmeldung (Spieler-PC): RedTapes Knopf schickt nichts ab, wenn es sicher nicht geht
neu()
local E = Stub.RT
E.MenuRedTape = { SCHEME_LIST_TYPE = { AVAILABLE = 1, ACTIVE = 2 } }
local abgeschickt, fenster = 0, nil
function E.MenuRedTape:onSelectOrEndScheme() abgeschickt = abgeschickt + 1 end
T.ok(PG.anmeldeHaken(), "Haken sitzt")
local zeigen = InfoDialog.show; InfoDialog.show = function(text) fenster = text end
g_currentMission.getFarmId = function() return 1 end
local angebot, zustand = nil, 1
local menu = { schemeDisplaySwitcher = { getState = function() return zustand end } }
menu.schemesRenderer = { selectedRow = 1, data = { [1] = {}, [2] = {} } }
local function klick(index) menu.schemesRenderer.data[1][1] = Stub.pgAngebot(index, 3); fenster = nil; local n = abgeschickt; E.MenuRedTape.onSelectOrEndScheme(menu); return abgeschickt - n end
T.eq(klick(1103), 1, "geht: RedTape macht weiter"); T.eq(fenster, nil, "kein Fenster")
annehmen(1101)
T.eq(klick(1103), 1, "Saemaschine zum Schlepper geht")
T.eq(klick(1101), 0, "zweiter Schlepper wird nicht abgeschickt"); T.ok(fenster ~= nil and string.find(fenster, "Ihr testet schon ein Gerät dieser Art", 1, true) ~= nil, tostring(fenster))
Stub.pg.keinPlatz = true
T.eq(klick(1103), 0, "Shop voll: nicht abgeschickt"); T.ok(fenster ~= nil and string.find(fenster, "kein Platz", 1, true) ~= nil, tostring(fenster))
Stub.pg.keinPlatz = nil
zustand = 2
T.eq(klick(1101), 1, "Programm beenden bleibt unberuehrt")
zustand = 1; menu.schemesRenderer.data[1][1] = nil; local n = abgeschickt; E.MenuRedTape.onSelectOrEndScheme(menu); T.eq(abgeschickt, n + 1, "nichts gewaehlt: wie gewohnt")
InfoDialog.show = zeigen

-- der Pfad kommt vom Server, der Mod-Ordner liegt auf dem Spieler-PC woanders
local alt = g_storeManager.getItemByXMLFilename
g_storeManager.getItemByXMLFilename = function(_, p) return p == "mods/FS25_testmod/a/b.xml" and { xmlFilename = p } or nil end
T.ok(PG.shopEintrag("C:/Users/x/Documents/My Games/FarmingSimulator2025/mods/FS25_testmod/a/b.xml") ~= nil, "Mod-Pfad umgerechnet")
T.eq(PG.shopEintrag("C:/Users/x/mods/FS25_fehlt/a.xml"), nil, "fremde Mod: keine Aussage"); T.eq(PG.shopEintrag(nil), nil, "ohne Pfad")
g_storeManager.getItemByXMLFilename = alt
