-- Die Leute als Kartensymbole (NPCHotspot): da, weg, Abbau, Ziel, "Besuchen", Server ohne Grafik, kaputte Klasse.
reloadMod{ dedicated = true }
local JP = JStub.setup({ dedicated = false })
local M, B, S = JP.marke, JP.besuch, JP.spur

local karte, geloescht, ziel, drehung = {}, 0, nil, nil
g_client = g_client or {}
g_dedicatedServer = nil
g_currentMission.addMapHotspot = function(_, h) karte[h] = true end
g_currentMission.removeMapHotspot = function(_, h) karte[h] = nil end
g_currentMission.setMapTargetHotspot = function(self, h) ziel = h; self.currentMapTargetHotspot = h end
NPCHotspot = { new = function(npc)
    local h = { npc = npc }
    function h:setWorldPosition(x, z) self.x, self.z = x, z end
    function h:getWorldPosition() return self.x, self.z end
    function h:delete() geloescht = geloescht + 1 end
    return h
end }
JP.hoehe = function(_, _, sonst) return sonst or 50 end
JP.karteStimmt = function() return true end
local function anzahl() local n = 0 for _ in pairs(karte) do n = n + 1 end return n end

local henning = { wer = "werkstatt", name = "Henning", x = 100, y = 50, z = 200, ry = 90 }
local sommer = { wer = "zuchtwartin", name = "Dr. Sommer", x = -10, y = 48, z = 5, ry = 0 }
M.leute({ henning, sommer })
T.eq(anzahl(), 2, "zwei Personen, zwei Symbole")
local h = M.symbole.werkstatt.hotspot
T.ok(karte[h] and h.x == 100 and h.z == 200, "Henning am Standplatz")
T.eq(h.npc:getTitle(), "Henning", "Name")
T.ok(string.find(h.npc:getImageFilename(), "leute_werkstatt.dds", 1, true) ~= nil, "Portraet")
T.eq(h.npc:getBeVisited(), true, "Besuchen")
T.eq(h.npc:getIrgendwas(), nil, "unbekannte Frage: harmlos")
local x, y, z = h.npc:getTeleportWorldPosition()
T.ok(math.abs(x - 102.2) < 0.001 and math.abs(z - 200) < 0.001 and y == 50, "2,2 m vor ihm in Blickrichtung")
M.leute({ henning, sommer })
T.ok(M.symbole.werkstatt.hotspot == h and anzahl() == 2, "nichts doppelt")
henning.x = 110
M.leute({ henning, sommer })
T.eq(h.x, 110, "zieht mit um")

-- Karte und Minikarte fragen jedes Bild: nichts darf sich dabei aendern, und das Spiel dreht den Spieler selbst
local function abbild() return tostring(M.ziel) .. tostring(M.blick) .. tostring(M.symbole.werkstatt.hotspot) .. tostring(M.symbole.werkstatt.tx) end
local vorher = abbild()
local hoehe, rufe = JP.hoehe, 0
JP.hoehe = function(...) rufe = rufe + 1 return hoehe(...) end
for _ = 1, 5 do h.npc:getTeleportWorldPosition(); h.npc:getTitle(); h.npc:getImageFilename() end
T.eq(abbild(), vorher, "Fragen aendern nichts")
T.eq(rufe, 0, "und rechnen nichts")
JP.hoehe = hoehe
local tx, _, tz = h.npc:getTeleportWorldPosition()
local a, b_, c = h.npc:getTeleportWorldRotation()
T.ok(type(a) == "number" and type(b_) == "number" and type(c) == "number", "Drehung: drei Zahlen")
T.ok(math.abs(a - math.atan2(110 - tx, 200 - tz)) < 0.001, "Blick zur Person")
T.eq(M.takt, nil, "keine eigene Blickdrehung mehr")

-- Ziel: "Auf der Karte zeigen" nimmt das Symbol
local altG = { gui = g_gui, menu = g_inGameMenu }
g_gui = { currentGuiName = "InGameMenu" }
g_inGameMenu = { pageMapOverview = { ingameMap = { zoom = function() end, setCenterToWorldPosition = function() end } },
    goToPage = function() end }
T.eq(M.zeige("wagner"), true, "Karte")
T.ok(ziel == h, "Ziel ist Hennings Symbol (ueber den Ort)")
T.eq(M.zeige("zuchtwartin"), true, "Karte")
T.ok(ziel == M.symbole.zuchtwartin.hotspot, "Ziel ueber die Person")

-- weg: erst das Ziel, dann das Symbol
local weg = M.symbole.zuchtwartin.hotspot
M.leute({ henning })
T.ok(ziel == nil and karte[weg] == nil and geloescht == 1 and anzahl() == 1, "wer geht, verliert sein Symbol")
M.leute({})
T.eq(anzahl(), 0, "niemand da, nichts auf der Karte")

