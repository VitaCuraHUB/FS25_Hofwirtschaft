-- Beweis zum Umbau der Startziel-Anzeige: die Wertung ist dieselbe wie in der Fassung davor (Commit 69eb9fb).
-- Die alten Dateien kommen aus git und laufen mit eigener Darlehen-Tabelle neben den neuen, auf derselben Welt.
-- Wer die Wertung spaeter bewusst aendert, loescht diesen Test.
loadFileFn(MOD_ROOT .. "tests/bank/gruender_attrappe.lua")
local ALT = "69eb9fb"

local function alteQuelle(datei)
    local p = io.popen('git -C "' .. MOD_ROOT .. '." show ' .. ALT .. ":scripts/bank/" .. datei)
    local s = p:read("*a"); p:close()
    return s
end
if alteQuelle("BankMessung.lua") == "" then
    realPrintFn("TEST uebersprungen: alte Fassung " .. ALT .. " nicht aus git lesbar")
    return
end

Gr.setup()
local function alteFassung()
    local bank = setmetatable({}, { __index = HWBank })
    local env = setmetatable({ HWBank = bank }, { __index = _G })
    for _, datei in ipairs({ "BankMessung.lua", "BankDarlehen.lua", "BankPaketAnzeige.lua" }) do
        local f = assert(loadstring(alteQuelle(datei), "@alt/" .. datei))
        setfenv(f, env)
        f()
    end
    return rawget(bank, "darlehen")
end

local alt, neuD = alteFassung(), HWBank.darlehen
T.ok(alt ~= nil and alt ~= neuD and HWBank.darlehen == neuD, "zwei getrennte Fassungen")
T.ok(alt.einnahmenLetzte == nil and neuD.einnahmenLetzte ~= nil, "alt ist wirklich die alte")

-- fester Streuwert statt Zufall
local saat = 7
local function w(a, b)
    saat = (saat * 16807) % 2147483647
    return a + saat % (b - a + 1)
