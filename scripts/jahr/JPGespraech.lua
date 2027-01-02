-- FS25_Hofwirtschaft - Jahresprogramm: das eigene Gespraechsfenster mit Blick auf die Person.
-- Alles nur auf dem eigenen PC; Wirkungen (bezahlen, annehmen) laufen in "tu" ueber die Server-Aktionen.
--
-- JP.gespraech.starte({ key = Figur oder nil, name = Text, start = "id", ctx = {}, ende = function(ctx) end,
--     knoten = function(id, ctx) return { text = Text, weiter = "id" oder nil,
--         antworten = { { text = Text, zu = "id" oder nil, tu = function(ctx) end, aus = bool, grund = Text, preis = Zahl } } } end })
-- Hoechstens vier Antworten. Ohne Antworten: ein Knopf "Weiter" (weiter gesetzt) oder "Bis bald".
-- Antwort mit zu: erst tu, dann der naechste Knoten (gibt tu einen Text zurueck, ist der der naechste Knoten).
-- Antwort ohne zu: erst geht das Fenster zu, dann laeuft tu, dann ende.
-- Fenster: gui/JPGespraech.xml (erzeugt mit tools/make-gespraech-gui.py). Nur ASCII. Im Spiel gesehen (02.01.2027): Fenster, Kamera, Bedienung mit der Maus; offen ist die englische Oberflaeche.

local JP = HW.jahr or {}
HW.jahr = JP

JP.gespraech = {}
local G = JP.gespraech
local K = {}                        -- die Kamera
G.kamera = K

G.ZAHL = 4
G.KURZ = 125                        -- Zeichen: bis dahin reichen zwei Zeilen
K.DAUER_MS = 450
K.VOR, K.SEITE = 1.15, 0.35
K.FOV = math.rad(38)
K.ZIEL_TIEFER = 0.17                -- Blick unter den Kopf: das Gesicht steht ueber dem Fenster
K.KOPF_HOCH = 0.06
K.LICHT_M, K.LICHT_TAG, K.LICHT_NACHT = 2.0, 0.65, 0.15     -- Reichweite, Helligkeit am Tag und in der Nacht
K.MIN_M, K.WAND_M = 0.45, 0.12
K.DING_M, K.DING_HOCH, K.DING_FOV = 7.5, 2.4, math.rad(48)   -- Blick auf etwas Grosses (die Maschine)

local function warne(was, err)
    G.gewarnt = G.gewarnt or {}
    if G.gewarnt[was] then return end
    G.gewarnt[was] = true
    HW.log("jahr", "Gespraech " .. was .. ": " .. tostring(err))
end

local function text(key) return HW.menu.text(key) end

local function zeichen(t)
    local _, n = string.gsub(t, "[^\128-\191]", "")
    return n
end

local function geld(n)
    local t = nil
    pcall(function() t = g_i18n:formatMoney(n, 0, true, false) end)
    return t or tostring(n)
end

local function anzeige()
    return g_dedicatedServer == nil and g_client ~= nil and g_currentMission ~= nil
end

local function imFahrzeug()
    local pl = g_localPlayer
    return pl ~= nil and pl.getIsInVehicle ~= nil and pl:getIsInVehicle() == true
end

-- ------------------------------------------------------------------ Kamera

local function mische(a, b, t) return a + (b - a) * t end

local function strahl(x, y, z, dx, dy, dz, weit)
    if raycastClosest == nil or CollisionFlag == nil then return nil end
    local maske = 0
    for _, n in ipairs({ "STATIC_OBJECT", "TERRAIN", "BUILDING", "VEHICLE", "TREE" }) do
        maske = maske + (CollisionFlag[n] or 0)
    end
    local treffer = { t = nil }
    function treffer:jpTreffer(node, _, _, _, distanz)
        if node ~= nil and node ~= 0 then self.t = distanz end
        return false
    end
    raycastClosest(x, y, z, dx, dy, dz, weit, "jpTreffer", treffer, maske)
    return treffer.t
