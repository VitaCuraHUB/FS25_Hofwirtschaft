-- FS25_Hofwirtschaft - Jahresprogramm: die Dorfbewohner als Figuren.
-- Reine Anzeige auf jedem Spieler-PC (Modelle des Spiels, nichts geht uebers Netz, nichts in den Spielstand).
-- Auf dem Dedicated Server tut diese Datei nichts. Wer die Figuren haben will, ruft je Sekunde
-- F.soll({ { key, wer, x, y, z, ry (Grad) }, ... }); geladen wird ab LADEN_M, entfernt ab WEG_M.
-- Nur ASCII. Im Spiel gesehen (02.01.2027): die Figuren an ihren Plaetzen; offen ist ein zweiter Spieler.

local JP = HW.jahr or {}
HW.jahr = JP

JP.figuren = { liste = {}, kaputt = {} }
local F = JP.figuren

F.LADEN_M, F.WEG_M = 90, 120
F.LADE_MAX_MS = 30000              -- dann gilt die Figur als nicht ladbar
F.BLEND_MS = 450                   -- Ruhe <-> Reden
F.DREH_MS = 220                    -- Zeitkonstante fuer Koerper und Kopf
F.KOPF_M = 9                       -- so nah dreht die Figur den Kopf mit
F.KOPF_MAX = math.rad(55)
F.KOPF_HINTEN = math.rad(120)      -- weiter hinten als so: Blick geradeaus
F.HALS_ANTEIL = 0.4                -- Rest dreht der Kopf
F.KONTAKT = 0.85                   -- so fest haelt sie im Gespraech Blickkontakt (Rest bleibt Bewegung)
F.KONTAKT_MS = 350
F.KOPF_HOCH = math.rad(20)

local RUHE_M = { "NPCMaleIdle01Source", "NPCMaleIdle02Source" }
local REDE_M = { "NPCTalkingMale01Source", "NPCTalkingMale02Source" }
local RUHE_F = { "NPCFemaleIdle01Source" }
local REDE_F = { "NPCTalkingFemale01Source", "NPCTalkingFemale02Source" }

-- g: "M"/"F"; kleid: configs-Teil -> Name; farbe: configs-Teil -> Farbindex
-- (Haare: 1-3 blond, 5-8 braun, 10-20 dunkel, 21-24 grau bis weiss)
local function p(g, ruhe, kleid, farbe)
    return { g = g, ruhe = { ruhe }, reden = g == "F" and REDE_F or REDE_M, kleid = kleid, farbe = farbe or {} }
end

F.LEUTE = {
    werkstatt = p("M", RUHE_M[2], { face = "head03", hairStyle = "hair03", beard = "trimmedBeard_head03",
        onepiece = "mechanic", headgear = "ballcap", gloves = "mechanic", footwear = "workBoots1" },
        { hairStyle = 22, beard = 22 }),
    zuchtwartin = p("F", RUHE_F[1], { face = "head02", hairStyle = "hair07", glasses = "reading", top = "tweedFieldCoat",
        bottom = "equestrian", footwear = "galoshes" }, { hairStyle = 6 }),
    foerster = p("M", RUHE_M[1], { face = "head05", hairStyle = "hair02", beard = "trimmedBeard_head05",
        headgear = "derbyTweedHat", top = "workJacket", bottom = "cargo", footwear = "workBoots2" },
        { hairStyle = 7, beard = 7 }),
    brandt = p("F", RUHE_F[1], { face = "head03", hairStyle = "hair09", glasses = "classic", top = "collaredShirt",
        bottom = "jeans", footwear = "chelsea01" }, { hairStyle = 14 }),
    feuerwehr = p("F", RUHE_F[1], { face = "head05", hairStyle = "hair02", headgear = "ballcap", top = "constructionVest",
        bottom = "cargo", gloves = "leather", footwear = "workBoots1" }, { hairStyle = 18 }),
    lehrerin = p("F", RUHE_F[1], { face = "head01", hairStyle = "hair12", glasses = "classic", top = "zipNeckPullover",
        bottom = "skirt01", footwear = "chelsea01" }, { hairStyle = 2 }),
    gemeinde = p("M", RUHE_M[1], { face = "head08", hairStyle = "hair04", headgear = "strawHat", glasses = "reading",
        top = "topPlaidShirt", bottom = "tweedTrousers", footwear = "chelsea01" }, { hairStyle = 23 }),
    nachbar = p("M", RUHE_M[2], { face = "head02", hairStyle = "hair06", headgear = "beret", top = "winterVest",
        bottom = "jeans", footwear = "workBoots1" }, { hairStyle = 11 }),
    lueders = p("M", RUHE_M[1], { face = "head05", hairStyle = "hair08", beard = "trimmedBeard_head05",
        headgear = "beanie", top = "zipNeckPullover", bottom = "jeans", footwear = "galoshes" },
        { hairStyle = 24, beard = 24 }),
    zwillinge = p("M", RUHE_M[2], { face = "head04", hairStyle = "hair05", headgear = "hatWoolen", top = "topPlaidShirt",
        bottom = "cargo", gloves = "leather", footwear = "workBoots2" }, { hairStyle = 2 }),
    jemand = p("M", RUHE_M[1], { face = "head01", hairStyle = "hair01", top = "denimJacket", bottom = "jeans",
        footwear = "workBoots1" }, { hairStyle = 12 }),
}

