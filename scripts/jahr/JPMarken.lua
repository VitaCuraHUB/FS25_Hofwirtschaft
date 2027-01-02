-- FS25_Hofwirtschaft - Jahresprogramm: die Leute auf der Karte und "Auf der Karte zeigen".
-- Jede Person, die gerade da ist, hat ein eigenes Kartensymbol (NPCHotspot des Spiels, mit Portraet und Namen);
-- "Besuchen" auf der Karte stellt den Spieler vor sie. NPCHotspot kommt ohne Gebaeude aus (ein PlaceableHotspot
-- ohne Gebaeude liesse die Karte nicht mehr zeichnen). Das Ziel wird auf dieses Symbol gesetzt, ohne Symbol auf
-- das des Gebaeudes, sonst oeffnet sich nur die Karte an der Stelle. Das Ziel nur auf Knopfdruck, nie von selbst
-- (es wuerde das eigene Ziel des Spielers ueberschreiben). Nur Spieler-PC. Nur ASCII.
-- Im Spiel gesehen: Personen-Symbol mit Portraet, "Besuchen" und der Blick zur Person.
-- Dazu die Abladestellen als eigene Symbole (Liste von JPAblade.lua) und g_currentMission.hofSymbol fuer andere Mods.

local JP = HW.jahr or {}
HW.jahr = JP

JP.marke = { ziel = nil }
local M = JP.marke

M.NAH_M = 35          -- so nah muss ein Gebaeude am Ort stehen, damit sein Symbol zaehlt
M.ZOOM = 3
M.VOR_M = 2.2         -- so weit vor der Person landet "Besuchen"
M.SYMBOL_M = 45       -- Umkreis fuer g_currentMission.hofSymbol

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

-- ------------------------------------------------------------------ die Leute als Kartensymbole

M.symbole = {}        -- wer -> { hotspot, npc, p }
M.stellen = {}        -- "x:z" -> { hotspot, npc, p }: Abladestellen

local function moeglich()
    return not M.aus and g_dedicatedServer == nil and g_client ~= nil and g_currentMission ~= nil
        and g_currentMission.addMapHotspot ~= nil and NPCHotspot ~= nil
end

local function nimmWeg(e)
    local h = e.hotspot
    if M.ziel == h then M.ziel = nil end
    pcall(function()
        if g_currentMission.currentMapTargetHotspot == h then g_currentMission:setMapTargetHotspot(nil) end
        g_currentMission:removeMapHotspot(h)
    end)
    pcall(function() h:delete() end)
end

function M.leuteWeg()
    local alle = M.symbole
    M.symbole = {}
    if g_currentMission == nil then return end
    for _, e in pairs(alle) do nimmWeg(e) end
end

function M.stellenWeg()
    local alle = M.stellen
    M.stellen = {}
    if g_currentMission == nil then return end
    for _, e in pairs(alle) do nimmWeg(e) end
end

local function allesWeg()
    M.leuteWeg()
    M.stellenWeg()
    if g_currentMission ~= nil and g_currentMission.hofSymbol == M.hofSymbol then g_currentMission.hofSymbol = nil end
end

-- fuer andere Mods: das naechste eigene Symbol (Person oder Abladestelle) nahe x, z, sonst nil
function M.hofSymbol(x, z)
    if type(x) ~= "number" or type(z) ~= "number" then return nil end
    local best, weit = nil, M.SYMBOL_M * M.SYMBOL_M
    for _, liste in ipairs({ M.symbole, M.stellen }) do
        for _, e in pairs(liste) do
            local d = (e.x - x) ^ 2 + (e.z - z) ^ 2
            if d <= weit then best, weit = e.hotspot, d end
        end
    end
    return best
end

-- ein Fehler schaltet nur die Symbole ab
local function kaputt(err)
    M.aus = true
    HW.log("jahr", "Kartensymbole aus: " .. tostring(err))
    allesWeg()
end

-- Karte und Minikarte fragen jedes Bild: alles einmal ausrechnen, danach nur noch zurueckgeben.
-- "Besuchen": x, z ist der Landeplatz vor der Person, die Drehung zeigt zu ihr
local function rechne(e)
    local p = e.p
    local r = math.rad(p.ry or 0)
    e.tx, e.tz = p.x + math.sin(r) * M.VOR_M, p.z + math.cos(r) * M.VOR_M
    e.ty = JP.hoehe ~= nil and JP.hoehe(e.tx, e.tz, p.y or 0) or p.y or 0
    e.yaw = math.atan2(p.x - e.tx, p.z - e.tz)
    e.titel = e.stelle and p.titel or p.name
    local bild = p.wer
    if e.stelle and (JP.LEUTE == nil or JP.LEUTE[bild or ""] == nil) then bild = "gemeinde" end
    e.bild = JP.bild("leute_" .. tostring(bild))
end

