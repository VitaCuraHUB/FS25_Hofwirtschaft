-- Bank: Gruenderdarlehen mit Etappen (BankDarlehen.lua). Geprueft wird die Mechanik mit TESTDATEN, nicht die
-- vorlaeufigen Zahlen aus BankPakete.lua: Waehlen, Pruef-Funktionen, Etappen, Nachfrist, jede Folge, Schutz des
-- Geldes, Speichern, zweiter Hof, Rechte, Mitspieler, Texte.
local B, D, V, A, st, f1, conn, briefe, ueberwiesen

local function testPakete()
    return {
        { id = "klein", betrag = 100000, sofort = 100, zins = 1.0, pause = 3, laufzeit = 60, etappen = { alle = {
            { nach = 6, k = { { id = "maschinen", wert = 50000 } }, nein = { { art = "strafe", betrag = 10000 } },
                nachfrist = { monate = 2, ab = 80 } } } } },
        { id = "mittel", betrag = 200000, sofort = 50, zins = 2.0, pause = 3, laufzeit = 60, schwerpunkte = { "acker", "lohn" },
            etappen = {
                acker = {
                    { nach = 6, frueh = true, k = { { id = "hektar", wert = 2 } }, ok = { auszahlung = 50 } },
                    { nach = 6, k = { { id = "hektar", wert = 4 } }, ok = { zins = -1 }, nein = { { art = "zins", plus = 2 } } },
                },
                lohn = {
                    { nach = 4, k = { { id = "auftraege", wert = 2 }, { id = "umsatz", wert = 20000 },
                        { id = "umsatz", quelle = "auftraege", wert = 5000 } }, ok = { auszahlung = 25 },
                        nein = { { art = "sperre" } } },
                    { nach = 8, k = { { id = "restschuld", wert = 1 } }, ok = { auszahlung = 25 }, nein = { { art = "faellig", anteil = 50 } } },
                },
            } },
        { id = "gross", betrag = 300000, sofort = 100, zins = 2.0, pause = 0, laufzeit = 60, etappen = { alle = {
            { nach = 3, k = { { id = "eigenkapital", wert = 100000000 } }, nein = { { art = "verwertung", anteil = 100 } } } } } },
    }
end

