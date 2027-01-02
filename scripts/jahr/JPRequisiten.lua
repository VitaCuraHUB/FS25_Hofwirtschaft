-- FS25_Hofwirtschaft - Jahresprogramm: das Beiwerk um die Maschine im Werkstatthof.
-- Die Maschine selbst stellt JPSchau.lua hin; hier kommt dazu, was mit jeder Etappe wechselt: Boecke unter der
-- Vorderachse, solange die Raeder fehlen, Werkzeugkiste, Teilekiste, Kanister, Oelwanne, Plane, am Ende Eimer und
-- Lackdose. Dazu zwei "Aktivieren"-Stellen: der Handgriff ("Mit anpacken", Aktion gGriff) und die Teilekiste der
-- Suche ("Kiste mitnehmen", Aktion gFund). Alles nur Anzeige auf dem Spieler-PC, ohne Kollision; entscheiden tut
-- der Server. Laeuft nach JPSpuren.lua und JPBesuch.lua (modDesc). Nur ASCII.

local JP = HW.jahr
local S = JP.spur

JP.requisit = { warte = {} }
local R = JP.requisit

R.AN = true           -- die Modelle; alle Stufen im Spiel gesehen (02.01.2027). false = nur die Aktivieren-Stellen
R.STELLEN = true      -- Handgriff und Teilekiste ansprechbar (ohne sie liesse sich eine Suche nicht abschliessen)
R.GAST = false        -- Dr. Sommer zu Besuch an der Tierverladestelle (erst nach Bild aus dem Spiel anschalten)
R.GAST_M = 2.2        -- so weit vor der Verladestelle, vom Stall weg
R.RADIUS = 2.2        -- "Mit anpacken" und "Kiste mitnehmen" ab so vielen Metern
R.BOCK_M = 0.75       -- Hoehe des Bocks im Modell
R.ACHSE_M = 0.12      -- so viel liegt die Auflage unter der Radmitte
-- Handgriffe aus JPVorhaben.lua -> Ende des Satzschluessels hw_jr_ok_*
R.GRIFFE = { plane = "plane", haube = "haube", oelwanne = "wanne", rad = "rad", band = "band" }
-- Masse der Maschine, wenn das Fahrzeug keine nennt (halbe Breite, halbe Laenge) und ihre Grenzen
R.HALB_B, R.HALB_L = 1.25, 2.6

local function datei(name) return "modelle/req_" .. name .. ".i3d" end

-- Ein Teil: Platz = vorn (Anteil der halben Laenge + Meter), Seite (Anteil der halben Breite + Meter).
-- Positive Seite = die Seite OHNE die Person (zwischen ihr und der Maschine bleibt frei). stufen = von, bis.
R.STUFEN = {}
R.STUFEN.sonst = {
    { name = "werkzeug", stufen = { 0, 5 }, vorn = { 0.15, 0 },    seite = { 1, 0.60 },  dreh = 270 },
    { name = "kiste",    stufen = { 1, 4 }, vorn = { -0.45, 0 },   seite = { 1, 0.75 },  dreh = 18 },
    { name = "kanister", stufen = { 2, 4 }, vorn = { -0.45, -0.75 }, seite = { 1, 0.45 }, dreh = 325 },
    { name = "wanne",    stufen = { 2, 3 }, vorn = { 0.35, 0 },    seite = { 0, 0 },     dreh = 4, griff = "oelwanne" },
    { name = "eimer",    stufen = { 5, 5 }, vorn = { 0.65, 0 },    seite = { 1, 0.45 },  dreh = 30 },
    { name = "lack",     stufen = { 5, 5 }, vorn = { -0.15, 0 },   seite = { 1, 0.40 },  dreh = 345 },
}
R.STUFEN.scheune = R.STUFEN.sonst
-- die Plane: erst ein Haufen vor der Maschine, nach dem Anpacken zusammengelegt an der Seite, ab Stufe 3 weg
R.PLANE = {
    haufen = { vorn = { 1, 0.60 }, seite = { 0, -0.20 }, dreh = 12 },
    gefaltet = { vorn = { 0.75, 0.25 }, seite = { 1, 0.80 }, dreh = 285, bis = 2 },
}
R.GRIFF_PLATZ = { vorn = { 1, 0.35 }, seite = { 0, 0 } }

local function text(key, ...) return S.text(key, ...) end

