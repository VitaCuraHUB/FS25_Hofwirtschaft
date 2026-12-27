-- FS25_Hofwirtschaft - Modul 2 Programme: Leihliste (nur Server).
-- Die Liste der Leihmaschinen entsteht zur Laufzeit aus dem Haendlerbestand des laufenden Spiels (g_storeManager).
-- Damit passt sie zu jedem Mod-Paket und jeder Karte; eine Datei leihliste.xml gibt es nicht mehr (eine alte Datei
-- im modSettings-Ordner wird nicht gelesen). Clients brauchen die Liste nicht: Auswahl und Fahrzeug-Props entstehen
-- auf dem Server, die Clients bekommen sie ueber RedTapes Ereignisse.
-- Eintrag: id, kategorie, stufen ("DCBA"), mod, datei, pfad, marke, name, preis, selbstfahrer, fruechte, partner[]
-- Vorsatz (partner): mod, datei, pfad, name, preis, fuer ("getreide" | "mais" | "alle"), fruechte (Menge oder nil)
-- Spielquellen: StoreManager.lua getItems / getItemsByCombinationData, StoreItemUtil.loadSpecsFromXML, Cutter.lua
-- (vehicle.cutter#fruitTypes bzw. #fruitTypeCategories). Im Spiel ungetestet. Nur ASCII.

PGL = { eintraege = {}, byId = {}, gueltig = {}, geladen = false, geprueft = false, gebaut = false, fehler = nil }

PGL.LAUFZEIT = {
    -- Leihlisten-Kategorie -> Shop-Kategorien (grossgeschrieben, wie storeItem.categoryNames sie fuehrt)
    kategorien = {
        schlepper      = { "TRACTORSS", "TRACTORSM", "TRACTORSL" },
        boden          = { "PLOWS", "CULTIVATORS", "DISCHARROWS", "SUBSOILERS", "POWERHARROWS", "MULCHERS", "ROLLERS" },
        saat           = { "SEEDERS", "PLANTERS", "POTATOPLANTING" },
        drescher       = { "HARVESTERS" },
        ruebenroder    = { "BEETHARVESTERS" },
        kartoffelroder = { "POTATOHARVESTERS", "POTATOHARVESTING" },
        haecksler      = { "FORAGEHARVESTERS" },
        pflege         = { "SPRAYERS", "FERTILIZERSPREADERS", "MANURESPREADERS", "SLURRYTANKS" },
        lader          = { "WHEELLOADERVEHICLES", "TELELOADERVEHICLES", "SKIDSTEERVEHICLES" },
        gruenland      = { "MOWERS", "BALERSROUND", "BALERSSQUARE" },
    },
    motorisch = { schlepper = true, drescher = true, ruebenroder = true, kartoffelroder = true, haecksler = true, lader = true },
    selbstfahrer = { drescher = true, haecksler = true },       -- brauchen einen Vorsatz
    getreideVorsatz = { CUTTERS = true, SPECIALHEADERS = true },
    maisVorsatz = { CORNHEADERS = true },
    haeckslerVorsatz = { CUTTERS = true, SPECIALHEADERS = true, CORNHEADERS = true, FORAGEHARVESTERCUTTERS = true },
    baender = { { "D", 150000 }, { "C", 300000 }, { "B", 500000 }, { "A", math.huge } },
    -- Fruechte, die ein Getreideschneidwerk schafft, wenn seine XML nichts Lesbares sagt
    getreide = { WHEAT = true, BARLEY = true, OAT = true, CANOLA = true, SOYBEAN = true },
}

local function hatKategorie(item, set)
    for _, n in ipairs(item.categoryNames or {}) do
        if set[n] then return n end
    end
    return nil
end

local function einfach(s)
    return (string.lower(tostring(s or "")):gsub("[^a-z0-9]", ""))
end

-- stabiler Kurz-Hash (31er-Polynom, 32 Bit): gleiche Eintrags-ID ueber Neustarts, solange Mod und Datei bleiben
function PGL.kurzHash(s)
    local h = 7
    for i = 1, #s do
        h = (h * 31 + string.byte(s, i)) % 4294967296
    end
    return h
end

-- Modname und Pfad innerhalb der Mod aus dem vollen Pfad
local function modUndDatei(item)
    local datei = item.xmlFilename or ""
    if item.isMod and item.customEnvironment ~= nil then
        local base = item.baseDir or ""
        if base ~= "" and string.sub(datei, 1, #base) == base then datei = string.sub(datei, #base + 1) end
        return item.customEnvironment, datei
    end
    return "", datei
end

local function markeName(item)
    local b = g_brandManager ~= nil and g_brandManager.indexToBrand ~= nil and g_brandManager.indexToBrand[item.brandIndex] or nil
    if b ~= nil and type(b.title) == "string" then return b.title end
    return item.brandNameRaw or ""
end

local function ladeSpecs(item)
    if StoreItemUtil ~= nil and StoreItemUtil.loadSpecsFromXML ~= nil then pcall(StoreItemUtil.loadSpecsFromXML, item) end
end

-- Menge der Fruchtnamen, die Schneidwerk oder Roder laut XML ernten (vehicle.cutter#...), oder nil = unbekannt
function PGL.fruechteAusXml(pfad)
    local namen, kategorien = nil, nil
    pcall(function()
        local xml = loadXMLFile("HWPGFrucht", pfad)
        if xml == nil or xml == 0 then return end
        namen = getXMLString(xml, "vehicle.cutter#fruitTypes")
        kategorien = getXMLString(xml, "vehicle.cutter#fruitTypeCategories")
        delete(xml)
    end)
    local menge, n = {}, 0
    local function nimm(name)
        name = string.upper(name)
        if not menge[name] then menge[name] = true; n = n + 1 end
    end
    if type(namen) == "string" then
        for name in string.gmatch(namen, "%S+") do nimm(name) end
    elseif type(kategorien) == "string" then
        pcall(function()
            for _, ft in ipairs(g_fruitTypeManager:getFruitTypesByCategoryNames(kategorien) or {}) do
                if ft.name ~= nil then nimm(ft.name) end
            end
        end)
    end
    if n == 0 then return nil end
    return menge
end

local function signatur(menge)
    if menge == nil then return "?" end
    local t = {}
    for k in pairs(menge) do t[#t + 1] = k end
    table.sort(t)
    return table.concat(t, ",")
end

-- Vorsatz aus mehreren gleichwertigen waehlen: der groesste bis 25 % des Maschinenpreises, sonst der billigste
local function waehleVorsatz(liste, maschinenPreis)
    table.sort(liste, function(a, b)
        if (a.price or 0) ~= (b.price or 0) then return (a.price or 0) < (b.price or 0) end
        return tostring(a.xmlFilename) < tostring(b.xmlFilename)
    end)
    local ok = nil
    for _, v in ipairs(liste) do
        if (v.price or 0) <= maschinenPreis * 0.25 then ok = v end
    end
    return ok or liste[1]
end

-- Vorsaetze eines Selbstfahrers aus der Kombinations-Angabe des Spiels: je Art und Fruchtmenge einer
local function partnerFuer(item, kat, store, fruchtCache)
    local gruppen, reihenfolge = {}, {}
    local gesehen = {}
    local combos = item.specs ~= nil and item.specs.combinations or {}
    for _, c in ipairs(combos) do
        local treffer = {}
        pcall(function() treffer = store:getItemsByCombinationData(c) or {} end)
        for _, t in ipairs(treffer) do
            local si = t.storeItem
            if si ~= nil and (si.price or 0) > 0 and si.xmlFilename ~= nil and not gesehen[si.xmlFilename] then
                gesehen[si.xmlFilename] = true
                local fuer = nil
                if kat == "haecksler" then
                    if hatKategorie(si, PGL.LAUFZEIT.haeckslerVorsatz) then fuer = "alle" end
                elseif hatKategorie(si, PGL.LAUFZEIT.maisVorsatz) then
                    fuer = "mais"
                elseif hatKategorie(si, PGL.LAUFZEIT.getreideVorsatz) then
                    fuer = "getreide"
                end
                if fuer ~= nil then
                    local fruechte = fruchtCache[si.xmlFilename]
                    if fruechte == nil then
                        fruechte = PGL.fruechteAusXml(si.xmlFilename) or false
                        fruchtCache[si.xmlFilename] = fruechte
                    end
                    if fruechte == false then fruechte = nil end
                    local key = fuer .. "|" .. signatur(fruechte)
                    if gruppen[key] == nil then
                        gruppen[key] = { fuer = fuer, fruechte = fruechte, items = {} }
                        reihenfolge[#reihenfolge + 1] = key
                    end
                    table.insert(gruppen[key].items, si)
                end
            end
        end
    end
    table.sort(reihenfolge)
    local partner = {}
    for _, key in ipairs(reihenfolge) do
        local g = gruppen[key]
        local si = waehleVorsatz(g.items, item.price)
        local m, d = modUndDatei(si)
        partner[#partner + 1] = { mod = m, datei = d, pfad = si.xmlFilename, name = si.name or "?", preis = si.price,
            fuer = g.fuer, fruechte = g.fruechte }
    end
    return partner
end

local function stufenText(gesamt)
    local s = ""
    for _, b in ipairs(PGL.LAUFZEIT.baender) do
        if gesamt <= b[2] then s = s .. b[1] end
    end
    return s
end

-- Kann der Vorsatz die Frucht? (Ohne lesbare XML entscheidet die Shop-Kategorie.)
local function partnerKann(p, frucht)
    if p.fruechte ~= nil then return p.fruechte[frucht] == true end
    if p.fuer == "mais" then return frucht == "MAIZE" end
    if p.fuer == "getreide" then return PGL.LAUFZEIT.getreide[frucht] == true end
    return false
end

-- Vorsatz fuer eine Wahl: nil = Standard (Getreide, beim Haecksler was er zuerst hat), "mais" oder ein Fruchtname
function PGL.partner(e, wahl)
    local liste = e.partner or {}
    if #liste == 0 then return nil end
    if wahl == nil or wahl == "getreide" then
        for _, p in ipairs(liste) do
            if p.fuer ~= "mais" and partnerKann(p, "WHEAT") then return p end
        end
        for _, p in ipairs(liste) do
            if p.fuer == "getreide" then return p end
        end
        return liste[1]
    end
    if wahl == "mais" then wahl = "MAIZE" end
    for _, p in ipairs(liste) do
        if partnerKann(p, wahl) then return p end
    end
    return nil
end

-- Erntet der Eintrag diese Frucht? (Selbstfahrer: ueber den Vorsatz, Roder: eigene XML, unbekannt = Kategorie passt)
function PGL.kannFrucht(e, frucht)
    frucht = string.upper(tostring(frucht or ""))
    if e.selbstfahrer then return PGL.partner(e, frucht) ~= nil end
    return e.fruechte == nil or e.fruechte[frucht] == true
end

-- store: g_storeManager. Liefert liste, bericht
function PGL.ausHaendlerbestand(store)
    local L = PGL.LAUFZEIT
    local shopZuKat = {}
    for kat, namen in pairs(L.kategorien) do
        for _, n in ipairs(namen) do shopZuKat[n] = kat end
    end
    local kandidaten = {}
    local bericht = { geprueft = 0, ohnePreis = 0, keinMotor = 0, ohnePartner = 0, doppelt = 0 }
    local fruchtCache = {}
    for _, item in ipairs(store:getItems() or {}) do
        local offen = true
        if store.getIsItemUnlocked ~= nil then pcall(function() offen = store:getIsItemUnlocked(item) end) end
        local fahrzeug = StoreSpecies == nil or item.species == StoreSpecies.VEHICLE
        if fahrzeug and item.showInStore ~= false and not item.isBundleItem and offen and type(item.xmlFilename) == "string" then
            local shopKat = hatKategorie(item, shopZuKat)
            if shopKat ~= nil then
                local kat = shopZuKat[shopKat]
                bericht.geprueft = bericht.geprueft + 1
                local name = item.name
                if (item.price or 0) <= 0 or type(name) ~= "string" or name == "" or string.sub(name, 1, 1) == "$" then
                    bericht.ohnePreis = bericht.ohnePreis + 1
                else
                    ladeSpecs(item)
                    if L.motorisch[kat] and (item.specs == nil or item.specs.power == nil) then
                        bericht.keinMotor = bericht.keinMotor + 1
                    else
                        local mod, datei = modUndDatei(item)
                        local e = { kategorie = kat, mod = mod, datei = datei, pfad = item.xmlFilename, marke = markeName(item),
                            name = name, preis = item.price, selbstfahrer = L.selbstfahrer[kat] == true, partner = {},
                            grundspiel = not item.isMod }
                        if e.selbstfahrer then
                            e.partner = partnerFuer(item, kat, store, fruchtCache)
                        elseif kat == "ruebenroder" or kat == "kartoffelroder" then
                            e.fruechte = PGL.fruechteAusXml(item.xmlFilename)
                        end
                        if e.selbstfahrer and #e.partner == 0 then
                            bericht.ohnePartner = bericht.ohnePartner + 1
                        else
                            kandidaten[#kandidaten + 1] = e
                        end
                    end
                end
            end
        end
    end
    -- Doppelte: je Kategorie + Marke + Name nur einer, Grundspiel zuerst, dann nach Pfad (stabil)
    table.sort(kandidaten, function(a, b)
        if a.grundspiel ~= b.grundspiel then return a.grundspiel end
        if a.kategorie ~= b.kategorie then return a.kategorie < b.kategorie end
        if a.marke ~= b.marke then return a.marke < b.marke end
        if a.name ~= b.name then return a.name < b.name end
        return a.pfad < b.pfad
    end)
    local benutzt, liste = {}, {}
    for _, e in ipairs(kandidaten) do
        local key = e.kategorie .. "|" .. einfach(e.marke) .. "|" .. einfach(e.name)
        if benutzt[key] then
            bericht.doppelt = bericht.doppelt + 1
        else
            benutzt[key] = true
            local p = PGL.partner(e, nil)
            e.gesamt = e.preis + (p ~= nil and p.preis or 0)
            e.stufen = stufenText(e.gesamt)
            e.id = string.format("L%08x", PGL.kurzHash(e.mod .. "|" .. e.datei))
            liste[#liste + 1] = e
        end
    end
    -- jede Stufe braucht je Kategorie einen Kandidaten: sonst bekommen die zwei billigsten auch diese Stufe
    for kat in pairs(L.kategorien) do
        local ofKat = {}
        for _, e in ipairs(liste) do
            if e.kategorie == kat then ofKat[#ofKat + 1] = e end
        end
        table.sort(ofKat, function(a, b)
            if a.gesamt ~= b.gesamt then return a.gesamt < b.gesamt end
            return a.id < b.id
        end)
        for _, b in ipairs({ "D", "C", "B" }) do
            local passt = false
            for _, e in ipairs(ofKat) do
                if string.find(e.stufen, b, 1, true) then passt = true end
            end
            if not passt then
                for i = 1, math.min(2, #ofKat) do ofKat[i].stufen = ofKat[i].stufen .. b end
            end
        end
    end
    table.sort(liste, function(a, b)
        if a.kategorie ~= b.kategorie then return a.kategorie < b.kategorie end
        return a.id < b.id
    end)
    return liste, bericht
end

-- Setzt die Eintraege. Jeder Eintrag: id, kategorie, pfad, stufen, preis, partner
function PGL.setze(liste)
    PGL.eintraege = {}
    PGL.byId = {}
    PGL.gueltig = {}
    PGL.geprueft = false
    for _, e in ipairs(liste or {}) do
        if type(e) == "table" and e.id ~= nil and e.kategorie ~= nil and e.pfad ~= nil and PGL.byId[e.id] == nil then
            e.partner = e.partner or {}
            e.preis = tonumber(e.preis) or 0
            e.stufen = e.stufen or ""
            PGL.eintraege[#PGL.eintraege + 1] = e
            PGL.byId[e.id] = e
        end
    end
    PGL.geladen = #PGL.eintraege > 0
end

-- Server: Liste aus dem Haendler bauen und pruefen. Liefert ok, anzahl oder false, grund.
function PGL.laden()
    if not HW.isServer() then return false, "nur Server" end
    local store = g_storeManager
    if store == nil or type(store.getItems) ~= "function" then
        PGL.fehler = "Haendlerbestand nicht lesbar"
        return false, PGL.fehler
    end
    local ok, liste, bericht = pcall(PGL.ausHaendlerbestand, store)
    if not ok then
        PGL.fehler = "Haendlerbestand: " .. tostring(liste)
        return false, PGL.fehler
    end
    PGL.setze(liste)
    PGL.bericht = bericht
    PGL.fehler = nil
    PGL.gebaut = PGL.geladen
    PGL.pruefe()
    return true, #PGL.eintraege
end

-- vor dem ersten Angebot: die Liste muss stehen (RedTape kann beim Spielstart vor unserem onStart erzeugen)
function PGL.sicher()
    if not PGL.gebaut and HW.isServer() then PGL.laden() end
    return PGL.geladen
end

-- ------------------------------------------------------------------ Pfade und Pruefung

local function imShop(pfad)
    local item = nil
    pcall(function() item = g_storeManager:getItemByXMLFilename(pfad) end)
    return item ~= nil
end

-- Anzeigename: Marke davor, wenn der Name sie nicht schon nennt
function PGL.anzeigeName(name, marke)
    name = name or "?"
    if marke ~= nil and marke ~= "" and string.find(string.lower(name), string.lower(marke), 1, true) == nil then
        return marke .. " " .. name
    end
    return name
end

-- Pfade eines Eintrags: Hauptfahrzeug zuerst, dann der Vorsatz fuer die Wahl.
-- Liefert pfade, namen, fehlt (true, wenn etwas Noetiges nicht im Haendler ist)
function PGL.pfade(e, wahl)
    if not imShop(e.pfad) then return {}, {}, true end
    local pfade, namen = { e.pfad }, { PGL.anzeigeName(e.name, e.marke) }
    if e.selbstfahrer then
        local p = PGL.partner(e, wahl)
        if p == nil or not imShop(p.pfad) then return pfade, namen, true end
        pfade[2], namen[2] = p.pfad, PGL.anzeigeName(p.name, "")
    end
    return pfade, namen, false
end

function PGL.preis(e, wahl)
    local p = e.selbstfahrer and PGL.partner(e, wahl) or nil
    return (e.preis or 0) + (p ~= nil and p.preis or 0)
end

-- gueltig = Hauptfahrzeug und (bei Selbstfahrern) ein Vorsatz sind im Haendler
function PGL.pruefe()
    PGL.gueltig = {}
    local zaehler = {}
    for _, e in ipairs(PGL.eintraege) do
        local _, _, fehlt = PGL.pfade(e, nil)
        PGL.gueltig[e.id] = not fehlt
        if not fehlt then zaehler[e.kategorie] = (zaehler[e.kategorie] or 0) + 1 end
    end
    PGL.zaehler = zaehler
    PGL.geprueft = true
    return zaehler
end

function PGL.istGueltig(e)
    return PGL.gueltig[e.id] == true
end

-- Anzahl gueltiger Eintraege der Kategorien (optional nur einer Stufe)
function PGL.anzahl(kategorien, stufe)
    local set = {}
    for _, k in ipairs(kategorien) do set[k] = true end
    local n = 0
    for _, e in ipairs(PGL.eintraege) do
        local ok = (not PGL.geprueft) or PGL.gueltig[e.id]
        if set[e.kategorie] and ok and (stufe == nil or PGR.stufeErlaubt(e, stufe)) then n = n + 1 end
    end
    return n
end
