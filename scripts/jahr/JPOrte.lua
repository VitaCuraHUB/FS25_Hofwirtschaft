-- FS25_Hofwirtschaft - Jahresprogramm: die Orte und Leute auf der gemessenen Karte (Daten und kleine Rechnung).
-- Gemessen in Metern (x, y, z), Drehung in Grad. Auf jeder anderen Karte gibt es keine Orte: dann liefern
-- JP.ort, JP.standplatz und JP.punkt nichts, und alles laeuft wie ohne diese Datei. Server und Spieler-PC.
-- Nur ASCII. Alle 18 Standplaetze im Spiel mit einer Figur angesehen (02.01.2027): frei, sichtbar, Blick nach vorn offen,
-- und vom Abladeplatz aus zu Fuss erreichbar (Pruefbefehl 990).

local JP = HW.jahr or {}
HW.jahr = JP

JP.KARTE = "MapUS"
JP.ABLADE_M, JP.STAND_M = 15, 7      -- Vorgabe, solange ein Ort keine eigene Stelle hat: Meter vor dem Gebaeude

local function o(x, y, z, ry, ablade, stand, schau) return { x = x, y = y, z = z, ry = ry, ablade = ablade, stand = stand, schau = schau } end

-- je Ort: Gebaeude (x, y, z, ry), dann gemessen ablade = { x, z }, stand = { x, z, ry } und schau = ebener Platz fuer eine Maschine
JP.ORTE = {
    baeckerei = o(-730.0, 62.8, -155.0, 70,
        { x = -712.0, z = -162.0 }, { x = -726.0, z = -161.0, ry = 94 }),
    viehhaendler = o(-165.3, 48.0, 12.0, 70,
        { x = -140.0, z = -14.0 }, { x = -147.5, z = -7.0, ry = 133 }),
    museum = o(840.0, 50.0, 415.0, 15,
        { x = 862.0, z = 412.0 }, { x = 856.0, z = 409.5, ry = 315 }),
    bagger = o(-992.0, 37.2, 344.0, -22,
        { x = -950.0, z = 330.0 }, { x = -955.0, z = 331.0, ry = 90 }),
    spielschiff = o(-951.0, 70.0, 791.0, 75,
        { x = -951.0, z = 803.0 }, { x = -969.48, z = 783.35, ry = 43 }),
    spielhalle = o(-994.5, 70.0, 767.0, 45,
        { x = -994.5, z = 779.0 }, { x = -993.72, z = 770.92, ry = 354 }),
    bauernmarkt = o(417.0, 71.0, -675.0, 0,
        { x = 431.0, z = -675.0 }, { x = 420.7, z = -673.47, ry = 98 }),
    saegewerk = o(286.2, 42.0, 513.4, -45,
        { x = 277.0, z = 522.0 }, { x = 284.5, z = 510.6, ry = 0 }),
    wagner = o(-271.0, 60.0, -735.1, 0,
        { x = -266.0, z = -769.0 }, { x = -265.0, z = -757.0, ry = 165 }, { x = -267.8, z = -754.5, ry = 196 }),    -- der Werkstatthof hinter dem Haus
    depot = o(87.0, 53.0, -43.0, 0,
        { x = 80.0, z = -16.0 }, { x = 101.0, z = -18.6, ry = 277 }),
    bahnhof = o(168.5, 52.2, 43.1, -85,
        { x = 192.0, z = 45.0 }, { x = 180.0, z = 46.0, ry = 95 }),
    schule = o(-1045.2, 63.5, -169.7, 90,
        { x = -1037.0, z = -138.0 }, { x = -1041.0, z = -141.0, ry = 20 }),
    feuerwache = o(-663.0, 70.0, -405.2, 20,
        { x = -663.0, z = -391.0 }, { x = -661.0, z = -395.0, ry = 333 }),
    wasserturm = o(-796.0, 73.6, -524.5, 0,
        { x = -780.0, z = -512.0 }, { x = -794.47, z = -528.2, ry = 42 }),
    reiterhof = o(-868.5, 49.2, 28.8, 25,
        { x = -863.0, z = 41.7 }, { x = -865.67, z = 31.63, ry = 15 }),
    muehle = o(128.2, 53.1, 54.0, 5,
        { x = 118.0, z = 47.0 }, { x = 124.28, z = 54.78, ry = 219 }),
    spinnerei = o(949.0, 76.4, -662.0, 20,
        { x = 929.0, z = -681.0 }, { x = 935.0, z = -673.5, ry = 135 }),
    fahrzeughaendler = o(-22.5, 49.0, -153.0, -90,
        { x = -22.5, z = -141.0 }, { x = -16.96, z = -150.7, ry = 330 }),
}

