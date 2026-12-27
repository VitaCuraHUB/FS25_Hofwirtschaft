-- FS25_Hofwirtschaft - Modul 2 Programme: Regeln "2" der Aufgaben (P2): Ziel, Messung der Flaeche, Praemie.
-- Nur Server. Gezaehlt wird die Flaeche, die GENAU die Leihmaschine bearbeitet - beim Schlepper das angehaengte
-- Geraet, auch wenn ein Helfer faehrt. Quelle: WorkArea.lua (Spiel): jede Arbeitsflaeche ruft ihre processingFunction
-- und bekommt die bearbeitete Flaeche in Pixeln zurueck. Die Funktion wird je Fahrzeug umhuellt, nie in der Klasse.
-- Im Spiel UNGETESTET. Nur ASCII.

PG = PG or {}
local unpack = unpack or table.unpack

PG.REGEL = "2"

-- Neue Regeln gelten nur fuer Zusagen, bei denen die Marke beim Angebot gesetzt wurde
function PG.istNeu(scheme)
    return scheme ~= nil and scheme.props ~= nil and scheme.props.regel == PG.REGEL
end

function PG.zielHa(farmId)
    return PGR.zielHa(PG.eigeneHa(farmId))
end

function PG.istAufgabe(scheme)
    local p = PG.progFuerIndex(scheme.schemeIndex)
    return p ~= nil and p.art == "auflage" and PG.istNeu(scheme) and scheme.props.frei ~= "1"
end

-- Ab 1.7.0 gibt es eine Aufgabe nur, wenn ihre Praemie mindestens AB_PRAEMIE bringt; sonst ist dasselbe Geraet
-- freies Testen. Nur Angebote, die beim Erzeugen die Marke "ab" bekommen haben (laufende und schon angebotene bleiben).
PG.AB_PRAEMIE = 1500

function PG.istFrei(farmId, scheme)
    local p = scheme ~= nil and scheme.props or {}
    if p.frei == "1" then return true end
    local ab = tonumber(p.ab)
    if ab == nil or not PG.istNeu(scheme) then return false end
    local ziel = tonumber(p.ziel) or PG.zielHa(farmId)
    return PGR.runden(ziel * (tonumber(p.praemieHa) or 0)) < ab
end

-- das Programm, wie es fuer diesen Hof gilt: eine Aufgabe unter der Grenze ist ein Geraetetest
function PG.progVon(farmId, scheme, prog)
    if prog == nil or prog.art ~= "auflage" or not PG.istFrei(farmId, scheme) then return prog end
    return setmetatable({ art = "test" }, { __index = prog })
end

-- Stand der Aufgabe: ha bearbeitet, Ziel in ha. Mehrere Arbeitsgaenge auf einmal (saeen und duengen) zaehlen nur
-- einmal: es gilt der groesste.
function PG.aufgabeStand(scheme)
    local run = PG.s.run[scheme.id]
    local ist = 0
    if run ~= nil and run.ha ~= nil then
        for _, ha in pairs(run.ha) do
            if ha > ist then ist = ha end
        end
    end
    return ist, tonumber(scheme.props.ziel) or PGR.NEU.zielMin
end

function PG.aufgabeGeschafft(scheme)
    local ist, soll = PG.aufgabeStand(scheme)
    return ist + 1e-6 >= soll
end

-- Praemie der geschafften Aufgabe, je Programm genau einmal. Gezahlt wird beim Ende (auch bei Rueckgabe oder Kauf).
function PG.praemieZahlen(scheme, stufe)
    if not HW.isServer() or not PG.istAufgabe(scheme) then return false end
    local run = PG.s.run[scheme.id]
    if run == nil or run.bezahlt or not PG.aufgabeGeschafft(scheme) then return false end
    run.bezahlt = true
    local _, ziel = PG.aufgabeStand(scheme)
    local betrag = PGR.runden(ziel * (tonumber(scheme.props.praemieHa) or 0))
    if betrag <= 0 then return false end
    local gebucht = HW.money.book(scheme.farmId, betrag, "pg_praemie")
    if gebucht <= 0 then return false end
    local z = PG.jahrZeile(scheme.farmId, HW.yearOf())
    z.praemie = z.praemie + gebucht
    PG.melde(scheme.farmId, stufe or "sammel", "hw_pgl_msg_praemie", scheme.props.titel or "", { geld = gebucht })
    return true
