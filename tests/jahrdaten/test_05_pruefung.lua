-- Jahresprogramm: Feldware muss zu schaffen sein, "Wolle oder Gewebtes" verlangt keinen Kaese
loadFileFn(MOD_ROOT .. "tests/jahrdaten/lib.lua")

-- 1 ha und fast leeres Lager: keine Fuhre von 27000 l Weizen
L.HOEFE.klein = { umsatz = 160000, baue = function()
    Stub.feld(1, "WHEAT", "Walter", { ha = 1 })
    Stub.silo(1, { WHEAT = 300 })
    Stub.vehicle(1, "x.xml", 30000)
end }
local hb, gg = L.hof("klein")
T.eq(JPteil(hb, "JF_ernte", 50, gg), nil, "zu viel Weizen fuer 1 ha: keine Zeile")

-- Lager reicht: Zeile kommt
L.HOEFE.klein.baue = function()
    Stub.feld(1, "WHEAT", "Walter", { ha = 1 })
    Stub.silo(1, { WHEAT = 40000 })
    Stub.vehicle(1, "x.xml", 30000)
end
hb, gg = L.hof("klein")
T.ok(JPteil(hb, "JF_ernte", 50, gg) ~= nil, "Weizen liegt im Lager: Zeile kommt")

-- Wolle oder Gewebtes
for _, name in ipairs({ "heute", "stallhof", "gross" }) do
    hb, gg = L.hof(name)
    for monat = 41, 64 do
        local t = HW.jahr.ZEILEN.JT_sitz.teile(hb, L.c("JT_sitz", 50, gg, nil, monat))
        if t ~= nil then
            T.ok(t[1].ware == "WOOL" or t[1].ware == "FABRIC" or t[1].ware == "CLOTHES", name .. " Wollkette: " .. t[1].ware)
        end
    end
end
