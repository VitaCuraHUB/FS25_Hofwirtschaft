-- Knopf "Finanzieren" im Kauffenster, Dialog in drei Schritten, Auslieferung, Verkaufs-Pruefer
local P
local function setup(o)
    o = o or {}
    o.afterCore = function() P = Stub.probeModule(o.extra); HW.registerModule(P) end
    reloadMod(o)
    Stub.start()
end
local XML = "data/vehicles/test/traktor.xml"
local item = { xmlFilename = XML, price = 100000, name = "Testtraktor", species = "vehicle" }
local function provider()
    return { aktion = "fz_antrag",
        stufen = function() return { anzahlungen = { 0, 20 }, laufzeiten = { 24, 48 } } end,
        rechne = function(farmId, preis, pct, monate)
            local betrag = preis * (100 - pct) / 100
            return { anzahlung = preis - betrag, betrag = betrag, zins = 5 - pct / 20, rate = math.floor(betrag / monate), gesamt = preis + monate * 10 }
        end }
end

-- Client: Knopf entsteht beim Oeffnen des Kauffensters, einmal, neben "Kaufen"
setup({ server = false, dedicated = false })
g_storeManager.items[XML] = item
T.ok(HW.shop.installed, "Kauffenster wird beim Start erweitert")
local screen = ShopConfigScreen.new()
T.eq(screen:setStoreItem(item), "orig", "das Kauffenster arbeitet wie vorher (Ergebnis des Originals bleibt)")
local btn = screen.hwFinanceButton
T.ok(btn ~= nil and btn.parent == screen.buyButton.parent, "Knopf neben dem Kaufen-Knopf")
T.eq(btn.text, "Finanzieren", "beschriftet"); T.eq(btn.visible, false, "ohne Anbieter (Bank-Modul) bleibt er unsichtbar")
T.ok(HW.shop.setProvider("probe", provider()), "Anbieter angemeldet")
screen:setStoreItem(item)
T.eq(#screen.buyButton.parent.children, 1, "beim zweiten Fahrzeug kein zweiter Knopf")
T.eq(btn.visible, true, "mit Anbieter sichtbar"); T.eq(btn.disabled, false, "und aktiv")
-- Gebrauchtangebot (ab 0.3.95 finanzierbar): Knopf da; der Antrag nennt das Angebot, nicht die Ausstattung des Fensters
screen.configurations = { motor = 2 }
screen:setStoreItem(item, nil, { id = 7, price = 61000.4, operatingTime = 3600000, xmlFilename = XML })
T.eq(btn.disabled, false, "Gebrauchtangebot: Finanzierung moeglich"); T.eq(btn.visible, true, "Knopf zu sehen")
Stub.toServer, Stub.dialog, g_gui.shown = {}, nil, nil
btn.onClickCallback()
T.eq(g_gui.shown, "HWFinanzDialog", "Klick oeffnet das Finanzierungsfenster")
T.eq(HW.shop.dialog.hwfPrice.text, "Kaufpreis 61000 EUR", "mit dem Preis des Angebots, nicht dem Neupreis")
T.ok(string.find(HW.shop.dialog.hwfLine6.text, "Gebrauchtangebot", 1, true) ~= nil, "Hinweis: Gebrauchtangebot, etwas mehr Zins")
HW.shop.dialog:onClickOk()
local gebr = HW.codec.decode(Stub.toServer[1].event.argText)
T.ok(type(gebr.sale) == "table" and gebr.sale.id == 7 and gebr.sale.preis == 61000 and gebr.sale.op == 3600000, "Antrag nennt Angebot, Preis und Betriebsstunden")
T.eq(next(gebr.cfg), nil, "die Ausstattung kommt beim Gebrauchten vom Server, nicht aus dem Fenster"); T.eq(gebr.preis, 61000, "gezeigter Preis reist mit")
screen:setStoreItem(item, nil, { id = 8 })
Stub.toServer, Stub.dialog, g_gui.shown = {}, nil, nil
btn.onClickCallback()
T.ok(g_gui.shown == nil and Stub.dialog == nil, "Gebrauchtangebot ohne lesbaren Preis: ein Klick oeffnet nichts")
screen.configurations = {}; HW.shop.dialog.closed = nil
screen:setStoreItem(item, { configFileName = XML }, nil)
T.eq(btn.disabled, true, "Umbau eines eigenen Fahrzeugs in der Werkstatt: keine Finanzierung"); T.eq(btn.visible, false, "Knopf nicht zu sehen")
screen:setStoreItem(item)
T.ok(btn.visible == true and btn.disabled == false, "Neukauf danach: Knopf wieder da")
T.eq(screen:updateButtons(item, { configFileName = XML }, nil), "knoepfe", "Auffrischen der Knoepfe laeuft weiter")
T.ok(btn.visible == false and screen.hwKaufbar == false, "Auffrischen im Umbau schaltet den Knopf ab")
screen:setStoreItem(item)
screen:updateButtons(item, nil, { id = 7, price = 5 })
T.ok(btn.visible == true, "Auffrischen bei einem Gebrauchtangebot laesst den Knopf stehen")
screen:setStoreItem(item)
screen:setStoreItem({ xmlFilename = "x", price = 5, species = "handTool" })
T.eq(btn.disabled, true, "kein Fahrzeug: keine Finanzierung")

-- EIN Fenster (Vorgabe Alex): Anzahlung und Laufzeit als Auswahlfelder, Zins, Rate und Gesamtzahlung aendern sich mit
screen.configurations = { motor = 2, farbe = "rot", objekt = {} }
screen:setStoreItem(item)
Stub.toServer = {}
btn.onClickCallback()
T.eq(g_gui.shown, "HWFinanzDialog", "Knopf oeffnet das Finanzierungsfenster")
local dlg = HW.shop.dialog
T.eq(dlg.hwfTitle.text, "Fahrzeug finanzieren: Testtraktor", "Titel nennt das Fahrzeug"); T.eq(dlg.hwfPrice.text, "Kaufpreis 100000 EUR", "Kaufpreis")
T.eq(#dlg.hwfAnz.texts, 2, "Auswahlfeld Anzahlung"); T.eq(dlg.hwfAnz.texts[2], "20 % (20000 EUR)", "in Prozent und Euro")
T.eq(#dlg.hwfLz.texts, 2, "Auswahlfeld Laufzeit"); T.eq(dlg.hwfLz.texts[2], "48 Monate", "in Monaten")
T.eq(dlg.hwfLine1.text, "Jetzt von deinem Konto: 0 EUR", "Start: 0 % Anzahlung")
T.eq(dlg.hwfLine2.text, "Die Bank bezahlt den Händler: 100000 EUR", "die Bank zahlt alles")
local zinsVor, rateVor, gesamtVor = dlg.hwfLine3.text, dlg.hwfLine4.text, dlg.hwfLine5.text
dlg:onChangeAnz(2)
T.eq(dlg.hwfLine1.text, "Jetzt von deinem Konto: 20000 EUR", "Anzahlung geaendert: Betrag vom Konto aendert sich")
T.ok(dlg.hwfLine3.text ~= zinsVor, "der Zins aendert sich mit: " .. dlg.hwfLine3.text)
T.ok(dlg.hwfLine4.text ~= rateVor, "die Monatsrate aendert sich mit: " .. dlg.hwfLine4.text)
local rateMitte = dlg.hwfLine4.text
dlg:onChangeLz(1)
T.ok(dlg.hwfLine4.text ~= rateMitte and dlg.hwfLine5.text ~= gesamtVor, "Laufzeit geaendert: Rate und Gesamtzahlung aendern sich")
T.eq(dlg.hwfLine4.text, "Monatsrate 3333 EUR", "Rate fuer 20 % Anzahlung und 24 Monate")
T.eq(#Stub.toServer, 0, "vor dem Bestaetigen geht nichts zum Server")
dlg:onClickOk()
local sent = HW.codec.decode(Stub.toServer[1].event.argText)
T.ok(sent.xml == XML and sent.anzahlung == 20 and sent.monate == 24, "Bestaetigen: Antrag mit Fahrzeug, Anzahlung und Laufzeit")
T.ok(sent.cfg.motor == 2 and sent.cfg.farbe == nil and sent.cfg.objekt == nil, "gewaehlte Ausstattung reist mit (nur Name -> ganze Zahl)")
T.ok(type(sent.preis) == "number" and type(sent.rate) == "number", "gezeigter Preis und gezeigte Rate reisen mit - der Server vergleicht sie mit seiner Rechnung")
T.eq(dlg.closed, 1, "Fenster schliesst sich")
Stub.toServer = {}
btn.onClickCallback(); dlg:onClickBack()
T.eq(#Stub.toServer, 0, "Abbrechen: nichts gesendet"); T.eq(dlg.closed, 2, "Fenster zu")

-- Rueckfall, falls das Fenster im Spiel nicht traegt: zwei Auswahllisten, mit WARNUNG im Log
Stub.dialogShowFails = true
local fragen = {}
OptionDialog = { show = function(cb, title, text, options) fragen[#fragen + 1] = { cb = cb, text = text, options = options } end }
btn.onClickCallback()
T.ok(T.logHas("Finanzierungsfenster nicht anzeigbar, Rueckfall auf Auswahllisten"), "Rueckfall steht im Log")
T.eq(#fragen, 1, "erste Frage: Anzahlung"); T.eq(fragen[1].options[2], "20 % Anzahlung (20000 EUR)", "Anzahlung in Prozent und Euro")
fragen[1].cb(2)
T.eq(fragen[2].options[1], "24 Monate: Zins 4.00 %, Rate 3333 EUR, gesamt 100240 EUR", "jede Laufzeit zeigt Zins, Rate und Gesamtzahlung")
fragen[2].cb(2)
Stub.dialog.cb(true)
sent = HW.codec.decode(Stub.toServer[1].event.argText)
T.ok(sent.anzahlung == 20 and sent.monate == 48, "auch der Rueckfall schickt den Antrag")
fragen = {}; Stub.toServer = {}
btn.onClickCallback(); fragen[1].cb(0)
T.eq(#fragen, 1, "Abbruch bei der Anzahlung: keine weitere Frage"); T.eq(#Stub.toServer, 0, "nichts gesendet")
Stub.dialogShowFails = false
-- M7 der Durchsicht: das Spiel wirft bei einem kaputten Fenster nicht - showDialog liefert nur nichts
Stub.dialogShowNil = true
fragen = {}; Stub.toServer = {}
Stub.log = {}
btn.onClickCallback()
T.eq(#fragen, 1, "showDialog liefert nichts: Rueckfall auf die Auswahllisten statt 'nichts passiert'")
Stub.dialogShowNil = false
-- und loadGui wirft bei einem Fehler im XML nicht: ohne Auswahlfelder gilt das Fenster als nicht geladen
HW.shop.dialog = nil
Stub.dialogLoadSilent = true
T.ok(not HW.shop.loadDialog(), "Fenster ohne Auswahlfelder: nicht geladen")
fragen = {}
btn.onClickCallback()
T.eq(#fragen, 1, "stiller Ladefehler: Rueckfall auf die Auswahllisten")
Stub.dialogLoadSilent = false
T.ok(HW.shop.loadDialog(), "danach laedt das Fenster wieder")
fragen = {}
-- Bestaetigungsfenster VOR dem Verkauf (alle Verkaufswege schicken auf dem Spieler-PC ein SellVehicleEvent)
T.ok(HW.vehicles.confirmHooked, "Client: Huelle am Senden zum Server gesetzt")
local sc = g_client:getServerConnection()
local fz = Stub.vehicle(1, XML, 100000)
local function verkaufe(v) Stub.toServer = {}; Stub.dialog = nil; Stub.info = nil; sc:sendEvent(SellVehicleEvent.new(v, 25000)) end
verkaufe(fz)
T.eq(#Stub.toServer, 1, "ohne Anbieter (kein finanziertes Fahrzeug): Verkauf geht wie immer sofort zum Server")
local gefragtFz
HW.vehicles.setSellConfirm("probe", function(vehicle)
    gefragtFz = vehicle
    if vehicle.frei then return nil end
    if vehicle.zuTeuer then return { erlaubt = false, text = "es fehlen 5000" } end
    return { erlaubt = true, text = "Finanzierung 35000, Erloes 25000, du zahlst 10000" }
end)
verkaufe(fz)
T.eq(gefragtFz, fz, "der Anbieter bekommt das Fahrzeug")
T.eq(#Stub.toServer, 0, "finanziert: der Verkauf wird angehalten, bis bestaetigt ist")
T.eq(Stub.dialog.text, "Finanzierung 35000, Erloes 25000, du zahlst 10000", "Fenster zeigt Restsumme, Erloes und Differenz")
-- Lauf 0.3.94: nach "Nein" blieb das Warte-Fenster des Spiels fuer immer stehen. Das Spiel bekommt jetzt die Absage.
Stub.waitOpen, Stub.sellAnswers, Stub.infos = true, {}, 0
Stub.dialog.cb(false)
T.eq(#Stub.toServer, 0, "Nein: nichts geht zum Server")
T.eq(#Stub.sellAnswers, 1, "Nein: das Spiel bekommt die Absage, die sonst der Server schickt")
T.eq(Stub.waitOpen, false, "Nein: das Warte-Fenster des Spiels ist zu")
local absage = Stub.sellAnswers[1]
T.ok(absage.state == SellVehicleEvent.SELL_NO_PERMISSION and absage.sellPrice == 0 and absage.isOwned ~= nil and absage.ownerFarmId == 1, "Absage vollstaendig (fuenf Werte)")
T.eq(Stub.info, "Verkauf abgebrochen. Das Fahrzeug bleibt bei dir, die Finanzierung läuft weiter.", "die Meldung des Spiels traegt unseren Text")
T.eq(Stub.infos, 1, "und es gibt nur EIN Fenster")
HW.vehicles.update(2000)
T.ok(T.logHas("Absage an das Spiel angenommen, Meldung vom Spiel mit unserem Text (Hinweisfenster)"), "steht im Log")
T.eq(Stub.infos, 1, "auch nach Ablauf der Wartezeit bleibt es bei einem Fenster")
-- Lauf 0.3.95: Das Spiel zeigte seine Meldung "keine Berechtigung" erst NACH dem Aufruf - es kamen zwei Fenster.
verkaufe(fz)
Stub.answerSilent, Stub.infos, Stub.info = true, 0, nil
Stub.dialog.cb(false)
Stub.answerSilent = nil
T.eq(Stub.infos, 0, "zeigt das Spiel nicht sofort etwas, warten wir kurz statt gleich ein eigenes Fenster zu oeffnen")
HW.vehicles.update(100)
InfoDialog.show(g_i18n:getText("shop_messageNoPermissionToSellVehicleText"))      -- so kaeme die Meldung des Spiels spaeter
T.eq(Stub.infos, 1, "die spaete Meldung des Spiels kommt")
T.eq(Stub.info, "Verkauf abgebrochen. Das Fahrzeug bleibt bei dir, die Finanzierung läuft weiter.", "mit unserem Text statt 'keine Berechtigung'")
HW.vehicles.update(2000)
T.eq(Stub.infos, 1, "und es bleibt bei EINEM Fenster")
InfoDialog.show("etwas anderes")
T.eq(Stub.info, "etwas anderes", "danach sind Hinweisfenster wieder unberuehrt")
T.ok(string.find(g_i18n:getText("shop_messageNoPermissionToSellVehicleText"), "Missing", 1, true) ~= nil, "und Texte des Spiels auch")
-- nur der Text wird nachgeschlagen (das Fenster kommt auf einem Weg, den wir nicht kennen): auch dann kein zweites
verkaufe(fz)
Stub.answerSilent, Stub.infos = true, 0
Stub.dialog.cb(false)
Stub.answerSilent = nil
T.eq(g_i18n:getText("ui_noPermission"), "Verkauf abgebrochen. Das Fahrzeug bleibt bei dir, die Finanzierung läuft weiter.", "Text 'keine Berechtigung' des Spiels wird in der Wartezeit ersetzt")
HW.vehicles.update(2000)
T.eq(Stub.infos, 0, "das Spiel hat unseren Text bekommen: kein eigenes Fenster zusaetzlich")
T.ok(T.logHas("Text ui_noPermission"), "der Weg steht im Log")
T.eq(HW.vehicles.confirmOpen, false, "danach ist das naechste Fenster wieder moeglich")
-- das Spiel nimmt die Absage nicht an: Warte-Fenster direkt schliessen, eigene Meldung
verkaufe(fz)
Stub.answerThrows, Stub.infos = true, 0
local zu = 0
MessageDialog.hide = function() zu = zu + 1 end
Stub.dialog.cb(false)
Stub.answerThrows = nil
T.eq(zu, 1, "Absage scheitert: das Warte-Fenster wird direkt geschlossen"); T.eq(Stub.infos, 1, "und unser Text kommt als eigenes Fenster")
T.ok(T.logHas("nimmt die Absage nicht an"), "WARNUNG im Log")
-- das Spiel zeigt selbst nichts: unser Text kommt trotzdem
verkaufe(fz)
Stub.answerSilent, Stub.infos, Stub.info = true, 0, nil
Stub.dialog.cb(false)
Stub.answerSilent = nil
T.eq(Stub.infos, 0, "Spiel zeigt keine Meldung: erst abwarten")
HW.vehicles.update(2000)
T.eq(Stub.infos, 1, "nach der Wartezeit kommt unser Fenster"); T.ok(T.logHas("Meldung eigenes Fenster"), "steht im Log")
verkaufe(fz)
Stub.dialog.cb(true)
T.eq(#Stub.toServer, 1, "Bestaetigen: der Verkauf geht zum Server"); T.eq(Stub.toServer[1].event.vehicle, fz, "als unveraendertes Verkaufsereignis des Spiels")
fz.zuTeuer = true
verkaufe(fz)
T.eq(#Stub.toServer, 0, "Geld reicht nicht: kein Verkauf"); T.eq(Stub.dialog, nil, "und es wird nicht erst gefragt")
T.eq(Stub.info, nil, "die Absage kommt erst NACH dem Aufruf des Spiels (sein Warte-Fenster ist dann offen)")
Stub.sellAnswers, Stub.waitOpen = {}, true
HW.vehicles.update(16)
T.eq(Stub.info, "es fehlen 5000", "das Fenster sagt, wie viel fehlt"); T.eq(#Stub.sellAnswers, 1, "und das Spiel bekommt die Absage")
T.eq(Stub.waitOpen, false, "Warte-Fenster zu"); T.eq(HW.vehicles.confirmOpen, false, "Schlange wieder frei")
HW.vehicles.update(16)
T.eq(#Stub.sellAnswers, 1, "nur einmal")
fz.zuTeuer = nil; fz.frei = true
verkaufe(fz)
T.eq(#Stub.toServer, 1, "nicht finanziertes Fahrzeug: kein Fenster")
Stub.toServer = {}
sc:sendEvent(HWActionEvent.new("probe", "x", ""))
T.eq(#Stub.toServer, 1, "andere Ereignisse laufen unberuehrt durch")
HW.vehicles.setSellConfirm("probe", function() error("wirft") end)
verkaufe(fz)
T.eq(#Stub.toServer, 1, "werfender Anbieter blockiert keinen Verkauf")

-- Kauffenster ohne Kaufen-Knopf: Warnung statt Fehler
local kaputt = ShopConfigScreen.new(); kaputt.buyButton = nil
T.ok(pcall(kaputt.setStoreItem, kaputt, item), "fehlt der Kaufen-Knopf, laeuft das Fenster trotzdem")
T.ok(T.logHas("Kaufen-Knopf nicht gefunden"), "und es steht im Log")
-- die Laden-Probe (nur Mitlesen, viele Logzeilen) gibt es seit 0.3.93 nicht mehr
T.eq(HWShopProbe, nil, "keine Laden-Probe mehr")

-- Dedicated Server: kein Knopf, keine Probe
setup()
T.ok(not HW.shop.installed, "Server: Kauffenster unberuehrt")

-- Server: Preis und Auslieferung
g_storeManager.items[XML] = item
T.eq(HW.vehicles.priceOf(XML, { extra = 2500 }), 102500, "Preis mit Ausstattung"); T.eq(HW.vehicles.priceOf("fehlt.xml"), nil, "unbekanntes Fahrzeug: nil")
local res
T.ok(HW.vehicles.deliver(1, XML, { motor = 2 }, function(ok, vehicles) res = { ok = ok, vehicles = vehicles } end), "Auslieferung gestartet")
T.ok(res.ok and #res.vehicles == 1 and res.vehicles[1].ownerFarmId == 1, "Fahrzeug fuer den Hof bereitgestellt")
T.eq(g_farmManager:getFarmById(1).money, 100000, "die Auslieferung selbst bucht nichts")
T.eq(res.vehicles[1].propertyState, VehiclePropertyState.OWNED, "als Eigentum")
Stub.deliverFails = true
HW.vehicles.deliver(1, XML, {}, function(ok, vehicles) res = { ok = ok, vehicles = vehicles } end)
T.ok(not res.ok, "kein Platz beim Haendler: Rueckruf meldet den Fehlschlag")
Stub.deliverFails = false
T.ok(not HW.vehicles.deliver(1, "fehlt.xml", {}, function() end), "unbekanntes Fahrzeug: nicht gestartet")
T.ok(not HW.vehicles.deliver(14, XML, {}, function() end), "kein echter Hof: nicht gestartet")
T.ok(not HW.vehicles.isRealFarm(14) and not HW.vehicles.isRealFarm(9) and HW.vehicles.isRealFarm(8), "echte Hoefe sind 1 bis 8 (Lauf 0.2.92: Hof 14 wurde mitgebucht)")

-- Verkaufs-Pruefer: ohne Zustimmung findet der Verkauf nicht statt
local v = Stub.vehicle(1, XML, 100000)
local gefragt
HW.vehicles.setSellCheck("probe", function(farmId, vehicle, erloes) gefragt = erloes; return false, "hw_core_titel" end)
local sold = 0
HW.vehicles.onSold(function() sold = sold + 1 end)
Stub.log = {}
SellVehicleEvent.new(v, 80000):run(nil)
T.eq(gefragt, 80000, "der Pruefer bekommt den geschaetzten Erloes")
T.eq(T.count(Stub.log, "sell orig"), 0, "abgelehnt: das Spiel verkauft nicht"); T.eq(sold, 0, "kein 'verkauft' an die Module")
HW.vehicles.setSellCheck("probe", function() return true end)
SellVehicleEvent.new(v, 80000):run(nil)
T.eq(T.count(Stub.log, "sell orig"), 1, "erlaubt: Verkauf laeuft"); T.eq(sold, 1, "Module erfahren den Verkauf")
HW.vehicles.setSellCheck("probe", function() error("wirft") end)
SellVehicleEvent.new(Stub.vehicle(1, XML, 5), 4):run(nil)
T.eq(T.count(Stub.log, "sell orig"), 2, "werfender Pruefer blockiert keinen Verkauf")
