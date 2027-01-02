-- Menue als Merkzettel: knappe Karten, Heute mit Kurzstand, wer wartet, Knoepfe nur am PC, Jahrbuch, Uebergabe
reloadMod{ dedicated = true }
local JP = JStub.setup({ dedicated = false })
local J = JStub
JP.VORHABEN[1].wer = "werkstatt"
local st = JP.hof(1)
g_currentMission.hofBesonderesKann = 2
local function laenge(s) local _, n = string.gsub(s, "[^\128-\191]", "") return n end


local function alleKarten() return JP.karten(1) end
local function ohneBeenden(wo)
    for _, k in ipairs(alleKarten()) do
        for _, b in ipairs(k.buttons) do T.ok(b.id ~= "nein", wo .. ": kein 'Vorhaben beenden' auf " .. k.key) end
    end
end
local function heuteKurz(wo)
    local rows = JP.zeilen(1)
    for _, r in ipairs(rows) do
        T.ok(laenge(tostring(r.rechts or "")) <= 24, wo .. ": rechts zu lang: " .. tostring(r.rechts))
        T.ok(not string.find(tostring(r.text) .. tostring(r.rechts), "Missing", 1, true), wo .. ": Text fehlt " .. tostring(r.text))
        for _, b in ipairs(r.blatt or {}) do
            T.ok(not string.find(tostring(b[1]) .. tostring(b[2]), "Missing 'hw_jk", 1, true), wo .. ": " .. tostring(b[2]))
        end
    end
    return rows
end

