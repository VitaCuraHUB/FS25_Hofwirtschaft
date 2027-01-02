-- FS25_Hofwirtschaft - Jahresprogramm: die Spuren auf der Karte.
-- Je abgeschlossenem Vorhaben steht ein kleines Modell an einem echten Ort (modelle/spur_*.i3d, ohne Kollision,
-- nichts davon kommt in den Spielstand des Spiels). "Ansehen" zeigt den Satz mit Taufname und Jahr.
-- Alles Sichtbare nur auf Spieler-PCs. Hier liegt auch die gemeinsame Verwaltung der Modelle und der
-- "Aktivieren"-Stellen, die JPBesuch.lua mitbenutzt. Nur ASCII. Im Spiel gesehen (02.01.2027): das Schild bei der Werkstatt; die uebrigen Spuren sind offen.

local JP = HW.jahr or {}
HW.jahr = JP

JP.spur = { objekte = {}, uhr = 0, quellen = {} }
local S = JP.spur

S.TAKT_MS = 1000
S.NAH = 3                       -- "Ansehen" ab so vielen Metern
S.VORN, S.SEITE = 8, 4          -- Meter vor dem Gebaeude und zur Seite (der Standplatz liegt bei 7 und 0)
S.KAPITEL_SEITE = 2             -- das zweite Kapitel steht daneben
S.TAFEL_AB = 12                 -- Monate, dann wird aus den Wimpeln eine Tafel

-- wo die Spur eines Vorhabens steht: Ort aus JP.ORTE, Modell, Versatz zur Seite
S.PLATZ = {
    scheune = { ort = "wagner", x = -265.0, z = -760.8, ry = 205 },     -- am Zaun: die Mitte des Hofs gehoert der naechsten Maschine
    herdbuch = { ort = "viehhaendler" },
    sturm = { ort = "saegewerk" },
    regal = { ort = "bauernmarkt" },
    hochwasser = { ort = "bagger", seite = -4 },
    lehrjahr = { ort = "schule" },
    nachbar = { ort = "bauernmarkt", seite = -4 },      -- nur, bis der Hof sein Schild selbst aufstellt
    fest = { ort = "museum", tafel = true },
    spielschiff = { ort = "spielschiff" },
    bagger = { ort = "bagger" },
    muehle = { ort = "muehle" },
    dorffest = { ort = "feuerwache", modell = "fest", tafel = true },
}
S.SONST = { ort = "bauernmarkt", modell = "stein", seite = 7 }

-- ------------------------------------------------------------------ Hilfen

function S.hatAnzeige() return g_dedicatedServer == nil and g_client ~= nil and g_currentMission ~= nil end

function S.hat(key)
    local ok, t = pcall(function() return g_i18n:getText(key, HW.modName) end)
    return ok and type(t) == "string" and t ~= "" and string.sub(t, 1, 7) ~= "Missing"
end

function S.text(key, ...)
    local t = HW.menu.text(key)
    if select("#", ...) > 0 then
        local ok, s = pcall(string.format, t, ...)
        if ok then return s end
    end
    return t
end

function S.meinHof()
    local id = nil
    pcall(function() id = HW.net.ownFarmId() end)
    return id
end

function S.aktiv()
    return HW.state() == "normal" and HW.isModuleOn("jahr") and HW.settings.isOn("J1")
end

local function spieler()
    local p = g_localPlayer
    if p == nil then return nil end
    if p.getIsInVehicle ~= nil and p:getIsInVehicle() then return nil end
    local ok, x, y, z = pcall(p.getPosition, p)
    if not ok or x == nil then return nil end
    return x, y, z, p
end
S.spieler = spieler

local function fensterOffen() return g_gui ~= nil and g_gui.getIsGuiVisible ~= nil and g_gui:getIsGuiVisible() end

local function warne(was, err)
    S.gewarnt = S.gewarnt or {}
    if S.gewarnt[was] then return end
    S.gewarnt[was] = true
    HW.log("jahr", was .. ": " .. tostring(err))
