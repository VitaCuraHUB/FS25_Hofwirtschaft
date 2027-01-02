-- Maschinenwahl mit Groesse, Art und Seiten, und "Andere Aufgabe"
local J, JP

-- Attrappe des Katalogs: drei Arten, je 14 Maschinen (5 Seiten); ueber 500000 gibt es nichts
local function katalog(_, w)
    J.kwunsch = w
    local arten = { "schlepper", "boden", "ernte" }
    if w.n > 500000 then return { arten = {}, seiten = 0, liste = {} } end
    local art = w.art
    if art ~= "boden" and art ~= "ernte" and art ~= "schlepper" then art = "schlepper" end
    local seite = ((w.seite or 1) - 1) % 5 + 1
    local liste = {}
    for i = (seite - 1) * 3 + 1, math.min(14, seite * 3) do
        liste[#liste + 1] = { seite = "feld", files = { art .. "_" .. math.floor(w.n) .. "_" .. i .. ".xml" },
            name = art .. " " .. i, neu = w.n, wert = math.floor(w.n * 0.6), age = 30, hours = 300, damage = 0.1, wear = 0.1 }
    end
    return { arten = arten, art = art, seite = seite, seiten = 5, liste = liste }
end

local function neu(o)
    o = o or {}
    o.vorStart = function()
        if not o.alteAk then g_currentMission.hofMaschine.katalog = katalog end
        -- ohne den Rabatt der Attrappe, sonst sind die Rechnungen absichtlich kleiner als der Anteil
        HW.jahr.VORHABEN[1].etappen[2].freude = nil
    end
    JP = JStub.setup(o)
    J = JStub
    g_farmManager:getFarmById(1).money = g_farmManager:getFarmById(1).money
    return JP
end
local function annehmen(id)
    local key = J.karte("angebot:").key
    T.ok(J.knopf(key, "ja"), "angenommen " .. (id or ""))
    return JP.hof(1).reihe
end
local function auswahl(groesse, art, seite) return JP.aktion(1, "gAuswahl", { "reihe", groesse, art, seite }) end
local function dateien(v)
    local out = {}
    for i, m in ipairs(v.maschinen) do out[i] = m.files[1] end
    return table.concat(out, " ")
end
local function summe(d, e)
    local s = 0
    for _, b in ipairs(JP.rechnungen(d, e)) do s = s + b end
    return s
end

