-- Jahresprogramm: Aufbau der Vorhaben und Zeilen
loadFileFn(MOD_ROOT .. "tests/jahrdaten/lib.lua")
L.frisch()
local JP = HW.jahr

local erwartet = { "scheune", "herdbuch", "sturm", "regal", "hochwasser", "lehrjahr", "nachbar", "fest" }
T.eq(#JP.VORHABEN, 8, "acht Vorhaben")
local gesehen = {}
for i, v in ipairs(JP.VORHABEN) do
    T.eq(v.id, erwartet[i], "Reihenfolge")
    T.eq(v.kapitel, 1, "Kapitel")
    T.ok(not gesehen[v.id], "id einmal")
    gesehen[v.id] = true
    T.ok(v.art == "geschenk" or v.art == "kauf" or v.art == "fest", v.id .. " art")
    T.ok(v.schwer == "feld" or v.schwer == "tiere" or v.schwer == "beide", v.id .. " schwer")
    T.ok(type(v.wer) == "string" and type(v.tags) == "table" and type(v.faecher) == "table", v.id .. " Felder")
    T.ok(v.faecher.beide ~= nil and v.faecher.tiere ~= nil, v.id .. " Faecher")
    T.ok(v.gespann == true and (v.zustand == "gebraucht" or v.zustand == "neu"), v.id .. " Zustand")
    for _, f in ipairs({ "feld", "tiere", "beide" }) do
        for _, n in ipairs(v.faecher[f] or {}) do
            T.ok(({ soil = 1, care = 1, harvest = 1, grass = 1, yard = 1, transport = 1, tractor = 1, forest = 1 })[n] ~= nil,
                v.id .. " Fach " .. n)
        end
    end
    local summe, ids = 0, {}
    for nr, e in ipairs(v.etappen) do
        local wo = v.id .. " Etappe " .. nr
        T.ok(not ids[e.id], wo .. " id einmal"); ids[e.id] = true
        summe = summe + e.rechnung
        T.ok(e.regel == "eine" or e.regel == "beide" or e.regel == "anzahl", wo .. " Regel")
        T.ok(type(e.warten) == "number" and e.warten >= 0 and e.warten <= 2, wo .. " warten")
        T.ok(e.freude == nil or e.freude == "waschen" or e.freude == "rabatt", wo .. " freude")
        if e.regel == "anzahl" then
            T.ok(e.n == 4 and #e.aus >= 8, wo .. " 4 aus mindestens 8")
            local fest, da = 0, {}
            for _, kid in ipairs(e.aus) do
                T.ok(JP.ZEILEN[kid] ~= nil, wo .. " Zeile " .. kid)
                T.ok(not da[kid], wo .. " doppelt " .. kid); da[kid] = true
                if JP.ZEILEN[kid] and JP.ZEILEN[kid].seite == "tiere" then fest = fest + 1 end
            end
            T.ok(fest >= 2 and fest < #e.aus, wo .. " beide Seiten")
        else
            for _, seite in ipairs({ "feld", "tiere" }) do
                local liste = e[seite]
                T.ok(#liste >= 2, wo .. " " .. seite .. " mindestens zwei Zeilen")
                local not_ = false
                for _, kid in ipairs(liste) do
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
    if v.art == "geschenk" then T.near(summe, 1, v.id .. " Rechnungen ergeben eins") else T.near(summe, 0, v.id .. " ohne Rechnung") end
end

-- feste Punkte der Vorgabe
local function von(id) for _, v in ipairs(JP.VORHABEN) do if v.id == id then return v end end end
T.eq(#von("scheune").etappen, 5, "Scheune fuenf Etappen")
T.eq(von("scheune").etappen[2].freude, "rabatt", "Rabatt nach Etappe 2")
T.eq(von("scheune").etappen[4].freude, "waschen", "Waschen nach Etappe 4")
T.eq(#von("herdbuch").etappen, 5, "Herdbuch")
T.eq(#von("sturm").etappen, 5, "Sturm")
T.eq(#von("regal").etappen, 5, "Regal")
T.eq(#von("hochwasser").etappen, 4, "Hochwasser")
T.eq(#von("lehrjahr").etappen, 4, "Lehrjahr")
T.eq(#von("nachbar").etappen, 4, "Nachbar")
T.eq(von("nachbar").art, "kauf", "Nachbar ist ein Kauf")
T.near(von("nachbar").nachlass, 0.15, "Nachlass")
for nr, e in ipairs(von("nachbar").etappen) do T.ok(e.ab ~= nil and e.bis ~= nil, "Nachbar ab/bis " .. nr) end
T.eq(#von("fest").etappen, 1, "Einweihung eine Etappe")
T.eq(von("fest").etappen[1].regel, "beide", "beide Wege")
T.eq(von("fest").zustand, "neu", "neue Maschine")
-- nur Nachzucht und Leistung haengen an der Jahreszeit
for nr, e in ipairs(von("herdbuch").etappen) do T.eq(e.ab ~= nil, e.id == "nachzucht" or e.id == "leistung", "Herdbuch ab " .. nr) end

-- keine Zeile ohne Verwendung
local benutzt = {}
for _, v in ipairs(JP.VORHABEN) do
    for _, e in ipairs(v.etappen) do
        for _, l in ipairs({ e.feld or {}, e.tiere or {}, e.aus or {} }) do for _, k in ipairs(l) do benutzt[k] = true end end
    end
end
local zaun = { JT_zaun = true, JT_lj_zaun = true }     -- nur noch der Titel, fuer laufende Aufgaben
for kid in pairs(JP.ZEILEN) do T.ok(benutzt[kid] ~= zaun[kid] and (benutzt[kid] or zaun[kid]), "Zeile " .. kid .. " wird benutzt") end

-- Zaun: keine Liste vergibt ihn mehr, und die Zeile liefert nichts
for _, v in ipairs(JP.VORHABEN) do
    for _, e in ipairs(v.etappen) do
        for _, l in ipairs({ e.feld or {}, e.tiere or {}, e.aus or {} }) do
            local da = {}
            for _, kid in ipairs(l) do
                T.ok(kid ~= "JT_zaun" and kid ~= "JT_lj_zaun", v.id .. ": keine Zaunaufgabe")
                T.ok(not da[kid], v.id .. ": nichts doppelt " .. kid)
                da[kid] = true
            end
        end
    end
end
T.eq(JP.ZEILEN.JT_zaun.teile({ zaun = true, staelle = {} }, { min = 60 }), nil, "wird nicht mehr vergeben")
