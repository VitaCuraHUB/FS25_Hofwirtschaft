-- FS25_Hofwirtschaft - Betrieb (btr): Zustand je Hof, Speichern/Laden, Zustand zum Client.
-- Gespeichert wird nur unter "hofwirtschaft.btr" (Schluessel `key` vom Kern). Beim Lesen ist alles defensiv:
-- fehlt ein Wert, gilt die Vorgabe; wirft das Laden, geht die ganze Mod in "nur Schutzschicht" (Kern).

HWBtr = HWBtr or {}
HWBtr.Z = {}
local Z = HWBtr.Z

Z.farms = {}      -- Server: farmId -> Hofzustand
Z.global = nil    -- Server: Preisniveau-Zustand
Z.client = {}     -- Client: farmId -> vom Server gelieferter Kurzstand

local function leerLohn()
    return { basis = 0, zuschlag = 0 }
end

function Z.neuerHof()
    return {
        paket = "keine",          -- laufendes Paket (aendert sich nur im Januar oder beim ersten Abschluss)
        zahlweise = "monatlich",  -- gilt fuer das laufende Versicherungsjahr
        sf = 0,                   -- Schadenfreiheitsklasse
        schadenImJahr = false,    -- regulierter Schaden im laufenden Versicherungsjahr
        jahrespraemie = 0,        -- Betrag fuer den laufenden Zeitraum (ganzes Jahr oder anteilig)
        praemieMasch = 0,         -- davon Maschinenteil (Rest = Sachteil)
        bezahlt = 0,
        restMonate = 0,           -- noch zu berechnende Monatsraten
        vertragBis = 0,           -- Monat, an dessen Wechsel das Vertragsjahr endet (0 = kein Vertrag)
        wunschSeit = 0,           -- seit diesem Monat steht eine abweichende Wahl in der Jahresplanung (wunsch = nil: keine)
        letztesEreignis = -1,     -- fortlaufender Monat des letzten Schadensereignisses
        letzteHuFrei = 0,         -- nur fuer die Anzeige
        huFrei = {},              -- uniqueId -> fortlaufender Monat, bis zu dem HU-frei
        lohn = leerLohn(),        -- laufende Summen seit dem letzten Monatslauf
        vor = { basis = 0, zuschlag = 0, neben = 0 },   -- Vormonat
        pachtStart = -1,          -- erster fortlaufender Monat, der im Voraus bezahlt ist (-1 = keine Vorauszahlung)
        pachtEnde = -1,           -- letzter vorausbezahlter Monat
        pachtGedeckt = {},        -- farmlandId -> true (im Voraus bezahlte Vertraege)
        pachtVorab = 0,           -- zuletzt im Voraus gezahlter Betrag
        ersparnis = 0,            -- Skonto, im laufenden Kalenderjahr gespart
        ersparnisJahr = -1,
        letztesWetter = nil,      -- { art, monat, schaden, erstattung } des letzten Unwetters (nur fuers Menue)
    }
end

function Z.neuGlobal()
    return { inflationJahr = -1, rate = 0, nachrichtJahr = -1, leitzins = 0,
        wetterLetzte = -1,    -- Kennung (ms) des zuletzt behandelten Hagels/Twisters; -1 = noch nie beobachtet
        sturm = nil }         -- laufender Twister: { key, ende, lx, lz, treffer = { ["hof:feld"] = true } }
end

function Z.reset()
    Z.farms = {}
    Z.global = Z.neuGlobal()
    Z.client = {}
end

function Z.farm(farmId)
    local f = Z.farms[farmId]
    if f == nil then
        f = Z.neuerHof()
        Z.farms[farmId] = f
    end
    return f
end

