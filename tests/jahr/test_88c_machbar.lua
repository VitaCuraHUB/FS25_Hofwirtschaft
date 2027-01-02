-- Feldaufgaben nur, wenn die Arbeit auf den Feldern gerade geht; Ballen nur mit Wiese oder Stoppeln.
loadFileFn(MOD_ROOT .. "tests/jahrdaten/lib.lua")
L.frisch()
loadFileFn(MOD_ROOT .. "scripts/jahr/JPZeilen2.lua")
local Z = HW.jahr.ZEILEN
local function hof(feld, geraete)
    local f = { land = 1, ha = 4, x = 5, z = 6 }
    for k, w in pairs(feld) do f[k] = w end
    local hb = { felderInfo = { f }, geraete = {}, staelle = {}, betriebe = {}, fahrzeuge = {}, bestand = {}, stationen = {},
        acker = f.gras and 0 or f.ha, wiese = f.gras and f.ha or 0 }
    for _, a in ipairs(geraete) do hb.geraete[a] = true end
    return hb
end
local function teile(kid, hb, min)
    return Z[kid].teile(hb, { farmId = 1, monat = 40, kid = kid, min = min or 15, g = 1, merk = {} })
end
local steht = { gesaet = false, frei = false, bewuchs = true }
local leer = { frei = true }
local function nur(kid, arbeit, nein, ja)
    T.eq(teile(kid, hof(nein, { arbeit })), nil, kid .. " nicht")
    T.ok(teile(kid, hof(ja, { arbeit })) ~= nil, kid .. " doch")
end
nur("JF_lj_steine", "steine", leer, { steine = true, frei = true })
nur("JF_lj_kalk", "kalk", leer, { kalk = true, frei = true })
nur("JF_lj_striegel", "striegel", steht, { unkraut = true, bewuchs = true })
nur("JF_lj_walze", "walze", steht, { gesaet = true, bewuchs = true })
T.ok(teile("JF_lj_walze", hof({ gras = true, bewuchs = true }, { "walze" })) ~= nil, "Walzen auch auf der Wiese")
for _, a in ipairs({ "saat", "pflug", "grubber" }) do nur("JF_lj_" .. a, a, steht, leer) end
T.eq(teile("JF_saat", hof(steht, { "saat", "walze" }), 40), nil, "Saat nicht in die stehende Frucht")

-- Ballen: Wiese oder Stoppeln, Zahl nach der Flaeche
T.eq(teile("JF_lj_pressen", hof(steht, { "presse" })), nil, "Pressen ohne Wiese und Stroh nicht")
T.ok(teile("JF_lj_pressen", hof({ stoppel = true, frei = true }, { "presse" })) ~= nil, "Stoppeln")
T.eq(teile("JF_presse", hof({ gras = true, ha = 0.5 }, { "presse" }), 15)[1].ziel, 6, "12 je Hektar")
T.eq(teile("JF_presse", hof({ gras = true, ha = 0.25 }, { "presse" }), 60), nil, "zu klein fuer die ganze Zeit")
-- eine Fuhre Heu oder Stroh: Gras nur mit Wender, Stoppeln nur von Fruechten mit Stroh
do
    local JP = HW.jahr
    local function ha(feld, geraete) return JP.heuStrohHa(hof(feld, geraete)) end
    T.eq(ha({ gras = true }, { "presse" }), 0, "Gras ohne Wender wird kein Heu")
    T.eq(ha({ gras = true }, { "presse", "wender" }), 4, "mit Wender schon")
    T.eq(ha({ stoppel = true, frei = true }, { "presse", "wender" }), 0, "Maisstoppeln geben kein Stroh")
    T.eq(ha({ stoppel = true, stroh = true, frei = true }, { "presse" }), 4, "Getreidestoppeln schon")
    local bau = HW.brett.bau
    local platz, fuhren = bau.platz, 0
    bau.platz = function() return { x = 1, z = 1, name = "Dorf", farmId = 0, netz = 0 } end
    for kid, z in pairs(JP.ZEILEN) do
        local function geht(geraete)
            local hb = hof({ gras = true }, geraete)
            hb.fahrzeuge = { {} }
            local ok, t = pcall(z.teile, hb, { farmId = 1, monat = 40, kid = kid, min = 15, g = 1, merk = {} })
            for _, x in ipairs(ok and type(t) == "table" and t or {}) do
                if x.art == "ort" and x.was == "ballen" then return true end
            end
            return false
        end
        T.ok(not geht({ "presse" }), kid .. ": keine Ballenfuhre ohne Wender")
        if geht({ "presse", "wender" }) then fuhren = fuhren + 1 end
    end
    bau.platz = platz
    T.ok(fuhren >= 2, "mit Wender gibt es Ballenfuhren: " .. fuhren)
end

-- kleiner Hof, ein Geraet: einmal das ganze Feld statt Baeume
local t = teile("JF_acker", hof({ frei = true, ha = 1 }, { "pflug" }), 50)
T.ok(t ~= nil and t[1].arbeit == "*" and t[1].ziel == 0.8 and t[1].x == 5, "fast das ganze Feld")
T.eq(teile("JF_acker", hof(steht, { "pflug" }), 50), nil, "nichts zu tun: keine Aufgabe")
T.eq(teile("JF_acker", hof(leer, {}), 50), nil, "ohne Geraet nicht")

-- Nachwuchs nur bei Tieren, die welchen bekommen
local pferde = hof(leer, {})
pferde.staelle = { { tiere = 20, frei = 10, zucht = false } }
T.eq(teile("JT_lj_jung", pferde), nil, "Pferde")
pferde.staelle[2] = { tiere = 20, frei = 10 }
T.ok(teile("JT_lj_jung", pferde) ~= nil, "Schafe daneben")
