-- FS25_Hofwirtschaft - Dorfbrett: Arbeit auf dem Feld, im Wald und im Dorf (nur Server).
-- Felder, Geraete, Baeume, Zaun, Vorrat und die Messung von Flaeche, Ballen, Baeumen und Orten.
-- Flaechen kommen aus scripts/core/HWFlaeche.lua. Jeder Zugriff geschuetzt. UNGETESTET im Spiel.

local BR = HW.brett
local W = BR.WERTE

local GRAS = { GRASS = true, MEADOW = true }

local function lies(was, fn, ...)
    local ok, a = pcall(fn, ...)
    if not ok then
        HW.warnOnce("brett:arbeit:" .. was, "Dorfbrett, " .. was .. ": " .. tostring(a))
        return nil
    end
    return a
end

-- ------------------------------------------------------------------ Felder

local function fruchtInfo(index)
    if index == nil or g_fruitTypeManager == nil then return nil end
    local desc = nil
    if g_fruitTypeManager.getFruitTypeByIndex ~= nil then desc = g_fruitTypeManager:getFruitTypeByIndex(index) end
    if desc ~= nil and desc.name ~= nil then return desc end
    local fill = g_fruitTypeManager:getFillTypeByFruitTypeIndex(index)
    if fill ~= nil and fill.name ~= nil then return { name = fill.name } end
    return nil
end

-- Zustand eines Felds: was das Dorfbrett daran sehen kann
function BR.feldInfo(field)
    local st = field.fieldState or {}
    local desc = fruchtInfo(st.fruitTypeIndex)
    local name = desc ~= nil and desc.name ~= "UNKNOWN" and desc.name or nil
    local wachs = tonumber(st.growthState) or 0
    local stoppel = name ~= nil and desc.cutState ~= nil and desc.cutState > 0 and wachs == desc.cutState
    local x, z = 0, 0
    if field.getCenterOfFieldWorldPosition ~= nil then x, z = field:getCenterOfFieldWorldPosition()
    elseif field.posX ~= nil then x, z = field.posX, field.posZ end
    return {
        land = field.farmland.id, ha = tonumber(field.areaHa) or 0, frucht = name, x = x, z = z,
        gras = name ~= nil and GRAS[name] == true,
        zwischen = desc ~= nil and desc.isCatchCrop == true,
        stoppel = stoppel == true,
        frei = name == nil or stoppel == true,
        gesaet = name ~= nil and not stoppel and wachs >= 1 and wachs <= 2,
        bewuchs = name ~= nil,
        steine = (tonumber(st.stoneLevel) or 0) > 0,
        unkraut = (tonumber(st.weedState) or 0) > 0,
        kalk = st.limeLevel == 0,
        duengen = name ~= nil and not stoppel and (tonumber(st.sprayLevel) or 2) < 2,
    }
end

