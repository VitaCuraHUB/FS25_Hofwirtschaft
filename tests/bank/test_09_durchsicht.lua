-- Bank: Befunde der Durchsicht vom 20.12.2026 (dist/durchsicht-finanzierung.md), behoben in 0.3.94.
-- Je Befund der Ausloeser aus der Durchsicht als Test.
local B, R, F, mgr, f1, st
local XML = "data/vehicles/test/traktor.xml"
local TEUER = "data/vehicles/test/drescher.xml"
local function setup(o)
    reloadMod(o or {})
    Stub.start()
    B, R, F, mgr, f1 = HWBank, HWBankRegeln, HWBank.finanz, Bank.mgr(), Bank.farm(1)
    HW.settings.setOn("B4", false)
    Bank.ohneEinfuehrung()
    g_storeManager.items[XML] = { xmlFilename = XML, price = 100000, name = "Testtraktor", species = "vehicle" }
    g_storeManager.items[TEUER] = { xmlFilename = TEUER, price = 1500000, name = "Drescher", species = "vehicle" }
    st = B.hof(1)
    st.monate, st.schnitt = 6, 100000000
end
local function aktion(farmId, name, args, conn) return HW.net.runAction("bank", name, args or {}, farmId, false, conn) end
local function meldung(conn)
    for i = #conn.sent, 1, -1 do if conn.sent[i].className == "HWNoticeEvent" then return conn.sent[i].event.textKey end end
end
local function hatMeldung(conn, key)
    for _, pk in ipairs(conn.sent) do if pk.className == "HWNoticeEvent" and pk.event.textKey == key then return true end end
    return false
end

-- ------------------------------------------------------------------ S4: ungueltige Zahlen
setup()
T.eq(HW.codec.decode("nnan;"), nil, "S4: der Kodierer nimmt 'nan' nicht als Zahl")
T.eq(HW.codec.decode("ninf;"), nil, "S4: und 'inf' auch nicht")
T.eq(HW.codec.decode("t1;s6:betrag:nnan;"), nil, "S4: auch nicht in einer Tabelle")
T.eq(HW.codec.decode("n12.5;"), 12.5, "gueltige Zahlen bleiben")
f1.money = 500000
aktion(1, "fz_antrag", { xml = XML, anzahlung = 0, monate = 60 })
local rest0 = st.fz[1].rest
T.ok(not F.sonder(1, st.fz[1].id, 0 / 0), "S4: Sondertilgung mit ungueltiger Zahl wird abgelehnt")
T.ok(not F.sonder(1, st.fz[1].id, math.huge), "S4: und mit unendlich auch")
T.ok(not F.sonder(1, st.fz[1].id, "viel"), "S4: und mit Text")
T.eq(st.fz[1].rest, rest0, "S4: die Restsumme bleibt")
T.eq(f1.money, 500000, "S4: nichts gebucht")

