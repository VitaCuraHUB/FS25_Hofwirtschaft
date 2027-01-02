-- Neue Etappenregel: jeder seinen Teil, "Mach du den Rest", eine Etappe je Monat, zweites Startangebot, Kontoprobe
reloadMod{ dedicated = true }
local J
local JP = JStub.setup()
J = JStub
local st = JP.hof(1)

-- den Weg einer Seite wie das Dorfbrett melden
local function liefere(seite)
    local v = JP.hof(1).reihe
    for _, w in ipairs(v.wege or {}) do
        if w.seite == seite and not w.ok then
            for _, t in ipairs(w.z.teile) do t.stand = t.ziel end
            w.z.fertig = true
            HW.brett.fremd.jahr.fertig(1, w.z)
        end
    end
end
local function weg(seite)
    for _, w in ipairs(JP.hof(1).reihe.wege or {}) do
        if w.seite == seite then return w end
    end
end
local function neu(id)
    local h = JP.hof(1)
    h.reihe, h.gesperrt, h.wartet = nil, {}, nil
    h.angebot = { paar = { (id or "scheune") .. ":1" }, seit = HW.month() }
    T.ok(J.knopf("angebot:" .. (id or "scheune") .. ":1", "ja"), "angenommen")
    T.ok(J.knopf("wahl:reihe:1", "wahl"), "gewaehlt")
    return h.reihe
end

