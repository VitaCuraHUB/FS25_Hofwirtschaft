-- Figuren und Gespraechsfenster mit nachgestellter Engine: Laden, spaetes Fertigwerden, Entfernen, Ueberblenden,
-- Koerper- und Kopfdrehung, Gespraechsbaum, Esc, Kamera kommt immer zurueck, Besuch, Dedicated Server.

local nodes, nr, figuren, callbacks, kameras, aktiv, strahlen, tasten, gesendet, fokus

local function neu(name, x, y, z)
    nr = nr + 1
    nodes[nr] = { name = name or "n", x = x or 0, y = y or 0, z = z or 0, ry = 0, kinder = {}, gew = {}, clip = {} }
    return nr
end

local function engine(o)
    o = o or {}
    nodes, nr, figuren, callbacks, kameras, strahlen, tasten, gesendet = {}, 0, {}, {}, {}, {}, {}, {}
    fokus = { links = 0 }
    createTransformGroup = function(n) return neu(n) end
    getRootNode = function() return 0 end
    link = function() end
    delete = function(n)
        T.ok(nodes[n] ~= nil and not nodes[n].weg, "Knoten nicht doppelt geloescht")
        if nodes[n] then nodes[n].weg = true end
    end
    entityExists = function(n) return nodes[n] ~= nil and not nodes[n].weg end
    setVisibility = function(n, v) nodes[n].sicht = v end
    setWorldTranslation = function(n, x, y, z) local k = nodes[n]; k.x, k.y, k.z = x, y, z end
    getWorldTranslation = function(n) local k = nodes[n]; return k.x, k.y, k.z end
    setWorldRotation = function(n, _, ry) nodes[n].ry = ry end
    getNumOfChildren = function(n) return #nodes[n].kinder end
    getChildAt = function(n, i) return nodes[n].kinder[i + 1] end
    getName = function(n) return nodes[n].name end
    getAnimCharacterSet = function(n) return n end
    getAnimClipIndex = function(_, _) if o.ohneClips then return -1 end return 0 end
    assignAnimTrackClip = function(cs, t, c) nodes[cs].clip[t] = c end
    setAnimTrackLoopState = function() end
    setAnimTrackSpeedScale = function() end
    setAnimTrackBlendWeight = function(cs, t, w) nodes[cs].gew[t] = w end
    enableAnimTrack = function() end
    disableAnimTrack = function() end
    setAnimTrackTime = function() end
    addPostAnimationCallback = function(fn, obj) local h = {}; callbacks[h] = { fn, obj }; return h end
    removePostAnimationCallback = function(h) callbacks[h] = nil end
    worldDirectionToLocal = function(_, x, y, z) return x, y, z end
    rotateAboutLocalAxis = function(n, w) nodes[n].dreh = (nodes[n].dreh or 0) + w end
    HumanModelLoadingState = { OK = 1, FAILED = 2 }
    PlayerStyle = { new = function()
        local s = { configs = {} }
        setmetatable(s.configs, { __index = function(t, teil)
            local c = { setSelectedItemName = function(self, n) self.item = n end,
                setSelectedColorIndex = function(self, i) self.farbe = i end }
            rawset(t, teil, c)
            return c
        end })
        s.loadConfigurationXML = function(self, x) self.xml = x end
        return s
    end }
    HumanGraphicsComponent = { new = function()
        local g = { geloescht = 0 }
        function g:initialize() self.graphicsRootNode = neu("root") end
        function g:setStyleAsync(stil, cb)
            self.stil = stil
            self.fertig = function(zustand)
                local skelett = neu("Skeleton")
                local hals, kopf = neu("mixamorig:Neck"), neu("Head")
                nodes[skelett].kinder = { hals }
                nodes[hals].kinder = { kopf }
                local w = nodes[self.graphicsRootNode]
                self.model = { skeleton = skelett, thirdPersonHeadNode = neu("kopfort", w.x, w.y + 1.65, w.z) }
                self.hals, self.kopfKnoten = hals, kopf
                cb(nil, zustand or 1, true)
            end
            if not o.spaet then self.fertig() end
        end
        function g:show() self.gezeigt = true end
        function g:delete() self.geloescht = self.geloescht + 1 end
        figuren[#figuren + 1] = g
        return g
    end }
    -- Kamera
    local spielerKamera = neu("spielerKamera", 0, 1.7, -3)
    aktiv = spielerKamera
    kameras.spieler = spielerKamera
    g_cameraManager = {
        getActiveCamera = function() return aktiv end,
        setActiveCamera = function(_, c) aktiv = c end,
        addCamera = function(_, c) kameras[c] = true end,
        removeCamera = function(_, c) kameras[c] = nil end,
    }
    createCamera = function(n) return neu(n) end
    localDirectionToWorld = function() return 0, 0, 1 end
    setDirection = function(n, x, y, z) nodes[n].dir = { x, y, z } end
    getFovY = function() return math.rad(60) end
    setFovY = function(n, f) nodes[n].fov = f end
    CollisionFlag = { TERRAIN = 1, STATIC_OBJECT = 2 }
    raycastClosest = function(x, y, z, dx, dy, dz, weit, name, ziel)
        strahlen[#strahlen + 1] = { dx = dx, dz = dz, weit = weit }
        local t = o.wand ~= nil and o.wand(dx, dz) or nil
        if t ~= nil then ziel[name](ziel, 99, 0, 0, 0, t) end
    end
    -- Fenster: die Felder kommen aus der echten XML-Datei, die Knoepfe rufen die dort genannten Funktionen
    local xmlText
    function MessageDialog:onClose() end
    g_gui = { guis = {}, offen = nil }
    function g_gui:loadProfiles(pfad)
        local f = assert(io.open(pfad, "r")); self.profile = f:read("*a"); f:close()
    end
    function g_gui:loadGui(pfad, name, dlg)
        local f = assert(io.open(pfad, "r")); xmlText = f:read("*a"); f:close()
        local auf, zu = string.match(xmlText, '<GUI onOpen="(%w+)" onClose="(%w+)">')
        dlg.onOpen, dlg.onClose = dlg[auf], dlg[zu]
        for tag, attr in string.gmatch(xmlText, "<(%w+) ([^>]-)/>") do
            local id = string.match(attr, 'id="([%w_]+)"')
            local prof = string.match(attr, 'profile="(%w+)"')
            if prof ~= nil and string.sub(prof, 1, 3) == "jpg" then
                T.ok(string.find(self.profile, 'name="' .. prof .. '"', 1, true) ~= nil, "Profil " .. prof)
            end
            if id ~= nil then
                local el = { tag = tag, visible = true }
                el.setText = function(e, t) e.text = t end
                el.setVisible = function(e, v) e.visible = v end
                el.setDisabled = function(e, v) e.disabled = v end
                local klick = string.match(attr, 'onClick="(%w+)"')
                if klick then el.klick = function() T.ok(dlg[klick] ~= nil, klick); dlg[klick](dlg) end end
                dlg[id] = el
            end
        end
        self.guis[name] = dlg
    end
    function g_gui:showDialog(name)
        self.offen = self.guis[name]
        self.offen.close = function(d) self.offen = nil; d:onClose() end
        self.offen:onOpen()
        return self.offen
    end
    function g_gui:getIsDialogVisible() return self.offen ~= nil end
    function g_gui:getIsGuiVisible() return self.offen ~= nil end
    FocusManager = { TOP = 1, BOTTOM = 2, LEFT = 3, RIGHT = 4,
        linkElements = function() fokus.links = fokus.links + 1 end,
        setFocus = function(_, el) fokus.el = el end }
end

if JStub == nil then reloadMod{} end        -- allein gestartet (-nur=95)
local SPIELER
local function welt(o)
    o = o or {}
    local JPx = JStub.setup({ dedicated = o.dedicated == true })
    local J = HW.jahr
    engine(o)
    SPIELER = { x = 10, y = 50, z = 24, fz = false }
    g_localPlayer = { farmId = 1, getPosition = function() return SPIELER.x, SPIELER.y, SPIELER.z end,
        getIsInVehicle = function() return SPIELER.fz end, getRotation = function() return 0, 0, 0 end }
    HW.net.ownFarmId = function() return 1 end
    HW.net.sendAction = function(modul, name, args) gesendet[#gesendet + 1] = { modul, name, args } end
    J.karteStimmt = function() return true end
    J.hoehe = function(_, _, sonst) return sonst or 50 end
    J.standplatz = function() return 10, 50, 20, 0 end
    g_currentMission.activatableObjectsSystem = {
        addActivatable = function(_, a) tasten[a] = true end,
        removeActivatable = function(_, a) tasten[a] = nil end,
    }
    g_i3DManager = { loadSharedI3DFileAsync = function(_, pfad, _, _, cb, ziel, arg) local n = neu(pfad); cb(ziel, n, 0, arg); return n end,
        releaseSharedI3DFile = function() end }
    J.figuren.gewarnt, J.gespraech.gewarnt = nil, nil
    return J
end

local function wunsch(key, wer, x, z) return { key = key or "figur:werkstatt", wer = wer or "werkstatt", x = x or 10, y = 50, z = z or 20, ry = 0 } end
local function zahl(t) local n = 0 for _ in pairs(t) do n = n + 1 end return n end
local function schritte(J, n, dt) for _ = 1, n do J.figuren.update(dt or 50); J.gespraech.update(dt or 50) end end

-- ------------------------------------------------------------------ Leute

local J = welt()
local F = J.figuren
local gesehen = {}
for wer in pairs(J.LEUTE) do T.ok(F.LEUTE[wer] ~= nil, "Aussehen fuer " .. wer) end
for wer, a in pairs(F.LEUTE) do
    local bild = a.g
    for _, teil in ipairs({ "onepiece", "top", "bottom", "headgear", "glasses", "beard", "hairStyle", "face" }) do
        bild = bild .. "|" .. tostring(a.kleid[teil])
    end
    T.ok(not gesehen[bild], "unverwechselbar: " .. wer)
    gesehen[bild] = true
    T.ok((a.g == "M" or a.g == "F") and a.kleid.face ~= nil and a.farbe.hairStyle ~= nil, "Angaben " .. wer)
    T.ok(a.ruhe[1]:find(a.g == "F" and "Female" or "Male", 1, true) ~= nil, "Ruheclip " .. wer)
    T.ok(#a.reden > 0, "Redeclips " .. wer)
end
T.ok(F.LEUTE.werkstatt.kleid.onepiece == "mechanic" and F.LEUTE.werkstatt.farbe.beard >= 21, "Henning")

-- ------------------------------------------------------------------ Laden, Entfernen

F.soll({ wunsch(nil, nil, 10, 200) })
T.eq(zahl(F.liste), 0, "ueber 90 m wird nicht geladen")
F.soll({ wunsch() })
T.eq(F.zustand("figur:werkstatt"), "da", "geladen")
local g = figuren[1]
T.ok(g.gezeigt, "gezeigt")
T.eq(g.stil.xml, "dataS/character/playerM/playerM.xml", "Vorlage")
T.eq(g.stil.configs.onepiece.item, "mechanic", "Overall")
T.eq(g.stil.configs.beard.farbe, 22, "grauer Bart")
T.eq(nodes[g.graphicsRootNode].x, 10, "am Platz")
T.ok(F.kopf("figur:werkstatt") == g.model.thirdPersonHeadNode, "Kopfort")
T.eq(zahl(callbacks), 1, "Nachlauf angemeldet")
SPIELER.z = 20 + 100
F.soll({ wunsch() })
T.eq(F.zustand("figur:werkstatt"), "da", "bis 120 m bleibt sie")
SPIELER.z = 20 + 125
F.soll({ wunsch() })
T.eq(F.zustand("figur:werkstatt"), nil, "ab 120 m weg")
T.eq(g.geloescht, 1, "geloescht")
T.eq(zahl(callbacks), 0, "Nachlauf abgemeldet")
SPIELER.z = 24
F.soll({ wunsch() })
F.soll({})
T.eq(figuren[2].geloescht, 1, "nicht mehr gewuenscht")
F.soll({ wunsch() })
F.soll({ wunsch(nil, "lehrerin") })
T.eq(figuren[3].geloescht, 1, "andere Person: neu")
T.eq(figuren[4].stil.xml, "dataS/character/playerF/playerF.xml", "Frau")
F.abbau()
T.eq(figuren[4].geloescht, 1, "Karte verlassen")
T.eq(zahl(F.liste), 0, "leer")

-- spaet fertig
J = welt({ spaet = true })
F = J.figuren
F.soll({ wunsch() })
g = figuren[1]
T.eq(F.zustand("figur:werkstatt"), "laedt", "laedt noch")
T.eq(F.kopf("figur:werkstatt"), nil, "noch kein Kopf")
F.soll({})
T.eq(g.geloescht, 0, "waehrend des Ladens nicht loeschen")
T.eq(nodes[g.graphicsRootNode].sicht, false, "versteckt")
g.fertig()
T.eq(g.geloescht, 1, "beim Fertigwerden geloescht")
T.ok(not g.gezeigt and zahl(callbacks) == 0, "nichts bleibt")
F.soll({ wunsch() })
F.abbau()
figuren[2].fertig()
T.eq(figuren[2].geloescht, 1, "nach dem Abbau: genau einmal")
-- nie fertig
F.soll({ wunsch() })
F.soll({})
for _ = 1, 40 do F.update(1000) end
T.eq(figuren[3].geloescht, 1, "Wartende werden aufgeraeumt")
-- Fehlschlag: Schild als Rueckfall
F.soll({ wunsch() })
figuren[4].fertig(2)
T.eq(F.zustand("figur:werkstatt"), nil, "nicht geladen")
T.ok(not F.kann("werkstatt") and F.kann("foerster"), "nur diese Person")
T.eq(figuren[4].geloescht, 1, "aufgeraeumt")
F.soll({ wunsch() })
T.eq(#figuren, 4, "kein neuer Versuch")
F.soll({ wunsch("figur:foerster", "foerster") })
for _ = 1, 40 do F.update(1000) end
T.ok(not F.kann("foerster"), "Zeit abgelaufen")
J = welt({ ohneClips = true })
J.figuren.soll({ wunsch() })
T.ok(not J.figuren.kann("werkstatt"), "ohne Bewegungen lieber ein Schild")

-- ------------------------------------------------------------------ Bewegung

J = welt()
F = J.figuren
SPIELER.x, SPIELER.z = 14, 20          -- rechts daneben (Blickwinkel 90 Grad)
F.soll({ wunsch() })
g = figuren[1]
local cs = g.model.skeleton
T.eq(nodes[cs].gew[0], 1, "Ruhe")
T.eq(nodes[cs].gew[1], 0, "Reden aus")
schritte(J, 40)
T.ok(math.abs(nodes[g.graphicsRootNode].ry) < 0.001, "Koerper bleibt")
local fig = F.figur("figur:werkstatt")
T.ok(math.abs(fig.blick - F.KOPF_MAX) < 0.02, "Kopf hoechstens 55 Grad: " .. math.deg(fig.blick))
for _, c in pairs(callbacks) do c[1](c[2]) end
T.ok(math.abs((nodes[g.hals].dreh or 0) + (nodes[g.kopfKnoten].dreh or 0) - fig.blick) < 0.001, "Hals und Kopf")
F.rede("figur:werkstatt", true)
F.update(100)
T.ok(nodes[cs].gew[1] > 0 and nodes[cs].gew[1] < 1, "weich eingeblendet")
T.ok(math.abs(nodes[cs].gew[0] + nodes[cs].gew[1] - 1) < 0.001, "Summe 1")
T.ok(nodes[g.graphicsRootNode].ry > 0 and nodes[g.graphicsRootNode].ry < math.pi / 2, "dreht sich weich")
schritte(J, 60)
T.eq(nodes[cs].gew[1], 1, "Reden")
T.ok(math.abs(nodes[g.graphicsRootNode].ry - math.pi / 2) < 0.01, "zum Spieler")
F.soll({})
T.eq(F.zustand("figur:werkstatt"), "da", "wer redet, bleibt stehen")
F.rede("figur:werkstatt", false)
schritte(J, 60)
T.eq(nodes[cs].gew[1], 0, "wieder Ruhe")
T.ok(math.abs(nodes[g.graphicsRootNode].ry) < 0.01, "dreht zurueck")
SPIELER.x = 30
schritte(J, 60)
T.ok(math.abs(fig.blick) < 0.01, "weit weg: Kopf gerade")

-- im Gespraech: Blickkontakt mit der Kamera, auch wenn die Bewegung den Kopf wegdreht
do
    local kopf, hals = nodes[fig.kopfKnoten], nodes[fig.hals]
    local altRichtung, altKamera, altOrt, altDrehe = localDirectionToWorld, g_cameraManager, getWorldTranslation, rotateAboutLocalAxis
    local kopfWinkel = 0.6                         -- so weit schaut die Bewegung daneben
    localDirectionToWorld = function(_, x, y, z) return math.sin(kopfWinkel), 0, math.cos(kopfWinkel) end
    g_cameraManager = { getActiveCamera = function() return "kam" end }
    getWorldTranslation = function(n) if n == "kam" then return 0, 1.65, 2 end return 0, 1.57, 0 end
    local hoch = 0
    rotateAboutLocalAxis = function(_, w, _, y) if math.abs(y) > 0.5 then kopfWinkel = kopfWinkel + w else hoch = hoch + w end end
    fig.kontakt, fig.blick = 1, 0
    for _, c in pairs(callbacks) do c[1](c[2]) end
    T.ok(math.abs(kopfWinkel) < 0.6 * (1 - F.KONTAKT) + 0.01, "schaut in die Kamera: " .. kopfWinkel)
    T.ok(math.abs(hoch) < 0.05, "gleiche Hoehe: kein Nicken " .. hoch)
    kopfWinkel = 3.0
    for _, c in pairs(callbacks) do c[1](c[2]) end
    T.ok(kopfWinkel > 3.0 - F.KOPF_MAX - 0.01, "der Kopf dreht nie weiter als erlaubt")
    localDirectionToWorld, g_cameraManager, getWorldTranslation, rotateAboutLocalAxis = altRichtung, altKamera, altOrt, altDrehe
    fig.kontakt = 0
end

-- ------------------------------------------------------------------ Gespraech

local function baum(merk)
    return { key = "figur:werkstatt", name = "Henning", start = "a", ctx = { geld = 5 },
        ende = function(c) merk.ende = (merk.ende or 0) + 1 end,
        knoten = function(id, c)
            if id == "a" then
                return { text = "Hallo.", antworten = {
                    { text = "Zahlen", preis = 2500, aus = c.geld < 10, grund = c.geld < 10 and "Zu wenig" or nil, zu = "b" },
                    { text = "Weiter bitte", zu = "b", tu = function(x) x.tu = (x.tu or 0) + 1 end },
                    { text = "Sprung", zu = "b", tu = function() return "c" end },
                    { text = "Tschuess", tu = function() merk.tschuess = (merk.offenBeiTu == nil) and g_gui.offen == nil end },
                    { text = "zu viel" } } }
            elseif id == "b" then
                return { text = string.rep("lang ", 40), weiter = "c" }
            elseif id == "c" then
                return { text = "Ende." }
            end
        end }
end

J = welt()
F = J.figuren
local G = J.gespraech
F.soll({ wunsch() })
local merk = {}
local spielerKamera = aktiv
T.ok(G.starte(baum(merk)), "startet")
local d = G.dialog
T.ok(g_gui.offen == d and G.laeuft(), "Fenster offen")
T.ok(aktiv ~= spielerKamera and kameras[aktiv] == true, "eigene Kamera")
local kam = aktiv
T.ok(F.figur("figur:werkstatt").redet, "Redebewegung")
T.ok(d.jpgFlaeche_4k.visible and not d.jpgFlaeche_4l.visible and not d.jpgFlaeche_1k.visible, "Flaeche fuer vier Antworten")
T.eq(d.jpgName_4k.text, "Henning", "Name")
T.eq(d.jpgText_4k.text, "Hallo.", "Satz")
T.eq(d.jpgLabelHoch4.text, "Zahlen", "oberstes Fach ist die erste Antwort")
T.ok(d.jpgGrund4.visible and d.jpgGrund4.text == "Zu wenig", "Grund")
T.ok(d.jpgPreis4.visible and d.jpgPreis4.text:find("2500", 1, true) ~= nil or d.jpgPreis4.text:find("2.500", 1, true) ~= nil, "Preis " .. tostring(d.jpgPreis4.text))
T.eq(d.jpgKnopf4.disabled, true, "ausgegraut")
T.eq(d.jpgLabel1.text, "Tschuess", "unterstes Fach die vierte, die fuenfte faellt weg")
T.ok(fokus.el == d.jpgKnopf3 and fokus.links == 12, "Auswahl auf der ersten waehlbaren")
d.jpgKnopf3.getIsHighlighted = function() return true end
d.jpgKnopf4.getIsHighlighted = function() return true end
d:update(16)
T.ok(d.jpgHell3.visible and not d.jpgHell4.visible, "sanft hervorgehoben, Ausgegrautes nie")
d.jpgKnopf4.klick()
T.eq(d.jpgText_4k.text, "Hallo.", "ausgegraut tut nichts")
-- Kamerafahrt
T.ok(math.abs(nodes[kam].x - 0) < 0.01 and math.abs(nodes[kam].z + 3) < 0.01, "beginnt beim Blick des Spielers")
schritte(J, 10, 50)
local hx, hz = 10, 20
local k = nodes[kam]
T.ok(math.abs((k.z - hz) - 1.15) < 0.25 and math.abs(k.x - hx) < 0.6, "vor dem Gesicht: " .. k.x .. " " .. k.z)
T.ok(math.abs(math.abs(k.x - hx) - 0.35) < 0.02, "seitlich")
T.ok(math.abs(k.fov - math.rad(38)) < 0.001, "Oeffnung 38")
T.ok(k.dir[3] > 0.5, "schaut zur Person (Kamera entlang -Z)")
-- Knoten
d.jpgKnopf3.klick()
T.eq(d.jpgText_1l.visible, true, "langer Satz, eine Antwort")
T.eq(d.jpgLabel1.text, J.spur.text("hw_jd_weiter"), "Weiter")
T.ok(not d.jpgKnopf2.visible, "nur ein Knopf")
d.jpgKnopf1.klick()
T.eq(d.jpgLabel1.text, J.spur.text("hw_jd_bisbald"), "Bis bald")
T.eq(merk.ende, nil, "noch nicht zu Ende")
d.jpgKnopf1.klick()
T.ok(not G.laeuft() and g_gui.offen == nil, "zu")
T.eq(merk.ende, 1, "ende einmal")
T.ok(not F.figur("figur:werkstatt").redet, "Rede aus")
T.eq(aktiv, kam, "Kamera faehrt erst zurueck")
schritte(J, 12, 50)
T.eq(aktiv, spielerKamera, "Kamera zurueck")
T.ok(not kameras[kam] and nodes[kam].weg, "eigene Kamera entfernt")

-- tu mit Sprung, tu ohne Ziel laeuft nach dem Schliessen
merk = {}
G.starte(baum(merk))
d.jpgKnopf2.klick()
T.eq(d.jpgText_1k.text, "Ende.", "tu nennt das Ziel")
G.beende()
merk = {}
G.starte(baum(merk))
d.jpgKnopf1.klick()
T.ok(merk.tschuess and merk.ende == 1, "erst zu, dann tu")
schritte(J, 12, 50)

-- Esc, Fenster von aussen zu, Einsteigen, Figur weg, Kameratausch, Abbau
local function offen() merk = {}; T.ok(G.starte(baum(merk)), "Start"); schritte(J, 12, 50); return aktiv end
local function zurueck(wie, sofort)
    if not sofort then schritte(J, 12, 50) end
    T.eq(aktiv, spielerKamera, wie .. ": Kamera zurueck")
    T.ok(not G.laeuft(), wie .. ": beendet")
    local n = 0 for _ in pairs(kameras) do n = n + 1 end
    T.eq(n, 1, wie .. ": keine Kamera uebrig")
end
offen()
T.eq(d:onClickBack(), false, "Esc verbraucht")
T.eq(merk.ende, 1, "Esc: ende")
zurueck("Esc")
offen()
g_gui.offen.close(d)
zurueck("Fenster geschlossen")
offen()
g_gui.offen = nil                    -- weg, ohne onClose
zurueck("Fenster verschwunden")
T.eq(merk.ende, 1, "ende trotzdem")
offen()
SPIELER.fz = true
zurueck("Einsteigen")
SPIELER.fz = false
offen()
F.abbau()
zurueck("Figur weg")
F.soll({ wunsch() })
kam = offen()
aktiv = 12345                        -- jemand anderes schaltet um
schritte(J, 1)
T.eq(aktiv, 12345, "fremde Kamera bleibt")
T.ok(not G.laeuft() and not kameras[kam], "unsere ist weg")
aktiv = spielerKamera
offen()
J.abbau()
zurueck("Karte verlassen", true)
T.eq(merk.ende, nil, "beim Abbau kein ende")
T.eq(zahl(F.liste), 0, "Figuren weg")

-- neuer Start waehrend der Rueckfahrt behaelt die urspruengliche Kamera
J = welt()
F, G = J.figuren, J.gespraech
G.dialog = nil
F.soll({ wunsch() })
spielerKamera = aktiv
merk = {}
G.starte(baum(merk))
d = G.dialog
G.beende()
G.starte(baum(merk))
schritte(J, 12, 50)
G.beende()
zurueck("erneut gestartet")

-- Wand: erst die andere Schulter, sonst naeher heran
local function kameraBei(wand)
    J = welt({ wand = wand })
    J.gespraech.dialog = nil
    J.figuren.soll({ wunsch() })
    J.gespraech.starte(baum({}))
    schritte(J, 12, 50)
    local c = nodes[aktiv]
    return c.x - 10, c.z - 20
end
local x1 = kameraBei(nil)
local x2 = kameraBei(function(dx) if dx * x1 > 0 then return 0.6 end end)
T.ok(x1 * x2 < 0, "andere Schulter")
J.gespraech.abbau()
local x3, z3 = kameraBei(function() return 0.7 end)
T.ok(math.sqrt(x3 * x3 + z3 * z3) < 0.7, "nicht durch die Wand")
J.gespraech.abbau()

-- ------------------------------------------------------------------ Besuch

J = welt()
F, G = J.figuren, J.gespraech
G.dialog = nil
J.def("scheune").wer = "werkstatt"
local st = J.hof(1)
st.angebot = { paar = { "scheune:1" }, seit = HW.month() }
JStub.knopf("angebot:scheune:1", "ja")
JStub.knopf("wahl:reihe:1", "wahl")
local S, B = J.spur, J.besuch
S.sync()
local platz = S.objekte["platz:werkstatt"]
T.ok(platz ~= nil and platz.modell == nil and platz.node == nil, "kein Schild")
T.eq(F.zustand("figur:werkstatt"), "da", "die Person steht da")
T.eq(platz.x, 10, "Stelle an der Person")
local r = st.reihe.rechnung
T.ok(r ~= nil and r.betrag > 0, "Rechnung offen")
platz.taste:run()
d = G.dialog
T.ok(G.laeuft() and g_gui.offen == d, "eigenes Fenster")
T.eq(d.jpgName_3k.text or d.jpgName_3l.text, "Henning", "Name")
T.eq(d.jpgLabel3.text, S.text("hw_jd_alle_bezahlen"), "Bezahlen")
T.ok(d.jpgPreis3.visible, "mit Preis")
T.eq(d.jpgLabel2.text, S.text("hw_jd_alle_fehlt"), "Was fehlt noch")
T.eq(d.jpgLabel1.text, S.text("hw_jd_bisbald"), "Bis bald")
d.jpgKnopf3.klick()
T.eq(#gesendet, 1, "eine Aktion")
T.ok(gesendet[1][2] == "besuchZahlen" and gesendet[1][3][1] == "reihe", "an den Server")
-- der Server hat noch nicht geantwortet: kurz warten, dann der Dank
T.eq(d.jpgText_1k.text, S.text("hw_jd_werkstatt_wart"), "wartet auf den Server")
J.bezahlen(1, "reihe")
schritte(J, 1)
T.eq(d.jpgText_1l.visible and d.jpgText_1l.text or d.jpgText_1k.text, S.text("hw_jd_werkstatt_dank"), "Dank")
d.jpgKnopf1.klick()
T.ok(not G.laeuft(), "zu")
-- zu wenig Geld (neue Rechnung)
st.reihe.rechnung.ok = false
g_farmManager:getFarmById(1).money = 10
S.sync()
S.objekte["platz:werkstatt"].taste:run()
T.ok(d.jpgKnopf3.disabled == true and d.jpgGrund3.text == S.text("hw_jd_geld"), "ausgegraut mit Grund")
G.beende()
g_farmManager:getFarmById(1).money = 500000
-- ohne Recht
g_currentMission.getHasPlayerPermission = function() return false end
S.objekte["platz:werkstatt"].taste:run()
T.eq(d.jpgGrund3.text, S.text("hw_jd_recht"), "ohne Freigabe")
G.beende()
g_currentMission.getHasPlayerPermission = nil
-- Figur nicht ladbar: Schild
F.kaputt.werkstatt = true
F.abbau()
F.kaputt.werkstatt = true
schritte(J, 12, 50)
S.sync()
platz = S.objekte["platz:werkstatt"]
T.ok(platz.modell == "platz" and platz.node ~= nil, "Schild als Rueckfall")
platz.taste:run()
T.ok(G.laeuft(), "Gespraech geht auch ohne Figur")
T.eq(aktiv, kameras.spieler, "ohne Figur keine Kamerafahrt")
G.beende()
-- nichts mehr zu zeigen: Figuren gehen
F.kaputt = {}
S.sync()
T.eq(F.zustand("figur:werkstatt"), "da", "wieder da")
st.reihe = nil
S.sync()
T.eq(zahl(F.liste), 0, "ohne Vorhaben niemand")

-- ------------------------------------------------------------------ Vom Angebot bis zur Rechnung (wie auf dem Server)

J = welt()
F, G = J.figuren, J.gespraech
G.dialog = nil
J.def("scheune").wer = "werkstatt"
J.restAbgeben = function() end                       -- Paket M1 ist da
st = J.hof(1)
st.reihe, st.angebot = nil, { paar = { "scheune:1" }, seit = HW.month() }
S, B = J.spur, J.besuch
local function ausfuehren()                          -- der Server antwortet erst jetzt
    for _, x in ipairs(gesendet) do
        local name, args = x[2], x[3]
        if name == "gAnnehmen" then J.annehmen(1, args[1], args[2], args[3])
        elseif name == "gWaehlen" then J.waehlen(1, args[1], args[2])
        elseif name == "besuchZahlen" then J.aktion(1, name, args) end
    end
    gesendet = {}
end
local fensterSlot
J.fenster = { wahl = function(slot, fertig) fensterSlot = slot; J.fensterFertig = fertig end }
local data = J.sicht(1)
T.ok(#data.angebote == 1 and data.angebote[1].wer == "werkstatt" and data.angebote[1].anteil > 0, "Angebot in der Sicht")
T.ok(J.apply(1, J.encode(1)) == true, "Sicht laesst sich verschicken")
S.sync()
T.eq(F.zustand("figur:werkstatt"), "da", "Henning steht schon beim Angebot da")
local function beschriftung()
    local out = {}
    for fach = 4, 1, -1 do
        if d["jpgKnopf" .. fach].visible then
            local l = d["jpgLabelHoch" .. fach].visible and d["jpgLabelHoch" .. fach] or d["jpgLabel" .. fach]
            out[#out + 1] = l.text
        end
    end
    return out
end
local function satz()
    for n = 1, 4 do
        for _, art in ipairs({ "k", "l" }) do
            if d["jpgText_" .. n .. art].visible then return d["jpgText_" .. n .. art].text end
        end
    end
end
local function druecke(text)
    for fach = 1, 4 do
        for _, n in ipairs({ "jpgLabel", "jpgLabelHoch" }) do
            local l = d[n .. fach]
            if l.visible and l.text == text then d["jpgKnopf" .. fach].klick() return true end
        end
    end
    T.ok(false, "Antwort fehlt: " .. text .. " in " .. tostring(satz()) .. " / " .. table.concat(beschriftung(), " | "))
    return false
end
S.objekte["platz:werkstatt"].taste:run()
d = G.dialog
T.eq(satz(), S.text("hw_jd_werkstatt_angebot"), "H1")
druecke("Zeig sie uns.")
T.eq(satz(), S.text("hw_jd_werkstatt_zusage"), "erst zusagen")
druecke(S.text("hw_jd_werkstatt_zusage_ja"))
T.eq(satz(), S.text("hw_jd_werkstatt_wart"), "wartet auf den Server")
T.eq(gesendet[1] ~= nil and gesendet[1][2], "gAnnehmen", "angenommen wird auf dem Server")
ausfuehren()
schritte(J, 10, 50)
T.ok(fensterSlot == "reihe" and not G.laeuft(), "Fenster Maschinenwahl, Gespraech zu")
HW.net.sendAction("jahr", "gWaehlen", { "reihe", 1 })     -- das echte Fenster schickt die Wahl selbst
J.fensterFertig(1)
T.eq(#gesendet, 1, "das Gespraech schickt die Wahl nicht ein zweites Mal")
schritte(J, 6, 50)
T.ok(G.laeuft() and satz() == S.text("hw_jd_werkstatt_wart"), "wartet wieder")
ausfuehren()
schritte(J, 2, 50)
T.ok(string.find(satz(), "Marke 1", 1, true) ~= nil, "H4 nennt die Maschine: " .. tostring(satz()))
druecke(S.text("hw_jd_werkstatt_und"))
T.eq(satz(), S.text("hw_jd_werkstatt_los"), "H5")
druecke(S.text("hw_jd_alle_bezahlen"))
ausfuehren()
schritte(J, 2, 50)
T.eq(satz(), S.text("hw_jd_werkstatt_dank"), "H6")
T.ok(st.reihe.rechnung.ok == true, "bezahlt")
G.beende()
-- geschlossen ohne Wahl
st.reihe.zustand = "wahl"
S.sync()
S.objekte["platz:werkstatt"].taste:run()
T.eq(satz(), S.text("hw_jd_werkstatt_auswahl"), "noch nicht gewaehlt")
druecke("Zeig sie uns.")
J.fensterFertig(false)
schritte(J, 6, 50)
T.eq(satz(), S.text("hw_jd_werkstatt_keine"), "nichts genommen")
T.eq(#gesendet, 0, "ohne Wahl keine Aktion")
G.beende()
-- ohne Fenster: ins Auftragsbuch
J.fenster = nil
S.objekte["platz:werkstatt"].taste:run()
T.eq(satz(), S.text("hw_jd_alle_buch"), "ohne M3")
G.beende()
J.restAbgeben = nil

-- ------------------------------------------------------------------ Dedicated Server

J = welt({ dedicated = true })
J.figuren.soll({ wunsch() })
J.figuren.update(16)
J.spur.sync()
T.eq(#figuren, 0, "keine Figur auf dem Server")
T.ok(not J.figuren.kann("werkstatt"), "nicht moeglich")
T.ok(not J.gespraech.starte(baum({})), "kein Gespraech")
J.gespraech.update(16)
J.abbau()
