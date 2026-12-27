-- Seite "Foerderung", Server: Kartenbau aus den Lieferanten, Kodieren mit 25 Karten, Aktionen mit und ohne Recht.
-- Die Lieferanten (PG.angebote, leihen, waisen, annehmen ..., AMT.bauKarten, PG.p8Karten) sind hier Attrappen.
local P1, P2, P9 = 1101, 1140, HWIds.get("PG_P9_TIERWOHL")
local calls, antworten
local function neu()
    reloadMod{ pg = true, afterCore = Stub.pgAfterCore }
    Stub.start()
    calls, antworten = {}, {}
    PG.angebote, PG.leihen, PG.waisen, PG.p8Karten, AMT = nil, nil, nil, nil, nil
    PG.annehmen, PG.kaufenPerKnopf, PG.zurueckgeben = nil, nil, nil
    PG.antwort = function(conn, farmId, key, wert) antworten[#antworten + 1] = key .. (wert and (":" .. tostring(wert)) or "") end
end
local function scheme(id, index, props) return { id = id, schemeIndex = index, farmId = 1, tier = 3, props = props or {}, vehicles = {} } end
local function prog(index) return PG.progFuerIndex(index) end
local function nach(karten, id) for _, k in ipairs(karten) do if k.id == id then return k end end end
local function text(z) return HW.menu.cell(z) end

-- ------------------------------------------------------------------ ohne Lieferanten: leer, kein Fehler
neu()
T.eq(#PG.karten(1), 0, "keine Lieferanten, keine Programme: keine Karte")
T.eq(#PG.karten(0), 0, "ohne Hof keine Karte")
PG.angebote = function() error("kaputt") end
T.eq(#PG.karten(1), 0, "werfender Lieferant zaehlt als leer")

-- ------------------------------------------------------------------ Angebote
neu()
PG.angebote = function()
    return {
        { scheme = scheme("A1", P1, { titel = "FENDT Kleiner", namen = "FENDT Kleiner", monate = "2", listenpreis = "40000", rabatt = "15", regel = "2" }), prog = prog(P1) },
        { scheme = scheme("A2", P2, { titel = "Drescher", namen = "Drescher", monate = "2", listenpreis = "100000", rabatt = "15", regel = "2", ziel = "2.5", einheit = "ha", praemie = "1250" }), prog = prog(P2) },
        { scheme = scheme("A3", P9, {}), prog = prog(P9), grundKey = "hw_pg_passt_tiere" },
        { scheme = scheme("A4", 7, {}) },          -- RedTapes eigenes Programm (Zwischenfrucht)
    }
end
local k = PG.karten(1)
T.eq(#k, 4, "vier Angebote"); T.eq(k[#k].id, "A3", "gesperrtes Angebot steht hinten")
local a1 = nach(k, "A1")
T.eq(a1.reiter, "angebot", "Reiter"); T.eq(a1.sorte, "testen", "Sorte Testen"); T.eq(a1.status, "neu", "neu")
T.eq(a1.knoepfe[1].aktion, "annehmen", "Knopf Annehmen"); T.eq(a1.knoepfe[1].recht, "BUY_VEHICLE", "Geraet braucht das Kaufrecht")
T.ok(string.find(text(a1.ende), "34000", 1, true) ~= nil, "Kaufpreis am Ende: " .. text(a1.ende))
T.ok(string.find(text(a1.bis), "2 Monate", 1, true) ~= nil, "Dauer: " .. text(a1.bis))
T.ok(string.find(text(a1.knoepfe[1].frage), "FENDT Kleiner", 1, true) ~= nil, "Rueckfrage nennt das Geraet")
local a2 = nach(k, "A2")
T.eq(a2.sorte, "aufgabe", "Sorte Aufgabe"); T.ok(string.find(text(a2.tust), "2,5 ha", 1, true) ~= nil, text(a2.tust))
T.ok(string.find(text(a2.ende), "1250", 1, true) ~= nil, "Praemie genannt: " .. text(a2.ende))
local a3 = nach(k, "A3")
T.eq(a3.status, "gesperrt", "gesperrt"); T.eq(#a3.knoepfe, 0, "kein Knopf"); T.eq(a3.revier, "tiere", "Revier Tiere")
T.ok(text(a3.grund) ~= "hw_pg_passt_tiere" and text(a3.grund) ~= "", "Grund in einem Satz: " .. text(a3.grund))
local a4 = nach(k, "A4")
T.eq(a4.sorte, "geld", "RedTape-Programm ist Geld"); T.eq(a4.knoepfe[1].recht, nil, "Geld braucht kein Kaufrecht")
T.ok(string.find(text(a4.tust), "Ölrettich", 1, true) ~= nil, text(a4.tust))

-- ------------------------------------------------------------------ Laeuft: Leihen, Waisen, Geld-Programme
neu()
local jetzt = HW.month()
local s1 = scheme("L1", P2, { titel = "FENDT", namen = "FENDT", regel = "2", listenpreis = "40000", endMonth = tostring(jetzt + 3) })
local s2 = scheme("L2", P1, { titel = "Endet", namen = "Endet", listenpreis = "40000", endMonth = tostring(jetzt + 1) })
local s3 = scheme("L3", P9, {})
g_currentMission.RedTape.SchemeSystem.activeSchemesByFarm[1] = { s1, s2, s3 }
PG.leihen = function()
    return {
        { scheme = s1, prog = prog(P2), ende = jetzt + 3, preis = 34000, ziel = 3, ist = 1.8, einheit = "ha", geschafft = false, pfad = "p.xml" },
        { scheme = s2, prog = prog(P1), ende = jetzt + 1, preis = 34000 },
    }
end
PG.waisen = function() return { { uid = "veh9", name = "Valtra", pfad = "v.xml" } } end
k = PG.karten(1)
T.eq(#k, 4, "zwei Leihen, ein Geld-Programm, eine Waise (nichts doppelt)")
T.eq(k[1].id, "L2", "endet bald steht vorn"); T.eq(k[1].status, "endet", "Status endet")
local l1 = nach(k, "L1")
T.eq(l1.balken.ist, 1.8, "Balken ist"); T.eq(l1.balken.soll, 3, "Balken soll")
T.eq(text(l1.balken.text), "1,8 von 3 ha", "Klartext am Balken")
T.eq(l1.knoepfe[1].aktion, "kaufen", "Kaufen"); T.eq(l1.knoepfe[2].aktion, "zurueckgeben", "Zurueckgeben")
T.ok(string.find(text(l1.knoepfe[1].frage), "24 Monaten", 1, true) ~= nil, "neue Regel: Weiterverkauf in der Rueckfrage")
local l2 = nach(k, "L2")
T.ok(string.find(text(l2.knoepfe[1].frage), "24 Monaten", 1, true) == nil, "alte Regel: ohne den Satz")
local l3 = nach(k, "L3")
T.eq(l3.sorte, "geld", "Tierwohl ist Geld"); T.eq(l3.knoepfe[1].aktion, "zurueckgeben", "beenden"); T.eq(l3.knoepfe[1].recht, nil, "ohne Kaufrecht")
local w = nach(k, "waise:veh9")
T.eq(w.reiter, "laeuft", "Waise unter Laeuft"); T.eq(w.knoepfe[1].aktion, "zurueckgeben", "Waise zurueckgeben")

-- alte Auflage: die Rueckfrage nennt die Gebuehr
s1.props.regel = nil
T.ok(string.find(text(nach(PG.karten(1), "L1").knoepfe[2].frage), "Leihgebühr", 1, true) ~= nil, "alte Regel: Gebuehr")

-- ------------------------------------------------------------------ Kodieren und Dekodieren mit 25 Karten
neu()
local zuschuss = {}
for i = 1, 20 do
    zuschuss[i] = { id = "bau:" .. i, reiter = "zuschuss", sorte = "gebaeude", titel = "Stall " .. i, von = "hw_pgs_von_amt",
        bekommst = { key = "hw_pgs_ende_testen", { geld = 1000 * i } }, tust = "x", bis = { key = "hw_pgs_bis_abholung", { monat = 30 } },
        ende = "y", status = "zugesagt", balken = { ist = i, soll = 20, text = "z" }, knoepfe = {} }
end
AMT = { bauKarten = function() return zuschuss end }
PG.p8Karten = function()
    local out = {}
    for i = 1, 5 do
        out[i] = { id = "p8:v" .. i, reiter = "zuschuss", sorte = "maschine", titel = "Traktor", status = "neu",
            knoepfe = { { aktion = "p8_beantragen", titel = "hw_pg_btn_zuschuss", frage = "hw_pgs_verweis" } } }
    end
    out[6] = { reiter = "zuschuss" }       -- ohne Kennung: faellt raus
    return out
end
local daten = HW.modules.pg.encodeState(1)
T.ok(#daten > 2000, "Zustand ist gross genug fuer mehrere Bloecke: " .. #daten)
PG.client = nil
HW.modules.pg.applyState(1, daten)
local c = PG.client[1].karten
T.eq(#c, 25, "25 Karten kommen an")
T.eq(c[7].bekommst[1].geld, 7000, "Geldzelle"); T.eq(c[7].bis[1].monat, 30, "Monatszelle"); T.eq(c[7].balken.soll, 20, "Balken")
T.eq(c[21].knoepfe[1].aktion, "p8_beantragen", "Knopf"); T.eq(c[25].id, "p8:v5", "Reihenfolge")
T.eq(HW.codec.decode(HW.modules.pg.encodeState(0)).karten, nil, "ohne Hof reisen keine Karten")

-- ------------------------------------------------------------------ Aktionen mit und ohne Recht
neu()
local offer = scheme("A1", P1, { titel = "X", namen = "X", monate = "1", listenpreis = "1000" })
local geld = scheme("A4", 7, {})
PG.angebote = function() return { { scheme = offer, prog = prog(P1) }, { scheme = geld },
    { scheme = scheme("A5", P9, {}), prog = prog(P9), grundKey = "hw_pg_passt_tiere" } } end
local ls = scheme("L1", P1, { titel = "Y", namen = "Y" })
PG.leihen = function() return { { scheme = ls, prog = prog(P1), ende = HW.month() + 2, preis = 500 } } end
for _, name in ipairs({ "annehmen", "kaufenPerKnopf", "zurueckgeben" }) do
    PG[name] = function(farmId, id) calls[#calls + 1] = name .. ":" .. farmId .. ":" .. id return true end
end
local ohne = Stub.newConnection(1, false)
ohne.verboten = { buyVehicle = true }
local mit = Stub.newConnection(1, false)
local function tu(conn, aktion, id) return HW.net.runAction("pg", aktion, { id = id }, 1, false, conn) end
T.ok(not tu(ohne, "annehmen", "A1"), "ohne Recht kein Geraet"); T.ok(not tu(ohne, "kaufen", "L1"), "ohne Recht kein Kauf")
T.ok(not tu(ohne, "zurueckgeben", "L1"), "ohne Recht keine Rueckgabe")
T.eq(#calls, 0, "die Logik wurde nicht gerufen"); T.eq(antworten[1], "hw_pg_msg_recht", "mit Grund")
T.ok(tu(ohne, "annehmen", "A4"), "Geld-Programm geht auch ohne Kaufrecht")
T.ok(tu(mit, "annehmen", "A1"), "mit Recht"); T.ok(tu(mit, "kaufen", "L1"), "Kauf"); T.ok(tu(mit, "zurueckgeben", "L1"), "Rueckgabe")
T.eq(table.concat(calls, " "), "annehmen:1:A4 annehmen:1:A1 kaufenPerKnopf:1:L1 zurueckgeben:1:L1", "Aufrufe")
calls, antworten = {}, {}
T.ok(not tu(mit, "annehmen", "gibtsnicht"), "unbekannte Karte"); T.eq(antworten[1], "hw_pgs_msg_weg", "veraltet")
T.ok(not tu(mit, "annehmen", "A5"), "gesperrte Karte"); T.eq(antworten[2], "hw_pg_passt_tiere", "Grund der Karte")
T.ok(not tu(mit, "kaufen", "A1"), "Kaufen gibt es an diesem Angebot nicht")
T.eq(#calls, 0, "nichts ausgefuehrt")
PG.annehmen = function() return false, "hw_pg_msg_abbruch_zahl", "3" end
antworten = {}
T.ok(not tu(mit, "annehmen", "A1"), "Logik lehnt ab"); T.eq(antworten[1], "hw_pg_msg_abbruch_zahl:3", "Absage mit Wert")
PG.annehmen = nil
antworten = {}
T.ok(not tu(mit, "annehmen", "A1"), "fehlender Lieferant wirft nicht"); T.eq(antworten[1], "hw_pgs_msg_nicht", "Satz dazu")

-- nach jeder Aktion neu senden
PG.annehmen = function() offer.props.titel = "Neu"; offer.props.namen = "Neu"; return true end
HW.net.setState("pg", 1)
local rev = HW.net.states.pg[1].rev
tu(mit, "annehmen", "A1")
T.eq(HW.net.states.pg[1].rev, rev + 1, "Zustand nach der Aktion neu")
offer.props.namen = "Noch neuer"
tu(mit, "oeffnen", nil)
T.eq(HW.net.states.pg[1].rev, rev + 2, "beim Oeffnen frisch gerechnet")

-- Zuschuss: die Kennung der Karte wird zur Fahrzeug-Kennung
local gefragt
PG.p8Antrag = function(farmId, uid) gefragt = uid return true end
tu(mit, "p8_beantragen", "p8:veh42")
T.eq(gefragt, "veh42", "p8:<uid>")
