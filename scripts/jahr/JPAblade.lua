-- FS25_Hofwirtschaft - Abladestellen sichtbar machen (nur Spieler-PC): solange etwas an einen Ort gebracht werden
-- soll, steht dort das Abladesymbol des Spiels, auf der Karte ein eigenes Symbol und in der Naehe eine Zeile im
-- Hilfefeld. Quelle ist nur, was der PC ohnehin kennt (Dorfbrett-Zettel und die Sicht der Vorhaben). Nur ASCII.

local JP = HW.jahr or {}
HW.jahr = JP

JP.ablade = {}
local A = JP.ablade

A.SAMMEL_MS = 1000      -- so oft wird nachgesehen, was offen ist
A.NAH_MS = 250          -- so oft wird die Entfernung neu gerechnet
A.NAH_M = 60
A.HALT_M = 15           -- so nah kommt die zweite Zeile dazu: anhalten und sitzen bleiben
A.I3D = "data/shared/assets/marker/markerIconUnload.i3d"

A.stellen, A.liste, A.marker = {}, {}, {}
A.uhr, A.nahUhr, A.zeile, A.zeile2 = A.SAMMEL_MS, 0, nil, nil

local function anzeige()
    return g_dedicatedServer == nil and g_client ~= nil and g_currentMission ~= nil
end

local function T(key, ...) return HW.menu.cell({ key = key, ... }) end

local function schluessel(x, z) return math.floor(x) .. ":" .. math.floor(z) end
A.schluessel = schluessel

-- der Ort und die Person, die an diesem Punkt abladen laesst
function A.ortBei(x, z)
    for name, o in pairs(JP.ORTE or {}) do
        local p = o.ablade
        if p ~= nil and (p.x - x) ^ 2 + (p.z - z) ^ 2 <= 25 then
            for wer, l in pairs(JP.LEUTE or {}) do
                if l.ort == name then return name, wer, l.name end
            end
            return name
        end
    end
    return nil
end

