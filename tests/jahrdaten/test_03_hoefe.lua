-- Jahresprogramm auf den vier Hoefen der Vorgabe: jede Seite jeder Etappe, Minuten, Wert, Schaffbarkeit
loadFileFn(MOD_ROOT .. "tests/jahrdaten/lib.lua")

local function grenzen(min)
    if min <= 15 then return 9, 25 end
    if min == 30 then return 24, 45 end
    if min == 60 then return 48, 75 end
    return 40, 65
end

local function mengen(hb, gg, teile, wo)
    local kaputt, lack, frei, tiere = 0, 0, 0, 0
    for _, v in ipairs(hb.fahrzeuge) do
        if v.schaden >= 0.1 then kaputt = kaputt + 1 end
        if v.lack >= 0.1 then lack = lack + 1 end
    end
    for _, s in ipairs(hb.staelle) do frei, tiere = frei + s.frei, tiere + s.tiere end
    local ha = (hb.acker or 0) + (hb.wiese or 0)
    for _, t in ipairs(teile) do
        T.ok(t.ziel == nil or t.ziel > 0, wo .. " Ziel > 0")
        if t.art == "flaeche" then
            local passend = ha
            if t.arbeit == "mahd" then passend = hb.wiese end
            local mal = t.arbeit == "*" and 3 or 1
            T.ok(t.ziel <= 0.6 * passend * mal + 0.001, wo .. " Flaeche schaffbar " .. t.ziel)
        elseif t.art == "ballen" or t.art == "wickel" then T.ok(t.ziel <= ha * 12, wo .. " Ballen " .. t.ziel)
        elseif t.art == "faellen" then T.ok(t.ziel <= HW.brett.bau.baeume(hb), wo .. " Baeume da")
        elseif t.art == "pflanz" then T.ok(t.ziel <= 80, wo .. " Pflanzen")
        elseif t.art == "rep" then T.ok(t.ziel <= kaputt, wo .. " Reparatur")
        elseif t.art == "lack" then T.ok(t.ziel <= lack, wo .. " Lack")
        elseif t.art == "jung" then T.ok(t.ziel <= frei and t.ziel <= math.ceil(tiere * 0.25), wo .. " Jungtiere")
        elseif t.art == "kauf" then T.ok(t.ziel <= frei * 1000, wo .. " Kauf")
        elseif t.art == "liefer" then
            local m = HW.brett.moeglich(hb, t.ware)
            T.ok(m == nil or t.ziel <= m, wo .. " Liefern " .. t.ware .. " " .. t.ziel)
        elseif t.art == "herstellen" then
            local zu = hb.zuwachs[t.ware] or 0
            T.ok(zu == 0 or t.ziel <= zu * 3, wo .. " Herstellen " .. t.ware .. " " .. t.ziel)
        elseif t.art == "monat" then
            T.ok(({ trog = 1, gesund = 1, stehen = 1, vorrat = 1 })[t.pruef] ~= nil and t.stand == 0, wo .. " Monat")
        end
    end
end

local function pruefeZeile(hb, gg, v, e, nr, kid, wo, werte, merk)
    local teile = JPteil(hb, kid, e.min, gg, merk)
    if teile == nil then return nil end
    T.ok(#teile > 0, wo .. " leer")
    local m = L.minuten(hb, teile, e.min, gg)
    local lo, hi = grenzen(e.min)
    -- der kleine Hof darf bei "Raus aufs Feld" auch nur einmal das ganze Feld bekommen
    if kid == "JF_acker" then lo = 0 end
    T.ok(m >= lo and m <= hi, string.format("%s %s Minuten %.1f (min %d)", wo, kid, m, e.min))
    mengen(hb, gg, teile, wo .. " " .. kid)
    local w = 0
    for _, t in ipairs(teile) do w = w + L.verschenkt(t) end
    if w > (werte[kid] or 0) then werte[kid] = w end
    local text = HW.codec.encode(teile)
    T.ok(type(text) == "string" and #text > 0, wo .. " speicherbar")
    return teile
end

for _, name in ipairs(L.NAMEN) do
    local hb, gg = L.hof(name)
    local JP = HW.jahr
    T.ok(hb.felder ~= nil, name .. " Hofbild")
    local merk = { getan = {}, waren = {}, baeume = { { 1, 1 } } }
    for _, v in ipairs(JP.VORHABEN) do
        local angeboten = v.nurWenn == nil or v.nurWenn(hb)
        for nr, e in ipairs(v.etappen) do
            local wo = name .. " " .. v.id .. " " .. nr
            local werte = {}
            if e.regel ~= "anzahl" then
                local beste = {}
                for _, seite in ipairs({ "feld", "tiere" }) do
                    local erste, treffer = nil, 0
                    for _, kid in ipairs(e[seite]) do
                        local t = pruefeZeile(hb, gg, v, e, nr, kid, wo .. " " .. seite, werte, merk)
                        if t ~= nil then
                            erste = erste or kid; treffer = treffer + 1
                            local w = 0
                            for _, x in ipairs(t) do w = w + L.verschenkt(x) end
                            beste[seite] = math.max(beste[seite] or 0, w)
                        end
                    end
                    -- Seite eines Hofs ohne das Passende darf fehlen, nur wenn das Vorhaben dort nie angeboten wird
                    if angeboten then T.ok(erste ~= nil, wo .. " " .. seite .. " liefert eine Zeile") end
                end
                T.ok((beste.feld or 0) + (beste.tiere or 0) <= 2000 * gg + 0.001,
                    string.format("%s verschenkt %.0f von %.0f", wo, (beste.feld or 0) + (beste.tiere or 0), 2000 * gg))
            else
                local n = 0
                for _, kid in ipairs(e.aus) do
                    if pruefeZeile(hb, gg, v, e, nr, kid, wo, werte, merk) then n = n + 1 end
                end
                T.ok(n >= 4, wo .. " mindestens vier zur Wahl (" .. n .. ")")
            end
        end
    end
end

-- Herdbuch nur mit 30 Tieren, Regal nur mit zwei Betrieben und vier Waren, Sturm mit Wald oder Saege
local function angebot(name)
    local hb = L.hof(name)
    local out = {}
    for _, v in ipairs(HW.jahr.VORHABEN) do out[v.id] = v.nurWenn == nil or v.nurWenn(hb) end
    return out
end
local a = angebot("heute")
T.ok(a.herdbuch and a.regal and a.sturm and a.scheune, "heutiger Hof: alles")
a = angebot("acker")
T.ok(not a.herdbuch and not a.regal, "Ackerhof: kein Herdbuch, kein Regal")
a = angebot("stallhof")
T.ok(a.herdbuch and a.regal, "Stallhof: Herdbuch und Regal")
