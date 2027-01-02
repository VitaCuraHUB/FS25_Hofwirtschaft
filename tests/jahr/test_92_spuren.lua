-- Spuren auf der Karte und Besuche: Saetze und Texte, Modelle, Aktivieren-Stellen, Rechnung aus dem Gespraech,
-- Hofschild des Nachbarn, nichts auf dem Dedicated Server. Orte und Standplaetze werden hier nachgestellt, falls
-- JPOrte noch nicht da ist.

local WER = { "werkstatt", "zuchtwartin", "foerster", "brandt", "feuerwehr", "lehrerin", "gemeinde", "nachbar",
    "lueders", "zwillinge", "jemand" }
local STAENDE = { "offen", "halb", "warten", "wahl", "fertig" }
local IDS = { "scheune:1", "scheune:2", "herdbuch:1", "herdbuch:2", "sturm:1", "sturm:2", "regal:1", "hochwasser:1",
    "lehrjahr:1", "nachbar:1", "fest:1", "spielschiff:1", "bagger:1", "muehle:1", "dorffest:1", "gibtsnicht:1" }

local function dateiDa(pfad)
    local _, err = loadfile(pfad)
    return err == nil or not string.find(err, "cannot open", 1, true)
end

local function orte(JP)
    if JP.ORTE == nil then
        JP.ORTE = {}
        for i, n in ipairs({ "wagner", "viehhaendler", "saegewerk", "bauernmarkt", "bagger", "schule", "museum",
            "spielschiff", "muehle", "feuerwache" }) do
            JP.ORTE[n] = { x = i * 100, y = 50, z = i * 100, ry = 0 }
        end
    end
    JP.karteStimmt = function() return JStubKarte ~= false end
    JP.hoehe = function(_, _, sonst) return sonst or 50 end
    JP.standplatz = function(wer)
        if not JP.karteStimmt() or wer == "ohneort" then return nil end
        return 10, 50, 20, 0
    end
end

-- ------------------------------------------------------------------ Texte

reloadMod{ dedicated = false }
local JP = HW.jahr
local S, B = JP.spur, JP.besuch

local function gut(text, wo, laenge)
    T.ok(type(text) == "string" and text ~= "" and not string.find(text, "Missing", 1, true)
        and not string.find(text, "hw_", 1, true) and not string.find(text, "%%s"), wo .. ": " .. tostring(text))
    local _, n = string.gsub(tostring(text), "[^\128-\191]", "")
    T.ok(n <= (laenge or 200), wo .. ": zu lang (" .. n .. ") " .. tostring(text))
end

-- jede Spur, mit und ohne Antwort
local echte = JP.def
for _, k in ipairs(IDS) do
    local id, kap = string.match(k, "^(.-):(%d+)$")
    for _, antwort in ipairs({ false, true }) do
        local f = { id = id, kapitel = tonumber(kap), monat = 27, name = "Roter Baron", taufe = nil }
        if antwort then f.antwort = { widmung = "Fuer Oma", herde = "Wolkenherde", etikett = "Gutes Zeug",
            herdenname = "Wolkenherde", stein = "Wir waren da", flut = "Die nasse Nacht", abschied = "Tschuess",
            schiffsname = "Wolle Wolke" } end
        local satz = S.satz(f)
        gut(satz, "Spur " .. k, 170)
        T.ok(string.find(satz, "Roter Baron", 1, true) ~= nil, "Spur " .. k .. " nennt die Maschine: " .. satz)
        T.ok(string.find(satz, tostring(HW.yearOf(27) + 1), 1, true) ~= nil, "Spur " .. k .. " nennt das Jahr: " .. satz)
    end
    if id ~= "gibtsnicht" then
        T.ok(S.PLATZ[id] ~= nil, "Platz fuer " .. id)
    end
end
T.ok(S.satz({ id = "scheune", kapitel = 1, monat = 3, name = "Fendt", taufe = "Berta" }):find("Berta", 1, true) ~= nil,
    "Taufname vor Maschinenname")