reloadMod{ dedicated = true }
neu()
local v = annehmen()
local d = JP.defVon(v)
T.eq(v.groesse, "mittel", "erst Mittel")
T.eq(v.art, "schlepper", "eine Art ist vorgewaehlt")
T.eq(v.seiten, 5, "fuenf Seiten")
T.eq(#v.maschinen, 3, "drei gezeigt")
T.eq(#v.arten, 3, "Arten")
local n0, e0 = v.n, v.e
T.ok(J.karte("angebot:") == nil, "kein zweites Angebot")

-- jede Groesse mit jeder Art, vor und zurueck
for _, groesse in ipairs({ "klein", "gross", "mittel" }) do
    T.eq(auswahl(groesse, "", 1), true, "Groesse " .. groesse)
    v = JP.hof(1).reihe
    local f = JP.GROESSEN[groesse]
    T.ok(v.n >= 90000 and v.n <= math.max(n0, JP.WERTE.nMaxSpaet), groesse .. " Rahmen " .. v.n)
    if groesse == "klein" then T.ok(v.n < n0 and v.e < e0, "klein ist billiger")
    elseif groesse == "gross" then T.ok(v.n > n0 and v.e > e0, "gross ist teurer")
    else T.ok(v.n == n0 and v.e == e0, "Mittel wie am Anfang") end
    T.ok(math.abs(v.e / v.n - e0 / n0) < 0.003, groesse .. ": Verhaeltnis bleibt")
    T.eq(summe(d, v.e), v.e, groesse .. ": Rechnungen ergeben den Anteil")
    T.eq(J.kwunsch.n, v.n, "der Katalog sucht im neuen Rahmen")
    T.ok(math.abs(JP.umfang(v) - v.n / n0) < 0.0001, "Umfang")
    print("  " .. groesse .. " (" .. f .. "): Neupreis " .. v.n .. ", Anteil " .. v.e)
    for _, art in ipairs(v.arten) do
        T.eq(auswahl("", art, 1), true, "Art " .. art)
        v = JP.hof(1).reihe
        local erste = dateien(v)
        T.ok(v.art == art and v.seite == 1 and v.groesse == groesse, "Art und Groesse bleiben")
        for s = 2, 5 do
            T.eq(auswahl("", "", s), true, "Seite " .. s)
            T.eq(JP.hof(1).reihe.seite, s, "Seite steht")
        end
        T.eq(#JP.hof(1).reihe.maschinen, 2, "letzte Seite hat den Rest")
        T.eq(auswahl("", "", 6), true, "nach der letzten die erste")
        T.eq(dateien(JP.hof(1).reihe), erste, "zurueckgeblaettert dieselben")
        T.eq(auswahl("", "", 0), true, "vor der ersten die letzte")
        T.eq(JP.hof(1).reihe.seite, 5, "letzte")
    end
end
T.eq(auswahl("riesig", "", 1), false, "unbekannte Groesse")
T.eq(JP.aktion(2, "gAuswahl", { "reihe", "klein", "", 1 }), false, "fremder Hof darf nicht")
T.eq(JP.aktion(1, "gAuswahl", { "quatsch", "klein", "", 1 }), false, "unbekannter Platz")

-- zu gross: nichts Passendes, alles bleibt, mit Meldung
do
    local alt = dateien(JP.hof(1).reihe)
    local hm = g_currentMission.hofMaschine
    hm.katalog = function() return { arten = {}, seiten = 0, liste = {} } end
    local ok, text = JP.auswaehlen(1, "reihe", "gross", "", 1)
    T.ok(ok == false and text == "!hw_jp_ui_keine_groesse", "Meldung")
    T.eq(dateien(JP.hof(1).reihe), alt, "bleibt stehen")
    T.eq(JP.hof(1).reihe.groesse, "mittel", "Groesse bleibt")
    hm.katalog = katalog
end

-- ------------------------------------------------------------------ zwei Spieler: einer blaettert, einer nimmt
T.eq(auswahl("", "schlepper", 1), true, "von vorn")
local function kenn(i) local v = JP.hof(1).reihe return JP.wahlKennung(v, v.maschinen[i]) end
local gesehen = kenn(2)
T.eq(auswahl("", "", 2), true, "der andere blaettert")
T.eq(JP.aktion(1, "gWaehlen", { "reihe", 2, gesehen }), false, "die gesehene steht nicht mehr da")
T.eq(JP.hof(1).reihe.zustand, "wahl", "nichts genommen")
local ok, text = JP.waehlen(1, "reihe", 2, gesehen)
T.ok(ok == false and text == "!hw_jp_ui_andere_seite", "mit verstaendlicher Meldung")
-- gleiche Zugmaschine, aber als Gespann oder in anderer Groesse: nicht dieselbe Wahl
do
    local v = JP.hof(1).reihe
    local allein = { files = { "a.xml" } }
    T.ok(JP.wahlKennung(v, allein) ~= JP.wahlKennung(v, { files = { "a.xml", "b.xml" } }), "Gespann ist etwas anderes")
    local alt, k = v.groesse, JP.wahlKennung(v, allein)
    v.groesse = "gross"
    T.ok(JP.wahlKennung(v, allein) ~= k, "andere Groesse, anderer Anteil")
    v.groesse = alt
    T.eq(JP.wahlKennung(v, allein), k, "gleich bleibt gleich")
end
local wahlKnopf
for _, k in ipairs(JP.karten(1)) do
    if k.key == "wahl:reihe:2" then wahlKnopf = k.buttons[1].id end
end
T.ok(wahlKnopf ~= nil and string.match(wahlKnopf, "^wahl%-%d+$") ~= nil, "Buchkarte traegt die Kennung")
T.eq(auswahl("", "", 3), true, "wieder geblaettert")
T.eq(J.knopf("wahl:reihe:2", wahlKnopf), false, "alte Karte gilt nicht")
T.eq(auswahl("", "", 2), true, "zurueck")

-- ------------------------------------------------------------------ Speichern und Laden mitten in der Auswahl
T.eq(auswahl("gross", "boden", 4), true, "gross, Boden, Seite 4")
local vor = JP.hof(1).reihe
local vd, vn, ve = dateien(vor), vor.n, vor.e
Stub.save()
neu({ keepFiles = true })
v = JP.hof(1).reihe
T.ok(v.zustand == "wahl" and v.groesse == "gross" and v.art == "boden" and v.seite == 4 and v.seiten == 5, "Stand geladen")
T.ok(dateien(v) == vd and v.n == vn and v.e == ve, "Maschinen und Zahlen geladen")
T.eq(#v.arten, 3, "Arten geladen")
T.eq(auswahl("mittel", "", 1), true, "nach dem Laden weiter umschaltbar")
T.ok(JP.hof(1).reihe.n == n0 and JP.hof(1).reihe.e == e0, "Mittel wieder genau wie vorher")
T.eq(auswahl("klein", "ernte", 2), true, "klein, Ernte")
local nehmen = JP.hof(1).reihe.maschinen[1].files[1]
T.eq(JP.aktion(1, "gWaehlen", { "reihe", 1, kenn(1) }), true, "genommen")
v = JP.hof(1).reihe
T.ok(v.zustand == "etappe" and v.groesse == "klein" and v.maschinen[v.wahl].files[1] == nehmen, "diese")
T.eq(auswahl("gross", "", 1), false, "danach steht die Groesse fest")
Stub.save()
neu({ keepFiles = true })
v = JP.hof(1).reihe
T.ok(v.zustand == "etappe" and v.groesse == "klein" and v.maschinen[v.wahl].files[1] == nehmen, "nach dem Laden gewaehlt")

-- ------------------------------------------------------------------ Rechnungen und Abbruch in jeder Groesse
for _, groesse in ipairs({ "klein", "mittel", "gross" }) do
    neu()
    annehmen(groesse)
    T.eq(auswahl(groesse, "", 1), true, groesse)
    local anteil = JP.hof(1).reihe.e
    local geld = J.geld()
    T.eq(JP.aktion(1, "gWaehlen", { "reihe", 1, kenn(1) }), true, "gewaehlt")
    local bezahlt = 0
    for _ = 1, 12 do
        v = JP.hof(1).reihe
        if v == nil or v.zustand == "uebergabe" then break end
        if v.zustand == "etappe" then
            if not v.rechnung.ok then
                bezahlt = bezahlt + v.rechnung.betrag
                T.ok(J.knopf("etappe:reihe", "zahlen"), "bezahlt")
            end
            J.liefereAlles(1)
        end
        J.monat(1)
    end
    T.eq(JP.hof(1).reihe.zustand, "uebergabe", groesse .. ": fertig")
    T.eq(bezahlt, anteil, groesse .. ": Rechnungen genau der Anteil")
    T.eq(geld - J.geld(), anteil, groesse .. ": vom Konto genau der Anteil")
    local zurueck = math.floor(anteil * JP.WERTE.zurueck + 0.5)
    T.eq(JP.aktion(1, "fBeenden", { "reihe" }), true, "doch nicht")
    T.eq(geld - J.geld(), anteil - zurueck, groesse .. ": Rueckgabe")
end

-- ------------------------------------------------------------------ alter Spielstand: drei ohne Groesse und Art
neu({ alteAk = true })
v = annehmen("alt")
T.ok(v.arten == nil and v.art == nil and #v.maschinen == 2, "aeltere Auftragsketten: wie frueher")
T.eq(auswahl("klein", "", 1), false, "kein Umschalten")
T.ok(JP.sicht(1).reihe.marten == nil, "keine Umschalter in der Sicht")
local b = JP.fenster.bild(JP.sicht(1), { art = "wahl", slot = "reihe" }, { darf = true, konto = 0 })
T.ok(not b.an.unten and not b.an.g1 and not b.an.a1 and b.an.fZuKnopf and b.an.k2_1, "Fenster wie frueher")
v.n0, v.e0, v.groesse = nil, nil, nil
v.maschinen[3] = J.maschine(3, "beide")
local drei = dateien(v)
Stub.save()
neu({ keepFiles = true })
JStub.takt()
v = JP.hof(1).reihe
T.eq(v.zustand, "wahl", "alter Stand in der Wahl")
T.eq(dateien(v), drei, "dieselben drei")
T.ok(v.arten ~= nil and v.seiten == nil, "die Arten sind dazugekommen")
T.eq(JP.umfang(v), 1, "Aufgaben wie frueher")
b = JP.fenster.bild(JP.sicht(1), { art = "wahl", slot = "reihe" }, { darf = true, konto = 0 })
T.ok(b.an.unten and b.an.wWeiterKnopf and not b.an.wZurueckKnopf and b.an.g1 and b.an.a1, "Umschalter da")
T.eq(auswahl("", "", 1), true, "Andere zeigen")
v = JP.hof(1).reihe
T.ok(v.seite == 1 and v.seiten == 5 and v.groesse == "mittel" and v.n0 == v.n, "ab jetzt mit Seiten")

-- ------------------------------------------------------------------ Fenster mit Katalog
neu()
annehmen("fenster")
local C = JP.fenster
b = C.bild(JP.sicht(1), { art = "wahl", slot = "reihe" }, { darf = true, konto = 0 })
T.ok(b.an.unten and b.an.g2Wahl and b.an.a1Wahl and b.an.g1Knopf and b.an.a3Knopf and not b.an.a4, "Felder")
T.ok(not b.an.fZuKnopf and b.an.wZuKnopf, "Schliessen unten")
T.eq(b.text.wSeite, "Seite 1 von 5", "Seitenzahl")
T.eq(b.text.a1TextWahl, "Schlepper", "Art")
T.ok(string.find(b.text.gInfo, "Rechnungen", 1, true) ~= nil, "Zahlen: " .. tostring(b.text.gInfo))
b = C.bild(JP.sicht(1), { art = "wahl", slot = "reihe" }, { darf = false, konto = 0 })
T.ok(not b.an.g1Knopf and not b.an.a2Knopf and not b.an.wWeiterKnopf and b.an.wZuKnopf, "ohne Recht nur ansehen")
-- Maschinen aus Mods: uebers Netz geht nicht der Ordner des Servers, und der Spieler-PC findet die Datei bei sich
do
    local r = JP.hof(1).reihe
    local alt = r.maschinen[1].files
    r.maschinen[1].files = { "C:/server/Profil/mods/FS25_X/x.xml", "C:/server/Profil/mods/FS25_Y/y.xml" }
    local text = JP.encode(1)
    T.ok(not string.find(text, "C:/server", 1, true) and string.find(text, "$moddir$FS25_X/x.xml", 1, true) ~= nil, "kein Serverpfad im Paket")
    T.eq(JP.sicht(1).reihe.kandidaten[1].datei, "C:/server/Profil/mods/FS25_X/x.xml", "auf dem Server bleibt der eigene Name")
    local istServer, hin = HW.isServer, NetworkUtil.convertFromNetworkFilename
    HW.isServer = function() return false end
    NetworkUtil.convertFromNetworkFilename = function(f) return (string.gsub(f, "^%$moddir%$", "D:/spieler/mods/")) end
    T.ok(JP.apply(1, text), "angekommen")
    local k = JP.client[1].reihe.kandidaten[1]
    T.ok(k.datei == "D:/spieler/mods/FS25_X/x.xml" and k.datei2 == "D:/spieler/mods/FS25_Y/y.xml", "auf dem Spieler-PC der eigene Ordner: " .. tostring(k.datei))
    HW.isServer, NetworkUtil.convertFromNetworkFilename = istServer, hin
    JP.client[1] = nil
    r.maschinen[1].files = alt
end
local wieder = HW.codec.decode(JP.encode(1))
T.ok(wieder.reihe.marten[3] == "ernte" and wieder.reihe.mseiten == 5 and wieder.reihe.groesse == "mittel", "uebers Netz")
T.ok(#JP.encode(1) < 4000, "Paket klein: " .. #JP.encode(1))

-- Bedienung ueber die Knoepfe des Fensters
C.ui = { art = "wahl", slot = "reihe", aktiv = 1 }
C.blaettern(1)
T.eq(JP.hof(1).reihe.seite, 2, "weiter")
C.blaettern(-1)
T.eq(JP.hof(1).reihe.seite, 1, "zurueck")
C.groesse(3)
T.eq(JP.hof(1).reihe.groesse, "gross", "Feld Gross")
C.maschinenArt(2)
T.eq(JP.hof(1).reihe.art, "boden", "Feld Boden")
C.nimm(1)
T.eq(C.ui.scharf, 1, "erst scharf")
C.blaettern(1)
T.eq(C.ui.scharf, nil, "Blaettern nimmt die Nachfrage weg")
C.nimm(1)
auswahl("", "", 3)                       -- der andere blaettert
C.ui.scharfMs = 1000
C.nimm(1)
T.eq(JP.hof(1).reihe.zustand, "wahl", "neue Seite: noch nicht genommen")
C.ui.scharfMs = 1000
C.nimm(1)
T.eq(JP.hof(1).reihe.zustand, "etappe", "zweiter Druck")
C.ui = nil

-- Buchkarte: der Satz zu Art und Groesse
neu()
local function hatSatz()
    for _, l in ipairs(J.karte("angebot:").lines) do
        if l == "!hw_jk_frei_waehlen" then return true end
    end
    return false
end
T.ok(hatSatz(), "Satz auf der Angebotskarte")
neu({ alteAk = true })
T.ok(not hatSatz(), "nicht bei alter Auftragsketten")