end

-- Platz vor dem Gesicht, notfalls auf der anderen Schulter oder naeher heran
local function platz(hx, hy, hz, fx, fz)
    local bester = nil
    for _, s in ipairs({ 1, -1 }) do
        -- rechts vom Spieler, der in Richtung -f schaut
        local dx, dy, dz = fx * K.VOR + fz * K.SEITE * s, 0.05, fz * K.VOR - fx * K.SEITE * s
        local weit = math.sqrt(dx * dx + dy * dy + dz * dz)
        dx, dy, dz = dx / weit, dy / weit, dz / weit
        local t = strahl(hx, hy, hz, dx, dy, dz, weit)
        local frei = (t ~= nil and t < weit) and math.max(K.MIN_M, t - K.WAND_M) or weit
        if bester == nil or frei > bester.frei then
            bester = { frei = frei, x = hx + dx * frei, y = hy + dy * frei, z = hz + dz * frei }
        end
        if frei >= weit then break end
    end
    if JP.hoehe ~= nil then bester.y = math.max(bester.y, JP.hoehe(bester.x, bester.z, bester.y - 1) + 0.3) end
    return bester
end

local function gibtEs(node)
    if node == nil then return false end
    if entityExists ~= nil then return entityExists(node) end
    return true
end

-- kleines warmes Licht vor dem Gesicht: gegen die Sonne steht es sonst im Dunkeln (im Spiel eingestellt)
local function lichtWeg()
    if gibtEs(K.licht) then pcall(delete, K.licht) end
    K.licht = nil
end
local function lichtAn(hx, hy, hz, fx, fz)
    lichtWeg()
    if createLightSource == nil or LightType == nil or LightType.POINT == nil or setLightColor == nil then return end
    pcall(function()
        local node = createLightSource("jpGespraechLicht", LightType.POINT, 0, 0, 0, K.LICHT_M)
        link(getRootNode(), node)
        setWorldTranslation(node, hx + fx * 0.9 + fz * 0.4, hy, hz + fz * 0.9 - fx * 0.4)
        K.licht = node
    end)
end
local function lichtHell(s)
    if not gibtEs(K.licht) then return end
    local env = g_currentMission ~= nil and g_currentMission.environment or nil
    local h = (env ~= nil and env.isSunOn == false and K.LICHT_NACHT or K.LICHT_TAG) * s
    pcall(setLightColor, K.licht, h, h * 0.93, h * 0.84)
end

-- Kamera sofort zurueckgeben. fremd: jemand anderes hat schon umgeschaltet, dann nicht dazwischenfunken
local function freigeben(fremd)
    local node, vor = K.node, K.vor
    K.node, K.vor, K.ziel, K.p, K.richtung, K.von, K.jetzt = nil, nil, nil, nil, nil, nil, nil
    lichtWeg()
    if node == nil then return end
    pcall(function()
        if not fremd and g_cameraManager:getActiveCamera() == node then
            if gibtEs(vor) then
                g_cameraManager:setActiveCamera(vor)
            elseif g_localPlayer ~= nil and g_localPlayer.camera ~= nil then
                g_localPlayer.camera:makeCurrent()
            end
        end
    end)
    pcall(function() g_cameraManager:removeCamera(node) end)
    pcall(delete, node)
end
K.freigeben = freigeben