local function p(ort, wer) return { ort = ort, name = "hw_jp_wer_" .. wer } end

-- "feld" ist kein fester Ort: die Mitte der groessten Flaeche des Nachbarn
JP.LEUTE = {
    werkstatt = p("wagner", "werkstatt"),
    zuchtwartin = p("viehhaendler", "zuchtwartin"),
    foerster = p("saegewerk", "foerster"),
    brandt = p("depot", "brandt"),
    feuerwehr = p("feuerwache", "feuerwehr"),
    lehrerin = p("schule", "lehrerin"),
    gemeinde = p("museum", "gemeinde"),
    nachbar = p("feld", "nachbar"),
    lueders = p("bagger", "lueders"),
    zwillinge = p("spielhalle", "zwillinge"),
}

function JP.karteStimmt()
    local info = g_currentMission ~= nil and g_currentMission.missionInfo or nil
    return info ~= nil and info.mapId == JP.KARTE
end

-- Die Orte heissen so, wie ihr Gebaeude auf der Karte heisst (jede Sprache, auch wenn eine Mod es umbenennt).
-- Die Texte hw_jp_ort_* sind nur der Ersatz, und fuer Orte ohne Gebaeude mit Namen (Schule, Bahnhof ...).
JP.ORT_XML = { baeckerei = "bakeryUS.xml", viehhaendler = "animalTrader.xml", museum = "grainElevatorMuseum.xml",
    bagger = "dredgingBoat.xml", spielschiff = "playgroundMakerShip.xml", spielhalle = "playgroundMakerHall.xml",
    bauernmarkt = "farmersMarketUS.xml", saegewerk = "sawmillUS.xml", wagner = "wagonBuilder.xml",
    depot = "warehouseLogisticUS.xml", muehle = "grainFlourMillUS.xml", spinnerei = "spinneryUS.xml",
    fahrzeughaendler = "sellingStationVehicles.xml" }
JP.ORT_NAH_M = 60

-- traegt die Namen in die Texte der Mod ein; liefert, wie viele es waren
function JP.ortsNamen()
    if not JP.karteStimmt() or g_i18n == nil or type(g_i18n.texts) ~= "table" then return 0 end
    local system, zahl = g_currentMission.placeableSystem, 0
    for _, q in pairs(system ~= nil and system.placeables or {}) do
        local datei = string.match(tostring(q.configFileName or ""), "([^/\\]+)$")
        for ort, xml in pairs(JP.ORT_XML) do
            if datei == xml and q.rootNode ~= nil then
                pcall(function()
                    local x, _, z = getWorldTranslation(q.rootNode)
                    local e, name = JP.ORTE[ort], q:getName()
                    if (x - e.x) ^ 2 + (z - e.z) ^ 2 <= JP.ORT_NAH_M ^ 2 and type(name) == "string" and name ~= "" and #name <= 60 then
                        g_i18n.texts["hw_jp_ort_" .. ort] = name
                        zahl = zahl + 1
                    end
                end)
            end
        end
    end
    return zahl
end

-- beim Spieler-PC: nach dem Start nachsehen, bis Gebaeude da sind (hoechstens eine Minute lang)
local such = { rest = 60000, ms = 0 }
function JP.ortsNamenTakt(dt)
    if such.rest <= 0 or g_currentMission == nil or g_currentMission.isMissionStarted == false or g_localPlayer == nil then return end
    such.ms = such.ms - dt
    if such.ms > 0 then return end
    such.ms, such.rest = 3000, such.rest - 3000
    if JP.ortsNamen() > 0 then such.rest = 0 end
