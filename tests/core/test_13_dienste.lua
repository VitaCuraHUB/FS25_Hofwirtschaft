-- Dienste zwischen Modulen (Vertrag v3): Tatsachen, Mahnstufe, Bussgeld-Deckel, Belastungs-Filter, Meldungen,
-- Modul-Schalter, Auswahl im Menue, Leihmaschine kaufen
local P
local function setup(o)
    o = o or {}
    o.afterCore = function() P = Stub.probeModule(o.extra); HW.registerModule(P) end
    reloadMod(o)
    Stub.start()
end

setup()
-- Tatsachen: Vorgabe ohne Lieferant, Wert mit Lieferant, werfender Lieferant, abgeschaltetes Modul
T.eq(HW.dunning.level(1), 0, "ohne Bank-Modul: Mahnstufe 0")
T.eq(HW.facts.get("gibtsnicht", 1, "x"), "x", "unbekannte Tatsache: Vorgabe")
HW.facts.register("probe", "mahnstufe", function(farmId) return farmId == 1 and 2 or 7 end)
T.eq(HW.dunning.level(1), 2, "Mahnstufe vom liefernden Modul"); T.eq(HW.dunning.level(2), 3, "auf 0..3 begrenzt")
HW.facts.register("probe", "kaputt", function() error("wirft") end)
T.eq(HW.facts.get("kaputt", 1, 5), 5, "werfender Lieferant: Vorgabe, kein Fehler")
T.eq(HW.tuev.bestanden(1), false, "ohne Modul rl: keine HU bestanden"); T.eq(HW.tuev.freistellen(1, "v1", 99), false, "ohne rl: keine Freistellung")
T.eq(HW.tuev.freiBis(1, "v1"), nil, "ohne rl: keine Frist")

-- Modul per Einstellung aus: Haken, Monatslauf und Tatsachen ruhen; wieder an: laeuft weiter (lief beim Start)
local admin = Stub.newConnection(1, true)
HW.net.runAction("core", "modul", { "probe", "aus" }, 1, true, admin)
T.eq(HW.moduleStatus.probe, "aus: abgeschaltet", "Modul abgeschaltet")
T.eq(HW.dunning.level(1), 0, "abgeschaltetes Modul liefert keine Tatsache")
Stub.nextMonth()
T.eq(T.count(P.calls, "onMonth:4"), 0, "abgeschaltetes Modul: kein Monatslauf")
HW.net.runAction("core", "modul", { "probe", "an" }, 1, true, admin)
T.eq(HW.moduleStatus.probe, "an", "wieder an")
Stub.nextMonth()
T.eq(T.count(P.calls, "onMonth:5"), 1, "nach dem Einschalten laeuft der naechste Monat")
T.eq(T.count(P.calls, "onMonth:4"), 0, "der Monat, in dem das Modul aus war, wird NICHT nachgebucht")
HW.net.runAction("core", "modul", { "probe", "aus" }, 1, false, admin)
T.eq(HW.moduleStatus.probe, "an", "Modul schalten nur als Admin")
-- Modul beim Start aus: spaeteres Einschalten braucht einen Neustart
setup({ keepFiles = true })
HW.settings.setModule("probe", false)
setup({ keepFiles = true })
T.eq(HW.moduleStatus.probe, "aus: abgeschaltet", "Schalter steht in der Datei und gilt beim Start")
T.eq(T.count(P.calls, "onRegister"), 0, "abgeschaltetes Modul wird nicht angemeldet")
HW.settings.setModule("probe", true)
T.eq(HW.moduleStatus.probe, "aus: Neustart noetig", "Einschalten nach Start-aus: erst nach Neustart")

-- Einfuehrungsphase fuer Tests abschalten
setup()
T.ok(HW.intro("K0"), "Einfuehrung laeuft")
HW.net.runAction("core", "wert", { "core", "introMonate", 0 }, 1, true, Stub.newConnection(1, true))
T.ok(not HW.intro("K0"), "Einfuehrungsphase per Verwaltung abgeschaltet")
T.eq(HW.settings.get("core", "introMonate"), 0, "Wert gesetzt")

