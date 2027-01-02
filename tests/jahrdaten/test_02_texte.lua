-- Jahresprogramm: alle Texte in de und en, keine ungenutzten Schluessel, Laengen, Ton
loadFileFn(MOD_ROOT .. "tests/jahrdaten/lib.lua")
L.frisch()
local JP = HW.jahr

local function lies(sprache)
    local f = assert(io.open(MOD_ROOT .. "l10n/parts/jahr_" .. sprache .. ".xml", "rb"))
    local s = f:read("*a"); f:close()
    local t, n = {}, 0
    for k, v in s:gmatch('<text name="([^"]+)" text="([^"]*)"') do
        T.ok(t[k] == nil, sprache .. " doppelt: " .. k)
        t[k], n = v:gsub("&quot;", '"'):gsub("&lt;", "<"):gsub("&amp;", "&"), n + 1
    end
    return t, n
end
local de, nde = lies("de")
local en, nen = lies("en")

-- Zeichen statt Bytes
local function laenge(s)
    local n = 0
    for i = 1, #s do local b = s:byte(i); if b < 128 or b >= 192 then n = n + 1 end end
    return n
end

local soll = {}
local function will(k, max)
    soll[k] = true
    for name, t in pairs({ de = de, en = en }) do
        local x = t[k]
        if T.ok(x ~= nil and x ~= "", name .. " fehlt: " .. k) then
            if max then T.ok(laenge(x) <= max, name .. " zu lang (" .. laenge(x) .. "): " .. k .. " " .. x) end
        end
    end
end
for _, v in ipairs(JP.VORHABEN) do
    local p = "hw_jp_" .. v.id .. v.kapitel
    will(p .. "_t", 28); will(p .. "_a"); will(p .. "_f")
    for nr = 1, #v.etappen do will(p .. "_e" .. nr .. "_t", 30); will(p .. "_e" .. nr .. "_s") end
    will("hw_jp_wer_" .. v.wer)
    for name, t in pairs({ de = de, en = en }) do
        local a, saetze = t[p .. "_a"] or "", 0
        for _ in a:gmatch("[%.%?!]") do saetze = saetze + 1 end
        T.ok(saetze >= 2 and saetze <= 3, name .. " Angebot 2 bis 3 Saetze: " .. p .. " (" .. saetze .. ")")
    end
end
for kid in pairs(JP.ZEILEN) do will("hw_jp_z_" .. kid .. "_t", 34); will("hw_jp_z_" .. kid .. "_s", 160) end

-- Personen (auch die der spaeteren Vorhaben) und Orte der Karte
for _, w in ipairs({ "werkstatt", "zuchtwartin", "foerster", "brandt", "feuerwehr", "lehrerin", "nachbar", "gemeinde",
    "lueders", "zwillinge" }) do will("hw_jp_wer_" .. w, 34) end
for _, o in ipairs({ "baeckerei", "viehhaendler", "museum", "bagger", "spielschiff", "spielhalle", "bauernmarkt",
    "saegewerk", "wagner", "depot", "bahnhof", "schule", "feuerwache", "wasserturm", "reiterhof", "muehle",
    "spinnerei", "fahrzeughaendler", "feld" }) do will("hw_jp_ort_" .. o, 34) end