end

function S.versatz(x, z, ry, vorn, seite)
    local w = math.rad(ry or 0)
    return x + math.sin(w) * vorn + math.cos(w) * seite, z + math.cos(w) * vorn - math.sin(w) * seite
end

-- ------------------------------------------------------------------ was an einer Spur steht

function S.jahr(monat) return HW.yearOf(monat or HW.month()) + 1 end

-- die Antwort auf die Frage des Vorhabens: text -> "a", Antworttext; wahl -> Wahlwort
function S.antwort(d, f)
    for _, et in ipairs(d ~= nil and d.etappen or {}) do
        local q = et.frage
        if q ~= nil then
            local a = f.antwort ~= nil and f.antwort[q.id] or nil
            if q.art == "wahl" then
                local w = a or (q.wahl ~= nil and q.wahl[1]) or nil
                if w ~= nil then return tostring(w), nil end
            else
                if (a == nil or a == "") and q.vorgabe ~= nil and S.hat(q.vorgabe) then a = S.text(q.vorgabe) end
                if a ~= nil and a ~= "" then return "a", tostring(a) end
            end
        end
    end
    return nil, nil
end

local function alsTafel(platz, f)
    return platz.tafel == true and HW.month() - (f.monat or HW.month()) >= S.TAFEL_AB
end

