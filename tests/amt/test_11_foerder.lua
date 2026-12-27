-- Amt: Gebaeudezuschuss Regel 2 (Konzept Foerderung), Meldung beim Bau, Rueckforderung, Karten; Altzusagen unveraendert
local RTG, GS, conn, NOTES

local function setup(o)
    reloadMod(o or {})
    Stub.amt.bauEreignisse()
    Stub.start()
    Stub.amt.useLoop()
    Stub.amt.endIntro()
    Stub.amt.setMonth(39)                  -- Maerz Jahr 3
    Stub.amt.setLand(1, 1)
    RTG = g_currentMission.RedTape.GrantSystem
    GS = Stub.RT.RTGrantSystem
    NOTES = {}
    local origNotify, origSammel, origTo = HW.notify, HW.sammel, HW.notifyTo
    HW.notify = function(farmId, stufe, key, ...)
        NOTES[#NOTES + 1] = { key = key, stufe = stufe, args = { ... }, farm = farmId }
        return origNotify(farmId, stufe, key, ...)
    end
    HW.sammel = function(farmId, key, ...)
        NOTES[#NOTES + 1] = { key = key, stufe = "sammel", args = { ... }, farm = farmId }
        return origSammel(farmId, key, ...)
    end
    HW.notifyTo = function(c, farmId, stufe, key, ...)
        NOTES[#NOTES + 1] = { key = key, stufe = stufe, args = { ... }, farm = farmId, an = c }
        return origTo(c, farmId, stufe, key, ...)
    end
    conn = Stub.newConnection(1, false)
    g_farmManager:getFarmById(1).money = 144000
    g_storeManager.items["stall.xml"] = { name = "Schafstall", categoryName = "ANIMALPENS" }
    g_storeManager.items["stall2.xml"] = { name = "Kleiner Stall", categoryName = "ANIMALPENS" }
    g_storeManager.items["zaun.xml"] = { name = "Zaun", categoryName = "FENCES" }
end

local function geld() return g_farmManager:getFarmById(1).money end
local function apply(price, xml)
    local ev = Stub.RT.RTGrantApplicationEvent.new(1, xml or "stall.xml", price or 97000)
    ev:run(conn)
    return ev.grantId
end
local function note(key)
    local n, zahl = nil, 0
    for _, x in ipairs(NOTES) do if x.key == key then n, zahl = x, zahl + 1 end end
    return n, zahl
end
local function bauen(uid, xml, preis)
    local p = Stub.amt.gebaeude(uid, xml or "stall.xml", preis or 97000)
    BuyPlaceableEvent.onPlaceableBoughtCallback({}, p, PlaceableLoadingState.OK)
    return p
end
local function verkaufe(p, voll, abgelehnt)
    SellPlaceableEvent.run({ placeable = p, forFullPrice = voll, abgelehnt = abgelehnt }, conn)
end
local function zusage(price)
    local id = apply(price)
    Stub.nextMonth(2)
    return id
end

-- ------------------------------------------------------------------ RedTapes Werte zur Laufzeit
setup()
T.eq(GS.MIN_PRICE_FOR_GRANT, 50000, "Mindestpreis ueberschrieben"); T.eq(GS.APPLICATION_COST, 0, "keine Gebuehr")
T.eq(GS.COOLDOWN_PERIOD_MONTHS, 3, "Pause 3 Monate")
HW.settings.on["A3"] = false
HW.amt.foerder.schalter()
T.eq(GS.MIN_PRICE_FOR_GRANT, 80000, "A3 aus: RedTapes Wert zurueck"); T.eq(GS.APPLICATION_COST, 500, "Gebuehr zurueck")
HW.settings.on["A3"] = true
HW.amt.foerder.schalter()
HW.call("amt", "teardown", HW.ctx("amt"))
T.eq(GS.MIN_PRICE_FOR_GRANT, 80000, "Abbau: RedTapes Wert zurueck"); T.eq(GS.COOLDOWN_PERIOD_MONTHS, 6, "Pause zurueck")

-- Spieler-PC: auch dort ueberschrieben (der Knopf im Baumenue prueft lokal)
setup({ server = false, dedicated = false })
T.eq(GS.MIN_PRICE_FOR_GRANT, 50000, "Spieler-PC: Mindestpreis")

-- ------------------------------------------------------------------ Antrag, Antwort nach 2 Monaten
setup()
local id = apply(97000)
local g = RTG.grants[id]
T.eq(geld(), 144000, "keine Antragsgebuehr")
T.eq(g.assessmentMonth, 41, "Antwort nach 2 Monaten")
T.eq(HW.amt.S.grants[id].regel, 2, "Regel 2 gemerkt"); T.eq(HW.amt.S.grants[id].betrag, 33950, "35 % von 97.000")
local n = note("hw_amtf_antrag")
T.ok(n ~= nil and n.an == conn, "persoenliche Antwort an den Antragsteller")
local satz = HW.net.formatNotice("hw_amtf_antrag", n.args)
T.ok(string.find(satz, "Antwort Anfang Mai", 1, true) ~= nil and string.find(satz, "33950", 1, true) ~= nil, "Text: " .. satz)
Stub.rtLog = {}
Stub.nextMonth(1)
T.eq(g.status, 1, "nach einem Monat noch offen")
Stub.nextMonth(1)
T.eq(g.status, 2, "nach 2 Monaten zugesagt"); T.eq(g.amount, 33950, "Betrag wie beim Antrag")
T.eq(T.count(Stub.rtLog, "rt-wuerfel:" .. id), 0, "kein Wuerfel")
T.eq(HW.amt.S.grants[id].verfall, 53, "12 Monate Zeit")
T.ok(note("hw_amtf_zusage") ~= nil, "Zusage gemeldet")

-- zu klein, und ein zweiter Antrag waehrend der Zusage
local id2 = apply(120000, "stall2.xml")
T.eq(RTG.grants[id2], nil, "Zusage offen: kein zweiter Antrag")
T.ok(note("hw_amtf_antrag_zusage") ~= nil, "mit Grund")
setup()
T.eq(RTG.grants[apply(49000)], nil, "unter 50.000 kein Antrag"); T.ok(note("hw_amtf_antrag_klein") ~= nil, "mit Grund")

-- mit Feld 0 ha und Verlustwurf trotzdem sicher: nur die zwei Pflichtpunkte
setup()
Stub.amt.setLand(1, 0)
g_farmManager:getFarmById(1).money = 24250
id = zusage(97000)
T.eq(RTG.grants[id].status, 2, "25 % Eigenanteil genuegen, keine Feldflaeche")

-- Eigenanteil fehlt: Nachfrist, dann Ablehnung; RedTape darf dazwischen nicht wuerfeln
setup()
g_farmManager:getFarmById(1).money = 20000
Stub.amt.assessmentDelay = 0
id = apply(97000)
Stub.rtLog = {}
Stub.nextMonth(2)
T.eq(RTG.grants[id].status, 1, "Nachfrist"); T.eq(HW.amt.S.grants[id].nachfristBis, 42, "ein Monat")
T.ok(note("hw_amt_nachfrist_warnung") ~= nil, "gemeldet")
Stub.nextMonth(1)
T.eq(RTG.grants[id].status, 3, "abgelehnt"); T.ok(note("hw_amtf_abgelehnt") ~= nil, "gemeldet")
T.eq(T.count(Stub.rtLog, "rt-wuerfel:" .. id), 0, "RTs Wuerfel nie")
Stub.amt.assessmentDelay = nil

-- ------------------------------------------------------------------ Bau: Meldung oben, an den Hof
setup()
id = zusage(97000)
local vor = geld()
bauen("P1")
T.eq(geld() - vor, 33950, "RedTape zahlt")
local m, zahl = note("hw_amtf_gezahlt")
T.eq(zahl, 1, "eine Meldung"); T.eq(m.stufe, "hinweis", "oben am Bildschirm"); T.eq(m.farm, 1, "an den Hof")
T.eq(HW.net.formatNotice("hw_amtf_gezahlt", m.args), "Zuschuss gezahlt: Schafstall, 33950 EUR sind auf dem Hofkonto.", "Text")
T.eq(HW.amt.S.gebaut.P1.betrag, 33950, "Gebaeude gemerkt"); T.eq(HW.amt.S.gebaut.P1.monat, 41, "Monat")
NOTES = {}
bauen("P2")
T.eq(#NOTES, 0, "zweiter Bau ohne Zusage: still")

-- anderes Modell, Zaun, abgelaufen
setup()
zusage(97000)
bauen("Z", "zaun.xml", 3000)
T.eq(note("hw_amtf_anderes"), nil, "Zaun: still"); T.eq(note("hw_amtf_abgelaufen"), nil, "Zaun: still")
bauen("P3", "stall2.xml", 90000)
m = note("hw_amtf_anderes")
T.eq(HW.net.formatNotice("hw_amtf_anderes", m.args), "Kein Zuschuss: Die Zusage gilt nur für Schafstall, gebaut wurde Kleiner Stall.", "warum")
Stub.nextMonth(12)
T.ok(note("hw_amt_zusage_verfallen") ~= nil, "nach 12 Monaten verfallen")
bauen("P4")
m = note("hw_amtf_abgelaufen")
T.eq(HW.net.formatNotice("hw_amtf_abgelaufen", m.args), "Kein Zuschuss für Schafstall: Die Zusage ist abgelaufen.", "warum")
T.eq(note("hw_amtf_gezahlt"), nil, "nichts gezahlt")

-- ------------------------------------------------------------------ Rueckforderung
local function gefoerdert()
    setup()
    zusage(97000)
    local p = bauen("P1")
    NOTES = {}
    return p
end
local p = gefoerdert()
local vor = geld()
verkaufe(p, false)
T.eq(geld() - vor, 48500 - 33950, "sofort im selben Monat ohne Rueckgaengig: ganzer Zuschuss (0 Monate gehalten)")
T.eq(HW.amt.S.gebaut.P1.zurueck, true, "als zurueckgezahlt gemerkt")

p = gefoerdert()
Stub.nextMonth(6)
vor = geld()
verkaufe(p, false)
T.eq(geld() - vor, 48500 - 25463, "nach 6 Monaten: 18/24 zurueck")
m = note("hw_amtf_zurueck")
T.ok(m ~= nil and m.args[2].geld == 25463, "gemeldet")

p = gefoerdert()
Stub.nextMonth(1)
vor = geld()
verkaufe(p, true)
T.eq(geld() - vor, 97000 - 33950, "Rueckgaengig (voller Preis): ganzer Zuschuss")

p = gefoerdert()
vor = geld()
verkaufe(p, false, true)
T.eq(geld(), vor, "abgelehnter Verkauf: nichts"); T.ok(HW.amt.S.gebaut.P1 ~= nil, "Eintrag bleibt")

p = gefoerdert()
Stub.nextMonth(24)
T.eq(HW.amt.S.gebaut.P1, nil, "nach 24 Monaten vergessen")
vor = geld()
verkaufe(p, false)
T.eq(geld() - vor, 48500, "danach nichts zurueck")

p = gefoerdert()
vor = geld()
verkaufe(Stub.amt.gebaeude("FREMD", "stall.xml", 97000), false)
T.eq(geld() - vor, 48500, "anderes Gebaeude: nichts zurueck")

-- ------------------------------------------------------------------ Speichern und Laden
setup()
zusage(97000)
bauen("P1")
HW.amt.S.abgelaufen[1] = { farm = 1, xml = "stall2.xml", monat = 41 }
local idn = "X"
HW.amt.S.grants[idn] = { farm = 1, nachfristBis = 0, offen = {}, zusage = 0, verfall = 0, regel = 2, betrag = 17500 }
local h = createXMLFile("x", "amt.xml", "amt")
HW.amt.onSave(h, "amt")
HW.amt.S.reset()
HW.amt.onLoad(h, "amt", 1)
T.eq(HW.amt.S.gebaut.P1.betrag, 33950, "Gebaeude geladen"); T.eq(HW.amt.S.gebaut.P1.xml, "stall.xml", "xml")
T.eq(HW.amt.S.abgelaufen[1].xml, "stall2.xml", "abgelaufene Zusage geladen")
T.eq(HW.amt.S.grants.X.regel, 2, "Regel geladen"); T.eq(HW.amt.S.grants.X.betrag, 17500, "Betrag geladen")

-- Antwortmonat geht an den Spieler-PC (RedTape wuerfelt ihn dort selbst)
setup()
id = apply(97000)
local enc = HW.amt.encodeState(1)
RTG.grants[id].assessmentMonth = 45
local alt = HW.isServer
HW.isServer = function() return false end
HW.amt.applyState(1, enc)
HW.isServer = alt
T.eq(RTG.grants[id].assessmentMonth, 41, "Spieler-PC: Antwortmonat vom Server")

-- ------------------------------------------------------------------ Karten
setup()
local k = AMT.bauKarten(1)
T.eq(#k, 1, "nur die Erklaerkarte"); T.eq(k[1].id, "bau:info", "id"); T.eq(k[1].sorte, "gebaeude", "Sorte")
T.eq(k[1].reiter, "zuschuss", "Reiter"); T.eq(k[1].status, "neu", "beantragbar")
id = apply(97000)
k = AMT.bauKarten(1)
T.eq(#k, 2, "plus Antrag"); T.eq(k[1].status, "gesperrt", "solange ein Antrag laeuft")
T.eq(k[2].id, "bau:" .. id, "id"); T.eq(k[2].status, "wartet", "wartet"); T.eq(k[2].bild, "stall.xml", "Bild")
T.eq(k[2].bis[1].monat, 41, "Antwortmonat"); T.eq(k[2].bekommst[1].geld, 33950, "Betrag")
Stub.nextMonth(2)
k = AMT.bauKarten(1)
T.eq(k[2].status, "zugesagt", "zugesagt"); T.eq(k[2].bis[1].monat, 52, "bauen bis")
bauen("P1")
k = AMT.bauKarten(1)
T.eq(k[2].status, "gezahlt", "gezahlt"); T.eq(k[2].bis[1].monat, 64, "behalten bis")
for _, karte in ipairs(k) do
    for _, feld in ipairs({ "von", "titel", "bekommst", "tust", "bis", "ende" }) do
        local text = HW.menu.cell(karte[feld])
        T.ok(text ~= "" and string.find(text, "hw_amtf_", 1, true) == nil and string.find(text, "%s", 1, true) == nil,
            "Karte " .. karte.id .. " " .. feld .. ": " .. text)
    end
    T.eq(#karte.knoepfe, 0, "keine Knoepfe")
end
T.ok(HW.codec.decode(HW.codec.encode(k)) ~= nil, "Karten reisen ueber den Codec")
T.eq(#AMT.bauKarten(2), 1, "anderer Hof: nur die Erklaerung")

-- ------------------------------------------------------------------ Altantrag und Altzusage: nach der alten Regel
setup()
g_farmManager:getFarmById(1).money = 500000
Stub.amt.setLand(1, 8)
local neu = HW.amt.foerder.neu
Stub.amt.alteRegel()
local zufall = HW.amt.grants.zufall
HW.amt.grants.zufall = function(_, salz) return salz == "bau" and 0.01 or 0.5 end
vor = geld()
id = apply(120000, "buildings/halle.xml")
T.eq(vor - geld(), 500, "alt: mit Gebuehr beantragt")
HW.amt.foerder.neu = neu
HW.amt.foerder.schalter()
Stub.nextMonth(2)
T.eq(RTG.grants[id].status, 1, "alt: nicht nach 2 Monaten")
Stub.nextMonth(1)
T.eq(RTG.grants[id].status, 2, "alt: Zusage zur alten Zeit"); T.eq(RTG.grants[id].amount, 39000, "alter Satz")
T.eq(HW.amt.S.grants[id].verfall, 48, "alt: 6 Monate")
HW.amt.grants.zufall = zufall
NOTES = {}
local pa = bauen("A1", "buildings/halle.xml", 120000)
m = note("hw_amtf_gezahlt")
T.ok(m ~= nil, "Meldung auch fuer alte Zusagen")
T.eq(HW.amt.S.gebaut.A1, nil, "alte Zusage: keine Rueckforderung")
vor = geld()
verkaufe(pa, false)
T.eq(geld() - vor, 60000, "Verkauf wie frueher")
