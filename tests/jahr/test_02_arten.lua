-- kauf, fest, anzahl, Monatspruefungen, Jahreszeit
reloadMod{ dedicated = true }
local JP = JStub.setup()
local J = JStub
local st = JP.hof(1)

local function biete(id)
    st.angebot = { paar = { id .. ":1" }, seit = HW.month() }
    st.reihe = nil
end

-- ------------------------------------------------------------------ kauf
J.monat(6)
biete("nachbar")
T.ok(J.knopf("angebot:nachbar:1", "ja"), "angenommen")
T.ok(J.knopf("wahl:reihe:1", "wahl"), "gewaehlt")
local v = st.reihe
T.eq(HW.monthOfYear(HW.month()), 9, "September")
T.eq(v.zustand, "warten", "Etappe 1 erst im Fruehjahr")
T.eq(HW.monthOfYear(v.weiterAb), 3, "Maerz")
T.ok(string.find(table.concat(J.karte("warten:reihe").lines, "\n"), "!hw_jp_ui_weiter_im|" .. v.weiterAb, 1, true) ~= nil, "wartet auf den Maerz")
J.monat(6)
T.eq(v.zustand, "etappe", "Maerz: Etappe 1")
T.eq(v.rechnung.betrag, 0, "keine Rechnung")
T.eq(HW.monthOfYear(v.bisMonat), 5, "bis Mai")
J.liefereAlles(1)
T.eq(v.geschafft, 1, "geschafft")
T.eq(v.zustand, "warten", "Etappe 2 wartet auf September")
J.monat(6)
T.eq(v.etappe, 2, "Etappe 2")
J.monat(1)
T.eq(v.zustand, "etappe", "Oktober zaehlt noch")
J.monat(1)
T.eq(v.zustand, "uebergabe", "Oktober vorbei: weiter ohne Nachlass")
T.eq(v.geschafft, 1, "nur eine zaehlt")
local preis = JP.kaufPreis(JP.defVon(v), v, v.maschinen[1])
T.eq(preis, 85000, "Gebrauchtwert minus 15 Prozent")
g_farmManager:getFarmById(1).money = 1000
local ok, text = J.knopf("uebergabe:reihe", "abholen")
T.ok(not ok and text == "!hw_jp_ui_geld" and #J.geliefert == 0, "ohne Geld keine Lieferung")
g_farmManager:getFarmById(1).money = 200000
J.spaeter = true
T.ok(J.knopf("uebergabe:reihe", "abholen"), "bestellt")
T.eq(J.geld(), 115000, "bezahlt")
J.fertig(false)
T.eq(J.geld(), 200000, "Lieferung gescheitert: Geld zurueck")
T.eq(st.reihe.zustand, "uebergabe", "bleibt abholbar")
J.lieferErg, J.lieferGrund = false, "role"
ok, text = J.knopf("uebergabe:reihe", "abholen")
T.ok(not ok and text == "!hw_jp_ui_role" and J.geld() == 200000, "abgelehnt: kein Geld weg")
J.lieferErg, J.spaeter = true, false
T.ok(J.knopf("uebergabe:reihe", "abholen"), "abgeholt")
T.eq(J.geld(), 115000, "Kaufpreis")
T.eq(J.geliefert[#J.geliefert].o.deckel, 85000, "Verkaufsgrenze = Kaufpreis")
T.eq(#st.fertig, 1, "fertig")
T.eq(JP.kaufPreis({ nachlass = 0.4 }, { geschafft = 4 }, { wert = 100000 }), 25000, "mindestens 25 Prozent")

-- ------------------------------------------------------------------ fest: erst schaffen, dann waehlen
HW.brett.dorfFertig[1]("schiff")
T.eq(st.festWartet, nil, "nur der Speicher")
T.eq(#HW.brett.dorfFertig, 1, "nur einmal angemeldet")
HW.brett.dorfFertig[1]("speicher")
J.takt()
T.eq(st.fest.zustand, "angebot", "Einweihung angeboten")
local k = J.karte("fest:fest:1")
T.ok(k ~= nil, "Karte")
for _, zeile in ipairs(k.lines) do T.ok(not string.find(zeile, "ende", 1, true) and not string.find(zeile, "anteil", 1, true), "kein Wort von einer Maschine: " .. zeile) end
J.wunsch = nil
T.ok(J.knopf("fest:fest:1", "ja"), "angenommen")
local f = st.fest
T.eq(f.zustand, "etappe", "erst die Etappe")
T.eq(J.wunsch, nil, "noch nichts gesucht")
T.eq(f.n, 90000, "30 Prozent vom Umsatz")
T.eq(f.e, 0, "kein Eigenanteil")
J.liefereAlles(1)
T.eq(f.zustand, "wahl", "dann die Wahl")
T.eq(J.wunsch.zustand, "neu", "neu")
local vorher = J.geld()
T.ok(J.knopf("wahl:fest:1", "wahl"), "gewaehlt")
T.eq(f.zustand, "uebergabe", "Uebergabe")
T.ok(J.knopf("uebergabe:fest", "abholen"), "abgeholt")
T.eq(J.geld(), vorher, "kostenlos")
T.eq(st.fest, nil, "Platz frei")
T.eq(#st.fertig, 2, "zwei Maschinen")
HW.brett.dorfFertig[1]("speicher")
T.eq(st.festWartet, nil, "nur einmal je Hof")

-- ------------------------------------------------------------------ anzahl
biete("lehrjahr")
T.ok(J.knopf("angebot:lehrjahr:1", "ja"), "Lehrjahr")
T.ok(J.knopf("wahl:reihe:1", "wahl"), "gewaehlt")
v = st.reihe
T.eq(#v.wege, 3, "drei der vier Taetigkeiten haben eine Zeile")
T.ok(J.knopf("etappe:reihe", "zahlen"), "bezahlt")
local function einer()
    local z = HW.brett.fremd.jahr.liste(1)[1]
    z.teile[1].stand = z.teile[1].ziel
    z.fertig = true
    HW.brett.fremd.jahr.fertig(1, z)
end
einer()
T.eq(v.zustand, "etappe", "1 von 2")
T.eq(select(1, JP.regelStand(v, JP.defVon(v).etappen[1])), 1, "Stand")
einer()
T.ok(v.zustand == "uebergabe", "2 von 2 reichen")

-- ------------------------------------------------------------------ Monatspruefungen
st.reihe = nil
local d = JP.def("herdbuch", 1)
d.etappen[1].tiere = { "JF_trog" }
biete("herdbuch")
J.hb = { staelle = { { tiere = 10, gesund = 90, obj = { getTotalFood = function() return J.futter end } } }, verbrauchFutter = 1000 }
J.futter = 500
T.ok(J.knopf("angebot:herdbuch:1", "ja"), "Herdbuch")
T.ok(J.knopf("wahl:reihe:1", "wahl"), "gewaehlt")
v = st.reihe
local trog
for _, w in ipairs(v.wege) do if w.kid == "JF_trog" then trog = w end end
T.ok(trog ~= nil, "Trogweg")
J.monat(1)
T.eq(trog.z.teile[1].stand, 1, "ein guter Monat")
J.takt()
JP.monatHof(1)
T.eq(trog.z.teile[1].stand, 1, "derselbe Monat zaehlt nicht zweimal")
J.futter = 0
J.monat(1)
T.eq(trog.z.teile[1].stand, 1, "schlechter Monat zieht nichts ab")
J.futter = 500
J.monat(1)
T.ok(trog.ok, "2 von 2")

local function stimmt(pruef, merk) return JP.monatStimmt(1, { merk = merk or {} }, pruef, J.hb) end
J.hb.staelle[1].tiere = 4
T.ok(not stimmt("trog") and not stimmt("gesund"), "unter fuenf Tieren zaehlt nichts")
J.hb.staelle[1].tiere = 10
T.ok(stimmt("gesund"), "gesund")
J.hb.staelle[1].gesund = 79
T.ok(not stimmt("gesund"), "krank")
J.bauStehen = { [1] = true, [2] = true }
T.ok(stimmt("stehen", { baeume = { { 1, 0 }, { 2, 0 }, { 3, 0 } } }), "zwei von drei stehen")
T.ok(not stimmt("stehen", { baeume = { { 1, 0 }, { 3, 0 }, { 4, 0 } } }), "eins von drei")
J.vorratL = 999
T.ok(not stimmt("vorrat"), "zu wenig Vorrat")
J.vorratL = 1000
T.ok(stimmt("vorrat"), "ein Monat Vorrat")

-- gepflanzte Stellen werden gemerkt
local baum = { art = "pflanz", ziel = 3, stand = 1, orte = { { 5, 5 } } }
v = st.reihe
if v ~= nil and v.zustand == "etappe" then
    v.wege[#v.wege + 1] = { seite = "feld", kid = "JF_baum", ok = false, z = { id = "jp:test", teile = { baum } } }
    HW.brett.fremd.jahr.geaendert(1, v.wege[#v.wege].z)
    T.eq(#v.merk.baeume, 1, "Pflanzstelle gemerkt")
    HW.brett.fremd.jahr.geaendert(1, v.wege[#v.wege].z)
    T.eq(#v.merk.baeume, 1, "nicht doppelt")
end
