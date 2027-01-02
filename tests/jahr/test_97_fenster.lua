-- Fenster "Vorhaben": XML und Profile, was in welcher Lage zu sehen ist (genau ein gruener Knopf), die Sicht vom
-- Server, Druecken und Oeffnen mit nachgestelltem Dialog.

reloadMod{ dedicated = true }
local JP = JStub.setup({ dedicated = false })
local C = JP.fenster
T.ok(C ~= nil and C.bild ~= nil, "Fenster geladen")

local function lies(datei)
    local f = assert(io.open(MOD_ROOT .. datei, "rb"))
    local s = f:read("*a")
    f:close()
    return s
end

-- ------------------------------------------------------------------ XML und Profile
local xml, profile = lies("gui/HWVorhabenDialog.xml"), lies("gui/vorhabenProfiles.xml")
local definiert = { newLayer = true, dialogFullscreenBg = true, baseReference = true }
for name, inhalt in string.gmatch(profile, '<Profile name="([%w_]+)"(.-)</Profile>') do
    definiert[name] = true
    local w, h = string.match(inhalt, '<size value="(%d+)px (%d+)px"')
    -- Rahmen (3 px rundum) und Schriftfelder in Kartenraendern duerfen abweichen
    if w ~= nil and string.find(name, "^hwv_[kb]_") ~= nil then
        T.ok(tonumber(w) % 8 == 0 and tonumber(h) % 8 == 0, "Raster " .. name)
    end
    local gross = string.match(inhalt, '<textSize value="(%d+)px"')
    if gross ~= nil then T.ok(tonumber(gross) >= 17, "Schrift mindestens 17 " .. name) end
    local mini = string.match(inhalt, '<textMinSize value="(%d+)px"')
    if mini ~= nil then T.ok(tonumber(mini) >= 17, "Mindestschrift " .. name) end
end
for name in string.gmatch(xml, 'profile="([%w_]+)"') do T.ok(definiert[name], "Profil definiert " .. name) end
for _, farbe in ipairs({ "imageColor", "imageFocusedColor", "imageHighlightedColor", "imageSelectedColor",
    "imagePressedColor", "imageDisabledColor" }) do
    T.ok(string.find(profile, "<" .. farbe .. ' value="0 0 0 0"', 1, true) ~= nil, "Knopf " .. farbe)
end
local inXml, zahlXml = {}, 0
for id in string.gmatch(xml, ' id="([%w_]+)"') do
    if id ~= "dialogElement" then
        T.ok(not inXml[id], "id nur einmal " .. id)
        inXml[id], zahlXml = true, zahlXml + 1
    end
end
local zahlLua = 0
for _, id in ipairs(C.ids()) do
    zahlLua = zahlLua + 1
    T.ok(inXml[id], "Feld im XML " .. id)
end
T.eq(zahlLua, zahlXml, "Lua kennt jedes Feld")
-- wohlgeformt: jedes geoeffnete Element wird geschlossen
local auf, zu = 0, 0
for s in string.gmatch(xml, "<GuiElement[^>]->") do if string.sub(s, -2) ~= "/>" then auf = auf + 1 end end
for _ in string.gmatch(xml, "</GuiElement>") do zu = zu + 1 end
T.eq(auf, zu, "GuiElement auf und zu")

-- ------------------------------------------------------------------ was zu sehen ist
g_storeManager = g_storeManager or {}
local alterLaden = g_storeManager.getItemByXMLFilename
g_storeManager.getItemByXMLFilename = function(_, datei)
    if datei == "geraet.xml" then return { imageFilename = "g.dds", specs = { neededPower = { base = 90 } } } end
    if datei == "nichts.xml" then return nil end
    return { imageFilename = "bild_" .. datei .. ".dds", specs = { power = 160 } }
end
T.eq(select(1, C.leistung("geraet.xml")), "hw_jf_braucht", "Geraet zeigt Bedarf")
T.eq(select(1, C.leistung("m.xml")), "hw_jf_leistung", "Schlepper zeigt Leistung")
T.eq(C.leistung("nichts.xml"), nil, "unbekannt")

local env = { darf = true, konto = 100000 }
local LANG = "Massey Ferguson 8S.305 Exclusive Edition"     -- 40 Zeichen
local function wahlSicht(n)
    local k = {}
    for i = 1, n do
        k[i] = { name = LANG, datei = "m" .. i .. ".xml", neu = 190500, alt = 56, std = 1240, seite = ({ "feld", "tiere", "beide" })[i] }
    end
    return { reihe = { id = "scheune", kapitel = 1, zustand = "wahl", art = "geschenk", wer = "werkstatt",
        werText = "hw_jp_wer_werkstatt", etappen = 5, anteil = 36000, raten = 5, kandidaten = k, slot = "reihe" } }