end
function JP.ortsNamenNeu() such.rest, such.ms = 60000, 0 end

function JP.hoehe(x, z, sonst)
    local y = nil
    if getTerrainHeightAtWorldPos ~= nil and g_terrainNode ~= nil then
        pcall(function() y = getTerrainHeightAtWorldPos(g_terrainNode, x, 0, z) end)
    end
    return y or sonst or 0
end

-- art "ablade" (dorthin faehrt Ware) oder "stand" (dort steht die Person): x, y, z, ry (Grad) oder nil
function JP.punkt(ortName, art)
    local e = JP.ORTE[ortName]
    if e == nil or not JP.karteStimmt() then return nil end
    local eigen = e[art]
    local x, z, ry = nil, nil, e.ry
    if eigen ~= nil then
        x, z, ry = eigen.x, eigen.z, eigen.ry or e.ry
    else
        local m = art == "ablade" and JP.ABLADE_M or JP.STAND_M
        x, z = e.x + math.sin(math.rad(e.ry)) * m, e.z + math.cos(math.rad(e.ry)) * m
    end
    return x, JP.hoehe(x, z, e.y), z, ry
end

local function npcName(land)
    local npc = land.getNPC ~= nil and land:getNPC() or nil
    if npc == nil and land.npcIndex ~= nil and g_npcManager ~= nil and g_npcManager.getNPCByIndex ~= nil then
        npc = g_npcManager:getNPCByIndex(land.npcIndex)
    end
    return npc ~= nil and (npc.title or npc.name) or nil
end

-- Mitte der groessten Flaeche, die dem Nachbarn gehoert (name = nil: irgendeines Nachbarn)
function JP.nachbarFeld(name)
    local bx, bz, groesse = nil, nil, 0
    pcall(function()
        for _, f in pairs((g_fieldManager or {}).fields or {}) do
            local land = f.farmland
            if land ~= nil and (tonumber(f.areaHa) or 0) > groesse
                and g_farmlandManager:getFarmlandOwner(land.id) == 0 and (name == nil or npcName(land) == name) then
                local x, z = f.posX, f.posZ
                if f.getCenterOfFieldWorldPosition ~= nil then x, z = f:getCenterOfFieldWorldPosition() end
                if x ~= nil and z ~= nil then bx, bz, groesse = x, z, tonumber(f.areaHa) end
            end
        end
    end)
    return bx, bz
end

-- ein Ort im Stationsformat des Dorfbretts, fuer Teile mit art = "ort"
function JP.ortStation(ortName)
    local x, _, z = JP.punkt(ortName, "ablade")
    if x == nil then return nil end
    return { id = "jp:" .. ortName, name = "hw_jp_ort_" .. ortName, x = x, z = z }
end

-- nachbarName nur fuer wer == "nachbar"
function JP.ort(wer, nachbarName)
    local l = JP.LEUTE[wer]
    if l == nil or not JP.karteStimmt() then return nil end
    if l.ort ~= "feld" then return JP.ortStation(l.ort) end
    local x, z = JP.nachbarFeld(nachbarName)
    if x == nil and nachbarName ~= nil then x, z = JP.nachbarFeld(nil) end
    if x == nil then return nil end
    return { id = "jp:feld", name = "hw_jp_ort_feld", x = x, z = z }
end

-- wo die Person "steht" (Besuch, Spur): x, y, z, ry (Grad) oder nil
function JP.standplatz(wer, nachbarName)
    local l = JP.LEUTE[wer]
    if l == nil or not JP.karteStimmt() then return nil end
    if l.ort ~= "feld" then return JP.punkt(l.ort, "stand") end
    local s = JP.ort(wer, nachbarName)
    if s == nil then return nil end
    return s.x, JP.hoehe(s.x, s.z), s.z, 0
end