-- das "NPC" fuer das Symbol ist eine Attrappe: jede Frage, die sie nicht kennt, beantwortet sie harmlos
local function attrappe(e)
    local npc = {
        getTitle = function() return e.titel end,
        getImageFilename = function() return e.bild end,
        getTeleportWorldPosition = function() return e.tx, e.ty, e.tz end,
        getTeleportWorldRotation = function() return e.yaw, e.yaw, e.yaw end,
        getBeVisited = function() return true end,
    }
    local function nichts() return nil end
    return setmetatable(npc, { __index = function() return nichts end })
end

-- eine Liste Symbole abgleichen: fehlende anlegen, verschobene nachziehen, ueberzaehlige wegnehmen
local function gleicheAb(alle, liste, schluessel, stelle)
    local da = {}
    for _, p in ipairs(liste or {}) do
        local k = p[schluessel]
        da[k] = true
        local e = alle[k]
        if e == nil then
            e = { p = p, stelle = stelle }
            rechne(e)
            e.npc = attrappe(e)
            e.hotspot = NPCHotspot.new(e.npc)
            e.hotspot:setWorldPosition(p.x, p.z)
            g_currentMission:addMapHotspot(e.hotspot)
            e.x, e.z = p.x, p.z
            alle[k] = e
        else
            local bewegt = e.x ~= p.x or e.z ~= p.z
            local alt = e.p
            e.p = p
            if bewegt or alt.ry ~= p.ry or alt.name ~= p.name or alt.titel ~= p.titel or alt.wer ~= p.wer then rechne(e) end
            if bewegt then
                e.x, e.z = p.x, p.z
                e.hotspot:setWorldPosition(p.x, p.z)
            end
        end
    end
    for k, e in pairs(alle) do
        if not da[k] then
            alle[k] = nil
            nimmWeg(e)
        end
    end
end

local function abgleich(alle, liste, schluessel, stelle)
    if not moeglich() then return end
    local ok, err = pcall(function()
        gleicheAb(alle, liste, schluessel, stelle)
        g_currentMission.hofSymbol = M.hofSymbol
    end)
    if not ok then kaputt(err) end
end

-- liste = { { wer, name, x, y, z, ry }, ... }: wer laut Stand gerade da ist, auch weit weg und ungeladen
function M.leute(liste) abgleich(M.symbole, liste, "wer", false) end

-- liste = { { key, x, z, wer, titel }, ... }
function M.ablagen(liste)
    if liste == nil or (liste[1] == nil and next(M.stellen) == nil) then return end
    abgleich(M.stellen, liste, "key", true)
end

-- das Symbol zu einer Person oder zu dem Ort, an dem sie steht
local function personSymbol(name)
    if M.symbole[name] ~= nil then return M.symbole[name] end
    for wer, e in pairs(M.symbole) do
        local l = JP.LEUTE ~= nil and JP.LEUTE[wer] or nil
        if l ~= nil and l.ort == name then return e end
    end
    return nil
end

-- unser Ziel wieder wegnehmen (ein fremdes bleibt)
function M.weg()
    local ziel = M.ziel
    M.ziel = nil
    if ziel == nil or g_currentMission == nil or g_currentMission.setMapTargetHotspot == nil then return end
    if g_currentMission.currentMapTargetHotspot == ziel then sicher("weg", g_currentMission.setMapTargetHotspot, g_currentMission, nil) end
end

local function aufKarte(x, z, ziel)
    M.weg()
    if ziel ~= nil and g_currentMission.setMapTargetHotspot ~= nil then
        local hx, hz = sicher("stelle", ziel.getWorldPosition, ziel)
        if hx ~= nil then x, z = hx, hz end
        sicher("ziel", g_currentMission.setMapTargetHotspot, g_currentMission, ziel)
        M.ziel = ziel
    end
    return sicher("oeffnen", oeffne, x, z) == true
end

-- zur Abladestelle bei x, z (mit eigenem Symbol, falls es steht)
function M.zeigeStelle(x, z)
    if g_dedicatedServer ~= nil or g_currentMission == nil or x == nil or z == nil then return false end
    local ziel = nil
    for _, e in pairs(M.stellen) do
        if math.abs(e.x - x) < 1.5 and math.abs(e.z - z) < 1.5 then ziel = e.hotspot end
    end
    return aufKarte(x, z, ziel)
end

-- true, wenn die Karte aufgeht
function M.zeige(name)
    if g_dedicatedServer ~= nil or g_currentMission == nil then return false end
    local ort = M.ort(name)
    local x, z, ziel = nil, nil, nil
    if ort ~= nil and JP.karteStimmt ~= nil and JP.karteStimmt() then
        local e = personSymbol(name)
        if e ~= nil then
            x, z, ziel = e.p.x, e.p.z, e.hotspot
        elseif ort == "feld" then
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
    return aufKarte(x, z, ziel)
end

local abbauVorher = JP.abbau
function JP.abbau()
    allesWeg()
    M.ziel, M.aus = nil, nil
    if abbauVorher ~= nil then abbauVorher() end
end

addModEventListener({
    deleteMap = function()
        allesWeg()
        M.ziel, M.aus = nil, nil
    end,
})
