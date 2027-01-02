-- FS25_Hofwirtschaft - Dorfbrett: was der Hof hat (nur Server, liest das Spiel, aendert nichts).
-- Jeder Zugriff geschuetzt: fehlt etwas, fehlt nur die Zeile dafuer.

local BR = HW.brett
local W = BR.WERTE

local function lies(was, fn, ...)
    local ok, a = pcall(fn, ...)
    if not ok then
        HW.warnOnce("brett:hof:" .. was, "Dorfbrett, Hofbild " .. was .. ": " .. tostring(a))
        return nil
    end
    return a
end

function BR.warenName(index)
    local ok, name = pcall(function() return g_fillTypeManager:getFillTypeNameByIndex(index) end)
    if ok and type(name) == "string" and name ~= "UNKNOWN" then return name end
    return nil
end

local function addiere(t, ware, l)
    if ware ~= nil and (l or 0) > 0 then t[ware] = (t[ware] or 0) + l end
end

function BR.placeables(farmId)
    local out = {}
    local sys = g_currentMission ~= nil and g_currentMission.placeableSystem or nil
    for _, p in pairs(sys ~= nil and sys.placeables or {}) do
        local owner = p.getOwnerFarmId ~= nil and p:getOwnerFarmId() or p.ownerFarmId
        if owner == farmId then out[#out + 1] = p end
    end
    local ids = {}          -- die Kennung einmal je Gebaeude holen, nicht bei jedem Vergleich
    for _, p in ipairs(out) do ids[p] = tostring(BR.uid(p)) end
    table.sort(out, function(a, b) return ids[a] < ids[b] end)
    return out
end

function BR.uid(o)
    if type(o) ~= "table" then return "?" end
    if o.getUniqueId ~= nil then
        local ok, id = pcall(o.getUniqueId, o)
        if ok and id ~= nil and id ~= "" then return tostring(id) end
    end
    return tostring(o.uniqueId or o.id or "?")
end

function BR.betriebe(farmId)
    local out = {}
    local pcm = g_currentMission ~= nil and g_currentMission.productionChainManager or nil
    if pcm == nil or pcm.getProductionPointsForFarmId == nil then return out end
    for _, pp in ipairs(pcm:getProductionPointsForFarmId(farmId) or {}) do
        local b = { obj = pp, linien = {} }
        local ok, name = pcall(function() return pp:getName() end)
        if ok and type(name) == "string" and name ~= "" then b.name = name end
        local aktiv = {}
        for _, line in pairs(pp.activeProductions or {}) do aktiv[line] = true end
        for _, line in ipairs(pp.productions or {}) do
            if not line.serverRulesDisabled then
                local l = { inputs = {}, outputs = {}, aktiv = aktiv[line] == true, rein = {}, raus = {} }
                local laeufe = tonumber(line.cyclesPerMonth) or (tonumber(line.cyclesPerHour) or 0) * 24
                for _, i in ipairs(line.inputs or {}) do
                    local ware = BR.warenName(i.type)
                    l.inputs[#l.inputs + 1] = ware
                    if ware ~= nil and laeufe > 0 then l.rein[ware] = laeufe * (i.amount or 0) end
                end
                for _, o in ipairs(line.outputs or {}) do
                    local ware = BR.warenName(o.type)
                    l.outputs[#l.outputs + 1] = ware
                    if ware ~= nil and laeufe > 0 then l.raus[ware] = laeufe * (o.amount or 0) end
                end
                b.linien[#b.linien + 1] = l
            end
        end
        out[#out + 1] = b
    end
    return out
end

local function gesundheit(p)
    local spec = p.spec_husbandryAnimals
    local h, n = 0, 0
    for _, c in ipairs(spec.clusterSystem:getClusters()) do
        h, n = h + (c.health or 0) * (c.numAnimals or 0), n + (c.numAnimals or 0)
    end
    if n == 0 then return 100 end
    return h / n
end

-- Futter je Spielmonat
local function verbrauch(p)
    local spec = p.spec_husbandryFood
    if spec == nil then return 0 end
    local env = g_currentMission.environment
    local tage = math.max(1, tonumber(env.daysPerPeriod) or 1)
    local adj = tonumber(env.timeAdjustment) or (1 / tage)
    return (spec.litersPerHour or 0) * 24 * tage * adj
end

-- false = keins der Tiere hier bekommt Nachwuchs (z. B. Pferde). nil = doch, oder das Spiel sagt es nicht
local function zucht(p)
    local sys = g_currentMission.animalSystem
    if sys == nil or sys.getSubTypeByIndex == nil then return nil end
    local nie = false
    for _, c in ipairs(p.spec_husbandryAnimals.clusterSystem:getClusters()) do
        if (c.numAnimals or 0) > 0 then
            local sub = c.subTypeIndex ~= nil and sys:getSubTypeByIndex(c.subTypeIndex) or nil
            if sub == nil or sub.supportsReproduction ~= false then return nil end
            nie = true
        end
    end
    if nie then return false end
    return nil
end

function BR.stall(p)
    if p.spec_husbandryAnimals == nil or p.getNumOfAnimals == nil then return nil end
    local s = { id = BR.uid(p), obj = p, tiere = p:getNumOfAnimals() or 0, frei = 0, gesund = 100, verbrauch = 0 }
    s.frei = math.max(0, (p.getMaxNumOfAnimals ~= nil and p:getMaxNumOfAnimals() or s.tiere) - s.tiere)
    s.gesund = lies("gesundheit", gesundheit, p) or 100
    s.verbrauch = lies("verbrauch", verbrauch, p) or 0
    s.zucht = lies("zucht", zucht, p)
    return s
end

local function fahrzeug(v)
    local schaden = v.getDamageAmount ~= nil and v:getDamageAmount() or 0
    local lack = v.getWearTotalAmount ~= nil and v:getWearTotalAmount() or 0
    return { uid = BR.uid(v), obj = v, schaden = schaden, lack = lack }
end

local function fahrzeugListe(farmId)
    local out = {}
    local sys = g_currentMission ~= nil and g_currentMission.vehicleSystem or nil
    for _, v in pairs(sys ~= nil and sys.vehicles or {}) do
        if v.ownerFarmId == farmId and v.propertyState ~= (VehiclePropertyState or {}).MISSION then out[#out + 1] = v end
    end
    return out
end

local function lager(t, storage, gesehen)
    if storage == nil or storage.getFillLevels == nil or gesehen[storage] then return end
    gesehen[storage] = true
    for index, l in pairs(storage:getFillLevels() or {}) do addiere(t, BR.warenName(index), l) end
end

local function bestand(farmId, places)
    local t, gesehen = {}, {}
    for _, p in ipairs(places) do
        lies("lager", function()
            if p.spec_silo ~= nil then for _, s in ipairs(p.spec_silo.storages or {}) do lager(t, s, gesehen) end end
            if p.spec_siloExtension ~= nil then lager(t, p.spec_siloExtension.storage, gesehen) end
            if p.spec_husbandry ~= nil then lager(t, p.spec_husbandry.storage, gesehen) end
            local pp = p.spec_productionPoint ~= nil and p.spec_productionPoint.productionPoint or nil
            if pp ~= nil then lager(t, pp.storage, gesehen) end
        end)
    end
    for _, v in ipairs(fahrzeugListe(farmId)) do
        if HW.vehicles.istPalette(v) and v.spec_fillUnit ~= nil then
            for _, u in pairs(v.spec_fillUnit.fillUnits or {}) do addiere(t, BR.warenName(u.fillType), u.fillLevel) end
        end
    end
    return t
end

local function laedt(v, index)
    for i in pairs(v.spec_fillUnit.fillUnits or {}) do
        if v:getFillUnitSupportsFillType(i, index) then return true end
    end
    return false
end

-- gibt es die Ware als Palette? (Eintrag des Spiels; ohne Angabe: nein)
local function alsPalette(index)
    local ok, datei = pcall(function() return g_fillTypeManager:getFillTypeByIndex(index).palletFilename end)
    return ok and datei ~= nil
end

-- Kann der Hof die Ware fahren? Mit einem Fuellraum, der sie fasst, oder als Palette auf einer Ladeflaeche.
-- Im Zweifel (das Spiel laesst sich nicht fragen) ja.
function BR.ladbar(hb, ware)
    local index = g_fillTypeManager ~= nil and g_fillTypeManager:getFillTypeIndexByName(ware) or nil
    if index == nil then return true end
    local zweifel, flaeche = false, false
    for _, f in ipairs(hb.fahrzeuge or {}) do
        local v = f.obj
        if v == nil then
            zweifel = true
        else
            if v.spec_tensionBelts ~= nil or v.spec_dynamicMountAttacher ~= nil then flaeche = true end
            if v.spec_fillUnit ~= nil then
                if v.getFillUnitSupportsFillType == nil then
                    zweifel = true
                else
                    local ok, ja = pcall(laedt, v, index)
                    if not ok then zweifel = true elseif ja then return true end
                end
            end
        end
    end
    if flaeche and ((hb.paletten or {})[ware] == true or alsPalette(index)) then return true end
    return zweifel
end

-- Erzeugnisse der Staelle und Bienen
local function stallWare(out, p)
    local n = p.getNumOfAnimals ~= nil and p:getNumOfAnimals() or 0
    if n > 0 then
        for _, spec in ipairs({ p.spec_husbandryMilk or false, p.spec_husbandryPallets or false }) do
            if spec then
                for _, i in ipairs(spec.activeFillTypes or spec.fillTypes or {}) do
                    local ware = BR.warenName(i)
                    if ware ~= nil then out[ware] = true end
                end
            end
        end
    end
    if p.spec_beehive ~= nil then out.HONEY = true end
end

-- Liter je Tier und Monat nach Alter (lineare Stufen aus W.jeTier); ohne Alter: ausgewachsen
local function jeTier(punkte, alter)
    if alter == nil then return punkte[#punkte][2] end
    if alter < punkte[1][1] then return 0 end
    for i = 2, #punkte do
        local a, b = punkte[i - 1], punkte[i]
        if alter < b[1] then return a[2] + (b[2] - a[2]) * (alter - a[1]) / (b[1] - a[1]) end
    end
    return punkte[#punkte][2]
end

local function tierWare(cluster)
    local sys = g_currentMission.animalSystem
    if sys == nil or cluster.subTypeIndex == nil then return nil end
    local sub = sys:getSubTypeByIndex(cluster.subTypeIndex)
    local name = sub ~= nil and sub.name or ""
    if name == "GOAT" then return "GOATMILK" end
    if name == "COW_WATERBUFFALO" then return "BUFFALOMILK" end
    if name:sub(1, 5) == "SHEEP" then return "WOOL" end
    if name:sub(1, 3) == "COW" then return "MILK" end
    if name:sub(1, 7) == "CHICKEN" then return "EGG" end
    return nil
end

-- geschaetzte Erzeugung eines Stalls je Monat
local function stallZuwachs(zu, p)
    if p.spec_husbandryAnimals == nil then return end
    local eigene = {}
    stallWare(eigene, p)
    local einzige, n = nil, 0
    for ware in pairs(eigene) do
        if W.jeTier[ware] ~= nil then einzige, n = ware, n + 1 end
    end
    for _, c in ipairs(p.spec_husbandryAnimals.clusterSystem:getClusters()) do
        local ware = tierWare(c) or (n == 1 and einzige or nil)
        if ware ~= nil and W.jeTier[ware] ~= nil then
            zu[ware] = (zu[ware] or 0) + jeTier(W.jeTier[ware], c.age) * (c.numAnimals or 0)
        end
    end
end

local function feldFrucht(out, farmId)
    local n = 0
    for _, field in pairs((g_fieldManager or {}).fields or {}) do
        local land = field.farmland
        if land ~= nil and g_farmlandManager:getFarmlandOwner(land.id) == farmId then
            n = n + 1
            lies("frucht", function()
                local st = field.fieldState
                local ft = st ~= nil and st.fruitTypeIndex or nil
                local fill = ft ~= nil and g_fruitTypeManager:getFillTypeByFruitTypeIndex(ft) or nil
                if fill ~= nil and fill.name ~= nil then out[fill.name] = true end
            end)
        end
    end
    return n
end

local function stationName(s)
    if s.getName ~= nil then
        local ok, n = pcall(s.getName, s)
        if ok and type(n) == "string" and n ~= "" then return n end
    end
    local p = s.owningPlaceable
    if p ~= nil and p.getName ~= nil then return tostring(p:getName()) end
    return "?"
end

-- alle Verkaufsstellen der Karte (nicht die eines Hofs), mit Preis je Ware
function BR.stationen(waren)
    local out = {}
    local sys = g_currentMission ~= nil and g_currentMission.storageSystem or nil
    if sys == nil or sys.getUnloadingStations == nil then return out end
    for _, s in pairs(sys:getUnloadingStations()) do
        lies("station", function()
            if not (s.isSellingPoint and not s.hideFromPricesMenu and s.getEffectiveFillTypePrice ~= nil) then return end
            local p = s.owningPlaceable
            if p == nil or p.spec_constructible ~= nil then return end   -- nie eine Baustelle
            -- ohne Abladestelle kommt man dort nicht hin
            if s.unloadTriggers ~= nil and next(s.unloadTriggers) == nil then return end
            local owner = p.getOwnerFarmId ~= nil and p:getOwnerFarmId() or 0
            if HW.vehicles.isRealFarm(owner) then return end
            local id = BR.uid(p)
            if id == "?" then return end
            -- der Punkt ist die Abladestelle, erst ersatzweise die Mitte des Gebaeudes (im Spiel zu pruefen)
            local node = nil
            for _, trig in pairs(s.unloadTriggers or {}) do
                node = node or (type(trig) == "table" and (trig.exactFillRootNode or trig.aiNode)) or nil
            end
            node = node or p.rootNode
            local x, z = 0, 0
            if node ~= nil then x, _, z = getWorldTranslation(node) end
            local holzIndex = g_fillTypeManager:getFillTypeIndexByName("WOOD")
            local holz = holzIndex ~= nil and s.acceptedFillTypes ~= nil and s.acceptedFillTypes[holzIndex] == true
            local preise = {}
            for ware in pairs(waren) do
                local index = g_fillTypeManager:getFillTypeIndexByName(ware)
                if index ~= nil and s.acceptedFillTypes ~= nil and s.acceptedFillTypes[index] then
                    preise[ware] = s:getEffectiveFillTypePrice(index) or 0
                end
            end
            out[#out + 1] = { id = id, name = stationName(s), x = x, z = z, preise = preise, holz = holz or nil, station = s,
                markt = string.find(string.lower(tostring(p.configFileName)), "farmersmarket", 1, true) ~= nil or nil }
        end)
    end
    return out
end

-- Netz-Kennung der Stelle: damit liest der Spieler-PC den Namen in seiner Sprache (vermutet)
function BR.netzId(id)
    local sys = g_currentMission ~= nil and g_currentMission.storageSystem or nil
    if sys == nil or sys.getUnloadingStations == nil or NetworkUtil == nil then return nil end
    for _, s in pairs(sys:getUnloadingStations()) do
        if BR.stationId(s) == id then
            local ok, nid = pcall(NetworkUtil.getObjectId, s.owningPlaceable)
            return ok and nid or nil
        end
    end
    return nil
end

-- Name der Stelle eines Zettel-Teils; der mitgeschickte Name ist nur der Rueckfall
function BR.stellenName(t)
    if not HW.isServer() and t.nid ~= nil and NetworkUtil ~= nil then
        local ok, name = pcall(function() return NetworkUtil.getObject(t.nid):getName() end)
        if ok and type(name) == "string" and name ~= "" then return name end
    end
    return t.sname
end

-- Kennung einer Verkaufsstelle
function BR.stationId(s)
    local p = type(s) == "table" and s.owningPlaceable or nil
    if p == nil then return nil end
    local id = BR.uid(p)
    return id ~= "?" and id or nil
end

-- Namen der Nachbarn (Bauern der Karte), M9. Leer = Dorfrollen.
function BR.nachbarn()
    local out, gesehen = {}, {}
    -- mit Auftragsketten: dieselben Bauern, die auch dort Kunden sind
    local fn = g_currentMission ~= nil and g_currentMission.hofNachbarn or nil
    if type(fn) == "function" then
        for _, n in ipairs(lies("nachbarnAk", fn) or {}) do
            if type(n) == "table" and type(n.title) == "string" and n.title ~= "" then out[#out + 1] = n.title end
        end
        if #out > 0 then return out end
    end
    lies("nachbarn", function()
        local lands = g_farmlandManager ~= nil and (g_farmlandManager.getFarmlands ~= nil and g_farmlandManager:getFarmlands()
            or g_farmlandManager.farmlands) or {}
        local ids = {}
        for id in pairs(lands) do ids[#ids + 1] = id end
        table.sort(ids)
        for _, id in ipairs(ids) do
            local land = lands[id]
            local npc = land.getNPC ~= nil and land:getNPC() or nil
            if npc == nil and land.npcIndex ~= nil and g_npcManager ~= nil and g_npcManager.getNPCByIndex ~= nil then
                npc = g_npcManager:getNPCByIndex(land.npcIndex)
            end
            local name = npc ~= nil and (npc.title or npc.name) or nil
            if type(name) == "string" and name ~= "" and not gesehen[name] then
                gesehen[name] = true
                out[#out + 1] = name
            end
        end
    end)
    return out
end

-- Lager, Staelle, Betriebe und Paletten eines Hofs (Ware -> Liter)
function BR.lagerBestand(farmId)
    return lies("bestand", bestand, farmId, lies("gebaeude", BR.placeables, farmId) or {}) or {}
end

-- S: das Hofbild fuer die Auswahl. erz = was der Hof zuletzt erzeugt hat (ware -> true)
function BR.hofbild(farmId, erz, gemacht)
    local places = lies("gebaeude", BR.placeables, farmId) or {}
    local hb = { felder = 0, staelle = {}, betriebe = lies("betriebe", BR.betriebe, farmId) or {}, fahrzeuge = {},
        bestand = lies("bestand", bestand, farmId, places) or {}, erzeugbar = {}, erzeugt = {}, gemacht = {},
        zuwachs = {}, verbrauch = {}, paletten = {} }
    for _, p in ipairs(places) do
        local s = lies("stall", BR.stall, p)
        if s ~= nil then hb.staelle[#hb.staelle + 1] = s end
        lies("stallware", stallWare, hb.erzeugbar, p)
        lies("zuwachs", stallZuwachs, hb.zuwachs, p)
    end
    hb.felder = lies("felder", feldFrucht, hb.erzeugbar, farmId) or 0
    for _, b in ipairs(hb.betriebe) do
        for _, line in ipairs(b.linien) do
            if line.aktiv then
                for _, o in ipairs(line.outputs) do hb.erzeugbar[o] = true end
                for ware, l in pairs(line.rein) do hb.verbrauch[ware] = (hb.verbrauch[ware] or 0) + l end
            end
            for ware, l in pairs(line.raus) do hb.zuwachs[ware] = (hb.zuwachs[ware] or 0) + l end
        end
    end
    for _, v in ipairs(fahrzeugListe(farmId)) do
        local f = lies("fahrzeug", fahrzeug, v)
        if f ~= nil and not HW.vehicles.istPalette(v) then
            hb.fahrzeuge[#hb.fahrzeuge + 1] = f
        elseif v.spec_fillUnit ~= nil then
            for _, u in pairs(v.spec_fillUnit.fillUnits or {}) do
                local ware = (u.fillLevel or 0) > 0 and BR.warenName(u.fillType) or nil
                if ware ~= nil then hb.paletten[ware] = true end
            end
        end
    end
    for ware in pairs(hb.erzeugbar) do hb.erzeugt[ware] = true end
    for ware in pairs(erz or {}) do hb.erzeugt[ware] = true end
    -- "schon einmal hergestellt": gemessen, gerade aktiv oder auf Lager
    for ware in pairs(gemacht or {}) do hb.gemacht[ware] = true end
    for ware in pairs(hb.erzeugbar) do hb.gemacht[ware] = true end
    local waren = {}
    for _, l in ipairs({ BR.FELDWARE, BR.HOLZWARE, BR.STALLWARE }) do for _, w in ipairs(l) do waren[w] = true end end
    for ware in pairs(hb.bestand) do waren[ware] = true end
    for _, b in ipairs(hb.betriebe) do
        for _, line in ipairs(b.linien) do for _, o in ipairs(line.outputs) do waren[o] = true end end
    end
    hb.stationen = lies("stationen", BR.stationen, waren) or {}
    -- Feld, Wald und Dorf (Stufe 2)
    hb.land = lies("land", function()
        for _, fl in pairs(g_farmlandManager:getFarmlands() or {}) do
            if g_farmlandManager:getFarmlandOwner(fl.id) == farmId then return true end
        end
        return false
    end) == true
    hb.felderInfo = lies("felderinfo", BR.felder, farmId) or {}
    hb.acker, hb.wiese = 0, 0
    for _, f in ipairs(hb.felderInfo) do
        if f.gras then hb.wiese = hb.wiese + f.ha else hb.acker = hb.acker + f.ha end
    end
    hb.geraete = lies("geraete", BR.geraete, farmId) or {}
    hb.zaun = lies("zaun", BR.zaunHof, farmId) ~= nil
    -- Winterfutter: wie viele Monate reicht Heu und Silage?
    local monatlich = 0
    for _, s in ipairs(hb.staelle) do monatlich = monatlich + (s.verbrauch or 0) end
    hb.verbrauchFutter = monatlich
    hb.reichweite = monatlich > 0 and (lies("vorrat", BR.vorrat, farmId, W.heuWaren) or 0) / monatlich or nil
    -- Baeume sucht erst, wer sie braucht (Suche im Gelaende)
    hb.baeume = nil
    hb.baeumeZaehlen = function() return lies("baeume", BR.baeume, farmId) or 0 end
    return hb
end

-- Brett nur fuer einen Hof mit Feld, Stall oder Betrieb
function BR.hatBetrieb(hb)
    return hb.felder > 0 or #hb.staelle > 0 or #hb.betriebe > 0
end
