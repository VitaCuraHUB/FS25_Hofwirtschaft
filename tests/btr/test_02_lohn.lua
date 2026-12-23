-- btr V2: Helferlohn. Das Spiel bucht den Lohn (MoneyType.AI), btr multipliziert unterwegs und bucht Nebenkosten.
reloadMod{}
Stub.start()
local farm = g_farmManager:getFarmById(1)
local function ai(betrag, hof) g_currentMission:addMoney(betrag, hof or 1, MoneyType.AI, true, true) end

-- Einfuehrungsphase: Normalpreis, nur Anzeige
ai(-1000)
T.near(farm.money, 99000, "Einfuehrung: Lohn zum Normalpreis")
local a = HWBtr.Lohn.anzeige(1)
T.ok(a.einfuehrung, "Anzeige meldet Einfuehrung")
local rows = HWBtr.Menu.uebersichtRows(1)
T.eq(#rows, 1, "genau eine Lohn-Zeile in der Uebersicht")
T.eq(rows[1].textKey, "hw_btr_row_lohn_einfuehrung", "Zeile der Einfuehrung")

-- nach der Einfuehrung: Faktor 2,0
reloadMod{}
Stub.start()
Stub.einfuehrungAus()
farm = g_farmManager:getFarmById(1)
farm.booked = {}
ai(-1000)
T.near(farm.money, 98000, "Helfer: Grundlohn 1.000 wird zu 2.000 (Faktor 2,0)")
T.eq(farm.booked[1].stat, "wagePayment", "Statistik bleibt wagePayment (bei RedTape Betriebsausgabe)")
ai(-500, 2)
T.near(g_farmManager:getFarmById(2).money, 49000, "anderer Hof: ebenfalls Faktor 2,0")
ai(300)
T.near(farm.money, 98300, "Einnahmen unter MoneyType.AI werden nicht angefasst")
g_currentMission:addMoney(-100, 1, MoneyType.VEHICLE_RUNNING_COSTS, true, true)
T.near(farm.money, 98200, "andere Belastungen werden nicht angefasst")
a = HWBtr.Lohn.anzeige(1)
T.eq(a.lohn, 2000, "Anzeige: Lohn diesen Monat 2.000"); -- ab-12: Grundlohn wie im Spiel (0,0005 je ms = 1.800 je Stunde bei Kostenfaktor 1)
T.near(a.stunden, 1000 / 1800, "Stunden aus dem Grundlohn"); T.eq(a.satz, 3600, "Stundensatz = Grundlohn x Faktor")
rows = HWBtr.Menu.uebersichtRows(1)
T.eq(rows[1].textKey, "hw_btr_row_lohn", "Lohn-Zeile nach der Einfuehrung"); T.eq(rows[1].args[1].geld, 2000, "Betrag in der Zeile (der Spieler-PC setzt die Waehrung)")

-- Abbuchung durch HW selbst (Sperrflag): Kern bucht ueber book -> kein Faktor
HW.money.book(1, -400, "btr_lohn_neben")
T.near(farm.money, 97800, "Nebenkosten-Buchung wird nicht noch einmal vervielfacht")

-- Monatslauf: Nebenkosten 20 % von 2.000 = 400
reloadMod{}
Stub.start(); Stub.einfuehrungAus()
farm = g_farmManager:getFarmById(1)
ai(-1000)
local vorher = farm.money
Stub.nextMonth(1)
T.near(farm.money, vorher - 400, "Nebenkosten 20 % des Monatslohns gebucht")
a = HWBtr.Lohn.anzeige(1)
T.eq(a.lohn, 0, "neuer Monat: Lohn zurueckgesetzt"); T.eq(a.vormonat, 2400, "Vormonat = Lohn + Nebenkosten")
T.eq(HWBtr.Z.farms[1].vor.neben, 400, "Nebenkosten gemerkt")

-- hoher Lohn: Hinweis
reloadMod{}
Stub.start(); Stub.einfuehrungAus()
ai(-5000)
Stub.nextMonth(1)
T.ok(T.logHas("ueber der Hinweisgrenze"), "Hinweis ab 10.000 Euro im Monat (5.000 x 2 + 20 %)")

-- Einstellung aendern, Preisniveau wirkt mit
reloadMod{}
Stub.start(); Stub.einfuehrungAus()
farm = g_farmManager:getFarmById(1)
HW.settings.set("V2", "lohnFaktor", 2.5)
ai(-1000)
T.near(farm.money, 97500, "Faktor 2,5 aus den Einstellungen")
HW.setIndex("btr", 1.1)
farm.money = 100000
ai(-1000)
T.near(farm.money, 97250, "Preisniveau 1,1 x Faktor 2,5 = 2,75")
HW.settings.set("V2", "lohnFaktor", 9)
T.near(HW.settings.get("V2", "lohnFaktor"), 3.0, "Faktor hoechstens 3,0")

-- Baustein aus: Leerlauf, der Spieler zahlt den Normalpreis
reloadMod{}
Stub.start(); Stub.einfuehrungAus()
farm = g_farmManager:getFarmById(1)
HW.settings.setOn("V2", false)
ai(-1000)
T.near(farm.money, 99000, "V2 aus: Normalpreis")
T.eq(#HWBtr.Menu.uebersichtRows(1), 0, "V2 aus: keine Lohn-Zeile")
HW.settings.setOn("V2", true)
Stub.einfuehrungAus()
ai(-1000)
T.near(farm.money, 97000, "V2 wieder an: Faktor gilt")

-- Fehler im Haken: Original laeuft (Spiel bucht)
reloadMod{}
Stub.start(); Stub.einfuehrungAus()
farm = g_farmManager:getFarmById(1)
local alt = HWBtr.Lohn.onLohn
HWBtr.Lohn.onLohn = function() error("kaputt") end
ai(-1000)
T.near(farm.money, 99000, "wirft der Haken, bucht das Spiel den Normalpreis")
HWBtr.Lohn.onLohn = alt

-- HW im Schutz: kein Faktor
reloadMod{}
Stub.start(); Stub.einfuehrungAus()
farm = g_farmManager:getFarmById(1)
HW.setState("schutz", "Test")
ai(-1000)
T.near(farm.money, 99000, "Schutzschicht: Normalpreis")

-- Client: nichts anfassen
reloadMod{ server = false }
Stub.start()
T.ok(not HWBtr.Geld.installed, "Client: kein Haken auf addMoney")