-- gemeinsamer Bussgeld-Deckel: WarnAndFine-Bussgelder (rl) und gebuchte Bussgelder teilen sich 25.000
HW.money.registerKind("probe_bussgeld", { stat = "propertyMaintenance", leitplanke = "bussgeld" })
T.eq(HW.money.fineRest(1), 25000, "voller Rest")
HW.money.fineBooked(1, 21000)
T.eq(HW.money.fineRest(1), 4000, "Rest nach fremd gebuchtem Bussgeld")
T.eq(HW.money.book(1, -5000, "probe_bussgeld"), -4000, "Buchung wird auf den gemeinsamen Rest gekuerzt")
T.eq(HW.money.fineRest(1), 0, "Deckel erreicht"); T.eq(HW.money.fineRest(2), 25000, "anderer Hof unberuehrt")

-- Filter auf Belastungen: fremde Buchungen dieser Statistik anpassen, eigene nicht
local farm = g_farmManager:getFarmById(1)
HW.money.registerKind("probe_lohn", { stat = "wagePayment" })
T.ok(HW.money.onCharge("probe", "wagePayment", function(farmId, betrag) return betrag * 2 end), "Filter angemeldet")
local m = farm.money
g_currentMission:addMoney(-100, 1, MoneyType.AI, true, true)
T.eq(farm.money, m - 200, "fremde Belastung wird angepasst")
g_currentMission:addMoney(100, 1, MoneyType.AI, true, true)
T.eq(farm.money, m - 100, "Gutschriften bleiben unberuehrt")
HW.money.book(1, -100, "probe_lohn")
T.eq(farm.money, m - 200, "Buchungen von HW.money.book laufen NICHT durch den Filter")
g_currentMission:addMoney(-50, 1, MoneyType.VEHICLE_RUNNING_COSTS, true, true)
T.eq(farm.money, m - 250, "andere Statistik unberuehrt")
HW.money.onCharge("probe", "wagePayment", function() return 0 end)
g_currentMission:addMoney(-100, 1, MoneyType.AI, true, true)
T.eq(farm.money, m - 250, "Filter liefert 0: Belastung ganz erlassen (gleicher Besitzer ersetzt seinen Filter)")
HW.money.onCharge("probe", "wagePayment", function() error("wirft") end)
g_currentMission:addMoney(-10, 1, MoneyType.AI, true, true)
T.eq(farm.money, m - 260, "werfender Filter: Betrag unveraendert")
HW.setState("schutz", "Test")
HW.money.onCharge("probe", "wagePayment", function(farmId, betrag) return betrag * 2 end)
g_currentMission:addMoney(-10, 1, MoneyType.AI, true, true)
T.eq(farm.money, m - 270, "schutz: Filter ruhen")

