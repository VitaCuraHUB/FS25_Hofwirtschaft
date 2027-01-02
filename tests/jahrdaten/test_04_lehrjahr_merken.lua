-- Lehrjahr: nach jeder Wahl bleiben genug Taetigkeiten; Merkzettel; verschiedene Waren im Regal
loadFileFn(MOD_ROOT .. "tests/jahrdaten/lib.lua")

local function wahlen(liste, n)
    local out = {}
    local function geh(ab, jetzt)
        if #jetzt == n then out[#out + 1] = { unpack(jetzt) }; return end
        for i = ab, #liste do
            jetzt[#jetzt + 1] = liste[i]; geh(i + 1, jetzt); jetzt[#jetzt] = nil
        end
    end
    geh(1, {})
    return out
end

for _, name in ipairs(L.NAMEN) do
    local hb, gg = L.hof(name)
    local v = nil
    for _, x in ipairs(HW.jahr.VORHABEN) do if x.id == "lehrjahr" then v = x end end
    local kann = {}
    local function geht(kid)
        if kann[kid] == nil then kann[kid] = JPteil(hb, kid, 15, gg) ~= nil end
        return kann[kid]
    end
    local function frei(etappe, getan)
        local out = {}
        for _, kid in ipairs(etappe.aus) do if not getan[kid] and geht(kid) then out[#out + 1] = kid end end
        return out
    end
    local schlecht = 99
    for _, a in ipairs(wahlen(frei(v.etappen[1], {}), 4)) do
        local g1 = {}
        for _, k in ipairs(a) do g1[k] = true end
        for _, b in ipairs(wahlen(frei(v.etappen[2], g1), 4)) do
            local g2 = {}
            for k in pairs(g1) do g2[k] = true end
            for _, k in ipairs(b) do g2[k] = true end
            schlecht = math.min(schlecht, #frei(v.etappen[3], g2))
        end
    end
    -- Feldarbeit gibt es nur, wenn sie gerade geht: ein reiner Ackerhof hat dann auch mal nur zwei zur Wahl
    T.ok(schlecht >= 2 and schlecht < 99, name .. " im dritten Teil bleiben mindestens zwei: " .. schlecht)
end

-- "stehen" nur mit gemerkten Baeumen (gemerkt wird im Motor)
local hb, gg = L.hof("heute")
local JP = HW.jahr
local merk = { getan = {}, waren = {}, baeume = { { 1, 2 } } }
T.eq(JPteil(hb, "JF_stehen", 50, gg, merk)[1].pruef, "stehen", "stehen nur mit gemerkten Baeumen")
T.eq(JPteil(hb, "JF_stehen", 50, gg, {}), nil, "ohne Baeume keine Zeile")
-- Nachfuellen allein: mindestens anderthalb Monatsverbraeuche
T.ok(JPteil(hb, "JT_trog", 50, gg)[1].ziel >= 1.5 * hb.verbrauchFutter, "Trog: anderthalb Monate")

-- Regal: nie dieselbe Ware zweimal
local gezeigt, merk2 = {}, { getan = {}, waren = {}, baeume = {} }
for _, kid in ipairs({ "JF_regal", "JT_regal" }) do
    for i = 1, 5 do
        local t = JPteil(hb, kid, 50, gg, merk2)
        if t == nil then break end
        T.ok(not gezeigt[t[1].ware], kid .. " neue Ware " .. t[1].ware)
        gezeigt[t[1].ware] = true
        merk2.waren[t[1].ware] = true
    end
end
local zahl = 0
for _ in pairs(gezeigt) do zahl = zahl + 1 end
T.ok(zahl >= 3, "mehrere verarbeitete Waren: " .. zahl)
-- mit vollem Merkzettel gibt es noch den Korb und die Notloesung
T.ok(JPteil(hb, "JF_regalkorb", 50, gg, merk2) ~= nil or JPteil(hb, "JF_acker", 50, gg, merk2) ~= nil, "Listung moeglich")

-- gleiche Eingabe, gleiches Ergebnis
local x = HW.codec.encode(JPteil(hb, "JT_korb", 50, gg))
T.eq(x, HW.codec.encode(JPteil(hb, "JT_korb", 50, gg)), "fest, kein Zufall")
