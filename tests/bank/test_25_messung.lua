-- Bank: Startpakete messen (BankMessung.lua): Maschinenwert netto, 3-Monats-Stand, Pacht, Tierarten, Einnahmen,
-- allein. Testdaten aus gruender_attrappe.lua.
loadFileFn(MOD_ROOT .. "tests/bank/gruender_attrappe.lua")
local setup, waehle, darl, maschine, monate, buche = Gr.setup, Gr.waehle, Gr.darl, Gr.maschine, Gr.monate, Gr.buche

local function wert(k, kleinster) return (D.messen(1, st, darl() or { q = {} }, k, 1, kleinster)) end

-- ------------------------------------------------------------------ Maschinen netto
setup()
VehiclePropertyState = VehiclePropertyState or { OWNED = 1 }
maschine(30000, "eigen"); maschine(20000, "finanziert"); maschine(99000, "fremd", 2)
maschine(50000, "miete", 1, { propertyState = VehiclePropertyState.OWNED + 1 })
st.fz = { { id = 9, uid = "finanziert", rest = 15000, rate = 500, zins100 = 500 } }
T.eq(wert({ id = "maschinenNetto" }), 35000, "eigene minus Restschuld, ohne Miete und fremde")
local _, abzug = D.maschinen(1, st); T.eq(abzug, 15000, "Abzug")
st.fz[1].rest = 90000
T.eq(wert({ id = "maschinenNetto" }), 30000, "nie unter null je Fahrzeug")
st.fz = {}
maschine(40000, "gebraucht", 1, { price = 25000 })
T.eq(wert({ id = "maschinenNetto" }), 75000, "hoechstens der Preis am Fahrzeug")
D.gekauft(1, { uniqueId = "gebraucht", configFileName = "x", getName = function() return "g" end }, 18000)
T.eq(wert({ id = "maschinenNetto" }), 68000, "hoechstens der bezahlte Preis aus dem Kauf")
maschine(6000, "gebraucht2", 1, { price = 25000 })
D.gekauft(1, { uniqueId = "gebraucht2", configFileName = "x", getName = function() return "g" end }, 10000)
T.eq(wert({ id = "maschinenNetto" }), 76500, "gealterte Maschine zaehlt mit mindestens 85 % vom bezahlten Preis")
Stub.save(); setup({ keepFiles = true, welt = "alt" })
T.eq(st.gruend.kauf.gebraucht, 18000, "bezahlter Preis gespeichert")

-- ------------------------------------------------------------------ Land ohne Pacht, mehrere Tierarten, Fabriken
setup()
Gr.land(3)
T.eq(wert({ id = "hektarEigen" }), 3, "eigene Hektar")
local alt = BtrGame
BtrGame = {}
BtrGame.pachtVertraege = function(farmId) return farmId == 1 and { { farmlandId = 1 }, { farmlandId = 2 } } or {} end
T.eq(wert({ id = "hektarEigen" }), 2, "Pacht zaehlt nicht")
BtrGame = alt
Gr.stall(1, 12); Gr.stall(2, 40); Gr.stall(3, 7); Gr.stall(4, 50); Gr.stall(2, 500, 2)
T.eq(wert({ id = "tiere", tier = { "COW" } }), 12, "Kuehe")
T.eq(wert({ id = "tiere", tier = { "PIG", "SHEEP" } }), 47, "Schweine und Schafe zusammen, nur eigene")
T.eq(wert({ id = "staelle", tier = { "PIG", "SHEEP", "CHICKEN" } }), 3, "Staelle")
Gr.fabrik(); Gr.fabrik()
T.eq(wert({ id = "fabrikenBesitz" }), 2, "Fabriken")

-- ------------------------------------------------------------------ kleinster Monatsendwert der letzten 3 Monate
setup()
T.ok(waehle("klein"), "klein")
local m = maschine(60000, "m")
monate(2)
g_currentMission.vehicleSystem.vehicles = {}
monate(1)
g_currentMission.vehicleSystem.vehicles = { m }
monate(1)
T.eq(wert({ id = "maschinenNetto" }), 60000, "jetzt wieder da")
T.eq(wert({ id = "maschinenNetto" }, true), 0, "aber im 3-Monats-Fenster war nichts da")
monate(2)
T.eq(darl().et[1].s, "ok", "nach drei vollen Monaten zaehlt es")

-- ------------------------------------------------------------------ Einnahmen: Quellen, Tierhandel als Gewinn, Zukauf
setup()
T.ok(waehle("mittel", "milch"), "Milch")
for _, e in ipairs(darl().et) do e.nach = 100 end
buche(1000, "harvestIncome"); buche(2000, "soldMilk"); buche(3000, "soldProducts"); buche(400, "soldWood")
buche(50, "soldBales"); buche(600, "incomeBga"); buche(700, "missionIncome")
buche(5000, "soldAnimals"); buche(-3000, "newAnimalsCost")
buche(9000, "soldVehicles"); buche(8000, "invoiceIncome"); buche(7000, "grantReceived"); buche(100, "other")
buche(20000, "ganzNeu"); buche(20000, "ganzNeu")
monate(1)
T.eq(wert({ id = "einnahmen" }), 7750 + 2000, "Ernte, Milch, Produkte, Holz, Ballen, BGA, Auftraege, Tiergewinn")
T.eq(wert({ id = "einnahmen", quelle = "produkte" }), 3000, "nur Fabrikprodukte")
local _, n = string.gsub(modLog(), "Einnahmeart 'ganzNeu' ist unbekannt", "")
T.eq(n, 1, "unbekannte Quelle genau einmal im Log")
T.ok(string.find(modLog(), "soldVehicles", 1, true) == nil, "bekannte Ausnahmen nicht")
buche(-4000, "newAnimalsCost"); buche(-500, "purchasePallets"); D.zukauf(1, 250)
monate(1)
T.eq(wert({ id = "einnahmen" }), 7750 - 750, "Tierverlust zaehlt als null, Zukauf wird abgezogen")
T.eq(wert({ id = "einnahmen", quelle = "produkte" }), 2250, "auch bei Fabrikprodukten")
T.eq(darl().beste, 9750, "beste 12 Monate gemerkt")
monate(12)
T.eq(wert({ id = "einnahmen" }), 0, "nur die letzten 12 aktiven Monate"); T.eq(darl().beste, 9750, "das beste Jahr bleibt")

-- ------------------------------------------------------------------ allein: eigene Zahlen
local function spieler(uid)
    local c = Stub.newConnection(1, false)
    c.uid = uid
    g_currentMission.connectionsToPlayer[c] = { farmId = 1 }
    return c
end
local k = { id = "maschinenNetto", wert = 50000, allein = 40000 }
setup()
g_currentMission.connectionsToPlayer = {}
T.ok(waehle("klein"), "klein")
T.eq(D.soll(darl(), k), 50000, "niemand gesehen: die hoeheren Zahlen")
g_currentMission.connectionsToPlayer = {}
spieler("a")
monate(2)
T.eq(D.soll(darl(), k), 40000, "allein")
darl().et[1].nach = 100
local zweiter = spieler("b")
D.minute()
g_currentMission.connectionsToPlayer[zweiter] = nil
T.eq(D.soll(darl(), k), 50000, "ein zweiter war da (auch nur kurz)")
monate(13)
T.eq(D.soll(darl(), k), 40000, "ein Jahr lang wieder allein")
setup()
g_currentMission.connectionsToPlayer = {}
T.ok(waehle("klein"), "klein"); spieler("a")
maschine(42000, "m1")
monate(6)
T.eq(darl().et[1].s, "ok", "allein reichen 40.000")
