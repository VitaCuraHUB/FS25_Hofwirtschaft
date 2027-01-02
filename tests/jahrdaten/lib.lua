-- Hilfen fuer die Tests der Jahresprogramm-Daten: vier Hoefe aus der Bauvorgabe, Bausteine, Minutenrechnung.
-- Kein test_*: wird von den Testdateien geladen.
L = {}

local function lies(pfad)
    local f = assert(io.open(MOD_ROOT .. pfad, "rb"))
    local s = f:read("*a")
    f:close()
    return s
end

-- BR.bau baut der Brett-Arbeiter. Solange es fehlt, haengen wir die lokalen Bausteine an eine Kopie von BRKatalog an.
local BAU = [[

if BR.bau == nil then
    BR.bau = { liefer = lieferTeil, einLiefern = einLiefern, korb = korb, platz = platz, ortTeil = ortTeil,
        fuhreNachWert = fuhreNachWert, feldArbeit = feldArbeit, felderHa = felderHa, futterTeil = futterTeil,
        tierStaelle = tierStaelle, eigeneWaren = eigeneWaren, vorraetig = vorraetig, werkstubenWare = werkstubenWare,
        hergestellteWare = hergestellteWare, fahrzeuge = fahrzeuge, baeume = baeume, hat = hat, erzeugt = erzeugt,
        runde = runde, trogZiel = trogZiel, menge = menge }
end
]]

function L.frisch()
    if g_currentMission ~= nil then g_currentMission.hofMenu, g_currentMission.hofPost = nil, nil end
    reloadMod{ dedicated = true, mit = "brett" }
    if HW.brett.bau == nil then
        assert(loadstring(lies("scripts/brett/BRKatalog.lua") .. BAU, "@BRKatalog-mit-bau"))()
    end
    HW.jahr = nil
    loadFileFn(MOD_ROOT .. "scripts/jahr/JPZeilen.lua")
    loadFileFn(MOD_ROOT .. "scripts/jahr/JPVorhaben.lua")
    for _, n in ipairs({ "CLOTHES", "WOODBEAM", "GOATCHEESE", "CHEESE", "FABRIC" }) do
        if g_fillTypeManager.byName[n] == nil then
            local i = #g_fillTypeManager.names + 1
            g_fillTypeManager.byName[n], g_fillTypeManager.names[i] = i, n
        end
    end
end

local PREISE = { WOOL = 1.0, GOATMILK = 1.4, FABRIC = 3.0, CLOTHES = 5.0, CHEESE = 3.5, GOATCHEESE = 4.0, BOARDS = 0.9,
    PLANKS = 1.1, WOODBEAM = 1.2, WHEAT = 0.5, BARLEY = 0.45, DRYGRASS_WINDROW = 0.12, STRAW = 0.07, SILAGE = 0.25, EGG = 1.0 }

local function stationen()
    local a, b = {}, {}
    for w, p in pairs(PREISE) do
        if g_fillTypeManager.byName[w] ~= nil then a[w], b[w] = p, p * 1.15 end
    end
    Stub.station("Dorfladen", a)
    Stub.station("Markt", b)
end

local function geraet(farmId, spec, o)
    local v = Stub.vehicle(farmId, spec .. ".xml", 30000)
    v[spec] = {}
    v.damage, v.wear = (o or {}).schaden or 0, (o or {}).lack or 0
    return v
end

-- ein Anhaenger, der jede Ware laden kann
local function anhaenger(farmId)
    local v = geraet(farmId, "spec_trailer")
    v.spec_fillUnit = { fillUnits = { { fillLevel = 0, fillType = 0 } } }
    function v:getFillUnitSupportsFillType() return true end
end

local function fuhrpark(farmId, liste, kaputt)
    anhaenger(farmId)
    for _, spec in ipairs(liste) do geraet(farmId, spec) end
    for i = 1, kaputt do geraet(farmId, "spec_kaputt" .. i, { schaden = 0.3, lack = 0.3 }) end
end

local function baeume(land, n)
    for i = 1, n do Stub.baum(land * 1000 + 480 + (i % 6) * 8, 480 + math.floor(i / 6) * 8, true) end
end

-- Stall mit Zaun
local function stall(farmId, o)
    local p = Stub.stall(farmId, o)
    local function punkt(x) return function() return x, 0, 0 end end
    p.spec_husbandryFence = { fence = { segments = { { getStartPos = punkt(0), getEndPos = punkt(100) } } } }
    return p
