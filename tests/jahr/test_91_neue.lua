-- Die vier neuen Vorhaben und die zweiten Kapitel: Aufbau, Texte, Mengen auf den vier Hoefen (mit und ohne Orte),
-- danach jedes einmal ganz durch mit echtem Motor, Brett und Auftragsketten (test_90 mit DL_NEU).
loadFileFn(MOD_ROOT .. "tests/jahrdaten/lib.lua")

local frisch = L.frisch
function L.frisch()
    frisch()
    loadFileFn(MOD_ROOT .. "scripts/jahr/JPVorhaben2.lua")
    loadFileFn(MOD_ROOT .. "scripts/jahr/JPZeilen2.lua")
end
L.frisch()
local JP = HW.jahr

local neu = {}
for _, v in ipairs(JP.VORHABEN) do if v.neu then neu[#neu + 1] = v end end

-- ------------------------------------------------------------------ Aufbau

local soll = { "spielschiff1", "bagger1", "muehle1", "dorffest1", "scheune2", "herdbuch2", "sturm2" }
T.eq(#neu, #soll, "sieben neue Eintraege")
for i, v in ipairs(neu) do
    local name = v.id .. v.kapitel
    T.eq(name, soll[i], "Reihenfolge")
    T.ok(v.art == "geschenk" and v.gespann == true and v.jahrestag == true, name .. " Grundfelder")
    if v.kapitel == 2 then T.ok(v.vor == v.id .. ":1" and v.abJahr == 4, name .. " zweites Kapitel") end
    T.ok(#v.etappen >= 4 and #v.etappen <= 5, name .. " vier bis fuenf Etappen")
    local summe, ids, fragen, glueck, vorher = 0, {}, 0, 0, nil
    for nr, e in ipairs(v.etappen) do
        local wo = name .. " Etappe " .. nr
        T.ok(not ids[e.id], wo .. " id einmal"); ids[e.id] = true
        summe = summe + e.rechnung
        if e.frage then
            fragen = fragen + 1
            T.ok(e.frage.art == "text" or (e.frage.art == "wahl" and #e.frage.wahl == 2), wo .. " Frage")
        end
        if e.glueck then
            glueck = glueck + 1
            T.ok(e.glueck == "rechnung" or e.glueck == "wort", wo .. " Glueck")
            if e.glueck == "rechnung" then T.ok(v.etappen[nr + 1] ~= nil, wo .. " danach kommt noch eine Rechnung") end
        end
        if e.post then T.ok((e.warten or 0) >= 1 and nr < #v.etappen, wo .. " Brief nur mit Wartezeit") end
        if e.regel == "anzahl" then
            T.ok(e.text == nil and #e.aus >= e.n + 2, wo .. " Auswahl")
            for _, kid in ipairs(e.aus) do T.ok(JP.ZEILEN[kid] ~= nil, wo .. " Zeile " .. kid) end
        else
            for _, seite in ipairs({ "feld", "tiere" }) do
                local not_ = false
                T.ok(#e[seite] >= 2, wo .. " " .. seite .. " zwei Zeilen")
                for _, kid in ipairs(e[seite]) do
                    local z = JP.ZEILEN[kid]
                    if T.ok(z ~= nil, wo .. " Zeile " .. kid) then
                        T.eq(z.seite, seite, wo .. " Seite " .. kid)
                        not_ = not_ or z.notnagel
                    end
                end
                T.ok(not_, wo .. " " .. seite .. " mit Notnagel")
            end
        end
    end
    T.near(summe, 1, name .. " Rechnungen ergeben eins")
    T.eq(fragen, 1, name .. " eine Frage")
    T.ok(glueck >= 1, name .. " Glueck")
end

-- ------------------------------------------------------------------ Texte

local function lies(datei)
    local f = assert(io.open(MOD_ROOT .. "l10n/parts/" .. datei, "rb"))
    local s = f:read("*a"); f:close()
    local t = {}
    for k, v in s:gmatch('<text name="([^"]+)" text="([^"]*)"') do
        T.ok(t[k] == nil, datei .. " doppelt: " .. k)
        t[k] = v:gsub("&quot;", '"'):gsub("&lt;", "<"):gsub("&amp;", "&")
    end
    return t
end
local sprachen = { de = lies("jahr2_de.xml"), en = lies("jahr2_en.xml") }
local basis = { de = lies("jahr_de.xml"), en = lies("jahr_en.xml") }

local function laenge(s)
    local n = 0
    for i = 1, #s do local b = s:byte(i); if b < 128 or b >= 192 then n = n + 1 end end
    return n
end

local gebraucht = {}
local function will(k, max)
    gebraucht[k] = true
    for name, t in pairs(sprachen) do
        local x = t[k]
        if T.ok(x ~= nil and x ~= "", name .. " fehlt: " .. k) then
            T.ok(laenge(x) <= (max or 400), name .. " zu lang (" .. laenge(x) .. "): " .. k .. " " .. x)
        end
    end
end
local zeilenNeu = {}
for _, v in ipairs(neu) do
    local p = "hw_jp_" .. v.id .. v.kapitel
    will(p .. "_t", 28); will(p .. "_a"); will(p .. "_f", 160); will(p .. "_j1", 160); will(p .. "_q", 60)
    for name, t in pairs(sprachen) do
        local saetze = 0
        for _ in (t[p .. "_a"] or ""):gmatch("[%.%?!]") do saetze = saetze + 1 end
        T.ok(saetze >= 2 and saetze <= 3, name .. " Angebot 2 bis 3 Saetze: " .. p .. " (" .. saetze .. ")")
        local _, n = (t[p .. "_j1"] or ""):gsub("%%s", "")
        T.eq(n, 1, name .. " Jahrestag nennt die Maschine: " .. p)
    end
    for nr, e in ipairs(v.etappen) do
        will(p .. "_e" .. nr .. "_t", 30); will(p .. "_e" .. nr .. "_s", 160)
        for _, k in pairs(e.text or {}) do will(k .. "_t", 34); will(k .. "_s", 160) end
        for _, k in ipairs(e.post or {}) do will(k, 160) end
        if e.glueck then will(p .. "_g" .. nr, 160) end
        local f = e.frage
        if f ~= nil then
            will(f.knopf, 34)
            if f.art == "text" then will(f.vorgabe, 24); will(f.dank, 160)
            else for _, w in ipairs(f.wahl) do will(f.namen[w], 24); will(p .. "_qd_" .. w, 160) end end
        end
        for _, l in ipairs({ e.feld or {}, e.tiere or {}, e.aus or {} }) do
            for _, kid in ipairs(l) do zeilenNeu[kid] = true end
        end
    end
    -- der Name der Person steht in jahr_*.xml (Kapitaen Lueders und der Spielplatzbauer dort mit allen Leuten)
    if v.wer ~= "lueders" and v.wer ~= "zwillinge" then
        for name in pairs(sprachen) do
            T.ok(basis[name]["hw_jp_wer_" .. v.wer] ~= nil, name .. " Person fehlt: " .. v.wer)
        end
    end
end
for kid in pairs(zeilenNeu) do
    local k = "hw_jp_z_" .. kid
    if basis.de[k .. "_t"] == nil then will(k .. "_t", 34); will(k .. "_s", 160) end
end
for name, t in pairs(sprachen) do
    for k, x in pairs(t) do
        T.ok(gebraucht[k], name .. " ungenutzt: " .. k)
        T.ok(basis[name][k] == nil, name .. " doppelt mit jahr_*.xml: " .. k)
        T.ok(not x:find("\226\128\147") and not x:find("\226\128\148") and not x:find(" %- "), name .. " Gedankenstrich: " .. k)
        if not k:find("_j1$") then T.ok(not x:find("%%"), name .. " Platzhalter: " .. k) end
        T.ok(sprachen.de[k] ~= nil and sprachen.en[k] ~= nil, name .. " nur in einer Sprache: " .. k)
    end
end
for k, x in pairs(sprachen.de) do
    T.ok(not x:find("fuer") and not x:find("ueb") and not x:find("oe[fhn]") and not x:find("%f[%a]Du%f[%A]")
        and not x:find("%f[%a]du%f[%A]"), "Umlaute und Anrede: " .. k)
end

-- ------------------------------------------------------------------ Mengen auf den vier Hoefen, mit und ohne Orte

local function pruefe(hb, gg, teile, wo)
    local kaputt, tierzahl, frei = 0, 0, 0
    for _, v in ipairs(hb.fahrzeuge) do if v.schaden >= 0.1 then kaputt = kaputt + 1 end end
    for _, s in ipairs(hb.staelle) do frei, tierzahl = frei + s.frei, tierzahl + s.tiere end
    local ha = (hb.acker or 0) + (hb.wiese or 0)
    for _, t in ipairs(teile) do
        T.ok(t.ziel == nil or t.ziel > 0, wo .. " Ziel")
        if t.art == "ballen" then T.ok(t.ziel <= ha * 12, wo .. " Ballen")
        elseif t.art == "faellen" then T.ok(t.ziel <= HW.brett.bau.baeume(hb), wo .. " Baeume")
        elseif t.art == "rep" then T.ok(t.ziel <= kaputt, wo .. " Reparatur")
        elseif t.art == "jung" then T.ok(t.ziel <= frei, wo .. " Jungtiere")
        elseif t.art == "ort" then
            T.ok(t.x ~= nil and t.z ~= nil and t.station ~= nil, wo .. " Ort mit Stelle")
            if t.was == "ladung" then T.ok((hb.bestand[t.waren[1]] or 0) >= t.ziel, wo .. " Fuhre aus dem Lager") end
        elseif t.art == "liefer" then
            local m = HW.brett.moeglich(hb, t.ware)
            T.ok(m == nil or t.ziel <= m, wo .. " Liefern " .. t.ware)
        end
    end
end

local function grenzen(min)
    if min <= 15 then return 9, 25 end
    return 40, 65
end

local function hoefePruefen(mitOrten)
    local zuPerson = 0
    for _, name in ipairs(L.NAMEN) do
        local hb, gg = L.hof(name)
        local J = HW.jahr
        if mitOrten then
            J.ortStation = function(o) return { id = "jp:" .. o, name = "hw_jp_ort_" .. o, x = 128, z = 54 } end
            J.ort = function(wer) return { id = "jp:" .. wer, name = "hw_jp_ort_" .. wer, x = 100, z = 100 } end
        end
        local merk = { getan = {}, waren = {}, baeume = { { 1, 1 } } }
        for _, v in ipairs(J.VORHABEN) do
            if v.neu and (v.nurWenn == nil or v.nurWenn(hb)) then
                for nr, e in ipairs(v.etappen) do
                    local wo = name .. (mitOrten and " Orte " or " ") .. v.id .. v.kapitel .. " " .. nr
                    local verschenkt = {}
                    local function zeile(kid, seite)
                        local t = JPteil(hb, kid, e.min, gg, merk)
                        if t == nil then return false end
                        local m = L.minuten(hb, t, e.min, gg)
                        local lo, hi = grenzen(e.min)
                        T.ok(m >= lo and m <= hi, string.format("%s %s Minuten %.1f", wo, kid, m))
                        pruefe(hb, gg, t, wo .. " " .. kid)
                        local w = 0
                        for _, x in ipairs(t) do
                            w = w + L.verschenkt(x)
                            if x.art == "ort" and tostring(x.station):sub(1, 3) == "jp:" then zuPerson = zuPerson + 1 end
                        end
                        verschenkt[seite] = math.max(verschenkt[seite] or 0, w)
                        T.ok(#HW.codec.encode(t) > 0, wo .. " speicherbar")
                        return true
                    end
                    if e.regel == "anzahl" then
                        local n = 0
                        for _, kid in ipairs(e.aus) do if zeile(kid, "alle") then n = n + 1 end end
                        T.ok(n >= e.n + 1, wo .. " genug zur Wahl (" .. n .. ")")
                    else
                        for _, seite in ipairs({ "feld", "tiere" }) do
                            local n = 0
                            for _, kid in ipairs(e[seite]) do if zeile(kid, seite) then n = n + 1 end end
                            T.ok(n >= 1, wo .. " " .. seite .. " hat eine Zeile")
                        end
                        T.ok((verschenkt.feld or 0) + (verschenkt.tiere or 0) <= 2000 * gg + 0.001,
                            wo .. " verschenkt " .. ((verschenkt.feld or 0) + (verschenkt.tiere or 0)))
                    end
                end
            end
        end
    end
    return zuPerson
end
T.eq(hoefePruefen(false), 0, "ohne Orte: Fuhren an Abladestellen")
T.ok(hoefePruefen(true) > 20, "mit Orten: Fuhren zu den Personen")

L.frisch = frisch

-- ------------------------------------------------------------------ einmal ganz durch

DL_NEU = true
local ok, err = pcall(loadFileFn, MOD_ROOT .. "tests/jahr/test_90_durchlauf.lua")
DL_NEU = nil
T.ok(ok, "Durchlauf: " .. tostring(err))
