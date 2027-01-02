-- Uebergabe als Moment (rote Schleife, Namensfrage, Name beim Einsteigen) und das Jahrbuch im Januar.
reloadMod{ dedicated = true }

local knoten = {}
local function anzahlKnoten()
    local n = 0
    for _ in pairs(knoten) do n = n + 1 end
    return n
end

local JP = JStub.setup({ dedicated = false })
-- ------------------------------------------------------------------ Spielwelt am Spieler-PC
local geloescht, geladen, freigegeben = {}, 0, 0
local nr = 9000
local alterDelete = delete
delete = function(x)
    if type(x) == "number" and x >= 9000 then
        geloescht[x], knoten[x] = true, nil
    elseif alterDelete ~= nil then
        alterDelete(x)
    end
end
entityExists = function(n) return not geloescht[n] end
link = function(ziel, n) knoten[n] = { ziel = ziel } end
setTranslation = function(n, x, y, z) if knoten[n] then knoten[n].y, knoten[n].z = y, z end end
setScale = function() end
g_i3DManager = {
    loadSharedI3DFileAsync = function(_, pfad, _, _, cb, ziel, arg)
        geladen = geladen + 1
        nr = nr + 1
        T.ok(string.find(pfad, "modelle/schleife.i3d", 1, true) ~= nil, "Pfad der Schleife")
        cb(ziel, nr, 0, arg)
        return geladen
    end,
    releaseSharedI3DFile = function() freigegeben = freigegeben + 1 end,
}
local sitzt = nil
g_localPlayer = { getCurrentVehicle = function() return sitzt end }
local fragen, antwort = {}, nil
TextInputDialog = { show = function(cb, _, _, frage)
    fragen[#fragen + 1] = frage
    if antwort ~= nil then cb(antwort, true) else cb("", false) end
end }

local J = JStub
local U, B = JP.uebergabe, JP.jahrbuch
NetworkUtil.getObject = function(id)
    for _, v in ipairs(g_currentMission.vehicleSystem.vehicles) do
        if v.objectId == id and not v.deleted then return v end
    end
    return nil
end
g_currentMission.hofMaschine.liefern = function(farmId, m, o, fertig)
    for _, datei in ipairs(m.files) do
        local v = Stub.vehicle(farmId, datei, 100000)
        v.rootNode = 100 + v.objectId
        v.size = { width = 2.8, length = 5, height = 3 }
    end
    fertig(true)
    return true
end
local function laufen(ms)
    for _ = 1, math.floor(ms / 250) do Stub.update(260) end
end
local function fahrzeug(i) return g_currentMission.vehicleSystem.vehicles[i] end
local st = JP.hof(1)

local function uebergeben(id, datei)
    st.reihe = { id = id, kapitel = 1, nr = 1, zustand = "uebergabe", wahl = 1, bezahlt = 0,
        maschinen = { { seite = "feld", files = { datei }, name = "Marke " .. datei, neu = 100, wert = 100 } } }
    local ok = J.knopf("uebergabe:reihe", "abholen")
    T.eq(ok, true, "abgeholt " .. datei)
end

-- alter Spielstand: was schon da war, bekommt nichts
st.fertig[1] = { id = "scheune", kapitel = 1, monat = HW.month() - 1, name = "Alt", files = { "alt.xml" } }
st.festBis = nil
JP.sicht(1)
T.eq(st.fertig[1].schleife, nil, "alte Uebergabe ohne Schleife")
laufen(2000)
T.eq(anzahlKnoten(), 0, "keine Schleife")

-- neue Uebergabe
uebergeben("scheune", "m1.xml")
T.eq(st.fertig[2].schleife, true, "Schleife")
T.eq(#st.fertig[2].uids, 1, "Kennung gemerkt")
laufen(2000)
T.eq(anzahlKnoten(), 1, "eine Schleife geladen und angehaengt")
local _, k = next(knoten)
T.eq(k.ziel, fahrzeug(1).rootNode, "an der Maschine")
T.ok(k.y > 1 and k.z > 0, "vorn oben")

-- beim ersten Einsteigen kommt die Frage; abgebrochen bleibt die Schleife und es wird nicht dauernd gefragt
sitzt = fahrzeug(1)
laufen(1000)
T.eq(#fragen, 0, "erst ankommen lassen")
laufen(2000)
T.eq(#fragen, 1, "Namensfrage")
T.ok(string.find(fragen[1], "Marke m1.xml", 1, true) ~= nil and not string.find(fragen[1], "Missing", 1, true), fragen[1])
T.eq(st.fertig[2].taufe, nil, "noch ohne Namen")
sitzt = nil; laufen(1000); sitzt = fahrzeug(1); laufen(3000)
T.eq(#fragen, 1, "nur einmal je Sitzung")

-- taufen: Schleife ab
T.ok(JP.taufen(1, 2, "Berta"), "getauft")
T.eq(st.fertig[2].schleife, nil, "Schleife ab")
laufen(2000)
T.eq(anzahlKnoten(), 0, "Knoten abgeraeumt")
T.eq(freigegeben, 1, "Modell freigegeben")

-- danach beim Einsteigen nur der Name, und nicht bei jedem Mal
Stub.shown = {}
sitzt = nil; laufen(1000); sitzt = fahrzeug(1); laufen(2000)
local function nennungen()
    local n = 0
    for _, s in ipairs(Stub.shown) do
        if string.find(tostring(s.text), "Berta", 1, true) then n = n + 1 end
    end
    return n
end
T.eq(nennungen(), 1, "Name beim Einsteigen")
sitzt = nil; laufen(1000); sitzt = fahrzeug(1); laufen(2000)
T.eq(nennungen(), 1, "nicht sofort noch einmal")
sitzt = nil; laufen(70000); sitzt = fahrzeug(1); laufen(1000)
T.eq(nennungen(), 2, "spaeter wieder")

-- Anhaenger hinter dem Traktor: die Frage kommt auch dann, und die Antwort geht ueber die Aktion
uebergeben("herdbuch", "m2.xml")
local traktor = Stub.vehicle(1, "traktor.xml", 1)
traktor.childVehicles = { traktor, fahrzeug(2) }
fahrzeug(2).rootVehicle = traktor
antwort = "Paula"
sitzt = nil; laufen(2000); sitzt = traktor; laufen(3000)
T.eq(st.fertig[3].taufe, "Paula", "Name ueber die Frage")

-- verkauft: Schleife geht mit
uebergeben("scheune", "m3.xml")
laufen(2000)
T.eq(anzahlKnoten(), 1, "Schleife an der dritten")
fahrzeug(4):delete()
laufen(2000)
T.eq(anzahlKnoten(), 0, "weg mit dem Fahrzeug")

-- ------------------------------------------------------------------ Jahrbuch
local jahr = HW.yearOf(HW.month())
st.jahrbuch, st.jbJahr = nil, jahr
local function lesbar(t, wo)
    T.ok(not string.find(t, "hw_", 1, true) and not string.find(t, "%%s") and not string.find(t, "Missing", 1, true),
        wo .. ": " .. t)
end
B.geboren(1, "breedSheepCount", 7)
B.geboren(1, "breedCowCount", 1)
HW.brett.s = { farms = { [1] = { chronik = { { monat = HW.month() }, { monat = HW.month() } } } } }
HWBank = { farms = { [1] = { einnahmen = { [HW.month()] = 41000 } } } }
g_currentMission.hofLeben = { api = 1, hoerer = {}, stand = { katzen = function() return { { name = "Minka" }, { name = "Kalle" } } end } }
while HW.monthOfYear(HW.month()) ~= 1 do J.monat(1) end
laufen(12000)
T.eq(#(st.jahrbuch or {}), 1, "ein Brief im Januar")
local b = st.jahrbuch[1]
T.eq(b.jahr, jahr, "ueber das alte Jahr")
T.ok(#b.saetze >= 4 and #b.saetze <= 6, "vier bis sechs Saetze: " .. #b.saetze)
local alles = B.text(b)
lesbar(alles, "Brief")
T.ok(string.find(alles, "Berta", 1, true) == nil or string.find(alles, "Paula", 1, true) ~= nil, "Namen")
for _, wort in ipairs({ "2 Zettel", "Paula", "7 ", "Minka und Kalle" }) do
    T.ok(string.find(alles, wort, 1, true) ~= nil or #b.saetze == 6, "enthaelt " .. wort .. ": " .. alles)
end
-- ein Vorhaben mit Namen ist ein Satz, ein namenloses haengt seine Bemerkung hinten an
local einer = { fertig = { { id = "scheune", kapitel = 1, monat = jahr * 12 + 5, name = "Marke A", taufe = "Rosa" } } }
local t = B.text({ jahr = jahr, saetze = B.brief(1, einer, jahr) })
T.ok(string.find(t, "Rosa", 1, true) ~= nil, "Taufname: " .. t)
einer.fertig[1].taufe = nil
t = B.text({ jahr = jahr, saetze = B.brief(1, einer, jahr) })
T.ok(string.find(t, "Marke A", 1, true) ~= nil, "namenlos: " .. t)
T.eq(b.neu, true, "im ersten Monat fuer alle neu")
-- nur einmal je Jahr
J.monat(1)
laufen(6000)
T.eq(#st.jahrbuch, 1, "nicht doppelt")
-- der Brief geht nie von selbst auf (Post und Zeile unter "Heute"); "neu" bleibt bis zum naechsten Monat
T.eq(Stub.info, nil, "kein Fenster von selbst")
laufen(6000)
T.eq(b.neu, nil, "nach einem Monat nicht mehr neu")

-- nachlesen in Heute
local zeilen = JP.zeilen(1)
local maschinen, buch
for _, r in ipairs(zeilen) do
    if r.key == "hof:hwJahr:maschinen" then maschinen = r end
    if r.key == "hof:hwJahr:jahrbuch" then buch = r end
end
T.ok(maschinen ~= nil and maschinen.text == "Unsere Maschinen und Jahre", "Zeile heisst nach Jahren")
T.ok(buch ~= nil and #buch.blatt == #b.saetze, "Jahrbuch mit allen Saetzen")
for _, p in ipairs(buch.blatt) do lesbar(p[1] .. " " .. p[2], "Blatt") end
Stub.info = nil
buch.aktion.run()
T.ok(HW.net.windows ~= nil, "Lesen")
local karte = J.karte("maschinen")
T.eq(karte.title, "!hw_jp_fest_maschinen_jahre", "Karte")

-- Netz und Speichern
local text = JP.encode(1)
local sicht = HW.codec.decode(text)
T.ok(sicht.fest ~= nil and #sicht.fest.jahre == 1 and #sicht.fest.m >= 2, "Sicht mit Jahrbuch und Maschinen")
local kopie = HW.codec.decode(HW.codec.encode(JP.s))
T.eq(#kopie.farms[1].jahrbuch[1].saetze, #b.saetze, "Brief im Spielstand")

-- stilles Jahr: trotzdem vier Saetze
st.fertig, st.nachwuchs, st.reihe = {}, {}, nil
HW.brett.s, HWBank, g_currentMission.hofLeben = nil, nil, nil
local still = B.brief(1, st, jahr + 5)
T.eq(#still, 4, "vier Saetze auch ohne Ereignisse")
lesbar(B.text({ jahr = jahr + 5, saetze = still }), "stilles Jahr")

-- jede Satzart laesst sich uebersetzen
local arten = { "vorhaben", "vorhaben_taufe", "namenlos", "mehrere", "getauft", "zettel1", "zettel", "monat", "katze", "katzen", "laeuft" }
for _, a in ipairs({ "schaf", "ziege", "rind", "schwein", "huhn", "pferd", "tier" }) do
    arten[#arten + 1] = a
    arten[#arten + 1] = a .. "1"
end
for _, a in ipairs(arten) do
    local t = HW.menu.text("hw_jp_fest_jb_" .. a)
    T.ok(not string.find(t, "Missing", 1, true) and not string.find(t, "hw_", 1, true), "Text " .. a)
end
for i = 1, 3 do
    lesbar(HW.menu.text("hw_jp_fest_jb_auftakt_" .. i), "auftakt")
    lesbar(HW.menu.text("hw_jp_fest_jb_schluss_" .. i), "schluss")
end

-- Abbau raeumt alles weg
laufen(1000)
JP.abbau()
T.eq(anzahlKnoten(), 0, "keine Knoten nach dem Abbau")
delete = alterDelete