-- eigene Saetze je Etappe und Seite, Post, Glueck, Frage, Jahrestag
local jahrestag = {}
for _, v in ipairs(JP.VORHABEN) do
    local p = "hw_jp_" .. v.id .. v.kapitel
    local fragen, briefe = 0, 0
    T.ok(v.jahrestag == true, "Jahrestag " .. p)
    will(p .. "_j1", 160)
    jahrestag[p .. "_j1"] = true
    for nr, et in ipairs(v.etappen) do
        will(p .. "_e" .. nr .. "_s", 160)
        T.eq(et.text ~= nil, et.regel ~= "anzahl", "eigene Saetze " .. p .. " " .. nr)
        for _, k in ipairs(et.text ~= nil and { et.text.feld, et.text.tiere } or {}) do
            will(k .. "_t", 34); will(k .. "_s", 160)
        end
        local nach = v.etappen[nr + 1]
        T.eq(et.post ~= nil, (et.warten or 0) > 0 or (nach ~= nil and nach.ab ~= nil), "Brief nur mit Wartezeit " .. p .. " " .. nr)
        for _, k in ipairs(et.post or {}) do will(k, 160); briefe = briefe + 1 end
        if et.glueck ~= nil then
            T.ok(et.glueck == "rechnung" or et.glueck == "wort", "Glueck-Art " .. p)
            will(p .. "_g" .. nr, 160)
            if et.glueck == "rechnung" then
                local spaeter = false
                for i = nr + 1, #v.etappen do spaeter = spaeter or (v.etappen[i].rechnung or 0) > 0 end
                T.ok(spaeter and v.art == "geschenk", "nach dem Glueck kommt noch eine Rechnung " .. p .. " " .. nr)
            end
        end
        local f = et.frage
        if f ~= nil then
            fragen = fragen + 1
            will(f.q, 80); will(f.knopf, 34)
            if f.art == "text" then
                will(f.vorgabe, 24); will(f.dank, 160)
            else
                T.eq(f.art, "wahl", "Frage-Art " .. p)
                T.eq(#f.wahl, 2, "zwei Antworten " .. p)
                for _, w in ipairs(f.wahl) do will(p .. "_qa_" .. w, 24); will(p .. "_qd_" .. w, 160) end
            end
        end
    end
    T.eq(fragen, 1, "eine Frage je Vorhaben " .. p)
    if v.id ~= "fest" then T.ok(briefe >= 4, "Briefe " .. p) end
end
for name, t in pairs({ de = de, en = en }) do
    for k, x in pairs(t) do
        T.ok(soll[k], name .. " ungenutzt: " .. k)
        T.ok(not x:find("\226\128\147") and not x:find("\226\128\148") and not x:find(" %- "), name .. " Gedankenstrich: " .. k)
        local n = select(2, x:gsub("%%[sd]", ""))
        T.eq(n, jahrestag[k] and 1 or 0, name .. " Platzhalter: " .. k)
        T.ok(k:sub(1, 11) ~= "hw_jp_ui_au" and k:sub(1, 9) ~= "hw_jp_ui_", name .. " ui gehoert dem Motor: " .. k)
    end
end
T.eq(nde, nen, "gleich viele Texte")
for k in pairs(de) do T.ok(en[k] ~= nil, "en fehlt " .. k) end
for k, x in pairs(de) do
    T.ok(not x:find("ae ") and not x:find("fuer") and not x:find("Faell") and not x:find("ueb"), "echte Umlaute: " .. k)
    T.ok(not x:find("%f[%a]Du%f[%A]") and not x:find("%f[%a]du%f[%A]"), "Anrede ihr: " .. k)
end

-- Einweihung: kein Wort von einer Maschine, solange noch nichts geschafft ist
local fest = nil
for _, v in ipairs(JP.VORHABEN) do if v.id == "fest" then fest = v end end
local keys = { "hw_jp_fest1_t", "hw_jp_fest1_a", "hw_jp_fest1_e1_t", "hw_jp_fest1_e1_s" }
for _, e in ipairs(fest.etappen) do
    for _, k in ipairs({ e.text.feld, e.text.tiere }) do keys[#keys + 1] = k .. "_t"; keys[#keys + 1] = k .. "_s" end
    for _, k in ipairs({ "hw_jp_fest1_g1", e.frage.q, e.frage.knopf, "hw_jp_fest1_qa_hinrichs", "hw_jp_fest1_qa_hof",
        "hw_jp_fest1_qd_hinrichs", "hw_jp_fest1_qd_hof" }) do keys[#keys + 1] = k end
    for _, l in ipairs({ e.feld, e.tiere }) do
        for _, kid in ipairs(l) do keys[#keys + 1] = "hw_jp_z_" .. kid .. "_t"; keys[#keys + 1] = "hw_jp_z_" .. kid .. "_s" end
    end
end
for _, k in ipairs(keys) do
    local d, e = de[k] or "", en[k] or ""
    T.ok(not d:find("Maschine") and not d:find("Ger\195\164t") and not d:find("Fahrzeug") and not d:find("Traktor"),
        "Einweihung verraet nichts: " .. k)
    T.ok(not e:lower():find("machine") and not e:lower():find("vehicle") and not e:lower():find("tractor"),
        "Einweihung verraet nichts (en): " .. k)
end
