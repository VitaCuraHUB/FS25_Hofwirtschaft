-- FS25_Hofwirtschaft - Jahresprogramm: "Auf der Karte zeigen".
-- Nie ein eigenes Kartensymbol (ein Symbol ohne Bezug laesst das Spiel die ganze Karte nicht mehr zeichnen): das
-- Ziel wird auf das vorhandene Symbol des Gebaeudes gesetzt und die Karte dort geoeffnet. Hat das Gebaeude keins,
-- oeffnet sich nur die Karte an der Stelle. Nur auf Knopfdruck, nie von selbst (es wuerde das eigene Ziel des
-- Spielers ueberschreiben). Nur Spieler-PC. Nur ASCII. Im Spiel gesehen (02.01.2027): Karte ueber "Auf der Karte zeigen".

local JP = HW.jahr or {}
HW.jahr = JP

JP.marke = { ziel = nil }
local M = JP.marke

M.NAH_M = 35          -- so nah muss ein Gebaeude am Ort stehen, damit sein Symbol zaehlt
M.ZOOM = 3

local function sicher(was, fn, ...)
    local ok, a, b = pcall(fn, ...)
    if not ok then HW.log("jahr", "Karte " .. was .. ": " .. tostring(a)) return nil end
    return a, b
end

local function melde(key)
    if InfoDialog ~= nil and InfoDialog.show ~= nil then sicher("meldung", InfoDialog.show, HW.menu.text(key)) end
end

-- Ortsname aus JP.ORTE, oder eine Person aus JP.LEUTE (werkstatt, zuchtwartin, ...)
function M.ort(name)
    if name == nil then return nil end
    if name == "feld" or (JP.ORTE ~= nil and JP.ORTE[name] ~= nil) then return name end
    local l = JP.LEUTE ~= nil and JP.LEUTE[name] or nil
    return l ~= nil and l.ort or nil
end

local function abstand(x, z, o) return math.sqrt((x - o.x) ^ 2 + (z - o.z) ^ 2) end

-- das Symbol des Gebaeudes am Ort (Muster markPlace der Auftragsketten), sonst nil
function M.symbol(e)
    local system = g_currentMission ~= nil and g_currentMission.placeableSystem or nil
    local best, weit = nil, M.NAH_M
    for _, p in pairs(system ~= nil and system.placeables or {}) do
        local spec = p.spec_hotspots
        local hotspot = spec ~= nil and spec.mapHotspots ~= nil and spec.mapHotspots[1] or nil
        if hotspot ~= nil then
            local d = nil
            local x, z = sicher("symbol", hotspot.getWorldPosition, hotspot)
            if x ~= nil and z ~= nil then d = abstand(x, z, e) end
            if p.rootNode ~= nil and getWorldTranslation ~= nil then
                pcall(function()
                    local px, _, pz = getWorldTranslation(p.rootNode)
                    d = math.min(d or 1e9, abstand(px, pz, e))
                end)
            end
            if d ~= nil and d < weit then best, weit = hotspot, d end
        end
    end
    return best
end

local function oeffne(x, z)
    if g_gui == nil or g_inGameMenu == nil then return false end
    if g_gui.getIsDialogVisible ~= nil and g_gui:getIsDialogVisible() and g_gui.closeAllDialogs ~= nil then
        g_gui:closeAllDialogs()
    end
    if g_gui.currentGuiName ~= "InGameMenu" and g_gui.showGui ~= nil then g_gui:showGui("InGameMenu") end
    local page = g_inGameMenu.pageMapOverview
    g_inGameMenu:goToPage(page)
    page.ingameMap:zoom(0, M.ZOOM)
    page.ingameMap:setCenterToWorldPosition(x, z)
    return true
end

-- unser Ziel wieder wegnehmen (ein fremdes bleibt)
function M.weg()
    local ziel = M.ziel
    M.ziel = nil
    if ziel == nil or g_currentMission == nil or g_currentMission.setMapTargetHotspot == nil then return end
    if g_currentMission.currentMapTargetHotspot == ziel then sicher("weg", g_currentMission.setMapTargetHotspot, g_currentMission, nil) end
end

-- true, wenn die Karte aufgeht
function M.zeige(ortName)
    if g_dedicatedServer ~= nil or g_currentMission == nil then return false end
    local ort = M.ort(ortName)
    local x, z, ziel = nil, nil, nil
    if ort ~= nil and JP.karteStimmt ~= nil and JP.karteStimmt() then
        if ort == "feld" then
            if JP.nachbarFeld ~= nil then x, z = JP.nachbarFeld(nil) end
        else
            local e = JP.ORTE[ort]
            x, z = e.x, e.z
            ziel = sicher("suche", M.symbol, e)
        end
    end
    if x == nil then
        melde("hw_jm_kein")
        return false
    end
    M.weg()
    if ziel ~= nil and g_currentMission.setMapTargetHotspot ~= nil then
        local hx, hz = sicher("stelle", ziel.getWorldPosition, ziel)
        if hx ~= nil then x, z = hx, hz end
        sicher("ziel", g_currentMission.setMapTargetHotspot, g_currentMission, ziel)
        M.ziel = ziel
    end
    local ok = sicher("oeffnen", oeffne, x, z)
    return ok == true
end

local abbauVorher = JP.abbau
function JP.abbau()
    M.ziel = nil
    if abbauVorher ~= nil then abbauVorher() end
end