-- ueber den Besuch: auch wer weit weg und ungeladen ist
local setze = S.setze
S.setze = function() end
for _, d in ipairs(JP.VORHABEN) do
    if d.id == "scheune" then d.wer = "werkstatt" end
end
S.sync()
T.ok(M.symbole.werkstatt ~= nil and anzahl() >= 1, "aus dem Stand: wer anbietet, hat ein Symbol (" .. anzahl() .. ")")

-- Abbau
M.leute({ henning, sommer })
T.ok(M.zeige("wagner"), "Karte")
local vorher = geloescht
JP.abbau()
T.ok(anzahl() == 0 and geloescht > vorher and ziel == nil, "Abbau nimmt alles mit")

-- Server ohne Grafik
g_dedicatedServer = {}
M.leute({ henning })
T.eq(anzahl(), 0, "Server: keine Symbole")
g_dedicatedServer = nil

-- kaputte Klasse: nur die Symbole gehen aus
M.leute({ sommer })
local gut = NPCHotspot
NPCHotspot = { new = function() error("kaputt") end }
M.leute({ sommer, henning })
T.ok(M.aus == true and anzahl() == 0, "Fehler: Symbole aus, Rest laeuft")
NPCHotspot = gut
M.leute({ henning })
T.eq(anzahl(), 0, "bleibt aus bis zum Neustart")
T.eq(M.zeige("wagner"), true, "die Karte geht trotzdem")
NPCHotspot = nil
M.aus = nil
M.leute({ henning })
T.eq(anzahl(), 0, "ohne die Klasse: nichts")
S.setze, g_gui, g_inGameMenu = setze, altG.gui, altG.menu

-- ------------------------------------------------------------------ g_currentMission.hofSymbol
NPCHotspot = gut
M.aus = nil
M.leute({ henning, sommer })
T.eq(g_currentMission.hofSymbol, M.hofSymbol, "angemeldet")
local hh, sh = M.symbole.werkstatt.hotspot, M.symbole.zuchtwartin.hotspot
T.eq(g_currentMission.hofSymbol(henning.x + 20, henning.z), hh, "Person im Umkreis")
T.eq(g_currentMission.hofSymbol(henning.x + 46, henning.z), nil, "zu weit")
T.eq(g_currentMission.hofSymbol(nil, nil), nil, "ohne Stelle nichts")
-- die Abladestelle 20 m neben Henning: wer nach ihr fragt, bekommt sie, nicht die Person
M.ablagen({ { key = "x", x = henning.x + 20, z = henning.z, wer = "werkstatt", titel = "Abladestelle: Wagonbauer" } })
local ah = M.stellen.x.hotspot
T.eq(g_currentMission.hofSymbol(henning.x + 20, henning.z), ah, "Abladestelle")
T.eq(g_currentMission.hofSymbol(henning.x, henning.z), hh, "bei der Person bleibt die Person")
T.eq(ah.npc:getTitle(), "Abladestelle: Wagonbauer", "Titel")
T.ok(string.find(ah.npc:getImageFilename(), "leute_werkstatt.dds", 1, true) ~= nil, "Portraet der Person")
T.eq(ah.npc:getBeVisited(), true, "Besuchen")
T.eq(select("#", ah.npc:getTeleportWorldRotation()), 3, "Drehung")
g_gui = { currentGuiName = "InGameMenu" }
g_inGameMenu = { pageMapOverview = { ingameMap = { zoom = function() end, setCenterToWorldPosition = function() end } },
    goToPage = function() end }
T.ok(M.zeigeStelle(henning.x + 20, henning.z), "Karte zur Abladestelle")
T.ok(ziel == ah, "Ziel ist ihr Symbol")
M.ablagen({})
T.ok(next(M.stellen) == nil and ziel == nil and karte[ah] == nil, "erledigt: Symbol weg")
M.ablagen({ { key = "y", x = 1, z = 2, titel = "Abladestelle: Markt" } })
T.ok(string.find(M.stellen.y.npc:getImageFilename(), "leute_gemeinde.dds", 1, true) ~= nil, "ohne Person: Gemeinde")
JP.abbau()
T.ok(anzahl() == 0 and g_currentMission.hofSymbol == nil, "Abbau: alles weg, hofSymbol nil")
g_dedicatedServer = {}
M.leute({ henning }); M.ablagen({ { key = "y", x = 1, z = 2, titel = "a" } })
T.ok(anzahl() == 0 and g_currentMission.hofSymbol == nil, "Server ohne Grafik: nichts")
g_dedicatedServer = nil
NPCHotspot = nil
