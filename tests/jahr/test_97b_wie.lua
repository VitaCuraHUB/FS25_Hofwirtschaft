-- Wo und wie: "So geht's" im Fenster, Esc, alter Spielstand mit Zaun-Ziel, Abladesymbole und Hilfezeile.
reloadMod{ dedicated = true }
local JP = JStub.setup({ dedicated = false })
local C, A, M, G = JP.fenster, JP.ablade, JP.marke, JP.gespraech

local function lies(datei)
    local f = assert(io.open(MOD_ROOT .. datei, "rb"))
    local s = f:read("*a")
    f:close()
    return s
end

-- ------------------------------------------------------------------ "So geht's" zu jeder Art von Ziel
local de, en = lies("l10n/parts/brett_de.xml"), lies("l10n/parts/brett_en.xml")
local quellen = ""
for _, d in ipairs({ "scripts/brett/BRKatalog.lua", "scripts/brett/BRDorf.lua", "scripts/jahr/JPZeilen.lua",
    "scripts/jahr/JPZeilen2.lua", "scripts/jahr/JPMotor.lua" }) do
    local ok, s = pcall(lies, d)
    if ok then quellen = quellen .. s end
end
local keys = { hw_brett_wie_erledigt = true, hw_brett_wie_zaun = true, hw_brett_wie_a_zwischen = true, hw_brett_wie_a_alles = true }
for art in string.gmatch(quellen, 'art = "(%a+)"') do
    if art ~= "flaeche" and art ~= "ort" and art ~= "monat" and art ~= "quittung" then keys["hw_brett_wie_" .. art] = true end
