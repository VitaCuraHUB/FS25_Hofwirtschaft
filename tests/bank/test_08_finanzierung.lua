-- Bank: Fahrzeugfinanzierung im Kauffenster (ab 0.3.91, Vorgaben Alex 20.12.2026)
-- Die Bank bezahlt den Haendler: vom Konto geht nur die Anzahlung, spaeter die Raten. Zins aus Anzahlung, Laufzeit
-- und Bonitaet. Sondertilgung senkt die Restsumme (Rate bleibt, Laufzeit sinkt). Verkauf nur, wenn die Restsumme gedeckt ist.
local B, R, F, mgr, f1, st
local XML = "data/vehicles/test/traktor.xml"
local function setup(o)
    reloadMod(o or {})
    Stub.start()
    B, R, F, mgr, f1 = HWBank, HWBankRegeln, HWBank.finanz, Bank.mgr(), Bank.farm(1)
    HW.settings.setOn("B4", false)
    Bank.ohneEinfuehrung()
    g_storeManager.items[XML] = { xmlFilename = XML, price = 100000, name = "Testtraktor", species = "vehicle" }
    st = B.hof(1)
    -- die Bank kennt den Hof als besten Kunden (hier geht es um den Ablauf; die Regeln pruefen test_12 und test_13)
    Bank.kunde(1, 1000000, 4)
    Bank.ohneGebuehr()
end
loadFileFn(MOD_ROOT .. "tests/bank/kauf_attrappe.lua")
local function aktion(farmId, name, args, conn) return AktionMitKauf(farmId, name, args, conn) end
local function gebucht(stat)
    local s = 0
    for _, b in ipairs(f1.booked) do if b.stat == stat then s = s + b.amount end end
    return s
end

-- ------------------------------------------------------------------ Rechnen
setup()
T.eq(F.rate(12000, 0, 12), 1000, "ohne Zins: Betrag durch Monate")
local a = { anzahlung = 20000, betrag = 80000, zins = 5.0, rate = F.rate(80000, 5.0, 48) }
a.gesamt = a.anzahlung + select(2, F.plan(a.betrag, a.zins, a.rate))
T.eq(a.rate, 1843, "Monatsrate (Annuitaet, aufgerundet)")
T.ok(a.gesamt > 100000 and a.gesamt < 110000, "Gesamtzahlung = Anzahlung + alle Raten: " .. a.gesamt)
local monate, summe = F.plan(80000, 5.0, 1843)
T.eq(monate, 48, "der Plan geht in 48 Monaten auf"); T.eq(summe, a.gesamt - 20000, "Summe der Raten")
local z, tilg, zahl, rest = F.monatsschritt(80000, 5.0, 1843)
T.eq(z, 333, "Zins des ersten Monats auf die Restsumme"); T.eq(tilg, 1510, "Rest der Rate tilgt"); T.eq(rest, 78490, "neue Restsumme")
T.ok(F.plan(40000, 5.0, 1843) < 24, "halbe Restsumme, gleiche Rate: deutlich kuerzere Laufzeit")
z, tilg, zahl, rest = F.monatsschritt(500, 5.0, 1843)
T.eq(zahl, 502, "letzte Rate: nur noch Rest plus Zins"); T.eq(rest, 0, "danach ist nichts mehr offen")