local function stelle()
    local p = K.p
    local s = p * p * (3 - 2 * p)
    local von = K.von
    if von == nil then                  -- vom Blick des Spielers aus
        local ax, ay, az = getWorldTranslation(K.vor)
        local bx, by, bz = localDirectionToWorld(K.vor, 0, 0, -1)
        local z = K.ziel
        local dx, dy, dz = z.lx - ax, z.ly - ay, z.lz - az
        local weit = math.max(0.5, math.sqrt(dx * dx + dy * dy + dz * dz))
        von = { x = ax, y = ay, z = az, lx = ax + bx * weit, ly = ay + by * weit, lz = az + bz * weit, fov = K.fovVor }
    end
    local z = K.ziel
    local j = { x = mische(von.x, z.x, s), y = mische(von.y, z.y, s), z = mische(von.z, z.z, s),
        lx = mische(von.lx, z.lx, s), ly = mische(von.ly, z.ly, s), lz = mische(von.lz, z.lz, s),
        fov = mische(von.fov, z.fov or K.FOV, s) }
    local rx, ry, rz = j.lx - j.x, j.ly - j.y, j.lz - j.z
    local l = math.sqrt(rx * rx + ry * ry + rz * rz)
    if l < 0.001 then return end
    K.jetzt = j
    setWorldTranslation(K.node, j.x, j.y, j.z)
    -- Kameras schauen entlang -Z
    setDirection(K.node, -rx / l, -ry / l, -rz / l, 0, 1, 0)
    setFovY(K.node, j.fov)
    lichtHell(K.von == nil and s or 1 - s)        -- schwenkt der Blick auf die Maschine, geht das Gesichtslicht aus
end

-- waehrend des Gespraechs auf ein Ding schwenken (node: dessen Wurzel), vom Spieler aus gesehen, leicht von der Seite
function K.blickAuf(node)
    if K.node == nil or node == nil or K.jetzt == nil then return false end
    local ok, err = pcall(function()
        local mx, my, mz = getWorldTranslation(node)
        local px, _, pz = JP.figuren.spielerPos()
        local fx, fz = (px or mx) - mx, (pz or mz + 1) - mz
        local l = math.sqrt(fx * fx + fz * fz)
        if l < 0.05 then fx, fz, l = 0, 1, 1 end
        fx, fz = fx / l, fz / l
        local c, sn = math.cos(0.45), math.sin(0.45)
        fx, fz = fx * c - fz * sn, fx * sn + fz * c
        local x, y, z = mx + fx * K.DING_M, my + K.DING_HOCH, mz + fz * K.DING_M
        if JP.hoehe ~= nil then y = math.max(y, JP.hoehe(x, z, my) + 1.2) end
        K.von = K.jetzt
        -- der Blick geht etwas unter die Mitte: die Maschine steht ueber dem Fenster
        K.ziel = { x = x, y = y, z = z, lx = mx, ly = my + 0.4, lz = mz, fov = K.DING_FOV }
        K.p, K.richtung = 0, 1
        stelle()
    end)
    if not ok then warne("Schwenk", err) end
    return ok
end

function K.start(kopfNode)
    if kopfNode == nil or createCamera == nil or g_cameraManager == nil then return false end
    local ok, err = pcall(function()
        local hx, hy, hz = getWorldTranslation(kopfNode)
        hy = hy + K.KOPF_HOCH
        local px, _, pz = JP.figuren.spielerPos()
        local fx, fz = (px or hx) - hx, (pz or hz + 1) - hz
        local l = math.sqrt(fx * fx + fz * fz)
        if l < 0.05 then fx, fz, l = 0, 1, 1 end
        fx, fz = fx / l, fz / l
        local o = platz(hx, hy, hz, fx, fz)
        local vor = K.vor
        if K.node == nil then
            vor = g_cameraManager:getActiveCamera()
            local node = createCamera("jpGespraech", K.FOV, 0.05, 5000)
            link(getRootNode(), node)
            K.node, K.p = node, 0
            g_cameraManager:addCamera(node, nil, false)
        end
        K.vor, K.richtung, K.von = vor, 1, nil
        K.fovVor = getFovY ~= nil and getFovY(vor) or K.FOV
        K.ziel = { x = o.x, y = o.y, z = o.z, lx = hx, ly = hy - K.ZIEL_TIEFER, lz = hz }
        lichtAn(hx, hy, hz, fx, fz)
        stelle()
        g_cameraManager:setActiveCamera(K.node)
    end)
    if not ok then
        warne("Kamera", err)
        freigeben()
        return false
    end
    return true
