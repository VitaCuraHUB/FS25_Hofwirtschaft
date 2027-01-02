-- Orte und Leute, Ware zur Person, eigene Saetze, Post, Fragen, Glueck, Jahrestag, Spuren, hofLeben, Anzeige,
-- alte Spielstaende. Auf der gemessenen Karte (mapId MapUS) und auf einer fremden.
reloadMod{ dedicated = true }

local J = JStub              -- reloadMod baut JStub neu: nach jedem setup neu holen
local meldungen

local function setup(o)
    o = o or {}
    meldungen = {}
    local JP = JStub.setup{ vorStart = function()
        g_currentMission.missionInfo.mapId = o.karte or "MapUS"
        g_currentMission.hofLeben = { api = 1, stand = {}, hoerer = { pruef = function(art, farmId, d)
            meldungen[#meldungen + 1] = { art = art, farmId = farmId, d = d }
        end, kaputt = function() error("Hoerer kaputt") end } }
    end }
    J = JStub
    local texte = g_i18n.texts["FS25_Hofwirtschaft"]
    for _, key in ipairs({ "hw_jp_s_e1_wf_t", "hw_jp_s_e1_wf_s", "hw_jp_scheune1_q", "hw_jp_scheune1_q_foerster",
        "hw_jp_scheune1_g1", "hw_jp_scheune1_j1", "hw_jp_scheune1_p1", "hw_jp_scheune1_p2" }) do
        texte[key] = key == "hw_jp_scheune1_j1" and "Laeuft %s noch?" or "Text " .. key
    end
    return JP
end

-- erweitert die Beispieldaten um alles Neue
local function erweitern(JP, glueck)
    local s = JP.VORHABEN[1]
    s.wer, s.jahrestag = "werkstatt", true
    local e1, e2 = s.etappen[1], s.etappen[2]
    e1.text = { feld = "hw_jp_s_e1_wf", tiere = "hw_jp_fehlt" }
    e1.post = { "hw_jp_scheune1_p1" }
    e1.frage = { id = "etikett", art = "text" }
    e1.glueck = glueck
    e1.freude = nil
    e2.post = { "hw_jp_scheune1_p2" }
    e2.frage = { id = "jonas", art = "wahl", wahl = { "henning", "foerster" } }
    e1.warten, e2.warten = 1, 0
    e2.freude = nil
    JP.ZEILEN.JF_a = { seite = "feld", teile = function(_, c)
        assert(c.wer == "werkstatt" or c.wer ~= nil, "c.wer fehlt")
        return { { art = "ort", was = "ladung", waren = { "WHEAT" }, ziel = 1000, station = "dorf", sname = "Dorf", x = 1, z = 2 },
            { art = "liefer", ware = "WHEAT", ziel = 500, station = "fern", sname = "Fern", x = 900, z = 900 } }
    end }
    J.hb = { staelle = {}, verbrauchFutter = 1000, stationen = {
        { id = "nah", name = "Bei Henning", x = -260, z = -720, preise = { WHEAT = 1 } },
        { id = "fern", name = "Fern", x = 900, z = 900, preise = { WHEAT = 2 } } } }
end

local function annehmen(JP)
    local st = JP.hof(1)
    T.ok(J.knopf("angebot:scheune:1", "ja"), "angenommen")
    T.ok(J.knopf("wahl:reihe:1", "wahl"), "gewaehlt")
    return st.reihe
end

local function briefe(farmId)
    local out = {}
    for _, n in ipairs(HW.noteStore.farms[farmId] or {}) do
        if string.find(n.key, "^hw_jp_scheune1_[pgj]") ~= nil then out[#out + 1] = n.key end
    end
    return out
end

local function meldung(art)
    for _, m in ipairs(meldungen) do
        if m.art == art then return m end
    end
    return nil
end

local function zeile(muster)
    for _, r in ipairs(HW.jahr.zeilen(1) or {}) do
        if string.find(r.key, muster, 1, true) ~= nil then return r end
    end
    return nil
end

-- ------------------------------------------------------------------ Orte
local JP = setup()
T.ok(JP.karteStimmt(), "gemessene Karte")
for wer, l in pairs(JP.LEUTE) do
    if l.ort ~= "feld" then
        T.ok(JP.ORTE[l.ort] ~= nil, "Ort von " .. wer)
        local s = JP.ort(wer)
        T.ok(s ~= nil and s.id == "jp:" .. l.ort and s.name == "hw_jp_ort_" .. l.ort, "Stationsformat " .. wer)
        local x, y, z, ry = JP.standplatz(wer)
        T.ok(x ~= nil and y ~= nil and z ~= nil and ry ~= nil, "Standplatz " .. wer)
    end
end
local w = JP.ORTE.wagner
local gemessen = { w.ablade, w.stand }
T.ok(w.ablade ~= nil and w.stand ~= nil, "Messwerte eingetragen")
w.ablade, w.stand = nil, nil
local s = JP.ort("werkstatt")
T.ok(math.abs(s.x - w.x) < 0.01 and math.abs(s.z - (w.z + 15)) < 0.01, "ablade 15 m vor dem Gebaeude")
local x, _, z = JP.standplatz("werkstatt")
T.ok(math.abs(z - (w.z + 7)) < 0.01, "stand 7 m davor")
JP.ORTE.wagner.stand = { x = 5, z = 6, ry = 90 }
x, _, z = JP.standplatz("werkstatt")
T.ok(x == 5 and z == 6, "gemessene Stelle geht vor")
w.ablade, w.stand = gemessen[1], gemessen[2]
g_fieldManager = { fields = { { farmland = { id = 7, getNPC = function() return { title = "Bauer Kurz" } end }, areaHa = 2, posX = 11, posZ = 12 },
    { farmland = { id = 8, getNPC = function() return { title = "Bauer Kurz" } end }, areaHa = 5, posX = 21, posZ = 22 } } }
local altLand = g_farmlandManager
g_farmlandManager = { getFarmlandOwner = function() return 0 end }
s = JP.ort("nachbar", "Bauer Kurz")
T.ok(s ~= nil and s.x == 21 and s.id == "jp:feld", "Nachbar: Mitte der groessten Flaeche")

-- ------------------------------------------------------------------ Etappe 1: Ware zur Person, eigener Satz
erweitern(JP, "wort")
W = JP.WERTE
W.glueckChance = 100
local v = annehmen(JP)
local st = JP.hof(1)
local weg = v.wege[1]
T.eq(weg.kid, "JF_a", "Zeile")
T.eq(weg.z.teile[1].station, "jp:wagner", "ort-Teil faehrt zur Person")
T.eq(weg.z.teile[1].sname, "hw_jp_ort_wagner", "Ortsname als Schluessel")
T.ok(math.abs(weg.z.teile[1].z - w.ablade.z) < 0.01, "Stelle")
T.eq(weg.z.teile[1].ziel, 1000, "Menge bleibt")
T.eq(weg.z.teile[2].station, "nah", "liefer: Annahme am Ort bevorzugt")
T.eq(weg.z.teile[2].ziel, 500, "Menge bleibt")
T.ok(meldung("jp_angenommen") ~= nil and meldung("jp_angenommen").d.id == "scheune", "hofLeben angenommen")
T.eq(meldung("jp_etappe").d.etappe, 1, "hofLeben Etappe")

local k = J.karte("etappe:reihe")
local alles = table.concat(k.lines, "\n")
T.ok(alles:find("!hw_jp_z_JF_a_t", 1, true) and not alles:find("!hw_jp_s_e1_wf_t", 1, true), "die Karte sagt, was zu tun ist, nicht die Geschichte")
T.ok(not alles:find("!hw_jp_z_JF_a_s", 1, true), "die Karte bleibt knapp: der Regelsatz steht unter Heute")
T.ok(alles:find("!hw_jp_z_JF_c_t", 1, true), "ohne eigenen Text bleibt die Zeile")

local sicht = JP.sicht(1)
T.eq(sicht.reihe.stand, "offen", "Stand offen")
T.eq(sicht.reihe.wer, "werkstatt", "wer ist die Kennung")
T.eq(sicht.reihe.slot, "reihe", "Platz")
T.eq(sicht.reihe.wege[1].tk, "hw_jp_s_e1_wf", "Text-Schluessel in der Sicht")
local r = zeile("hwJahr:reihe")
local imBlatt = ""
for _, b in ipairs(r ~= nil and r.blatt or {}) do imBlatt = imBlatt .. tostring(b[1]) .. " " .. tostring(b[2]) .. "\n" end
T.ok(imBlatt:find("hw_jp_z_JF_a_t", 1, true) and not imBlatt:find("hw_jp_s_e1_wf_t", 1, true), "Heute sagt, was zu tun ist")
T.ok(r.x ~= nil and math.abs(r.z - w.ablade.z) < 0.01, "Karte-Knopf zeigt auf den Ort")

-- Rechnung vom Besuch aus
T.ok(JP.bezahlen(1, "reihe"), "bezahlt")
T.ok(v.rechnung.ok, "bezahlt")
T.eq(JP.sicht(1).reihe.stand, "halb", "Stand halb")

-- Frage als Text
T.ok(k.buttons[1] ~= nil, "Knoepfe")
local btn
for _, b in ipairs(J.karte("etappe:reihe").buttons) do if b.id == "name:q_etikett" then btn = b end end
T.ok(btn ~= nil and btn.text == "!hw_jp_scheune1_q", "Frageknopf")
local fz = zeile(":frage:etikett")
T.ok(fz ~= nil and fz.aktion ~= nil, "Frage in Heute")
local ok, text = J.knopf("etappe:reihe", "name:q_etikett:   ")
T.ok(not ok and text == "!hw_jp_ui_antwort_leer", "leer wird abgelehnt")
T.ok(J.knopf("etappe:reihe", "name:q_etikett: Gute|Kiste"), "beantwortet")
T.eq(v.merk.antwort.etikett, "GuteKiste", "gesaeubert gemerkt")
T.ok(zeile(":frage:etikett") == nil, "Frage weg")

-- Glueck "wort" und Brief
J.liefereAlles(1)
T.eq(v.zustand, "warten", "Etappe geschafft, ein Wegepaar reicht")
T.eq(v.glueckWar, true, "Glueck gezogen")
T.eq(table.concat(briefe(1), ","), "hw_jp_scheune1_g1", "Gluecks-Satz sofort, Brief noch nicht")
J.monat(1)
T.eq(briefe(1)[2], "hw_jp_scheune1_p1", "Brief beim naechsten Monatswechsel")

-- Etappe 2: Wahlfrage; Stand "warten"
v = st.reihe
if v.zustand == "warten" then J.monat(1) end
T.eq(v.etappe, 2, "Etappe 2")
local wk
for _, b in ipairs(J.karte("etappe:reihe").buttons) do
    if b.id == "antw:jonas:foerster" then wk = b end
end
T.ok(wk ~= nil and wk.text == "!hw_jp_scheune1_q_foerster" and wk.confirm ~= nil, "Antwortknopf")
T.ok(not J.knopf("etappe:reihe", "antw:jonas:niemand"), "unbekannte Antwort")
T.ok(J.knopf("etappe:reihe", "antw:jonas:foerster"), "Antwort")

-- Speichern und Laden
local vorher = HW.codec.encode(JP.s)
local xml = createXMLFile("t", "leben.xml", "t")
HW.modules.jahr.onSave(xml, "t.jahr")
JP.s = { farms = {} }
HW.modules.jahr.onLoad(xml, "t.jahr")
T.eq(HW.codec.encode(JP.s), vorher, "Speichern und Laden ohne Verlust")
st = JP.hof(1)
v = st.reihe

-- bis zur Uebergabe; die Lieferung legt Fahrzeuge an
Stub.vehicle(1, "m1.xml", 5000)      -- gehoert nicht zur Lieferung
local liefern = g_currentMission.hofMaschine.liefern
local neu
g_currentMission.hofMaschine.liefern = function(farmId, m, o, fertig)
    neu = Stub.vehicle(farmId, m.files[1], 100000)
    return liefern(farmId, m, o, fertig)
end
for _ = 1, 8 do
    if v.zustand == "etappe" then
        JP.bezahlen(1, "reihe")
        J.liefereAlles(1)
    end
    J.monat(1)
    if v.zustand == "uebergabe" then break end
end
T.eq(v.zustand, "uebergabe", "Uebergabe")
T.eq(JP.sicht(1).reihe.stand, "fertig", "Stand fertig")
T.ok(J.knopf("uebergabe:reihe", "abholen"), "abgeholt")
local f = st.fertig[1]
T.eq(f.uids[1], neu.uniqueId, "Kennung der gelieferten Maschine")
T.eq(#f.uids, 1, "nur die neue")
T.eq(f.antwort.etikett, "GuteKiste", "Antwort wandert mit")
T.eq(f.antwort.jonas, "foerster", "zweite Antwort")
T.ok(f.spur ~= nil and f.spur.ort == "wagner", "Spur an der Wagnerei")
local mf = meldung("jp_fertig")
T.ok(mf ~= nil and mf.d.id == "scheune" and mf.d.uids[1] == neu.uniqueId, "hofLeben fertig")
local masch = g_currentMission.hofLeben.stand.maschinen(1)
T.ok(masch[1].name == "Marke 1" and masch[1].uids[1] == neu.uniqueId and masch[1].id == "scheune", "stand.maschinen")
local sf = JP.sicht(1).fertig[1]
T.ok(sf.spur ~= nil and sf.uids ~= nil and sf.antwort ~= nil, "Sicht mit Spur, Kennungen, Antworten")

-- Jahrestag, hoechstens ein Brief je Monat
J.knopf("maschinen", "name:1:Rosi")
st.briefe[#st.briefe + 1] = { key = "hw_jp_scheune1_p1", args = {}, ab = HW.month() + 12, von = "x" }
local davor = #briefe(1)
J.monat(12)
T.eq(#briefe(1), davor + 1, "ein Brief je Monat")
J.monat(1)
T.eq(#briefe(1), davor + 2, "der andere im naechsten")
local jt = false
for _, n in ipairs(HW.noteStore.farms[1]) do
    if n.key == "hw_jp_scheune1_j1" then jt = n.args[1] == "Rosi" end
end
T.ok(jt, "Jahrestag mit Taufname")
J.monat(1)
T.eq(#briefe(1), davor + 2, "nur einmal")

-- Dorfprojekt
meldungen = {}
for _, fn in ipairs(HW.brett.dorfFertig) do fn("brunnen") end
T.ok(meldung("dorf_fertig") ~= nil and meldung("dorf_fertig").d.projekt == "brunnen", "hofLeben Dorf")
T.eq(st.festWartet, nil, "nur der Speicher bringt die Einweihung")

-- Abbruch meldet und nimmt die Briefe mit
JP = setup()
erweitern(JP)
v = annehmen(JP)
JP.bezahlen(1, "reihe")
J.liefereAlles(1)
T.eq(#JP.hof(1).briefe, 1, "Brief wartet")
T.ok(J.knopf("warten:reihe", "nein"), "abgebrochen")
T.eq(#JP.hof(1).briefe, 0, "Brief weg")
T.ok(meldung("jp_abbruch") ~= nil, "hofLeben Abbruch")

-- ------------------------------------------------------------------ Glueck "rechnung"
JP = setup()
erweitern(JP, "rechnung")
JP.WERTE.glueckChance = 100
v = annehmen(JP)
JP.bezahlen(1, "reihe")
J.liefereAlles(1)
J.monat(1)
T.eq(v.etappe, 2, "Etappe 2")
T.eq(v.rechnung.betrag, JP.runde(JP.rechnungen(JP.defVon(v), v.e)[2] * 0.9, 100), "ein Zehntel kleiner")
T.eq(v.glueckRabatt, nil, "verbraucht")
JP = setup()
erweitern(JP, "rechnung")
JP.WERTE.glueckChance = 0
v = annehmen(JP)
JP.bezahlen(1, "reihe")
J.liefereAlles(1)
T.eq(v.glueckWar, nil, "ohne Treffer nichts")

-- ------------------------------------------------------------------ fremde Karte: wie vorher
JP = setup{ karte = "MapEU" }
erweitern(JP)
T.ok(JP.ort("werkstatt") == nil and JP.standplatz("werkstatt") == nil, "keine Orte")
v = annehmen(JP)
T.eq(v.wege[1].z.teile[1].station, "dorf", "Ware wie vorher")
T.eq(v.wege[1].z.teile[2].station, "fern", "Annahme wie vorher")
T.ok(not table.concat(J.karte("etappe:reihe").lines, "\n"):find("hw_jp_s_e1_wf", 1, true), "Text der Zeile")

-- ------------------------------------------------------------------ Spielstand von 1.10.0
JP = setup()
erweitern(JP)
local alt = { farms = { [1] = { start = HW.month() - 30, nr = 2, monat = HW.month(), anwesend = HW.month(),
    paare = 0, gesperrt = {}, letzteTags = {}, fertig = { { id = "scheune", kapitel = 1, nr = 1, monat = HW.month() - 3,
    name = "Marke 1", files = { "m1.xml" } } } } } }
local x2 = createXMLFile("t", "alt.xml", "t")
setXMLString(x2, "t.jahr#daten", HW.codec.encode(alt))
HW.modules.jahr.onLoad(x2, "t.jahr")
JP.spurGeprueft = {}
J.takt()
local af = JP.hof(1).fertig[1]
T.ok(af.spur ~= nil and af.spur.ort == "wagner", "Spur nachgetragen")
T.ok(JP.sicht(1).fertig[1].name == "Marke 1", "Sicht")
T.eq(#JP.hof(1).briefe, 0, "keine alte Post")

g_farmlandManager = altLand
g_fieldManager = nil