end
local function aus(l) return l[w(1, #l)] end

g_currentMission.animalSystem.getSubTypeByIndex = function(_, i) return { name = i == 2 and "GOAT" or "SHEEP_BLACK" } end
local QUELLEN = { "ernte", "milch", "produkte", "holz", "ballen", "bga", "auftraege", "tiere", "tierkauf", "zukauf",
    "auftragszahl", "lohnfabrik", "wolle" }

local function welt()
    g_currentMission.vehicleSystem.vehicles = {}
    g_currentMission.placeableSystem.placeables = {}
    st.gruend.kauf, st.gruend.geschenk, st.fz = {}, {}, {}
    for i = 1, w(0, 4) do
        local id = "v" .. i
        Gr.maschine(w(1, 90) * 1000, id, w(1, 4) == 1 and 2 or 1, { price = w(1, 100) * 1000 })
        if w(1, 3) == 1 then st.gruend.kauf[id] = w(1, 100) * 1000 end
        if w(1, 6) == 1 then st.gruend.geschenk[id] = true end
        if w(1, 4) == 1 then st.fz[#st.fz + 1] = { uid = id, rest = w(1, 50) * 1000 } end
    end
    Gr.land(w(0, 10))
    for _ = 1, w(0, 4) do
        local art = w(1, 4)
        local s = Gr.stall(art, 0, w(1, 5) == 1 and 2 or 1)
        s.price = w(1, 3) == 1 and w(1, 100) * 1000 or nil
        local c = {}
        for i = 1, w(0, 3) do c[i] = { age = w(0, 30), numAnimals = w(1, 60), subTypeIndex = w(1, 2) } end
        local n = 0
        for _, x in ipairs(c) do n = n + x.numAnimals end
        function s:getClusters() return c end
        function s:getNumOfAnimals() return n end
    end
    for _ = 1, w(0, 3) do Gr.fabrik() end
end

local function ziel()
    local tier = aus({ { "COW" }, { "PIG", "SHEEP" }, { "SHEEP" }, { "PIG", "SHEEP", "CHICKEN" } })
    local k = aus({
        { id = "maschinenNetto", wert = w(1, 200) * 1000 }, { id = "hektarEigen", wert = w(1, 10) },
        { id = "tiere", wert = w(1, 120), tier = tier, alter = w(1, 2) == 1 and { SHEEP = 8, COW = 18, PIG = 6 } or nil,
            ohne = w(1, 2) == 1 and "GOAT" or nil },
        { id = "staelle", wert = w(1, 3), tier = tier, mindestpreis = w(1, 2) == 1 and 40000 or nil },
        { id = "fabrikenBesitz", wert = w(1, 3) },
        { id = "einnahmen", wert = w(1, 200) * 1000, quelle = aus({ "milch", "produkte", "auftraege" }) },
        { id = "einnahmen", wert = w(1, 300) * 1000 }, { id = "auftraege", wert = w(1, 20) },
    })
    if w(1, 4) == 1 then k.allein = math.ceil(k.wert / 2) end
    return k
end

local function reihen(laenge)
    local q = {}
    for _, name in ipairs(QUELLEN) do
        if w(1, 5) > 1 then
            q[name] = {}
            for i = 1, laenge do q[name][i] = w(0, name == "auftragszahl" and 4 or 20000) end
        end
    end
    return q
end

local function fall()
    local d = { aktiv = w(0, 40), q = reihen(w(0, 12)), pm = {}, m = {}, leute = aus({ {}, { "a" }, { "a,b" } }), stand = "offen" }
    local e = { id = aus({ "stichtag", "stichtag", "jahrespruefung" }), nach = aus({ 3, 6, 12, 24, 36 }),
        s = aus({ "offen", "offen", "nachfrist" }), k = {} }
    for i = 1, w(1, 4) do
        local k = ziel()
        if e.s == "nachfrist" and k.id == "einnahmen" then k.rest, e.q = w(0, 100) * 1000, reihen(w(0, 3)) end
        if w(1, 3) > 1 then
            d.m[neuD.kritName(k)] = { w(0, 200000), w(0, 200000), w(0, 200000) }
            if w(1, 2) == 1 then d.m[neuD.kritName(k)] = { w(0, 5), w(0, 50), w(0, 150) } end
        end
        e.k[i] = k
    end
    e.nachfrist = e.s == "nachfrist" and { monate = 3, ab = 80, faktor = 2 } or nil
    return d, e
end

local function text(...)
    local t = {}
    for i = 1, select("#", ...) do t[i] = tostring((select(i, ...))) end
    return table.concat(t, " ")
end

local vergleiche, falsch, erfuellt, offen, fenster = 0, {}, 0, 0, 0
local function gleich(a, b, was)
    vergleiche = vergleiche + 1
    if a ~= b and #falsch < 5 then falsch[#falsch + 1] = was .. ": alt " .. a .. ", neu " .. b end
end
for n = 1, 1500 do
    welt()
    local d, e = fall()
    for _, heute in ipairs({ false, true }) do
        for i, k in ipairs(e.k) do
            gleich(text(alt.kritStand(1, st, d, e, k, heute)), text(neuD.kritStand(1, st, d, e, k, heute)),
                "Fall " .. n .. " kritStand " .. i)
        end
        local a, b = text(alt.etappeStand(1, st, d, e, heute)), text(neuD.etappeStand(1, st, d, e, heute))
        gleich(a, b, "Fall " .. n .. " etappeStand")
        if a:sub(1, 4) == "true" then erfuellt = erfuellt + 1 else offen = offen + 1 end
    end
    gleich(text(alt.aufKurs(1, st, d, e)), text(neuD.aufKurs(1, st, d, e)), "Fall " .. n .. " aufKurs")
    -- die neue Anzeige darf am Vertrag nichts veraendern; ausserhalb des Wertungsjahrs zeigt sie, was sie immer zeigte
    local vorher = HW.codec.encode({ d = d, e = e })
    for i, k in ipairs(e.k) do
        local ist, soll, wort, monate = neuD.anzeigeStand(1, st, d, e, k)
        if monate == nil then
            local i0, s0 = alt.kritStand(1, st, d, e, k)
            gleich(text(i0, s0, alt.wortSeite(d, e, k, i0, s0)), text(ist, soll, wort), "Fall " .. n .. " Anzeige " .. i)
        else
            fenster = fenster + 1
        end
    end
    d.paket, d.fz, d.et = "klein", 0, { e }
    local davor = HW.codec.encode(d)
    st.gruend.d = d
    neuD.zeilen(1)
    HWBank.heuteZeilen(1)
    gleich(davor, HW.codec.encode(d), "Fall " .. n .. " Anzeige aendert den Vertrag")
    st.gruend.d = nil
    gleich(vorher:len() > 0 and "ok" or "", "ok", "Kopie")
end
T.eq(table.concat(falsch, "\n"), "", "Wertung unveraendert")
T.ok(vergleiche > 12000, "viele Vergleiche: " .. vergleiche)
T.ok(erfuellt > 100 and offen > 100, "erfuellte (" .. erfuellt .. ") und offene (" .. offen .. ") Etappen dabei")
T.ok(fenster > 50, "Faelle im Wertungsjahr dabei: " .. fenster)
realPrintFn("TEST Wertung alt/neu: " .. vergleiche .. " Vergleiche, " .. erfuellt .. " erfuellt, " .. offen .. " offen, " .. fenster .. " im Wertungsjahr")