local function setup(o)
    o = o or {}
    reloadMod{ keepFiles = o.keepFiles }
    g_currentMission.missionInfo.isValid = o.welt == "alt"
    for _, farm in ipairs(g_farmManager.farms) do farm.players = { { uniqueUserId = farm.farmId == 1 and "spieler-a" or "spieler-b" } } end
    if not o.keepFiles then VFS = {} end
    ueberwiesen = 0
    TransferMoneyEvent = { run = function() ueberwiesen = ueberwiesen + 1 end }
    g_farmManager.getFarmByUserId = function() return Bank.farm(1) end
    g_currentMission.placeableSystem = { placeables = {} }
    g_currentMission.vehicleSystem.vehicles = {}
    g_currentMission.animalSystem = { getTypeByIndex = function(_, i) return { name = ({ "COW", "PIG", "SHEEP", "CHICKEN" })[i] } end }
    local felder, besitz = {}, {}
    for i = 1, 40 do felder[i] = { id = i, areaInHa = 0.5, price = 30000 } end
    g_farmlandManager = { besitz = besitz, getFarmlands = function() return felder end,
        getFarmlandOwner = function(_, id) return besitz[id] or 0 end }
    Stub.start()
    B, D, V, A, f1 = HWBank, HWBank.darlehen, HWBank.verzug, HWBank.akte, Bank.farm(1)
    if not o.echt then B.PAKETE = testPakete() end
    g_currentMission.vehicleSystem.vehicles = {}
    HWBankBonitaet.zufall = function() return 0 end
    HW.settings.setOn("B4", false)
    Bank.ohneEinfuehrung()
    st = B.hof(1)
    if not o.keepFiles then f1.money = 100000 end
    conn = Stub.newConnection(1, false)
    briefe = {}
    local orig = B.post.brief
    B.post.brief = function(farmId, s, zelle) briefe[#briefe + 1] = zelle; return orig(farmId, s, zelle) end
end

local function meldung(key, c)
    c = c or conn
    for i = #c.sent, 1, -1 do
        local pk = c.sent[i]
        if pk.className == "HWNoticeEvent" and pk.event.textKey == key then return HW.codec.decode(pk.event.argText) or {} end
    end
    return nil
end
local function brief(key)
    for _, z in ipairs(briefe) do
        if z.key == key then return z end
    end
    return nil
end
local function waehle(paket, sp, c) return D.waehlen(1, { paket = paket, schwerpunkt = sp }, c or conn) end
local function darl() return st.gruend.d end
local function vertrag()
    for _, f in ipairs(st.fz) do
        if f.gr == 1 then return f end
    end
end
local function strafe()
    for _, f in ipairs(st.fz) do
        if f.gr ~= 1 and (f.plan or 0) == 1 then return f end
    end
end
local function land(ha)
    for i = 1, 40 do g_farmlandManager.besitz[i] = i <= ha * 2 and 1 or nil end
end
local function gebaeude(o, farmId)
    o.ownerFarmId = farmId or 1
    o.getSellPrice = o.getSellPrice or function() return 0 end
    table.insert(g_currentMission.placeableSystem.placeables, o)
    return o
end
local function stall(art, zahl, farmId)
    local o = gebaeude({ spec_husbandryAnimals = {} }, farmId)
    function o:getAnimalTypeIndex() return art end
    function o:getNumOfAnimals() return zahl end
    return o
end
local function fabrik(an)
    return gebaeude({ spec_productionPoint = { productionPoint = { activeProductions = an and { { id = "x" } } or {} } } })
end
local function maschine(wert, id, farmId)
    local v = { configFileName = "data/vehicles/test/m.xml", ownerFarmId = farmId or 1, uniqueId = id, price = wert }
    function v:getSellPrice() return wert end
    function v:getOwnerFarmId() return self.ownerFarmId end
    function v:getName() return id end
    table.insert(g_currentMission.vehicleSystem.vehicles, v)
    return v
end
local function verkaufe(betrag, statistik)
    g_currentMission:addMoney(betrag, 1, MoneyType.register(statistik, statistik), true, true)
end
-- n aktive Monate, je Monat "umsatz" Ernteerloes
local function monate(n, umsatz)
    for _ = 1, n do
        if umsatz ~= nil and umsatz > 0 then Bank.einnahme(1, umsatz) end
        Stub.nextMonth(1)
    end
end
local function wert(k) return (D.messen(1, st, darl() or { u = {}, q = {} }, k)) end

-- alles, was der Abschnitt und die Bankpost zeigen, als Text
local function alleTexte()
    local out = {}
    for _, z in ipairs(D.zeilen(1)) do
        if z.text then out[#out + 1] = HW.menu.cell(z.text) .. " : " .. HW.menu.cell(z.w) end
        if z[1] then out[#out + 1] = HW.menu.cell(z[1]) .. " | " .. HW.menu.cell(z[2]) .. " | " .. HW.menu.cell(z[3]) end
        for _, r in ipairs(z.zeilen or {}) do out[#out + 1] = HW.menu.cell(r.text) .. " : " .. HW.menu.cell(r.w) end
        for _, k in ipairs(z.aktionen or {}) do out[#out + 1] = HW.menu.cell(k.titel) .. " " .. HW.menu.cell(k.folge) end
    end
    for _, zelle in ipairs(briefe) do
        if tostring(zelle.key):find("hw_bank_gr_", 1, true) then out[#out + 1] = HW.menu.cell(zelle) end
    end
    return table.concat(out, "\n")
end
local function sauber(was)
    local t = alleTexte()
    T.ok(t ~= "" and t:find("%%[sd]") == nil and t:find("hw_bank_", 1, true) == nil, was .. ": " .. t)
end

-- ------------------------------------------------------------------ Auswahl aus den Daten
setup()
local z = D.zeilen(1)
T.eq(#z, 4, "Hinweiszeile und drei Pakete")
T.eq(z[2][1][1].geld, 100000, "Betrag aus den Daten")
T.eq(z[2].aktionen[1].wahl, nil, "ohne Schwerpunkte keine Frage"); T.eq(z[3].aktionen[1].wahl[1].name, "schwerpunkt", "sonst wird gefragt")
T.ok(z[2].aktionen[1].confirm, "mit Rueckfrage"); T.eq(z[2][2][1], 6, "Ziel nach 6 Monaten")
sauber("Auswahl")

-- ------------------------------------------------------------------ Waehlen: Rechte, Eingaben, einmalig, alter Hof
local gast = Stub.newConnection(1, false)
local leiter = HW.net.isFarmManager
HW.net.isFarmManager = function(c) return c ~= gast end
T.ok(not waehle("klein", nil, gast), "kein Hofleiter: nein"); T.ok(meldung("hw_bankv_hk_nur_leiter", gast) ~= nil, "und er erfaehrt warum")
T.eq(f1.money, 100000, "kein Geld")
HW.net.isFarmManager = leiter
T.ok(not waehle("riesig"), "unbekanntes Paket"); T.ok(not waehle("mittel", "milch"), "unbekannter Schwerpunkt"); T.ok(not waehle("mittel"), "ohne Schwerpunkt nicht")
T.ok(waehle("klein"), "gewaehlt")
T.eq(f1.money, 200000, "Betrag auf dem Konto"); T.eq(vertrag().pause, 3, "Pause aus den Daten"); T.eq(vertrag().monate, 60, "Laufzeit")
T.eq(vertrag().zins100, math.floor((B.basisZins(Bank.mgr()) + 1) * 100 + 0.5), "Zinsaufschlag aus den Daten")
T.ok(not waehle("klein"), "nur einmal"); T.eq(#st.fz, 1, "ein Vertrag")
T.eq(B.finanz.restSumme(1), 100000, "zaehlt als Schuld")
local l = A.lage(1, st, Bank.mgr(), HW.month())
T.eq(l.vertraege[#l.vertraege].rest, 100000, "auch bei der naechsten Kreditpruefung")
setup()
st.gruend.aktiv = 12
T.ok(not waehle("klein"), "nach dem Gruenderjahr nicht mehr"); T.eq(#D.zeilen(1), 0, "nicht angezeigt")
setup({ welt = "alt" })
T.eq(#D.zeilen(1), 0, "bestehender Hof bekommt nichts"); T.ok(not waehle("klein"), "auch der Server sagt nein"); T.eq(f1.money, 100000, "kein Geld")

-- ------------------------------------------------------------------ Pruef-Funktionen
setup()
maschine(30000, "eigen"); maschine(20000, "finanziert"); maschine(99000, "fremd", 2)
local miete = maschine(50000, "miete"); miete.propertyState = 2
VehiclePropertyState = VehiclePropertyState or { OWNED = 1 }
miete.propertyState = VehiclePropertyState.OWNED + 1
st.fz = { { id = 9, uid = "finanziert", rest = 15000, rate = 500, zins100 = 500 } }
T.eq(wert({ id = "maschinen" }), 50000, "eigene samt finanzierten, ohne Miete und fremde")
T.eq(wert({ id = "maschinen", ohneFinanzierte = true }), 30000, "wahlweise ohne finanzierte")
local _, davon = D.maschinen(1, st); T.eq(davon, 20000, "finanzierte getrennt ausweisbar")
land(3); T.eq(wert({ id = "hektar" }), 3, "eigene Hektar")
stall(1, 12); stall(2, 40); stall(4, 50); stall(2, 500, 2)
T.eq(wert({ id = "tiere", art = "COW" }), 12, "Tiere je Art"); T.eq(wert({ id = "tiere", art = "PIG" }), 40, "nur eigene Staelle")
T.eq(wert({ id = "tierpunkte" }), 45, "Schwein 1, Huhn 0,1, Kuehe nicht")
T.eq(wert({ id = "staelle", art = "COW" }), 1, "Kuhstall"); T.eq(wert({ id = "staelle", art = "KLEIN" }), 2, "kleine Staelle")
fabrik(true); fabrik(false)
T.eq(wert({ id = "fabriken" }), 1, "laufende Fabriken"); T.eq(wert({ id = "fabrikenBesitz" }), 2, "eigene Fabriken")
T.eq(wert({ id = "restschuld" }), 15000, "Restschuld")
T.eq(wert({ id = "eigenkapital" }), 100000 + 6 * 30000 + 50000 - 15000, "Konto, Land, Maschinen minus Schuld")
local _, ok = D.messen(1, st, {}, { id = "restschuld", wert = 20000 }); T.ok(ok, "Restschuld: hoechstens")
_, ok = D.messen(1, st, {}, { id = "restschuld", wert = 10000 }); T.ok(not ok, "zu viel")
T.eq(select(2, D.messen(1, st, {}, { id = "gibtsNicht", wert = 0 })), false, "unbekanntes Kriterium gilt nie als erfuellt")

-- ------------------------------------------------------------------ Umsatz je Quelle, Auftraege
setup()
T.ok(waehle("mittel", "lohn"), "Lohnbetrieb")
for _ = 1, 3 do verkaufe(2000, "missionIncome"); verkaufe(1000, "soldProducts"); monate(1, 5000) end
T.eq(darl().auftraege, 3, "Auftraege gezaehlt")
T.eq(wert({ id = "umsatz", quelle = "auftraege" }), 6000, "Quelle Auftraege"); T.eq(wert({ id = "umsatz", quelle = "produkte" }), 3000, "Quelle Produkte")
T.eq(wert({ id = "umsatz", quelle = "ernte" }), 15000, "Quelle Ernte")
T.ok(wert({ id = "umsatz" }) >= 15000, "Umsatz gesamt: " .. wert({ id = "umsatz" }))
for _, e in ipairs(darl().et) do e.nach = 100 end
monate(12, 0)
T.eq(wert({ id = "umsatz", quelle = "auftraege" }), 0, "nur die letzten 12 aktiven Monate")

-- ------------------------------------------------------------------ Etappen: fruehe Auszahlung, Ziel mit Zinsbonus
setup()
T.ok(waehle("mittel", "acker"), "Ackerbau")
T.eq(f1.money, 200000, "die Haelfte sofort")
monate(1); T.eq(vertrag().betrag, 100000, "ohne Land nichts weiter")
land(2); monate(1)
T.eq(vertrag().betrag, 200000, "frueh erfuellt: zweiter Teil"); T.ok(brief("hw_bank_gr_post_teil2") ~= nil, "Bankpost")
monate(1); T.eq(vertrag().betrag, 200000, "nur einmal")
land(4)
local satz = vertrag().zins100
monate(2); T.eq(darl().et[2].s, "offen", "ein Ziel zaehlt erst am Stichtag")
monate(1)
T.eq(darl().et[2].s, "ok", "am Stichtag geschafft"); T.eq(vertrag().zins100, satz - 100, "Zins gesenkt")
T.eq(darl().stand, "fertig", "keine Etappe mehr offen"); T.ok(meldung("hw_bank_gr_ok") ~= nil, "Glueckwunsch")
sauber("geschafft")

-- ------------------------------------------------------------------ Folge: hoeherer Zins; Erinnerungen
setup()
T.ok(waehle("mittel", "acker"), "Ackerbau")
satz = vertrag().zins100
monate(3); T.ok(brief("hw_bank_gr_post_erinnerung") ~= nil, "Erinnerung bei halber Zeit"); sauber("laufend")
monate(3)
T.eq(darl().et[2].s, "verfehlt", "verfehlt"); T.eq(vertrag().zins100, satz + 200, "Zins zwei Punkte hoeher")
T.eq(darl().et[1].s, "verfehlt", "zweiter Teil verfallen"); T.eq(vertrag().betrag, 100000, "nichts nachgezahlt")
T.ok(meldung("hw_bank_gr_verfehlt") ~= nil, "Meldung"); sauber("verfehlt")

-- ------------------------------------------------------------------ Nachfrist einmal, dann Strafe; drei Kriterien
setup()
T.ok(waehle("klein"), "klein")
maschine(42000, "m1")
monate(6)
T.eq(darl().et[1].s, "nachfrist", "84 %: Nachfrist"); sauber("Nachfrist")
maschine(8000, "m2")
monate(2); T.eq(darl().et[1].s, "ok", "in der Nachfrist geschafft"); T.eq(strafe(), nil, "keine Strafe")
setup()
T.ok(waehle("klein"), "klein"); maschine(42000, "m1")
monate(7); f1.money = 200000; monate(1)
T.eq(darl().et[1].s, "verfehlt", "keine zweite Nachfrist"); T.eq(strafe(), nil, "Strafe bezahlt, Vertrag weg")
T.ok(f1.money < 190000, "10.000 und eine Rate vom Konto: " .. f1.money); T.eq(V.rueckSumme(st), 0, "kein Rueckstand")
setup()
T.ok(waehle("klein"), "klein")
monate(5); f1.money = 0; monate(1)
T.eq(darl().et[1].s, "verfehlt", "unter 80 %: gleich verfehlt")
T.ok(strafe() ~= nil and strafe().rueck >= 10000, "ohne Geld wird die Strafe Rueckstand")
monate(5); T.ok((st.mahn.stufe or 0) >= 3, "die Mahnleiter laeuft: " .. tostring(st.mahn.stufe))
f1.money = 500000; monate(1); T.eq(V.rueckSumme(st), 0, "mit Geld ist alles wieder gutzumachen")

-- ------------------------------------------------------------------ Folgen: Sperre der Auszahlung, sofort faellig
setup()
T.ok(waehle("mittel", "lohn"), "Lohnbetrieb")
monate(4)
T.eq(darl().et[1].s, "verfehlt", "Etappe 1 verfehlt"); T.ok(darl().sperre, "keine Auszahlung mehr")
monate(1); f1.money = 500000
local rest = vertrag().rest
monate(3)
T.eq(darl().et[2].s, "verfehlt", "Etappe 2 verfehlt")
T.ok(vertrag().rest < rest * 0.55, "die Haelfte ist sofort faellig und eingezogen: " .. vertrag().rest .. " von " .. rest)
setup()
T.ok(waehle("mittel", "lohn"), "Lohnbetrieb")
for _ = 1, 2 do verkaufe(3000, "missionIncome") end
monate(4, 6000)
T.eq(darl().et[1].s, "ok", "alle drei Kriterien: erfuellt"); T.eq(vertrag().betrag, 150000, "Auszahlung 25 %")
sauber("Etappe 1 geschafft")

-- ------------------------------------------------------------------ Folge: Verwertung ueber das Verzugsverfahren
setup()
T.ok(waehle("gross"), "gross")
f1.money = 1000
monate(3)
T.eq(darl().et[1].s, "verfehlt", "verfehlt"); T.eq(vertrag(), nil, "Schuld ganz abgebucht")
T.ok(f1.money < -250000, "das Konto ist im Minus: " .. f1.money)
monate(3); T.ok((st.mahn.stufe or 0) >= 2, "Verzugsverfahren laeuft: " .. tostring(st.mahn.stufe))

-- ------------------------------------------------------------------ Monate ohne Spieler zaehlen nicht; verlassener Hof
setup()
T.ok(waehle("klein"), "klein")
monate(2)
Bank.farm(1).players = {}
g_currentMission.connectionsToPlayer = {}
Stub.nextMonth(8)
T.eq(darl().aktiv, 2, "nur gespielte Monate"); T.eq(strafe(), nil, "keine Folgen ohne Spieler")

-- ------------------------------------------------------------------ Geld nicht wegschieben
setup()
T.ok(waehle("klein"), "klein")
local vomSpieler = { getIsServer = function() return false end, userId = 7 }
TransferMoneyEvent.run({ amount = 150000 }, vomSpieler)
T.eq(ueberwiesen, 0, "200.000 Konto, 100.000 Schuld: 150.000 gehen nicht")
TransferMoneyEvent.run({ amount = 90000 }, vomSpieler); T.eq(ueberwiesen, 1, "was darueber liegt, geht")
darl().stand = "fertig"
TransferMoneyEvent.run({ amount = 200000 }, vomSpieler); T.eq(ueberwiesen, 2, "danach frei")

-- ------------------------------------------------------------------ vorzeitig zurueckzahlen: erst nach 12 aktiven Monaten
setup()
B.PAKETE[1].etappen.alle[1].nach = 24
T.ok(waehle("klein"), "klein")
f1.money = 500000
T.ok(not B.finanz.abloesen(1, vertrag().id, conn), "im ersten Jahr nicht ganz"); T.ok(meldung("hw_bank_gr_erst_12") ~= nil, "mit Grund")
T.ok(B.finanz.sonder(1, vertrag().id, 10000, conn), "ein Teil geht"); T.eq(darl().stand, "offen", "Ziel bleibt")
monate(12, 1000)
T.ok(B.finanz.abloesen(1, vertrag().id, conn), "nach 12 aktiven Monaten ja")
T.eq(darl().stand, "frei", "keine Etappen mehr")
monate(14, 1000); T.eq(strafe(), nil, "keine Strafe"); sauber("abgeloest")

-- ------------------------------------------------------------------ Speichern und Laden mittendrin
setup()
T.ok(waehle("mittel", "lohn"), "Lohnbetrieb")
verkaufe(3000, "missionIncome")
monate(2, 2000)
local vorher = { rest = vertrag().rest, umsatz = wert({ id = "umsatz" }), aktiv = darl().aktiv }
Stub.save()
setup({ keepFiles = true, welt = "alt" })
T.ok(darl().paket == "mittel" and darl().sp == "lohn" and darl().aktiv == vorher.aktiv and darl().auftraege == 1, "Darlehen geladen")
T.eq(wert({ id = "umsatz" }), vorher.umsatz, "Umsatzreihe"); T.eq(#darl().et, 2, "Etappen"); T.eq(#darl().et[1].k, 3, "Kriterien")
T.eq(darl().et[1].nein[1].art, "sperre", "Folgen")
T.ok(vertrag() ~= nil and vertrag().rest == vorher.rest, "Vertrag bleibt Gruenderdarlehen")
T.ok(B.gruenderKonten["d:spieler-a"] == true or B.gruenderKonten["spieler-a"] == true, "Spieler gemerkt")
monate(8)      -- die Attrappe stellt nach dem Laden die Uhr zurueck: die ersten Monate laufen nicht
T.eq(darl().et[1].s, "verfehlt", "Stichtag nach dem Laden")

-- ------------------------------------------------------------------ spaetere Datenaenderung aendert laufende Vertraege nicht
setup()
T.ok(waehle("klein"), "klein")
B.PAKETE[1].etappen.alle[1].k[1].wert = 1
T.eq(darl().et[1].k[1].wert, 50000, "beim Waehlen kopiert")

-- ------------------------------------------------------------------ zweiter Hof
setup()
T.ok(waehle("mittel", "acker"), "Hof 1")
local st2 = B.hof(2)
local c2 = Stub.newConnection(2, false)
T.ok(D.waehlen(2, { paket = "klein" }, c2), "Hof 2 waehlt fuer sich"); T.eq(#st2.fz, 1, "eigener Vertrag"); T.eq(#st.fz, 1, "Hof 1 unveraendert")

-- ------------------------------------------------------------------ Hofdarlehen: 50.000 im Gruenderjahr statt 25.000
local function antrag(betrag) return B.hk.entscheide(1, st, 1, betrag, 60) end
setup()
Bank.ohneGebuehr()
T.eq(antrag(50000).art, "zusage", "neuer Hof ohne Einnahmen: 50.000")
T.eq(antrag(100000).art == "zusage", false, "aber nicht 100.000")
setup({ welt = "alt" })
local r = antrag(50000)
T.ok(r.art ~= "zusage" and (r.art == "nein" or r.betrag <= 25000), "bestehender Hof wie bisher: " .. r.art .. " " .. tostring(r.betrag))
setup()
T.ok(B.hk.antrag(1, { zweck = 1, betrag = 50000, jahre = 5 }, conn), "Antrag"); T.ok(B.hk.annehmen(1, conn, {}), "ausgezahlt")
local x = B.finanz.entscheide(1, st, { preis = 45000, wert = 38000, xml = "x" }, 20, 48)
T.ok(x.art ~= "zusage", "nicht beides voll: Trecker danach nicht mehr")

-- ------------------------------------------------------------------ die echten Daten sind vollstaendig (ohne Zahlen zu pruefen)
setup({ echt = true })
T.eq(#D.zeilen(1), #B.PAKETE + 1, "alle Pakete werden angeboten")
sauber("echte Auswahl")
for _, def in ipairs(B.PAKETE) do
    for _, sp in ipairs(def.schwerpunkte or { "alle" }) do
        setup({ echt = true })
        T.ok(waehle(def.id, sp), "waehlbar: " .. def.id .. " " .. sp)
        T.ok(#darl().et > 0, "hat Etappen")
        for _, e in ipairs(darl().et) do
            T.ok(#e.k >= 1 and #e.k <= 3, "ein bis drei Kriterien")
            for _, k in ipairs(e.k) do T.ok(D.KRITERIEN[k.id] ~= nil, "Kriterium bekannt: " .. tostring(k.id)) end
        end
        sauber("echter Stand " .. def.id .. " " .. sp)
    end
end

-- ------------------------------------------------------------------ Netz: der Mitspieler sieht den Fortschritt
setup()
T.ok(waehle("klein"), "klein")
conn.sent = {}
Stub.nextMonth(1)
local paket = nil
for _, p in ipairs(conn.sent) do
    if p.className == "HWStateEvent" and p.event.modulId == "menu" then paket = p end
end
T.ok(paket ~= nil, "Menue geht an den Mitspieler")
GR24_PAKET = paket
reloadMod{ server = false }
Stub.start()
Stub.deliver(GR24_PAKET, Stub.serverConnection)
local text = {}
local function sammle(v)
    if type(v) == "string" then text[#text + 1] = v
    elseif type(v) == "table" then for _, y in pairs(v) do sammle(y) end end
end
sammle(HW.menu.get(1))
T.ok(string.find(table.concat(text, "|"), "hw_bank_gr_k_maschinen", 1, true) ~= nil
    or string.find(table.concat(text, "|"), "Eigene Maschinen", 1, true) ~= nil, "Fortschritt beim Mitspieler sichtbar")
