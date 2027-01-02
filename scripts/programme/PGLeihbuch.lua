-- FS25_Hofwirtschaft - Modul 2 Programme: eigene Leihliste (auch fuer RedTapes Leihen), sichere Abholung, Waisen,
-- Weiterverkaufs-Schutz, Sperre derselben Art, RedTape-Angebote abschalten und die Funktionen fuer die Seite
-- "Foerderung". Nur Server, ausser PG.geraete. Im Spiel UNGETESTET. Nur ASCII.
--
-- Warum eine eigene Liste: RedTape speichert nur die schon wiedergefundenen Fahrzeuge eines Programms. Was beim
-- Speichern noch als Kennung offen ist, waere danach fuer immer verloren und bliebe auf dem Hof.

PG = PG or {}
local unpack = unpack or table.unpack

-- RedTapes Programm-Nummern (system/SchemeList.lua)
local RT_DEMO = { [6] = true, [9] = true }                  -- Vorfuehrungen: als einzige kaeuflich
local RT_AUS = { 1, 2, 3, 6, 9 }                            -- Maehen, Ballenwicklung, Weidehaltung, Vorfuehrungen
local RT_STILLLEGUNG = 10
local STILL_SATZ = { A = 500, B = 450, C = 400, D = 350 }

-- ------------------------------------------------------------------ kleine Helfer

local function istLeih(v)
    local st = v ~= nil and v.propertyState or nil
    if st == nil then return false end
    return st == "MISSION" or (VehiclePropertyState ~= nil and st == VehiclePropertyState.MISSION)
end

local function wirdGeloescht(v)
    local weg = false
    pcall(function() weg = v:getIsBeingDeleted() == true end)
    return weg
end

local function fahrzeug(uid)
    local v = nil
    pcall(function() v = g_currentMission.vehicleSystem:getVehicleByUniqueId(uid) end)
    if v ~= nil and wirdGeloescht(v) then return nil end
    return v
end

local function eigentuemer(v)
    local f = nil
    pcall(function()
        if v.getOwnerFarmId ~= nil then f = v:getOwnerFarmId() else f = v.ownerFarmId end
    end)
    return f
end

local function fahrzeugName(v)
    local n = nil
    pcall(function() n = v:getFullName() end)
    return n or "?"
end

