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
PG.messHof = {}       -- scheme.id -> Hof der Aufgabe
PG.messFahrzeuge = {}

-- Gemessen wird in scripts/core/HWFlaeche.lua (dieselbe Messung wie am Dorfbrett). Die Aufgabe nimmt davon nur,
-- was die Leihmaschine auf EIGENEM Land des Hofs geschafft hat: Lohnauftraege auf fremden Feldern zaehlen nicht.
-- Schon gezaehlte Flaeche bleibt (laufende Zusagen behalten ihren Stand).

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

function PG.messZuordnen(vehicle, workArea, ha, ort)
    local fn = workArea.functionName or "arbeit"
    for _, id in ipairs(PG.messZu(vehicle)) do
        local run = PG.s.run[id]
        local hof = PG.messHof[id]
        -- besitzer nil: das Spiel kann nicht sagen, wessen Land das ist - dann zaehlt es wie bisher
        if run ~= nil and (ort == nil or ort.besitzer == nil or hof == nil or ort.besitzer == hof) then
            run.ha = run.ha or {}
            run.ha[fn] = (run.ha[fn] or 0) + ha
        end
    end
end

function PG.messBuchen(vehicle, workArea, wert)
    if #PG.messZu(vehicle) == 0 then return end
    local ha = HW.flaeche.ha(vehicle, workArea, wert)
    if ha > 0 then PG.messZuordnen(vehicle, workArea, ha, HW.flaeche.ort(vehicle, workArea)) end
end

HW.flaeche.anmelden("pg", {
    fahrzeuge = function() return PG.messFahrzeuge end,
    buchen = function(vehicle, workArea, _, ha, ort)
        if next(PG.messUids) ~= nil then PG.messZuordnen(vehicle, workArea, ha, ort) end
    end,
})

-- Leihmaschinen der laufenden Aufgaben und alles daran umhuellen (Anhaengen geht jederzeit)
function PG.messScan()
    if not HW.isServer() then return end
    local uids, hoefe, fahrzeuge = {}, {}, {}
    for _, a in ipairs(PG.alleAktiven()) do
        if a.prog.art == "auflage" and PG.istNeu(a.scheme) then
            hoefe[a.scheme.id] = a.scheme.farmId
            for _, v in ipairs(a.scheme.vehicles or {}) do
                if v.uniqueId ~= nil then
                    uids[v.uniqueId] = a.scheme.id
                    fahrzeuge[#fahrzeuge + 1] = v
                end
            end
        end
    end
    PG.messUids, PG.messHof, PG.messFahrzeuge = uids, hoefe, fahrzeuge
    HW.flaeche.scan()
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