-- ------------------------------------------------------------------ beide Teile
local v = neu()
T.eq(v.zwei, true, "neue Regel gemerkt")
T.eq(#v.wege, 2, "zwei Wege")
T.eq(select(2, JP.regelStand(v, JP.defVon(v).etappen[1])), 2, "beide noetig")
T.eq(v.wege[1].z.teile[1].ziel, math.floor(JP.SATZ.lieferJeMin * 25 * v.g / 10), "halbe Menge je Teil")
T.ok(J.knopf("etappe:reihe", "zahlen"), "bezahlt")
liefere("feld")
T.eq(v.zustand, "etappe", "ein Teil reicht nicht")
T.eq(v.wege ~= nil and #v.wege, 2, "der andere Weg bleibt")
T.eq(#HW.brett.fremd.jahr.liste(1), 1, "nur der offene Weg wird noch gemessen")
liefere("tiere")
T.eq(v.zustand, "warten", "beide fertig: geschafft")
T.eq(v.geschafft, 1, "gezaehlt")
T.eq(v.weiterAb, HW.month() + 1, "weiter am naechsten Monatswechsel")
J.takt()
T.eq(v.zustand, "warten", "nicht im selben Monat")
J.monat(1)
T.eq(v.etappe, 2, "Etappe 2 genau am naechsten Monatswechsel")
T.eq(v.rest, nil, "kein Rest")

-- ------------------------------------------------------------------ ein Teil, kein Knopf: nichts geht verloren
v = neu()
T.ok(J.knopf("etappe:reihe", "zahlen"), "bezahlt")
liefere("feld")
local t = weg("tiere").z.teile[1]
t.stand = math.floor(t.ziel / 2)
local stand = t.stand
J.monat(3)
T.eq(v.zustand, "etappe", "ohne Frist")
T.eq(v.etappe, 1, "Etappe 1")
T.ok(weg("tiere") ~= nil and not weg("tiere").ok, "der andere Weg ist noch da")
T.eq(weg("tiere").z.teile[1].stand, stand, "mit Zaehlerstand")
T.ok(weg("feld").ok, "der erste bleibt geschafft")

-- ------------------------------------------------------------------ Mach du den Rest
T.ok(JP.kannRest(v), "Knopf geht")
T.ok(JP.sichtExtra(1, v, "reihe").kannRest, "in der Sicht")
local geld = J.geld()
T.ok((JP.restAbgeben(1, "reihe")), "Rest abgegeben")
T.eq(J.geld(), geld, "kostet nichts")
T.eq(v.zustand, "warten", "geschafft")
T.eq(v.rest, HW.month(), "gemerkt")
T.eq(v.weiterAb, HW.month() + 2, "zwei Monatswechsel")
T.ok(not (JP.restAbgeben(1, "reihe")), "nicht zweimal")
J.monat(1)
T.eq(v.zustand, "warten", "nach einem Monat noch nicht")
J.monat(1)
T.eq(v.etappe, 2, "nach zwei Monaten weiter")
T.eq(#v.wege, 2, "kein Teil wandert mit")
for _, w in ipairs(v.wege) do T.eq(w.ok, nil, "frische Wege") end
T.eq(v.rest, nil, "Rest zurueckgesetzt")

-- ------------------------------------------------------------------ Rest nur mit bezahlter Rechnung und genau einem Teil
v = neu()
T.ok(not JP.kannRest(v) and not (JP.restAbgeben(1, "reihe")), "ohne Rechnung und ohne Teil nicht")
liefere("feld")
T.ok(not JP.kannRest(v) and not (JP.restAbgeben(1, "reihe")), "ohne Rechnung nicht")
liefere("tiere")
T.eq(v.zustand, "etappe", "ohne Rechnung nie weiter")
J.monat(3)
T.eq(v.zustand, "etappe", "auch nach drei Monaten nicht")
T.ok(J.knopf("etappe:reihe", "zahlen"), "bezahlt")
T.eq(v.zustand, "warten", "dann geschafft")
T.eq(v.geschafft, 1, "einmal")
T.ok(not (JP.restAbgeben(1, "reihe")), "nicht im Wartemonat")
v = neu()
T.ok(J.knopf("etappe:reihe", "zahlen"), "bezahlt")
T.ok(not (JP.restAbgeben(1, "reihe")), "ohne fertigen Teil nicht")

-- ------------------------------------------------------------------ Karte: richtiger Satz und Knopf
v = neu()
local function karte() return J.karte("etappe:reihe") end
local function hat(k, zeile)
    for _, z in ipairs(k.lines) do if z == zeile then return true end end
    return false
end
local function knopf(k, id)
    for _, b in ipairs(k.buttons) do if b.id == id then return b end end
end
T.ok(hat(karte(), "!hw_jt_beide") and not hat(karte(), "!hw_jp_ui_eine"), "Karte: beides noetig")
T.ok(knopf(karte(), "rest") == nil, "noch kein Rest-Knopf")
T.ok(J.knopf("etappe:reihe", "zahlen"), "bezahlt")
liefere("feld")
local k = karte()
T.ok(knopf(k, "rest") ~= nil and knopf(k, "rest").confirm ~= nil, "Rest-Knopf mit Rueckfrage")
T.ok(J.knopf("etappe:reihe", "rest"), "ueber die Karte")
T.eq(v.zustand, "warten", "geschafft")

-- ------------------------------------------------------------------ alte laufende Etappe: die alte Regel gilt weiter
v = neu()
v.zwei = nil
T.eq(select(2, JP.regelStand(v, JP.defVon(v).etappen[1])), 1, "alt: einer reicht")
T.ok(hat(karte(), "!hw_jp_ui_eine"), "alt: Satz wie bisher")
T.ok(J.knopf("etappe:reihe", "zahlen"), "bezahlt")
liefere("tiere")
T.eq(v.geschafft, 1, "alt: ein Weg reicht")
T.eq(v.etappe, 2, "alt: Wartezeit wie in den Daten, hier sofort weiter")
T.eq(v.zwei, true, "die naechste Etappe laeuft nach der neuen Regel")

-- ------------------------------------------------------------------ Regel "beide" bleibt mit voller Menge
v = neu("herdbuch")
T.eq(v.zwei, nil, "beide: keine neue Regel")
T.eq(weg("feld").z.teile[1].ziel, math.floor(JP.SATZ.lieferJeMin * 50 * v.g / 10), "volle Menge")
T.ok(not JP.kannRest(v), "kein Rest")

-- ------------------------------------------------------------------ Weiter im ... rechnet den Kalender mit
local d = JP.def("scheune", 1)
local alt = d.etappen[2].ab
d.etappen[2].ab = { HW.monthOfYear(HW.month() + 4) }
v = neu()
T.ok(J.knopf("etappe:reihe", "zahlen"), "bezahlt")
liefere("feld") liefere("tiere")
T.eq(v.weiterAb, HW.month() + 4, "nennt den Monat, in dem es wirklich weitergeht")
T.ok(hat(J.karte("warten:reihe"), "!hw_jp_ui_weiter_im|" .. (HW.month() + 4)), "auf der Karte")
J.monat(4)
T.eq(v.etappe, 2, "und dann geht es weiter")
d.etappen[2].ab = alt

-- ------------------------------------------------------------------ Jahreszeit vorbei, ein Teil fertig: zaehlt wie bisher
v = neu("nachbar")
J.monat(1)
while v.zustand ~= "etappe" do J.monat(1) end
liefere("feld")
local bis = v.bisMonat
while HW.month() <= bis do J.monat(1) end
T.eq(v.geschafft, 1, "ein Teil am Saisonende zaehlt")

-- ------------------------------------------------------------------ Das zweite Startangebot bleibt liegen
reloadMod{ dedicated = true }
JP = JStub.setup()
J = JStub
st = JP.hof(1)
T.eq(table.concat(st.angebot.paar, ","), "scheune:1,herdbuch:1", "Startpaar")
J.monat(4)
T.ok(st.angebot ~= nil, "das Startpaar verfaellt nicht")
T.ok(J.knopf("angebot:scheune:1", "ja"), "Scheune")
T.eq(st.wartet and st.wartet.id, "herdbuch", "Herdbuch wartet")
T.eq(st.angebot, nil, "kein zweites laufendes Angebot")
T.ok(J.knopf("wahl:reihe:1", "wahl"), "gewaehlt")
v = st.reihe
for _ = 1, 3 do
    if v.zustand == "warten" then J.monat(1) end
    T.ok(J.knopf("etappe:reihe", "zahlen"), "zahlen")
    J.liefereAlles(1)
end
while v.zustand == "warten" do J.monat(1) end
T.eq(v.zustand, "uebergabe", "Uebergabe")
T.ok(J.knopf("uebergabe:reihe", "abholen"), "abgeholt")
T.eq(st.angebot, nil, "noch nicht")
T.eq(st.wartet.ab, HW.month() + 2, "in zwei Monaten")
J.monat(1)
T.eq(st.angebot, nil, "nach einem Monat nicht")
J.monat(1)
T.eq(st.angebot and table.concat(st.angebot.paar, ","), "herdbuch:1", "jetzt ist es da")
T.eq(st.wartet, nil, "nicht mehr wartend")
T.eq(J.karte("angebot:herdbuch:1") ~= nil, true, "Karte")
J.monat(5)
T.ok(st.angebot ~= nil, "bleibt liegen")
T.ok(J.knopf("angebot:herdbuch:1", "ja"), "angenommen")
T.eq(st.wartet, nil, "nichts mehr offen")

-- nach einem Abbruch kommt das wartende Angebot auch zurueck
reloadMod{ dedicated = true }
JP = JStub.setup()
J = JStub
st = JP.hof(1)
T.ok(J.knopf("angebot:herdbuch:1", "ja"), "Herdbuch zuerst")
T.ok(J.knopf("wahl:reihe:1", "nein") or JP.abbrechen(1, "reihe"), "abgebrochen")
J.monat(2)
T.eq(st.angebot and table.concat(st.angebot.paar, ","), "scheune:1", "Scheune kommt")

-- ------------------------------------------------------------------ andere Angebote verabschieden sich
reloadMod{ dedicated = true }
JP = JStub.setup()
J = JStub
st = JP.hof(1)
st.erstesWar, st.nr = true, 3
st.angebot = { paar = { "lehrjahr:1" }, seit = HW.month() }
local vorher = #(HW.noteStore.farms[1] or {})
J.monat(3)
T.ok(st.angebot == nil or st.angebot.paar[1] ~= "lehrjahr:1" or st.angebot.seit == HW.month(), "nach drei Monaten weg")
local abschied = false
for i = vorher + 1, #(HW.noteStore.farms[1] or {}) do
    if string.sub(HW.noteStore.farms[1][i].key, 1, 15) == "hw_jt_abschied_" then abschied = true end
end
T.ok(abschied, "mit einer Post-Zeile")

-- ------------------------------------------------------------------ Kontoprobe: ohne Knopfdruck kein Geld
reloadMod{ dedicated = true }
JP = JStub.setup()
J = JStub
st = JP.hof(1)
local start = J.geld()
for _ = 1, 24 do
    J.monat(1)
    JP.minute()
end
T.eq(J.geld(), start, "24 Monate ohne Aktion: kein Geld bewegt")
-- auch mit einem laufenden Vorhaben
reloadMod{ dedicated = true }
JP = JStub.setup()
J = JStub
T.ok(J.knopf("angebot:scheune:1", "ja"), "angenommen")
T.ok(J.knopf("wahl:reihe:1", "wahl"), "gewaehlt")
start = J.geld()
for _ = 1, 24 do
    J.monat(1)
    J.liefereAlles(1)
    JP.minute()
end
T.eq(J.geld(), start, "24 Monate: kein Geld bewegt")
T.eq(JP.hof(1).reihe.etappe, 1, "ohne Rechnung nie weiter")

-- ------------------------------------------------------------------ Daten: Herdbuch-Kalender und Leermonate
loadFileFn(MOD_ROOT .. "tests/jahrdaten/lib.lua")
reloadMod{ dedicated = true }
local HB
for _, x in ipairs(HW.jahr.VORHABEN) do if x.id == "herdbuch" and x.kapitel == 1 then HB = x end end
T.ok(HB ~= nil, "Herdbuch")
local function ab(nr) return table.concat(HB.etappen[nr].ab or {}, ",") end
T.eq(ab(2), "12,1,2,3,4,5,6,7,8", "Nachzucht ab")
T.eq(ab(3), "3,4,5,6,7,8,9,10", "Leistung ab")
T.eq(ab(4), "", "Gesundheit ganzjaehrig")
T.eq(ab(5), "", "Koerung ganzjaehrig")
T.eq(HB.etappen[4].pruefung, "stall", "Stallpruefung")
-- ab Dezember (Stand des Hofs), je Etappe im ersten Monat geschafft, 24 Monate
local JPx = HW.jahr
local m = 1
for x = 1, 12 do if HW.monthOfYear(x) == 12 then m = x break end end
local leer, schlimm = 0, 0
local nr, start2 = 1, m
for monat = m, m + 23 do
    if nr <= #HB.etappen and monat >= start2 then
        leer = 0
        nr = nr + 1
        start2 = nr <= #HB.etappen and JPx.naechsterMonat(monat + 1, HB.etappen[nr].ab) or monat
    elseif nr <= #HB.etappen then
        leer = leer + 1
        schlimm = math.max(schlimm, leer)
    end
end
T.ok(nr > #HB.etappen, "in 24 Monaten fertig")
T.ok(schlimm <= 2, "hoechstens zwei Leermonate am Stueck: " .. schlimm)

-- Spielstand aus 1.10/1.11 mit fertiger Einweihung (zaehlt in st.nr mit): das Startpaar bleibt trotzdem
reloadMod{ dedicated = true }
JP = JStub.setup()
J = JStub
st = JP.hof(1)
st.angebot.erstes, st.nr, st.fertig = nil, 1, { { id = "fest", kapitel = 1, nr = 1, monat = HW.month(), name = "x", files = {} } }
J.monat(4)
T.ok(st.angebot ~= nil, "mit Einweihung: Startpaar verfaellt nicht")
T.ok(J.knopf("angebot:scheune:1", "ja"), "angenommen")
T.eq(st.wartet and st.wartet.id, "herdbuch", "mit Einweihung: Herdbuch wartet")

-- ohne messbare Maschine darf die Ausfahrt nicht fuer immer ausbleiben
T.ok(J.knopf("wahl:reihe:1", "wahl"), "gewaehlt")
st.reihe.zustand, st.reihe.wege = "uebergabe", nil
T.ok(J.knopf("uebergabe:reihe", "abholen"), "abgeholt ohne Kennung")
local f = st.fertig[#st.fertig]
T.eq(#f.uids, 0, "keine Kennung")
T.eq(f.bewaehrt, true, "gilt als bewaehrt")