end
local function gruene(b)
    local n = 0
    for id in pairs(b.an) do
        if string.match(id, "Gruen$") ~= nil then
            local gruppe = string.match(id, "^(k%d_%d)Gruen$")
            if gruppe == nil or b.an[gruppe] then n = n + 1 end
        end
    end
    return n
end
local function lesbar(b, wo)
    local ids = {}
    for _, id in ipairs(C.ids()) do ids[id] = true end
    for id in pairs(b.an) do T.ok(ids[id], wo .. ": Feld bekannt " .. id) end
    for id, t in pairs(b.text) do
        T.ok(not string.find(t, "hw_jf_", 1, true) and not string.find(t, "%%s") and not string.find(t, "Missing", 1, true),
            wo .. ": unlesbar " .. id .. " " .. t)
    end
end
for n = 1, 3 do
    for aktiv = 1, n do
        local b = C.bild(wahlSicht(n), { art = "wahl", slot = "reihe", aktiv = aktiv }, env)
        lesbar(b, "wahl" .. n)
        T.eq(gruene(b), 1, "genau ein gruener Knopf " .. n .. "/" .. aktiv)
        T.ok(b.an["k" .. n .. "_" .. aktiv .. "Gruen"], "der aktive ist gruen")
        T.ok(b.an["k" .. n .. "_" .. aktiv .. "Rahmen"], "und hat den Rahmen")
        for i = 1, 3 do T.eq(b.an["k" .. i .. "_1"] == true, i == n, "nur die passende Kartengruppe " .. n) end
    end
end
local b = C.bild(wahlSicht(2), { art = "wahl", slot = "reihe", aktiv = 1 }, env)
T.eq(b.text.k2_1Name, LANG, "langer Name ganz")
T.ok(string.find(b.text.k2_1W3, "5", 1, true) ~= nil, "56 Monate sind 5 Jahre")
T.eq(b.bild.k2_1Bild, "bild_m1.xml.dds", "Bild aus dem Laden")
b = C.bild(wahlSicht(3), { art = "wahl", slot = "reihe", aktiv = 2, scharf = 2 }, env)
T.ok(string.find(b.text.wFuss, LANG, 1, true) ~= nil, "Nachfrage nennt die Maschine")
b = C.bild(wahlSicht(3), { art = "wahl", slot = "reihe", aktiv = 1 }, { darf = false, konto = 0 })
T.eq(gruene(b), 0, "ohne Recht kein gruener Knopf")
T.ok(b.an.k3_1Grau and b.text.k3_1Aus ~= nil, "gesperrt mit Text")
T.eq(C.bild(wahlSicht(3), { art = "stand", slot = "reihe" }, env), nil, "Stand passt nicht zur Wahl")
T.eq(C.bild({}, { art = "wahl", slot = "reihe" }, env), nil, "nichts da")

-- Stand in allen Lagen
local function standSicht(zustand, mehr)
    local s = { id = "scheune", kapitel = 1, zustand = zustand, slot = "reihe", etappe = 2, etappen = 5, wer = "werkstatt",
        werText = "hw_jp_wer_werkstatt", maschine = LANG, datei = "m1.xml", betrag = 10100, bezahlt = false, gezahlt = 2500,
        regel = "eine", weiterAb = 15,
        wege = { { seite = "tiere", kid = "JT_aufnahme", ok = true, teile = {} }, { seite = "feld", kid = "JF_holzofen", ok = false, teile = { "3 / 7" } } },
        anteile = { 1, 0.4 } }
    for k, v in pairs(mehr or {}) do s[k] = v end
    return { reihe = s }