-- Wahl und Texteingabe ueber die Frage der Etappen
local frage = { etappen = { { frage = { id = "w", art = "wahl", wahl = { "henning", "foerster" } } } } }
T.eq((S.antwort(frage, {})), "henning", "ohne Antwort gilt die erste Wahl")
T.eq((S.antwort(frage, { antwort = { w = "foerster" } })), "foerster", "Wahl")
local textfrage = { etappen = { { frage = { id = "t", art = "text" } } } }
T.eq((S.antwort(textfrage, {})), nil, "ohne Antwort und Vorgabe nichts")
local art, wert = S.antwort(textfrage, { antwort = { t = "Berta" } })
T.eq(art, "a", "Textantwort"); T.eq(wert, "Berta", "Wert")
JP.def = function(id, kap)
    if id == "lehrjahr" then return frage end
    return echte(id, kap)
end
frage.etappen[1].frage.id = "jonas"
T.ok(S.satz({ id = "lehrjahr", kapitel = 1, monat = 3, name = "X", antwort = { jonas = "foerster" } })
    :find("Wald", 1, true) ~= nil, "Satz je Wahl")
JP.def = echte

-- jede Person in jedem Stand
for _, wer in ipairs(WER) do
    gut(B.knopf({ wer = wer, name = "Bauer Kurz" }), "Knopf " .. wer, 40)
    gut(B.kurz({ wer = wer }), "Name " .. wer, 30)
    for _, stand in ipairs(STAENDE) do
        for etappe = 1, 3 do
            local s = { id = "xx", kapitel = 1, etappe = etappe, stand = stand,
                zustand = stand == "wahl" and "wahl" or stand == "fertig" and "uebergabe"
                    or stand == "warten" and "warten" or "etappe" }
            gut(B.satz({ wer = wer, s = s, slot = "reihe" }), wer .. " " .. stand, 160)
        end
    end
    local danach = B.satz({ wer = wer, f = { name = "Roter Baron" } })
    gut(danach, wer .. " danach", 160)
    T.ok(danach:find("Roter Baron", 1, true) ~= nil, wer .. " danach nennt den Namen")
end
-- der eigene Satz des Vorhabens nur am Anfang
local anfang = B.satz({ wer = "werkstatt", s = { id = "scheune", kapitel = 1, etappe = 1, zustand = "etappe" } })
T.eq(anfang, S.text("hw_jp_scheune1_b_offen"), "Begruessung")
T.ok(B.satz({ wer = "werkstatt", s = { id = "scheune", kapitel = 1, etappe = 3, zustand = "etappe" } }) ~= anfang,
    "spaeter die Saetze der Person")

-- de und en: gleiche Schluessel und gleich viele Platzhalter
local function lies(lang)
    local flat, out = readXmlFlat(MOD_ROOT .. "l10n/parts/jahrspur_" .. lang .. ".xml"), {}
    for i = 0, 999 do
        local key = "l10n.texts.text" .. (i == 0 and "" or "(" .. i .. ")")
        local name = flat[key .. "#name"]
        if name == nil then break end
        out[name] = flat[key .. "#text"]
    end
    return out
end
local de, en = lies("de"), lies("en")
local n = 0
for name, text in pairs(de) do
    n = n + 1
    T.ok(en[name] ~= nil, "en fehlt " .. name)
    local _, a = string.gsub(text, "%%s", "")
    local _, b = string.gsub(en[name] or "", "%%s", "")
    T.eq(b, a, "Platzhalter " .. name)
    T.ok(not string.find(text, "\226\128\147", 1, true) and not string.find(text, "\226\128\148", 1, true),
        "kein Gedankenstrich " .. name)
end
for name in pairs(en) do T.ok(de[name] ~= nil, "de fehlt " .. name) end
T.ok(n > 150, "Texte gelesen: " .. n)

