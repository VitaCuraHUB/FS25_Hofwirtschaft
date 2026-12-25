-- FS25_Hofwirtschaft - Betrieb (btr): Zugriff aufs Spiel an EINER Stelle (Fahrzeuge, Felder, Tiere, Hoefe,
-- FieldLeasing, BankCredit-Leitzins). Alles geschuetzt (pcall) und nil-sicher; jede Funktion liefert bei
-- Problemen einen harmlosen Ersatzwert. UNGETESTET im Spiel: Namen und Felder sind aus dem Quelltext von
-- BankCredit 1.1.0.1 und FieldLeasing 1.0.0.1 abgeleitet bzw. aus dem Grundspiel bekannt, nicht gemessen.

BtrGame = {}
local G = BtrGame

G.FL = "FS25_FieldLeasing"
-- getestete FieldLeasing-Versionen (zusaetzlich zur Freigabeliste der Einstellungsdatei)
G.FL_TESTED = { ["1.0.0.1"] = true }

local function try(fn, ...)
    local ok, a, b, c = pcall(fn, ...)
    if ok then return a, b, c end
    return nil
end

-- ------------------------------------------------------------------ Hoefe

-- Liste der Hof-Nummern (ohne Zuschauer-Hof 0)
function G.farmIds()
    local ids = {}
    local list = nil
    if g_farmManager ~= nil then
        if type(g_farmManager.getFarms) == "function" then list = try(g_farmManager.getFarms, g_farmManager) end
        if list == nil then list = g_farmManager.farms end
    end
    for _, farm in pairs(list or {}) do
        if type(farm) == "table" and type(farm.farmId) == "number" and farm.farmId > 0 and not farm.isSpectator and HW.vehicles.isRealFarm(farm.farmId) then
            ids[#ids + 1] = farm.farmId
        end
    end
    table.sort(ids)
    return ids
end

-- ------------------------------------------------------------------ Fahrzeuge

local function isOwned(vehicle)
    if VehiclePropertyState ~= nil and vehicle.propertyState ~= nil then
        return vehicle.propertyState == VehiclePropertyState.OWNED
    end
    return true
end

-- eigene (gekaufte, nicht geleaste) Fahrzeuge eines Hofs, ohne Paletten und BigBags. Vorschau-Fahrzeuge haben farm=0 und fallen heraus.
function G.fahrzeuge(farmId)
    local list = {}
    local sys = g_currentMission ~= nil and g_currentMission.vehicleSystem or nil
    if sys == nil or type(sys.vehicles) ~= "table" then return list end
    for _, v in pairs(sys.vehicles) do
        if type(v) == "table" and v.ownerFarmId == farmId and isOwned(v) and not HW.vehicles.istPalette(v) then
            list[#list + 1] = v
        end
    end
    table.sort(list, function(a, b) return tostring(G.fahrzeugId(a)) < tostring(G.fahrzeugId(b)) end)
    return list
end

function G.fahrzeugId(v)
    return v.uniqueId or v.id
end

function G.fahrzeugName(v)
    local n = try(function() return v:getFullName() end)
    if n == nil then n = v.configFileNameClean or v.typeName or "?" end
    return tostring(n)
end

function G.zeitwert(v)
    local p = try(function() return v:getSellPrice() end)
    if type(p) ~= "number" then return 0 end
    return p
end

function G.flottenwert(farmId)
    local sum = 0
    for _, v in ipairs(G.fahrzeuge(farmId)) do sum = sum + G.zeitwert(v) end
    return sum
end

-- Wearable: Schaden 0..1 (nil, wenn das Fahrzeug keinen Verschleiss kennt)
function G.schaden(v)
    return try(function() return v:getDamageAmount() end)
end

function G.setSchaden(v, wert)
    local ok = pcall(function() v:setDamageAmount(wert, true) end)
    return ok
end

-- Reparaturpreis laut Spiel (Wearable:getRepairPrice), nil wenn nicht messbar
function G.reparaturPreis(v)
    local p = try(function() return v:getRepairPrice() end)
    if type(p) == "number" then return p end
    return nil
end

-- Fahrzeuge, die einen Maschinenbruch bekommen koennen: Verschleiss bekannt, noch nicht fast hinueber
function G.bruchKandidaten(farmId)
    local list = {}
    for _, v in ipairs(G.fahrzeuge(farmId)) do
        local d = G.schaden(v)
        if type(d) == "number" and d < 0.8 and G.reparaturPreis(v) ~= nil then list[#list + 1] = v end
    end
    return list
end

-- ------------------------------------------------------------------ Felder und Tiere

-- Felder des Hofs mit dem, was gerade darauf steht. Jedes Element:
--   { id, ha, x, z, fruit (Fruchtindex, 0 = nichts), state (Wachstumszustand), anfaellig (Unwetter kann sie treffen),
--     wert (Euro, Ertragswert der stehenden Frucht; 0 wenn nichts steht) }
-- Quellen (Spiel 1.26): GS field/Field.lua (areaHa, posX, posZ), GS field/FieldState.lua (fruitTypeIndex, growthState erst nach update(x,z)
-- gueltig), GS fruits/FruitTypeDesc.lua (literPerSqm, minDisasterDestructionState, maxHarvestingGrowthState, regrows, fillType),
-- Preis: economyManager:getPricePerLiter (GS objects/Bale.lua:773). Fehlt etwas, gilt der Ersatzwert je ha (Einstellung "ertragErsatz").
-- Der Mittelpunkt heisst im Spiel getCenterOfFieldWorldPosition (GS FieldManager.lua:127), nicht getCenterPosition (Befund ab-04).
function G.feldStand(farmId, ersatzJeHa)
    local liste = {}
    pcall(function()
        for _, field in pairs(g_fieldManager:getFields()) do
            local farmland = field.farmland
            local owner = farmland ~= nil and g_farmlandManager:getFarmlandOwner(farmland.id) or nil
            if owner == farmId then
                local x, z
                if type(field.getCenterOfFieldWorldPosition) == "function" then
                    x, z = field:getCenterOfFieldWorldPosition()
                elseif type(field.getCenterPosition) == "function" then
                    x, z = field:getCenterPosition()
                end
                if x == nil then x, z = field.posX, field.posZ end
                local state = field.fieldState
                if state ~= nil and x ~= nil and type(state.update) == "function" then state:update(x, z) end
                local fruit = (state ~= nil and tonumber(state.fruitTypeIndex)) or 0
                local gs = (state ~= nil and tonumber(state.growthState)) or 0
                local ha = field.areaHa or field.fieldArea or 0
                -- stabile Nummer: Feldnummer des Spiels, sonst aus der Lage (die Reihenfolge von pairs ist nicht stabil)
                local nr = tonumber(field.fieldId) or tonumber(field.index)
                if nr == nil then nr = (x ~= nil and z ~= nil) and (math.floor(x) * 7919 + math.floor(z)) or (#liste + 1) end
                local e = { id = nr, ha = ha, x = x, z = z, fruit = fruit, state = gs, anfaellig = false, wert = 0 }
                if fruit > 0 and gs > 0 then
                    local desc = nil
                    if g_fruitTypeManager ~= nil then desc = try(function() return g_fruitTypeManager:getFruitTypeByIndex(fruit) end) end
                    if type(desc) == "table" then
                        e.anfaellig = BtrWetterCalc.anfaellig(gs, desc.minDisasterDestructionState, desc.maxHarvestingGrowthState)
                            and desc.regrows ~= true
                        local preis = nil
                        if desc.fillType ~= nil then
                            preis = try(function() return g_currentMission.economyManager:getPricePerLiter(desc.fillType.index) end)
                            if type(preis) ~= "number" then preis = desc.fillType.pricePerLiter end
                        end
                        e.wert = BtrWetterCalc.feldWert(ha, desc.literPerSqm, preis, ersatzJeHa)
                    else
                        -- Spiel ohne lesbare Fruchtbeschreibung (oder Attrappe): jede stehende Frucht gilt als empfindlich
                        e.anfaellig = true
                        e.wert = BtrWetterCalc.feldWert(ha, nil, nil, ersatzJeHa)
                    end
                end
                liste[#liste + 1] = e
            end
        end
    end)
    return liste
end

-- bestellte Flaeche in ha (stehende Frucht) auf Feldern des Hofs (Befund ab-04: lief vorher immer auf 0)
function G.bestellteHa(farmId)
    local ha = 0
    for _, f in ipairs(G.feldStand(farmId, 0)) do
        if f.fruit > 0 and f.state > 0 then ha = ha + f.ha end
    end
    return ha
end

-- gesamte Feldflaeche des Hofs in ha (auch unbestellt): Grundlage der Hagelpraemie. UNGETESTET.
function G.feldHa(farmId)
    local ha = 0
    pcall(function()
        for _, field in pairs(g_fieldManager:getFields()) do
            local farmland = field.farmland
            if farmland ~= nil and g_farmlandManager:getFarmlandOwner(farmland.id) == farmId then
                ha = ha + (field.areaHa or field.fieldArea or 0)
            end
        end
    end)
    return ha
end

-- Zahl der Tiere des Hofs. UNGETESTET.
function G.tiere(farmId)
    local n = 0
    pcall(function()
        for _, placeable in pairs(g_currentMission.placeableSystem.placeables) do
            if placeable.spec_husbandryAnimals ~= nil and placeable:getOwnerFarmId() == farmId then
                if placeable.getNumOfAnimals ~= nil then
                    n = n + (placeable:getNumOfAnimals() or 0)
                else
                    for _, cluster in pairs(placeable:getClusters() or {}) do n = n + (cluster.numAnimals or 0) end
                end
            end
        end
    end)
    return n
end

-- ------------------------------------------------------------------ BankCredit

-- Leitzins (aktueller Basissatz in Prozent) aus BankCredits InterestRateModel, sonst nil
function G.leitzins()
    local bc = HW.access.bc ~= nil and HW.access.bc() or nil
    if bc == nil or bc.rateModel == nil then return nil end
    local r = try(function() return bc.rateModel:getRate() end)
    if type(r) == "number" then return r end
    return nil
end

-- Bewertungsfaktor fuer Farmland in BankCredits Sicherheiten (CreditService.LIQUIDITY.farmland)
function G.liquiditaetFarmland()
    local credit = HW.access.env(HW.access.BC, "CreditService")
    if type(credit) == "table" and type(credit.LIQUIDITY) == "table" and type(credit.LIQUIDITY.farmland) == "number" then
        return credit.LIQUIDITY.farmland
    end
    return nil
end

-- ------------------------------------------------------------------ FieldLeasing

function G.flVorhanden()
    return HW.access.present(G.FL)
end

-- FieldLeasing da UND getestete oder freigegebene Version
function G.flNutzbar()
    if not G.flVorhanden() then return false end
    local v = HW.access.version(G.FL)
    if v == nil then return false end
    return G.FL_TESTED[v] == true or HW.settings.isReleased(G.FL, v)
end

function G.flManager()
    if not G.flNutzbar() then return nil end
    local m = HW.access.env(G.FL, "g_fieldLeasingManager")
    if type(m) == "table" then return m end
    return nil
end

-- Pachtvertraege: Liste { farmlandId, farmId, price, duration }. price = Kaufpreis des Farmlands
-- (FieldLeaseAgreement.price ist der Preis, nicht die Monatspacht).
function G.pachtVertraege(farmId)
    local list = {}
    local m = G.flManager()
    if m == nil or type(m.fieldLeaseAgreements) ~= "table" then return list end
    for farmlandId, a in pairs(m.fieldLeaseAgreements) do
        if type(a) == "table" and (farmId == nil or a.farmId == farmId) then
            list[#list + 1] = { farmlandId = a.farmlandId or farmlandId, farmId = a.farmId, price = a.price or 0,
                duration = a.duration or 0 }
        end
    end
    table.sort(list, function(a, b) return a.farmlandId < b.farmlandId end)
    return list
end

-- aktueller Kaufpreis eines Farmlands (BankCredit bewertet nach farmland.price), sonst der gemerkte Preis
function G.farmlandPreis(farmlandId, ersatz)
    local p = try(function() return g_farmlandManager:getFarmlandById(farmlandId).price end)
    if type(p) == "number" then return p end
    return ersatz or 0
end

-- Preisfaktor von FieldLeasing in Prozent des Kaufpreises je Jahr (priceMultiplier, Vorgabe 1,0)
function G.flProzent()
    local m = G.flManager()
    if m == nil or type(m.priceMultiplier) ~= "number" then return nil end
    return m.priceMultiplier
end

function G.flMindestdauer()
    local m = G.flManager()
    if m == nil then return nil end
    return m.minDuration
end

-- Mindestlaufzeit anheben (nur Laufzeit-Wert der fremden Mod, keine Datei). Liefert true, wenn geaendert.
function G.flSetzeMindestdauer(monate)
    local m = G.flManager()
    if m == nil or type(m.minDuration) ~= "number" or m.minDuration >= monate then return false end
    local ok = pcall(function()
        if type(m.updateMinDuration) == "function" then
            m:updateMinDuration(monate, false)
        else
            m.minDuration = monate
        end
    end)
    return ok
end

-- ------------------------------------------------------------------ Wetter (Spiel 1.26)
-- Quellen: MK environment/weather/Weather.lua (Dekompilat 1.25.1; forecastItems, weatherObjects, typeToWeatherObject, twister,
-- getWeatherObjectByIndex, getIsHailing), WeatherObject.lua (weatherType, variations mit weight/minHours/maxHours/wind, getIsAvailable),
-- WeatherInstance.lua (startDay, startDayTime in ms, duration in ms, variationIndex, objectIndex, season), GS environment/weather/Twister.lua
-- (rootNode, fadeValue). Zusaetzlich belegt durch Fremd-Mods im Archiv (TornadoPhysics: weather.twister.rootNode, WeatherObject.activate;
-- ChaosControl: WeatherObjectHail/Twister getIsAvailable; EasyDevControls: typeToWeatherObject, forecastItems).
-- UNGETESTET im Spiel: alle Namen dieses Abschnitts auf dem Dedicated Server (Pruefliste im Bericht entwurf-wetter).

function G.umwelt()
    return g_currentMission ~= nil and g_currentMission.environment or nil
end

function G.wetter()
    local env = G.umwelt()
    return env ~= nil and env.weather or nil
end

-- Spielzeit als Kennung (ms): Tag * 86.400.000 + Tageszeit
function G.jetzt()
    local env = G.umwelt()
    if env == nil then return nil end
    local tag, zeit = tonumber(env.currentMonotonicDay), tonumber(env.dayTime)
    if tag == nil or zeit == nil then return nil end
    return BtrWetterCalc.kennung(tag, zeit)
end

-- Tage je Monat des Spielstands (Server: daysPerPeriod der Umwelt; im Spielstand environment.xml "daysPerPeriod")
function G.tageProMonat()
    local env = G.umwelt()
    local d = env ~= nil and tonumber(env.daysPerPeriod) or nil
    if d == nil or d < 1 then return 1 end
    return d
end

-- "aus" (Naturkatastrophen abgeschaltet), "an", "sichtbar" (ein dritter Zustand ohne Zerstoerung, falls es ihn gibt), "unbekannt"
-- WeatherObjectHail.getIsAvailable: DISABLED = kein Hagel in der Vorhersage; update/activate: zerstoert nur bei ENABLED.
function G.katastrophen()
    local st = nil
    pcall(function() st = g_currentMission.missionInfo.disasterDestructionState end)
    local D = DisasterDestructionState
    if st == nil or D == nil then return "unbekannt" end
    if st == D.DISABLED then return "aus" end
    if st == D.ENABLED then return "an" end
    return "sichtbar"
end

local TYPEN = { "SUN", "PARTIALLY_CLOUDY", "CLOUDY", "RAIN", "SNOW", "HAIL", "TWISTER", "THUNDER" }
local function typName(weatherType)
    if WeatherType == nil or weatherType == nil then return nil end
    -- im Spiel 1.26 abgefragt sind nur die Werte (HAIL=6, TWISTER=7), eine Funktion getName ist nicht belegt
    for _, name in ipairs(TYPEN) do
        if WeatherType[name] == weatherType then return name end
    end
    local ok, name = pcall(function() return WeatherType.getName(weatherType) end)
    if ok and type(name) == "string" then return name end
    return nil
end

-- Wettertabellen der Karte in der Form, die BtrWetterCalc.jahresEreignisse erwartet, dazu Mittelwerte des Hagels
function G.saisons()
    local liste = {}
    local info = { windSumme = 0, windGewicht = 0, dauerStd = nil }
    local ok = pcall(G.saisonenLesen, liste, info)
    if not ok then return {}, { windSumme = 0, windGewicht = 0, dauerStd = nil } end     -- unlesbare Tabellen: wie "kein Wetter"
    return liste, info
end

function G.saisonenLesen(liste, info)
    local weather = G.wetter()
    if weather == nil or type(weather.weatherObjects) ~= "table" then return end
    local keys = {}
    for season in pairs(weather.weatherObjects) do keys[#keys + 1] = season end
    table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
    for _, season in ipairs(keys) do
        local s = { name = tostring(season), objekte = {} }
        for _, o in ipairs(weather.weatherObjects[season]) do
            local typ = typName(o.weatherType)
            local e, w = 0, 0
            for _, v in ipairs(o.variations or {}) do
                local g = tonumber(v.weight) or 1
                local mn = tonumber(v.minHours) or 1
                local mx = math.max(tonumber(v.maxHours) or mn, mn)
                w = w + g
                e = e + g * (mn + mx) / 2
                if typ == "HAIL" and type(v.wind) == "table" and tonumber(v.wind.windVelocity) ~= nil then
                    info.windSumme = info.windSumme + g * v.wind.windVelocity
                    info.windGewicht = info.windGewicht + g
                end
            end
            local dauer = (w > 0) and (e / w) or 1
            local verfuegbar = true
            if type(o.getIsAvailable) == "function" then
                local ok, res = pcall(o.getIsAvailable, o)
                if ok then verfuegbar = res == true end
            end
            if typ == "HAIL" and info.dauerStd == nil then info.dauerStd = dauer end
            s.objekte[#s.objekte + 1] = { typ = typ or "?", gewicht = tonumber(o.weight) or 1, dauerStd = dauer, verfuegbar = verfuegbar }
        end
        liste[#liste + 1] = s
    end
end

-- Die ersten Eintraege der Wettervorhersage (forecastItems[1] ist das laufende Wetter):
-- { key, typ, dauerMs, windKmh } in zeitlicher Reihenfolge
function G.vorhersage(anzahl)
    local items = {}
    local weather = G.wetter()
    if weather == nil or type(weather.forecastItems) ~= "table" then return items end
    for i = 1, math.min(#weather.forecastItems, anzahl or 4) do
        local it = weather.forecastItems[i]
        local ok = pcall(function()
            local obj = weather:getWeatherObjectByIndex(it.season, it.objectIndex)
            local typ = typName(obj.weatherType)
            local wind = nil
            local var = obj.getVariationByIndex ~= nil and obj:getVariationByIndex(it.variationIndex) or nil
            if var ~= nil and type(var.wind) == "table" then wind = tonumber(var.wind.windVelocity) end
            items[#items + 1] = { key = BtrWetterCalc.kennung(it.startDay, it.startDayTime), typ = typ or "?",
                dauerMs = tonumber(it.duration) or 0, windKmh = wind }
        end)
        if not ok then break end
    end
    return items
end

-- Lage des Twisters in Metern (x, z) oder nil, wenn er nicht da ist. fadeValue 0 = nicht sichtbar/nicht erzeugt.
function G.twisterPos()
    local weather = G.wetter()
    local tw = weather ~= nil and weather.twister or nil
    if tw == nil or tw.rootNode == nil then return nil end
    if tw.isSpawned == false then return nil end
    if type(tw.fadeValue) == "number" and tw.fadeValue <= 0 then return nil end
    local ok, x, _, z = pcall(getWorldTranslation, tw.rootNode)
    if not ok or type(x) ~= "number" then return nil end
    return x, z
end