local function dazu(out, liste, x, z, was, rest, waren, empfaenger, wer, stelle)
    if x == nil or z == nil or rest <= 0 then return end
    local ort, person, personName = A.ortBei(x, z)
    wer = person or wer
    local k = schluessel(x, z)
    local s = out[k]
    if s == nil then
        local titel = ort ~= nil and T("hw_jp_ort_" .. ort) or stelle or "?"
        s = { key = k, x = x, z = z, wer = wer, titel = T("hw_brett_ab_titel", titel), dinge = {}, waren = {} }
        out[k] = s
        liste[#liste + 1] = s
    end
    local fuer = personName or empfaenger
    local ding
    if was == "stamm" then ding = rest > 1 and T("hw_brett_ab_staemme", math.ceil(rest)) or T("hw_brett_ab_stamm")
    elseif was == "ballen" then ding = T("hw_brett_ab_ballen", math.ceil(rest))
    elseif waren ~= nil and string.find(waren, " ", 1, true) == nil then
        ding = T("hw_brett_ab_ware", math.ceil(rest), "fillType_" .. waren)
    else ding = T("hw_brett_ab_waren", math.ceil(rest)) end
    s.waren[#s.waren + 1] = ding        -- ohne Empfaenger: die Hilfezeile ist schmal
    s.dinge[#s.dinge + 1] = fuer ~= nil and fuer ~= "" and T("hw_brett_ab_fuer", ding, fuer) or ding
end

local function alsText(waren)
    if type(waren) == "table" then return table.concat(waren, " ") end
    return waren
end

-- was der PC ueber die Zettel und die Vorhaben dieses Hofs weiss
function A.daten(farmId)
    local br, zettel, jahr = HW.brett, nil, nil
    if br ~= nil and br.daten ~= nil and HW.isModuleOn("brett") and HW.settings.isOn("Z1") then zettel = br.daten(farmId) end
    if JP.gestartet and JP.daten ~= nil and HW.isModuleOn("jahr") and HW.settings.isOn("J1") then jahr = JP.daten(farmId) end
    return zettel, jahr
end

-- alles, was dieser Hof gerade irgendwo abliefern soll: Schluessel -> Stelle, dazu als Liste
function A.sammle(farmId, data, jahr)
    local out, liste = {}, {}
    local br = HW.brett
    if data == nil and jahr == nil then data, jahr = A.daten(farmId) end
    for _, z in ipairs(data ~= nil and data.zettel or {}) do
        if z.an and not z.fertig and not z.gescheitert then
            for _, t in ipairs(z.teile) do
                if t.art == "ort" then
                    dazu(out, liste, t.x, t.z, t.was, t.ziel - (t.stand or 0), alsText(t.waren), br.wer(z),
                        z.person or z.wer, br.stellenName(t))
                end
            end
        end
    end
    for _, slot in ipairs(jahr ~= nil and JP.SLOTS or {}) do
        local s = jahr[slot]
        for _, w in ipairs(s ~= nil and s.wege or {}) do
            for _, t in ipairs(w.ab or {}) do
                dazu(out, liste, t.x, t.z, t.was, t.ziel - (t.stand or 0), t.waren, nil, s.wer,
                    br ~= nil and br.stellenName ~= nil and br.stellenName(t) or t.sname)
            end
        end
    end
    for _, s in ipairs(liste) do s.ding, s.kurz = table.concat(s.dinge, ", "), table.concat(s.waren, ", ") end
    return out, liste
end

-- ------------------------------------------------------------------ Das Abladesymbol in der Welt

local function markerWeg(e)
    e.weg = true
    if e.node ~= nil then
        pcall(function() g_currentMission:removeTriggerMarker(e.node) end)
        pcall(delete, e.node)
        e.node = nil
    end
    if e.anfrage ~= nil then
        pcall(function() g_i3DManager:releaseSharedI3DFile(e.anfrage) end)
        e.anfrage = nil
    end
end

function A.geladen(_, node, grund, e)
    if node == nil or node == 0 then return end
    local ok, err = pcall(function()
        if e.weg then delete(node) return end
        local m = getChildAt(node, 0)
        link(getRootNode(), m)
        local y = 0
        if g_terrainNode ~= nil and getTerrainHeightAtWorldPos ~= nil then
            y = getTerrainHeightAtWorldPos(g_terrainNode, e.x, 0, e.z)
        end
        setWorldTranslation(m, e.x, y, e.z)
        delete(node)
        if addToPhysics ~= nil then addToPhysics(m) end
        g_currentMission:addTriggerMarker(m)
        e.node = m
    end)
    if not ok then HW.warnOnce("jahr:ablade", "Abladesymbol: " .. tostring(err)) end
end

local function moeglich()
    return g_i3DManager ~= nil and g_i3DManager.loadSharedI3DFileAsync ~= nil and g_currentMission.addTriggerMarker ~= nil
end

local function markerSetzen(stellen)
    for k, e in pairs(A.marker) do
        if stellen[k] == nil then
            A.marker[k] = nil
            markerWeg(e)
        end
    end
    if not moeglich() then return end
    for k, s in pairs(stellen) do
        if A.marker[k] == nil then
            local e = { x = s.x, z = s.z }
            A.marker[k] = e
            e.anfrage = g_i3DManager:loadSharedI3DFileAsync(A.I3D, false, false, A.geladen, A, e)
        end
    end
end

function A.weg()
    for _, e in pairs(A.marker) do markerWeg(e) end
    A.marker, A.stellen, A.liste, A.zeile, A.zeile2 = {}, {}, {}, nil, nil
    A.uhr, A.nahUhr = A.SAMMEL_MS, 0
    if JP.rueck ~= nil then JP.rueck.weg() end
    if JP.marke ~= nil and JP.marke.ablagen ~= nil then JP.marke.ablagen({}) end
end

-- ------------------------------------------------------------------ Takt

local function meinePosition()
    local pl = g_localPlayer
    if pl == nil then return nil end
    local v = pl.getCurrentVehicle ~= nil and pl:getCurrentVehicle() or nil
    if v ~= nil and v.rootNode ~= nil then
        local x, _, z = getWorldTranslation(v.rootNode)
        return x, z
    end
    if pl.getPosition == nil then return nil end
    local x, _, z = pl:getPosition()
    return x, z
end

-- die Zeile zur naechsten offenen Stelle im Umkreis, sonst nichts
local function nahe()
    A.zeile, A.zeile2 = nil, nil
    if A.liste[1] == nil then return end
    local x, z = meinePosition()
    if x == nil then return end
    local beste, weit = nil, A.NAH_M * A.NAH_M
    for _, s in ipairs(A.liste) do
        local d = (s.x - x) ^ 2 + (s.z - z) ^ 2
        if d < weit then beste, weit = s, d end
    end
    if beste == nil then return end
    local d = math.sqrt(weit)
    A.zeile = T("hw_brett_ab_zeile", math.floor(d + 0.5), beste.kurz)
    if d <= A.HALT_M then A.zeile2 = T("hw_brett_ab_halt") end
end

local function sammeln()
    local farmId = JP.spur ~= nil and JP.spur.meinHof ~= nil and JP.spur.meinHof() or g_currentMission:getFarmId()
    if farmId == nil or not HW.vehicles.isRealFarm(farmId) or HW.state() ~= "normal" then
        A.stellen, A.liste = {}, {}
        if JP.rueck ~= nil then JP.rueck.weg() end
    else
        local zettel, jahr = A.daten(farmId)
        A.stellen, A.liste = A.sammle(farmId, zettel, jahr)
        if JP.rueck ~= nil then
            local ok, err = pcall(JP.rueck.pruefe, farmId, zettel, jahr)
            if not ok then HW.warnOnce("jahr:rueck", "Rueckmeldung: " .. tostring(err)) end
        end
    end
    markerSetzen(A.stellen)
    if JP.marke ~= nil and JP.marke.ablagen ~= nil then JP.marke.ablagen(A.liste) end
end

function A.update(dt)
    if not anzeige() then return end
    A.uhr, A.nahUhr = A.uhr + dt, A.nahUhr + dt
    if A.uhr >= A.SAMMEL_MS then
        A.uhr, A.nahUhr = 0, A.NAH_MS
        local ok, err = pcall(sammeln)
        if not ok then HW.warnOnce("jahr:ablade", "Abladestellen: " .. tostring(err)) end
    end
    if A.nahUhr >= A.NAH_MS then
        A.nahUhr = 0
        local ok, err = pcall(nahe)
        if not ok then HW.warnOnce("jahr:ablade", "Abladestellen: " .. tostring(err)) end
    end
    if A.zeile ~= nil and g_currentMission.addExtraPrintText ~= nil then
        g_currentMission:addExtraPrintText(A.zeile)
        if A.zeile2 ~= nil then g_currentMission:addExtraPrintText(A.zeile2) end
    end
end

local abbauVorher = JP.abbau
function JP.abbau()
    A.weg()
    if abbauVorher ~= nil then abbauVorher() end
end

addModEventListener({
    update = function(_, dt) A.update(dt) end,
    deleteMap = function() A.weg() end,
})