function Z.sortedFarmIds()
    local ids = {}
    for id in pairs(Z.farms) do ids[#ids + 1] = id end
    table.sort(ids)
    return ids
end

-- ------------------------------------------------------------------ Speichern (S)

local function listeText(set)
    local keys = {}
    for k in pairs(set) do keys[#keys + 1] = tostring(k) end
    table.sort(keys)
    return table.concat(keys, ",")
end

local function huText(map)
    local keys = {}
    for k in pairs(map) do keys[#keys + 1] = k end
    table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
    local parts = {}
    for _, k in ipairs(keys) do
        parts[#parts + 1] = string.gsub(tostring(k), "[,=]", "_") .. "=" .. tostring(map[k])
    end
    return table.concat(parts, ",")
end

-- laufender Twister als Text: key;ende;lx;lz;hof:feld,hof:feld
local function sturmText(st)
    if st == nil then return "" end
    local ks = {}
    for k in pairs(st.treffer or {}) do ks[#ks + 1] = k end
    table.sort(ks)
    return string.format("%d;%d;%s;%s;%s", st.key, st.ende, st.lx and string.format("%.1f", st.lx) or "-",
        st.lz and string.format("%.1f", st.lz) or "-", table.concat(ks, ","))
end

local function sturmLesen(text)
    if text == nil or text == "" then return nil end
    local key, ende, lx, lz, tr = string.match(text, "^(%-?%d+);(%-?%d+);([^;]*);([^;]*);(.*)$")
    if key == nil then return nil end
    local st = { key = tonumber(key), ende = tonumber(ende), lx = tonumber(lx), lz = tonumber(lz), treffer = {} }
    for k in string.gmatch(tr, "[^,]+") do st.treffer[k] = true end
    return st
end

function Z.save(xmlFile, key)
    local g = Z.global or Z.neuGlobal()
    setXMLString(xmlFile, key .. ".wetter#letzte", string.format("%d", g.wetterLetzte or -1))
    setXMLString(xmlFile, key .. ".wetter#sturm", sturmText(g.sturm))
    setXMLInt(xmlFile, key .. ".preisniveau#inflationJahr", g.inflationJahr)
    setXMLFloat(xmlFile, key .. ".preisniveau#rate", g.rate)
    setXMLInt(xmlFile, key .. ".preisniveau#nachrichtJahr", g.nachrichtJahr)
    setXMLFloat(xmlFile, key .. ".preisniveau#leitzins", g.leitzins or 0)
    for i, farmId in ipairs(Z.sortedFarmIds()) do
        local f = Z.farms[farmId]
        local k = string.format("%s.hof(%d)", key, i - 1)
        setXMLInt(xmlFile, k .. "#id", farmId)
        setXMLString(xmlFile, k .. "#paket", f.paket)
        setXMLString(xmlFile, k .. "#zahlweise", f.zahlweise)
        setXMLInt(xmlFile, k .. "#sf", f.sf)
        setXMLBool(xmlFile, k .. "#schadenImJahr", f.schadenImJahr)
        setXMLInt(xmlFile, k .. "#jahrespraemie", f.jahrespraemie)
        setXMLInt(xmlFile, k .. "#praemieMasch", f.praemieMasch)
        setXMLInt(xmlFile, k .. "#bezahlt", f.bezahlt)
        setXMLInt(xmlFile, k .. "#restMonate", f.restMonate)
        setXMLInt(xmlFile, k .. "#vertragBis", f.vertragBis or 0)
        setXMLInt(xmlFile, k .. "#wunschSeit", f.wunschSeit or 0)
        if f.wunsch ~= nil then setXMLString(xmlFile, k .. "#wunsch", f.wunsch) end
        setXMLInt(xmlFile, k .. "#letztesEreignis", f.letztesEreignis)
        setXMLString(xmlFile, k .. "#huFrei", huText(f.huFrei))
        setXMLInt(xmlFile, k .. "#lohnBasis", HWBtr.Calc.rund(f.lohn.basis))
        setXMLInt(xmlFile, k .. "#lohnZuschlag", HWBtr.Calc.rund(f.lohn.zuschlag))
        setXMLInt(xmlFile, k .. "#vorBasis", HWBtr.Calc.rund(f.vor.basis))
        setXMLInt(xmlFile, k .. "#vorZuschlag", HWBtr.Calc.rund(f.vor.zuschlag))
        setXMLInt(xmlFile, k .. "#vorNeben", HWBtr.Calc.rund(f.vor.neben))
        setXMLInt(xmlFile, k .. "#pachtStart", f.pachtStart)
        setXMLInt(xmlFile, k .. "#pachtEnde", f.pachtEnde)
        setXMLString(xmlFile, k .. "#pachtGedeckt", listeText(f.pachtGedeckt))
        setXMLInt(xmlFile, k .. "#pachtVorab", f.pachtVorab)
        setXMLInt(xmlFile, k .. "#ersparnis", f.ersparnis)
        setXMLInt(xmlFile, k .. "#ersparnisJahr", f.ersparnisJahr)
        if f.letztesWetter ~= nil then
            local w = f.letztesWetter
            setXMLString(xmlFile, k .. "#letztesWetter", string.format("%s;%d;%d;%d", tostring(w.art), w.monat or 0, w.schaden or 0, w.erstattung or 0))
        end
    end
end

-- ------------------------------------------------------------------ Laden (S)

local function get(fn, xmlFile, k, default)
    local v = fn(xmlFile, k)
    if v == nil then return default end
    return v
end

function Z.load(xmlFile, key, version)
    Z.reset()
    local g = Z.global
    g.inflationJahr = get(getXMLInt, xmlFile, key .. ".preisniveau#inflationJahr", -1)
    g.rate = get(getXMLFloat, xmlFile, key .. ".preisniveau#rate", 0)
    g.nachrichtJahr = get(getXMLInt, xmlFile, key .. ".preisniveau#nachrichtJahr", -1)
    g.leitzins = get(getXMLFloat, xmlFile, key .. ".preisniveau#leitzins", 0)
    g.wetterLetzte = tonumber(getXMLString(xmlFile, key .. ".wetter#letzte") or "") or -1
    g.sturm = sturmLesen(getXMLString(xmlFile, key .. ".wetter#sturm"))
    local i = 0
    while true do
        local k = string.format("%s.hof(%d)", key, i)
        if not hasXMLProperty(xmlFile, k) then break end
        local farmId = getXMLInt(xmlFile, k .. "#id")
        if farmId ~= nil then
            local f = Z.neuerHof()
            local paket = getXMLString(xmlFile, k .. "#paket")
            if paket ~= nil and HWBtr.Calc.istPaket(paket) then f.paket = paket end
            local zw = getXMLString(xmlFile, k .. "#zahlweise")
            if zw == "monatlich" or zw == "jaehrlich" then f.zahlweise = zw end
            f.sf = get(getXMLInt, xmlFile, k .. "#sf", 0)
            f.schadenImJahr = get(getXMLBool, xmlFile, k .. "#schadenImJahr", false)
            f.jahrespraemie = get(getXMLInt, xmlFile, k .. "#jahrespraemie", 0)
            f.praemieMasch = get(getXMLInt, xmlFile, k .. "#praemieMasch", 0)
            f.bezahlt = get(getXMLInt, xmlFile, k .. "#bezahlt", 0)
            f.restMonate = get(getXMLInt, xmlFile, k .. "#restMonate", 0)
            f.vertragBis = get(getXMLInt, xmlFile, k .. "#vertragBis", 0)
            f.wunschSeit = get(getXMLInt, xmlFile, k .. "#wunschSeit", 0)
            f.wunsch = getXMLString(xmlFile, k .. "#wunsch")
            f.letztesEreignis = get(getXMLInt, xmlFile, k .. "#letztesEreignis", -1)
            local hu = getXMLString(xmlFile, k .. "#huFrei") or ""
            for uid, bis in string.gmatch(hu, "([^,=]+)=([%-%d]+)") do
                f.huFrei[uid] = tonumber(bis) or 0
            end
            f.lohn.basis = get(getXMLInt, xmlFile, k .. "#lohnBasis", 0)
            f.lohn.zuschlag = get(getXMLInt, xmlFile, k .. "#lohnZuschlag", 0)
            f.vor.basis = get(getXMLInt, xmlFile, k .. "#vorBasis", 0)
            f.vor.zuschlag = get(getXMLInt, xmlFile, k .. "#vorZuschlag", 0)
            f.vor.neben = get(getXMLInt, xmlFile, k .. "#vorNeben", 0)
            f.pachtStart = get(getXMLInt, xmlFile, k .. "#pachtStart", -1)
            f.pachtEnde = get(getXMLInt, xmlFile, k .. "#pachtEnde", -1)
            local ged = getXMLString(xmlFile, k .. "#pachtGedeckt") or ""
            for id in string.gmatch(ged, "[^,]+") do
                local n = tonumber(id)
                if n ~= nil then f.pachtGedeckt[n] = true end
            end
            f.pachtVorab = get(getXMLInt, xmlFile, k .. "#pachtVorab", 0)
            f.ersparnis = get(getXMLInt, xmlFile, k .. "#ersparnis", 0)
            f.ersparnisJahr = get(getXMLInt, xmlFile, k .. "#ersparnisJahr", -1)
            local lw = getXMLString(xmlFile, k .. "#letztesWetter")
            if lw ~= nil then
                local art, monat, schaden, erst = string.match(lw, "^(%a+);(%-?%d+);(%-?%d+);(%-?%d+)$")
                if art ~= nil then
                    f.letztesWetter = { art = art, monat = tonumber(monat), schaden = tonumber(schaden), erstattung = tonumber(erst) }
                end
            end
            Z.farms[farmId] = f
        end
        i = i + 1
    end
end

-- ------------------------------------------------------------------ Zustand zum Client (nur Kurzstand)

function Z.encode(farmId)
    if farmId == 0 or (Z.farms[farmId] == nil and not HW.vehicles.isRealFarm(farmId)) then
        return HW.codec.encode({ g = 1 })
    end
    local f = Z.farm(farmId)      -- ein neuer Hof hat noch keinen Zustand, die Angebote braucht er trotzdem
    local basis, voll = nil, nil
    if HWBtr.angebot ~= nil and HW.settings.isOn("V1") then basis, voll = HWBtr.angebot(farmId) end
    local hu = 0
    for _ in pairs(f.huFrei) do hu = hu + 1 end
    local ged = 0
    for _ in pairs(f.pachtGedeckt) do ged = ged + 1 end
    return HW.codec.encode({
        paket = f.paket, sf = f.sf, praemie = f.jahrespraemie, rest = f.restMonate, zahlweise = f.zahlweise,
        vertragBis = f.vertragBis or 0,
        huFrei = hu, pachtGedeckt = ged, pachtStart = f.pachtStart, pachtEnde = f.pachtEnde,
        angebotBasis = basis, angebotVoll = voll,
    })
end

function Z.apply(farmId, text)
    local data = HW.codec.decode(text)
    if type(data) == "table" then
        Z.client[farmId] = data
        if HW.menu ~= nil and HW.menu.changed ~= nil then HW.menu.changed() end      -- offene Seite: Preise neu zeichnen
    end
end