-- ------------------------------------------------------------------ Antrag: die Bank bezahlt den Haendler
setup()
f1.money = 30000
Stub.income[1] = nil
local conn = Stub.newConnection(1, false)
T.ok(aktion(1, "fz_antrag", { xml = XML, anzahlung = 20, monate = 48, cfg = {} }), "Antrag angenommen")
local list = st.fz
T.eq(#list, 1, "eine laufende Finanzierung")
local f = list[1]
T.eq(f1.money, 10000, "vom Konto geht NUR die Anzahlung (20.000), nicht der Kaufpreis")
T.eq(gebucht("newVehiclesCost"), -100000, "der Haendler bekommt den ganzen Preis (normaler Kauf, die Bank schreibt vorher ihren Teil gut)")
T.eq(f.rest, 80000, "Restsumme = Kaufpreis minus Anzahlung"); T.eq(f.monate, 48, "Laufzeit"); T.ok(f.rate > 1800 and f.rate < 2000, "Rate: " .. f.rate)
T.eq(#g_currentMission.vehicleSystem.vehicles, 1, "das Fahrzeug steht beim Haendler")
local veh = g_currentMission.vehicleSystem.vehicles[1]
T.eq(veh.ownerFarmId, 1, "es gehoert dem Hof"); T.eq(veh.propertyState, VehiclePropertyState.OWNED, "als Eigentum")
T.eq(f.uid, veh.uniqueId, "die Finanzierung ist an dieses Fahrzeug gebunden")
T.eq(mgr.repository:getById(1), nil, "KEIN Kredit bei BankCredit - der Fahrzeugkredit gehoert der Hofwirtschaft")
local ja = false
for _, pk in ipairs(conn.sent) do if pk.className == "HWNoticeEvent" and pk.event.textKey == "hw_bankv_fz_vertrag" then ja = true end end
T.ok(ja, "der Hof erfaehrt: angenommen")
T.eq(B.ratenBestand(1, mgr.repository), f.rate, "die Rate zaehlt bei der Haushaltspruefung fuer Hofkredite mit")

-- Preis kommt vom Server, mit Ausstattung; ein Preis vom Spieler-PC wird nie benutzt
T.ok(not aktion(1, "fz_antrag", { xml = XML, anzahlung = 0, monate = 24, cfg = { extra = 5000 }, preis = 1 }), "gezeigter Preis weicht vom Server ab: abgelehnt")
T.eq(#st.fz, 1, "nichts angelegt")
aktion(1, "fz_antrag", { xml = XML, anzahlung = 0, monate = 24, cfg = { extra = 5000 }, preis = 105000 })
T.eq(st.fz[2].preis, 105000, "Server rechnet den Preis selbst (Listenpreis + Ausstattung)")
T.eq(f1.money, 10000, "0 % Anzahlung: nichts vom Konto")

-- Ablehnungen: nie eine Zahl der Regel
local function letzteMeldung()
    for i = #conn.sent, 1, -1 do if conn.sent[i].className == "HWNoticeEvent" then return conn.sent[i].event.textKey end end
end
T.ok(not aktion(1, "fz_antrag", { xml = XML, anzahlung = 30, monate = 24 }), "Anzahlung nicht gedeckt: abgelehnt")
T.eq(letzteMeldung(), "hw_bank_fin_anzahlung", "Grund: Anzahlung"); T.eq(#st.fz, 2, "nichts angelegt")
T.ok(not aktion(1, "fz_antrag", { xml = "gibts/nicht.xml", anzahlung = 0, monate = 24 }), "unbekanntes Fahrzeug: abgelehnt")
T.ok(not aktion(1, "fz_antrag", { xml = XML, anzahlung = 7, monate = 24 }), "Anzahlung ausserhalb der Stufen: abgelehnt")
T.ok(not aktion(1, "fz_antrag", { xml = XML, anzahlung = 0, monate = 25 }), "Laufzeit ausserhalb der Stufen: abgelehnt")
st.mahn.stufe = 2
T.ok(not aktion(1, "fz_antrag", { xml = XML, anzahlung = 0, monate = 24 }), "Kreditsperre: abgelehnt")
T.eq(Bank.grund(conn), "hw_bank_bon_g_sperre", "Grund ohne Zahl")
st.mahn.stufe = 0
st.bon.stufe = 0
T.ok(not aktion(1, "fz_antrag", { xml = XML, anzahlung = 0, monate = 24 }), "Einstufung kritisch: nichts Groesseres")
T.eq(Bank.grund(conn), "hw_bank_bon_g_kritisch", "Grund: Vorfaelle")
-- verdeckte Haushaltspruefung: Raten gegen Einnahmen
-- KERN 1.2.0 (K7): mit 17.000 im Monat statt 5.000 - darunter laeuft ohnehin nur eine Maschine zur Zeit ("eins")
Bank.kunde(1, 17000, 4)
T.ok(not aktion(1, "fz_antrag", { xml = XML, anzahlung = 0, monate = 12 }), "Haushaltspruefung: Raten zu hoch")
local key, key2 = Bank.grund(conn)
T.ok(key == "hw_bank_bon_g_gross" and (key2 == "hw_bank_bon_g_ausweg_gross" or key2 == "hw_bank_bon_g_raten"), "Ablehnung nennt nur, was man tun kann: " .. tostring(key) .. ", " .. tostring(key2))
local text = g_i18n:getText(key, "FS25_Hofwirtschaft")
T.ok(string.find(text, "%d") == nil, "der Text verraet keine Zahl der Regel")
Bank.kunde(1, 1000000, 4)
-- kein Platz beim Haendler: nichts wird gebucht
Stub.deliverFails = true
local vorher, anzahl = f1.money, #st.fz
aktion(1, "fz_antrag", { xml = XML, anzahlung = 0, monate = 24 })
T.eq(#st.fz, anzahl, "kein Platz: keine Finanzierung"); T.eq(f1.money, vorher, "und keine Buchung")
T.eq(letzteMeldung(), "hw_bankv_fz_kein_kauf", "der Hof erfaehrt den Grund")
Stub.deliverFails = false
T.eq(F.laeuft, nil, "die Bank ist danach wieder frei")

-- ------------------------------------------------------------------ Monatsrate, verpasste Rate, Bonitaet
setup()
f1.money = 50000
aktion(1, "fz_antrag", { xml = XML, anzahlung = 20, monate = 12 })
f = st.fz[1]
local rate, restVor = f.rate, f.rest
f1.booked = {}
Stub.nextMonth(1)
T.eq(gebucht("bankLoanInterest") + gebucht("bankLoanPrincipal"), -rate, "Monatswechsel: genau eine Rate vom Konto")
T.ok(gebucht("bankLoanInterest") < 0, "Zinsanteil als Kreditzins (Betriebsausgabe)")
T.eq(f.rest, restVor + gebucht("bankLoanPrincipal"), "der Tilgungsanteil senkt die Restsumme")
T.eq(f.gezahlt, 1, "eine Rate gezahlt")
-- Konto reicht nicht: Rate faellt aus, Zins laeuft auf, Bonitaet sinkt
f1.money = -9500      -- knapp vor der Linie (10.000 geduldet): die Rate passt nicht mehr
local restVor2 = f.rest
f1.booked = {}
Stub.nextMonth(1)
T.eq(gebucht("bankLoanPrincipal"), 0, "keine Abbuchung jenseits der Linie"); T.ok(f.rueck > 0, "die Rate ist jetzt Rueckstand in Euro")
T.ok(f.rest > restVor2, "der Zins laeuft auf die Restsumme auf")
T.eq(#st.bon.eintraege, 0, "eine geplatzte Rate hinterlaesst keinen Eintrag in der Akte")
T.ok(B.akte.sperre(st), "solange sie offen ist, gibt es aber kein neues Geschaeft")
T.eq(f.verpasst, 1, "vermerkt")
-- zu Ende zahlen: die Finanzierung gilt trotzdem als ordentlich beendet (Mahnungen zaehlen nicht)
f1.money = 500000
Stub.nextMonth(14)
T.eq(#st.fz, 0, "nach der letzten Rate ist die Finanzierung weg")
T.eq(#st.bon.beendet, 3, "in der Akte steht eine weitere beendete Finanzierung (zwei brachte der Testkunde mit)")
-- sauber zu Ende gezahlt: Bonus
setup()
f1.money = 500000
aktion(1, "fz_antrag", { xml = XML, anzahlung = 50, monate = 12 })
Stub.nextMonth(12)
T.eq(#st.fz, 0, "nach zwoelf Monaten abbezahlt")
T.eq(#st.bon.beendet, 3, "sauber abbezahlt steht in der Akte"); T.eq(st.bon.beendet[3].raten, 12, "mit zwoelf gezahlten Raten")
local istDrin = false
for _, key in ipairs(st.bon.saetze) do if key == "hw_bank_akte_beendet" then istDrin = true end end
T.ok(istDrin, "und die Akte sagt es in Worten")

-- ------------------------------------------------------------------ Sondertilgung und Abloesen
setup()
f1.money = 200000
aktion(1, "fz_antrag", { xml = XML, anzahlung = 0, monate = 60 })
f = st.fz[1]
local lzVor = F.plan(f.rest, f.zins100 / 100, f.rate)
local rateVor = f.rate
T.ok(aktion(1, "fz_sonder", { id = f.id, betrag = 25000 }), "Sondertilgung")
T.eq(f.rest, 75000, "Restsumme sinkt um die Sondertilgung"); T.eq(f1.money, 175000, "vom Konto gebucht")
T.eq(f.rate, rateVor, "die Rate bleibt gleich")
T.ok(F.plan(f.rest, f.zins100 / 100, f.rate) < lzVor, "die Laufzeit wird kuerzer")
f1.money = 1000
T.ok(not aktion(1, "fz_sonder", { id = f.id, betrag = 5000 }), "Sondertilgung ohne Geld: abgelehnt"); T.eq(f.rest, 75000, "nichts geaendert")
f1.money = 100000
T.ok(aktion(1, "fz_abloesen", { id = f.id }), "komplett abloesen")
T.eq(#st.fz, 0, "Finanzierung ist weg"); T.eq(f1.money, 25000, "Restsumme vom Konto")
T.ok(not aktion(1, "fz_sonder", { id = 99, betrag = 1000 }), "unbekannte Finanzierung: nichts")

-- ------------------------------------------------------------------ Verkauf nur mit Zustimmung der Bank
setup()
f1.money = 20000
aktion(1, "fz_antrag", { xml = XML, anzahlung = 0, monate = 60 })
f = st.fz[1]
veh = g_currentMission.vehicleSystem.vehicles[1]
veh.sellPrice = 60000                                   -- Erloes 60.000, Restsumme 100.000, Konto 20.000 -> es fehlen 20.000
local c2 = Stub.newConnection(1, false)
Stub.log = {}
SellVehicleEvent.new(veh, 60000):run(c2)
T.eq(T.count(Stub.log, "sell orig"), 0, "Verkauf findet NICHT statt, wenn Erloes und Konto die Restsumme nicht decken")
T.eq(#st.fz, 1, "die Finanzierung laeuft weiter"); T.eq(f1.money, 20000, "nichts gebucht")
local nein
for _, pk in ipairs(c2.sent) do if pk.className == "HWNoticeEvent" and pk.event.textKey == "hw_bank_fin_verkauf_nein" then nein = HW.codec.decode(pk.event.argText) end end
T.ok(nein ~= nil and nein[3].geld == 20000, "die Meldung nennt, wie viel fehlt")
-- genug Geld: Verkauf laeuft, Erloes aufs Konto, Restsumme an die Bank
f1.money = 45000
SellVehicleEvent.new(veh, 60000):run(c2)
T.eq(T.count(Stub.log, "sell orig"), 1, "Verkauf laeuft")
T.eq(#st.fz, 0, "Finanzierung beendet")
T.eq(f1.money, 45000 + 60000 - 100000, "Erloes minus Restsumme: die Differenz kommt vom Konto")
-- nicht finanziertes Fahrzeug: Verkauf wie immer
local frei = Stub.vehicle(1, "x.xml", 10000)
SellVehicleEvent.new(frei, 8000):run(c2)
T.eq(T.count(Stub.log, "sell orig"), 2, "freies Fahrzeug: Verkauf ohne Rueckfrage")
-- Erloes hoeher als die Restsumme: dem Hof bleibt der Rest
setup()
f1.money = 100000
aktion(1, "fz_antrag", { xml = XML, anzahlung = 50, monate = 24 })
veh = g_currentMission.vehicleSystem.vehicles[1]
local m0 = f1.money
SellVehicleEvent.new(veh, 80000):run(nil)
T.eq(f1.money, m0 + 80000 - 50000, "Erloes 80.000, davon 50.000 an die Bank")

-- ------------------------------------------------------------------ Anzeige, Speichern, Abbau
setup()
f1.money = 200000
aktion(1, "fz_antrag", { xml = XML, anzahlung = 20, monate = 36 })
local rows = F.zeilen(1)
T.eq(#rows, 1, "je Finanzierung eine Zeile"); T.ok(rows[1].eintrag, "als eigener Eintrag in der Liste")
T.eq(rows[1].aktionen[1].name, "fz_sonder", "Knopf Sondertilgung"); T.eq(rows[1].aktionen[2].name, "fz_abloesen", "Knopf komplett abloesen")
T.ok(rows[1].aktionen[2].confirm, "Abloesen mit Rueckfrage")
HW.menu.client[1] = HW.codec.decode(HW.menu.encode(1))
local e
for _, x in ipairs(HW.menu.entries(1, "bank", false)) do if string.find(x.titel, "Testtraktor", 1, true) then e = x end end
T.ok(e ~= nil, "Eintrag im Reiter Bank und Vertraege")
T.ok(string.find(e.status, "Rate", 1, true) ~= nil and string.find(e.status, "Monate", 1, true) == nil, "Liste zeigt nur Name und Rate (0.3.95: Zeile war abgeschnitten): " .. tostring(e and e.status))
-- 1.2.0 (T9): ein Wort fuer "was noch offen ist" und die Anrede "ihr" in Fenstern
T.eq(e.rows[1].c1, "Restbetrag", "Detail: Restbetrag"); T.eq(e.rows[1].c2, "80000 EUR", "mit Betrag")
T.eq(#e.actions, 5, "Knoepfe: Sondertilgung, Abloesen, zweimal Bankgespraech, Rueckgabe")
for _, row in ipairs(e.rows) do T.ok(not string.find(row.c1 .. row.c2 .. row.c3, "Missing", 1, true), "kein fehlender Text: " .. row.c1) end
-- 0.3.93: kein roher Platzhalter mehr; Verkaufserloes und Rest als eigene Zeilen mit Betrag in der Spalte
local hatErloes = false
for _, row in ipairs(e.rows) do
    T.ok(not string.find(row.c1 .. row.c2 .. row.c3, "%s", 1, true), "kein Platzhalter im Detail: " .. row.c1)
    if row.c1 == "Verkaufserlös heute etwa" then hatErloes = string.find(row.c2, "EUR", 1, true) ~= nil end
end
T.ok(hatErloes, "Zeile Verkaufserloes mit Betrag")
local themen = {}
for _, x in ipairs(HW.menu.entries(1, "bank", false)) do if x.kopf then themen[#themen + 1] = x.titel end end
T.ok(string.find(table.concat(themen, "|"), "Bank|Fahrzeugfinanzierungen", 1, true) ~= nil, "linke Liste: Thema Bank, dann Fahrzeugfinanzierungen: " .. table.concat(themen, "|"))
local titel = {}
for _, x in ipairs(HW.menu.entries(1, "bank", false)) do if not x.kopf then titel[#titel + 1] = x.titel end end
T.ok(string.find(table.concat(titel, "|"), "Konto und Dispo|Bankpost|Einstufung der Bank|Festgeld|Hofdarlehen", 1, true) ~= nil, "Bank in Themen geteilt: " .. table.concat(titel, "|"))
Stub.save()
local restGespeichert, uid = st.fz[1].rest, st.fz[1].uid
reloadMod{ keepFiles = true }
g_storeManager.items[XML] = { xmlFilename = XML, price = 100000, name = "Testtraktor" }
local v2 = Stub.vehicle(1, XML, 100000); v2.uniqueId = uid
Stub.start()
B, F, f1 = HWBank, HWBank.finanz, Bank.farm(1)
st = B.hof(1)
T.eq(#st.fz, 1, "Finanzierung nach dem Laden da"); T.eq(st.fz[1].rest, restGespeichert, "Restsumme"); T.eq(st.fz[1].uid, uid, "an das Fahrzeug gebunden")
-- Waise: Fahrzeug fehlt (aelteres Backup) - die Schuld bleibt, die Bindung faellt weg
reloadMod{ keepFiles = true }
Stub.start()
st = HWBank.hof(1)
HW.modules.bank.onMinute(); HW.modules.bank.onMinute(); HW.modules.bank.onMinute()
T.eq(st.fz[1].uid, uid, "solange gar keine Fahrzeuge geladen sind, wird nichts geloest")
Stub.vehicle(1, XML, 5)        -- die Fahrzeugliste ist da, das finanzierte fehlt
HW.modules.bank.onMinute(); HW.modules.bank.onMinute()
T.eq(st.fz[1].uid, uid, "erst zweimal nicht gefunden: noch gebunden")
HW.modules.bank.onMinute()
T.eq(#st.fz, 1, "ohne Fahrzeug laeuft der Kredit weiter"); T.eq(st.fz[1].uid, "", "aber ohne Sicherheit")
T.ok(T.logHas("Hof 1, Finanzierung 1"), "die Aufloesung steht im Log")
-- Abbau bucht die Restsumme ab
f1 = Bank.farm(1)
f1.money = 300000
HW.net.runAction("core", "abbau", { "ja" }, 1, true, Stub.newConnection(1, true))
T.eq(#st.fz, 0, "Abbau: keine Finanzierung mehr"); T.eq(f1.money, 300000 - restGespeichert, "Restsumme abgebucht")

-- ------------------------------------------------------------------ Fenster vor dem Verkauf (Client, Vorgabe Alex)
-- Beispiel von Alex: Finanzierung 35.000 offen, das Geraet bringt 25.000 -> 10.000 Differenz vom Konto
setup()
f1.money = 100000
aktion(1, "fz_antrag", { xml = XML, anzahlung = 50, monate = 60 })
st.fz[1].rest = 35000
local conn3 = Stub.newConnection(1, false)
B.sende(1)
local paket
for _, pk in ipairs(conn3.sent) do if pk.className == "HWStateEvent" and pk.event.modulId == "bank" then paket = pk end end
local uidFz = st.fz[1].uid
WIRE = { bank = paket }
reloadMod{ server = false, dedicated = false }
Stub.start()
Bank.ohneEinfuehrung()
Stub.deliver(WIRE.bank, Stub.serverConnection)
T.eq(HWBank.client[1].fz[uidFz].rest, 35000, "der Spieler-PC kennt die Restsumme seiner Finanzierungen")
local fzc = Stub.vehicle(1, XML, 100000); fzc.uniqueId = uidFz; fzc.sellPrice = 25000
local kasse = g_farmManager:getFarmById(1)
kasse.money = 12000
local info = HWBank.finanz.verkaufFenster(fzc)
T.ok(info.erlaubt, "Konto deckt die Differenz: Verkauf moeglich")
for _, teil in ipairs({ "35000 EUR", "25000 EUR", "10000 EUR", "12000 EUR" }) do
    T.ok(string.find(info.text, teil, 1, true) ~= nil, "Fenster nennt " .. teil .. " (Restsumme, Erloes, Differenz, Kontostand)")
end
T.ok(string.find(info.text, "von eurem Konto", 1, true) ~= nil, "und dass die Differenz vom Konto kommt")
kasse.money = 4000
info = HWBank.finanz.verkaufFenster(fzc)
T.ok(not info.erlaubt, "Konto deckt die Differenz nicht: kein Verkauf")
T.ok(string.find(info.text, "fehlen euch 6000 EUR", 1, true) ~= nil, "das Fenster sagt, wie viel fehlt: " .. info.text)
fzc.sellPrice = 50000
info = HWBank.finanz.verkaufFenster(fzc)
T.ok(info.erlaubt and string.find(info.text, "15000 EUR ausgezahlt", 1, true) ~= nil, "Erloes hoeher als die Restsumme: du bekommst den Rest")
T.eq(HWBank.finanz.verkaufFenster(Stub.vehicle(1, XML, 5)), nil, "nicht finanziertes Fahrzeug: kein Fenster")
-- der ganze Weg auf dem Spieler-PC: Verkauf -> Fenster -> Ja -> Ereignis geht zum Server
fzc.sellPrice = 25000; kasse.money = 12000
Stub.toServer = {}; Stub.dialog = nil
g_client:getServerConnection():sendEvent(SellVehicleEvent.new(fzc, 25000))
T.eq(#Stub.toServer, 0, "Verkauf wartet auf die Bestaetigung"); T.ok(Stub.dialog ~= nil, "Fenster ist offen")
Stub.dialog.cb(true)
T.eq(#Stub.toServer, 1, "nach dem Ja geht der Verkauf zum Server (der prueft und bucht)")