end
for a in string.gmatch(quellen, 'arbeit = "(%a+)"') do keys["hw_brett_wie_a_" .. a] = true end
for a in string.gmatch(quellen, 'feldArbeit%(hb, "%a+", "(%a+)"') do keys["hw_brett_wie_a_" .. a] = true end
for a in string.gmatch(quellen, 'einFlaeche%("(%a+)"') do keys["hw_brett_wie_a_" .. a] = true end
for a in string.gmatch(quellen, 'flaeche%(hb, c, "(%a+)"') do keys["hw_brett_wie_a_" .. a] = true end
for a in string.gmatch(quellen, 'ortTeil%([^,]+, "(%a+)"') do keys["hw_brett_wie_ort_" .. a] = true end
for a in string.gmatch(quellen, 'monat%("(%a+)"') do keys["hw_brett_wie_monat_" .. a] = true end
local zahl = 0
for k in pairs(keys) do
    zahl = zahl + 1
    local t1 = string.match(de, 'name="' .. k .. '" text="([^"]+)"')
    local t2 = string.match(en, 'name="' .. k .. '" text="([^"]+)"')
    T.ok(t1 ~= nil and t2 ~= nil, "So gehts " .. k)
    T.ok(t1 == nil or (#t1 < 560 and not string.find(t1, "%%s", 1, true)), "kurz genug " .. k)
end
T.ok(zahl >= 35, "alle Arten gefunden: " .. zahl)

-- ------------------------------------------------------------------ Fenster: Knopf, Text, Zurueck, Esc
local env = { darf = true, konto = 100000 }
local function stand()
    return { reihe = { id = "scheune", kapitel = 1, zustand = "etappe", slot = "reihe", etappe = 2, etappen = 5, wer = "werkstatt",
        werText = "hw_jp_wer_werkstatt", regel = "eine", wege = {
            { seite = "feld", kid = "JF_holzofen", ok = false, teile = { "0 / 3" }, wie = { "hw_brett_wie_faellen", "hw_brett_wie_ort_stamm" }, tausch = true },
            { seite = "tiere", kid = "JT_trog", ok = false, teile = { "0 / 1" }, wie = { "hw_brett_wie_trog" } } }, anteile = { 0, 0 } } }
end
local ui = { art = "stand", slot = "reihe" }
local b = C.bild(stand(), ui, env)
T.ok(b.an.t1SoKnopf and b.an.t2SoKnopf and b.an.t1TauschKnopf, "je Karte ein Knopf neben Andere Aufgabe")
ui.wie = 1
b = C.bild(stand(), ui, env)
T.ok(b.an.wie and b.an.wieZKnopf and not b.an.t1 and not b.an.hKnopf, "eigene Ansicht")
T.ok(string.find(b.text.wieInhalt, "Kettens", 1, true) and string.find(b.text.wieInhalt, "ab 50 kg", 1, true), "Text je Ziel")
ui.wie = 5
b = C.bild(stand(), ui, env)
T.ok(ui.wie == nil and b.an.t1, "gibt es die Aufgabe nicht, wieder der Stand")

-- Knoepfe passen ins Fenster und ueberlappen nicht
local xml = lies("gui/HWVorhabenDialog.xml")
local function lage(id)
    local w, x, y, bw, bh = string.match(xml, '<Button profile="(hwv_k_(%d+)x%d+)"'), nil
    local pre, px, py = string.match(xml, 'profile="hwv_k_(%d+x%d+)" id="' .. id .. '" position="(%d+)px (%-?%d+)px"')
    local bb, hh = string.match(pre or "", "(%d+)x(%d+)")
    return tonumber(px), tonumber(py), tonumber(bb), tonumber(hh)
end
for i = 1, 2 do
    local sx, sy, sw = lage("t" .. i .. "SoKnopf")
    local tx, ty, tw = lage("t" .. i .. "TauschKnopf")
    T.ok(sx ~= nil and tx ~= nil and sy == ty, "beide Knoepfe in einer Zeile")
    T.ok(sx + sw <= tx and tx + tw <= 432, "nebeneinander und in der Karte")
end
local zx, zy, zw = lage("wieZKnopf")
T.ok(zx + zw <= 1216 and zy >= 0, "Zurueck im Feld")

-- echtes Fenster mit nachgestellter Engine: ohne Knopf mit MENU_BACK tut inputEvent der Engine nichts
local dlg, zu
local altInput = InputAction
InputAction = { MENU_BACK = "MENU_BACK", MENU_ACCEPT = "MENU_ACCEPT" }
MessageDialog.onClose = MessageDialog.onClose or function() end
MessageDialog.inputEvent = function(_, _, _, used) return used or false end
g_gui.loadGui = function(self, datei, name, d)
    for id in string.gmatch(lies(name == "HWVorhabenDialog" and "gui/HWVorhabenDialog.xml" or "gui/JPGespraech.xml"), ' id="([%w_%[%]]+)"') do
        d[id] = { setVisible = function(e, v) e.an = v end, setText = function(e, t) e.t = t end,
            setImageFilename = function() end, setSize = function() end, size = { 1, 1 } }
    end
    d.close = function(s) zu = (zu or 0) + 1 self.offen = nil if s.hwvOnClose then s:hwvOnClose() end end
    self[name] = d
    dlg = d
end
g_gui.showDialog = function(self, name) self.offen = self[name] if name == "HWVorhabenDialog" then self[name]:hwvOnOpen() end return self[name] end
g_dedicatedServer = nil
g_client = g_client or {}
local altDaten = JP.daten
JP.daten = function() return stand() end
C.dialog = nil
T.ok(C.stand("reihe"), "Stand angefordert")
C.update(16)
T.ok(C.offen(), "offen")
local d = dlg
C.so(2)
T.ok(d.wie.an == true and d.wieInhalt.t ~= nil, "So gehts offen")
T.eq(d:inputEvent("MENU_ACCEPT", 1, false), false, "andere Tasten gehen durch")
T.eq(d:inputEvent("MENU_BACK", 1, false), true, "Esc verbraucht")
T.ok(C.offen() and d.wie.an == false, "Esc schliesst zuerst So gehts")
C.mehr()
T.eq(d:inputEvent("MENU_BACK", 1, false), true, "Esc bei Mehr")
T.ok(C.offen() and C.ui.mehr == false, "erst Mehr zu")
T.eq(d:inputEvent("MENU_BACK", 1, false), true, "Esc")
T.ok(not C.offen() and zu == 1, "dann das Fenster")
T.eq(d:inputEvent("MENU_BACK", 1, true), true, "schon verbraucht: nichts zweimal")
T.eq(zu, 1, "nicht doppelt")

T.ok(G.lade(), "Gespraechsfenster")
local ende = 0
G.st = { antworten = {}, ctx = {}, ende = function() ende = ende + 1 end }
T.eq(G.dialog:inputEvent("MENU_BACK", 1, false), true, "Esc im Gespraech")
T.ok(not G.laeuft(), "beendet")
InputAction, JP.daten = altInput, altDaten

-- ------------------------------------------------------------------ alter Spielstand mit Zaun-Ziel
local alt = { farms = { [1] = { reihe = { id = "scheune", zustand = "etappe", etappe = 1, wege = {
    { kid = "JT_aufnahme", seite = "tiere", z = { id = "jp:a", teile = { { art = "trog", ziel = 500, stand = 100 }, { art = "zaun", ziel = 40, start = 100, stand = 0 } } } },
    { kid = "JT_zaun", seite = "tiere", z = { id = "jp:b", teile = { { art = "zaun", ziel = 80, stand = 10 } } } } } } } } }
local lx = getXMLString
getXMLString = function() return HW.codec.encode(alt) end
JP.load(nil, "k")
getXMLString = lx
local wege = JP.s.farms[1].reihe.wege
T.ok(wege[1].z.teile[1].art == "trog" and wege[1].z.teile[1].stand == 100, "das Futter bleibt")
T.ok(wege[1].z.teile[2].art == "erledigt" and wege[1].z.teile[2].stand == 40, "Zaun gilt als erledigt")
T.ok(wege[2].z.teile[1].art == "erledigt" and wege[2].z.teile[1].stand == 80, "auch allein")

-- ------------------------------------------------------------------ Abladestellen (nur Spieler-PC)
local welt, karte, rufe, hilfe = {}, {}, 0, {}
local anfragen, frei = {}, 0
g_i3DManager = { loadSharedI3DFileAsync = function(_, datei, a, b_, fn, ziel, args)
        rufe = rufe + 1
        T.eq(datei, "data/shared/assets/marker/markerIconUnload.i3d", "das Symbol des Spiels")
        anfragen[#anfragen + 1] = { fn = fn, ziel = ziel, args = args }
        return #anfragen
    end, releaseSharedI3DFile = function() frei = frei + 1 end }
local knoten = 0
getChildAt = function() knoten = knoten + 1 return 1000 + knoten end
getRootNode = function() return 1 end
link = function() end
local altSet, altDel = setWorldTranslation, delete
setWorldTranslation = function(n, x, y, z) welt[n] = { x = x, z = z } end
delete = function(n) welt[n] = nil end
addToPhysics = function() end
g_currentMission.addTriggerMarker = function(_, n) karte[n] = true end
g_currentMission.removeTriggerMarker = function(_, n) karte[n] = nil end
g_currentMission.addExtraPrintText = function(_, t) hilfe[#hilfe + 1] = t end
NPCHotspot = { new = function(npc) return { npc = npc, setWorldPosition = function() end, getWorldPosition = function() return 0, 0 end, delete = function() end } end }
g_currentMission.addMapHotspot = function() end
g_currentMission.removeMapHotspot = function() end
local altPlayer = g_localPlayer
local spieler = { x = 123, z = 200 }
g_localPlayer = { getPosition = function() return spieler.x, 0, spieler.z end }
local zettel = {}
HW.brett.daten = function() return { zettel = zettel } end
HW.brett.wer = function() return "Gemeinde" end
HW.brett.stellenName = function(t) return t.sname end
JP.daten = function() return nil end
local function laden()
    for _, a in ipairs(anfragen) do
        if not a.fertig then a.fertig = true a.fn(a.ziel, 500 + _, 0, a.args) end
    end
end
local function anzahl() local n = 0 for _ in pairs(karte) do n = n + 1 end return n end
local function auftrag(o)
    o = o or {}
    return { an = o.an ~= false, fertig = o.fertig, gescheitert = o.weg, wer = "gemeinde",
        teile = { { art = "ort", was = "stamm", x = 100, z = 200, stand = o.stand or 0, ziel = 1, sname = "Markt" } } }
end

HW.isModuleOn, HW.settings.isOn = function() return true end, function() return true end
-- Server ohne Grafik: nie eine Bildfunktion
g_dedicatedServer = {}
zettel = { auftrag() }
A.update(2000)
T.ok(rufe == 0 and #hilfe == 0, "Server: nichts")
g_dedicatedServer = nil

zettel = { auftrag({ an = false }) }
A.update(2000)
T.eq(rufe, 0, "nicht angenommen: nichts")
zettel = { auftrag() }
A.update(2000)
laden()
for k, v in pairs(HW.warned or {}) do print(k, v) end
T.eq(anzahl(), 1, "Symbol am Boden")
T.ok(next(M.stellen) ~= nil, "Symbol auf der Karte")
A.update(16)
T.ok(#hilfe >= 1 and string.find(hilfe[#hilfe], "23 m", 1, true) and string.find(hilfe[#hilfe], "1 Stamm", 1, true), "Hilfezeile: " .. tostring(hilfe[#hilfe]))
local n = #hilfe
A.update(16); A.update(16)
T.eq(#hilfe, n + 2, "jedes Bild")
spieler.x = 300
A.update(300)
n = #hilfe
A.update(16)
T.eq(#hilfe, n, "zu weit: keine Zeile")
for _, fall in ipairs({ { fertig = true }, { weg = true }, { stand = 1 } }) do
    zettel = { auftrag() }; A.update(1000); laden()
    T.eq(anzahl(), 1, "steht wieder")
    zettel = { auftrag(fall) }; A.update(1000)
    T.eq(anzahl(), 0, "erledigt oder abgebrochen: weg")
    T.ok(next(M.stellen) == nil, "auch auf der Karte")
end
-- waehrend des Ladens erledigt: nichts bleibt haengen
zettel = { auftrag() }; A.update(1000)
zettel = {}; A.update(1000); laden()
T.eq(anzahl(), 0, "spaet geladen, schon weg")
-- Hofwechsel
zettel = { auftrag() }; A.update(1000); laden()
local meinHof = JP.spur.meinHof
JP.spur.meinHof = function() return 0 end
A.update(1000)
T.eq(anzahl(), 0, "ohne Hof: weg")
JP.spur.meinHof = meinHof
A.update(1000); laden()
T.eq(anzahl(), 1, "wieder da")
local vorher = frei
JP.abbau()
T.ok(anzahl() == 0 and next(M.stellen) == nil and frei > vorher, "Spielende: alles weg und freigegeben")

-- die Sicht traegt Ziel und Anleitung
g_localPlayer, setWorldTranslation, delete, NPCHotspot = altPlayer, altSet, altDel, nil