function BR.felder(farmId)
    local out = {}
    for _, field in pairs((g_fieldManager or {}).fields or {}) do
        local land = field.farmland
        if land ~= nil and g_farmlandManager ~= nil and g_farmlandManager:getFarmlandOwner(land.id) == farmId then
            local f = lies("feld", BR.feldInfo, field)
            if f ~= nil and f.ha > 0 then out[#out + 1] = f end
        end
    end
    table.sort(out, function(a, b) return a.land < b.land end)
    return out
end

-- Groesse, bis zu der ein Stueck Land zaehlt: das Feld darauf, sonst das ganze Grundstueck. nil = unbekannt
function BR.capVon(land)
    for _, field in pairs((g_fieldManager or {}).fields or {}) do
        if field.farmland ~= nil and field.farmland.id == land and (tonumber(field.areaHa) or 0) > 0 then return field.areaHa end
    end
    local fm = g_farmlandManager
    local fl = fm ~= nil and fm.getFarmlandById ~= nil and fm:getFarmlandById(land) or nil
    local ha = fl ~= nil and tonumber(fl.areaHa) or nil
    if ha ~= nil and ha > 0 then return ha end
    return nil
end

-- ------------------------------------------------------------------ Geraete

local SPEC = { walze = "spec_roller", striegel = "spec_weeder", steine = "spec_stonePicker", grubber = "spec_cultivator",
    pflug = "spec_plow", mulch = "spec_mulcher", saat = "spec_sowingMachine", mahd = "spec_mower", presse = "spec_baler" }

local function kann(v, ware)
    local index = g_fillTypeManager:getFillTypeIndexByName(ware)
    if index == nil or v.spec_fillUnit == nil or v.getFillUnitSupportsFillType == nil then return false end
    for i in pairs(v.spec_fillUnit.fillUnits or {}) do
        if v:getFillUnitSupportsFillType(i, index) then return true end
    end
    return false
end

-- welche Arbeiten die eigenen Fahrzeuge koennen
function BR.geraete(farmId)
    local out = {}
    local sys = g_currentMission ~= nil and g_currentMission.vehicleSystem or nil
    for _, v in pairs(sys ~= nil and sys.vehicles or {}) do
        if v.ownerFarmId == farmId and v.propertyState ~= (VehiclePropertyState or {}).MISSION then
            lies("geraet", function()
                for art, spec in pairs(SPEC) do if v[spec] ~= nil then out[art] = true end end
                if v.spec_baleWrapper ~= nil or v.spec_inlineWrapper ~= nil then out.wickler = true end
                if v.spec_manureSpreader ~= nil then out.duengen = true end
                if v.spec_sprayer ~= nil then
                    if kann(v, "FERTILIZER") or kann(v, "LIQUIDFERTILIZER") or kann(v, "LIQUIDMANURE") then out.duengen = true end
                    if kann(v, "LIME") then out.kalk = true end
                end
            end)
        end
    end
    return out
end

-- ------------------------------------------------------------------ Baeume

local function stehend(node)
    return node ~= nil and node ~= 0 and getHasClassId(node, ClassIds.MESH_SPLIT_SHAPE) and getSplitType(node) ~= 0
        and getRigidBodyType(node) == RigidBodyType.STATIC and not getIsSplitShapeSplit(node)
end

local function eigenerPunkt(farmId, x, z)
    local fm = g_farmlandManager
    if fm == nil or fm.getFarmlandIdAtWorldPosition == nil then return false end
    local land = fm:getFarmlandIdAtWorldPosition(x, z)
    return land ~= nil and fm:getFarmlandOwner(land) == farmId
end
BR.eigenerPunkt = eigenerPunkt

local function kreis(x, z, radius, ziel, statik, dynamik)
    if overlapSphere == nil or CollisionFlag == nil then return false end
    local y = 0
    if getTerrainHeightAtWorldPos ~= nil and g_terrainNode ~= nil then y = getTerrainHeightAtWorldPos(g_terrainNode, x, 0, z) end
    overlapSphere(x, y, z, radius, "onFund", ziel, CollisionFlag.TREE, dynamik, statik, true, false)
    return true
end

-- stehende Baeume auf eigenem Land (hoechstens bis 20 gezaehlt). Ohne die Spielfunktion: 0
function BR.baeume(farmId)
    local fm = g_farmlandManager
    if fm == nil or fm.getFarmlands == nil then return 0 end
    local gesehen, n = {}, 0
    local ziel = { onFund = function(_, node)
        if not gesehen[node] and stehend(node) then
            local x, _, z = getWorldTranslation(node)
            if eigenerPunkt(farmId, x, z) then
                gesehen[node], n = true, n + 1
            end
        end
        return n < 20
    end }
    for _, fl in pairs(fm:getFarmlands() or {}) do
        if n < 20 and fm:getFarmlandOwner(fl.id) == farmId and fl.xWorldPos ~= nil then
            local radius = math.min(400, math.sqrt((tonumber(fl.areaHa) or 1) * 10000 / math.pi) * 1.5)
            lies("baeume", kreis, fl.xWorldPos, fl.zWorldPos, radius, ziel, true, false)
        end
    end
    return n
end

-- steht an der Stelle noch ein gepflanzter Baum?
function BR.baumSteht(x, z)
    local data = g_treePlantManager ~= nil and g_treePlantManager.treesData or nil
    if data == nil then return false end
    for _, liste in ipairs({ data.growingTrees or {}, data.splitTrees or {} }) do
        for _, t in pairs(liste) do
            if t.x ~= nil and math.abs(t.x - x) < 1 and math.abs(t.z - z) < 1
                and (entityExists == nil or t.node == nil or entityExists(t.node)) then return true end
        end
    end
    return false
end

-- ------------------------------------------------------------------ Zaun

-- Laenge aller Zaunstuecke eines Stalls in Metern, nil = kein Zaun
function BR.zaunLaenge(p)
    if p.spec_husbandryFence == nil then return nil end
    local fence = p.spec_husbandryFence.fence
    if fence == nil and p.getFence ~= nil then fence = p:getFence() end
    if fence == nil then return nil end
    local teile = fence.getSegments ~= nil and fence:getSegments() or fence.segments
    local m = 0
    for _, s in ipairs(teile or {}) do
        if s.getStartPos ~= nil and s.getEndPos ~= nil then
            local ax, _, az = s:getStartPos()
            local bx, _, bz = s:getEndPos()
            if ax ~= nil and bx ~= nil then m = m + math.sqrt((bx - ax) ^ 2 + (bz - az) ^ 2) end
        end
    end
    return m
end

function BR.zaunHof(farmId)
    local m, da = 0, false
    for _, p in ipairs(BR.placeables(farmId)) do
        local l = lies("zaun", BR.zaunLaenge, p)
        if l ~= nil then m, da = m + l, true end
    end
    return da and m or nil
end

-- Groesste Zaunlaenge je Monat merken, auch ohne Zettel: vorher abreissen und wieder aufbauen zaehlt nicht
function BR.zaunMerken(farmId)
    local m = BR.zaunHof(farmId)
    if m == nil then return nil end
    local st, monat = BR.hof(farmId), HW.month()
    if m > (st.zaunMax[monat] or 0) then st.zaunMax[monat] = m end
    return m
end

-- Ausgangswert beim Annehmen: jetzige oder laengste Laenge der letzten zwoelf Monate
function BR.zaunStart(farmId)
    local m = BR.zaunMerken(farmId) or 0
    local monat = HW.month()
    for wann, l in pairs(BR.hof(farmId).zaunMax) do
        if wann > monat - 12 then m = math.max(m, l) end
    end
    return m
end

-- ------------------------------------------------------------------ Vorrat

-- eigene Ballen der Karte
local function ballen(farmId, t)
    local system = g_currentMission ~= nil and g_currentMission.itemSystem or nil
    for _, o in pairs(system ~= nil and system.itemsToSave or {}) do
        local b = o.item or o
        if b.fillType ~= nil and (b.fillLevel or 0) > 0 and (b.ownerFarmId == farmId) then
            local name = BR.warenName(b.fillType)
            if name ~= nil then t[name] = (t[name] or 0) + b.fillLevel end
        end
    end
end

-- Fahrsilos: alles darin zaehlt als Silage, auch was noch nicht vergoren ist
local function fahrsilos(farmId, t)
    for _, p in ipairs(BR.placeables(farmId)) do
        local silos = {}
        if p.spec_bunkerSilo ~= nil then silos[1] = p.spec_bunkerSilo.bunkerSilo end
        for _, b in ipairs(p.spec_multiBunkerSilo ~= nil and p.spec_multiBunkerSilo.bunkerSilos or {}) do silos[#silos + 1] = b end
        for _, b in ipairs(silos) do
            local name = BR.warenName(b.outputFillType)
            if name ~= nil and (b.fillLevel or 0) > 0 then t[name] = (t[name] or 0) + b.fillLevel end
        end
    end
end

-- alles, was der Hof von den Waren hat: Lager, Fahrsilos, Staelle, Ballen, Paletten, Anhaenger.
-- Zweiter Wert: wie viel davon in Ballen liegt. Auf den Boden gekippte Haufen sind nicht dabei.
function BR.vorrat(farmId, waren)
    local t = BR.lagerBestand(farmId)
    lies("fahrsilo", fahrsilos, farmId, t)
    local sys = g_currentMission ~= nil and g_currentMission.vehicleSystem or nil
    for _, v in pairs(sys ~= nil and sys.vehicles or {}) do
        if v.ownerFarmId == farmId and not HW.vehicles.istPalette(v) and v.spec_fillUnit ~= nil then
            for _, u in pairs(v.spec_fillUnit.fillUnits or {}) do
                local name = BR.warenName(u.fillType)
                if name ~= nil and (u.fillLevel or 0) > 0 then t[name] = (t[name] or 0) + u.fillLevel end
            end
        end
    end
    local inBallen = {}
    lies("ballen", ballen, farmId, inBallen)
    local n, b = 0, 0
    for _, ware in ipairs(waren) do
        n, b = n + (t[ware] or 0) + (inBallen[ware] or 0), b + (inBallen[ware] or 0)
    end
    return n, b
end

-- ------------------------------------------------------------------ Flaeche

local function flaechenTeile(farmId)
    local out = {}
    for _, z in ipairs(BR.laufende(farmId)) do
        for _, t in ipairs(z.teile) do
            if t.art == "flaeche" or t.art == "ballen" or (t.art == "bestand") then out[#out + 1] = { z = z, t = t } end
        end
    end
    return out
end

-- t.je: ha je Land, bei arbeit "*" je Land und Arbeit ("3|walze"): jedes davon hoechstens einmal die Feldgroesse
function BR.flaecheStand(t)
    local n = 0
    for schluessel, ha in pairs(t.je or {}) do
        local land = string.match(tostring(schluessel), "^([^|]*)")
        local cap = BR.capVon(tonumber(land) or land)
        n = n + (cap ~= nil and math.min(ha, cap) or ha)
    end
    return math.min(t.ziel, n)
end

-- Arbeit fuer "*" (jede Feldarbeit ausser Pressen): dazu Ernte und Pflanzenschutz, die sonst keinen Namen haben
local OHNE_NAMEN = { processCutterArea = "ernte", processPickupCutterArea = "ernte", processSprayerArea = "spritzen" }

local function jedeArbeit(workArea, arbeit)
    if arbeit == "ballen" then return nil end
    return arbeit or OHNE_NAMEN[workArea ~= nil and workArea.functionName or ""]
end

-- eine Arbeit auf dem Feld: nur eigenes Land, je Feld hoechstens einmal die Feldgroesse
function BR.gearbeitet(vehicle, workArea, arbeit, ha, ort)
    if not BR.gestartet or not BR.laeuft() or ort == nil then return end
    local werk = jedeArbeit(workArea, arbeit)
    if arbeit == nil and werk == nil then return end
    local farmId = nil
    if vehicle.getOwnerFarmId ~= nil then farmId = vehicle:getOwnerFarmId() else farmId = vehicle.ownerFarmId end
    -- besitzer nil (Spiel kann es nicht sagen): hier nie zaehlen
    if farmId == nil or ort.besitzer ~= farmId or not HW.vehicles.isRealFarm(farmId) then return end
    if arbeit == "ballen" then BR.pressZeit[farmId] = g_currentMission.time or 0 end
    for _, e in ipairs(flaechenTeile(farmId)) do
        local t = e.t
        if t.art == "bestand" and arbeit == "mahd" then
            t.mahd = (t.mahd or 0) + ha
        elseif t.art == "bestand" and arbeit == "ballen" then
            t.gepresst = true
        elseif t.art == "flaeche" and t.arbeit == "*" and werk ~= nil and (t.land == nil or t.land == ort.land) then
            local feld = tostring(ort.land) .. "|" .. werk
            t.je = t.je or {}
            t.je[feld] = (t.je[feld] or 0) + ha
            t.stand = math.max(t.stand or 0, BR.flaecheStand(t))
            BR.geprueft(farmId, e.z)
        elseif t.art == "flaeche" and t.arbeit == arbeit and (t.land == nil or t.land == ort.land) then
            local passt = true
            if t.zwischen then
                local ft = HW.flaeche.saatgut(vehicle)
                local desc = ft ~= nil and g_fruitTypeManager.getFruitTypeByName ~= nil and g_fruitTypeManager:getFruitTypeByName(ft) or nil
                passt = desc ~= nil and desc.isCatchCrop == true
            end
            if passt then
                local land = tostring(ort.land)
                t.je = t.je or {}
                t.je[land] = (t.je[land] or 0) + ha
                if BR.amMonatsende(e.z) then BR.gemessen(farmId, ort.land) end
                t.stand = math.max(t.stand or 0, BR.flaecheStand(t))
                BR.geprueft(farmId, e.z)
            end
        end
    end
    if arbeit == "mahd" then BR.hof(farmId).gemaeht[tostring(ort.land)] = HW.month() end
end

-- Haken fuer Monatsbedingungen (F18): nichts zu tun ausser vormerken
function BR.gemessen(farmId) BR.schmutzig[farmId] = true end

-- Fahrzeuge aller Hoefe, die gerade einen Zettel mit Feldarbeit haben. Im Mai und Juni dazu jedes Maehwerk,
-- auch ohne Zettel: die erste Mahd wird fuer den zweiten Schnitt (T11) nur vorgemerkt
function BR.flaechenFahrzeuge()
    local out = {}
    if not BR.gestartet or not BR.laeuft() then return out end
    local will = {}
    for _, farmId in ipairs(BR.hoefe()) do
        if #flaechenTeile(farmId) > 0 then will[farmId] = true end
    end
    local kal = HW.monthOfYear(HW.month())
    local frueh = kal == 5 or kal == 6
    if next(will) == nil and not frueh then return out end
    local sys = g_currentMission.vehicleSystem
    for _, v in pairs(sys ~= nil and sys.vehicles or {}) do
        if will[v.ownerFarmId] or (frueh and v.spec_mower ~= nil and HW.vehicles.isRealFarm(v.ownerFarmId)) then
            out[#out + 1] = v
        end
    end
    return out
end

-- ------------------------------------------------------------------ Ballen

-- S: Spielstatistik "baleCount" / "wrappedBales". Gepresste Ballen nur, wenn die Presse eben auf eigenem Land war.
function BR.ballen(farmId, art, zahl)
    local jetzt = g_currentMission.time or 0
    for _, z in ipairs(BR.laufende(farmId)) do
        for _, t in ipairs(z.teile) do
            if t.art == art then
                local eigen = art ~= "ballen" or (BR.pressZeit[farmId] ~= nil and jetzt - BR.pressZeit[farmId] <= W.ballenNach)
                if eigen then
                    t.stand = math.min(t.ziel, (t.stand or 0) + zahl)
                    BR.geprueft(farmId, z)
                end
            end
        end
    end
end

-- ------------------------------------------------------------------ Baeume pflanzen und faellen

-- S: ein Setzling wurde gepflanzt
function BR.gepflanzt(x, z)
    if not BR.gestartet or not BR.laeuft() then return end
    local fm = g_farmlandManager
    if fm == nil or fm.getFarmlandIdAtWorldPosition == nil then return end
    local land = fm:getFarmlandIdAtWorldPosition(x, z)
    local farmId = land ~= nil and fm:getFarmlandOwner(land) or 0
    if not HW.vehicles.isRealFarm(farmId) then return end
    -- je Baum zaehlt ein Zettel, das Dorf zuerst. Ist sein Teil schon voll, darf noch ein fremder zaehlen
    local dorfSatt = false
    for _, zettel in ipairs(BR.laufende(farmId)) do
        for _, t in ipairs(zettel.teile) do
            local darf = zettel.fremd == nil and not dorfSatt or zettel.fremd ~= nil and (t.stand or 0) < t.ziel
            if t.art == "pflanz" and darf then
                local voll = (t.stand or 0) >= t.ziel
                t.orte = t.orte or {}
                local doppelt = false
                for _, p in ipairs(t.orte) do
                    if math.abs(p[1] - x) < 1 and math.abs(p[2] - z) < 1 then doppelt = true break end
                end
                if not doppelt then
                    t.orte[#t.orte + 1] = { math.floor(x * 10 + 0.5) / 10, math.floor(z * 10 + 0.5) / 10 }
                    t.stand = math.min(t.ziel, (t.stand or 0) + 1)
                    if zettel.kid == "F21" then
                        local wald = BR.hof(farmId).patenwald
                        wald[#wald + 1] = t.orte[#t.orte]
                    end
                    BR.geprueft(farmId, zettel)
                end
                if not voll then return end
                dorfSatt = true
            end
        end
    end
end

-- S: ein stehender Baum wird gefaellt (vor oder nach dem Schnitt). Je Baum einmal.
function BR.gefaellt(shape, x, z)
    if not BR.gestartet or not BR.laeuft() or shape == nil or BR.gefallen[shape] then return end
    local fm = g_farmlandManager
    if fm == nil or fm.getFarmlandIdAtWorldPosition == nil then return end
    local land = fm:getFarmlandIdAtWorldPosition(x, z)
    local farmId = land ~= nil and fm:getFarmlandOwner(land) or 0
    if not HW.vehicles.isRealFarm(farmId) then return end
    local dorfSatt = false
    for _, zettel in ipairs(BR.laufende(farmId)) do
        for _, t in ipairs(zettel.teile) do
            local darf = zettel.fremd == nil and not dorfSatt or zettel.fremd ~= nil and (t.stand or 0) < t.ziel
            if t.art == "faellen" and darf then
                BR.gefallen[shape] = true
                if (t.stand or 0) < t.ziel then
                    t.stand = math.min(t.ziel, (t.stand or 0) + 1)
                    BR.geprueft(farmId, zettel)
                    return
                end
                dorfSatt = true
            end
        end
    end
end

-- steht der Knoten als Baum? (fuer die Haken)
function BR.istBaum(shape)
    local ok, ja = pcall(function()
        return shape ~= nil and shape ~= 0 and (entityExists == nil or entityExists(shape)) and stehend(shape)
    end)
    return ok and ja == true
end

-- ------------------------------------------------------------------ Orte

local function fahrzeugeBei(farmId, x, z, radius)
    local out, spieler = {}, false
    local sys = g_currentMission ~= nil and g_currentMission.vehicleSystem or nil
    for _, v in pairs(sys ~= nil and sys.vehicles or {}) do
        if v.ownerFarmId == farmId and v.rootNode ~= nil then
            local vx, _, vz = getWorldTranslation(v.rootNode)
            if (vx - x) ^ 2 + (vz - z) ^ 2 <= radius * radius then
                out[#out + 1] = v
                -- jemand sitzt drin: AutoDrive allein zaehlt nicht
                if v.getIsControlled ~= nil and v:getIsControlled() then spieler = true end
            end
        end
    end
    return out, spieler
end

-- Ladung an der Stelle abgeben: sie wird vom Anhaenger und von den Paletten genommen
local function ladung(farmId, t, fahrzeuge)
    local waren = {}
    for _, w in ipairs(t.waren or {}) do waren[w] = true end
    -- selbst zugekaufte Ware zaehlt nicht (und wird dann auch nicht genommen)
    local st, frei = BR.hof(farmId), {}
    for w in pairs(waren) do
        local k = st.gekauft[w]
        if k ~= nil and HW.month() - k.monat <= 3 then
            local da = 0
            for _, v in ipairs(fahrzeuge) do
                for _, u in pairs(v.spec_fillUnit ~= nil and v.spec_fillUnit.fillUnits or {}) do
                    if BR.warenName(u.fillType) == w then da = da + (u.fillLevel or 0) end
                end
            end
            frei[w] = math.max(0, da - k.l)
        end
    end
    local genommen = 0
    for _, v in ipairs(fahrzeuge) do
        if v.spec_fillUnit ~= nil and v.addFillUnitFillLevel ~= nil then
            for i, u in pairs(v.spec_fillUnit.fillUnits or {}) do
                local rest = t.ziel - (t.stand or 0)
                local name = BR.warenName(u.fillType)
                if rest > 0.5 and name ~= nil and waren[name] and (u.fillLevel or 0) > 0.5 then
                    local menge = math.min(rest, u.fillLevel, frei[name] or u.fillLevel)
                    if frei[name] ~= nil then frei[name] = frei[name] - menge end
                    v:addFillUnitFillLevel(farmId, i, -menge, u.fillType, ToolType ~= nil and ToolType.UNDEFINED or nil, nil)
                    t.stand, genommen = (t.stand or 0) + menge, genommen + menge
                end
            end
        end
    end
    return genommen > 0
end

-- ein liegender, gefaellter Stamm (schwer genug)
local function liegt(node)
    return getHasClassId(node, ClassIds.MESH_SPLIT_SHAPE) and getSplitType(node) ~= 0 and getIsSplitShapeSplit(node)
        and getRigidBodyType(node) == RigidBodyType.DYNAMIC and (getMass == nil or getMass(node) >= W.stammAb)
end

-- Stellen der Staemme, die beim Annehmen schon daliegen (Knotennummern ueberleben das Speichern nicht)
function BR.liegendeStaemme(x, z, radius)
    local out = {}
    local ziel = { onFund = function(_, node)
        if liegt(node) then
            local sx, _, sz = getWorldTranslation(node)
            out[#out + 1] = { math.floor(sx * 10 + 0.5) / 10, math.floor(sz * 10 + 0.5) / 10 }
        end
        return true
    end }
    lies("staemme", kreis, x, z, radius, ziel, false, true)
    return out
end

-- mitgebracht: lag beim Annehmen nicht da und liegt jetzt bei einem Fahrzeug oder Anhaenger des Hofs
local function mitgebracht(node, lag, fahrzeuge)
    local x, _, z = getWorldTranslation(node)
    for _, p in ipairs(lag or {}) do
        if (p[1] - x) ^ 2 + (p[2] - z) ^ 2 <= 1 then return false end
    end
    for _, v in ipairs(fahrzeuge) do
        local vx, _, vz = getWorldTranslation(v.rootNode)
        if (vx - x) ^ 2 + (vz - z) ^ 2 <= W.stammNah * W.stammNah then return true end
    end
    return false
end

-- die mitgebrachten Staemme werden angenommen und sind dann weg, je Stamm +1
local function stamm(t, x, z, radius, fahrzeuge)
    local weg, genommen = {}, false
    while (t.stand or 0) < t.ziel do
        local fund = nil
        local ziel = { onFund = function(_, node)
            if fund == nil and not weg[node] and liegt(node) and mitgebracht(node, t.lag, fahrzeuge) then fund = node end
            return fund == nil
        end }
        if not kreis(x, z, radius, ziel, false, true) or fund == nil then break end
        weg[fund] = true
        if g_currentMission.removeKnownSplitShape ~= nil then g_currentMission:removeKnownSplitShape(fund) end
        delete(fund)
        t.stand, genommen = (t.stand or 0) + 1, true
    end
    return genommen
end

-- ------------------------------------------------------------------ Ballen an einem Ort

-- alle Ballen der Karte im Umkreis: { { ballen, x, z, kennung } }
local function ballenBei(x, z, radius)
    local out = {}
    local system = g_currentMission ~= nil and g_currentMission.itemSystem or nil
    for _, o in pairs(system ~= nil and system.itemsToSave or {}) do
        local b = o.item or o
        if type(b) == "table" and b.fillType ~= nil and b.nodeId ~= nil and b.nodeId ~= 0 and (b.fillLevel or 0) > 0
            and (entityExists == nil or entityExists(b.nodeId)) then
            local bx, _, bz = getWorldTranslation(b.nodeId)
            if (bx - x) ^ 2 + (bz - z) ^ 2 <= radius * radius then
                local id = b.uniqueId
                out[#out + 1] = { ballen = b, x = bx, z = bz, kennung = id ~= nil and id ~= "" and tostring(id) or nil }
            end
        end
    end
    -- feste Reihenfolge: die naechsten zuerst
    table.sort(out, function(a, b)
        local da, db = (a.x - x) ^ 2 + (a.z - z) ^ 2, (b.x - x) ^ 2 + (b.z - z) ^ 2
        if da ~= db then return da < db end
        return tostring(a.kennung) < tostring(b.kennung)
    end)
    return out
end

-- was beim Start schon dort liegt: Kennung des Ballens, ohne Kennung die Stelle
function BR.liegendeBallen(x, z, radius)
    local out = {}
    lies("ballenlag", function()
        for _, e in ipairs(ballenBei(x, z, radius)) do
            out[#out + 1] = e.kennung or { math.floor(e.x * 10 + 0.5) / 10, math.floor(e.z * 10 + 0.5) / 10 }
        end
    end)
    return out
end

local function lagSchon(lag, e)
    for _, p in ipairs(lag or {}) do
        if type(p) == "string" then
            if p == e.kennung then return true end
        elseif e.kennung == nil and (p[1] - e.x) ^ 2 + (p[2] - e.z) ^ 2 <= 1 then
            return true
        end
    end
    return false
end

-- steht das Fahrzeug? (ohne Angabe des Spiels: ja)
local function steht(v)
    if v == nil or v.getLastSpeed == nil then return true end
    local ok, speed = pcall(v.getLastSpeed, v)
    return ok and math.abs(tonumber(speed) or 0) < 1
end

-- darf dieser Ballen jetzt genommen werden? Nicht aus einer Presse, einem Wickler oder einem Ballenladewagen (die
-- fuehren ueber ihre Ballen Buch), und nie von einem fahrenden Fahrzeug
local function ballenFrei(b)
    for _, traeger in ipairs({ b.mountObject or false, b.dynamicMountObject or false }) do
        if traeger then
            if traeger.spec_baleLoader ~= nil or traeger.spec_baler ~= nil or traeger.spec_baleWrapper ~= nil
                or traeger.spec_inlineWrapper ~= nil then return false end
            if not steht(traeger) then return false end
        end
    end
    return true
end

-- vom Anhaenger loesen (Spanngurte, Halterungen), dann erst loeschen
local function ballenWeg(b)
    local traeger = b.mountObject
    if traeger ~= nil then
        if traeger.spec_tensionBelts ~= nil and traeger.setTensionBeltsActive ~= nil then
            pcall(traeger.setTensionBeltsActive, traeger, false)
        end
        if b.mountObject ~= nil and b.unmountKinematic ~= nil then pcall(b.unmountKinematic, b) end
        if b.mountObject ~= nil and b.unmount ~= nil then pcall(b.unmount, b) end
    end
    local halter = b.dynamicMountObject
    if halter ~= nil then
        if halter.removeDynamicMountedObject ~= nil then pcall(halter.removeDynamicMountedObject, halter, b, true) end
        if b.unmountDynamic ~= nil then pcall(b.unmountDynamic, b) end
    end
    b:delete()
end

-- eigene, mitgebrachte Ballen annehmen und entfernen, je Ballen +1
local function ballenOrt(farmId, t, radius)
    local waren = {}
    for _, w in ipairs(t.waren or {}) do waren[w] = true end
    local da, liter = {}, {}
    for _, e in ipairs(ballenBei(t.x, t.z, radius)) do
        local b = e.ballen
        local owner = b.getOwnerFarmId ~= nil and b:getOwnerFarmId() or b.ownerFarmId
        local name = BR.warenName(b.fillType)
        if owner == farmId and not b.isMissionBale and b.delete ~= nil and name ~= nil and waren[name]
            and not lagSchon(t.lag, e) and ballenFrei(b) then
            da[#da + 1] = { b = b, ware = name, l = b.fillLevel }
            liter[name] = (liter[name] or 0) + b.fillLevel
        end
    end
    -- selbst zugekaufte Ware zaehlt nicht (und wird dann auch nicht genommen)
    local st = BR.hof(farmId)
    for w, summe in pairs(liter) do
        local k = st.gekauft[w]
        liter[w] = k ~= nil and HW.month() - k.monat <= 3 and math.max(0, summe - k.l) or nil
    end
    local genommen = false
    for _, e in ipairs(da) do
        local frei = liter[e.ware]
        if (t.stand or 0) < t.ziel and (frei == nil or e.l <= frei + 0.5) then
            ballenWeg(e.b)
            if frei ~= nil then liter[e.ware] = frei - e.l end
            t.stand, genommen = (t.stand or 0) + 1, true
        end
    end
    return genommen
end

-- ein fremder Zettel kann im selben Takt erledigt oder ersetzt worden sein (der Anbieter erfaehrt von einem anderen
-- Zettel): dann darf er nichts mehr wegnehmen
local function gilt(farmId, z, teile)
    if z.fremd == nil then return true end
    if z.teile ~= teile then return false end
    for _, y in ipairs(BR.laufende(farmId)) do
        if y == z then return true end
    end
    return false
end

-- Takt: nur bei laufendem Ort-Zettel
function BR.orte(farmId, zettel)
    for _, z in ipairs(zettel) do
        local teile = z.teile
        for _, t in ipairs(teile) do
            if t.art == "ort" and (t.stand or 0) < t.ziel and gilt(farmId, z, teile) then
                local faellenOffen = false
                for _, o in ipairs(z.teile) do
                    if o.art == "faellen" and (o.stand or 0) < o.ziel then faellenOffen = true end
                end
                local fahrzeuge, spieler = fahrzeugeBei(farmId, t.x, t.z, W.ortRadius)
                -- fremde Zettel: nur, was bei einem stehenden Fahrzeug mit Spieler ist (nichts verschwindet im Vorbeifahren)
                if z.fremd ~= nil then
                    local alle = fahrzeuge
                    fahrzeuge, spieler = {}, false
                    for _, v in ipairs(alle) do
                        if steht(v) then
                            fahrzeuge[#fahrzeuge + 1] = v
                            if v.getIsControlled ~= nil and v:getIsControlled() then spieler = true end
                        end
                    end
                end
                if spieler and not (t.was == "stamm" and faellenOffen) then
                    local ok, neu = pcall(function()
                        if t.was == "stamm" then return stamm(t, t.x, t.z, W.ortRadius, fahrzeuge) end
                        if t.was == "ballen" then return ballenOrt(farmId, t, W.ortRadius) end
                        return ladung(farmId, t, fahrzeuge)
                    end)
                    if not ok then HW.warnOnce("brett:ort", "Dorfbrett, Ort: " .. tostring(neu))
                    elseif neu then BR.geprueft(farmId, z) end
                end
            end
        end
    end
end

-- ------------------------------------------------------------------ Haken und Anmeldung

function BR.arbeitHaken()
    HW.flaeche.anmelden("brett", { fahrzeuge = BR.flaechenFahrzeuge, buchen = function(vehicle, workArea, arbeit, ha, ort)
        BR.gearbeitet(vehicle, workArea, arbeit, ha, ort)
    end })
    if TreePlantManager ~= nil and TreePlantManager.plantTree ~= nil then
        HW.hooks.wrap(TreePlantManager, "plantTree", "brett", function(orig, mgr, art, x, y, z, rx, ry, rz, stufe, var, waechst, ziel, datei, ...)
            local r = orig(mgr, art, x, y, z, rx, ry, rz, stufe, var, waechst, ziel, datei, ...)
            -- frisch gepflanzt: Setzling, ohne Daten aus dem Spielstand
            if r ~= nil and stufe == 1 and ziel == nil and datei == nil then pcall(BR.gepflanzt, x, z) end
            return r
        end, { label = "TreePlantManager.plantTree (Dorfbrett)", lean = true })
    end
    if FSBaseMission ~= nil and FSBaseMission.removeKnownSplitShape ~= nil then
        HW.hooks.wrap(FSBaseMission, "removeKnownSplitShape", "brett", function(orig, mission, shape, ...)
            pcall(function()
                if BR.istBaum(shape) then
                    local x, _, z = getWorldTranslation(shape)
                    BR.gefaellt(shape, x, z)
                end
            end)
            return orig(mission, shape, ...)
        end, { label = "FSBaseMission.removeKnownSplitShape (Dorfbrett)", lean = true })
    end
    if ChainsawUtil ~= nil and ChainsawUtil.cutSplitShape ~= nil then
        HW.hooks.wrap(ChainsawUtil, "cutSplitShape", "brett", function(orig, shape, ...)
            local stand, x, z = false, nil, nil
            pcall(function()
                stand = BR.istBaum(shape)
                if stand then x, _, z = getWorldTranslation(shape) end
            end)
            local r1, r2 = orig(shape, ...)
            -- erst wenn er nach dem Schnitt nicht mehr steht
            if stand then pcall(function() if not BR.istBaum(shape) then BR.gefaellt(shape, x, z) end end) end
            return r1, r2
        end, { label = "ChainsawUtil.cutSplitShape (Dorfbrett)", lean = true })
    end
end