local function begrenzt(v, a, b) return math.max(a, math.min(b, v)) end

-- halbe Breite, halbe Laenge, Mitte nach vorn, Mitte zur Seite
function R.masse(v)
    local s = v ~= nil and v.size or nil
    local b, l = s ~= nil and tonumber(s.width) or nil, s ~= nil and tonumber(s.length) or nil
    return begrenzt(b ~= nil and b / 2 or R.HALB_B, 0.9, 2.0), begrenzt(l ~= nil and l / 2 or R.HALB_L, 1.8, 4.5),
        s ~= nil and tonumber(s.lengthOffset) or 0, s ~= nil and tonumber(s.widthOffset) or 0
end

-- auf welcher Seite der Maschine steht die Person? Das Beiwerk kommt auf die andere
function R.freieSeite(q, ortName)
    local o = JP.ORTE ~= nil and JP.ORTE[ortName] or nil
    local st = o ~= nil and o.stand or nil
    if st == nil then return 1 end
    local w = math.rad(q.ry or 0)
    local seite = (st.x - q.x) * math.cos(w) - (st.z - q.z) * math.sin(w)
    return seite > 0 and -1 or 1
end

-- Platz eines Teils in der Welt: x, y, z
function R.platz(q, p, mass)
    local vorn = mass.mv + p.vorn[1] * mass.l + p.vorn[2]
    local seite = mass.ms + mass.seite * (p.seite[1] * mass.b + p.seite[2])
    local x, z = S.versatz(q.x, q.z, q.ry, vorn, seite)
    return x, JP.hoehe(x, z, q.y), z
end

