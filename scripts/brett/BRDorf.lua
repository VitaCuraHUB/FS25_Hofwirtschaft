-- FS25_Hofwirtschaft - Dorfbrett: das Dorfprojekt (KONZEPT-HOFMENUE 12.3).
-- Ein geschaffter Zettel bringt Material auf eine Baustelle der Karte: ein normaler fuer einen halben Bauzustand, ein
-- besonderer fuer einen ganzen. Nie mehr, als der laufende und der naechste Zustand noch brauchen; der Rest bleibt
-- als Guthaben (BR.s.dorf, wird mit dem Brett gespeichert). Die Baustelle verbaut das Material selbst, Geld fliesst
-- keines. Nur der Server legt Material, und nur an eine Baustelle, die keinem Hof gehoert.
-- Baustellen ueber configFileName; nach der ersten folgt die zweite. Alles ueber den Probebefehlen hinaus UNGETESTET.

local BR = HW.brett
local W = BR.WERTE

local PROJEKTE = {
    { id = "speicher", datei = "grainelevatormuseum" },
    { id = "schiff", datei = "playgroundmakership" },
}

local function baustelle(datei)
    local sys = g_currentMission ~= nil and g_currentMission.placeableSystem or nil
    for _, p in ipairs(sys ~= nil and sys.placeables or {}) do
        local s = p.spec_constructible
        if s ~= nil and s.stateMachine ~= nil and s.storage ~= nil and (s.stateIndex or 0) >= 1
            and string.find(string.lower(tostring(p.configFileName)), datei, 1, true) ~= nil
            and (p.getOwnerFarmId == nil or p:getOwnerFarmId() == 0) then
            return p
        end
    end
    return nil
end

local function brauchtMaterial(s, i)
    local st = s.stateMachine[i]
    return st ~= nil and st.inputs ~= nil and #st.inputs > 0
end

local function naechster(s, i)
    if s.stateTransitions ~= nil then return s.stateTransitions[i] end
    return s.stateMachine[i + 1] ~= nil and i + 1 or nil
end

-- Bauphase = welcher Zustand mit Materialbedarf gerade laeuft. Liefert phase, anzahl, fertig
local function phasen(s)
    local i, gesehen = s.startStateIndex or 1, {}
    local anzahl, davor, vorbei = 0, 0, false
    while i ~= nil and s.stateMachine[i] ~= nil and not gesehen[i] do
        gesehen[i] = true
        if i == s.stateIndex then vorbei, davor = true, anzahl end
        if brauchtMaterial(s, i) then anzahl = anzahl + 1 end
        i = naechster(s, i)
    end
    if not vorbei then return 1, anzahl, false end
    return math.min(davor + 1, anzahl), anzahl, davor >= anzahl
end

local function art(input)
    local ft = input.fillType
    if type(ft) == "table" then return ft.index end
    return ft or input.fillTypeIndex
end

-- das laufende Projekt: die erste Baustelle der Reihe, die es gibt und die nicht fertig ist
function BR.dorfProjekt()
    for _, pr in ipairs(PROJEKTE) do
        local p = baustelle(pr.datei)
        if p ~= nil then
            local phase, anzahl, fertig = phasen(p.spec_constructible)
            if anzahl > 0 and not fertig then return pr, p, phase, anzahl end
        end
    end
    return nil
end

local function dorf()
    BR.s.dorf = BR.s.dorf or {}
    BR.s.dorf.guthaben = BR.s.dorf.guthaben or 0
    return BR.s.dorf
end