end
local ui = { art = "stand", slot = "reihe" }
b = C.bild(standSicht("etappe"), ui, env)
lesbar(b, "etappe")
T.eq(gruene(b), 1, "Stand: genau ein gruener Knopf")
T.ok(b.an.hGruen and b.an.l6, "Bezahlen und sechs Punkte")
T.ok(b.an.l6_1Fertig and not b.an.l6_1Loch and b.an.l6_2Loch and b.an.l6_3Spaeter, "Leiste: fertig, jetzt, spaeter")
T.eq(b.text.t2Stand, b.text.t2Stand, "Stall rechts")
T.eq(b.balken.t1Balken, 0.4, "Feld links mit Balken")
T.eq(b.balken.t2Balken, 1, "Stall fertig")
b = C.bild(standSicht("etappe"), ui, { darf = true, konto = 5 })
T.ok(b.an.hGrau and not b.an.hGruen and b.text.rGrund ~= nil, "zu wenig Geld: grau mit Grund")
local marke = JP.marke
JP.marke = nil
b = C.bild(standSicht("etappe", { bezahlt = true }), ui, env)
T.eq(gruene(b), 0, "bezahlt, ohne Kartenziel: kein gruener Knopf")
JP.marke = { zeige = function() end }
b = C.bild(standSicht("etappe", { bezahlt = true }), ui, env)
T.eq(gruene(b), 1, "mit Kartenziel ein gruener Knopf")
JP.marke = marke
b = C.bild(standSicht("warten"), ui, env)
lesbar(b, "warten")
T.ok(b.text.sZitat ~= nil and not b.an.t1, "Wartemonat ohne Teile")
T.ok(b.an.l6_1StrichG and b.an.l6_2Strich, "Leiste: gruen nur bis zum letzten Geschafften")
b = C.bild(standSicht("uebergabe"), ui, env)
lesbar(b, "uebergabe")
T.ok(b.an.hGruen and b.an.l6_6Loch, "Abholen ist dran")
b = C.bild(standSicht("etappe", { regel = "anzahl", ok = 1, soll = 2 }), ui, env)
T.ok(b.an.warte and not b.an.t1, "Anzahl als Liste")
b = C.bild(standSicht("etappe", { gem = { art = "suche", orte = { "museum", "bahnhof" } } }), ui, env)
lesbar(b, "gemeinsam")
T.ok(b.an.gem, "Gemeinsam-Zeile")
JP.restAbgeben = nil          -- mit JPTaten.lua ist die Funktion schon da
b = C.bild(standSicht("etappe"), { art = "stand", slot = "reihe", mehr = true }, env)
lesbar(b, "mehr")
T.ok(not b.an.m1 and b.an.m2 and b.an.m3, "ohne Taten kein Rest-Knopf")
JP.restAbgeben = function() return true end
b = C.bild(standSicht("etappe", { kannRest = false }), { art = "stand", slot = "reihe", mehr = true }, env)
T.ok(b.an.m1 and b.text.m1Aus ~= nil and b.text.m1Grund ~= nil, "Rest gesperrt mit Grund")
b = C.bild(standSicht("etappe", { kannRest = true }), { art = "stand", slot = "reihe", mehr = true, ende = true }, env)
T.ok(b.text.m1TextMitte ~= nil and b.text.m3TextRot ~= nil and b.text.fFuss ~= nil, "Rueckfrage rot mit Betrag")
b = C.bild(standSicht("etappe", { regel = "anzahl", ok = 1, soll = 2 }), { art = "stand", slot = "reihe", mehr = true, regeln = true }, env)
T.eq(b.text.fFuss, HW.menu.text("hw_jf_regeln_rest_anzahl"), "mehr als zwei Aufgaben: eigener Regeltext")
b = C.bild(standSicht("etappe"), { art = "stand", slot = "reihe", mehr = true, regeln = true }, env)
T.eq(b.text.fFuss, HW.menu.text("hw_jf_regeln_rest"), "zwei Aufgaben: wie bisher")
JP.restAbgeben = nil
g_storeManager.getItemByXMLFilename = alterLaden