-- ------------------------------------------------------------------ M4: Buchung scheitert -> Schuld bleibt
local buchen = HW.money.book
HW.money.book = function() return 0 end
T.ok(not F.sonder(1, st.fz[1].id, 10000), "M4: Sondertilgung ohne Buchung zaehlt nicht")
T.eq(st.fz[1].rest, rest0, "M4: Restsumme unveraendert")
local zahl = #st.fz
T.ok(aktion(1, "fz_antrag", { xml = XML, anzahlung = 20, monate = 60 }) ~= nil, "M4: Antrag mit Anzahlung, Buchung scheitert")
T.eq(#st.fz, zahl, "M4: ohne gebuchte Anzahlung keine Finanzierung")
local letztes = g_currentMission.vehicleSystem.vehicles[#g_currentMission.vehicleSystem.vehicles]
T.ok(letztes.deleted, "M4: das bereitgestellte Fahrzeug wird zurueckgenommen")
T.ok(T.logHas("Fahrzeug zurueckgenommen"), "M4: steht im Log")
Stub.nextMonth(1)
T.eq(st.fz[1].rest, rest0, "M4: Rate ohne Buchung senkt die Restsumme nicht"); T.eq(st.fz[1].gezahlt, 0, "M4: und zaehlt nicht als gezahlt")
HW.money.book = buchen

-- ------------------------------------------------------------------ M5: kein Bonus fuers sofortige Abloesen
setup()
f1.money = 500000
aktion(1, "fz_antrag", { xml = XML, anzahlung = 0, monate = 12 })
local s0 = st.score
T.ok(F.abloesen(1, st.fz[1].id), "sofort abloesen geht")
T.eq(st.score, s0, "M5: aber ohne gezahlte Raten gibt es keinen Bonus")
T.eq(#st.fz, 0, "Finanzierung beendet")

-- ------------------------------------------------------------------ S5: Grenzen
setup()
f1.money = 5000000
local c = Stub.newConnection(1, false)
T.ok(not aktion(1, "fz_antrag", { xml = TEUER, anzahlung = 0, monate = 84 }), "S5: ueber dem Hoechstbetrag je Fahrzeug: abgelehnt")
T.eq(meldung(c), "hw_bank_fin_gross", "S5: mit Grund")
T.ok(aktion(1, "fz_antrag", { xml = TEUER, anzahlung = 50, monate = 84 }), "S5: mit 50 % Anzahlung passt es (750.000)")
T.ok(aktion(1, "fz_antrag", { xml = TEUER, anzahlung = 50, monate = 84 }), "S5: ein zweites (Summe 1.500.000)")
T.ok(aktion(1, "fz_antrag", { xml = TEUER, anzahlung = 50, monate = 84 }), "S5: ein drittes (Summe 2.250.000)")
T.ok(not aktion(1, "fz_antrag", { xml = TEUER, anzahlung = 50, monate = 84 }), "S5: das vierte sprengt die Summengrenze")
T.eq(meldung(c), "hw_bank_fin_summe", "S5: mit Grund"); T.eq(#st.fz, 3, "S5: nichts angelegt")
-- neuer Kunde: Mindestanzahlung, nur eine Finanzierung
setup()
st.monate, st.schnitt = 0, 0
f1.money = 500000
c = Stub.newConnection(1, false)
T.ok(not aktion(1, "fz_antrag", { xml = XML, anzahlung = 0, monate = 24 }), "S5: Hof ohne Einnahmen-Historie, 0 % Anzahlung: abgelehnt")
T.eq(meldung(c), "hw_bank_fin_neu", "S5: Grund: neuer Kunde")
T.ok(not aktion(1, "fz_antrag", { xml = XML, anzahlung = 20, monate = 24 }), "S5: 20 % reichen auch nicht")
T.ok(aktion(1, "fz_antrag", { xml = XML, anzahlung = 30, monate = 24 }), "S5: mit 30 % Anzahlung geht die erste")
T.ok(not aktion(1, "fz_antrag", { xml = XML, anzahlung = 50, monate = 24 }), "ab 0.3.97: eine zweite so grosse scheitert an der Haushaltsrechnung fuer neue Kunden (Raten zusammen zu hoch)")
T.eq(meldung(c), "hw_bank_fin_nein_neu_raten", "mit eigenem Grund")
-- Einfuehrungsphase zaehlt wie neuer Kunde
setup()
HW.settings.introStart["B9"] = HW.month()
f1.money = 500000
T.ok(HW.intro("B9"), "Einfuehrungsphase laeuft")
T.ok(not aktion(1, "fz_antrag", { xml = XML, anzahlung = 0, monate = 24 }), "S5: in der Einfuehrungsphase nicht ohne Anzahlung")
T.ok(aktion(1, "fz_antrag", { xml = XML, anzahlung = 30, monate = 24 }), "S5: mit Mindestanzahlung ja")
-- offene Raten: Mahnung, dann Sperre
setup()
f1.money = 500000
c = Stub.newConnection(1, false)
aktion(1, "fz_antrag", { xml = XML, anzahlung = 0, monate = 24 })
local f = st.fz[1]
f1.money = 10
Stub.nextMonth(1)
T.eq(f.offen, 1, "S5: erste offene Rate"); T.ok(not st.sperre, "noch keine Sperre")
f1.money = 10
Stub.nextMonth(1)
T.eq(f.offen, 2, "S5: zweite offene Rate"); T.ok(hatMeldung(c, "hw_bank_fin_mahnung"), "S5: Mahnung an den Hof")
f1.money = 500000
T.ok(not aktion(1, "fz_antrag", { xml = XML, anzahlung = 50, monate = 24 }), "S5: mit zwei offenen Raten keine neue Finanzierung")
T.eq(meldung(c), "hw_bank_fin_nein_mahnung", "S5: mit Grund")
f1.money = 10
Stub.nextMonth(1)
T.eq(f.offen, 3, "S5: dritte offene Rate"); T.ok(st.sperre, "S5: Kreditsperre"); T.ok(hatMeldung(c, "hw_bank_fin_sperre"), "S5: Meldung an den Hof")
T.ok(T.logHas("Kreditsperre (drei Raten"), "S5: steht im Log")
f1.money = 500000
Stub.nextMonth(1)
T.eq(f.offen, 0, "S5: Rate bezahlt: nichts mehr offen")
Stub.nextMonth(1)
T.ok(not st.sperre, "S5: danach hebt die Bank die Sperre auf")
-- offen uebersteht Speichern und Laden
f.offen = 2
local uidOffen = f.uid
Stub.save()
reloadMod{ keepFiles = true }
g_storeManager.items[XML] = { xmlFilename = XML, price = 100000, name = "Testtraktor" }
local vOffen = Stub.vehicle(1, XML, 100000); vOffen.uniqueId = uidOffen
Stub.start()
Bank.farm(1)
T.eq((HWBank.hof(1).fz or {})[1] ~= nil and HWBank.hof(1).fz[1].offen, 2, "S5: offene Raten stehen im Spielstand")

-- ------------------------------------------------------------------ S6: Hof-Recht und Serverregeln
setup()
f1.money = 500000
local ohne = Stub.newConnection(1, false)
ohne.verboten = { buyVehicle = true, transferMoney = true }
T.ok(not aktion(1, "fz_antrag", { xml = XML, anzahlung = 0, monate = 24 }, ohne), "S6: ohne Recht 'Fahrzeuge kaufen' keine Finanzierung")
T.eq(meldung(ohne), "hw_bank_fin_recht", "S6: mit Grund"); T.eq(#(st.fz or {}), 0, "S6: nichts angelegt")
local mit = Stub.newConnection(1, false)
T.ok(aktion(1, "fz_antrag", { xml = XML, anzahlung = 0, monate = 24 }, mit), "S6: mit Recht geht es")
local rest1 = st.fz[1].rest
T.ok(not aktion(1, "fz_sonder", { id = st.fz[1].id, betrag = 5000 }, ohne), "S6: Sondertilgung ohne Recht 'Geld ueberweisen': abgelehnt")
T.ok(not aktion(1, "fz_abloesen", { id = st.fz[1].id }, ohne), "S6: Abloesen ohne das Recht: abgelehnt")
T.eq(st.fz[1].rest, rest1, "S6: Restsumme unveraendert"); T.eq(meldung(ohne), "hw_bank_fin_recht_geld", "S6: mit Grund")
T.ok(aktion(1, "fz_sonder", { id = st.fz[1].id, betrag = 5000 }, mit), "S6: mit Recht geht die Sondertilgung")
Stub.permThrows = true
T.ok(HW.net.hasPermission(mit, 1, "BUY_VEHICLE"), "S6: wirft die Abfrage des Spiels, wird nicht blockiert")
T.ok(T.logHas("Abfrage wirft"), "S6: aber es steht im Log")
Stub.permThrows = false
-- ServerRules: nur gelesen
local modus, verboten = "block", { [TEUER] = true }
_G.FS25_ServerRules = { ServerRulesRoles = {
    getRoleOfFarm = function(farmId) return farmId == 1 and { id = "klein" } or nil end,
    canBuy = function(role, item) return not verboten[item.xmlFilename] end,
    getMode = function() return modus end } }
f1.money = 5000000
T.ok(not aktion(1, "fz_antrag", { xml = TEUER, anzahlung = 50, monate = 84 }, mit), "S6: Serverregeln sperren den Kauf: auch keine Finanzierung")
T.eq(meldung(mit), "hw_bank_fin_regeln", "S6: mit Grund")
T.ok(aktion(1, "fz_antrag", { xml = XML, anzahlung = 0, monate = 24 }, mit), "S6: erlaubtes Fahrzeug geht")
modus = "warn"
T.ok(HW.vehicles.rulesAllow(1, g_storeManager.items[TEUER]), "S6: im Warn-Modus sperrt ServerRules nicht - wir auch nicht")
modus = "block"
T.ok(HW.vehicles.rulesAllow(2, g_storeManager.items[TEUER]), "S6: Hof ohne Rolle: erlaubt")
_G.FS25_ServerRules = { ServerRulesRoles = {} }
T.ok(not HW.vehicles.rulesAllow(1, g_storeManager.items[XML]), "S6: ServerRules geladen, Regeln nicht lesbar: lieber ablehnen")
_G.FS25_ServerRules = { ServerRulesRoles = { getRoleOfFarm = function() error("kaputt") end, canBuy = function() return true end } }
T.ok(not HW.vehicles.rulesAllow(1, g_storeManager.items[XML]), "S6: Regelabfrage wirft: ablehnen")
_G.FS25_ServerRules = nil
T.ok(HW.vehicles.rulesAllow(1, g_storeManager.items[TEUER]), "S6: ohne ServerRules keine Einschraenkung")

-- ------------------------------------------------------------------ M9: Ausstattung pruefen
setup()
f1.money = 500000
g_storeManager.items[XML].configurations = { motor = { {}, {}, {} } }
-- ab 0.3.95: Unbekanntes wird weggelassen; kostet es Geld, weicht der Preis vom gezeigten ab -> Ablehnung mit Grund
local cM = Stub.newConnection(1, false)
T.ok(not aktion(1, "fz_antrag", { xml = XML, anzahlung = 0, monate = 24, cfg = { motor = 9, extra = 2500 }, preis = 150000 }, cM), "M9: Ausstattung ausserhalb des Bereichs und anderer Preis gezeigt: abgelehnt")
T.eq(meldung(cM), "hw_bank_fin_geaendert", "M9: Grund: Angebot hat sich geaendert")
T.ok(not aktion(1, "fz_antrag", { xml = XML, anzahlung = 0, monate = 24, cfg = { extra = 2500 }, preis = 102500 }, cM), "M9: unbekannte Ausstattung, die Geld kostet: Server rechnet ohne sie -> abgelehnt")
T.ok(T.logHas("weggelassen: extra"), "M9: steht im Log")
T.ok(not aktion(1, "fz_antrag", { xml = XML, anzahlung = 0, monate = 24, cfg = { motor = "2" } }), "M9: Text statt Zahl: abgelehnt")
T.ok(not aktion(1, "fz_antrag", { xml = XML, anzahlung = 0, monate = 24, cfg = { motor = 1.5 } }), "M9: krumme Zahl: abgelehnt")
T.eq(#(st.fz or {}), 0, "M9: nichts angelegt")
T.ok(aktion(1, "fz_antrag", { xml = XML, anzahlung = 0, monate = 24, cfg = { motor = 2 } }), "M9: gueltige Ausstattung geht")
local preisFn = StoreItemUtil.getDefaultPrice
StoreItemUtil.getDefaultPrice = function() error("Preis kaputt") end
T.eq(HW.vehicles.priceOf(XML, { motor = 2 }, true), nil, "M9: wirft die Preisberechnung, gibt es keinen Rueckfall auf den Grundpreis")
T.eq(HW.vehicles.priceOf(XML, { motor = 2 }), 100000, "ohne 'streng' (Vorschau auf dem Spieler-PC) bleibt der Rueckfall")
StoreItemUtil.getDefaultPrice = preisFn

-- ------------------------------------------------------------------ M3: gezeigte Rate weicht ab
T.ok(not aktion(1, "fz_antrag", { xml = XML, anzahlung = 0, monate = 24, cfg = { motor = 2 }, preis = st.fz[1].preis, rate = 1 }), "M3: gezeigte Rate stimmt nicht mit dem Server: abgelehnt")
T.ok(T.logHas("Angebot weicht ab"), "M3: steht im Log")
local a = F.angebot(st.fz[1].preis, 0, 24, (F.parameter(1)))
T.ok(aktion(1, "fz_antrag", { xml = XML, anzahlung = 0, monate = 24, cfg = { motor = 2 }, preis = st.fz[1].preis, rate = a.rate }), "M3: stimmen Preis und Rate, geht der Antrag durch")

-- ------------------------------------------------------------------ M2 und S2: Verkauf mit Faktor, Ablehnung richtig gebaut
setup()
f1.money = 500000
aktion(1, "fz_antrag", { xml = XML, anzahlung = 0, monate = 60 })
local veh = g_currentMission.vehicleSystem.vehicles[1]
veh.sellPrice = 80000
f1.money = 0
T.eq(HW.vehicles.sellMultiplier({ multiplier = 1.2 }), 1.2, "M2: Faktor des Direktverkaufs")
T.eq(HW.vehicles.sellMultiplier({ multiplier = 5 }), 1, "M2: zu grosser Faktor zaehlt als 1")
T.eq(HW.vehicles.sellMultiplier({ multiplier = 0 / 0 }), 1, "M2: ungueltiger Faktor zaehlt als 1")
T.eq(HW.vehicles.sellMultiplier({}), 1, "M2: ohne Faktor 1")
T.eq(HW.vehicles.sellEstimate(veh, { multiplier = 1.2 }), 96000, "M2: Erloes am Haendler = Preis mal Faktor")
local kunde = Stub.newConnection(1, false)
Stub.log = {}
SellVehicleEvent.new(veh, 96000, 1.2, true):run(kunde)       -- Restsumme 100.000, Erloes 96.000, Konto 0 -> es fehlen 4.000
T.eq(T.count(Stub.log, "sell orig"), 0, "Verkauf abgelehnt")
local nein, antwort
for _, pk in ipairs(kunde.sent) do
    if pk.className == "HWNoticeEvent" and pk.event.textKey == "hw_bank_fin_verkauf_nein" then nein = HW.codec.decode(pk.event.argText) end
    if pk.event.antwort then antwort = pk.event end
end
T.eq(nein[2].geld, 96000, "M2: die Meldung rechnet mit dem Erloes am Haendler"); T.eq(nein[3].geld, 4000, "M2: es fehlen 4.000, nicht 20.000")
T.ok(antwort ~= nil, "S2: der Spieler-PC bekommt eine Antwort auf den abgelehnten Verkauf")
T.ok(antwort.state == SellVehicleEvent.SELL_NO_PERMISSION and antwort.sellPrice == 0 and antwort.isDirectSell == true and antwort.isOwned ~= nil and antwort.ownerFarmId == 1,
    "S2: mit allen fuenf Werten (Zustand, Preis, Direktverkauf, Eigentum, Hof)")
T.ok(not T.logHas("nicht sendbar"), "S2: das Senden wirft nicht")
f1.money = 4000
SellVehicleEvent.new(veh, 96000, 1.2, true):run(kunde)
T.eq(T.count(Stub.log, "sell orig"), 1, "M2: mit dem Faktor reicht es genau - Verkauf laeuft")
T.eq(#st.fz, 0, "Finanzierung beendet")

-- ------------------------------------------------------------------ M1, M6, S3: Sicht auf dem Spieler-PC
setup()
f1.money = 500000
aktion(1, "fz_antrag", { xml = XML, anzahlung = 0, monate = 60 })
aktion(1, "fz_antrag", { xml = XML, anzahlung = 50, monate = 24 })
local raten, restSumme = st.fz[1].rate + st.fz[2].rate, st.fz[1].rest + st.fz[2].rest
T.eq(B.sicht(1).fzRaten, raten, "M1: Summe der Raten in der Sicht des Servers"); T.eq(B.sicht(1).fzRest, restSumme, "M6: Summe der Restschulden")
Stub.nextMonth(1)
T.eq(st.netto[HW.month()], R.round(f1.money - F.restSumme(1)), "M6: die Restschuld zaehlt im Nettostand des Hofs")
raten, restSumme = st.fz[1].rate + st.fz[2].rate, st.fz[1].rest + st.fz[2].rest
local v1 = g_currentMission.vehicleSystem.vehicles[1]
local oid1, rest1b = v1.objectId, st.fz[1].rest
local c3 = Stub.newConnection(1, false)
B.sende(1)
HW.net.states.bank[1] = nil
HW.net.setState("bank", 1)
local paket
for _, pk in ipairs(c3.sent) do if pk.className == "HWStateEvent" and pk.event.modulId == "bank" then paket = pk end end
T.ok(paket ~= nil, "Abgleich geht an den Hof")
-- Umbau in der Werkstatt: neue Objekt-Nummer -> der Minuten-Takt zieht die Sicht nach
v1.objectId = 999
local vorher = #c3.sent
HW.modules.bank.onMinute()
T.ok(#c3.sent > vorher, "S3: nach einem Umbau (neue Objekt-Nummer) geht die Sicht neu raus")
vorher = #c3.sent
HW.modules.bank.onMinute()
T.eq(#c3.sent, vorher, "S3: ohne Aenderung geht nichts ueber die Leitung")
v1.objectId = oid1
WIRE9 = paket
reloadMod{ server = false, dedicated = false }
Stub.start()
Bank.ohneEinfuehrung()
Stub.deliver(WIRE9, Stub.serverConnection)
T.eq(HWBank.client[1].fzRaten, raten, "M1: der Spieler-PC kennt die Summe der Finanzierungsraten")
T.eq(HWBank.ratenBestand(1, Bank.mgr().repository), raten, "M1: und rechnet sie bei der Haushaltspruefung fuer Hofkredite mit")
T.eq(HWBank.client[1].fzRest, restSumme, "M6: und die Summe der Restschulden")
-- S3: Fahrzeug auf dem Spieler-PC hat KEINE uniqueId, nur die Objekt-Nummer
local vc = Stub.vehicle(1, XML, 100000)
vc.uniqueId, vc.objectId, vc.sellPrice = nil, oid1, 90000
g_farmManager:getFarmById(1).money = 50000
local info = HWBank.finanz.verkaufFenster(vc, 90000)
T.ok(info ~= nil, "S3: der Spieler-PC findet die Finanzierung ueber die Objekt-Nummer")
T.ok(info.erlaubt and string.find(info.text, tostring(rest1b) .. " EUR", 1, true) ~= nil, "S3: mit der richtigen Restsumme")
info = HWBank.finanz.verkaufFenster(vc, 108000)
T.ok(string.find(info.text, "108000 EUR", 1, true) ~= nil, "M2: das Fenster zeigt den Erloes mit Faktor")
local fremd = Stub.vehicle(1, XML, 100000); fremd.uniqueId, fremd.objectId = nil, 12345
T.eq(HWBank.finanz.verkaufFenster(fremd, 1), nil, "S3: anderes Fahrzeug: kein Fenster")
-- der ganze Weg: Verkauf am Haendler -> Fenster rechnet mit Faktor -> Ja -> Ereignis geht raus
Stub.toServer, Stub.dialog = {}, nil
g_client:getServerConnection():sendEvent(SellVehicleEvent.new(vc, 108000, 1.2, true))
T.ok(Stub.dialog ~= nil and string.find(Stub.dialog.text, "108000 EUR", 1, true) ~= nil, "M2: Bestaetigungsfenster mit dem Erloes am Haendler")
T.ok(T.logHas("Verkauf abgefangen: Kennung nil, Objekt-Nr " .. oid1), "S3: Diagnosezeile im Client-Log")
T.ok(T.logHas("Finanzierung gefunden"), "S3: mit dem Ergebnis der Suche")
-- M8: ein zweiter Verkauf im selben Augenblick wartet, bis der erste beantwortet ist
local ersterDialog = Stub.dialog
local zweites = Stub.vehicle(1, XML, 100000); zweites.uniqueId, zweites.objectId = nil, oid1
g_client:getServerConnection():sendEvent(SellVehicleEvent.new(zweites, 1, 1, false))
T.eq(Stub.dialog, ersterDialog, "M8: das erste Fenster bleibt stehen")
T.eq(#Stub.toServer, 0, "M8: noch nichts gesendet")
ersterDialog.cb(true)
T.eq(#Stub.toServer, 1, "M8: Ja zum ersten: der erste Verkauf geht raus")
T.ok(Stub.dialog ~= ersterDialog, "M8: danach kommt das Fenster fuer den zweiten")
Stub.dialog.cb(false)
T.eq(#Stub.toServer, 1, "M8: Nein zum zweiten: nichts weiter gesendet")
T.ok(not HW.vehicles.confirmOpen, "M8: danach ist die Schlange leer")
g_client:getServerConnection():sendEvent(SellVehicleEvent.new(fremd, 1, 1, false))
T.eq(#Stub.toServer, 2, "ein nicht finanziertes Fahrzeug geht weiter ohne Fenster raus")