-- S: Guthaben (in Bauzustaenden) in Material umsetzen, hoechstens was laufender und naechster Zustand noch brauchen
function BR.dorfLege()
    if not BR.laeuft() then return end
    local d = dorf()
    if d.guthaben <= 0 then return end
    local pr, p = BR.dorfProjekt()
    if pr == nil then return end
    local s = p.spec_constructible
    local lager = s.storage
    local frei = {}        -- was schon im Lager liegt und noch keinem Bedarf zugerechnet ist
    local gelegt = false
    local i, laufend = s.stateIndex, true
    for _ = 1, 2 do
        if i == nil or not brauchtMaterial(s, i) then break end
        local offen, groesst = {}, 0
        for _, input in ipairs(s.stateMachine[i].inputs) do
            local ft, voll = art(input), input.amount or 0
            if ft ~= nil and voll > 0 then
                local rest = voll
                if laufend and input.remainingAmount ~= nil then rest = math.max(0, input.remainingAmount) end
                frei[ft] = frei[ft] or (lager:getFillLevel(ft) or 0)
                local da = math.min(frei[ft], rest)
                frei[ft] = frei[ft] - da
                if rest - da > 0.5 and p:getConstructibleSupportsFillType(ft) then
                    offen[#offen + 1] = { ft = ft, menge = rest - da, voll = voll }
                    groesst = math.max(groesst, (rest - da) / voll)
                end
            end
        end
        local anteil = math.min(d.guthaben, groesst)
        local benutzt = 0
        for _, o in ipairs(offen) do
            local vorher = lager:getFillLevel(o.ft) or 0
            local neu = vorher + math.min(o.menge, anteil * o.voll)
            local platz = lager.capacities ~= nil and lager.capacities[o.ft] or nil
            if platz ~= nil then neu = math.min(neu, platz) end
            if neu > vorher then
                lager:setFillLevel(neu, o.ft)
                local mehr = (lager:getFillLevel(o.ft) or 0) - vorher
                if mehr > 0 then
                    gelegt = true
                    benutzt = math.max(benutzt, mehr / o.voll)
                end
            end
        end
        d.guthaben = d.guthaben - benutzt
        if d.guthaben < 0.001 then
            d.guthaben = 0
            break
        end
        i, laufend = naechster(s, i), false
    end
    if gelegt and p.raiseActive ~= nil then p:raiseActive() end
end

-- S: ein geschaffter Zettel (genau einmal, beim Abschluss)
function BR.dorfGutschrift(z)
    if not BR.laeuft() or BR.dorfProjekt() == nil then return end
    local d = dorf()
    d.guthaben = d.guthaben + (z.bes and W.dorfBesonders or W.dorfNormal)
    BR.dorfLege()
end

local function name(id) return "hw_brett_dorf_" .. id end

local function allen(key, eintrag, ...)
    for _, farmId in ipairs(BR.hoefe()) do
        local st = BR.hof(farmId)
        if st.anwesend ~= nil then
            if HW.heute ~= nil and HW.heute.post ~= nil then
                HW.heute.post(farmId, { text = key, args = { ... }, art = "quittung" })
            end
            local e = { monat = HW.month(), wert = 0 }
            for k, v in pairs(eintrag) do e[k] = v end
            table.insert(st.chronik, 1, e)
            while #st.chronik > W.chronikHoechstens do table.remove(st.chronik) end
            BR.melde(farmId)
        end
    end
end

-- andere Module: Funktionen fn(projektId), gerufen, wenn ein Dorfprojekt fertig wird
BR.dorfFertig = {}

-- S: Zustandswechsel melden (auch nach Neustart: der zuletzt gemeldete Stand liegt im Spielstand)
function BR.dorfTick()
    if not BR.laeuft() then return end
    local d = dorf()
    if d.id ~= nil then
        for _, pr in ipairs(PROJEKTE) do
            local p = pr.id == d.id and baustelle(pr.datei) or nil
            if p ~= nil then
                local phase, anzahl, fertig = phasen(p.spec_constructible)
                if fertig then
                    d.id, d.phase = nil, nil
                    allen("hw_brett_dorf_msg_fertig", { dorf = pr.id, fertig = true }, name(pr.id))
                    for _, fn in ipairs(BR.dorfFertig) do
                        local ok, err = pcall(fn, pr.id)
                        if not ok then HW.warnOnce("brett:dorfFertig", "Dorfprojekt fertig: " .. tostring(err)) end
                    end
                elseif phase > (d.phase or phase) then
                    d.phase = phase
                    allen("hw_brett_dorf_msg_phase", { dorf = pr.id, phase = phase, phasen = anzahl }, name(pr.id), phase,
                        anzahl)
                end
            end
        end
    end
    local pr, _, phase = BR.dorfProjekt()
    if pr ~= nil and pr.id ~= d.id then d.id, d.phase = pr.id, phase end
    BR.dorfLege()
end

-- S: fuer die Spieler-PCs (nur Schluessel und Zahlen)
function BR.dorfSicht()
    if not BR.laeuft() then return nil end
    local pr, p, phase, anzahl = BR.dorfProjekt()
    if pr == nil then return nil end
    local s = p.spec_constructible
    local fehlt = {}
    for _, input in ipairs(s.stateMachine[s.stateIndex].inputs or {}) do
        local ft = art(input)
        if ft ~= nil then
            local l = (input.remainingAmount or input.amount or 0) - (s.storage:getFillLevel(ft) or 0)
            -- auf 500 l aufgerundet: sonst aendert sich der Stand jede Minute
            if l > 0.5 then
                fehlt[#fehlt + 1] = { ware = BR.warenName(ft), l = math.ceil(l / 500) * 500 }
            end
        end
    end
    local x, z
    if p.rootNode ~= nil then
        local wx, _, wz = getWorldTranslation(p.rootNode)
        x, z = wx, wz
    end
    return { id = pr.id, phase = phase, phasen = anzahl, fehlt = fehlt, x = x, z = z }
end

-- ------------------------------------------------------------------ Anzeige (Spieler-PC)

local function T(key, ...) return HW.menu.cell({ key = key, ... }) end
local function zahl(n) return HW.menu.cell(n) end

-- der Satz auf jedem Zettel
function BR.dorfSatz(d)
    return { T("hw_brett_dorf_l"), T("hw_brett_dorf_zettel", T(name(d.id))) }
end

local function fehltText(d)
    local out = {}
    for _, f in ipairs(d.fehlt or {}) do
        out[#out + 1] = T("hw_brett_dorf_teil", HW.menu.cell("fillType_" .. tostring(f.ware)), HW.menu.tausender(f.l))
    end
    if #out == 0 then return T("hw_brett_dorf_nichts") end
    return table.concat(out, ", ")
end

-- Heute, AUF LANGE SICHT
function BR.dorfZeile(d)
    local ort = T(name(d.id))
    return { key = "hof:hwBrett:dorfprojekt", block = "lang", text = T("hw_brett_dorf_titel", ort),
        rechts = T("hw_brett_dorf_phase", zahl(d.phase), zahl(d.phasen)), ort = ort, x = d.x, z = d.z,
        blatt = {
            { T("hw_brett_l_was"), T("hw_brett_dorf_was_" .. d.id) },
            { T("hw_brett_dorf_l_weiter"), T("hw_brett_dorf_weiter") },
            { T("hw_brett_dorf_l_fehlt"), fehltText(d) },
            { T("hw_brett_dorf_l_selbst"), T("hw_brett_dorf_selbst") },
        } }
end
