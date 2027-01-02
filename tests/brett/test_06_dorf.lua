-- Dorfbrett: Dorfprojekt. Geschaffte Zettel bringen Material auf die Baustelle der Karte.
local BR
local idx

-- Baustelle wie im Spiel: Zustaende mit Bedarf, danach FINALIZE und DONE ohne Bedarf
local function baustelle(datei, bedarf, o)
    o = o or {}
    local s = { stateIndex = 1, startStateIndex = 1, stateTransitions = {}, stateMachine = {} }
    for i, b in ipairs(bedarf) do
        local inputs = {}
        for _, e in ipairs(b) do
            inputs[#inputs + 1] = { fillType = { index = idx(e[1]), name = e[1] }, amount = e[2], remainingAmount = e[2] }
        end
        s.stateMachine[i] = { inputs = inputs }
    end
    local n = #s.stateMachine
    s.stateMachine[n + 1], s.stateMachine[n + 2] = {}, {}
    for i = 1, n + 1 do s.stateTransitions[i] = i + 1 end
    local lager = { levels = {}, capacities = {} }
    for _, b in ipairs(bedarf) do
        for _, e in ipairs(b) do lager.capacities[idx(e[1])] = (lager.capacities[idx(e[1])] or 0) + e[2] end
    end
    function lager:getFillLevel(i) return self.levels[i] or 0 end
    function lager:setFillLevel(l, i) self.levels[i] = math.min(l, self.capacities[i] or 0) end
    s.storage = lager
    local p = { configFileName = "data/placeables/x/" .. datei .. ".xml", spec_constructible = s, rootNode = { x = 840, z = 415 },
        besitzer = o.besitzer or 0, geweckt = 0 }
    function p:getOwnerFarmId() return self.besitzer end
    function p:getUniqueId() return "bau-" .. datei end
    function p:getConstructibleSupportsFillType(i) return lager.capacities[i] ~= nil end
    function p:raiseActive() self.geweckt = self.geweckt + 1 end
    Stub.welt.placeables[#Stub.welt.placeables + 1] = p
    return p
end

local function liegt(p, ware) return p.spec_constructible.storage:getFillLevel(idx(ware)) end

-- die Baustelle verbaut das Material selbst und wechselt den Zustand
local function baut(p, anteil)
    local s = p.spec_constructible
    local st = s.stateMachine[s.stateIndex]
    local fertig = true
    for _, i in ipairs(st.inputs or {}) do
        local n = math.min(i.remainingAmount, s.storage:getFillLevel(i.fillType.index), i.amount * (anteil or 1))
        i.remainingAmount = i.remainingAmount - n
        s.storage.levels[i.fillType.index] = s.storage:getFillLevel(i.fillType.index) - n
        if i.remainingAmount > 0.001 then fertig = false end
    end
    if fertig then s.stateIndex = s.stateIndex + 1 end
end

local BEDARF = { { { "PLANKS", 6000 }, { "BOARDS", 2000 } }, { { "PLANKS", 4000 } }, { { "BOARDS", 8000 } } }

local function setup(o)
    o = o or {}
    local m = g_currentMission
    if m ~= nil then m.hofMenu, m.hofPost, m.hofBuchLiefert, m.hofZettelGeschafft, m.hofNachbarn = nil, nil, nil, nil, nil end
    reloadMod{ dedicated = o.dedicated ~= false }
    BR = HW.brett
    BR.WERTE.besonders = false
    idx = Stub.idx
    local speicher, schiff
    if o.speicher ~= false then speicher = baustelle("grainElevatorMuseum", BEDARF, o) end
    if o.schiff then schiff = baustelle("playgroundMakerShip", { { { "BOARDS", 1000 } } }) end
    Stub.feld(1, "WHEAT", "Katie")
    Stub.silo(1, { WHEAT = 90000 })
    Stub.station("Markt A", { WHEAT = 0.5 })
    Stub.station("Markt B", { WHEAT = 0.9 })
    Stub.start()
    Stub.newConnection(1)
    Stub.newConnection(2)
    Stub.update(10000)
    return speicher, schiff
end
local function takt() Stub.update(10000) end
local nr = 0
local function geschafft(farmId, bes)
    nr = nr + 1
    local st = BR.hof(farmId)
    local z = { id = "D" .. nr, kid = "F02", revier = "feld", wer = "lagerhaus", monat = HW.month(), angenommenIm = HW.month(),
        bis = HW.month() + 1, an = true, fertig = true, bes = bes, wert = 1500,
        teile = { { art = "liefer", ware = "WHEAT", ziel = 100, stand = 100 } } }
    st.zettel[#st.zettel + 1] = z
    return z
end
local function monat() Stub.nextMonth(); takt() end
local function zeile(farmId, key)
    for _, r in ipairs(BR.zeilen(farmId) or {}) do
        if r.key == key then return r end
    end
end
local function projekt(farmId) return zeile(farmId or 1, "hof:hwBrett:dorfprojekt") end
local function postZahl(farmId, key)
    local n = 0
    for _, e in ipairs(HW.notices(farmId)) do if e.key == key then n = n + 1 end end
    return n
end
local function chronikDorf(farmId)
    local out = {}
    for _, e in ipairs(BR.hof(farmId).chronik) do if e.dorf ~= nil then out[#out + 1] = e end end
    return out
end
local function satz(r)
    for _, p in ipairs(r.blatt) do if string.find(p[2], "Dorfprojekt", 1, true) then return p[2] end end
end

-- ------------------------------------------------------------------ halber und ganzer Zustand
local p = setup()
geschafft(1)
T.eq(liegt(p, "PLANKS"), 0, "vor dem Monatswechsel liegt nichts")
monat()
T.near(liegt(p, "PLANKS"), 3000, "normaler Zettel: halber Zustand")
T.near(liegt(p, "BOARDS"), 1000, "jede Ware zur Haelfte")
T.ok(p.geweckt > 0, "Baustelle geweckt")
monat()
T.near(liegt(p, "PLANKS"), 3000, "derselbe Zettel zaehlt nur einmal")

p = setup()
geschafft(1, true)
monat()
T.near(liegt(p, "PLANKS"), 6000, "besonderer Zettel: ganzer Zustand")
T.near(liegt(p, "BOARDS"), 2000, "besonderer Zettel: ganzer Zustand, zweite Ware")

-- ein Zettel ohne Geld (Dorfkasse leer) baut trotzdem mit
p = setup()
geschafft(1).ohneGeld = true
monat()
T.near(liegt(p, "PLANKS"), 3000, "Ehrensache baut mit")

-- ------------------------------------------------------------------ nie mehr als laufender und naechster Zustand
p = setup()
for _ = 1, 3 do geschafft(1, true) end
monat()
T.near(liegt(p, "PLANKS"), 10000, "Bretter: laufender (6000) und naechster (4000)")
T.near(liegt(p, "BOARDS"), 2000, "nichts fuer den uebernaechsten Zustand")
T.near(BR.s.dorf.guthaben, 1, "der Rest bleibt als Guthaben")
takt(); takt()
T.near(liegt(p, "PLANKS"), 10000, "im Takt kommt nichts dazu")
T.near(BR.s.dorf.guthaben, 1, "Guthaben bleibt")
baut(p); takt()
T.near(liegt(p, "BOARDS"), 8000, "naechster Zustand offen: Guthaben wird Material")
T.near(BR.s.dorf.guthaben, 0, "Guthaben verbraucht")

-- eigene Lieferungen zaehlen mit
p = setup()
p.spec_constructible.storage.levels[idx("PLANKS")] = 9000
geschafft(1, true); geschafft(1, true)
monat()
T.near(liegt(p, "PLANKS"), 10000, "nur auffuellen, was noch fehlt")
T.near(liegt(p, "BOARDS"), 2000, "die andere Ware")

-- halb verbaut: nur der Rest
p = setup()
p.spec_constructible.stateMachine[1].inputs[1].remainingAmount = 1000
geschafft(1, true)
monat()
T.near(liegt(p, "PLANKS"), 1000, "nicht mehr, als der laufende Zustand noch braucht")

-- ------------------------------------------------------------------ speichern
p = setup()
for _ = 1, 3 do geschafft(1, true) end
monat()
local gemerkt
local alt = { setXMLString, getXMLString }
setXMLString = function(_, _, v) gemerkt = v end
getXMLString = function() return gemerkt end
BR.save(1, "k")
BR.s = { farms = {} }
BR.load(1, "k")
setXMLString, getXMLString = alt[1], alt[2]
T.near(BR.s.dorf and BR.s.dorf.guthaben or -1, 1, "Guthaben gespeichert")
T.eq(BR.s.dorf and BR.s.dorf.id, "speicher", "gemeldeter Stand gespeichert")

-- ------------------------------------------------------------------ Anzeige in Heute und auf den Zetteln
p = setup()
local r = projekt()
T.ok(r ~= nil, "Zeile in Heute")
if r ~= nil then
    T.eq(r.block, "lang", "Auf lange Sicht")
    T.eq(r.text, "Das Dorfprojekt: der alte Speicher", "Titel")
    T.eq(r.rechts, "Bauphase 1 von 3", "Bauphase")
    T.ok(r.x == 840 and r.z == 415, "Kartenziel")
    T.eq(#r.blatt, 4, "Blatt: was, wie weiter, was fehlt, selbst liefern")
    T.ok(r.blatt[3] ~= nil and string.find(r.blatt[3][2], "6000 l", 1, true) ~= nil, "was fehlt: " .. tostring(r.blatt[3] and r.blatt[3][2]))
    T.ok(string.find(r.blatt[3][2], HW.menu.tausender(6000) .. " l", 1, true) ~= nil, "was fehlt mit Tausenderzeichen")
    T.ok(r.blatt[4] ~= nil and string.find(r.blatt[4][2], "bezahlt", 1, true) ~= nil, "eigene Lieferung wird bezahlt")
    T.ok(r.aktion == nil and r.folge == nil, "nichts zu druecken, nichts faellig")
end
local zettel = 0
for _, row in ipairs(BR.zeilen(1)) do
    if row.block == "dorf" and row.blatt ~= nil then
        zettel = zettel + 1
        T.ok(satz(row) ~= nil and string.find(satz(row), "der alte Speicher", 1, true) ~= nil, "Satz auf dem Zettel")
    end
end
T.ok(zettel > 0, "es haengen Zettel")
T.ok(projekt(2) ~= nil, "der zweite Hof sieht dasselbe Projekt")
local rows = BR.uebersichtZeilen(1)
T.eq(type(rows[1].c1) == "table" and rows[1].c1.key, "hw_brett_dorf_titel", "ohne ServerRules in der Uebersicht")

-- Spieler-PC bekommt Schluessel und Zahlen
local text = BR.encode(1)
T.ok(BR.apply(1, text), "Abgleich")
local d = HW.codec.decode(text).dorf
T.eq(d and d.id, "speicher", "Schluessel des Projekts")
T.eq(d and d.phase, 1, "Phase als Zahl")

-- ------------------------------------------------------------------ Zustandswechsel und Einweihung
p = setup()
local geld = { g_farmManager:getFarmById(1).money, g_farmManager:getFarmById(2).money }
takt()
T.eq(#chronikDorf(1), 0, "beim ersten Sehen keine Meldung")
p.spec_constructible.storage.levels = { [idx("PLANKS")] = 6000, [idx("BOARDS")] = 2000 }
baut(p); takt(); takt()
for farmId = 1, 2 do
    T.eq(postZahl(farmId, "hw_brett_dorf_msg_phase"), 1, "Post je Zustandswechsel, Hof " .. farmId)
    T.eq(#chronikDorf(farmId), 1, "Chronikzeile, Hof " .. farmId)
end
T.eq(projekt().rechts, "Bauphase 2 von 3", "Anzeige weiter")
local c = BR.chronikZeilen(1)
T.eq(type(c[1].c2) == "table" and c[1].c2.key, "hw_brett_dorf_chr_phase", "Chronik lesbar")
T.ok(string.find(HW.menu.cell(c[1].c2), "der alte Speicher", 1, true) ~= nil, "Chronik nennt den Ort")
local saetze = BR.monatsSaetze(1) or {}
for _, s in ipairs(saetze) do T.ok(string.find(s, "Danke", 1, true) == nil, "Chronik vom Dorfprojekt ist kein Dankeschoen: " .. s) end
p.spec_constructible.stateIndex = 3; takt()
p.spec_constructible.stateIndex = 4; takt(); takt()
T.eq(postZahl(1, "hw_brett_dorf_msg_fertig"), 1, "Einweihung genau einmal")
T.ok(chronikDorf(1)[1].fertig, "Einweihung in der Chronik")
T.eq(projekt(), nil, "fertig: der Hinweis verschwindet")
for _, row in ipairs(BR.zeilen(1)) do T.ok(satz(row) == nil, "kein Satz mehr auf den Zetteln") end
T.ok(g_farmManager:getFarmById(1).money == geld[1] and g_farmManager:getFarmById(2).money == geld[2], "kein Geld")

-- ------------------------------------------------------------------ Reihenfolge, fehlende Baustellen, Besitz
local s, schiff = setup{ schiff = true }
T.eq(projekt().text, "Das Dorfprojekt: der alte Speicher", "zuerst der Speicher")
for _ = 1, 2 do geschafft(1, true) end
monat()
T.eq(liegt(schiff, "BOARDS"), 0, "das Schiff wartet")
s.spec_constructible.stateIndex = 3
BR.s.dorf.guthaben = 2
takt()
T.near(liegt(s, "BOARDS"), 8000, "letzter Zustand")
s.spec_constructible.stateIndex = 4
takt()
T.eq(projekt().text, "Das Dorfprojekt: das Spielschiff", "danach das Schiff")
T.near(liegt(schiff, "BOARDS"), 1000, "der Rest geht nicht verloren")

s, schiff = setup{ speicher = false, schiff = true }
T.eq(projekt().text, "Das Dorfprojekt: das Spielschiff", "ohne Speicher gleich das Schiff")

setup{ speicher = false }
T.eq(projekt(), nil, "keine Baustelle: kein Projekt")
for _, row in ipairs(BR.zeilen(1)) do T.ok(satz(row) == nil, "keine Baustelle: kein Satz") end
geschafft(1)
monat()
T.ok(BR.s.dorf == nil or (BR.s.dorf.guthaben or 0) == 0, "keine Baustelle: kein Guthaben")

p = setup{ besitzer = 1 }
geschafft(1)
monat()
T.eq(liegt(p, "PLANKS"), 0, "eine Baustelle eines Hofs bleibt unberuehrt")
T.eq(projekt(), nil, "und ist kein Dorfprojekt")

-- Dorfbrett aus: nichts
p = setup()
HW.settings.on.Z1 = false
BR.s.dorf.guthaben = 1
takt()
T.eq(liegt(p, "PLANKS"), 0, "Dorfbrett aus: kein Material")
T.eq(BR.dorfSicht(), nil, "Dorfbrett aus: keine Anzeige")

-- ------------------------------------------------------------------ Haken "Dorfprojekt fertig" fuer andere Module
do
    local p = setup()
    local rufe = {}
    BR.dorfFertig[#BR.dorfFertig + 1] = function() error("peng") end
    BR.dorfFertig[#BR.dorfFertig + 1] = function(id) rufe[#rufe + 1] = id end
    takt()
    for _ = 1, 10 do
        geschafft(1, true)
        monat()
        if p.spec_constructible.stateMachine[p.spec_constructible.stateIndex] ~= nil then baut(p) end
        takt()
    end
    T.eq(table.concat(rufe, ","), "speicher", "einmal gerufen, mit dem Projekt")
end
