-- Mehr Aufgaben je Etappe (echte Listen), Reihenfolge, und "Andere Aufgabe" in jeder Etappe aller Vorhaben
reloadMod{ dedicated = true }
local echteV, echteZ = HW.jahr.VORHABEN, HW.jahr.ZEILEN

-- ------------------------------------------------------------------ die Listen
local zeilenZahl = {}
for _, d in ipairs(echteV) do
    local name = d.id .. (d.kapitel or 1)
    local klein, gross = 99, 0
    for nr, et in ipairs(d.etappen) do
        if et.regel ~= "anzahl" then
            for _, seite in ipairs({ "feld", "tiere" }) do
                local da = {}
                for _, kid in ipairs(et[seite] or {}) do
                    T.ok(echteZ[kid] ~= nil, name .. " " .. nr .. ": Zeile gibt es " .. kid)
                    T.ok(not da[kid], name .. " " .. nr .. ": keine doppelt " .. kid)
                    da[kid] = true
                end
                local n = #(et[seite] or {})
                klein, gross = math.min(klein, n), math.max(gross, n)
                local soll = (name == "scheune1" or name == "herdbuch1") and 5 or 4
                T.ok(n >= soll or (d.id == "fest" and n >= 3), name .. " " .. nr .. " " .. seite .. ": Auswahl " .. n)
                T.ok(n <= 9, name .. " " .. nr .. " " .. seite .. ": nicht zu lang " .. n)
                T.ok(et.eigen ~= nil and et.eigen[seite][et[seite][1]], name .. " " .. nr .. ": die erste ist die zur Geschichte")
            end
        end
    end
    zeilenZahl[#zeilenZahl + 1] = name .. "=" .. (gross > 0 and klein .. ".." .. gross or "anzahl")
end
print("  Aufgaben je Seite und Etappe: " .. table.concat(zeilenZahl, " "))

-- ------------------------------------------------------------------ echte Listen, Attrappen-Zeilen
local function echt()
    local JP = HW.jahr
    JP.VORHABEN = echteV
    local z = {}
    local i = 0
    for kid, orig in pairs(echteZ) do
        i = i + 1
        z[kid] = { seite = orig.seite, notnagel = orig.notnagel, spaeter = orig.spaeter, teile = function(_, c)
            return { { art = "liefer", ware = "WHEAT", ziel = c.min * 10, station = 1, sname = kid, x = 10, z = 20 } }
        end }
    end
    JP.ZEILEN = z
end
local JP = JStub.setup({ vorStart = echt })
local J = JStub

local function platz(d, kapitel)
    local st = JP.hof(1)
    st.angebot, st.fest = nil, nil
    st.reihe = { id = d.id, kapitel = kapitel or d.kapitel or 1, nr = 1, seit = HW.month(), zustand = "wahl",
        n = 240000, e = 48000, n0 = 240000, e0 = 48000, g = 1, groesse = "mittel", etappe = 0, bezahlt = 0,
        geschafft = 0, freuden = 0, merk = { waren = {}, baeume = {}, getan = {} }, maschinen = { J.maschine(1, "feld") },
        wahl = 1, wer = {} }
    return st.reihe
end
local function kids(v)
    local out = {}
    for i, w in ipairs(v.wege) do out[i] = w.kid end
    return out
end

local getauscht = 0
for _, d in ipairs(echteV) do
    local name = d.id .. (d.kapitel or 1)
    local v = platz(d)
    local davor = {}
    for nr, et in ipairs(d.etappen) do
        v.zustand = "wahl"
        T.ok(JP.startEtappe(1, "reihe", nr), name .. " " .. nr .. ": Etappe")
        v = JP.hof(1).reihe
        if et.regel == "anzahl" then
            for i = 1, #v.wege do T.ok(not JP.tauschbar(v, d, i), name .. ": bei 'anzahl' kein Tausch") end
        elseif v.zustand == "etappe" then
            T.eq(#v.wege, 2, name .. " " .. nr .. ": zwei Aufgaben")
            for i = 1, #v.wege do
                local seite = v.wege[i].seite
                T.ok(not davor[v.wege[i].kid], name .. " " .. nr .. ": nicht zweimal hintereinander " .. v.wege[i].kid)
                local start = v.wege[i].kid
                local gesehen, zahl = { [start] = true }, 1
                for _ = 1, #et[seite] do
                    local vorher = v.wege[i].kid
                    local ok, text = JP.tauschen(1, "reihe", i, vorher)
                    if not T.ok(ok, name .. " " .. nr .. " " .. seite .. ": tauschen " .. tostring(text)) then break end
                    getauscht = getauscht + 1
                    local w = v.wege[i]
                    T.ok(w.kid ~= vorher and w.z.kid == w.kid and w.seite == seite, "neue Aufgabe " .. w.kid)
                    T.eq(w.z.teile[1].sname, w.kid, "Ziel passt zur Aufgabe")
                    T.eq(J.gestartet[#J.gestartet].z, w.z, "beim Brett angemeldet")
                    T.eq(JP.eigenText(et, seite, w), nil, "ohne den Satz der ersten Aufgabe")
                    if not gesehen[w.kid] then gesehen[w.kid], zahl = true, zahl + 1 end
                    if w.kid == start then break end
                end
                -- reihum kommt alles, was zur Jahreszeit passt
                local soll = 0
                for _, kid in ipairs(et[seite]) do
                    if JP.zurZeit(kid) or kid == start then soll = soll + 1 end
                end
                T.eq(zahl, soll, name .. " " .. nr .. " " .. seite .. ": reihum alle")
                T.eq(JP.tauschen(1, "reihe", i, "JF_gibtsnicht"), false, "andere gesehen")
                -- angefangen: kein Tausch mehr
                local teil = v.wege[i].z.teile[1]
                teil.stand = 1
                local ok, text = JP.tauschen(1, "reihe", i, v.wege[i].kid)
                T.ok(ok == false and text == "!hw_jp_ui_tausch_zu_spaet", "angefangen bleibt")
                T.ok(not JP.tauschbar(v, d, i), "und ohne Knopf")
                teil.stand = 0
            end
            davor = {}
            for _, kid in ipairs(kids(v)) do davor[kid] = true end
        end
    end
end
T.ok(getauscht > 300, "viele Tausche: " .. getauscht)

-- ueber die Aktion, mit Recht und Sicht
do
    local d = echteV[1]
    local v = platz(d)
    JP.startEtappe(1, "reihe", 1)
    local s = JP.sicht(1).reihe
    T.ok(s.wege[1].tausch and s.wege[2].tausch, "Knopf in der Sicht")
    T.eq(JP.aktion(2, "gTausch", { "reihe", 1, v.wege[1].kid }), false, "fremder Hof nicht")
    local alt = v.wege[1].kid
    T.eq(JP.aktion(1, "gTausch", { "reihe", 1, alt }), true, "getauscht")
    T.ok(v.wege[1].kid ~= alt, "andere")
    T.eq(JP.aktion(1, "gTausch", { "reihe", 1, alt }), false, "veralteter Druck des zweiten Spielers")
    T.eq(JP.aktion(1, "gTausch", { "reihe", 7, "" }), false, "gibt es nicht")
    local neu = v.wege[1].kid
    Stub.save()
    JP = JStub.setup({ keepFiles = true, vorStart = echt })
    J = JStub
    v = JP.hof(1).reihe
    T.ok(v.wege[1].kid == neu and v.wege[1].getauscht, "nach dem Laden")
end

-- ------------------------------------------------------------------ Reihenfolge
do
    local liste = { "JF_rep", "JF_wald", "JF_holzofen", "JF_ernte", "JF_setzlinge" }
    local vorn = {}
    local n = 6000
    for nr = 1, n do
        local r = JP.reihenfolge(liste, "feld", 1, { id = "x", kapitel = 1, nr = nr, etappe = 1 })
        T.eq(#r, #liste, "alle")
        vorn[r[1]] = (vorn[r[1]] or 0) + 1
    end
    local erste, sonst = vorn.JF_rep / n, (n - vorn.JF_rep) / n / 4
    T.ok(erste / sonst > 1.7 and erste / sonst < 2.3, "die zur Geschichte doppelt so oft: " .. erste / sonst)
    local v = { id = "x", kapitel = 1, nr = 5, etappe = 2 }
    T.eq(table.concat(JP.reihenfolge(liste, "feld", 1, v), " "), table.concat(JP.reihenfolge(liste, "feld", 1, v), " "), "fest gewuerfelt")
end
do
    local zaehl = { [true] = 0, [false] = 0 }
    for _ = 1, 24 do
        local monat = HW.monthOfYear(HW.month())
        local passt = JP.zurZeit("JF_saat")
        T.eq(passt, monat == 3 or monat == 4 or monat == 5 or monat == 9 or monat == 10, "Saat nur zur Zeit, Monat " .. monat)
        local r = JP.reihenfolge({ "JF_saat", "JF_rep" }, "feld", 1, { id = "x", kapitel = 1, nr = 1, etappe = 1 })
        if not passt then T.eq(r[2], "JF_saat", "sonst zuletzt") end
        zaehl[passt] = zaehl[passt] + 1
        JStub.monat(1)
    end
    T.ok(zaehl[true] > 0 and zaehl[false] > 0, "beides gesehen")
end

-- ------------------------------------------------------------------ Groesse macht die Aufgaben groesser und kleiner
do
    local ziele = {}
    for _, f in ipairs({ 0.6, 1, 1.6 }) do
        local d = echteV[1]
        local v = platz(d)
        v.n = 240000 * f
        JP.startEtappe(1, "reihe", 1)
        ziele[f] = v.wege[1].z.teile[1].ziel
    end
    T.ok(math.abs(ziele[0.6] / ziele[1] - 0.6) < 0.05 and math.abs(ziele[1.6] / ziele[1] - 1.6) < 0.05,
        "Umfang " .. ziele[0.6] .. " / " .. ziele[1] .. " / " .. ziele[1.6])
end
