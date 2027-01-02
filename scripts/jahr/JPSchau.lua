-- FS25_Hofwirtschaft - Jahresprogramm: die ausgesuchte Maschine steht bei der Person, die sie herrichtet.
-- Etappe fuer Etappe wird sie schoener: erst aufgebockt und verschlammt, am Ende geputzt und mit Licht. Jeder PC zeigt sie fuer
-- sich, so wie der Laden des Spiels seine Ausstellung: nicht angemeldet, nicht gespeichert, ohne Physik, fuer niemanden betretbar.
-- Platz: JP.ORTE[ort].schau (ebene Stelle, im Spiel gemessen). Auf dem Dedicated Server tut diese Datei nichts. Nur ASCII.

local JP = HW.jahr

JP.schau = { da = {}, uhr = 0 }          -- da: key -> { soll, v, zustand, nr }
local C = JP.schau

C.NAH, C.FERN = 130, 170                 -- m: laden, wieder abbauen
C.TAKT_MS = 1000
C.START_MS = 1500                        -- so lange orgelt der Anlasser
C.LAUF_MS = 45000                        -- dann macht Henning den Motor wieder aus

-- Zustand je geschaffter Etappe: schmutz und lack 0 (neu) bis 1 (verbraucht), ohne = so viele Raeder fehlen (vorn zuerst)
C.STUFEN = {
    [0] = { schmutz = 1.00, lack = 1.0, ohne = 2 },
    [1] = { schmutz = 0.85, lack = 1.0, ohne = 2 },
    [2] = { schmutz = 0.60, lack = 1.0, ohne = 2 },
    [3] = { schmutz = 0.45, lack = 0.9, ohne = 2, licht = true },
    [4] = { schmutz = 0.20, lack = 0.7, ohne = 0, licht = true },
    [5] = { schmutz = 0.00, lack = 0.0, ohne = 0, licht = true },
}
function C.stufe(n) return C.STUFEN[math.max(0, math.min(5, math.floor(tonumber(n) or 0)))] end

local function sicher(was, fn, ...)
    local ok, a = pcall(fn, ...)
    if not ok then HW.log("jahr", "Schau " .. was .. ": " .. tostring(a)) return nil end
    return a
end

local function anzeige() return g_client ~= nil and g_dedicatedServer == nil end

-- das Spiel traegt auch Ausstellungsstuecke als betretbare Fahrzeuge ein: sofort wieder austragen
local function austragen(v)
    local vs = g_currentMission.vehicleSystem
    for _, f in ipairs({ "removeVehicle", "removeEnterableVehicle", "removeInteractiveVehicle" }) do
        if vs[f] ~= nil then sicher(f, vs[f], vs, v) end
    end
end

local function weg(v) if v ~= nil and not v.isDeleted then sicher("loeschen", v.delete, v) end end