-- ------------------------------------------------------------------ Hilfen

function F.hatAnzeige() return g_dedicatedServer == nil and g_client ~= nil and g_currentMission ~= nil end

function F.moeglich()
    return F.hatAnzeige() and PlayerStyle ~= nil and HumanGraphicsComponent ~= nil
        and getAnimCharacterSet ~= nil
end

-- kann diese Person als Figur dastehen? (sonst Schild)
function F.kann(wer) return F.moeglich() and not F.kaputt[wer] end

local function warne(was, err)
    F.gewarnt = F.gewarnt or {}
    if F.gewarnt[was] then return end
    F.gewarnt[was] = true
    HW.log("jahr", "Figur " .. was .. ": " .. tostring(err))
end

local function winkel(a)          -- auf -pi..pi
    return (a + math.pi) % (2 * math.pi) - math.pi
end
F.winkel = winkel

local function naeher(ist, soll, dt)      -- weich nachziehen (Winkel)
    return ist + winkel(soll - ist) * (1 - math.exp(-dt / F.DREH_MS))
end

local function kameraPos()
    local x, y, z
    pcall(function() x, y, z = getWorldTranslation(g_cameraManager:getActiveCamera()) end)
    return x, y, z
end

-- wo der Spieler steht (im Fahrzeug: die Kamera)
function F.spielerPos()
    local pl = g_localPlayer
    if pl ~= nil and not (pl.getIsInVehicle ~= nil and pl:getIsInVehicle()) then
        local ok, x, y, z = pcall(pl.getPosition, pl)
        if ok and x ~= nil then return x, y, z end
    end
    return kameraPos()
end

local function abstand(x, z)
    local px, _, pz = F.spielerPos()
    if px == nil then return nil end
    local dx, dz = x - px, z - pz
    return math.sqrt(dx * dx + dz * dz)
end

-- ------------------------------------------------------------------ Laden und Entfernen

