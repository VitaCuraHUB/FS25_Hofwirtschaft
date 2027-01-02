-- FS25_Hofwirtschaft - Jahresprogramm: die Uebergabe als Moment.
-- Eine neu uebergebene Maschine traegt eine rote Schleife auf der Haube, bis sie einen Namen hat. Wer zum ersten
-- Mal einsteigt, wird nach dem Namen gefragt; danach sagt das Spiel beim Einsteigen kurz den Namen.
-- (Gewaschen und vollgetankt kommt sie schon von Auftragsketten.) Haengt sich nur um die Funktionen des Motors und
-- der Anzeige herum, ohne sie zu aendern.
-- Dazu: die Meldung, wo die Maschine jetzt steht, und die Lackwahl an der gelieferten Maschine (nur der Lack,
-- nie ein Schaden). Im Spiel gesehen (02.01.2027): Uebergabe mit Schleife beim Haendler; Taufe und Lackwahl sind offen.

local JP = HW.jahr
local U = {
    knoten = {},          -- C: objectId -> { node, anfrage }
    gefragt = {},         -- C: Nummer in fertig -> true (in dieser Sitzung schon gefragt)
    genannt = {},         -- C: Nummer in fertig -> Zeit der letzten Nennung
    uhr = 0, takt = 0, zeit = 0,
}
JP.uebergabe = U

U.DATEI = "modelle/schleife.i3d"
U.NENN_PAUSE_MS = 60000      -- den Namen nicht bei jedem Aussteigen und Einsteigen wiederholen
U.FRAGE_NACH_MS = 1500       -- erst ankommen lassen, dann fragen
U.NENNEN = 4                 -- Fassungen hw_jp_fest_ein_<n>
U.LACK = { alt = 0.6, neu = 0 }  -- Lackabnutzung der gelieferten Maschine: "wie frueher" oder "wie neu"
U.fund = {}                  -- S: farmId -> wo das gesuchte Teil lag (fuers Jahrbuch)

local function warne(was, err)
    HW.warnOnce("jahr:fest:" .. was, "Uebergabe (" .. was .. "): " .. tostring(err))
end

-- ------------------------------------------------------------------ Server: Maschinen merken

local function fahrzeuge()
    local sys = g_currentMission ~= nil and g_currentMission.vehicleSystem or nil
    return sys ~= nil and sys.vehicles or {}
end

local function uidVon(v)
    local uid = v.uniqueId
    if uid == nil and v.getUniqueId ~= nil then uid = v:getUniqueId() end
    return uid ~= nil and tostring(uid) or nil
end