-- Zustand anlegen (nur, was sich aendert)
function C.stelle(r)
    local v, st = r.v, C.stufe(r.soll.stufe)
    if v == nil or r.gezeigt == st then return end
    r.gezeigt = st
    if v.getDirtAmount ~= nil and v.addDirtAmount ~= nil then
        sicher("schmutz", function() v:addDirtAmount(st.schmutz - v:getDirtAmount(), true) end)
    end
    if v.getWearTotalAmount ~= nil and v.addWearAmount ~= nil then
        sicher("lack", function() v:addWearAmount(st.lack - v:getWearTotalAmount(), true) end)
    end
    local raeder = v.spec_wheels ~= nil and v.spec_wheels.wheels or {}
    for i, rad in ipairs(raeder) do
        -- nur bei Maschinen mit vier oder mehr Raedern abnehmen
        if rad.driveNode ~= nil then sicher("rad", setVisibility, rad.driveNode, not (#raeder >= 4 and i <= st.ohne)) end
    end
    if v.setLightsTypesMask ~= nil then sicher("licht", v.setLightsTypesMask, v, st.licht and 1 or 0, true, true) end
end

local function lade(r)
    local q = r.soll
    local artikel = g_storeManager:getItemByXMLFilename(q.datei)
    if artikel == nil then r.zustand = "fehlt" return end
    r.zustand, r.nr = "laedt", (r.nr or 0) + 1
    local nr = r.nr
    local d = VehicleLoadingData.new()
    d:setStoreItem(artikel)
    if q.farben ~= nil then d:setConfigurations(q.farben) end
    d:setPosition(q.x, nil, q.z, 0)
    d:setRotation(0, math.rad(q.ry or 0), 0)
    d:setPropertyState(VehiclePropertyState.SHOP_CONFIG)
    d:setOwnerFarmId(0)
    d:setIsRegistered(false)
    d:setIsSaved(false)
    d:setAddToPhysics(false)
    d:load(function(_, liste, zustand)
        local v = liste ~= nil and liste[1] or nil
        for _, x in ipairs(liste or {}) do austragen(x) end
        -- inzwischen abgebaut oder neu bestellt: gleich wieder weg
        if C.da[q.key] ~= r or r.nr ~= nr or v == nil or (VehicleLoadingState ~= nil and zustand ~= VehicleLoadingState.OK) then
            for _, x in ipairs(liste or {}) do weg(x) end
            if C.da[q.key] == r and r.nr == nr then r.zustand = "fehlt" end
            return
        end
        for i = 2, #liste do weg(liste[i]) end
        r.v, r.zustand, r.gezeigt = v, "da", nil
        C.stelle(r)
    end, nil, nil)
end

local function bauAb(key)
    local r = C.da[key]
    if r == nil then return end
    C.da[key] = nil
    r.nr = (r.nr or 0) + 1
    weg(r.v)
    r.v = nil
end

local function gleich(a, b)
    if a.datei ~= b.datei or a.x ~= b.x or a.z ~= b.z or a.ry ~= b.ry then return false end
    for k, v in pairs(a.farben or {}) do if (b.farben or {})[k] ~= v then return false end end
    for k, v in pairs(b.farben or {}) do if (a.farben or {})[k] ~= v then return false end end
    return true
end

local function spieler()
    if g_localPlayer ~= nil and g_localPlayer.getPosition ~= nil then return g_localPlayer:getPosition() end
    return nil
end

-- soll: key -> { key, datei, farben, x, z, ry, stufe }
function C.abgleich(soll)
    local px, _, pz = spieler()
    for key in pairs(C.da) do
        if soll[key] == nil then bauAb(key) end
    end
    for key, q in pairs(soll) do
        local r = C.da[key]
        local d = px ~= nil and math.sqrt((px - q.x) ^ 2 + (pz - q.z) ^ 2) or 1e9
        if r ~= nil and (d > C.FERN or not gleich(r.soll, q)) then bauAb(key) r = nil end
        if r ~= nil then
            r.soll = q
            C.stelle(r)
        elseif d < C.NAH then
            r = { soll = q }
            C.da[key] = r
            sicher("laden", lade, r)
        end
    end
end

-- was die Vorhaben des eigenen Hofs zeigen: Maschine ausgesucht, Person hat einen Platz dafuer
function C.sollListe()
    local soll = {}
    local data = JP.spur ~= nil and JP.daten ~= nil and JP.daten(JP.spur.meinHof()) or nil
    if data == nil or JP.ORTE == nil or not JP.karteStimmt() then return soll end
    for _, slot in ipairs({ "reihe", "fest" }) do
        local s = data[slot]
        if s ~= nil and s.zustand ~= "angebot" and s.zustand ~= "wahl" and s.datei ~= nil then
            local d = JP.def(s.id, s.kapitel or 1)
            local p = d ~= nil and d.wer ~= nil and JP.LEUTE[d.wer] or nil
            local o = p ~= nil and JP.ORTE[p.ort] or nil
            if o ~= nil and o.schau ~= nil then
                soll["schau:" .. slot] = { key = "schau:" .. slot, datei = s.datei, farben = s.farben, x = o.schau.x, z = o.schau.z, ry = o.schau.ry,
                    stufe = s.zustand == "uebergabe" and 5 or math.floor((s.geschafft or 0) * 5 / math.max(1, s.etappen or 5) + 0.01) }
            end
        end
    end
    return soll
end

-- erster Anlasser: gut = er laeuft danach, sonst geht er wieder aus
function C.anlasser(key, gut)
    local r = C.da[key]
    local v = r ~= nil and r.v or nil
    if v == nil or v.startMotor == nil then return false end
    sicher("anlasser", v.startMotor, v, true)
    r.motorBis, r.motorGut = C.START_MS, gut == true
    return true
end

function C.update(dt)
    if not anzeige() or g_currentMission == nil then return end
    C.uhr = C.uhr + dt
    for _, r in pairs(C.da) do
        if r.motorBis ~= nil and r.v ~= nil then
            r.motorBis = r.motorBis - dt
            if r.motorBis <= 0 then
                r.motorBis = nil
                if r.motorGut then
                    r.ausIn = C.LAUF_MS
                    if r.v.setMotorState ~= nil and MotorState ~= nil then sicher("motor", r.v.setMotorState, r.v, MotorState.ON, true) end
                else
                    sicher("motor", r.v.stopMotor, r.v, true)
                end
            end
        end
    end
    for _, r in pairs(C.da) do
        if r.ausIn ~= nil and r.v ~= nil then
            r.ausIn = r.ausIn - dt
            if r.ausIn <= 0 then
                r.ausIn = nil
                sicher("motor", r.v.stopMotor, r.v, true)
            end
        end
    end
    if C.uhr < C.TAKT_MS then return end
    C.uhr = 0
    C.abgleich(sicher("liste", C.sollListe) or {})
end

function C.abbau()
    local l = {}
    for key in pairs(C.da) do l[#l + 1] = key end
    for _, key in ipairs(l) do bauAb(key) end
end

local updateVorher = JP.update
function JP.update(dt)
    if updateVorher ~= nil then updateVorher(dt) end
    sicher("takt", C.update, dt)
end
local abbauVorher = JP.abbau
function JP.abbau()
    C.abbau()
    if abbauVorher ~= nil then abbauVorher() end
end