-- Faelligkeiten: eine Zeile ersetzt eine andere
setup()
HW.due.add("probe", function() return { { monat = 9, text = "hw_bank_due_steuer", betrag = -5000 }, { monat = 6, text = "anderes", betrag = -1 } } end)
HW.due.add("amt", function() return { { monat = 9, text = "hw_amt_due_steuer", betrag = -3000, ersetzt = "hw_bank_due_steuer" } } end)
local due = HW.due.collect(1)
T.eq(#due, 2, "Steuer steht nur einmal in der Liste"); T.eq(due[2].betrag, -3000, "die genauere Zeile bleibt")

-- Meldungen: Stufen und uebersetzte Argumente; sammel = stille Zeilen nach dem Monatswechsel
local conn = Stub.newConnection(1, false)
HW.notify(1, "sammel", "hw_core_einfuehrung", { monat = 27 }, "hw_core_tab_bank")
HW.notify(1, "hinweis", "hw_core_einfuehrung", 6, { geld = 1234 })
HW.notify(1, "wichtig", "hw_core_admin_test", "bank", "hw_core_ja")
local function notices() local l = {} for _, p in ipairs(conn.sent) do if p.className == "HWNoticeEvent" then l[#l + 1] = p end end return l end
T.eq(#notices(), 2, "hinweis und wichtig gehen sofort, sammel wartet")
HW.money.registerKind("probe_kosten", { stat = "vehicleRunningCost" })
HW.money.book(1, -10, "probe_kosten")
Stub.nextMonth()
local all = notices()
T.eq(all[3].event.stufe, "info", "sammel-Hinweis reist nach dem Monatswechsel als stille Zeile")
T.eq(all[4].event.stufe, "sammel", "danach die eine Sammelzeile")
WIRE = { n = all }
setup({ server = false, dedicated = false })
for _, p in ipairs(WIRE.n) do Stub.deliver(p, Stub.serverConnection) end
T.eq(#Stub.shown, 3, "eingeblendet werden hinweis, wichtig und die Sammelzeile - die stille Zeile nicht")
local lang = false
for _, n in ipairs(HW.net.notices) do lang = lang or n.text == "Ab Monat 6 gilt: 1234 EUR" end
T.ok(lang, "Geld-Argument in der Waehrung des Clients, Zahl bleibt Zahl")
T.eq(Stub.shown[1].kind, FSBaseMission.INGAME_NOTIFICATION_INFO, "hinweis ist eine ruhige Einblendung")
T.eq(Stub.shown[2].text, "Test bank: ja", "Textschluessel als Argument wird beim Client uebersetzt")
T.eq(Stub.shown[2].kind, FSBaseMission.INGAME_NOTIFICATION_CRITICAL, "wichtig ist auffaellig")
local ov = HW.menu.rows(1, "uebersicht", false)
local found = false
for _, r in ipairs(ov) do if r.c1 == "Ab Monat Maerz, Jahr 3 gilt: Bank und Verträge" then found = true end end
T.ok(found, "stille Zeile steht mit uebersetzten Argumenten unter 'Letzte Meldungen'")

-- Zeilenformate der Module und Auswahl statt Zahleneingabe
local r = HW.menu.rowTexts({ text = "hw_core_admin_test", a = "hw_core_ja", b = 1500, stil = "rot" })[1]
T.eq(r.c1, "Test ja: 1500 EUR", "Bank-Format: Zahl = Geld, hw_-Text = Schluessel"); T.eq(r.c2, "", "keine Spalte Achtung mehr in der Zeile (ab 0.4.92)")
r = HW.menu.rowTexts({ textKey = "hw_core_admin_test", args = { "12.340", "x" }, betrag = -500, ampel = "gelb" })[1]
T.eq(r.c1, "Test 12.340: x", "Betrieb-Format"); T.eq(r.c2, "Achtung", "Ampel gelb"); T.eq(r.c3, "- 500 EUR", "Betrag")
r = HW.menu.rowTexts({ "hw_core_ja", { key = "hw_core_admin_test", "hw_core_nein", 2 }, 3 })[1]
T.eq(r.c2, "Test nein: 2", "nackter Textschluessel als Argument einer Zelle wird uebersetzt")
local action = { args = { uid = "v7" }, wahl = {
    { name = "betrag", titel = "hw_core_titel", werte = { 25000, 50000 }, geld = true },
    { name = "jahre", werte = { 3, 5, 8 }, einheit = "hw_core_probe_wichtig" } } }
T.eq(HW.menu.choiceTexts(action.wahl[1])[2], "50000 EUR", "Auswahl als Geldbetrag")
T.eq(HW.menu.choiceTexts(action.wahl[2])[3], "Probe: wichtige Meldung im Monat 8", "Auswahl mit Einheit")
local args = HW.menu.choiceArgs(action, { 2, 1 })
T.ok(args.betrag == 50000 and args.jahre == 3 and args.uid == "v7", "gewaehlte Werte werden zu benannten Argumenten")
T.eq(HW.menu.choiceArgs(action, { 2 }), nil, "unvollstaendige Auswahl: nichts senden")
-- die Seite fragt der Reihe nach
OptionDialog = { show = function(cb, title, text, options) Stub.option = { cb = cb, text = text, options = options } end }
local frame = g_inGameMenu.hwMenuFrame
local kredit = { titel = "Kredit", action = { modul = "bank", name = "fahrzeugkredit", args = {}, wahl = action.wahl } }
Stub.toServer = {}
frame:hwRun(kredit)
T.eq(#Stub.option.options, 2, "erste Frage: zwei Betraege")
Stub.option.cb(2)
T.eq(#Stub.option.options, 3, "zweite Frage: drei Laufzeiten")
T.eq(#Stub.toServer, 0, "vor der letzten Antwort nichts gesendet")
Stub.option.cb(3)
local sent = HW.codec.decode(Stub.toServer[1].event.argText)
T.ok(sent.betrag == 50000 and sent.jahre == 8, "nach der letzten Antwort geht die Aktion mit beiden Werten zum Server")
Stub.toServer = {}
frame:hwRun(kredit); Stub.option.cb(0)
T.eq(#Stub.toServer, 0, "abgebrochene Auswahl: nichts gesendet")

-- Leihmaschine kaufen (pg): Geld, Eigentum, RedTape laesst die Fahrzeuge in Ruhe
setup()
VehiclePropertyState = { OWNED = 2, LEASED = 3 }
NetworkUtil = { writeNodeObject = function(s, v) streamWriteString(s, v.uniqueId) end, readNodeObject = function(s) return { uniqueId = streamReadString(s) } end }
local c = Stub.newConnection(1, false)
local farm1 = g_farmManager:getFarmById(1)
local scheme = Stub.RT.RTScheme.new(1101, 1)
local v1, v2 = { uniqueId = "a", propertyState = 3, ownerFarmId = 0 }, { uniqueId = "b", propertyState = 3, ownerFarmId = 0 }
scheme.vehicles = { v1, v2 }
local bought = 0
HW.vehicles.onBought(function() bought = bought + 1 end)
local okL, grund = HW.vehicles.buyLoan(scheme, 500000)
T.ok(not okL and grund == "geld", "zu wenig Geld: abgelehnt, Grund geld"); T.eq(farm1.money, 100000, "nichts gebucht"); T.eq(#scheme.vehicles, 2, "nichts veraendert")
okL = HW.vehicles.buyLoan(scheme, 60000)
T.ok(okL, "Kauf gelingt"); T.eq(farm1.money, 40000, "Preis gebucht")
T.eq(farm1.booked[#farm1.booked].stat, "newVehiclesCost", "als Fahrzeugkauf gebucht")
T.ok(v1.propertyState == 2 and v2.ownerFarmId == 1, "Fahrzeuge gehoeren dem Hof")
T.eq(#scheme.vehicles, 0, "RedTape loescht sie am Programmende nicht mehr"); T.eq(scheme.spawnedVehicles, false, "Programm gilt als leer")
T.eq(bought, 0, "kein 'Kauf abgeschlossen' (kein P8-Zuschuss auf Programm-Kaeufe)")
local ownedEvents = 0
for _, p in ipairs(c.sent) do if p.className == "HWOwnedEvent" then ownedEvents = ownedEvents + 1 end end
T.eq(ownedEvents, 1, "Besitzwechsel geht an die Clients")
local okN, grundN = HW.vehicles.buyLoan(scheme, 100)
T.ok(not okN and grundN == "keine_fahrzeuge", "ohne Fahrzeuge: abgelehnt")
scheme.vehicles = { { uniqueId = "c" } }
T.ok(HW.vehicles.buyLoan(scheme, 0), "Preis 0 = Geschenk"); T.eq(farm1.money, 40000, "Geschenk bucht nichts")
-- der bewilligte Dispo zaehlt wie beim Kauf im Laden
HW.dispo.setProvider("bank", function() return 30000 end)
scheme.vehicles = { { uniqueId = "d" } }
T.ok(not HW.vehicles.buyLoan(scheme, 70001), "ueber Konto plus Dispo: abgelehnt")
T.ok(HW.vehicles.buyLoan(scheme, 70000), "Konto plus Dispo reicht"); T.eq(farm1.money, -30000, "Rest im Dispo")