-- jedes Modell liegt da, auch seine Bilder
local modelle = { "platz", "fest_tafel", "stein", "fest" }
for id, p in pairs(S.PLATZ) do modelle[#modelle + 1] = p.modell or id end
for _, m in ipairs(modelle) do
    T.ok(dateiDa(MOD_ROOT .. "modelle/spur_" .. m .. ".i3d"), "Modell fehlt: " .. m)
end

-- ------------------------------------------------------------------ im Spiel nachgestellt

local nodes, geloescht, tasten, freigegeben
local function welt(o)
    o = o or {}
    local JPx = JStub.setup({ dedicated = o.dedicated == true })
    local J = HW.jahr
    orte(J)
    nodes, geloescht, tasten, freigegeben = {}, {}, {}, 0
    local nr = 0
    g_i3DManager = {
        loadSharedI3DFileAsync = function(_, pfad, _, _, cb, ziel, arg)
            nr = nr + 1
            nodes[nr] = { pfad = pfad }
            cb(ziel, nr, 0, arg)
            return nr
        end,
        releaseSharedI3DFile = function() freigegeben = freigegeben + 1 end,
    }
    getRootNode = function() return 0 end
    link = function() end
    setWorldTranslation = function(node, x, y, z) nodes[node].x, nodes[node].z = x, z end
    setWorldRotation = function() end
    delete = function(node) geloescht[node] = true end
    g_currentMission.activatableObjectsSystem = {
        addActivatable = function(_, a) tasten[a] = true end,
        removeActivatable = function(_, a) tasten[a] = nil end,
    }
    SPIELER = { x = 0, y = 50, z = 0, fz = false }
    g_localPlayer = { farmId = 1, getPosition = function() return SPIELER.x, SPIELER.y, SPIELER.z end,
        getIsInVehicle = function() return SPIELER.fz end, getRotation = function() return 0, 0, 0 end }
    HW.net.ownFarmId = function() return 1 end
    YesNoDialog = { show = function(cb, _, text, titel, ja, nein) DIALOG = { cb = cb, text = text, ja = ja } end }
    InfoDialog = { show = function(text) INFO = text end }
    INFO, DIALOG, JStubKarte = nil, nil, nil
    J.spur.gewarnt = nil
    return J
end

local function objekt(J, key) return J.spur.objekte[key] end
local function gehe(o) SPIELER.x, SPIELER.y, SPIELER.z = o.x, o.y, o.z end
local function anzahl(t) local n = 0 for _ in pairs(t) do n = n + 1 end return n end

local J = welt()
J.def("scheune").wer = "werkstatt"
local st = J.hof(1)
local spur = J.spur
st.angebot = nil
spur.sync()
T.eq(anzahl(spur.objekte), 0, "ohne Vorhaben nichts")

st.angebot = { paar = { "scheune:1" }, seit = HW.month() }
spur.sync()
T.eq(anzahl(spur.objekte), 1, "wer etwas anbietet, steht da")

JStub.knopf("angebot:scheune:1", "ja")
JStub.knopf("wahl:reihe:1", "wahl")
spur.sync()
local platz = objekt(J, "platz:werkstatt")
T.ok(platz ~= nil and platz.node ~= nil, "Schild am Standplatz")
T.ok(nodes[platz.node].pfad:find("spur_platz.i3d", 1, true) ~= nil, "Modell")
local taste = platz.taste
T.ok(taste ~= nil and tasten[taste] == true, "Aktivieren angemeldet")
T.eq(taste.activateText, "Mit Henning reden", "Tastentext")
T.eq(taste:getIsActivatable(), false, "zu weit weg")
SPIELER.x, SPIELER.z = 10, 20
T.eq(taste:getIsActivatable(), true, "am Standplatz")
SPIELER.fz = true
T.eq(taste:getIsActivatable(), false, "nicht im Fahrzeug")
SPIELER.fz = false

-- Rechnung offen: das Fenster hat den Knopf, Ja zahlt
local r = st.reihe.rechnung
T.ok(r.betrag > 0 and not r.ok, "Rechnung offen")
local vorher = JStub.geld(1)
taste:run()
T.ok(DIALOG ~= nil and DIALOG.text:find("Henning: ", 1, true) ~= nil, "Gespraech mit Frage")
gut(DIALOG.ja, "Ja-Knopf", 60)
DIALOG.cb(false)
T.eq(JStub.geld(1), vorher, "Spaeter kostet nichts")
DIALOG.cb(true)
T.eq(st.reihe.rechnung == nil or st.reihe.rechnung.ok or st.reihe.etappe > 1, true, "bezahlt")
T.eq(JStub.geld(1), vorher - r.betrag, "genau die Rechnung")

-- zu wenig Geld: Meldung statt Auftrag
st.reihe.rechnung = { betrag = 5000, ok = false }
st.reihe.zustand = "etappe"
spur.sync()
g_farmManager:getFarmById(1).money = 10
DIALOG = nil
objekt(J, "platz:werkstatt").taste:run()
DIALOG.cb(true)
T.ok(INFO ~= nil and INFO:find("reicht", 1, true) ~= nil, "Geld reicht nicht")
T.eq(st.reihe.rechnung.ok, false, "nicht bezahlt")
g_farmManager:getFarmById(1).money = 500000

-- ohne Recht zum Ueberweisen bucht der Server nichts
local darf = HW.net.hasPermission
HW.net.hasPermission = function() return false end
T.eq(J.aktion(1, "besuchZahlen", { "reihe" }, {}), false, "ohne Recht")
HW.net.hasPermission = darf
T.eq(J.aktion(1, "besuchZahlen", { "weg" }, nil), false, "unbekannter Platz")

-- Rechnung bezahlt: nur ein Fenster
st.reihe.rechnung.ok = true
spur.sync()
DIALOG, INFO = nil, nil
objekt(J, "platz:werkstatt").taste:run()
T.ok(DIALOG == nil and INFO ~= nil, "nur Text")

-- abgeschlossen: Spur am Ort, Ansehen zeigt Taufname und Jahr
st.reihe = nil
st.fertig[1] = { id = "scheune", kapitel = 1, monat = 27, name = "Marke 1", taufe = "Roter Baron" }
spur.sync()
local o = objekt(J, "spur:scheune:1")
T.ok(o ~= nil and o.node ~= nil and nodes[o.node].pfad:find("spur_scheune.i3d", 1, true) ~= nil, "Messingschild steht")
T.ok(math.abs(o.z - J.ORTE.wagner.stand.z) < 8 and math.abs(o.x - J.ORTE.wagner.stand.x) < 8, "bei Henning im Werkstatthof")
gehe(o)
T.ok(o.taste:getIsActivatable(), "Ansehen")
SPIELER.x = o.x + 5
T.ok(not o.taste:getIsActivatable(), "ab drei Metern nicht")
INFO = nil
o.taste:run()
T.ok(INFO:find("Roter Baron", 1, true) ~= nil, "Satz mit Taufname: " .. INFO)
T.ok(objekt(J, "platz:werkstatt") ~= nil, "Henning bleibt ansprechbar")
INFO = nil
objekt(J, "platz:werkstatt").taste:run()
T.ok(INFO:find("Roter Baron", 1, true) ~= nil, "Gruss nennt den Namen: " .. INFO)

-- zweimal dasselbe Kapitel: nur eine Spur; zweites Kapitel daneben
st.fertig[2] = { id = "scheune", kapitel = 2, monat = 60, name = "Marke 2" }
spur.sync()
local o2 = objekt(J, "spur:scheune:2")
T.ok(o2 ~= nil and (math.abs(o2.x - o.x) + math.abs(o2.z - o.z)) >= 1.9, "Kapitel 2 steht daneben")
local weg = o2.node
st.fertig[2] = nil
spur.sync()
T.ok(objekt(J, "spur:scheune:2") == nil and geloescht[weg] == true, "Modell abgeraeumt")
T.ok(freigegeben > 0, "Anfrage freigegeben")

-- Einweihung: erst Wimpel, nach einem Jahr die Tafel
st.fertig[2] = { id = "fest", kapitel = 1, monat = HW.month(), name = "Marke 3" }
spur.sync()
T.eq(objekt(J, "spur:fest:1").modell, "fest", "Wimpel")
st.fertig[2].monat = HW.month() - 12
local alt = objekt(J, "spur:fest:1").node
spur.sync()
T.eq(objekt(J, "spur:fest:1").modell, "fest_tafel", "Tafel")
T.eq(geloescht[alt], true, "Wimpel abgeraeumt")

-- das Hofschild des Nachbarn: ein Knopf unter Besonderes, keine Taste mehr ueberall
st.fertig[2] = { id = "nachbar", kapitel = 1, monat = HW.month(), name = "Marke 4" }
spur.sync()
T.ok(objekt(J, "schild") == nil, "keine Taste ueberall")
local knopf
for _, k in ipairs(JStub.karte("maschinen").buttons) do if k.id == "schild:2" then knopf = k end end
T.ok(knopf ~= nil and knopf.confirm == "!hw_jp_ui_frage_schild", "Knopf mit Rueckfrage")
local fuss = false
g_currentMission.playerSystem = { players = { { userId = 7, rootNode = 555, getIsInVehicle = function() return fuss end,
    getRotation = function() return 0, 0, 0 end } } }
local altOrt = getWorldTranslation
getWorldTranslation = function() return 300, 50, 400 end
fuss = true
T.eq(JStub.bes.action(1, "maschinen", "schild:2", 7), false, "nicht aus dem Fahrzeug")
T.ok(st.fertig[2].spur == nil, "nichts gesetzt")
fuss = false
T.ok(JStub.bes.action(1, "maschinen", "schild:2", 7), "aufgestellt")
T.ok(st.fertig[2].spur ~= nil and math.abs(st.fertig[2].spur.x - 300) < 0.1, "Stelle gemerkt")
getWorldTranslation = function() return 310, 50, 400 end
T.ok(JStub.bes.action(1, "maschinen", "schild:2", 7), "versetzt")
T.eq(st.fertig[2].spur.x, 310, "neue Stelle")
getWorldTranslation = function() return 300, 50, 400 end
T.ok(JStub.bes.action(1, "maschinen", "schild:2", 7), "zurueck")
getWorldTranslation = altOrt
spur.sync()
local h = objekt(J, "spur:nachbar:1")
T.ok(h ~= nil and math.abs(h.x - 300) < 0.1 and math.abs(h.z - 402) < 0.1, "Schild steht vor dem Spieler")
T.eq(J.sicht(1).fertig[2].spur.x, st.fertig[2].spur.x, "Stelle reist mit der Sicht")
T.eq(J.spur.schild(1, 1, 1, 2, 3, 0), false, "nur beim Nachbarn")

-- andere Karte: keine Orte, nichts steht (ausser dem selbst gesetzten Schild)
JStubKarte = false
spur.sync()
T.ok(objekt(J, "spur:scheune:1") == nil and objekt(J, "platz:werkstatt") == nil, "andere Karte")
T.ok(objekt(J, "spur:nachbar:1") ~= nil, "das eigene Schild bleibt")
JStubKarte = nil

-- Modul aus: alles weg, Aktivieren abgemeldet
spur.sync()
T.ok(anzahl(spur.objekte) > 0, "wieder da")
local an = HW.settings.isOn
HW.settings.isOn = function(b) if b == "J1" then return false end return an(b) end
spur.sync()
T.eq(anzahl(spur.objekte), 0, "abgeraeumt")
T.eq(anzahl(tasten), 0, "keine Aktivieren-Stellen")
HW.settings.isOn = an
spur.sync()
J.abbau()
T.eq(anzahl(spur.objekte), 0, "Abbau")
T.eq(anzahl(tasten), 0, "Abbau meldet ab")

-- Takt ueber update
J = welt()
J.hof(1).fertig[1] = { id = "sturm", kapitel = 1, monat = 27, name = "Marke 1" }
J.spur.update(500)
T.eq(anzahl(J.spur.objekte), 0, "noch nicht")
J.spur.update(600)
T.ok(J.spur.objekte["spur:sturm:1"] ~= nil, "nach dem Takt")

-- Dedicated Server: nichts Sichtbares
J = welt({ dedicated = true })
J.hof(1).fertig[1] = { id = "sturm", kapitel = 1, monat = 27, name = "Marke 1" }
J.spur.update(5000)
J.spur.sync()
T.eq(anzahl(J.spur.objekte), 0, "Server ohne Bild")