local function alleSchemes()
    local liste = {}
    local ss = PG.schemeSystem()
    for farmId, schemes in pairs(ss ~= nil and ss.activeSchemesByFarm or {}) do
        for _, s in ipairs(schemes) do liste[#liste + 1] = { scheme = s, farmId = farmId } end
    end
    return liste
end

local function aktivesScheme(farmId, id)
    local ss = PG.schemeSystem()
    for _, s in ipairs(ss ~= nil and ss.activeSchemesByFarm ~= nil and ss.activeSchemesByFarm[farmId] or {}) do
        if s.id == id then return s end
    end
    return nil
end

-- ------------------------------------------------------------------ Leihliste

local function eintrag(uid, scheme)
    PG.s.leih[uid] = { hof = scheme.farmId, prog = scheme.id, index = scheme.schemeIndex }
    scheme.hwGeliefert = true
end

-- ein Programm abgleichen: wiedergefundene Kennungen aufloesen, merken, Verlorenes wieder einhaengen
function PG.leihSyncScheme(scheme)
    if not HW.isServer() or scheme == nil then return end
    PG.fahrzeugeNachladen(scheme)
    local drin = {}
    for _, v in ipairs(scheme.vehicles or {}) do
        if v.uniqueId ~= nil then
            drin[v.uniqueId] = true
            eintrag(v.uniqueId, scheme)
        end
    end
    for _, uid in ipairs(scheme.pendingVehicleUniqueIds or {}) do
        drin[uid] = true
        eintrag(uid, scheme)
    end
    for uid, e in pairs(PG.s.leih) do
        if e.prog == scheme.id and not drin[uid] then
            local v = fahrzeug(uid)
            if v ~= nil and istLeih(v) and eigentuemer(v) == e.hof and scheme.vehicles ~= nil then
                table.insert(scheme.vehicles, v)
                scheme.spawnedVehicles = true
                scheme.hwGeliefert = true
                HW.log("pg", string.format("Leihliste: Fahrzeug wieder eingehaengt (Hof %s, %s)", tostring(e.hof), fahrzeugName(v)))
            end
        end
    end
end

function PG.leihSync()
    for _, a in ipairs(alleSchemes()) do PG.leihSyncScheme(a.scheme) end
end

-- Geraet zurueckgeben: eigene Anbaugeraete abhaengen, Ladung ausladen (wie RedTape), entfernen
function PG.leihEntfernen(v)
    HW.vehicles.freimachen(v)
    pcall(function() if v.spec_fillUnit ~= nil then v.spec_fillUnit:unloadFillUnits(true) end end)
    return HW.vehicles.remove(v)
end

-- Leihen ohne laufendes Programm abholen. Sitzt jemand drin, wird gewartet.
function PG.leihAbholen()
    if not HW.isServer() or PG.schemeSystem() == nil then return 0 end
    local aktiv, gebunden = {}, {}
    for _, a in ipairs(alleSchemes()) do
        aktiv[a.scheme.id] = true
        for _, v in ipairs(a.scheme.vehicles or {}) do
            if v.uniqueId ~= nil then gebunden[v.uniqueId] = true end
        end
        for _, uid in ipairs(a.scheme.pendingVehicleUniqueIds or {}) do gebunden[uid] = true end
    end
    local n, weg = 0, {}
    for uid, e in pairs(PG.s.leih) do
        if not aktiv[e.prog] then
            local v = fahrzeug(uid)
            if v == nil then
                e.fehlt = e.fehlt or HW.month()      -- nach dem Laden kommen Fahrzeuge erst nach und nach
                if HW.month() - e.fehlt >= 2 then weg[#weg + 1] = uid end
            elseif not istLeih(v) or gebunden[uid] then
                weg[#weg + 1] = uid                  -- gekauft oder gehoert zu einem anderen Programm
            elseif HW.vehicles.inUse(v) then
                if not e.wartet then
                    e.wartet = true
                    PG.melde(e.hof, "hinweis", "hw_pgl_msg_warten", fahrzeugName(v))
                end
            else
                local name = fahrzeugName(v)
                if PG.leihEntfernen(v) then
                    n = n + 1
                    weg[#weg + 1] = uid
                    PG.melde(e.hof, "still", "hw_pg_msg_abgeholt", name)
                    HW.log("pg", string.format("Leihliste: abgeholt (Hof %s, %s)", tostring(e.hof), name))
                end
            end
        end
    end
    for _, uid in ipairs(weg) do PG.s.leih[uid] = nil end
    return n
end

-- ------------------------------------------------------------------ Waisen: Leihgeraete ohne Programm

-- Alles, was zu einem Programm oder Feldauftrag gehoert. nil = nicht sicher feststellbar (dann keine Waisen).
local function gebundene()
    local set = {}
    local function fahrzeuge(liste)
        for _, v in ipairs(liste or {}) do
            if v.uniqueId ~= nil then set[v.uniqueId] = true end
        end
    end
    local function kennungen(liste)
        for _, uid in ipairs(liste or {}) do set[uid] = true end
    end
    if PG.schemeSystem() == nil or g_missionManager == nil or type(g_missionManager.missions) ~= "table" then return nil end
    for _, a in ipairs(alleSchemes()) do
        if #(a.scheme.pendingVehicleLoadingData or {}) > 0 then return nil end     -- laedt gerade
        fahrzeuge(a.scheme.vehicles)
        kennungen(a.scheme.pendingVehicleUniqueIds)
    end
    for _, liste in ipairs({ g_missionManager.missions, g_missionManager.missionsToDelete or {} }) do
        for _, m in ipairs(liste) do
            if #(m.pendingVehicleLoadingData or {}) > 0 then return nil end
            fahrzeuge(m.vehicles)
            kennungen(m.pendingVehicleUniqueIds)
        end
    end
    for uid in pairs(PG.s.leih) do set[uid] = true end       -- wird von selbst abgeholt
    return set
end

-- { uid, name, pfad } - nur anzeigen; zurueckgegeben wird allein per Knopf
function PG.waisen(farmId)
    local liste = {}
    if not HW.isServer() then return liste end
    local ok, set = pcall(gebundene)
    if not ok or set == nil then return liste end
    pcall(function()
        for _, v in pairs(g_currentMission.vehicleSystem.vehicles) do
            if v.uniqueId ~= nil and istLeih(v) and eigentuemer(v) == farmId and not set[v.uniqueId] and not wirdGeloescht(v) then
                liste[#liste + 1] = { uid = v.uniqueId, name = fahrzeugName(v), pfad = v.configFileName }
            end
        end
    end)
    table.sort(liste, function(a, b) return tostring(a.uid) < tostring(b.uid) end)
    return liste
end

-- ------------------------------------------------------------------ Geraete eines Angebots (beide Seiten)

local function lokalerPfad(p)
    if type(p) == "string" and string.sub(p, 1, 1) == "$" then
        pcall(function() p = NetworkUtil.convertFromNetworkFilename(p) end)
    end
    return p
end

local function markeVon(item)
    local name = ""
    pcall(function() name = g_brandManager.indexToBrand[item.brandIndex].title or "" end)
    return name
end

-- { pfad, name } aller Geraete. Angebote der Kultur fuehren sie in geraet1.. (nie vehicleToSpawn, sonst liefert
-- RedTape sofort), laufende Programme und RedTape in vehicleToSpawn1..
function PG.geraete(scheme)
    local liste = {}
    if scheme == nil or scheme.props == nil then return liste end
    local pr = scheme.props
    local feld = pr.geraet1 ~= nil and "geraet" or "vehicleToSpawn"
    local i = 1
    while pr[feld .. i] ~= nil do
        local pfad = lokalerPfad(pr[feld .. i])
        local item = PG.shopEintrag(pfad)
        local name = feld == "geraet" and pr["geraetName" .. i] or nil
        if item ~= nil then
            pfad = item.xmlFilename or pfad
            if name == nil and item.name ~= nil then name = PGL.anzeigeName(item.name, markeVon(item)) end
        end
        liste[#liste + 1] = { pfad = pfad, name = name or "?" }
        i = i + 1
    end
    return liste
end

function PG.geraeteProps(scheme, pfade, namen)
    for i = 1, 8 do scheme.props["geraet" .. i], scheme.props["geraetName" .. i] = nil, nil end
    for i, pfad in ipairs(pfade or {}) do
        scheme:setProp("geraet" .. i, HW.vehicles.netFilename(pfad))
        scheme:setProp("geraetName" .. i, namen[i] or "")
    end
end

-- Grundausstattung: unsere neuen Leihgeraete kommen ohne Zufalls-Ausstattung, damit Kaufpreis und Wert passen
function PG.grundausstattung(storeItem)
    local cfg = {}
    pcall(function() StoreItemUtil.loadSpecsFromXML(storeItem) end)
    for k, v in pairs(storeItem.defaultConfigurationIds or {}) do cfg[k] = v end
    return cfg
end

-- ------------------------------------------------------------------ Sperre derselben Art

PG.clientSperre = {}     -- Spieler-PC: farmId -> Gruppe -> Monat (kommt mit dem Zustand)

-- Monat, bis zu dem (ausschliesslich) der Hof diese Art nicht noch einmal bekommt, oder nil
function PG.gesperrtBis(farmId, prog)
    if prog.art ~= "test" and prog.art ~= "auflage" then return nil end
    local hof
    if HW.isServer() then hof = PG.s.sperre[farmId] else hof = PG.clientSperre[farmId] end
    local bis = hof ~= nil and hof[PG.gruppenSchluessel(prog)] or nil
    if bis ~= nil and bis > HW.month() then return bis end
    return nil
end

local function sperreSetzen(scheme)
    local p = PG.progFuerIndex(scheme.schemeIndex)
    if p == nil or (p.art ~= "test" and p.art ~= "auflage") or not PG.istNeu(scheme) then return end
    if not scheme.hwGeliefert or scheme.failedToLoadVehicles then return end
    PG.s.sperre[scheme.farmId] = PG.s.sperre[scheme.farmId] or {}
    PG.s.sperre[scheme.farmId][PG.gruppenSchluessel(p)] = HW.month() + PGR.NEU.sperreMonate
    HW.net.setState("pg", scheme.farmId)
end

-- ------------------------------------------------------------------ Haken an RedTapes Programm (immer aktiv)

local function vorDemEnde(scheme)
    PG.leihSyncScheme(scheme)
    sperreSetzen(scheme)
    local bleibt, frei = {}, {}
    for _, v in ipairs(scheme.vehicles or {}) do
        if istLeih(v) and HW.vehicles.inUse(v) then
            bleibt[v] = true                    -- bleibt in der Leihliste und wird spaeter abgeholt
            PG.melde(scheme.farmId, "hinweis", "hw_pgl_msg_warten", fahrzeugName(v))
        elseif istLeih(v) then
            HW.vehicles.freimachen(v)
            if v.uniqueId ~= nil then frei[#frei + 1] = v.uniqueId end
        end
    end
    if next(bleibt) ~= nil then
        for i = #scheme.vehicles, 1, -1 do
            if bleibt[scheme.vehicles[i]] then table.remove(scheme.vehicles, i) end
        end
    end
    return frei
end

function PG.leihHaken()
    local klasse = HW.access.env(HW.access.RT, "RTScheme")
    if type(klasse) ~= "table" then return false end
    if type(klasse.endScheme) == "function" then
        HW.hooks.wrap(klasse, "endScheme", "guard", function(orig, self, ...)
            local frei = nil
            if HW.isServer() then
                local ok, r = pcall(vorDemEnde, self)
                if ok then frei = r else HW.warnOnce("pg:vorende", "Abholung vor dem Ende: " .. tostring(r)) end
            end
            local r = orig(self, ...)
            for _, uid in ipairs(frei or {}) do
                if fahrzeug(uid) == nil then PG.s.leih[uid] = nil end
            end
            return r
        end, { label = "RTScheme.endScheme" })
    end
    if type(klasse.saveToXmlFile) == "function" then
        -- noch nicht wiedergefundene Fahrzeuge mitschreiben (RedTape schreibt nur self.vehicles)
        HW.hooks.wrap(klasse, "saveToXmlFile", "guard", function(orig, self, ...)
            local alt, neu = self.vehicles, nil
            pcall(function()
                if not HW.isServer() then return end
                PG.fahrzeugeNachladen(self)
                local offen = self.pendingVehicleUniqueIds
                if offen == nil or #offen == 0 then return end
                neu = {}
                for _, v in pairs(self.vehicles or {}) do neu[#neu + 1] = v end
                for _, uid in ipairs(offen) do neu[#neu + 1] = { uniqueId = uid } end
                alt = self.vehicles
            end)
            if neu == nil then return orig(self, ...) end
            self.vehicles = neu
            local ok, err = pcall(orig, self, ...)
            self.vehicles = alt
            if not ok then error(err, 0) end
        end, { label = "RTScheme.saveToXmlFile" })
    end
    if type(klasse.getVehicleConfiguration) == "function" then
        HW.hooks.wrap(klasse, "getVehicleConfiguration", "pg", function(orig, self, storeItem, ...)
            if PG.istNeu(self) and PG.progFuerIndex(self.schemeIndex) ~= nil then return PG.grundausstattung(storeItem) end
            return orig(self, storeItem, ...)
        end, { label = "RTScheme.getVehicleConfiguration" })
    end
    return true
end

-- Waehrend RedTape im Monatswechsel ueber die laufenden Programme geht, darf keines aus der Liste verschwinden
-- (sonst wird das naechste uebersprungen). Die Enden werden gemerkt und danach ausgefuehrt.
function PG.schleifenHaken()
    local klasse = HW.access.env(HW.access.RT, "RTSchemeSystem")
    if type(klasse) ~= "table" or type(klasse.endActiveScheme) ~= "function" or type(klasse.periodChanged) ~= "function" then
        return false
    end
    HW.hooks.wrap(klasse, "endActiveScheme", "guard", function(orig, self, id, farmId, ...)
        if PG.inSchleife ~= nil then
            PG.inSchleife[#PG.inSchleife + 1] = { self, id, farmId }
            return
        end
        return orig(self, id, farmId, ...)
    end, { label = "RTSchemeSystem.endActiveScheme" })
    return HW.hooks.wrap(klasse, "periodChanged", "pg", function(orig, self, ...)
        if not HW.isServer() then return orig(self, ...) end
        PG.inSchleife = {}
        local ok, err = pcall(orig, self, ...)
        local offen = PG.inSchleife
        PG.inSchleife = nil
        for _, e in ipairs(offen) do
            local okE, errE = pcall(e[1].endActiveScheme, e[1], e[2], e[3])
            if not okE then HW.log("pg", "Programm beenden nach dem Monatswechsel: " .. tostring(errE)) end
        end
        if not ok then error(err, 0) end
    end, { label = "RTSchemeSystem.periodChanged" })
end

-- ------------------------------------------------------------------ RedTapes Angebote

-- offene Angebote dieser Programme still entfernen (keine Meldung je Angebot). Laeuft beim Start, ehe jemand da ist.
function PG.angeboteStillEntfernen(set)
    local ss = PG.schemeSystem()
    local n = 0
    for _, offene in pairs(ss ~= nil and ss.availableSchemes or {}) do
        for i = #offene, 1, -1 do
            if set[offene[i].schemeIndex] then
                table.remove(offene, i)
                n = n + 1
            end
        end
    end
    return n
end

function PG.rtAngeboteAus()
    if type(HW.rt.override) ~= "function" then return false end
    local set = {}
    for _, id in ipairs(RT_AUS) do
        set[id] = true
        HW.rt.override("pg", "RTSchemes", id, "availabilityProbability", 0)
    end
    local ids = HW.access.env(HW.access.RT, "RTSchemeIds")
    if HW.settings.isOn("P3") and type(ids) == "table" and ids.CROP_PROMOTION ~= nil then set[ids.CROP_PROMOTION] = true end
    local n = PG.angeboteStillEntfernen(set)
    if n > 0 then HW.log("pg", string.format("%d alte Angebote von RedTape entfernt", n)) end
    return true
end

-- Stilllegung: neue Zusagen (Marke beim Annehmen) bekommen die neuen Saetze, laufende die alten
function PG.stilllegungAnpassen()
    local tbl = HW.access.env(HW.access.RT, "RTSchemes")
    local info = type(tbl) == "table" and rawget(tbl, RT_STILLLEGUNG) or nil
    if type(info) ~= "table" or type(info.evaluate) ~= "function" or info.hwStill then return false end
    local auswerten, waehlen = info.evaluate, info.selected
    HW.rt.override("pg", "RTSchemes", RT_STILLLEGUNG, "hwStill", true)
    HW.rt.override("pg", "RTSchemes", RT_STILLLEGUNG, "selected", function(def, scheme, tier, ...)
        if scheme ~= nil and scheme.setProp ~= nil then scheme:setProp("regel", PG.REGEL) end
        if type(waehlen) == "function" then return waehlen(def, scheme, tier, ...) end
    end)
    HW.rt.override("pg", "RTSchemes", RT_STILLLEGUNG, "evaluate", function(def, scheme, tier, ...)
        local stufe = PG.istNeu(scheme) and def.tiers ~= nil and def.tiers[tier] or nil
        if stufe == nil then return auswerten(def, scheme, tier, ...) end
        local alt = stufe.bonusPerHa
        stufe.bonusPerHa = STILL_SATZ[PG.stufe(tier)] or STILL_SATZ.D
        local res = { pcall(auswerten, def, scheme, tier, ...) }
        stufe.bonusPerHa = alt
        if not res[1] then error(res[2], 0) end
        return unpack(res, 2)
    end)
    return true
end

-- ------------------------------------------------------------------ Angenommenes Angebot verschwindet
-- RedTapes Angebote gelten fuer alle Hoefe einer Stufe: nichts loeschen, nur fuer den annehmenden Hof ausblenden.

PG.clientGenommen = {}     -- Spieler-PC: farmId -> Angebots-Kennung -> true (kommt mit dem Zustand)

function PG.genommen(farmId, id)
    local hof
    if HW.isServer() then hof = PG.s.genommen[farmId] else hof = PG.clientGenommen[farmId] end
    return hof ~= nil and hof[id] == true
end

-- RedTapes Liste im Menue (Server mit Bild und Spieler-PC)
function PG.listenHaken()
    local klasse = HW.access.env(HW.access.RT, "RTSchemeSystem")
    if type(klasse) ~= "table" or type(klasse.getAvailableSchemesForCurrentFarm) ~= "function" then return false end
    return HW.hooks.wrap(klasse, "getAvailableSchemesForCurrentFarm", "pg", function(orig, self, ...)
        local liste = orig(self, ...)
        local farmId = nil
        pcall(function() farmId = g_currentMission:getFarmId() end)
        if farmId == nil or type(liste) ~= "table" then return liste end
        local rest = {}
        for _, s in ipairs(liste) do
            if not PG.genommen(farmId, s.id) then rest[#rest + 1] = s end
        end
        return rest
    end, { label = "RTSchemeSystem.getAvailableSchemesForCurrentFarm" })
end

function PG.annahmeHaken()
    PG.listenHaken()
    local klasse = HW.access.env(HW.access.RT, "RTSchemeSystem")
    if type(klasse) ~= "table" or type(klasse.registerSelectedScheme) ~= "function" then return false end
    return HW.hooks.wrap(klasse, "registerSelectedScheme", "pg", function(orig, self, angebot, farmId, ...)
        local r = orig(self, angebot, farmId, ...)
        if not HW.isServer() or angebot == nil then return r end
        for _, s in ipairs(self.activeSchemesByFarm ~= nil and self.activeSchemesByFarm[farmId] or {}) do
            if s.schemeIndex == angebot.schemeIndex and not s.hwAbbruch then
                PG.s.genommen[farmId] = PG.s.genommen[farmId] or {}
                PG.s.genommen[farmId][angebot.id] = true
                HW.net.setState("pg", farmId)
                break
            end
        end
        return r
    end, { label = "RTSchemeSystem.registerSelectedScheme" })
end

-- abgelaufene Angebote muss sich niemand mehr merken
function PG.genommenPflegen()
    local ss = PG.schemeSystem()
    if ss == nil then return end
    local offen = {}
    for _, liste in pairs(ss.availableSchemes or {}) do
        for _, o in pairs(liste) do offen[o.id] = true end
    end
    for _, hof in pairs(PG.s.genommen) do
        local alt = {}
        for id in pairs(hof) do
            if not offen[id] then alt[#alt + 1] = id end
        end
        for _, id in ipairs(alt) do hof[id] = nil end
    end
end

-- Zustand je Hof fuer die Spieler-PCs: Sperren, angenommene Angebote, Kultur-Programme ohne Maschine
function PG.zustandSchreiben(t, farmId)
    if farmId == nil or farmId == 0 then return end
    t.sperre = PG.s.sperre[farmId]
    t.genommen = PG.s.genommen[farmId]
    for _, a in ipairs(PG.aktive(farmId)) do
        local run = PG.s.run[a.scheme.id]
        if a.prog.art == "kultur" and run ~= nil and (run.gekauft or run.zurueck) then
            t.ohneMaschine = t.ohneMaschine or {}
            t.ohneMaschine[a.scheme.id] = true
        end
    end
end

function PG.zustandLesen(t, farmId)
    if HW.isServer() or type(t) ~= "table" or farmId == nil or farmId == 0 then return end
    PG.listenHaken()
    PG.clientSperre[farmId] = type(t.sperre) == "table" and t.sperre or nil
    PG.clientGenommen[farmId] = type(t.genommen) == "table" and t.genommen or nil
    if type(t.ohneMaschine) == "table" then
        for _, a in ipairs(PG.aktive(farmId)) do
            if t.ohneMaschine[a.scheme.id] then a.scheme.props.mit = "0" end
        end
    end
    pcall(function() g_messageCenter:publish(MessageType.RT_DATA_UPDATED) end)
end

-- ------------------------------------------------------------------ Kein Gewinn durch Weiterverkauf

-- nach einem Leihkauf: Nachlass und gezahlten Betrag je Fahrzeug merken
function PG.rueckMerken(farmId, fahrzeuge, listenpreis, preis)
    local nachlass = math.max(0, listenpreis - preis)
    if nachlass <= 0 or #fahrzeuge == 0 then return end
    local werte = {}
    for i, v in ipairs(fahrzeuge) do
        local item = nil
        pcall(function() item = g_storeManager:getItemByXMLFilename(v.configFileName or v.xml) end)
        werte[i] = item ~= nil and tonumber(item.price) or 1
    end
    local nl, gz = PGR.verteile(nachlass, werte), PGR.verteile(preis, werte)
    for i, v in ipairs(fahrzeuge) do
        if v.uniqueId ~= nil then
            PG.s.rueck[v.uniqueId] = { hof = farmId, nachlass = nl[i], gezahlt = gz[i], bis = HW.month() + PGR.NEU.halteMonate,
                name = fahrzeugName(v) }
        end
    end
end

function PG.weiterverkauft(farmId, vehicle, erloes, meldung)
    local uid = vehicle ~= nil and vehicle.uniqueId or nil
    local e = uid ~= nil and PG.s.rueck[uid] or nil
    if e == nil or e.hof ~= farmId then return false end
    PG.s.rueck[uid] = nil
    if HW.month() >= e.bis then return false end
    local rueck = PGR.rueckVerkauf(e.nachlass, erloes, e.gezahlt)
    if rueck <= 0 then return false end
    local gebucht = HW.money.book(farmId, -rueck, "pg_rueckzahlung")
    local z = PG.jahrZeile(farmId, HW.yearOf())
    z.rueck = z.rueck + gebucht
    PG.melde(farmId, "hinweis", meldung or "hw_pgl_msg_rueck", e.name, { geld = -gebucht })
    return true
end

-- Die Bank verwertet ohne Verkauf (alles ueber HW.vehicles.remove): angerechnet wird dem Hof nur der Versteigerungs-
-- erloes (Schaetzwert minus Abschlag), also zaehlt auch nur der als Erloes
function PG.rueckBankHaken()
    return HW.hooks.wrap(HW.vehicles, "remove", "pg_rueck", function(orig, vehicle, ...)
        local farmId, uid, wert = nil, nil, nil
        pcall(function()
            uid = vehicle.uniqueId
            farmId = eigentuemer(vehicle)
            if uid ~= nil and PG.s.rueck[uid] ~= nil then
                if vehicle.getSellPrice ~= nil then wert = vehicle:getSellPrice() else wert = HW.vehicles.valueOf(vehicle) end
            end
        end)
        local ok = orig(vehicle, ...)
        if ok and wert ~= nil and HW.isServer() then
            local verlust = tonumber(HW.settings.get("B9", "fzPfandVerlust")) or 50
            PG.weiterverkauft(farmId, { uniqueId = uid }, math.floor(wert * (100 - verlust) / 100), "hw_pgl_msg_rueck_bank")
        end
        return ok
    end, { label = "HW.vehicles.remove" })
end

-- ------------------------------------------------------------------ Kern der Haken: Start, Stunde, Monat, Speichern

function PG.leihbuchStart()
    if not HW.isServer() then return end
    PG.schleifenHaken()
    PG.annahmeHaken()
    -- Merker am Dienst und an der Mission: beide werden mit einem neuen Spielstand neu aufgebaut
    if not HW.vehicles.pgRueck then
        HW.vehicles.pgRueck = true
        HW.vehicles.onSold(function(farmId, vehicle, erloes) PG.weiterverkauft(farmId, vehicle, erloes) end)
        PG.rueckBankHaken()
    end
    PG.rtAngeboteAus()
    PG.stilllegungAnpassen()
    PG.leihSync()
    PG.messScan()
    if g_currentMission ~= nil and not g_currentMission.hwMess and g_currentMission.addUpdateable ~= nil then
        g_currentMission.hwMess = true
        g_currentMission:addUpdateable({ update = function(_, dt) PG.messTick(dt) end })
    end
end

function PG.leihbuchStunde()
    if not HW.isServer() then return end
    PG.leihSync()
    PG.leihAbholen()
    PG.messScan()
    PG.zielPruefen()
end

function PG.leihbuchMonat(monat)
    PG.leihbuchStunde()
    for uid, e in pairs(PG.s.rueck) do
        if monat >= e.bis then PG.s.rueck[uid] = nil end
    end
    PG.genommenPflegen()
end

function PG.leihbuchSichern()
    if HW.isServer() then PG.leihSync() end
end

function PG.leihbuchHofWeg(farmId)
    for uid, e in pairs(PG.s.leih) do
        if e.hof == farmId then PG.s.leih[uid] = nil end
    end
    for uid, e in pairs(PG.s.rueck) do
        if e.hof == farmId then PG.s.rueck[uid] = nil end
    end
    PG.s.sperre[farmId] = nil
    PG.s.genommen[farmId] = nil
end

-- ------------------------------------------------------------------ Lieferungen an die Seite "Foerderung"

local function hofStufe(farmId)
    local tier = nil
    pcall(function() tier = HW.access.rt().PolicySystem:getProgressForFarm(farmId).tier end)
    return tier
end

local function machtMaschine(prog, scheme, farmId)
    if prog.art == "test" or prog.art == "auflage" then return true end
    return prog.art == "kultur" and scheme.props.maschine == "1" and HW.plan.get(farmId, "p3_maschine") == "mit"
end

-- Was verhindert die Annahme? Textschluessel und Wert, oder nil
function PG.angebotGrund(farmId, prog, scheme)
    if scheme.props.leer == "1" then return "hw_pg_zeile_leer" end
    local bis = PG.istNeu(scheme) and PG.gesperrtBis(farmId, prog) or nil
    if bis ~= nil then return "hw_pgl_msg_gesperrt", { monat = bis } end
    local belegt, warum, n = PG.belegtDurch(farmId, prog, scheme)
    if belegt ~= nil then return PG.belegtGrund(prog, belegt, warum, n) end
    if prog.art == "kultur" then
        local ha, min = PG.eigeneHa(farmId), PG.cfg("P3", "minHa")
        if ha + 1e-9 < min then
            return { key = "hw_pgs_grund_flaeche", math.floor(min * 10 + 0.5) / 10, math.floor(ha * 10 + 0.5) / 10 }
        end
    end
    if machtMaschine(prog, scheme, farmId) then
        local items = {}
        for _, g in ipairs(PG.geraete(scheme)) do
            local item = PG.shopEintrag(g.pfad)
            if item ~= nil then items[#items + 1] = item end
        end
        if #items == 0 then
            local item = PG.shopEintrag(scheme.props.leihPfad)
            if item ~= nil then items[1] = item end
        end
        if #items > 0 and not PG.rolleErlaubt(farmId, { pfad = items[1].xmlFilename }) then return "hw_pg_msg_abbruch_rolle" end
        if prog.art ~= "kultur" and #items > 0 and not PG.platzFuer(items) then return "hw_pg_msg_abbruch_platz" end
    end
    return nil
end

-- offene Angebote dieses Hofs, auch die von RedTape (prog = nil)
function PG.angebote(farmId)
    local liste = {}
    local ss = PG.schemeSystem()
    if ss == nil then return liste end
    local belegt = {}
    local schemes = HW.access.env(HW.access.RT, "RTSchemes")
    for _, s in ipairs(ss.activeSchemesByFarm ~= nil and ss.activeSchemesByFarm[farmId] or {}) do
        local info = schemes ~= nil and schemes[s.schemeIndex] or nil
        if info ~= nil and info.duplicationKey ~= nil then belegt[info.duplicationKey] = true end
    end
    local tier = hofStufe(farmId)
    local stufen = {}
    if tier ~= nil then
        stufen[1] = ss.availableSchemes[tier]
    else
        for _, offene in pairs(ss.availableSchemes or {}) do stufen[#stufen + 1] = offene end
    end
    for _, offene in ipairs(stufen) do
        for _, scheme in ipairs(offene) do
            local prog = PG.progFuerIndex(scheme.schemeIndex)
            local info = schemes ~= nil and schemes[scheme.schemeIndex] or nil
            -- Geraetetests und die Kultur zeigen sich auch bei belegter Art (mit Grund), alles andere wie in RedTapes Liste
            -- Praemien und Erstattungen laufen je Hof nur einmal: laeuft sie schon, steht sie unter "Laeuft" und nicht nochmal hier
            local doppelt = info ~= nil and belegt[info.duplicationKey] == true
            if prog ~= nil and (prog.art == "test" or prog.art == "auflage" or prog.art == "kultur") then doppelt = false end
            if not PG.genommen(farmId, scheme.id) and not doppelt then
                prog = PG.progVon(farmId, scheme, prog)
                local e = { scheme = scheme, prog = prog }
                if prog ~= nil then e.grundKey, e.grundWert = PG.angebotGrund(farmId, prog, scheme) end
                liste[#liste + 1] = e
            end
        end
    end
    return liste
end

-- Kaufpreis einer RedTape-Vorfuehrung (RedTape wuerfelt 75 bis 85 Prozent, hier fest 80)
function PG.rtPreis(scheme)
    if not RT_DEMO[scheme.schemeIndex] or #(scheme.vehicles or {}) == 0 then return nil end
    local summe = 0
    for _, v in ipairs(scheme.vehicles) do
        local ok, p = pcall(v.getPrice, v)
        if not ok or tonumber(p) == nil then return nil end
        summe = summe + p
    end
    return math.floor(summe * 0.8)
end

-- laufende Leihen dieses Hofs
function PG.leihen(farmId)
    local liste = {}
    local ss = PG.schemeSystem()
    for _, scheme in ipairs(ss ~= nil and ss.activeSchemesByFarm ~= nil and ss.activeSchemesByFarm[farmId] or {}) do
        PG.fahrzeugeNachladen(scheme)
        local prog = PG.progVon(farmId, scheme, PG.progFuerIndex(scheme.schemeIndex))
        local leihe
        if prog ~= nil then
            leihe = prog.art == "test" or prog.art == "auflage" or (prog.art == "kultur" and scheme.props.mit == "1")
        else
            leihe = #(scheme.vehicles or {}) > 0 or scheme.props.vehicleToSpawn1 ~= nil
        end
        if leihe then
            local run = PG.s.run[scheme.id]
            local e = { scheme = scheme, prog = prog, run = run, ende = tonumber(scheme.props.endMonth) }
            if prog == nil then
                e.preis = PG.rtPreis(scheme)
            elseif #(scheme.vehicles or {}) > 0 then
                e.preis = PG.preisJetzt(scheme, prog, run)
            end
            if PG.istAufgabe(scheme) then
                e.ist, e.ziel = PG.aufgabeStand(scheme)
                e.einheit, e.geschafft = "ha", PG.aufgabeGeschafft(scheme)
            elseif prog ~= nil and prog.art == "auflage" then
                e.ist, e.ziel = run ~= nil and run.stunden or 0, PG.p2Soll(scheme, tonumber(scheme.props.monate) or 1)
                e.einheit, e.geschafft = "h", e.ist + 1e-9 >= e.ziel
            elseif prog ~= nil and prog.art == "kultur" then
                local ha = run ~= nil and run.ausgewertet and run.flaeche or nil
                if ha == nil then pcall(function() ha = PG.kulturFlaeche(farmId, scheme.props.fruitType) end) end
                e.ist, e.ziel, e.einheit = ha or 0, PG.cfg("P3", "minHa"), "ha"
                if run ~= nil and run.ausgewertet then e.geschafft = run.erfuellt == true
                else e.geschafft = e.ist + 1e-9 >= e.ziel end
            end
            local g = PG.geraete(scheme)
            e.pfad = g[1] ~= nil and g[1].pfad or nil
            liste[#liste + 1] = e
        end
    end
    return liste
end

-- Klick von der Seite: Server, Mod aktiv, eigener Hof (und das Recht "Fahrzeuge kaufen", wenn eine Maschine dranhaengt)
local function klickOk(farmId, connection, mitMaschine)
    if not HW.isServer() or HW.state() ~= "normal" then return false, "hw_pg_msg_abbruch_ruht" end
    local von = PG.absender(connection)
    if von ~= nil and not PG.darf(connection, von, farmId, mitMaschine) then
        if von == farmId then return false end      -- PG.darf hat das fehlende Recht schon gemeldet
        return false, "hw_pg_msg_recht"
    end
    return true
end

local function rtSenden(klasseName, ...)
    local ev = HW.access.env(HW.access.RT, klasseName)
    if ev == nil or g_client == nil then return false end
    g_client:getServerConnection():sendEvent(ev.new(...))
    return true
end

function PG.annehmen(farmId, id, connection)
    local gefunden = nil
    for _, a in ipairs(PG.angebote(farmId)) do
        if a.scheme.id == id then gefunden = a end
    end
    if gefunden == nil then return false, "hw_pgl_msg_weg" end
    local prog, scheme = gefunden.prog, gefunden.scheme
    local maschine
    if prog ~= nil then maschine = machtMaschine(prog, scheme, farmId) else maschine = scheme.props.vehicleToSpawn1 ~= nil end
    local ok, grund = klickOk(farmId, connection, maschine)
    if not ok then return false, grund end
    local grundKey = gefunden.grundKey
    if type(grundKey) == "table" then return false, grundKey.key, grundKey[1], grundKey[2] end
    if grundKey ~= nil then return false, grundKey, gefunden.grundWert end
    if prog ~= nil and PG.schonAktiv(farmId, prog) then return false, "hw_pg_msg_schon_aktiv" end
    PG.eigeneAnnahme = PG.annahmeSchluessel(farmId, scheme)      -- sonst haelt PG.klickHaken den Server fuer einen Spieler ohne Hof
    local gesendet = rtSenden("RTSchemeSelectedEvent", scheme, farmId)
    PG.eigeneAnnahme = nil                  -- laeuft sofort durch: danach darf keine Freigabe liegen bleiben
    if not gesendet then return false, "hw_pgl_msg_weg" end
    return true
end

function PG.kaufenPerKnopf(farmId, id, connection)
    local ok, grund = klickOk(farmId, connection, true)
    if not ok then return false, grund end
    local scheme = aktivesScheme(farmId, id)
    if scheme == nil then return false, "hw_pgl_msg_weg" end
    if PG.progFuerIndex(scheme.schemeIndex) ~= nil then
        if PG.kaufen(scheme, "hinweis") then return true end
        return false            -- den Grund hat PG.kaufen schon gemeldet
    end
    PG.fahrzeugeNachladen(scheme)
    local preis = PG.rtPreis(scheme)
    if preis == nil then return false, "hw_pg_msg_kauf_nicht_moeglich" end
    local gekauft, warum = HW.vehicles.buyLoan(scheme, preis)
    if not gekauft then return false, warum == "geld" and "hw_pg_msg_kauf_geld" or "hw_pg_msg_kauf_abgelehnt", { geld = preis } end
    PG.melde(farmId, "hinweis", "hw_pg_msg_gekauft", "", { geld = preis })
    PG.beende(scheme)
    return true
end

function PG.kulturZurueck(scheme)
    for _, v in ipairs(scheme.vehicles) do
        if HW.vehicles.inUse(v) then return false, "hw_pgl_msg_besetzt" end
    end
    for i = #scheme.vehicles, 1, -1 do
        local v = scheme.vehicles[i]
        local uid, name = v.uniqueId, fahrzeugName(v)
        if not PG.leihEntfernen(v) then return false, "hw_pgl_msg_weg" end
        table.remove(scheme.vehicles, i)
        if uid ~= nil then PG.s.leih[uid] = nil end
        PG.melde(scheme.farmId, "still", "hw_pg_msg_abgeholt", name)
    end
    PG.kulturBehalten(scheme, PG.lauf(scheme, "kultur"), "zurueck")
    return true
end

function PG.zurueckgeben(farmId, id, connection)
    local uid = string.match(tostring(id), "^waise:(.+)$")
    local scheme = uid == nil and aktivesScheme(farmId, id) or nil
    local prog = scheme ~= nil and PG.progFuerIndex(scheme.schemeIndex) or nil
    -- das Kaufrecht nur, wenn ein Geraet weggeht
    local ok, grund = klickOk(farmId, connection, scheme == nil or PG.brauchtKaufrecht(scheme, prog))
    if not ok then return false, grund end
    if scheme == nil then
        for _, w in ipairs(PG.waisen(farmId)) do
            if w.uid == (uid or id) then
                local v = fahrzeug(w.uid)
                if v == nil then return false, "hw_pgl_msg_weg" end
                if HW.vehicles.inUse(v) then return false, "hw_pgl_msg_besetzt" end
                if not PG.leihEntfernen(v) then return false, "hw_pgl_msg_weg" end
                HW.log("pg", string.format("Leihgeraet ohne Programm zurueckgegeben: Hof %s, %s", tostring(farmId), w.name))
                return true
            end
        end
        return false, "hw_pgl_msg_weg"
    end
    PG.fahrzeugeNachladen(scheme)
    -- Kultur: nur das Geraet geht zurueck, die Teilnahme (und die Praemie) bleibt. Ohne Geraet gibt es nichts
    -- zurueckzugeben - das Programm beendet allein PG.beendenPerKnopf.
    if prog ~= nil and prog.art == "kultur" then
        if scheme.props.mit ~= "1" or scheme.pendingVehicleUniqueIds ~= nil
            or #(scheme.pendingVehicleLoadingData or {}) > 0 or #(scheme.vehicles or {}) == 0 then
            return false, "hw_pgl_msg_weg"
        end
        return PG.kulturZurueck(scheme)
    end
    if prog ~= nil then PG.vorzeitig(prog, scheme) end
    PG.beende(scheme)
    return true
end

-- Knopf "Beenden": Programme ohne Geraet (bei der Kultur: solange keine Maschine da ist)
function PG.beendenPerKnopf(farmId, id, connection)
    local scheme = aktivesScheme(farmId, id)
    if scheme == nil then return false, "hw_pgl_msg_weg" end
    local prog = PG.progFuerIndex(scheme.schemeIndex)
    local ok, grund = klickOk(farmId, connection, PG.brauchtKaufrecht(scheme, prog))
    if not ok then return false, grund end
    PG.fahrzeugeNachladen(scheme)
    if prog ~= nil then
        local run = PG.s.run[scheme.id]
        if prog.art == "test" or prog.art == "auflage" then return false, "hw_pgl_msg_weg" end
        if prog.art == "kultur" and (#(scheme.vehicles or {}) > 0 or scheme.pendingVehicleUniqueIds ~= nil
            or #(scheme.pendingVehicleLoadingData or {}) > 0 or (run ~= nil and run.ausgewertet)) then
            return false, "hw_pgl_msg_weg"
        end
        PG.vorzeitig(prog, scheme)
    end
    PG.beende(scheme)
    return true
end