function S.satz(f)
    local kap = f.kapitel or 1
    local d = JP.def ~= nil and JP.def(f.id, kap) or nil
    local platz = S.PLATZ[f.id] or S.SONST
    local basis = "hw_jp_spur_" .. tostring(f.id) .. kap
    local name, jahr = tostring(f.taufe or f.name or "?"), tostring(S.jahr(f.monat))
    local zusatz, antwort = S.antwort(d, f)
    local keys = {}
    if alsTafel(platz, f) then keys[#keys + 1] = "hw_jp_spur_" .. tostring(f.id) .. kap .. "_tafel" end
    if zusatz ~= nil then keys[#keys + 1] = basis .. "_" .. zusatz end
    keys[#keys + 1] = basis
    for _, key in ipairs(keys) do
        if S.hat(key) then return S.text(key, name, jahr, antwort or "") end
    end
    return S.text("hw_jp_spur_allg", name, jahr)
end

-- wo die Spur steht und welches Modell: x, y, z, ry, modell oder nil
function S.stelle(f)
    local platz = S.PLATZ[f.id] or S.SONST
    local modell = platz.modell or (S.PLATZ[f.id] ~= nil and f.id or "stein")
    if alsTafel(platz, f) then modell = "fest_tafel" end
    local eigen = f.spur
    -- eine eigene Stelle haben nur das Hofschild und das Schild am Stall; alle anderen stehen nach S.PLATZ
    if type(eigen) == "table" and (eigen.ort == "hof" or eigen.ort == "stall") and tonumber(eigen.x) ~= nil and tonumber(eigen.z) ~= nil then
        local x, z = tonumber(eigen.x), tonumber(eigen.z)
        local y = tonumber(eigen.y)
        if JP.hoehe ~= nil then y = y or JP.hoehe(x, z) end
        return x, y or 0, z, tonumber(eigen.ry) or 0, modell
    end
    if JP.karteStimmt == nil or not JP.karteStimmt() then return nil end
    local o = JP.ORTE ~= nil and JP.ORTE[platz.ort] or nil
    if o == nil then return nil end
    if platz.x ~= nil then
        -- feste, im Spiel angesehene Stelle; jedes weitere Kapitel ein Stueck weiter
        local z = platz.z - ((f.kapitel or 1) - 1) * S.KAPITEL_SEITE
        return platz.x, JP.hoehe(platz.x, z, o.y), z, platz.ry or 0, modell
    end
    local seite = (platz.seite or S.SEITE) + ((f.kapitel or 1) - 1) * ((platz.seite or S.SEITE) < 0 and -1 or 1) * S.KAPITEL_SEITE
    -- mit gemessenem Standplatz daneben (freier Grund), sonst vor dem Gebaeude
    local b, vorn = o.stand or o, o.stand ~= nil and 0 or S.VORN
    local ry = b.ry or o.ry
    local x, z = S.versatz(b.x, b.z, ry, vorn, seite)
    return x, JP.hoehe(x, z, o.y), z, ry, modell
end

-- ------------------------------------------------------------------ Modelle

function S.laden(o)
    if (o.modell == nil and o.datei == nil) or g_i3DManager == nil or g_i3DManager.loadSharedI3DFileAsync == nil then return end
    -- o.datei: ein eigenes Modell ausserhalb der Spuren (JPRequisiten.lua)
    local pfad = HW.dir .. (o.datei or ("modelle/spur_" .. o.modell .. ".i3d"))
    local ok, anfrage = pcall(g_i3DManager.loadSharedI3DFileAsync, g_i3DManager, pfad, false, false, S.geladen, S, o)
    if ok then o.anfrage = anfrage else warne("Modell " .. o.modell, anfrage) end
end

local function freigeben(o)
    if o.anfrage ~= nil and g_i3DManager ~= nil and g_i3DManager.releaseSharedI3DFile ~= nil then
        pcall(g_i3DManager.releaseSharedI3DFile, g_i3DManager, o.anfrage)
    end
    o.anfrage = nil
end

function S.geladen(_, node, grund, o)
    if node == nil or node == 0 then
        warne("Modell " .. tostring(o.modell), "nicht geladen " .. tostring(grund))
        return
    end
    if o.weg then
        pcall(delete, node)
        freigeben(o)
        return
    end
    local ok, err = pcall(function()
        link(getRootNode(), node)
        setWorldTranslation(node, o.x, o.y, o.z)
        setWorldRotation(node, 0, math.rad(o.ry or 0), 0)
        if o.skala ~= nil and setScale ~= nil then setScale(node, 1, o.skala, 1) end      -- nur die Hoehe (Boecke)
    end)
    if not ok then warne("Modell setzen", err) end
    o.node = node
end

-- ------------------------------------------------------------------ Aktivieren-Stellen

local Stelle = {}
local Stelle_mt = { __index = Stelle }

function Stelle:getIsActivatable()
    local o = self.o
    if o.weg or fensterOffen() then return false end
    local x, y, z = spieler()
    if x == nil then return false end
    return self:getDistance(x, y, z) <= o.radius
end

function Stelle:getDistance(x, y, z)
    local o = self.o
    local dx, dy, dz = o.x - x, (o.y - y) * 0.5, o.z - z
    return math.sqrt(dx * dx + dy * dy + dz * dz)
end

function Stelle:run()
    local ok, err = pcall(self.o.run, self.o)
    if not ok then warne("Aktivieren", err) end
end

local function system() return g_currentMission ~= nil and g_currentMission.activatableObjectsSystem or nil end

local function anlegen(o)
    S.objekte[o.key] = o
    S.laden(o)
    local sys = system()
    if sys ~= nil and o.run ~= nil then
        o.taste = setmetatable({ o = o, activateText = o.tastentext or "" }, Stelle_mt)
        sys:addActivatable(o.taste)
    end
end

local function entfernen(key)
    local o = S.objekte[key]
    if o == nil then return end
    S.objekte[key] = nil
    o.weg = true
    local sys = system()
    if o.taste ~= nil and sys ~= nil then pcall(sys.removeActivatable, sys, o.taste) end
    o.taste = nil
    if o.node ~= nil then
        pcall(delete, o.node)
        o.node = nil
        freigeben(o)
    end
end

local function gleich(a, b)
    return a.modell == b.modell and a.datei == b.datei and a.tastentext == b.tastentext
        and math.abs((a.x or 0) - (b.x or 0)) < 0.5 and math.abs((a.z or 0) - (b.z or 0)) < 0.5
        and math.abs((a.y or 0) - (b.y or 0)) < 0.5 and math.abs((a.ry or 0) - (b.ry or 0)) < 1
        and math.abs((a.skala or 1) - (b.skala or 1)) < 0.03
end

-- Soll gegen Ist: Fehlendes anlegen, Ueberfluessiges weg; Daten der bleibenden auffrischen
function S.setze(soll)
    for key, o in pairs(S.objekte) do
        if soll[key] == nil or not gleich(o, soll[key]) then entfernen(key) end
    end
    for key, n in pairs(soll) do
        local o = S.objekte[key]
        if o == nil then
            anlegen(n)
        else
            o.daten, o.run, o.radius = n.daten, n.run, n.radius
        end
    end
end

function S.abbau()
    for key in pairs(S.objekte) do entfernen(key) end
    S.uhr = 0
end

-- ------------------------------------------------------------------ die Spuren selbst

-- Seit der ersten Ausfahrt: ein neu uebergebenes Vorhaben bekommt seine Spur erst nach dem Schlussgespraech
-- (f.ausfahrt). Aeltere Eintraege tragen die Marke nicht und zeigen ihre Spur weiter. Ist das Gespraech gar nicht
-- eingebaut, bleibt es beim alten Verhalten.
-- Zurueckhalten nur, wenn das Gespraech auch kommen kann: Die Person hat eine Ausfahrt (hw_jd_<wer>_ausfahrt, heute
-- Henning und Dr. Sommer), und es ist ihr juengster Eintrag (nur mit dem redet sie). Sonst bliebe die Spur fuer immer aus.
local function werVon(f)
    local d = JP.def ~= nil and JP.def(f.id, f.kapitel or 1) or nil
    return d ~= nil and d.wer or nil
end

function S.wartetAufAusfahrt(f, fertig)
    if not (f.ausfahrtOffen == true and f.ausfahrt == nil and JP.sichtExtra ~= nil
        and JP.gespraech ~= nil and JP.gespraech.TAT ~= nil and JP.gespraech.TAT.ausfahrt ~= nil) then return false end
    local wer = werVon(f)
    if wer == nil or not S.hat("hw_jd_" .. wer .. "_ausfahrt") then return false end
    local spaeter = false
    for _, g in ipairs(fertig or {}) do
        if spaeter and werVon(g) == wer then return false end
        if g == f then spaeter = true end
    end
    return true
end

local function ansehen(o)
    if InfoDialog ~= nil and InfoDialog.show ~= nil then InfoDialog.show(S.satz(o.daten)) end
end

S.quellen[#S.quellen + 1] = function(data, soll)
    local gesehen = {}
    local fertig = data.fertig or {}
    for i = #fertig, 1, -1 do           -- rueckwaerts: der juengste Durchgang gewinnt
        local f = fertig[i]
        local schluessel = tostring(f.id) .. ":" .. tostring(f.kapitel or 1)
        local x, y, z, ry, modell = S.stelle(f)
        if x ~= nil and not gesehen[schluessel] and not S.wartetAufAusfahrt(f, fertig) then
            gesehen[schluessel] = true
            soll["spur:" .. schluessel] = { key = "spur:" .. schluessel, modell = modell, x = x, y = y, z = z, ry = ry,
                radius = S.NAH, tastentext = S.text("hw_jp_spur_ansehen"), run = ansehen, daten = f }
        end
    end
end

function S.sync()
    if not S.hatAnzeige() then return end
    local farmId = S.meinHof()
    local data = nil
    if S.aktiv() and farmId ~= nil and HW.vehicles.isRealFarm(farmId) and JP.daten ~= nil then data = JP.daten(farmId) end
    local soll = {}
    if data ~= nil then
        for _, quelle in ipairs(S.quellen) do
            local ok, err = pcall(quelle, data, soll, farmId)
            if not ok then warne("Spuren", err) end
        end
    end
    S.setze(soll)
end

function S.update(dt)
    if not S.hatAnzeige() then return end
    S.uhr = S.uhr + (dt or 0)
    if S.uhr < S.TAKT_MS then return end
    S.uhr = 0
    local ok, err = pcall(S.sync)
    if not ok then warne("Abgleich", err) end
end

-- ------------------------------------------------------------------ Anschluss an den Motor

-- die Stelle und die Antworten reisen mit der Sicht zum Spieler-PC
local sichtBasis = JP.sicht
if sichtBasis ~= nil then
    JP.sicht = function(farmId)
        local data = sichtBasis(farmId)
        local st = JP.s.farms[farmId]
        for i, f in ipairs(st ~= nil and st.fertig or {}) do
            local z = data ~= nil and data.fertig ~= nil and data.fertig[i] or nil
            if z ~= nil then
                z.spur, z.antwort = z.spur or f.spur, z.antwort or f.antwort
                -- bewaehrt fehlt: die Maschine ist verkauft, die Ausfahrt kommt nicht mehr, die Spur darf sich zeigen
                z.ausfahrt, z.ausfahrtOffen = z.ausfahrt or f.ausfahrt, z.ausfahrtOffen or (f.bewaehrt ~= nil and f.ausfahrtOffen) or nil
            end
        end
        return data
    end
end

-- Server: direkt nach der Uebergabe meldet der Motor "jp_fertig"; der neue Eintrag ist der letzte
local lebenBasis = JP.leben
if lebenBasis ~= nil then
    JP.leben = function(was, farmId, daten, ...)
        if was == "jp_fertig" then
            local st = JP.s.farms[farmId]
            local f = st ~= nil and st.fertig ~= nil and st.fertig[#st.fertig] or nil
            if f ~= nil and daten ~= nil and f.id == daten.id then f.ausfahrtOffen = true end
        end
        return lebenBasis(was, farmId, daten, ...)
    end
end

-- Server: das Hofschild des Nachbarn setzen oder versetzen
function S.schild(farmId, index, x, y, z, ry)
    local st = JP.s.farms[farmId]
    local f = st ~= nil and st.fertig ~= nil and st.fertig[tonumber(index) or 0] or nil
    x, y, z, ry = tonumber(x), tonumber(y), tonumber(z), tonumber(ry)
    if f == nil or f.id ~= "nachbar" then return false end
    if x == nil or y == nil or z == nil or ry == nil or math.abs(x) > 10000 or math.abs(z) > 10000 then return false end
    f.spur = { ort = "hof", x = x, y = y, z = z, ry = ry }
    if JP.post ~= nil then JP.post(farmId, "quittung", "hw_jp_spur_schild_ok") end
    JP.melde(farmId)
    return true
end

-- Server: Knopf unter Besonderes. Das Schild kommt zwei Meter vor den Spieler, der ihn gedrueckt hat (zu Fuss)
function S.schildHier(farmId, index, userId)
    local x, y, z, blick, fahrzeug = JP.spielerStelle(userId)
    if x == nil or fahrzeug then return false, "!hw_jp_ui_schild_fuss" end
    local ry = 0
    if blick ~= nil then
        x, z = S.versatz(x, z, blick, 2, 0)
        ry = (blick + 180) % 360
    end
    if JP.hoehe ~= nil then y = JP.hoehe(x, z, y) end
    if not S.schild(farmId, index, x, y, z, ry) then return false, "!hw_jp_ui_weg_nicht" end
    return true, "!hw_jp_spur_schild_ok"
end

local abbauBasis = JP.abbau
JP.abbau = function()
    S.abbau()
    if abbauBasis ~= nil then abbauBasis() end
end

addModEventListener({
    update = function(_, dt) S.update(dt) end,
    deleteMap = function() S.abbau() end,
})
