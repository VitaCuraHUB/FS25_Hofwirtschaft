-- Welt: "Auf der Karte zeigen" (nie ein eigenes Symbol), Beiwerk um die Maschine je Stufe, Handgriff und Teilekiste,
-- Spur erst nach der Ausfahrt. Spielteile nachgestellt.
reloadMod{}
local JP = HW.jahr
local M, R, S = JP.marke, JP.requisit, JP.spur
T.ok(M ~= nil and R ~= nil, "JPMarken und JPRequisiten geladen")
T.eq(R.AN, true, "Modelle sind an (Bild-Tor bestanden)")
R.AN = false

local function dateiInhalt(pfad)
    local t = readXmlFlat(pfad)
    return t
end

-- ------------------------------------------------------------------ Karte

local gesetzt, ziele, gezeigt, mitte, meldungen = 0, {}, {}, nil, {}
local alt = { gui = g_gui, menu = g_inGameMenu, ps = g_currentMission.placeableSystem, gwt = getWorldTranslation,
    ded = g_dedicatedServer, info = InfoDialog, karte = JP.karteStimmt, hoehe = JP.hoehe }
g_dedicatedServer = nil
JP.karteStimmt = function() return true end
JP.hoehe = function(_, _, sonst) return sonst or 50 end
getWorldTranslation = function(n) if type(n) == "table" then return n[1], n[2], n[3] end return 0, 0, 0 end
InfoDialog = { show = function(t) meldungen[#meldungen + 1] = t end }
g_currentMission.setMapTargetHotspot = function(self, h) gesetzt = gesetzt + 1 self.currentMapTargetHotspot = h end
local function symbol(x, z) return { getWorldPosition = function() return x, z end } end
local wagnerei = JP.ORTE.wagner
local hs, fern = symbol(wagnerei.x + 3, wagnerei.z - 4), symbol(wagnerei.x + 200, wagnerei.z)
g_currentMission.placeableSystem = { placeables = {
    { spec_hotspots = { mapHotspots = { fern } } },
    { spec_hotspots = { mapHotspots = { hs } } },
    { spec_hotspots = { mapHotspots = {} } },
    {},
} }
g_gui = { currentGuiName = "", showGui = function(self, n) self.currentGuiName = n gezeigt[#gezeigt + 1] = n end,
    getIsDialogVisible = function() return true end, closeAllDialogs = function() gezeigt[#gezeigt + 1] = "zu" end }
g_inGameMenu = { pageMapOverview = { ingameMap = { zoom = function() end,
    setCenterToWorldPosition = function(_, x, z) mitte = { x, z } end } }, goToPage = function(_, p) ziele[#ziele + 1] = p end }

JP.sync = nil
M.weg()
T.eq(gesetzt, 0, "ohne Knopfdruck kein Ziel")
T.eq(M.zeige("wagner"), true, "Karte geht auf")
T.eq(g_currentMission.currentMapTargetHotspot, hs, "Ziel ist das Symbol des Gebaeudes, nicht ein fernes")
T.ok(mitte ~= nil and mitte[1] == wagnerei.x + 3 and mitte[2] == wagnerei.z - 4, "Karte steht auf dem Symbol")
T.ok(gezeigt[1] == "zu" and gezeigt[2] == "InGameMenu" and #ziele == 1, "Fenster zu, Menue auf, Kartenseite")
T.eq(M.zeige("werkstatt"), true, "auch ueber die Person")
M.weg()
T.eq(g_currentMission.currentMapTargetHotspot, nil, "eigenes Ziel wieder weg")
-- ein fremdes Ziel bleibt
M.zeige("wagner")
local fremd = symbol(1, 1)
g_currentMission.currentMapTargetHotspot = fremd
M.weg()
T.eq(g_currentMission.currentMapTargetHotspot, fremd, "fremdes Ziel bleibt")
-- Gebaeude ohne Symbol: nur die Karte an der Stelle
g_currentMission.placeableSystem = { placeables = {} }
g_currentMission.currentMapTargetHotspot = nil
local vorher = gesetzt
T.eq(M.zeige("museum"), true, "ohne Symbol geht die Karte trotzdem auf")
T.ok(gesetzt == vorher and mitte[1] == JP.ORTE.museum.x and mitte[2] == JP.ORTE.museum.z, "kein Ziel, nur die Stelle")
T.eq(M.zeige("nirgends"), false, "unbekannter Ort")
T.ok(#meldungen == 1, "mit Meldung")
JP.karteStimmt = function() return false end
T.eq(M.zeige("wagner"), false, "andere Karte: nichts")
JP.karteStimmt = function() return true end
g_dedicatedServer = {}
T.eq(M.zeige("wagner"), false, "nicht auf dem Dedicated Server")
g_dedicatedServer = nil

-- nirgends ein eigenes Symbol
for _, f in ipairs({ "JPRequisiten.lua" }) do   -- die Personen-Symbole: test_98b_symbole.lua
    local h = loadfile(MOD_ROOT .. "scripts/jahr/" .. f)
    T.ok(h ~= nil, f .. " ist gueltiges Lua")
    local code = string.dump(h)
    T.ok(not string.find(code, "addMapHotspot", 1, true), f .. ": kein eigenes Kartensymbol")
end

-- ------------------------------------------------------------------ Beiwerk je Stufe

local o = JP.ORTE.wagner
local function fahrzeug()
    local y = JP.hoehe(o.schau.x, o.schau.z)
    local v = { size = { width = 2.4, length = 5.2 }, spec_wheels = { wheels = {} } }
    for i, p in ipairs({ { 1, 1.4 }, { -1, 1.4 }, { 1, -1.2 }, { -1, -1.2 } }) do
        local x, z = S.versatz(o.schau.x, o.schau.z, o.schau.ry, p[2], p[1])
        v.spec_wheels.wheels[i] = { driveNode = { x, y + 0.85, z } }
    end
    return v
end
local etappen = { { griff = "plane" }, { griff = "haube" }, { griff = "oelwanne" }, { griff = "rad" }, { griff = "band" } }
local defAlt = JP.def
JP.def = function() return { wer = "werkstatt", etappen = etappen } end

local function beiwerk(s, stufe, v)
    JP.schau.da["schau:reihe"] = v ~= nil and { v = v } or nil
    local q = { key = "schau:reihe", datei = "a.xml", x = o.schau.x, z = o.schau.z, ry = o.schau.ry, stufe = stufe }
    local soll = {}
    R.beiwerk(s, "reihe", q, soll)
    return soll
end
local function s(etappe, griff, zustand)
    return { id = "scheune", kapitel = 1, zustand = zustand or "etappe", etappe = etappe, etappen = 5, griff = griff }
end
local function namen(soll)
    local t = {}
    for key, e in pairs(soll) do if e.datei ~= nil then t[#t + 1] = string.match(key, ":([^:]+)$") end end
    table.sort(t)
    return table.concat(t, ",")
end

local aus = beiwerk(s(1), 0, fahrzeug())
T.eq(namen(aus), "", "AN = false: kein einziges Modell")
T.ok(aus["req:reihe:griff"] ~= nil and aus["req:reihe:griff"].run ~= nil, "der Handgriff geht auch ohne Modelle")

R.AN = true
T.eq(namen(beiwerk(s(1), 0, fahrzeug())), "bock1,bock2,plane,werkzeug", "Stufe 0")
T.ok(beiwerk(s(1), 0, fahrzeug())["req:reihe:plane"].datei:find("haufen", 1, true) ~= nil, "Plane liegt als Haufen")
local nach = beiwerk(s(1, { "A" }), 0, fahrzeug())
T.ok(nach["req:reihe:plane"].datei:find("gefaltet", 1, true) ~= nil, "angepackt: zusammengelegt")
T.ok(nach["req:reihe:griff"] == nil, "einmal je Etappe")
T.eq(namen(beiwerk(s(2), 1, fahrzeug())), "bock1,bock2,kiste,plane,werkzeug", "Stufe 1")
T.eq(namen(beiwerk(s(3), 2, fahrzeug())), "bock1,bock2,kanister,kiste,plane,werkzeug", "Stufe 2, Wanne noch nicht")
T.eq(namen(beiwerk(s(3, { [3] = "A" }), 2, fahrzeug())), "bock1,bock2,kanister,kiste,plane,wanne,werkzeug", "Wanne untergestellt")
T.eq(namen(beiwerk(s(4), 3, fahrzeug())), "bock1,bock2,kanister,kiste,wanne,werkzeug", "Stufe 3")
T.eq(namen(beiwerk(s(5), 4, fahrzeug())), "kanister,kiste,werkzeug", "Stufe 4: Raeder dran, keine Boecke")
T.eq(namen(beiwerk(s(5, nil, "uebergabe"), 5, fahrzeug())), "eimer,lack,werkzeug", "Stufe 5: Eimer und Lackdose")
T.eq(namen(beiwerk(s(1), 0, nil)), "plane,werkzeug", "ohne geladene Maschine keine Boecke")
T.ok(beiwerk(s(5, nil, "uebergabe"), 5, nil)["req:reihe:griff"] == nil, "fertig: nichts mehr anzupacken")

-- Boecke: nahe am Rad, nach innen, Hoehe aus der Radhoehe
local soll = beiwerk(s(1), 0, fahrzeug())
local b = soll["req:reihe:bock1"]
local rad = fahrzeug().spec_wheels.wheels[1].driveNode
local d = math.sqrt((b.x - rad[1]) ^ 2 + (b.z - rad[3]) ^ 2)
T.ok(d > 0.2 and d < 0.7, "Bock unter der Achse: " .. d)
T.ok(math.abs(b.skala * R.BOCK_M - (0.85 - R.ACHSE_M)) < 0.01, "Bockhoehe passt zum Rad")

-- zwischen Person und Maschine bleibt frei, und nichts steht auf der Person
local frei = R.freieSeite(o.schau, "wagner")
local function lokal(e)
    local w, dx, dz = math.rad(o.schau.ry), e.x - o.schau.x, e.z - o.schau.z
    return dx * math.sin(w) + dz * math.cos(w), dx * math.cos(w) - dz * math.sin(w)
end
local _, seiteStand = lokal(o.stand)
T.ok(seiteStand * frei < 0, "das Beiwerk kommt auf die andere Seite")
for stufe = 0, 5 do
    for _, e in pairs(beiwerk(s(stufe + 1, nil, stufe == 5 and "uebergabe" or nil), stufe, fahrzeug())) do
        local vorn, seite = lokal(e)
        T.ok(not (seite * frei < -1.0 and vorn > -0.5), "Gasse zwischen Person und Maschine frei: " .. e.key)
        T.ok(math.sqrt((e.x - o.stand.x) ^ 2 + (e.z - o.stand.z) ^ 2) > 1.5, "nicht auf der Person: " .. e.key)
    end
end
T.eq(R.gegriffen({ griff = { ["2"] = "A" } }, 2), true, "Schluessel als Text")

-- der Handgriff schickt gGriff und meldet erst nach der Bestaetigung
local gesendet, hinweise = {}, {}
local sendAlt, noteAlt = HW.net.sendAction, g_currentMission.addIngameNotification
HW.net.sendAction = function(m, n, a) gesendet[#gesendet + 1] = { m, n, a } end
g_currentMission.addIngameNotification = function(_, _, t) hinweise[#hinweise + 1] = t end
local g = beiwerk(s(1), 0, nil)["req:reihe:griff"]
T.eq(g.tastentext, "Mit anpacken", "Tastentext")
g.run(g)
T.ok(#gesendet == 1 and gesendet[1][2] == "gGriff" and gesendet[1][3][1] == "reihe", "gGriff mit Platz")
T.eq(#hinweise, 0, "noch keine Meldung")
local quelle = S.quellen[#S.quellen]
local sollAlt = JP.schau.sollListe
JP.schau.sollListe = function() return {} end
quelle({ reihe = s(1, { "A" }) }, {})
quelle({ reihe = s(1, { "A" }) }, {})
T.ok(#hinweise == 1 and string.find(hinweise[1], "Plane", 1, true) ~= nil, "eine Meldung nach der Bestaetigung")

-- Teilekiste: nur am richtigen Ort, gFund mit Ort
local mit = s(2)
mit.gem = { art = "suche", ort = "bahnhof", orte = { "museum", "bahnhof" }, ok = false }
local fs = {}
quelle({ reihe = mit }, fs)
local k = fs["req:reihe:fund"]
T.ok(k ~= nil and k.tastentext == "Kiste mitnehmen", "Kiste steht")
local bx, _, bz = JP.punkt("bahnhof", "stand")
T.ok(math.sqrt((k.x - bx) ^ 2 + (k.z - bz) ^ 2) < 3, "am Bahnhof")
k.run(k)
local letzte = gesendet[#gesendet]
T.ok(letzte[2] == "gFund" and letzte[3][1] == "reihe" and letzte[3][2] == "bahnhof", "gFund mit Platz und Ort")
mit.gem.ok = true
local weg = {}
quelle({ reihe = mit }, weg)
T.ok(weg["req:reihe:fund"] == nil and #hinweise == 2, "gefunden: Kiste weg, Meldung")
JP.schau.sollListe = sollAlt
HW.net.sendAction, g_currentMission.addIngameNotification = sendAlt, noteAlt
JP.def = defAlt
JP.schau.da = {}

-- ------------------------------------------------------------------ Gastplatz Dr. Sommer

local psAlt, gwtAlt, hoeheAlt = g_currentMission.placeableSystem, getWorldTranslation, JP.hoehe
getWorldTranslation = function(n) return n[1], n[2], n[3] end
JP.hoehe = function() return 50 end
local function stall(owner, tiere, tx, tz)
    return { rootNode = { 100, 50, 100 }, getOwnerFarmId = function() return owner end, getNumOfAnimals = function() return tiere end,
        spec_husbandryAnimals = { animalLoadingTrigger = { triggerNode = { tx, 50, tz } } } }
end
g_currentMission.placeableSystem = { placeables = { stall(1, 10, 110, 100), stall(1, 200, 100, 90), stall(2, 900, 0, 0),
    stall(1, 0, 5, 5), {} } }
local gx, gz, gry = R.verladestelle(1)
T.ok(math.abs(gx - 100) < 0.01 and math.abs(gz - (90 - R.GAST_M)) < 0.01 and math.abs(gry - 180) < 0.01,
    "groesster eigener Stall, vor der Verladestelle, Blick vom Stall weg")
T.eq((R.verladestelle(7)), nil, "ohne Stall nichts")
local defGast = JP.def
JP.def = function() return { wer = "zuchtwartin", etappen = { {}, {}, {}, { pruefung = "stall" } } } end
local function gastSoll(etappe)
    JP.besuch.figuren = { { key = "figur:zuchtwartin", x = 1, y = 1, z = 1, ry = 0 } }
    local soll = { ["platz:zuchtwartin"] = { x = 1, y = 1, z = 1, ry = 0 } }
    R.gast({ reihe = { id = "herdbuch", zustand = "etappe", etappe = etappe } }, soll, 1)
    return soll["platz:zuchtwartin"].x, JP.besuch.figuren[1].x
end
T.eq(R.GAST, false, "Gast ist aus, bis er im Spiel gesehen wurde")
T.eq((gastSoll(1)), 1, "aus: bleibt am Viehhandel")
R.GAST = true
local sx, fx = gastSoll(1)
T.ok(math.abs(sx - 100) < 0.01 and math.abs(fx - 100) < 0.01, "erste Etappe: Figur und Stelle am Stall")
T.eq((gastSoll(2)), 1, "zweite Etappe: am Viehhandel")
T.ok(math.abs((gastSoll(4)) - 100) < 0.01, "Stallpruefung: am Stall")
R.GAST = false
JP.def = defGast
g_currentMission.placeableSystem, getWorldTranslation, JP.hoehe = psAlt, gwtAlt, hoeheAlt

-- ------------------------------------------------------------------ Modelle

local teile = { "bock", "werkzeug", "kiste", "kanister", "wanne", "plane_haufen", "plane_gefaltet", "eimer", "lack" }
for _, name in ipairs(teile) do
    local h = io.open(MOD_ROOT .. "modelle/req_" .. name .. ".i3d", "r")
    T.ok(h ~= nil, "Modell da: " .. name)
    if h ~= nil then
        local text = h:read("*a")
        h:close()
        T.ok(string.find(text, "</i3D>", 1, true) ~= nil, name .. " vollstaendig")
        local low = string.lower(text)
        for _, wort in ipairs({ "collision", "rigidbody", "static=", "compound", "kinematic", "trigger" }) do
            T.ok(not string.find(low, wort, 1, true), name .. " ohne Kollision (" .. wort .. ")")
        end
        local n = 0
        for datei in string.gmatch(text, '<File fileId="%d+" filename="([^"]+)"') do
            n = n + 1
            local b = io.open(MOD_ROOT .. "modelle/" .. datei, "rb")
            T.ok(b ~= nil, name .. ": Bild fehlt " .. datei)
            if b ~= nil then b:close() end
        end
        T.ok(n > 0, name .. " hat Bilder")
    end
end

-- ------------------------------------------------------------------ Texte de und en

for _, teil in ipairs({ "jahrreq", "jahrmarke" }) do
    local function lies(lang)
        local flat, out = dateiInhalt(MOD_ROOT .. "l10n/parts/" .. teil .. "_" .. lang .. ".xml"), {}
        for i = 0, 99 do
            local key = "l10n.texts.text" .. (i == 0 and "" or "(" .. i .. ")")
            if flat[key .. "#name"] == nil then break end
            out[flat[key .. "#name"]] = flat[key .. "#text"]
        end
        return out
    end
    local de, en = lies("de"), lies("en")
    for name in pairs(de) do T.ok(en[name] ~= nil, "en fehlt " .. name) end
    for name in pairs(en) do T.ok(de[name] ~= nil, "de fehlt " .. name) end
end
for _, satz in pairs(R.GRIFFE) do T.ok(S.hat("hw_jr_ok_" .. satz), "Satz zum Handgriff " .. satz) end
for _, d in ipairs(JP.VORHABEN) do
    for _, et in ipairs(d.etappen) do
        if et.griff ~= nil then T.ok(R.GRIFFE[et.griff] ~= nil, "Handgriff aus den Daten bekannt: " .. et.griff) end
    end
end
R.AN = false

g_gui, g_inGameMenu, g_currentMission.placeableSystem, getWorldTranslation = alt.gui, alt.menu, alt.ps, alt.gwt
g_dedicatedServer, InfoDialog, JP.karteStimmt, JP.hoehe = alt.ded, alt.info, alt.karte, alt.hoehe

-- ------------------------------------------------------------------ Spur erst nach der Ausfahrt

local alte = { id = "scheune", kapitel = 1, monat = 3, name = "A" }
local neu = { id = "scheune", kapitel = 1, monat = 5, name = "B", ausfahrtOffen = true }
local gAlt, xAlt = JP.gespraech, JP.sichtExtra
JP.gespraech, JP.sichtExtra = { TAT = { ausfahrt = function() end } }, function() return {} end
g_i18n.texts[HW.modName] = g_i18n.texts[HW.modName] or {}
g_i18n.texts[HW.modName].hw_jd_werkstatt_ausfahrt = "x"
local defVorher = JP.def
JP.def = function(id) return { wer = id == "sturm" and "foerster" or "werkstatt", etappen = {} } end
local wald = { id = "sturm", kapitel = 1, monat = 4, name = "C", ausfahrtOffen = true }
T.eq(S.wartetAufAusfahrt(wald, { wald }), false, "Person ohne Ausfahrt-Gespraech: Spur steht sofort")
local zwei = { id = "scheune", kapitel = 2, monat = 20, name = "D", ausfahrtOffen = true }
T.eq(S.wartetAufAusfahrt(neu, { neu, zwei }), false, "dieselbe Person hat Neueres: die alte Spur bleibt nicht fuer immer aus")
T.eq(S.wartetAufAusfahrt(zwei, { neu, zwei }), true, "der juengste Eintrag wartet")
T.eq(S.wartetAufAusfahrt(alte), false, "alter Spielstand: Spur bleibt")
T.eq(S.wartetAufAusfahrt(neu), true, "neu uebergeben: noch keine Spur")
neu.ausfahrt = 9
T.eq(S.wartetAufAusfahrt(neu), false, "nach der Ausfahrt steht sie")
neu.ausfahrt = nil
JP.gespraech = { TAT = {} }
T.eq(S.wartetAufAusfahrt(neu), false, "ohne Ausfahrt-Gespraech wie bisher")
JP.gespraech = { TAT = { ausfahrt = function() end } }
local karteAlt, ortAlt = JP.karteStimmt, JP.hoehe
JP.karteStimmt, JP.hoehe = function() return true end, function() return 50 end
local spuren = S.quellen[1]
local function keys(fertig)
    local soll = {}
    spuren({ fertig = fertig }, soll)
    return soll["spur:scheune:1"] ~= nil
end
T.eq(keys({ neu }), false, "keine Spur vor der Ausfahrt")
neu.ausfahrt = 9
T.eq(keys({ neu }), true, "Spur nach der Ausfahrt")
neu.ausfahrt = nil
T.eq(keys({ alte, neu }), true, "die aeltere Spur derselben Art bleibt stehen")
JP.gespraech, JP.sichtExtra, JP.karteStimmt, JP.hoehe = gAlt, xAlt, karteAlt, ortAlt
JP.def = defVorher

-- der Server markiert, was ab jetzt uebergeben wird, und die Marke reist mit
local st = JP.hof(1)
st.fertig = { { id = "scheune", kapitel = 1, name = "A" } }
st.fertig[2] = { id = "herdbuch", kapitel = 1, name = "B", bewaehrt = false }          -- so legt der Motor ihn an
JP.leben("jp_fertig", 1, { id = "herdbuch" })
T.ok(st.fertig[2].ausfahrtOffen == true and st.fertig[1].ausfahrtOffen == nil, "nur der neue Eintrag")
local sicht = JP.sicht(1)
T.eq(sicht.fertig[2].ausfahrtOffen, true, "Marke in der Sicht")
st.fertig[2].bewaehrt = nil
T.eq(JP.sicht(1).fertig[2].ausfahrtOffen, nil, "Maschine verkauft: keine Ausfahrt mehr, die Spur darf sich zeigen")