end

-- ------------------------------------------------------------------ Messung

PG.messUids = {}      -- uniqueId der Leihmaschine -> scheme.id (nur laufende Aufgaben)

local BALLEN_STANDARD = 3     -- Liter je qm Schwad, wenn das Spiel keinen Wert nennt

local function pixelZuHa(pixel)
    local ha = 0
    pcall(function() ha = MathUtil.areaToHa(pixel, g_currentMission:getFruitPixelsToSqm()) end)
    return ha
end

-- Die Presse meldet Liter statt Flaeche: ueber den Schwadertrag der Frucht zurueckrechnen
local function literZuHa(fill, liter)
    local jeQm = BALLEN_STANDARD
    pcall(function()
        for _, ft in pairs(g_fruitTypeManager.fruitTypes) do
            local w = ft.windrowFillType
            local idx = type(w) == "table" and w.index or w
            if idx == fill and (tonumber(ft.windrowLiterPerSqm) or 0) > 0 then jeQm = ft.windrowLiterPerSqm end
        end
    end)
    return liter / (jeQm * 10000)
end

-- Zu welchen Aufgaben gehoert die Arbeit dieses Geraets? Selbst Leihmaschine oder an einer haengend - haengt ein
-- Leihgeraet am Leih-Schlepper, zaehlt die Flaeche fuer beide (je Aufgabe einmal).
function PG.messZu(vehicle)
    local ids, gesehen = {}, {}
    local v, tiefe = vehicle, 0
    while v ~= nil and tiefe < 6 do
        local id = v.uniqueId ~= nil and PG.messUids[v.uniqueId] or nil
        if id ~= nil and not gesehen[id] then
            gesehen[id] = true
            ids[#ids + 1] = id
        end
        local zug = nil
        pcall(function() zug = v.getAttacherVehicle ~= nil and v:getAttacherVehicle() or nil end)
        v, tiefe = zug, tiefe + 1
    end
    return ids
end

function PG.messBuchen(vehicle, workArea, wert)
    local ids = PG.messZu(vehicle)
    if #ids == 0 then return end
    local fn = workArea.functionName or "arbeit"
    local ha
    if fn == "processBalerArea" then
        ha = literZuHa(vehicle.spec_baler ~= nil and vehicle.spec_baler.fillEffectType or nil, wert)
    elseif fn == "processPickupCutterArea" then
        -- Aufnahme-Vorsatz (Haecksler, Drescher im Schwad): keine Flaeche, nur die Liter dieses Augenblicks
        local spec = vehicle.spec_cutter
        local liter = spec ~= nil and spec.workAreaParameters ~= nil and tonumber(spec.workAreaParameters.lastLiters) or 0
        ha = literZuHa(spec ~= nil and spec.currentInputFillType or nil, liter)
    elseif fn == "processCutterArea" then
        -- Schneidwerk meldet die Summe aller seiner Arbeitsflaechen dieses Augenblicks: nur den Zuwachs nehmen
        local jetzt = g_currentMission.time or 0
        local alt = vehicle.hwCutter
        local neu = wert
        if alt ~= nil and alt.t == jetzt and wert >= alt.a then neu = wert - alt.a end
        vehicle.hwCutter = { t = jetzt, a = wert }
        ha = pixelZuHa(neu)
    else
        ha = pixelZuHa(wert)
    end
    if ha <= 0 then return end
    for _, id in ipairs(ids) do
        local run = PG.s.run[id]
        if run ~= nil then
            run.ha = run.ha or {}
            run.ha[fn] = (run.ha[fn] or 0) + ha
        end
    end
end

-- Wender und Schwader melden Breite mal Fahrweg (Quadratmeter, auch ohne Heu) - das waere Flaeche fuers Spazierenfahren
local OHNE_ERTRAG = { processTedderArea = true, processWindrowerArea = true }

local function zaehltNicht(fn)
    return type(fn) ~= "string" or OHNE_ERTRAG[fn] == true or string.find(fn, "RidgeMarker", 1, true) ~= nil or string.find(fn, "Drop", 1, true) ~= nil
end

local function huellen(vehicle)
    local spec = vehicle.spec_workArea
    if spec == nil or type(spec.workAreas) ~= "table" then return end
    for _, wa in pairs(spec.workAreas) do
        if not wa.hwMess and type(wa.processingFunction) == "function" and not zaehltNicht(wa.functionName) then
            wa.hwMess = true
            local orig = wa.processingFunction
            wa.processingFunction = function(veh, workArea, dt)
                local a, b = orig(veh, workArea, dt)
                if type(a) == "number" and a > 0 and next(PG.messUids) ~= nil and HW.isServer() then
                    local ok, err = pcall(PG.messBuchen, veh, workArea, a)
                    if not ok then HW.warnOnce("pg:mess", "Flaechenmessung: " .. tostring(err)) end
                end
                return a, b
            end
        end
    end
end

local function baum(vehicle, gesehen, tiefe)
    if vehicle == nil or gesehen[vehicle] or tiefe > 6 then return end
    gesehen[vehicle] = true
    huellen(vehicle)
    local dran = nil
    pcall(function() dran = vehicle.getAttachedImplements ~= nil and vehicle:getAttachedImplements() or nil end)
    for _, impl in pairs(dran or {}) do
        if type(impl) == "table" then baum(impl.object, gesehen, tiefe + 1) end
    end
end

-- Leihmaschinen der laufenden Aufgaben und alles daran umhuellen (Anhaengen geht jederzeit)
function PG.messScan()
    if not HW.isServer() then return end
    local uids, fahrzeuge = {}, {}
    for _, a in ipairs(PG.alleAktiven()) do
        if a.prog.art == "auflage" and PG.istNeu(a.scheme) then
            for _, v in ipairs(a.scheme.vehicles or {}) do
                if v.uniqueId ~= nil then
                    uids[v.uniqueId] = a.scheme.id
                    fahrzeuge[#fahrzeuge + 1] = v
                end
            end
        end
    end
    PG.messUids = uids
    local gesehen = {}
    for _, v in ipairs(fahrzeuge) do baum(v, gesehen, 0) end
end

-- einmal melden, sobald das Ziel erreicht ist
function PG.zielPruefen()
    for _, a in ipairs(PG.alleAktiven()) do
        local run = PG.s.run[a.scheme.id]
        if run ~= nil and not run.gemeldet and PG.istAufgabe(a.scheme) and PG.aufgabeGeschafft(a.scheme) then
            run.gemeldet = true
            PG.melde(a.scheme.farmId, "hinweis", "hw_pgl_msg_geschafft", a.scheme.props.titel or "")
        end
    end
end

PG.messRest = 0
function PG.messTick(dt)
    PG.messRest = PG.messRest + (dt or 0)
    if PG.messRest < 1000 then return end
    PG.messRest = 0
    if HW.state() ~= "normal" then return end
    local ok, err = pcall(function()
        PG.messScan()
        PG.zielPruefen()
        -- besetzte Leihgeraete gleich nach dem Aussteigen abholen, nicht erst zur vollen Stunde
        for _, e in pairs(PG.s.leih) do
            if e.wartet then
                PG.leihAbholen()
                break
            end
        end
    end)
    if not ok then HW.warnOnce("pg:messtick", "Flaechenmessung: " .. tostring(err)) end
end