JP.fenster = { wahl = function() JStub.fensterWar = "wahl" end, stand = function() JStub.fensterWar = "stand" end }
local ziele = {}
JP.marke = { zeige = function(ort) ziele[#ziele + 1] = ort return true end }
local meldungen = {}
g_currentMission.addIngameNotification = function(_, _, text) meldungen[#meldungen + 1] = text end

-- vor dem Annehmen
local rows = heuteKurz("angebot")
T.eq(rows[1].key, "hof:hwJahr:angebot", "oben: wer wartet")
T.ok(string.find(rows[1].text, "warte", 1, true) ~= nil, "Satz: " .. tostring(rows[1].text))
local aw = J.karte("angebot:scheune:1")
T.eq(aw.tasten, 2, "zwei Tasten")
T.eq(aw.buttons[1].id, "ja", "Machen wir auf der Haupttaste")
T.ok(string.find(tostring(aw.image), "^bild:hw:leute_") ~= nil and (aw.unter ~= nil or not JP.karteStimmt()), "Portraet und Ort der Person: " .. tostring(aw.image))
T.ok(io.open(tostring(JP.bild(string.match(aw.image, "([%w_]+)$"))), "rb") ~= nil or HW.dir == nil or HW.dir == "", "Bilddatei gibt es")
T.ok(JP.bild("../weg") == nil, "nur einfache Namen")

-- Beitritt: genau einmal
local B = JP.beitritt
B.gemeldet, B.uhr = false, 0
for _ = 1, 5 do Stub.update(4000) end
T.eq(#meldungen, 1, "eine Beitrittsmeldung: " .. tostring(meldungen[1]))

J.knopf("angebot:scheune:1", "ja")
-- waehrend der Maschinenwahl hat das Fenster kein "Vorhaben beenden": die Karte muss es anbieten
local doch = {}
for _, b in ipairs(J.karte("doch:reihe").buttons) do doch[b.id] = true end
T.ok(doch.nein and doch.ansehen, "Wahl: Ansehen und Vorhaben beenden")
T.eq(heuteKurz("wahl")[1].key, "hof:hwJahr:reihe", "Karte: Maschine aussuchen")
JP.lokalAnsehen("doch:reihe")
T.eq(JStub.fensterWar, "wahl", "Ansehen oeffnet die Wahl")
J.knopf("wahl:reihe:1", "wahl")
ohneBeenden("etappe")

local k = J.karte("etappe:reihe")
T.ok(#k.lines <= 8, "hoechstens 8 Zeilen: " .. #k.lines)
T.eq(k.buttons[1].id, "zahlen", "Rechnung allein auf der Haupttaste")
T.eq(k.buttons[2].id, "ansehen", "Ansehen auf der zweiten")
T.eq(k.tasten, 2, "zwei eigene Tasten")
T.ok(string.sub(k.lines[2], 1, 3) == "\th\t", "Kopfzeile")
T.ok(string.sub(k.lines[4], 1, 3) == "\ts\t", "Standzeile (nach der Regel)")
rows = heuteKurz("etappe")
T.eq(rows[1].key, "hof:hwJahr:reihe", "eine Karte je Vorhaben")
T.eq(rows[1].block, "lohnt", "oben")
local rechnung = false
for _, b in ipairs(rows[1].blatt) do rechnung = rechnung or string.find(b[1], "Rechnung", 1, true) ~= nil end
T.ok(rechnung and rows[1].folge == nil, "Rechnung im Blatt, keine zweite Kurzfassung")
rows[1].aktion.run()
T.eq(JStub.fensterWar, "stand", "Ansehen aus Heute")
JP.lokalKarte("etappe:reihe")
T.ok(#ziele == 1 and type(ziele[1]) == "string", "Kartenziel nur auf Knopfdruck: " .. tostring(ziele[1]))
local sicht = JP.sicht(1)
T.ok(sicht.reihe.wege[1].zahlen ~= nil, "Zaehler in der Sicht")

-- ohne Fenster bleibt der Knopf zum Beenden (nichts geht verloren)
local fenster = JP.fenster
JP.fenster = nil
local nein = false
for _, b in ipairs(J.karte("etappe:reihe").buttons) do nein = nein or b.id == "nein" end
T.ok(nein, "ohne Fenster: Doch nicht")
JP.fenster = fenster

-- Jahrbuch: erst nach der ersten Etappe, nie von selbst
local Jb = JP.jahrbuch
T.ok(not Jb.erlebt(st), "noch nichts geschafft")
J.knopf("etappe:reihe", "zahlen"); J.liefereAlles(1)
T.ok(Jb.erlebt(st), "eine Etappe")
T.eq(Jb.zeigen, nil, "kein Aufpoppen mehr")

-- Wartemonat und Uebergabe
local gewartet = false
for _ = 1, 20 do
    local v = st.reihe
    if v == nil or v.zustand == "uebergabe" then break end
    if v.zustand == "warten" then
        gewartet = true
        ohneBeenden("warten")
        T.ok(string.find(heuteKurz("warten")[1].rechts, "Weiter", 1, true) ~= nil, "Weiter im")
        J.monat(1)
    elseif v.zustand == "etappe" then
        if (v.rechnung.betrag or 0) > 0 and not v.rechnung.ok then J.knopf("etappe:reihe", "zahlen") end
        J.liefereAlles(1)
        if st.reihe ~= nil and st.reihe.zustand == "etappe" then J.monat(1) end
    end
end
T.ok(gewartet, "ein Wartemonat war dabei")
T.eq(st.reihe.zustand, "uebergabe", "Uebergabe")
ohneBeenden("uebergabe")
k = J.karte("uebergabe:reihe")
T.eq(k.buttons[1].id, "abholen", "Abholen auf der Haupttaste")
T.ok(table.concat(k.lines, "\n"):find("!hw_jk_haendler", 1, true) ~= nil, "sagt, wo sie dann steht")
rows = heuteKurz("uebergabe")
st.reihe.gem = { art = "suche", ort = "museum", ok = true }
st.reihe.lack = "alt"
J.knopf("uebergabe:reihe", "abholen")
J.takt()
local f = st.fertig[#st.fertig]
T.eq(f.fundOrt, "museum", "Fundort fuers Jahrbuch")
f.lack, f.moment = "alt", { anlasser = { monat = f.monat } }
local alt = {}
for _, s in ipairs(Jb.tatsachen(1, st, HW.yearOf(f.monat))) do alt[s.k] = true end
T.ok(alt.hw_jb_anlasser and alt.hw_jb_vergaser_museum and alt.hw_jb_lack_alt, "neue Saetze im Jahrbuch")

-- Lackwahl an der Maschine: nur der Lack
local wear = 0.1
local v = { uniqueId = "lk1", addWearAmount = function(_, d) wear = wear + d end, getWearTotalAmount = function() return wear end }
g_currentMission.vehicleSystem = g_currentMission.vehicleSystem or {}
local vorher = g_currentMission.vehicleSystem.vehicles
g_currentMission.vehicleSystem.vehicles = { v }
T.ok(JP.uebergabe.lackiere({ lack = "alt", uids = { "lk1" } }), "lackiert")
T.ok(math.abs(wear - 0.6) < 0.001, "wie frueher")
JP.uebergabe.lackiere({ lack = "neu", uids = { "lk1" } })
T.ok(math.abs(wear) < 0.001, "wie neu")
T.ok(not JP.uebergabe.lackiere({ uids = { "lk1" } }), "ohne Wahl bleibt sie, wie sie kommt")
g_currentMission.vehicleSystem.vehicles = vorher

-- ------------------------------------------------------------------ Regel, alte Auftragsketten, andere Karte
local function ids(k)
    local out = {}
    for _, b in ipairs(k.buttons) do out[b.id] = true end
    return out
end
local function neu()
    st.reihe, st.fest, st.gesperrt = nil, nil, {}
    st.angebot = { paar = { "scheune:1" }, seit = HW.month() }
end
neu()
J.knopf("angebot:scheune:1", "ja")
J.knopf("wahl:reihe:1", "wahl")
st.reihe.zwei = nil          -- alte laufende Etappe: nur dort reicht ein Weg
k = J.karte("etappe:reihe")
T.ok(table.concat(k.lines, "\n"):find("!hw_jp_ui_eine", 1, true) ~= nil, "die Karte sagt, dass ein Weg reicht")
T.ok(#k.lines <= 8, "mit Regelzeile hoechstens 8: " .. #k.lines)
local imBlatt = ""
for _, b in ipairs(JP.zeilen(1)[1].blatt) do imBlatt = imBlatt .. tostring(b[2]) .. "\n" end
T.ok(imBlatt:find(g_i18n.texts["FS25_Hofwirtschaft"].hw_jp_ui_eine, 1, true) ~= nil, "Heute sagt es auch")
T.ok(g_i18n.texts["FS25_Hofwirtschaft"].hw_jp_ui_eine:find("reicht", 1, true) ~= nil, "und meint wirklich: einer reicht")

-- aeltere Auftragsketten: kein Knopf, der nur am PC wirken kann
g_currentMission.hofBesonderesKann = nil
local i = ids(J.karte("etappe:reihe"))
T.ok(not i.ansehen and not i.karte and i.nein and i.zahlen, "alte Auftragsketten: wie frueher")
g_currentMission.hofBesonderesKann = 2

-- andere Karte: keine Orte, die es dort nicht gibt
local stimmt = JP.karteStimmt
JP.karteStimmt = function() return false end
neu()
T.ok(not table.concat(J.karte("angebot:scheune:1").lines, "\n"):find("!hw_jk_besprechen", 1, true), "kein 'redet dort'")
for _, r in ipairs(JP.zeilen(1)) do
    for _, b in ipairs(r.blatt or {}) do
        T.ok(not string.find(tostring(b[1]) .. tostring(b[2]), "Wagonbauer", 1, true), "andere Karte: " .. tostring(b[2]))
    end
end
JP.karteStimmt = stimmt

-- ------------------------------------------------------------------ Einzahl, Nachbar mit Namen, Artikel
local function angebot(key, wer)
    st.reihe, st.fest, st.gesperrt = nil, nil, {}
    st.angebot = { paar = { key }, seit = HW.month() }
    if wer ~= nil then JP.VORHABEN[1].wer = wer end
end
local function zeilenVon(key) return table.concat(J.karte(key).lines, "\n") end
local fest
for _, d in ipairs(JP.VORHABEN) do
    if d.id == "fest" then fest = d end
end
angebot("fest:1")
T.eq(#fest.etappen, 1, "das Fest hat eine Etappe")
T.ok(zeilenVon("angebot:fest:1"):find("!hw_jk_etappe1", 1, true) ~= nil, "'1 Etappe', nicht '1 Etappen'")
JP.karteStimmt = function() return true end
angebot("nachbar:1")
T.ok(zeilenVon("angebot:nachbar:1"):find("!hw_jk_besprechen_nachbar|Bauer Kurz", 1, true) ~= nil,
    "der Nachbar mit Namen: " .. string.gsub(zeilenVon("angebot:nachbar:1"), "\n", " // "))
angebot("scheune:1", "foerster")
local oben = JP.zeilen(1)[1].text
T.eq(oben, g_i18n.texts["FS25_Hofwirtschaft"].hw_jk_warten1_foerster, "mit Artikel: " .. tostring(oben))
JP.VORHABEN[1].wer = "werkstatt"
JP.karteStimmt = stimmt
