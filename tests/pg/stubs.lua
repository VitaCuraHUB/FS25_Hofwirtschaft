-- Attrappen fuer Modul 2 (Programme). Wird NACH tests/core/stubs.lua geladen und erweitert RedTape und das Spiel.
-- Nachgebaut nach den echten Quellen (zum Lesen entpackt aus D:\AlexHub\archiv\FS25_RedTape\1.0.3.0\):
--   RTScheme (instances/Scheme.lua): new, setProp (tostring), createFarmScheme, spawnVehicles, endScheme, evaluate
--   RTSchemeSystem (system/SchemeSystem.lua): availableSchemes[tier], activeSchemesByFarm[farmId]
--   RTSchemeEndedEvent (events/SchemeEndedEvent.lua): endActiveScheme(id, farmId)
--   FarmlandGatherer:getFarmlandData / FarmGatherer:getFarmData (gatherers/*.lua)
--   RTTaxSystem.lineItems[farmId][fortlaufenderMonat] = Liste (system/TaxSystem.lua:300-330)
-- Sie sind KEIN Modell des Spiels: Fahrzeuge entstehen sofort, nicht asynchron.

PG, PGR, PGL = nil, nil, nil          -- jede reloadMod-Runde beginnt frisch

local origLoadRT = Stub.loadRT

Stub.pg = { vehicles = {}, nextVehicle = 0, endQueue = {}, nextScheme = 0, bekannt = {}, gesendet = {} }

local function neuesFahrzeug(pfad, farmId)
    Stub.pg.nextVehicle = Stub.pg.nextVehicle + 1
    local v = { uniqueId = "veh" .. Stub.pg.nextVehicle, xml = pfad, propertyState = "MISSION", ownerFarmId = farmId,
        operatingTime = 8 * 3600000, deleted = false }
    function v:getOperatingTime() return self.operatingTime end
    function v:getFullName() return self.name or self.xml end
    function v:delete() self.deleted = true end
    function v:getIsBeingDeleted() return self.deleted end
    Stub.pg.vehicles[#Stub.pg.vehicles + 1] = v
    return v
end
Stub.pg.neuesFahrzeug = neuesFahrzeug

-- Die Erweiterungen gelten nur, wenn der Test reloadMod{ pg = true, ... } ruft - Kern-Tests bleiben unberuehrt.
function Stub.loadRT()
    origLoadRT()
    if not (STUB_OPTS ~= nil and STUB_OPTS.pg) then return end
    local E = Stub.RT
    E.RTPolicySystem.TIER = { A = 1, B = 2, C = 3, D = 4 }
    E.RTSchemeIds = { CROP_PROMOTION = 5 }
    E.INFO_KEYS = { FARMLANDS = 1, FARMS = 2 }
    E.RTSchemes[5] = { id = 5, name = "rt_scheme_crop_promotion", description = "x", report_description = "x",
        duplicationKey = "CROP_PROMOTION", tiers = { [1] = {} }, selectionProbability = 1, availabilityProbability = 1,
        initialise = function() end, selected = function() end, evaluate = function() end }
    E.RTSchemeEndedEvent = {}
    function E.RTSchemeEndedEvent.new(id, farmId)
        Stub.pg.endQueue[#Stub.pg.endQueue + 1] = { id = id, farmId = farmId }
        Stub.pg.gesendet[#Stub.pg.gesendet + 1] = "ende:" .. id
        return { writeStream = function() end }
    end

    -- wie events/SchemeEndedEvent.lua, SchemeSelectedEvent.lua, SchemeBuyVehiclesEvent.lua: run(connection) auf dem Server
    function E.RTSchemeEndedEvent.run(self, connection)
        g_currentMission.RedTape.SchemeSystem:endActiveScheme(self.id, self.farmId)
    end
    E.RTSchemeSelectedEvent = {}
    function E.RTSchemeSelectedEvent.new(scheme, farmId) return { scheme = scheme, farmId = farmId } end
    function E.RTSchemeSelectedEvent.run(self, connection)
        Stub.pgAnnehmen(self.scheme, self.farmId)
    end
    E.RTSchemeBuyVehiclesEvent = {}
    function E.RTSchemeBuyVehiclesEvent.run(self, connection)
        for _, scheme in ipairs(Stub.pgAktive(self.farmId)) do
            if scheme.id == self.schemeId then
                local info = E.RTSchemes[scheme.schemeIndex]
                info.action.confirm(info, scheme, self.price)
                return
            end
        end
    end

    -- vollstaendigeres Scheme
    E.RTScheme = {}
    local mt = { __index = E.RTScheme }
    function E.RTScheme.new(index, farmId)
        Stub.pg.nextScheme = Stub.pg.nextScheme + 1
        return setmetatable({ id = "S" .. Stub.pg.nextScheme, schemeIndex = index or -1, farmId = farmId or -1, tier = 1, props = {},
            vehicles = {}, spawnedVehicles = false, failedToLoadVehicles = false }, mt)
    end
    function E.RTScheme:setProp(key, value) self.props[key] = tostring(value) end
    function E.RTScheme:getName() return g_i18n:getText(E.RTSchemes[self.schemeIndex].name, "FS25_Hofwirtschaft") end
    function E.RTScheme:getDescription()
        local info = E.RTSchemes[self.schemeIndex]
        if info.descriptionFunction ~= nil then return info.descriptionFunction(info, self) end
        return g_i18n:getText(info.description, "FS25_Hofwirtschaft")
    end
    function E.RTScheme:evaluate()
        local info = E.RTSchemes[self.schemeIndex]
        return info.evaluate(info, self, self.tier)
    end
    function E.RTScheme:createFarmScheme(farmId)
        local s = E.RTScheme.new(self.schemeIndex, farmId)
        s.tier = self.tier
        for k, v in pairs(self.props) do s.props[k] = v end
        return s
    end
    function E.RTScheme:spawnVehicles()
        local i = 1
        local fehlt = false
        while self.props["vehicleToSpawn" .. i] ~= nil do
            if g_storeManager:getItemByXMLFilename(self.props["vehicleToSpawn" .. i]) == nil then fehlt = true end
            i = i + 1
        end
        if fehlt or Stub.pg.spawnScheitert then
            self.failedToLoadVehicles = true
            self:onSpawnedVehicle({})
            return
        end
        for j = 1, i - 1 do
            table.insert(self.vehicles, neuesFahrzeug(self.props["vehicleToSpawn" .. j], self.farmId))
        end
        self.spawnedVehicles = i > 1
        self:onSpawnedVehicle(self.vehicles)
    end
    -- instances/Scheme.lua: das Spiel ruft das nach dem Laden (hier sofort); Anmeldung, danach geht das Programm an die Spieler
    function E.RTScheme:onSpawnedVehicle(vehicles) end
    function E.RTScheme:selected()
        local info = E.RTSchemes[self.schemeIndex]
        info.selected(info, self, self.tier)
        Stub.pg.gesendet[#Stub.pg.gesendet + 1] = "aktiv:" .. self.id
    end
    function E.RTScheme:removeVehicles()
        for _, v in ipairs(self.vehicles) do v:delete() end
        self.vehicles = {}
    end
    function E.RTScheme:getVehiclesToSpawn()
        local out, i = {}, 1
        while self.props["vehicleToSpawn" .. i] ~= nil do
            out[#out + 1] = self.props["vehicleToSpawn" .. i]
            i = i + 1
        end
        return out
    end
    function E.RTSchemeSystem.isSpawnSpaceAvailable(items) return not Stub.pg.keinPlatz end
    function E.RTScheme:endScheme()
        for _, v in ipairs(self.vehicles) do v:delete() end
        self.vehicles = {}
    end
    -- wie instances/Scheme.lua: nach dem Laden stehen die Fahrzeuge nur als IDs im Programm
    function E.RTScheme:checkPendingVehicles()
        if self.pendingVehicleUniqueIds ~= nil then
            for i = #self.pendingVehicleUniqueIds, 1, -1 do
                local vehicle = g_currentMission.vehicleSystem:getVehicleByUniqueId(self.pendingVehicleUniqueIds[i])
                if vehicle ~= nil then
                    table.remove(self.pendingVehicleUniqueIds, i)
                    table.insert(self.vehicles, vehicle)
                end
            end
            if #self.pendingVehicleUniqueIds == 0 then self.pendingVehicleUniqueIds = nil end
        end
    end

    -- wie events/SchemePayoutEvent.lua (ohne Netz): RedTapes eigene Programm-Auszahlung
    E.RTSchemePayoutEvent = {}
    local pm = { __index = E.RTSchemePayoutEvent }
    function E.RTSchemePayoutEvent.new(scheme, farmId, amount)
        return setmetatable({ scheme = scheme, farmId = farmId, amount = amount }, pm)
    end
    function E.RTSchemePayoutEvent:run(connection)
        local farm = g_farmManager:getFarmById(self.farmId)
        farm.money = farm.money + self.amount
        Stub.pg.ausgezahlt = (Stub.pg.ausgezahlt or 0) + self.amount
    end

    -- Programm-System
    local ss = E.RTSchemeSystem
    function ss:registerSelectedScheme(offer, farmId)
        local sch = offer:createFarmScheme(farmId)
        self.activeSchemesByFarm[farmId] = self.activeSchemesByFarm[farmId] or {}
        table.insert(self.activeSchemesByFarm[farmId], sch)
        sch:selected()
        return sch
    end
    -- wie system/SchemeSystem.lua: die Liste des Menues (Stufe des eigenen Hofs)
    function ss:getAvailableSchemesForCurrentFarm()
        local out = {}
        for _, liste in pairs(self.availableSchemes) do
            for _, s in pairs(liste) do out[#out + 1] = s end
        end
        return out
    end
    function ss:endActiveScheme(id, farmId)
        for i, sch in ipairs(self.activeSchemesByFarm[farmId] or {}) do
            if sch.id == id then
                sch:endScheme()
                table.remove(self.activeSchemesByFarm[farmId], i)
                Stub.rtLog[#Stub.rtLog + 1] = "ended:" .. id
                return
            end
        end
    end
    function Stub.pgFlush()
        local queue = Stub.pg.endQueue
        Stub.pg.endQueue = {}
        for _, e in ipairs(queue) do g_currentMission.RedTape.SchemeSystem:endActiveScheme(e.id, e.farmId) end
    end
    local origPeriod = ss.periodChanged
    function ss:periodChanged()
        origPeriod(self)
        Stub.pgFlush()
    end

    -- Daten, die RedTape sammelt
    Stub.farmlandData = {}       -- farmlandId -> { areaHa, fruitHistory = { [monat] = { name } }, lastGrassHarvest }
    Stub.farmData = {}           -- farmId -> Zaehler
    local origLoadMap = E.RedTape.loadMap
    function E.RedTape:loadMap()
        origLoadMap(self)
        self.InfoGatherer = { gatherers = {
            [E.INFO_KEYS.FARMLANDS] = { getFarmlandData = function(_, id) return Stub.farmlandData[id] end },
            [E.INFO_KEYS.FARMS] = { getFarmData = function(_, id) return Stub.farmData[id] end },
        } }
        self.TaxSystem.lineItems = {}
    end
    -- Gras/Frucht-Hilfen
    E.RedTape.getActualYear = function() return g_currentMission.environment.currentYear end
end

-- Shop, Mod-Verzeichnisse, Flaechen, Fruechte
g_modNameToDirectory = { FS25_testmod = "mods/FS25_testmod/" }
function g_storeManager:getItems() return {} end
g_farmlandManager = { farmlands = {} }
g_fruitTypeManager = { fruitTypes = {}, nameToFruitType = {} }
g_currentMission.vehicleSystem = { getVehicleByUniqueId = function(_, uid)
    for _, v in ipairs(Stub.pg.vehicles) do if v.uniqueId == uid and not v.deleted then return v end end
    if Stub.pg.bekannt[uid] then return { uniqueId = uid } end      -- Fahrzeuge, die nur im Spielstand "existieren"
    return nil
end }

function Stub.pgShop(pfade)
    g_storeManager.items = {}
    for _, p in ipairs(pfade) do g_storeManager.items[p] = { xmlFilename = p } end
end

function Stub.pgFruechte(namen)
    g_fruitTypeManager.fruitTypes = {}
    for _, n in ipairs(namen) do
        local ft = { name = n, allowsSeeding = true, fillType = { title = n .. "-Titel" } }
        g_fruitTypeManager.fruitTypes[#g_fruitTypeManager.fruitTypes + 1] = ft
        g_fruitTypeManager.nameToFruitType[n] = ft
    end
end

function Stub.pgFlaechen(farmId, liste)
    g_farmlandManager.farmlands = {}
    Stub.farmlandData = {}
    for i, f in ipairs(liste) do
        g_farmlandManager.farmlands[#g_farmlandManager.farmlands + 1] = { id = i, farmId = farmId, field = { getAreaHa = function() return f.ha end } }
        Stub.farmlandData[i] = { areaHa = f.ha, fruitHistory = f.history or {}, lastGrassHarvest = f.schnitt }
    end
end

-- Fertige Leihliste fuer Ablauf-Tests: ersetzt den Aufbau aus dem Haendler (den prueft test_06 echt).
-- Nach reloadMod und vor Stub.start() aufrufen.
function Stub.pgListe(eintraege)
    local function pfad(mod, datei)
        if mod == nil or mod == "" then return datei end
        return (g_modNameToDirectory[mod] or (mod .. "/")) .. datei
    end
    PGL.ausHaendlerbestand = function()
        local liste = {}
        for _, e in ipairs(eintraege) do
            local n = { id = e.id, kategorie = e.kategorie, stufen = e.stufen or "DCBA", mod = e.mod or "", datei = e.datei,
                pfad = pfad(e.mod, e.datei), marke = e.marke or "", name = e.name or e.id, preis = e.preis or 0,
                selbstfahrer = e.selbstfahrer == true, fruechte = e.fruechte, partner = {} }
            for _, p in ipairs(e.partner or {}) do
                n.partner[#n.partner + 1] = { pfad = pfad(p.mod, p.datei), datei = p.datei, name = p.name or p.datei,
                    preis = p.preis or 0, fuer = p.fuer or "alle", fruechte = p.fruechte }
            end
            liste[#liste + 1] = n
        end
        return liste, {}
    end
end

-- Haendlerbestand fuer den echten Listenaufbau. item: { pfad, kat = { "TRACTORSM" }, preis, name, marke (Index),
-- ps, combos = { { xmlFilename = pfad } }, mod = "FS25_x", fruechte = "WHEAT BARLEY" (in der XML) }
function Stub.pgHaendler(eintraege)
    StoreSpecies = { VEHICLE = 1, PLACEABLE = 2 }
    StoreItemUtil = { loadSpecsFromXML = function(item) end }
    g_brandManager = { indexToBrand = { [1] = { title = "Claas" }, [2] = { title = "Fendt" }, [3] = { title = "Grimme" } } }
    local items = {}
    g_storeManager.items = {}
    for i, o in ipairs(eintraege) do
        local base = o.mod ~= nil and ("mods/" .. o.mod .. "/") or ""
        local item = { species = o.art or 1, showInStore = o.versteckt ~= true, isBundleItem = false, categoryNames = o.kat,
            price = o.preis, name = o.name, brandIndex = o.marke, xmlFilename = o.pfad, isMod = o.mod ~= nil,
            customEnvironment = o.mod, baseDir = base, specs = { power = o.ps, combinations = o.combos or {} } }
        items[i] = item
        g_storeManager.items[o.pfad] = item
        if o.fruechte ~= nil then VFS[o.pfad] = { ["vehicle.cutter#fruitTypes"] = o.fruechte } end
    end
    function g_storeManager:getItems() return items end
    function g_storeManager:getIsItemUnlocked(item) return true end
    function g_storeManager:getItemsByCombinationData(c)
        local out = {}
        for _, it in ipairs(items) do
            if c.xmlFilename == it.xmlFilename then out[#out + 1] = { storeItem = it } end
        end
        return out
    end
end

-- Kern-Dienst HW.vehicles.buyLoan nachgebaut (der echte kommt vom Kern, siehe scripts/programme/KERN-WUNSCH.md)
function Stub.pgAfterCore()
    function HW.vehicles.buyLoan(scheme, preis)
        if Stub.pg.sperre then return false, "sperre" end
        local farm = g_farmManager:getFarmById(scheme.farmId)
        if farm == nil or farm.money < preis then return false, "geld" end
        if #scheme.vehicles == 0 then return false, "keine_fahrzeuge" end
        if preis ~= 0 then g_currentMission:addMoney(-preis, scheme.farmId, MoneyType.SHOP_VEHICLE_BUY, true, false) end
        local liste = scheme.vehicles
        scheme.vehicles = {}
        scheme.spawnedVehicles = false
        for _, v in ipairs(liste) do
            v.propertyState = "OWNED"
            v.ownerFarmId = scheme.farmId
            HW.vehicles.fireBought(scheme.farmId, v, preis)
        end
        Stub.pg.bought = liste
        return true
    end
end

-- MoneyType schemePayout (RedTape registriert ihn selbst: SchemeSystem.lua:20)
if STUB_OPTS ~= nil and STUB_OPTS.pg then
    MoneyType.SCHEME_PAYOUT = MoneyType.register("schemePayout", "rt_ui_schemePayout")
    table.insert(FinanceStats.statNames, "schemePayout")
    FinanceStats.statNameToIndex["schemePayout"] = #FinanceStats.statNames
end

-- reloadMod{ alteRegeln = true }: Angebote wie vor den Regeln "2" (laufende alte Zusagen muessen so weiterlaufen)
local origStart = Stub.pgStartOrig or Stub.start
Stub.pgStartOrig = origStart
function Stub.start(...)
    if PG ~= nil and STUB_OPTS ~= nil and STUB_OPTS.alteRegeln then PG.angebotRegeln = function() end end
    return origStart(...)
end

-- ein Angebot erzeugen und von einem Hof annehmen (wie RedTape: initialise auf dem Server, dann createFarmScheme + selected)
function Stub.pgAngebot(index, tier)
    local rt = g_currentMission.RedTape
    local info = Stub.RT.RTSchemes[index]
    local offer = Stub.RT.RTScheme.new(index)
    offer.tier = tier or 1
    info.initialise(info, offer)
    table.insert(rt.SchemeSystem.availableSchemes[offer.tier] or {}, offer)
    return offer
end

function Stub.pgAnnehmen(offer, farmId)
    local rt = g_currentMission.RedTape
    local info = Stub.RT.RTSchemes[offer.schemeIndex]
    local sch = rt.SchemeSystem:registerSelectedScheme(offer, farmId)
    Stub.pgFlush()
    return sch
end

function Stub.pgAktive(farmId)
    return g_currentMission.RedTape.SchemeSystem.activeSchemesByFarm[farmId] or {}
end