end

-- linien: { rein, raus, je Monat (Zyklen), aktiv, menge }
local function betrieb(farmId, name, linien)
    local pp = Stub.betrieb(farmId, linien)
    pp.getName = function() return name end
    for i, line in ipairs(pp.productions) do line.cyclesPerMonth = linien[i].zyklen or 100 end
    return pp
end

local SAEGE = { { rein = { "OILSEEDRADISH" }, raus = { "BOARDS" }, menge = 100, aktiv = true },
    { rein = { "OILSEEDRADISH" }, raus = { "PLANKS" }, menge = 100, aktiv = true } }
local WEBEREI = { { rein = { "WOOL" }, raus = { "FABRIC" }, menge = 60, aktiv = true },
    { rein = { "FABRIC" }, raus = { "CLOTHES" }, menge = 20 } }
local KAESEREI = { { rein = { "GOATMILK" }, raus = { "CHEESE" }, menge = 30, aktiv = true },
    { rein = { "GOATMILK" }, raus = { "GOATCHEESE" }, menge = 20 } }

local ALLE_GERAETE = { "spec_mower", "spec_baler", "spec_baleWrapper", "spec_sowingMachine", "spec_roller",
    "spec_cultivator", "spec_plow", "spec_weeder", "spec_mulcher", "spec_manureSpreader", "spec_stonePicker" }

local function kalkstreuer(farmId)
    local v = geraet(farmId, "spec_sprayer")
    v.spec_fillUnit = { fillUnits = { { fillLevel = 0, fillType = 0 } } }
    function v:getFillUnitSupportsFillType(_, i) return i == g_fillTypeManager.byName.LIME end
end

L.HOEFE = {
    heute = { umsatz = 160000, baue = function()
        Stub.feld(1, "GRASS", "Walter", { ha = 3 })
        Stub.feld(1, nil, "Katie", { ha = 1 })
        stall(1, { tiere = 240, max = 300, ware = "WOOL", futter = 20000, verbrauch = 100 })
        stall(1, { tiere = 13, max = 20, ware = "GOATMILK", futter = 3000, verbrauch = 12 })
        betrieb(1, "Saegewerk", SAEGE); betrieb(1, "Weberei", WEBEREI); betrieb(1, "Kaeserei", KAESEREI)
        Stub.silo(1, { WOOL = 20000, GOATMILK = 4000, FABRIC = 5000, CHEESE = 3000, BOARDS = 20000, PLANKS = 12000,
            WHEAT = 20000, DRYGRASS_WINDROW = 30000 })
        fuhrpark(1, { "spec_mower", "spec_baler", "spec_baleWrapper", "spec_roller", "spec_cultivator", "spec_sowingMachine",
            "spec_manureSpreader" }, 3)
        baeume(1, 18)
    end },
    acker = { umsatz = 200000, baue = function()
        Stub.feld(1, "WHEAT", "Walter", { ha = 12 })
        Stub.feld(1, nil, "Katie", { ha = 8 })
        Stub.silo(1, { WHEAT = 90000, BARLEY = 40000 })
        fuhrpark(1, ALLE_GERAETE, 6)
        kalkstreuer(1)
        baeume(1, 12)
    end },
    stallhof = { umsatz = 170000, baue = function()
        g_farmlandManager.lands[7] = { id = 7, areaHa = 2, xWorldPos = 7500, zWorldPos = 500 }
        g_farmlandManager.owner[7] = 1
        stall(1, { tiere = 120, max = 200, ware = "WOOL", futter = 10000, verbrauch = 60 })
        stall(1, { tiere = 30, max = 60, ware = "GOATMILK", futter = 5000, verbrauch = 20 })
        betrieb(1, "Weberei", WEBEREI); betrieb(1, "Kaeserei", KAESEREI)
        Stub.silo(1, { WOOL = 20000, GOATMILK = 6000, FABRIC = 5000, CHEESE = 3000, DRYGRASS_WINDROW = 60000 })
        fuhrpark(1, {}, 3)
        baeume(7, 14)
    end },
    gross = { umsatz = 700000, baue = function()
        Stub.feld(1, "GRASS", "Walter", { ha = 15 })
        Stub.feld(1, "WHEAT", "Katie", { ha = 25 })
        Stub.feld(1, nil, "Ben", { ha = 20 })
        stall(1, { tiere = 500, max = 700, ware = "WOOL", futter = 80000, verbrauch = 300 })
        stall(1, { tiere = 100, max = 160, ware = "GOATMILK", futter = 30000, verbrauch = 80 })
        local function gross(l) local t = {} for i, x in ipairs(l) do t[i] = { rein = x.rein, raus = x.raus, aktiv = x.aktiv,
            menge = x.menge * 6 } end return t end
        betrieb(1, "Saegewerk", gross(SAEGE)); betrieb(1, "Weberei", gross(WEBEREI)); betrieb(1, "Kaeserei", gross(KAESEREI))
        Stub.silo(1, { WOOL = 90000, GOATMILK = 60000, FABRIC = 60000, CHEESE = 40000, BOARDS = 90000, PLANKS = 60000,
            WHEAT = 200000, DRYGRASS_WINDROW = 300000, CLOTHES = 10000 })
        fuhrpark(1, ALLE_GERAETE, 16)
        kalkstreuer(1)
        baeume(1, 30); baeume(2, 20)
    end },
}
L.NAMEN = { "heute", "acker", "stallhof", "gross" }
L.stationen = stationen

