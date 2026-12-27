-- Dorfbrett: was andere Mods sehen (ServerRules, Auftragsketten). Ohne Abhaengigkeit, nur ueber g_currentMission.
local BR
local geschafft
local function setup(o)
    o = o or {}
    local m = g_currentMission
    if m ~= nil then m.hofMenu, m.hofPost, m.hofBuchLiefert, m.hofZettelGeschafft, m.hofNachbarn, m.hofBrettAktiv = nil, nil, nil, nil, nil, nil end
    reloadMod{ dedicated = o.dedicated ~= false }
    BR = HW.brett
    BR.WERTE.besonders = o.besonders == true
    g_currentMission.hofNachbarn = o.nachbarn
    geschafft = {}
    if o.wirt then g_currentMission.hofZettelGeschafft = function(farmId) geschafft[#geschafft + 1] = farmId end end
    Stub.feld(1, "WHEAT", "Katie")
    Stub.silo(1, { WHEAT = 90000 })
    Stub.stall(1, { tiere = 40, ware = "GOATMILK", futter = 8000 })
    Stub.station("Markt A", { WHEAT = 0.5 })
    Stub.station("Markt B", { WHEAT = 0.9 })
    Stub.start()
end
local function takt() Stub.update(10000) end
local function st() return BR.hof(1) end
local function zettel()
    return { id = "X", kid = "F02", revier = "feld", wer = "lagerhaus", monat = HW.month(), wert = 2000,
        teile = { { art = "liefer", ware = "WHEAT", ziel = 100, stand = 0, station = Stub.welt.stationen[1].id, sname = "Markt A" } } }
end
local function liefere() Stub.welt.stationen[1]:sellFillType(1, 100, Stub.idx("WHEAT")) end
local function dankArt()
    for _, n in ipairs(HW.notices(1)) do if n.key == "hw_brett_msg_danke" then return n.art end end
end

-- ------------------------------------------------------------------ Monatsziele laufen aus
setup()
T.ok(g_currentMission.hofBrettAktiv == true, "Merker steht schon beim Start, vor dem ersten Takt")
HW.settings.on.Z1 = false; takt()
T.ok(g_currentMission.hofBrettAktiv == nil, "Dorfbrett aus: es gibt wieder Monatsziele")
HW.settings.on.Z1 = true; takt()
T.ok(g_currentMission.hofBrettAktiv == true, "wieder an")
HW.modules.brett.teardown()
T.ok(g_currentMission.hofBrettAktiv == nil, "abgebaut: Merker weg")

-- ------------------------------------------------------------------ ServerRules: Schritt und Meldung
for _, wirt in ipairs({ true, false }) do
    setup{ wirt = wirt }
    Stub.newConnection(1); takt()
    st().zettel = { zettel() }
    BR.annehmen(1, "X")
    liefere()
    T.eq(#geschafft, wirt and 1 or 0, "ServerRules erfaehrt vom geschafften Zettel")
    Stub.nextMonth(); takt()
    T.eq(dankArt(), wirt and "info" or "quittung", "mit ServerRules keine eigene Einblendung am Monatswechsel")
end

-- Zettel mit Pruefung am Monatsende melden sich auch
setup{ wirt = true }
Stub.newConnection(1); takt()
st().zettel = { { id = "G", kid = "T04", revier = "tiere", wer = "tieraerztin", monat = HW.month(), wert = 2000,
    teile = { { art = "gesund", ziel = 1, stand = 0 } } } }
BR.annehmen(1, "G")
Stub.nextMonth(); takt()
T.eq(#geschafft, 1, "am Monatsende geschafft")

-- ------------------------------------------------------------------ Nachbarn aus Auftragsketten
setup{ nachbarn = function() return { { name = "npc:a", title = "Frau Beispiel" } } end }
T.eq(BR.nachbarn()[1], "Frau Beispiel", "Namen aus Auftragsketten")
setup()
T.eq(BR.nachbarn()[1], "Katie", "ohne Auftragsketten: die Bauern der Karte")

-- ------------------------------------------------------------------ Liste Heute und Monatssaetze (Spieler-PC)
setup{ dedicated = false, wirt = true }
takt()
local m = g_currentMission.hofMenu
T.ok(type(m.monat.hwBrett) == "function", "Monatssaetze angemeldet")
local rows = m.heute.hwBrett(1)
T.eq(rows.frei, 2, "noch zwei annehmbar")
T.ok(string.find(rows.kopf, " \194\183 ", 1, true), "Kopfzeile mit zwei Haelften")

local b = zettel()
b.bes = true
st().zettel = { b }
rows = m.heute.hwBrett(1)
T.ok(rows[1].besonders == true, "besonderer Zettel ist gekennzeichnet")
T.ok(not string.find(rows[1].text, "Besonders", 1, true), "das Wort davor setzt ServerRules, nicht doppelt")

st().zettel = { zettel() }
BR.annehmen(1, "X")
liefere()
Stub.nextMonth()
T.ok(m.monat.hwBrett(1) == nil, "vor dem Monatslauf: noch nichts zu sagen")
takt()
local s = m.monat.hwBrett(1)
T.ok(string.find(s[1], "Danke", 1, true) and string.find(s[1], "2", 1, true), "Dankeschoen: " .. tostring(s[1]))
T.ok(string.find(s[2], "Dorfbrett", 1, true), "neue Zettel: " .. tostring(s[2]))
HW.settings.on.Z1 = false
T.eq(#m.monat.hwBrett(1), 0, "Dorfbrett aus: nichts")
HW.modules.brett.teardown()
T.ok(m.monat.hwBrett == nil, "abgemeldet")