end

function K.zurueck()
    if K.node == nil then return end
    -- nach einem Schwenk geht es von dort aus zurueck
    if K.von ~= nil then K.von, K.p = nil, 1 end
    K.richtung = -1
end

function K.update(dt)
    if K.node == nil then return end
    if g_cameraManager:getActiveCamera() ~= K.node then
        freigeben(true)
        return
    end
    if K.richtung < 0 and imFahrzeug() then freigeben() return end
    K.p = math.max(0, math.min(1, K.p + K.richtung * (dt or 0) / K.DAUER_MS))
    if K.richtung < 0 and (K.p <= 0 or not gibtEs(K.vor)) then
        freigeben()
        return
    end
    local ok, err = pcall(stelle)
    if not ok then warne("Kamerafahrt", err) freigeben() end
end

-- ------------------------------------------------------------------ Fenster

local function setze(el, t)
    if el ~= nil and el.setText ~= nil then el:setText(t or "") end
end
local function sicht(el, an)
    if el ~= nil and el.setVisible ~= nil then el:setVisible(an == true) end
end

local function erzeuge()
    local cls = {}
    local dlg = MessageDialog.new(nil, Class(cls, MessageDialog))

    -- Antwort i von n liegt im Fach n - i + 1 (Fach 1 ist das unterste)
    function cls:jpgFuelle()
        local st = G.st
        if st == nil then return end
        local l, n = st.antworten, #st.antworten
        local art = (zeichen(st.text) <= G.KURZ and string.find(st.text, "\n", 1, true) == nil) and "k" or "l"
        for zahl = 1, G.ZAHL do
            for _, a in ipairs({ "k", "l" }) do
                local an = zahl == n and a == art
                local id = zahl .. a
                sicht(self["jpgFlaeche_" .. id], an)
                sicht(self["jpgName_" .. id], an)
                sicht(self["jpgText_" .. id], an)
                if an then
                    setze(self["jpgName_" .. id], st.name)
                    setze(self["jpgText_" .. id], st.text)
                end
            end
        end
        for fach = 1, G.ZAHL do
            local a = l[n - fach + 1]
            local da = a ~= nil
            local mitGrund = da and a.grund ~= nil and a.grund ~= ""
            sicht(self["jpgTafel" .. fach], da)
            sicht(self["jpgHell" .. fach], false)
            sicht(self["jpgLabel" .. fach], da and not mitGrund and not a.aus)
            sicht(self["jpgLabelAus" .. fach], da and not mitGrund and a.aus == true)
            sicht(self["jpgLabelHoch" .. fach], mitGrund)
            sicht(self["jpgGrund" .. fach], mitGrund)
            sicht(self["jpgPreis" .. fach], da and a.preis ~= nil)
            local t = da and a.text or ""
            setze(self["jpgLabel" .. fach], t)
            setze(self["jpgLabelAus" .. fach], t)
            setze(self["jpgLabelHoch" .. fach], t)
            setze(self["jpgGrund" .. fach], mitGrund and a.grund or "")
            setze(self["jpgPreis" .. fach], da and a.preis ~= nil and geld(a.preis) or "")
            local k = self["jpgKnopf" .. fach]
            sicht(k, da)
            if k ~= nil and k.setDisabled ~= nil then k:setDisabled(not da or a.aus == true) end
        end
    end

    -- Pfeile: von oben nach unten durch die waehlbaren Antworten
    function cls:jpgFokus()
        local st = G.st
        if st == nil or FocusManager == nil then return end
        local knoepfe = {}
        for i = 1, #st.antworten do
            if not st.antworten[i].aus then knoepfe[#knoepfe + 1] = self["jpgKnopf" .. (#st.antworten - i + 1)] end
        end
        if FocusManager.linkElements ~= nil then
            for i, k in ipairs(knoepfe) do
                FocusManager:linkElements(k, FocusManager.TOP, knoepfe[i - 1] or knoepfe[#knoepfe])
                FocusManager:linkElements(k, FocusManager.BOTTOM, knoepfe[i + 1] or knoepfe[1])
                FocusManager:linkElements(k, FocusManager.LEFT, k)
                FocusManager:linkElements(k, FocusManager.RIGHT, k)
            end
        end
        if knoepfe[1] ~= nil and FocusManager.setFocus ~= nil then FocusManager:setFocus(knoepfe[1]) end
    end

    function cls:jpgOnOpen()
        MessageDialog.onOpen(self)
        self.jpgOffen = true
        self:jpgFuelle()
        local ok, err = pcall(self.jpgFokus, self)
        if not ok then warne("Fokus", err) end
    end

    function cls:jpgOnClose()
        self.jpgOffen = false
        MessageDialog.onClose(self)
        if not G.schliesst then G.beende() end
    end

    function cls:onClickBack()          -- Esc
        G.beende()
        return false
    end

    -- kein Knopf traegt MENU_BACK, darum kaeme Esc sonst nie an
    function cls:inputEvent(action, value, eventUsed)
        local eltern = cls.superClass ~= nil and cls:superClass() or MessageDialog
        if eltern.inputEvent ~= nil then eventUsed = eltern.inputEvent(self, action, value, eventUsed) end
        if not eventUsed and InputAction ~= nil and action == InputAction.MENU_BACK then
            self:onClickBack()
            eventUsed = true
        end
        return eventUsed
    end

    for fach = 1, G.ZAHL do
        cls["onClickJpg" .. fach] = function(self)
            local st = G.st
            if st ~= nil then G.waehle(#st.antworten - fach + 1) end
        end
    end

    -- die Antwort unter Maus oder Auswahl leuchtet sanft
    function cls:update(dt)
        local eltern = cls.superClass ~= nil and cls:superClass() or MessageDialog
        if eltern.update ~= nil then eltern.update(self, dt) end
        for fach = 1, G.ZAHL do
            local k = self["jpgKnopf" .. fach]
            local an = k ~= nil and G.st ~= nil and fach <= #G.st.antworten
                and not G.st.antworten[#G.st.antworten - fach + 1].aus
                and ((k.getIsFocused ~= nil and k:getIsFocused()) or (k.getIsHighlighted ~= nil and k:getIsHighlighted()))
            sicht(self["jpgHell" .. fach], an == true)
        end
    end

    return dlg
end

function G.lade()
    if G.dialog ~= nil then return true end
    local ok, grund = pcall(function()
        g_gui:loadProfiles(HW.dir .. "gui/JPGespraechProfile.xml")
        local dlg = erzeuge()
        g_gui:loadGui(HW.dir .. "gui/JPGespraech.xml", "JPGespraech", dlg)
        -- loadGui wirft bei einem Fehler im XML nicht
        if dlg.jpgKnopf1 == nil or dlg.jpgKnopf4 == nil or dlg.jpgText_1k == nil then error("Felder fehlen nach dem Laden") end
        G.dialog = dlg
    end)
    if not ok then
        warne("laden", grund)
        G.dialog = nil
    end
    return G.dialog ~= nil
end

-- ------------------------------------------------------------------ Ablauf

function G.laeuft() return G.st ~= nil end

-- Knoten holen und merken; false, wenn es ihn nicht gibt
local function knoten(st, id)
    local ok, k = pcall(st.knoten, id, st.ctx)
    if not ok or type(k) ~= "table" then
        warne("Knoten " .. tostring(id), ok and "fehlt" or k)
        return false
    end
    local l = {}
    for i, a in ipairs(k.antworten or {}) do
        if i <= G.ZAHL then l[i] = a end
    end
    if #l == 0 then
        l[1] = { text = text(k.weiter ~= nil and "hw_jd_weiter" or "hw_jd_bisbald"), zu = k.weiter }
    end
    st.id, st.text, st.antworten = id, tostring(k.text or ""), l
    return true
end

function G.starte(o)
    if not anzeige() or g_gui == nil or type(o) ~= "table" or type(o.knoten) ~= "function" or imFahrzeug() then return false end
    if G.st ~= nil then G.beende() end
    if not G.lade() then return false end
    local st = { key = o.key, name = tostring(o.name or ""), knoten = o.knoten, ctx = o.ctx or {}, ende = o.ende }
    if not knoten(st, o.start) then return false end
    G.st = st
    local ok, gezeigt = pcall(g_gui.showDialog, g_gui, "JPGespraech")
    if not ok or gezeigt == nil then
        G.st = nil
        warne("zeigen", gezeigt)
        return false
    end
    local F = JP.figuren
    if F ~= nil and st.key ~= nil and F.zustand(st.key) == "da" then
        st.figur = true
        F.rede(st.key, true)
        K.start(F.kopf(st.key))
    end
    return true
end

-- Gespraech zu Ende: Fenster, Bewegung, Kamera. dazwischen() laeuft nach dem Schliessen, vor "ende"
function G.beende(dazwischen)
    local st = G.st
    if st == nil then return end
    G.st = nil
    local dlg = G.dialog
    if dlg ~= nil and dlg.jpgOffen then
        G.schliesst = true
        local ok, err = pcall(dlg.close, dlg)
        G.schliesst = false
        dlg.jpgOffen = false
        if not ok then warne("schliessen", err) end
    end
    if JP.figuren ~= nil and st.figur then JP.figuren.rede(st.key, false) end
    K.zurueck()
    for _, fn in ipairs({ dazwischen or false, st.ende or false }) do
        if fn then
            local ok, err = pcall(fn, st.ctx)
            if not ok then warne("Wirkung", err) end
        end
    end
end

function G.waehle(i)
    local st = G.st
    if st == nil then return end
    local a = st.antworten[i]
    if a == nil or a.aus then return end
    if a.zu == nil then
        G.beende(a.tu)
        return
    end
    local ziel = a.zu
    if a.tu ~= nil then
        local ok, erg = pcall(a.tu, st.ctx)
        if not ok then warne("Wirkung", erg) end
        if ok and type(erg) == "string" then ziel = erg end
    end
    if G.st ~= st then return end
    G.springe(ziel)
end

-- im laufenden Gespraech zu einem Knoten wechseln (auch von aussen: die neue Sicht ist da)
function G.springe(ziel)
    local st = G.st
    if st == nil then return end
    if not knoten(st, ziel) then G.beende() return end
    local dlg = G.dialog
    if dlg ~= nil then
        dlg:jpgFuelle()
        local ok, err = pcall(dlg.jpgFokus, dlg)
        if not ok then warne("Fokus", err) end
    end
end

function G.update(dt)
    local st = G.st
    if st ~= nil then
        local offen = G.dialog ~= nil and G.dialog.jpgOffen
        if offen and g_gui.getIsDialogVisible ~= nil then offen = g_gui:getIsDialogVisible() end
        -- hat jemand anderes die Kamera umgeschaltet, ist das Gespraech auch vorbei
        local weg = K.node ~= nil and g_cameraManager:getActiveCamera() ~= K.node
        if not offen or weg or imFahrzeug() or (st.figur and JP.figuren.zustand(st.key) ~= "da") then G.beende() end
    end
    K.update(dt)
end

-- Karte verlassen: alles sofort weg, ohne Fahrt und ohne "ende"
function G.abbau()
    if G.st ~= nil then
        G.st.ende = nil
        G.beende()
    end
    freigeben()
    G.dialog = nil
end

local abbauVorher = JP.abbau
function JP.abbau()
    G.abbau()
    if abbauVorher ~= nil then return abbauVorher() end
end

addModEventListener({
    update = function(_, dt) G.update(dt) end,
    deleteMap = function() G.abbau() end,
})