-- die Fahrzeuge einer Uebergabe, wenn der Motor sie nicht selbst gemerkt hat: je Datei das juengste des Hofs,
-- das noch keiner anderen Uebergabe gehoert. Die Hauptmaschine steht zuerst.
function U.finde(farmId, st, files)
    local vergeben, out = {}, {}
    for _, f in ipairs(st.fertig) do
        for _, uid in ipairs(f.uids or {}) do vergeben[tostring(uid)] = true end
    end
    local liste = fahrzeuge()
    for _, datei in ipairs(files or {}) do
        for i = #liste, 1, -1 do
            local v = liste[i]
            local uid = v.configFileName == datei and v.ownerFarmId == farmId and uidVon(v) or nil
            if uid ~= nil and not vergeben[uid] then
                vergeben[uid] = true
                out[#out + 1] = uid
                break
            end
        end
    end
    return out
end

-- die Lackwahl sieht man an der Maschine (das Spiel schickt den Lack selbst an alle)
function U.lackiere(f)
    local ziel = U.LACK[f.lack or ""]
    local uid = f.uids ~= nil and f.uids[1] or nil
    if ziel == nil or uid == nil then return false end
    for _, v in ipairs(fahrzeuge()) do
        if uidVon(v) == tostring(uid) and v.addWearAmount ~= nil and v.getWearTotalAmount ~= nil then
            local ok, err = pcall(function() v:addWearAmount(ziel - v:getWearTotalAmount(), true) end)
            if not ok then warne("lack", err) end
            return ok
        end
    end
    return false
end

-- neue Eintraege in "fertig" bemerken. Alles, was vor dem ersten Blick schon da war (alte Spielstaende), bleibt,
-- wie es ist: keine Schleife, keine Frage.
function U.verarbeite(farmId)
    local st = JP.s.farms[farmId]
    if st == nil or not HW.isServer() then return end
    local n = #(st.fertig or {})
    if st.festBis == nil then st.festBis = n end
    while st.festBis < n do
        st.festBis = st.festBis + 1
        local f = st.fertig[st.festBis]
        if f.uids == nil or #f.uids == 0 then f.uids = U.finde(farmId, st, f.files) end
        f.fundOrt, U.fund[farmId] = f.fundOrt or U.fund[farmId], nil
        U.lackiere(f)
        -- ueberall derselbe Satz, wo die Maschine jetzt ist
        JP.post(farmId, "quittung", "hw_jk_steht", tostring(f.name))
        if f.taufe == nil and #f.uids > 0 then
            f.schleife = true
            JP.post(farmId, "quittung", "hw_jp_fest_msg_da")
        end
    end
end

-- was der Spieler-PC ueber die Maschinen wissen muss: die Netz-Nummern (Kennungen kennt er nicht)
function U.maschinen(farmId)
    local st = JP.s.farms[farmId]
    local out = {}
    if st == nil then return out end
    local nach = {}
    for _, v in ipairs(fahrzeuge()) do
        local uid = uidVon(v)
        if uid ~= nil then nach[uid] = v end
    end
    for i, f in ipairs(st.fertig or {}) do
        local oids = {}
        for _, uid in ipairs(f.uids or {}) do
            local v = nach[tostring(uid)]
            local oid = v ~= nil and NetworkUtil.getObjectId(v) or nil
            if oid ~= nil then oids[#oids + 1] = oid end
        end
        if #oids > 0 then
            out[#out + 1] = { i = i, oids = oids, name = f.name, taufe = f.taufe, schleife = f.schleife == true }
        end
    end
    return out
end

local sichtVorher = JP.sicht
function JP.sicht(farmId)
    local data = sichtVorher(farmId)
    local ok, err = pcall(function()
        U.verarbeite(farmId)
        data.fest = data.fest or {}
        data.fest.m = U.maschinen(farmId)
    end)
    if not ok then warne("sicht", err) end
    return data
end

-- wo das gesuchte Teil lag, weiss nur das laufende Vorhaben: vor dem Abholen merken
local abholenVorher = JP.abholen
function JP.abholen(farmId, slot, userId)
    local v = JP.hof(farmId)[slot]
    local gem = v ~= nil and v.gem or nil
    U.fund[farmId] = gem ~= nil and gem.ok and gem.ort or nil
    return abholenVorher(farmId, slot, userId)
end

local taufenVorher = JP.taufen
function JP.taufen(farmId, index, name)
    local ok, text = taufenVorher(farmId, index, name)
    local f = ok and JP.hof(farmId).fertig[index] or nil
    if f ~= nil and f.schleife and f.taufe ~= nil then
        f.schleife = nil
        JP.post(farmId, "quittung", "hw_jp_fest_msg_getauft", f.taufe)
        JP.melde(farmId)
    end
    return ok, text
end

-- ------------------------------------------------------------------ Spieler-PC: die Schleife

local function gibts(node)
    return node ~= nil and node ~= 0 and (entityExists == nil or entityExists(node))
end

local function wurzel(v)
    local c = v.components
    return c ~= nil and c[1] ~= nil and c[1].node or v.rootNode
end

-- Treffer des Strahls von oben: die hoechste Stelle, die zu diesem Fahrzeug gehoert
function U.treffer(_, hit, x, y, z)
    local s = U.strahl
    if s == nil then return false end
    local wem = g_currentMission.getNodeObject ~= nil and g_currentMission:getNodeObject(hit)
        or (g_currentMission.nodeToObject or {})[hit]
    if wem == s.fahrzeug and (s.y == nil or y > s.y) then s.y = y end
    return true
end

-- Stelle auf der Haube im Raum des Fahrzeugs: vorn, auf dem Blech. Liefert x, y, z, Massstab
function U.hauben(v, node)
    local s = v.size or {}
    local breite, laenge, hoehe = s.width or 2.5, s.length or 4.5, s.height or 2.6
    local x, z = s.widthOffset or 0, (s.lengthOffset or 0) + laenge * 0.28
    local boden = s.heightOffset or 0
    local y = boden + hoehe * 0.6
    local massstab = math.max(0.8, math.min(1.35, breite / 2.6))
    if raycastAll ~= nil and localToWorld ~= nil and worldToLocal ~= nil then
        local ok, err = pcall(function()
            local wx, wy, wz = localToWorld(node, x, boden + hoehe + 1.5, z)
            U.strahl = { fahrzeug = v }
            raycastAll(wx, wy, wz, 0, -1, 0, hoehe + 2, "treffer", U, CollisionFlag ~= nil and CollisionFlag.VEHICLE or nil)
            if U.strahl.y ~= nil then
                local _, ly = worldToLocal(node, wx, U.strahl.y, wz)
                y = ly + 0.01
            end
        end)
        U.strahl = nil
        if not ok then warne("haube", err) end
    end
    return x, y, z, massstab
end

function U.geladen(_, geladen, grund, oid)
    local k = U.knoten[oid]
    local v = NetworkUtil.getObject(oid)
    if geladen == nil or geladen == 0 then
        warne("modell", "Schleife laesst sich nicht laden: " .. tostring(grund))
        return
    end
    -- inzwischen getauft, verkauft oder abgebaut
    if k == nil or k.node ~= nil or v == nil or wurzel(v) == nil then
        delete(geladen)
        return
    end
    local ok, err = pcall(function()
        local ziel = wurzel(v)
        local x, y, z, m = U.hauben(v, ziel)
        link(ziel, geladen)
        setTranslation(geladen, x, y, z)
        setScale(geladen, m, m, m)
    end)
    if not ok then
        warne("anhaengen", err)
        delete(geladen)
        return
    end
    k.node = geladen
end

local function weg(oid)
    local k = U.knoten[oid]
    if k == nil then return end
    U.knoten[oid] = nil
    pcall(function()
        if gibts(k.node) then delete(k.node) end
        if k.anfrage ~= nil and g_i3DManager ~= nil then g_i3DManager:releaseSharedI3DFile(k.anfrage) end
    end)
end

function U.schleifen(liste)
    local soll = {}
    for _, m in ipairs(liste) do
        if m.schleife and m.taufe == nil and m.oids[1] ~= nil then soll[m.oids[1]] = true end
    end
    local alle = {}
    for oid in pairs(U.knoten) do alle[#alle + 1] = oid end
    for _, oid in ipairs(alle) do
        local k = U.knoten[oid]
        -- auch neu aufgebaut (Werkstatt): der Knoten ging mit dem alten Fahrzeug
        if not soll[oid] or NetworkUtil.getObject(oid) == nil or (k.node ~= nil and not gibts(k.node)) then weg(oid) end
    end
    if g_i3DManager == nil then return end
    for oid in pairs(soll) do
        local v = NetworkUtil.getObject(oid)
        if U.knoten[oid] == nil and v ~= nil and wurzel(v) ~= nil then
            local k = {}
            U.knoten[oid] = k
            local ok, res = pcall(g_i3DManager.loadSharedI3DFileAsync, g_i3DManager, HW.dir .. U.DATEI, false, false,
                U.geladen, U, oid)
            if ok then k.anfrage = res else warne("laden", res) end
        end
    end
end

-- ------------------------------------------------------------------ Spieler-PC: Einsteigen

local function meinFahrzeug()
    local p = g_localPlayer
    if p == nil or p.getCurrentVehicle == nil then return nil end
    return p:getCurrentVehicle()
end

-- gehoert eine der Maschinen zu dem, was der Spieler gerade faehrt (auch angehaengt)?
function U.passend(v, liste)
    local dabei = { [v] = true }
    local zug = v.rootVehicle or v
    dabei[zug] = true
    for _, c in ipairs(zug.childVehicles or {}) do dabei[c] = true end
    local treffer = nil
    for _, m in ipairs(liste) do
        for _, oid in ipairs(m.oids) do
            local o = NetworkUtil.getObject(oid)
            if o ~= nil and dabei[o] then
                -- ohne Namen geht vor: dort wartet noch die Frage
                if treffer == nil or (treffer.taufe ~= nil and m.taufe == nil and m.schleife) then treffer = m end
            end
        end
    end
    return treffer
end

function U.eingestiegen(v, liste)
    local m = U.passend(v, liste)
    if m == nil then return end
    if m.taufe == nil then
        if m.schleife and not U.gefragt[m.i] then
            U.frage = { i = m.i, name = m.name, ab = U.zeit + U.FRAGE_NACH_MS }
        end
        return
    end
    local zuletzt = U.genannt[m.i]
    if zuletzt ~= nil and U.zeit - zuletzt < U.NENN_PAUSE_MS then return end
    U.genannt[m.i] = U.zeit
    U.nr = (U.nr or 0) % U.NENNEN + 1
    local text = HW.menu.cell({ key = "hw_jp_fest_ein_" .. U.nr, m.taufe })
    pcall(function() g_currentMission:addIngameNotification(FSBaseMission.INGAME_NOTIFICATION_INFO, text) end)
end

function U.fensterOffen()
    return g_gui ~= nil and g_gui.getIsGuiVisible ~= nil and g_gui:getIsGuiVisible() == true
end

function U.fragen()
    local f = U.frage
    if f == nil or U.zeit < f.ab or U.fensterOffen() or TextInputDialog == nil or TextInputDialog.show == nil then return end
    U.frage = nil
    -- inzwischen ausgestiegen: beim naechsten Mal
    if meinFahrzeug() == nil then return end
    U.gefragt[f.i] = true
    local frage = HW.menu.cell({ key = "hw_jp_fest_frage", tostring(f.name) })
    local ok, err = pcall(TextInputDialog.show, function(text, bestaetigt)
        if bestaetigt and tostring(text or "") ~= "" then HW.net.sendAction("jahr", "taufen", { f.i, tostring(text) }) end
    end, nil, "", frage, frage, JP.WERTE.nameMax, HW.menu.text("hw_jp_fest_taufen"))
    if not ok then warne("frage", err) end
end

-- ------------------------------------------------------------------ Takt und Abbau

function U.eigenerHof()
    if HW.net ~= nil and HW.net.ownFarmId ~= nil then return HW.net.ownFarmId() end
    return g_currentMission.getFarmId ~= nil and g_currentMission:getFarmId() or nil
end

function U.tick(dt)
    U.zeit, U.uhr, U.takt = U.zeit + dt, U.uhr + dt, U.takt + dt
    if U.takt < 250 then return end
    U.takt = 0
    local farmId = U.eigenerHof()
    local echt = farmId ~= nil and HW.vehicles.isRealFarm(farmId) and HW.settings.isOn("J1") and HW.isModuleOn("jahr")
    if U.liste == nil or U.uhr >= 1000 or U.hof ~= farmId then
        U.uhr, U.hof = 0, farmId
        local data = echt and JP.daten(farmId) or nil
        U.liste = data ~= nil and data.fest ~= nil and data.fest.m or {}
        U.schleifen(U.liste)
    end
    local v = meinFahrzeug()
    if v ~= U.sitzt then
        U.sitzt, U.frage = v, nil
        if v ~= nil then U.eingestiegen(v, U.liste) end
    end
    U.fragen()
end

function U.update(dt)
    if not JP.gestartet or g_dedicatedServer ~= nil or g_currentMission == nil then return end
    local ok, err = pcall(U.tick, dt)
    if not ok then warne("takt", err) end
end

function U.abbau()
    local alle = {}
    for oid in pairs(U.knoten) do alle[#alle + 1] = oid end
    for _, oid in ipairs(alle) do weg(oid) end
    U.liste, U.sitzt, U.frage = nil, nil, nil
    U.gefragt, U.genannt = {}, {}
end

local abbauVorher = JP.abbau
function JP.abbau()
    U.abbau()
    return abbauVorher()
end

addModEventListener({
    update = function(_, dt) U.update(dt) end,
    deleteMap = function() U.abbau() end,
})