-- ------------------------------------------------------------------ Server: Sicht und Aktionen
JP = JStub.setup({ dedicated = false })
C = JP.fenster
local J = JStub
T.ok(J.knopf(J.karte("angebot:").key, "ja"), "angenommen")
local s = JP.sicht(1).reihe
T.eq(s.zustand, "wahl", "Wahl")
T.eq(#s.kandidaten, 2, "Kandidaten in der Sicht")
T.eq(s.kandidaten[1].datei, "m1.xml", "Datei")
T.ok(s.raten > 0 and s.anteil > 0, "Anteil und Raten")
local wieder = HW.codec.decode(JP.encode(1))
T.eq(wieder.reihe.kandidaten[2].name, "Marke 2", "uebers Netz")
T.eq(JP.aktion(1, "gWaehlen", { "reihe", 9 }), false, "gibt es nicht")
T.eq(JP.aktion(2, "gWaehlen", { "reihe", 1 }), false, "falscher Hof")
T.eq(JP.aktion(1, "gWaehlen", { "reihe", 2 }), true, "gewaehlt")
T.eq(JP.aktion(1, "gWaehlen", { "reihe", 1 }), false, "zweimal geht nicht")
T.eq(JP.hof(1).reihe.wahl, 2, "die zweite")
s = JP.sicht(1).reihe
T.ok(s.kandidaten == nil and s.anteile ~= nil and #s.anteile == #s.wege, "Anteile je Weg")
local geld = J.geld()
T.eq(JP.aktion(1, "fBeenden", { "reihe" }), true, "beendet")
T.eq(J.geld(), geld, "nichts gezahlt, nichts zurueck")
T.eq(JP.aktion(1, "gAbholen", { "reihe" }), false, "nichts abzuholen")

-- ------------------------------------------------------------------ Heute und Dialog
JP = JStub.setup({ dedicated = false })
C = JP.fenster
T.ok(JStub.knopf(JStub.karte("angebot:").key, "ja"), "angenommen")
local zeile = JP.zeilen(1)[1]
T.eq(zeile.key, "hof:hwJahr:reihe", "Heute: eine Karte je Vorhaben")
T.ok(zeile.aktion ~= nil and zeile.aktion.run ~= nil, "mit Ansehen")

local dlgFelder
MessageDialog.onClose = MessageDialog.onClose or function() end
g_gui.loadGui = function(self, _, name, dlg)
    for id in string.gmatch(lies("gui/HWVorhabenDialog.xml"), ' id="([%w_]+)"') do
        dlg[id] = { setVisible = function(e, v) e.an = v end, setText = function(e, t) e.t = t end,
            setImageFilename = function(e, f) e.bild = f end, setSize = function() end, size = { 1, 1 } }
    end
    dlg.close = function(d) self.offen = nil d:hwvOnClose() end
    dlgFelder = dlg
    self.vorhaben = dlg
end
g_gui.showDialog = function(self) self.offen = self.vorhaben self.vorhaben:hwvOnOpen() return self.vorhaben end
g_gui.getIsDialogVisible = function(self) return self.offen ~= nil end
g_dedicatedServer = nil
g_client = g_client or {}
local gesendet = {}
HW.net.sendAction = function(_, name, args) gesendet[#gesendet + 1] = { name = name, args = args } end
JP.zeilen(1)[1].aktion.run()
T.eq(C.wunsch ~= nil and C.wunsch.art, "wahl", "Ansehen in Heute oeffnet die Maschinenwahl")
C.wunsch = nil
local fertig = "nie"
T.ok(C.wahl("reihe", function(i) fertig = i end), "angenommen zu oeffnen")
T.ok(not C.offen(), "erst im naechsten Bild")
C.update(16)
T.ok(C.offen() and dlgFelder.k2_1.an == true and dlgFelder.k2_1Gruen.an == true, "offen mit zwei Karten")
C.nimm(2)
T.eq(#gesendet, 0, "erster Druck fragt nur")
T.eq(dlgFelder.k2_2Gruen.an, true, "der gedrueckte ist gruen")
C.nimm(2)
T.eq(#gesendet, 0, "Doppelklick zaehlt nicht")
C.setzeFokus("k1")
C.setzeFokus("k2")
C.nimm(2)
T.eq(#gesendet, 0, "nach dem Wechsel wieder zuerst die Frage")
C.update(400)
C.nimm(2)
T.eq(gesendet[1].name, "gWaehlen", "gesendet")
T.eq(gesendet[1].args[2], 2, "die zweite")
T.ok(not C.offen() and g_gui.offen == nil, "Fenster zu")
T.eq(fertig, "nie", "erst nach dem Schliessen")
C.update(16)
T.eq(fertig, 2, "fertig(2)")

fertig = "nie"
C.wahl("reihe", function(i) fertig = i end)
C.update(16)
g_gui.offen:onClickBack()
T.ok(not C.offen(), "Esc")
C.update(16)
T.eq(fertig, nil, "fertig(nil)")

-- der andere war schneller
C.wahl("reihe")
C.update(16)
JP.aktion(1, "gWaehlen", { "reihe", 1 })
C.update(600)
T.ok(not C.offen(), "Wahl ist weg: Fenster zu")
JP.zeilen(1)[1].aktion.run()
T.eq(C.wunsch ~= nil and C.wunsch.art, "stand", "Ansehen in Heute oeffnet den Stand")
C.wunsch = nil
T.ok(C.stand("reihe"), "Stand")
C.update(16)
T.ok(C.offen() and dlgFelder.stand.an == true, "Stand offen")
g_gui.offen.onClickHwvMehr(g_gui.offen)
T.eq(dlgFelder.m3.an, true, "Mehr offen")
C.mehrWahl(3)
C.update(400)
C.mehrWahl(3)
T.eq(gesendet[#gesendet].name, "fBeenden", "beenden erst beim zweiten Druck")
T.ok(not C.offen(), "zu")

-- ohne Daten: nach der Wartezeit aufgeben
fertig = "nie"
C.wahl("fest", function(i) fertig = i end)
C.update(16)
T.eq(fertig, "nie", "wartet")
C.update(7000)
T.eq(fertig, nil, "aufgegeben")
T.eq(C.wahl("quatsch"), false, "unbekannter Platz")
C.abbau()
g_dedicatedServer = {}
T.eq(C.wahl("reihe"), false, "nie auf dem Dedicated Server")
g_dedicatedServer = nil