local function sucheKnoten(wurzel, name)
    if wurzel == nil or getNumOfChildren == nil then return nil end
    local n = getName(wurzel)
    if n == name or (type(n) == "string" and string.sub(n, -#name - 1) == ":" .. name) then return wurzel end
    for i = 0, getNumOfChildren(wurzel) - 1 do
        local t = sucheKnoten(getChildAt(wurzel, i), name)
        if t ~= nil then return t end
    end
    return nil
end

local function zerstoere(fig)
    if fig.rueckruf ~= nil then pcall(removePostAnimationCallback, fig.rueckruf) end
    fig.rueckruf = nil
    local g = fig.g
    fig.g, fig.cs, fig.hals, fig.kopfKnoten, fig.da, fig.laedt = nil, nil, nil, nil, false, false
    if g ~= nil then
        local ok, err = pcall(g.delete, g)
        if not ok then warne("entfernen", err) end
    end
end

-- eine Figur, die noch laedt, wird nur versteckt und erst beim Fertigwerden geloescht
local function entferne(fig)
    fig.weg = true
    if F.liste[fig.key] == fig then F.liste[fig.key] = nil end
    if fig.laedt then
        F.wartend = F.wartend or {}
        F.wartend[fig] = true
        if fig.g ~= nil and fig.g.graphicsRootNode ~= nil then pcall(setVisibility, fig.g.graphicsRootNode, false) end
    else
        zerstoere(fig)
    end
end

local function scheitert(fig, grund)
    warne(tostring(fig.wer), "nicht ladbar (" .. tostring(grund) .. "), es steht ein Schild da")
    F.kaputt[fig.wer] = true
    if F.wartend ~= nil then F.wartend[fig] = nil end
    fig.weg = true
    if F.liste[fig.key] == fig then F.liste[fig.key] = nil end
    zerstoere(fig)
end

local function spur(cs, nr, clip, gewicht, zeit)
    local index = getAnimClipIndex(cs, clip)
    if index == nil or index < 0 then return false end
    assignAnimTrackClip(cs, nr, index)
    setAnimTrackLoopState(cs, nr, true)
    setAnimTrackSpeedScale(cs, nr, 1)
    setAnimTrackBlendWeight(cs, nr, gewicht)
    enableAnimTrack(cs, nr)
    setAnimTrackTime(cs, nr, zeit or 0, true)
    return true
end

local function zufall(l) return l[math.random(1, #l)] end

local function bewegung(fig)
    local cs = getAnimCharacterSet(fig.g.model.skeleton)
    if cs == nil or cs == 0 then return false end
    for nr = 0, 7 do pcall(disableAnimTrack, cs, nr) end
    if not spur(cs, 0, fig.aussehen.ruhe[1], 1, math.random(0, 3000)) then return false end
    fig.cs = cs
    fig.redeDa = spur(cs, 1, zufall(fig.aussehen.reden), 0, 0)
    return true
end

local function klemme(v, m) return math.max(-m, math.min(m, v)) end
local function drehe(node, a, x, y, z)
    local ax, ay, az = worldDirectionToLocal(node, x, y, z)
    rotateAboutLocalAxis(node, a, ax, ay, az)
end

-- im Gespraech haelt die Person Blickkontakt mit der Kamera, auch wenn die Bewegung den Kopf wegdreht (Anteil w bleibt 0..1)
local function blickkontakt(fig, w)
    local kopf = fig.kopfKnoten
    local cx, cy, cz = getWorldTranslation(g_cameraManager:getActiveCamera())
    local hx, hy, hz = getWorldTranslation(kopf)
    local fx, fy, fz = localDirectionToWorld(kopf, 0, -1, 0)        -- vorn am Kopfknochen (im Spiel gemessen)
    local dx, dy, dz = cx - hx, cy - hy - 0.08, cz - hz
    local seit = klemme(winkel(math.atan2(dx, dz) - math.atan2(fx, fz)), F.KOPF_MAX) * F.KONTAKT * w
    local hoch = klemme(math.atan2(dy, math.sqrt(dx * dx + dz * dz)) - math.atan2(fy, math.sqrt(fx * fx + fz * fz)), F.KOPF_HOCH) * F.KONTAKT * w
    if fig.hals ~= nil then drehe(fig.hals, seit * F.HALS_ANTEIL, 0, 1, 0) else seit = seit / (1 - F.HALS_ANTEIL) end
    drehe(kopf, seit * (1 - F.HALS_ANTEIL), 0, 1, 0)
    fx, _, fz = localDirectionToWorld(kopf, 0, -1, 0)
    local l = math.sqrt(fx * fx + fz * fz)
    if l > 0.05 then drehe(kopf, -hoch, fz / l, 0, -fx / l) end
end

-- laeuft nach der Animation: Hals und Kopf um die Senkrechte mitdrehen
local function nachAnimation(fig)
    local w = fig.kontakt or 0
    if w > 0.01 and not fig.weg and fig.kopfKnoten ~= nil and g_cameraManager ~= nil and localDirectionToWorld ~= nil then blickkontakt(fig, w) end
    local blick = (fig.blick or 0) * (1 - w)
    if math.abs(blick) < 0.002 or fig.weg then return end
    for _, t in ipairs({ { fig.hals, F.HALS_ANTEIL }, { fig.kopfKnoten, 1 - F.HALS_ANTEIL } }) do
        if t[1] ~= nil then
            local ax, ay, az = worldDirectionToLocal(t[1], 0, 1, 0)
            rotateAboutLocalAxis(t[1], blick * t[2], ax, ay, az)
        end
    end
end

local function setze(fig)
    local r = fig.g.graphicsRootNode
    setWorldTranslation(r, fig.x, fig.y, fig.z)
    setWorldRotation(r, 0, fig.dreh, 0)
end

local function fertig(fig, zustand)
    if fig.weg then                      -- inzwischen nicht mehr gewollt
        if F.wartend ~= nil then F.wartend[fig] = nil end
        zerstoere(fig)
        return
    end
    if fig.g == nil or not fig.laedt then return end
    if HumanModelLoadingState ~= nil and zustand ~= HumanModelLoadingState.OK then
        scheitert(fig, zustand)
        return
    end
    fig.laedt = false
    local ok, err = pcall(function()
        fig.g:show()
        setze(fig)
        if not bewegung(fig) then error("Bewegungen fehlen") end
        local skelett = fig.g.model.skeleton
        fig.hals, fig.kopfKnoten = sucheKnoten(skelett, "Neck"), sucheKnoten(skelett, "Head")
        if addPostAnimationCallback ~= nil and rotateAboutLocalAxis ~= nil then
            fig.rueckruf = addPostAnimationCallback(nachAnimation, fig)
        end
    end)
    if not ok then scheitert(fig, err) return end
    fig.da = true
end

local function lade(fig)
    fig.aussehen = F.LEUTE[fig.wer] or F.LEUTE.jemand
    fig.laedt, fig.ladeMs, fig.dreh, fig.blick, fig.misch = true, 0, math.rad(fig.ry or 0), 0, 0
    local ok, err = pcall(function()
        local a = fig.aussehen
        local stil = PlayerStyle.new()
        stil:loadConfigurationXML("dataS/character/player" .. a.g .. "/player" .. a.g .. ".xml")
        -- ein unbekanntes Teil laesst nur dieses Teil weg
        for teil, name in pairs(a.kleid) do
            pcall(function() stil.configs[teil]:setSelectedItemName(name) end)
        end
        for teil, i in pairs(a.farbe) do
            pcall(function() stil.configs[teil]:setSelectedColorIndex(i) end)
        end
        local g = HumanGraphicsComponent.new()
        fig.g = g
        g:initialize()
        setze(fig)
        g:setStyleAsync(stil, function(_, zustand) fertig(fig, zustand) end, nil, nil, false, nil, false)
    end)
    if not ok then scheitert(fig, err) end
end

-- Soll gegen Ist. Wer gerade redet, bleibt stehen, bis das Gespraech vorbei ist.
function F.soll(wunsch)
    if not F.hatAnzeige() then return end
    local nach = {}
    for _, w in ipairs(wunsch or {}) do nach[w.key] = w end
    for key, fig in pairs(F.liste) do
        local w = nach[key]
        if not fig.redet then
            local d = w ~= nil and abstand(w.x, w.z) or nil
            if w == nil or w.wer ~= fig.wer or (d ~= nil and d > F.WEG_M) then entferne(fig) end
        end
    end
    if not F.moeglich() then return end
    for key, w in pairs(nach) do
        local fig = F.liste[key]
        if fig == nil then
            local d = abstand(w.x, w.z)
            if not F.kaputt[w.wer] and d ~= nil and d <= F.LADEN_M then
                fig = { key = key, wer = w.wer, x = w.x, y = w.y, z = w.z, ry = w.ry or 0 }
                F.liste[key] = fig
                lade(fig)
            end
        elseif not fig.redet then
            if fig.x ~= w.x or fig.y ~= w.y or fig.z ~= w.z or fig.ry ~= (w.ry or 0) then
                fig.x, fig.y, fig.z, fig.ry = w.x, w.y, w.z, w.ry or 0
                if fig.da then pcall(setze, fig) end
            end
        end
    end
end

-- ------------------------------------------------------------------ je Bild

local function bewege(fig, dt)
    local px, _, pz = F.spielerPos()
    local grund = math.rad(fig.ry or 0)
    local zielDreh, zielBlick = grund, 0
    if px ~= nil then
        local dx, dz = px - fig.x, pz - fig.z
        local d = math.sqrt(dx * dx + dz * dz)
        if d > 0.05 then
            local hin = math.atan2(dx, dz)
            if fig.redet then zielDreh = hin end
            if d <= F.KOPF_M then
                local rest = winkel(hin - fig.dreh)
                if math.abs(rest) <= F.KOPF_HINTEN then
                    zielBlick = math.max(-F.KOPF_MAX, math.min(F.KOPF_MAX, rest))
                end
            end
        end
    end
    fig.dreh = naeher(fig.dreh, zielDreh, dt)
    fig.blick = fig.blick + (zielBlick - fig.blick) * (1 - math.exp(-dt / F.DREH_MS))
    fig.kontakt = (fig.kontakt or 0) + ((fig.redet and 1 or 0) - (fig.kontakt or 0)) * (1 - math.exp(-dt / F.KONTAKT_MS))
    setWorldRotation(fig.g.graphicsRootNode, 0, fig.dreh, 0)
    local ziel = (fig.redet and fig.redeDa) and 1 or 0
    if fig.misch ~= ziel then
        local schritt = dt / F.BLEND_MS
        if ziel > fig.misch then
            fig.misch = math.min(ziel, fig.misch + schritt)
        else
            fig.misch = math.max(ziel, fig.misch - schritt)
        end
        setAnimTrackBlendWeight(fig.cs, 0, 1 - fig.misch)
        setAnimTrackBlendWeight(fig.cs, 1, fig.misch)
    end
end

function F.update(dt)
    if not F.hatAnzeige() then return end
    dt = tonumber(dt) or 0
    for _, fig in pairs(F.liste) do
        if fig.laedt then
            fig.ladeMs = fig.ladeMs + dt
            if fig.ladeMs > F.LADE_MAX_MS then scheitert(fig, "Zeit abgelaufen") end
        elseif fig.da then
            local ok, err = pcall(bewege, fig, dt)
            if not ok then warne("bewegen", err) end
        end
    end
    -- entfernte, die nie fertig wurden
    for fig in pairs(F.wartend or {}) do
        fig.ladeMs = fig.ladeMs + dt
        if fig.ladeMs > F.LADE_MAX_MS then
            F.wartend[fig] = nil
            zerstoere(fig)
        end
    end
end

-- ------------------------------------------------------------------ fuer das Gespraech

-- Redebewegung an/aus; an: die Figur dreht sich zum Spieler
function F.rede(key, an)
    local fig = key ~= nil and F.liste[key] or nil
    if fig == nil then return false end
    an = an == true
    if an and not fig.redet and fig.redeDa then
        pcall(spur, fig.cs, 1, zufall(fig.aussehen.reden), fig.misch or 0, 0)
    end
    fig.redet = an
    return true
end

-- "da", "laedt" oder nil
function F.zustand(key)
    local fig = F.liste[key]
    if fig == nil then return nil end
    return fig.da and "da" or "laedt"
end

-- Kopfknoten fuer die Kamera oder nil
function F.kopf(key)
    local fig = F.liste[key]
    if fig == nil or not fig.da then return nil end
    return fig.g.model.thirdPersonHeadNode
end

function F.figur(key) return F.liste[key] end

function F.abbau()
    local alle = {}
    for _, fig in pairs(F.liste) do alle[#alle + 1] = fig end
    for fig in pairs(F.wartend or {}) do alle[#alle + 1] = fig end
    F.liste, F.wartend, F.kaputt = {}, nil, {}
    for _, fig in ipairs(alle) do
        fig.weg = true
        zerstoere(fig)
    end
end

local abbauVorher = JP.abbau
function JP.abbau()
    F.abbau()
    if abbauVorher ~= nil then return abbauVorher() end
end

addModEventListener({
    update = function(_, dt) F.update(dt) end,
    deleteMap = function() F.abbau() end,
})