-- frischer Hof, liefert das Hofbild und g
function L.hof(name)
    L.frisch()
    local h = L.HOEFE[name]
    stationen()
    h.baue()
    Stub.start()
    local hb = HW.brett.hofbild(1, nil, nil)
    local gg = math.min(2.2, math.max(1, math.sqrt(h.umsatz / 160000)))
    return hb, gg
end

function L.c(kid, min, gg, merk, monat)
    return { farmId = 1, monat = monat or 40, kid = kid, min = min, euro = 270 * min * gg, g = gg, f = gg, bes = true,
        merk = merk or { getan = {}, waren = {}, baeume = {} }, nr = 1 }
end

function JPteil(hb, kid, min, gg, merk)
    local z = HW.jahr.ZEILEN[kid]
    assert(z, "Zeile fehlt: " .. tostring(kid))
    return z.teile(hb, L.c(kid, min, gg, merk))
end

-- Minuten nachgerechnet mit den Saetzen der Bauvorgabe. Pauschale Arten (Trog, Monat, Zaun, Kauf) fuellen den Rest.
function L.minuten(hb, teile, min, gg)
    local sum, pauschal = 0, false
    for _, t in ipairs(teile) do
        local m = 0
        if t.art == "liefer" then
            for _, s in ipairs(hb.stationen) do if s.id == t.station then m = t.ziel * s.preise[t.ware] / 270 end end
        elseif t.art == "flaeche" then m = t.ziel * 8
        elseif t.art == "ballen" or t.art == "wickel" then m = t.ziel * 2.5
        elseif t.art == "faellen" then m = t.ziel * 4
        elseif t.art == "pflanz" then m = t.ziel * 1.5
        elseif t.art == "rep" then m = t.ziel * 10
        elseif t.art == "lack" then m = t.ziel * 20
        elseif t.art == "jung" then m = t.ziel * 5
        elseif t.art == "herstellen" then m = t.ziel / 500 * 30
        elseif t.art == "ort" then
            if t.was == "ballen" then m = t.ziel * 10 / 6
            elseif t.was == "stamm" then m = t.ziel * 10
            else m = math.ceil(t.ziel / 3000) * 10 end
        elseif t.art == "trog" or t.art == "zaun" or t.art == "monat" or t.art == "kauf" then pauschal = true
        else T.ok(false, "unbekannte Art " .. tostring(t.art)) end
        sum = sum + m / gg
    end
    if pauschal then sum = math.max(sum, min) end
    return sum
end

-- Warenwert, der an Ort weggegeben wird (geschaetzt wie in der Mod: 500 je Stamm, 4000 l je Ballen)
function L.verschenkt(t)
    if t.art ~= "ort" then return 0 end
    if t.was == "ballen" then return t.ziel * 4000 * 0.12 end
    if t.was == "stamm" then return t.ziel * 500 end
    local teuer = 0
    for _, w in ipairs(t.waren) do teuer = math.max(teuer, (PREISE[w] or 0) * 1.15) end
    return t.ziel * teuer
end