-- die abgenommenen Raeder (vorn zuerst, wie JPSchau): Welt-Positionen der Radknoten
local function radPlaetze(v, ohne)
    local raeder = v ~= nil and v.spec_wheels ~= nil and v.spec_wheels.wheels or nil
    if raeder == nil or #raeder < 4 or getWorldTranslation == nil then return {} end
    local out = {}
    for i = 1, math.min(ohne, #raeder) do
        local n = raeder[i].driveNode
        if n ~= nil then
            local ok, x, y, z = pcall(getWorldTranslation, n)
            if ok and x ~= nil and y ~= nil and z ~= nil then out[#out + 1] = { x = x, y = y, z = z } end
        end
    end
    return out
end

-- je fehlendem Rad ein Bock, ein Stueck nach innen unter die Achse, Hoehe passend zum Rad
function R.boecke(q, v, ohne)
    local raeder, out = radPlaetze(v, ohne), {}
    local mx, mz = 0, 0
    for _, r in ipairs(raeder) do mx, mz = mx + r.x / #raeder, mz + r.z / #raeder end
    for i, r in ipairs(raeder) do
        local x, z = r.x + (mx - r.x) * 0.45, r.z + (mz - r.z) * 0.45
        local y = JP.hoehe(x, z, q.y)
        local h = begrenzt(r.y - y - R.ACHSE_M, 0.35, 1.3)
        out[i] = { x = x, y = y, z = z, skala = h / R.BOCK_M }
    end
    return out
end

-- s.griff kommt vom Server als { [etappe] = name }
function R.gegriffen(s, etappe)
    local g = s.griff
    if type(g) ~= "table" or etappe == nil then return g == true or type(g) == "string" end
    return (g[etappe] or g[tostring(etappe)]) ~= nil
end

local function etappenDaten(s)
    local d = JP.def ~= nil and JP.def(s.id, s.kapitel or 1) or nil
    return d ~= nil and d.etappen ~= nil and d.etappen[s.etappe or 0] or nil, d
end

-- war der Handgriff dieser Art schon (in dieser oder einer frueheren Etappe)?
local function griffVorbei(s, d, art)
    for i, et in ipairs(d ~= nil and d.etappen or {}) do
        if et.griff == art then
            return (s.zustand == "etappe" and (s.etappe or 1) > i) or s.zustand == "uebergabe"
                or (s.zustand == "warten" and (s.etappe or 0) >= i) or R.gegriffen(s, i)
        end
    end
    return false
end

local function melde(key)
    local m = g_currentMission
    if m == nil or m.addIngameNotification == nil then return end
    local art = FSBaseMission ~= nil and FSBaseMission.INGAME_NOTIFICATION_OK or nil
    pcall(m.addIngameNotification, m, art, text(key))
end

local function sende(name, args)
    HW.net.sendAction("jahr", name, args)
    S.uhr = S.TAKT_MS
end

local function anpacken(o)
    local d = o.daten
    R.warte[d.slot] = { etappe = d.etappe, art = d.art }
    sende("gGriff", { d.slot })
end

local function mitnehmen(o)
    local d = o.daten
    R.warte["fund:" .. d.slot] = { etappe = d.etappe }
    sende("gFund", { d.slot, d.ort })
end

-- erst melden, wenn der Server es bestaetigt hat
local function bestaetigen(s, slot)
    local w = R.warte[slot]
    if w ~= nil and R.gegriffen(s, w.etappe) then
        R.warte[slot] = nil
        melde("hw_jr_ok_" .. (R.GRIFFE[w.art] or "allg"))
    end
    local f = R.warte["fund:" .. slot]
    if f ~= nil and ((type(s.gem) == "table" and s.gem.ok) or (s.etappe or 0) > (f.etappe or 0)) then
        R.warte["fund:" .. slot] = nil
        melde("hw_jr_ok_fund")
    end
end

-- das Beiwerk eines Vorhabens, dessen Maschine gerade bei der Person steht (q = Eintrag aus JP.schau.sollListe)
function R.beiwerk(s, slot, q, soll)
    local eintrag = JP.schau.da["schau:" .. slot]
    local v = eintrag ~= nil and eintrag.v or nil
    local d = JP.def(s.id, s.kapitel or 1)
    local p = d ~= nil and d.wer ~= nil and JP.LEUTE[d.wer] or nil
    local mass = { seite = R.freieSeite(q, p ~= nil and p.ort or nil) }
    mass.b, mass.l, mass.mv, mass.ms = R.masse(v)
    local stufe = math.max(0, math.min(5, math.floor(q.stufe or 0)))
    local et = s.zustand == "etappe" and etappenDaten(s) or nil
    local griff = et ~= nil and et.griff or nil

    local function teil(name, platz, extra)
        if not R.AN then return end
        local x, y, z = R.platz(q, platz, mass)
        local key = "req:" .. slot .. ":" .. name
        soll[key] = { key = key, datei = datei(extra or name), x = x, y = y, z = z,
            ry = ((q.ry or 0) + mass.seite * (platz.dreh or 0)) % 360, radius = 0 }
    end

    local liste = R.STUFEN[s.id] or R.STUFEN.sonst
    for _, t in ipairs(liste) do
        local da = stufe >= t.stufen[1] and stufe <= t.stufen[2]
        -- was der Handgriff hinstellt, steht auch dann schon da, wenn gerade jemand angepackt hat
        if t.griff ~= nil and stufe == t.stufen[1] and not griffVorbei(s, d, t.griff) then da = false end
        if da then teil(t.name, t) end
    end
    if stufe <= R.PLANE.gefaltet.bis then
        if griffVorbei(s, d, "plane") or stufe > 0 then teil("plane", R.PLANE.gefaltet, "plane_gefaltet")
        else teil("plane", R.PLANE.haufen, "plane_haufen") end
    end
    local zustand = JP.schau.stufe ~= nil and JP.schau.stufe(stufe) or nil
    if R.AN and zustand ~= nil and (zustand.ohne or 0) > 0 then
        for i, b in ipairs(R.boecke(q, v, zustand.ohne)) do
            local key = "req:" .. slot .. ":bock" .. i
            soll[key] = { key = key, datei = datei("bock"), x = b.x, y = b.y, z = b.z, ry = q.ry or 0, skala = b.skala, radius = 0 }
        end
    end
    if R.STELLEN and griff ~= nil and not R.gegriffen(s, s.etappe) then
        local x, y, z = R.platz(q, R.GRIFF_PLATZ, mass)
        local key = "req:" .. slot .. ":griff"
        soll[key] = { key = key, x = x, y = y, z = z, ry = q.ry or 0, radius = R.RADIUS, tastentext = text("hw_jr_griff"),
            run = anpacken, daten = { slot = slot, etappe = s.etappe, art = griff } }
    end
end

-- die Teilekiste der Suche: steht nur an dem Ort, an dem das Teil wirklich liegt
function R.fundkiste(s, slot, soll)
    local gem = s.gem
    if s.zustand ~= "etappe" or type(gem) ~= "table" or gem.art ~= "suche" or gem.ok or gem.ort == nil
        or JP.punkt == nil then return end
    local x, _, z, ry = JP.punkt(gem.ort, "stand")
    if x == nil then return end
    x, z = S.versatz(x, z, ry or 0, 0.4, -1.9)
    local key = "req:" .. slot .. ":fund"
    local o = { key = key, x = x, y = JP.hoehe(x, z), z = z, ry = ((ry or 0) + 12) % 360, radius = R.RADIUS,
        datei = R.AN and datei("kiste") or nil }
    if R.STELLEN then
        o.tastentext, o.run = text("hw_jr_kiste"), mitnehmen
        o.daten = { slot = slot, ort = gem.ort, etappe = s.etappe }
    end
    if o.datei ~= nil or o.run ~= nil then soll[key] = o end
end

-- ------------------------------------------------------------------ Gastplatz: die Zuchtwartin kommt auf den Hof

-- Verladestelle des groessten eigenen Stalls (mit Tieren): x, z, ry (Grad, Blick vom Stall weg) oder nil
function R.verladestelle(farmId)
    local system = g_currentMission ~= nil and g_currentMission.placeableSystem or nil
    local best, meiste = nil, 0
    for _, p in pairs(system ~= nil and system.placeables or {}) do
        pcall(function()
            local spec = p.spec_husbandryAnimals
            local t = spec ~= nil and spec.animalLoadingTrigger or nil
            if t == nil or t.triggerNode == nil or p:getOwnerFarmId() ~= farmId then return end
            local n = p:getNumOfAnimals()
            if n <= meiste then return end
            local x, _, z = getWorldTranslation(t.triggerNode)
            local rx, _, rz = getWorldTranslation(p.rootNode)
            local dx, dz = x - rx, z - rz
            local l = math.sqrt(dx * dx + dz * dz)
            if l < 0.1 then dx, dz, l = 0, 1, 1 end
            dx, dz = dx / l, dz / l
            best, meiste = { x = x + dx * R.GAST_M, z = z + dz * R.GAST_M, ry = math.deg(math.atan2(dx, dz)) % 360 }, n
        end)
    end
    if best == nil then return nil end
    return best.x, best.z, best.ry
end

-- laeuft ihr Vorhaben in der ersten Etappe oder steht die Stallpruefung an?
function R.gastZeit(data)
    for _, slot in ipairs({ "reihe", "fest" }) do
        local s = data[slot]
        if s ~= nil and s.zustand == "etappe" then
            local et, d = etappenDaten(s)
            if d ~= nil and d.wer == "zuchtwartin" and (s.etappe == 1 or (et ~= nil and et.pruefung == "stall")) then return true end
        end
    end
    return false
end

-- dieselbe Figur und dieselbe Ansprechstelle, nur an einem anderen Platz (sie steht nie doppelt da)
function R.gast(data, soll, farmId)
    if not R.GAST or not R.gastZeit(data) then return end
    local stelle = soll["platz:zuchtwartin"]
    if stelle == nil or stelle.modell ~= nil then return end      -- ohne Figur bleibt das Schild am Viehhandel
    local x, z, ry = R.verladestelle(farmId)
    if x == nil then return end
    local y = JP.hoehe(x, z)
    stelle.x, stelle.y, stelle.z, stelle.ry = x, y, z, ry
    for _, f in ipairs(JP.besuch ~= nil and JP.besuch.figuren or {}) do
        if f.key == "figur:zuchtwartin" then f.x, f.y, f.z, f.ry = x, y, z, ry end
    end
end

-- die angemeldete Stelle, z. B. R.stelle("req:reihe:griff") (auch zum Pruefen im Spiel)
function R.stelle(key) return S.objekte[key] end

S.quellen[#S.quellen + 1] = function(data, soll, farmId)
    R.gast(data, soll, farmId)
    if JP.schau == nil or JP.schau.sollListe == nil then return end
    local schau = JP.schau.sollListe()
    for _, slot in ipairs({ "reihe", "fest" }) do
        local s = data[slot]
        if s ~= nil then
            bestaetigen(s, slot)
            local q = schau["schau:" .. slot]
            if q ~= nil then R.beiwerk(s, slot, q, soll) end
            R.fundkiste(s, slot, soll)
        end
    end
end
