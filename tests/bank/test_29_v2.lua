-- Bank: Startpakete v2 - Zusatzrate, vorzeitig, Nachfrist, Zwischenziel, Messregeln, Insolvenz-Verwertung,
-- Schuld bleibt beim Spieler, Mutkarten. Testdaten aus gruender_attrappe.lua.
loadFileFn(MOD_ROOT .. "tests/bank/gruender_attrappe.lua")
local setup, waehle, darl, vertrag, maschine, monate, buche, sauber, brief = Gr.setup, Gr.waehle, Gr.darl, Gr.vertrag,
    Gr.maschine, Gr.monate, Gr.buche, Gr.sauber, Gr.brief

local function hart()
    local def = B.PAKETE[1]
    def.vorzeitig = "verfehlt"
    local e = def.etappen.alle[1]
    e.verfehlt = { { art = "strafe", betrag = 10000, raten = 4 }, { art = "rueckzahlplan", anteilRestschuld = 100, monate = 5 },
        { art = "zusatzrate", prozent = 35, freibetrag = 5000, monate = 24 } }
    e.unter50 = nil
    e.nachfrist = { monate = 6, ab = 80, faktor = 2 }
    return e
end

-- ------------------------------------------------------------------ Zusatzrate und ganzer Kredit
setup(); hart()
T.ok(waehle("klein"), "klein"); f1.money = 500000
monate(5); buche(180000, "harvestIncome"); monate(1)
T.eq(darl().beste, 180000, "bestes Jahr")
local raten, zusatz = 0, nil
for _, f in ipairs(st.fz) do
    if f.gr == 2 and f.betrag == 3500 * 24 then zusatz = f end
end
T.ok(zusatz ~= nil and zusatz.monate == 24, "35 % von (15.000 - 5.000), 24 Monate")
T.eq(vertrag(), nil, "Darlehen ganz in den Rueckzahlplan"); T.eq(vertrag(3).monate, 5, "in 5 Raten")
T.ok(brief("hw_bank_gr_post_zusatz") ~= nil, "Brief"); sauber("verfehlt hart")

-- ------------------------------------------------------------------ vorzeitig raus zaehlt wie verfehlt
setup(); hart()
T.ok(waehle("klein"), "klein"); f1.money = 500000
T.eq(D.gebuehr(darl()), 0, "keine Gebuehr")
local konto, rest = f1.money, vertrag().rest
T.ok(B.finanz.abloesen(1, vertrag().id, conn), "zurueckgezahlt")
T.eq(f1.money, konto - rest, "nur die Restschuld"); T.eq(darl().et[1].s, "verfehlt", "wie verfehlt")
T.ok(vertrag(2) ~= nil, "Strafe kommt"); T.eq(darl().stand, "fertig", "Paket zu Ende")

-- ------------------------------------------------------------------ knapp mit heutigem Stand, Fehlendes doppelt
setup(); local e = hart()
e.k = { { id = "einnahmen", wert = 1000 } }
T.ok(waehle("klein"), "klein")
monate(5); maschine(60000, "spaet"); buche(900, "harvestIncome"); monate(1)
T.eq(darl().et[1].s, "nachfrist", "spaet gekauft ist knapp, nicht verfehlt")
T.eq(darl().et[1].k[1].rest, 200, "100 fehlen, doppelt neu verdienen")
T.ok(Gr.alleTexte() and table.concat(Gr.alleTexte and { Gr.alleTexte() }, ""):find("200", 1, true) ~= nil, "Anzeige nennt es")
monate(2); buche(150, "harvestIncome"); monate(1)
T.eq(darl().et[1].s, "nachfrist", "150 reichen nicht")
local vorher = vertrag().rest
buche(50, "harvestIncome"); monate(1)
T.eq(darl().et[1].s, "ok", "200 neu verdient und Maschinen 3 Monate da")
T.ok(vorher - vertrag().rest < 5000, "in der Nachfrist geschafft: kein Geschenk, nur die Tilgung")

-- ------------------------------------------------------------------ Zwischenziel (Molkerei) mit fester Strafe
setup()
local def = B.PAKETE[2]
def.etappen.milch[1].verfehlt = { { art = "strafe", betrag = 3000, anteilBestesEinnahmenJahr = 0, hoechstens = 3000, raten = 12 } }
T.ok(waehle("mittel", "milch"), "milch")
monate(3)
T.eq(vertrag(2).betrag, 3000, "feste Strafe"); T.eq(darl().stand, "offen", "Vertrag laeuft weiter")
T.ok(brief("hw_bank_gr_post_pruefung") ~= nil, "eigener Brief")

-- ------------------------------------------------------------------ Messregeln
setup()
T.ok(waehle("klein"), "klein"); darl().et[1].nach = 100
buche(1000, "missionIncome"); D.lohnfabrik(1, 1000); buche(500, "missionIncome")
buche(2000, "soldProducts"); D.wolle(1, 800)
monate(1)
T.eq(D.einnahmen(darl(), "auftraege"), 500, "Lohnfabrik ist kein Auftrag")
T.eq(D.einnahmen(darl(), "produkte"), 1200, "Wolle ist kein Produkt")
T.eq(D.einnahmen(darl()), 3500, "insgesamt zaehlt alles Geld vom Hof")
T.eq(D.QUELLEN.soldWool, nil, "die Statistik gibt es nicht")
g_currentMission.animalSystem.getSubTypeByIndex = function(_, i) return { name = i == 2 and "GOAT" or "SHEEP_BLACK" } end
local stall = Gr.stall(3, 30)
stall.price = 50000
function stall:getClusters() return { { age = 12, numAnimals = 10, subTypeIndex = 1 }, { age = 3, numAnimals = 15, subTypeIndex = 1 },
    { age = 20, numAnimals = 5, subTypeIndex = 2 } } end
local k = { id = "tiere", tier = { "SHEEP" }, alter = { SHEEP = 8 }, ohne = "GOAT" }
T.eq((D.messen(1, st, darl(), k, 1)), 10, "nur erwachsene Schafe")
local klein = Gr.stall(4, 5); klein.price = 3000
T.eq((D.messen(1, st, darl(), { id = "staelle", tier = { "SHEEP", "CHICKEN" }, mindestpreis = 40000 }, 1)), 1, "kleiner Stall zaehlt nicht")

-- ------------------------------------------------------------------ Insolvenz verwertet alles ausser dem Hofplatz
setup()
T.ok(waehle("klein"), "klein")
for i = 1, 40 do g_farmlandManager.besitz[i] = i <= 3 and 1 or nil end
g_farmlandManager:getFarmlandById(1).defaultFarmProperty = true
VehiclePropertyState = VehiclePropertyState or { OWNED = 1 }
HW.vehicles.verwertbar = function(v) return v.ownerFarmId == 1 end
HW.vehicles.inUse = function() return false end
HW.vehicles.freimachen = function() end
HW.vehicles.remove = function(v)
    for i, x in ipairs(g_currentMission.vehicleSystem.vehicles) do
        if x == v then table.remove(g_currentMission.vehicleSystem.vehicles, i) return true end
    end
    return false
end
maschine(20000, "m")
g_fillTypeManager = g_fillTypeManager or {}
g_fillTypeManager.getFillTypeByIndex = function() return { pricePerLiter = 0.5 } end
local function lager(liter)
    local s = { fillLevels = { [7] = liter } }
    function s:setFillLevel(x, art) self.fillLevels[art] = x end
    return s
end
local function gebaeude(flaeche, wert, extra)
    local o = Gr.gebaeude(extra or {})
    o.farmlandId, o.weg = flaeche, false
    o.getSellPrice = function() return wert end
    function o:delete() self.weg = true end
    return o
end
local haus = gebaeude(1, 9000)
local silo = gebaeude(2, 10000, { spec_silo = { storages = { lager(4000) } } })
local tiere = { { numAnimals = 4, getSellPrice = function() return 1000 end } }
local kuehe = gebaeude(3, 30000, { spec_husbandryAnimals = { clusterSystem = {
    addPendingRemoveCluster = function() end, updateNow = function() tiere = {} end } } })
function kuehe:getClusters() return tiere end
function kuehe:getNumOfAnimals() return #tiere end
local schuld = vertrag().rest
f1.money = 25000
T.ok(D.insolvenz(1, st, darl()), "Verfahren")
T.ok(not haus.weg, "Hofplatz bleibt"); T.ok(silo.weg and kuehe.weg, "Gebaeude weg")
T.eq(g_farmlandManager.besitz[1], 1, "Hofplatz-Flaeche bleibt"); T.eq(g_farmlandManager.besitz[2], nil, "auch bebautes Land")
T.eq(#tiere, 0, "Tiere weg"); T.eq(silo.spec_silo.storages[1].fillLevels[7], 0, "Silo leer")
T.eq(darl().ins.schuld, schuld - (10000 + 2000 + 4000 + 5000 + 15000 + 30000), "alles angerechnet")

-- ------------------------------------------------------------------ Hof geloescht: Schuld bleibt beim Spieler
darl().ins.schuld, darl().ins.bezahlt = 8000, 1000
D.hofGeloescht(1, st)
T.eq(B.schulden["spieler-a"], 7000, "offen gemerkt")
Stub.save(); setup({ keepFiles = true, welt = "alt" })
T.eq(B.schulden["spieler-a"], 7000, "gespeichert")
st.gruend = { ab = HW.month(), aktiv = 0, wer = "", nein = false }
B.gruender.kennen(1, st)
T.eq(darl().stand, "insolvent", "neuer Hof faengt im Verfahren an"); T.eq(darl().ins.schuld, 7000, "Summe")
T.eq(B.schulden["spieler-a"], nil, "uebernommen"); T.ok(brief("hw_bank_gr_post_uebernahme") ~= nil, "Brief")

-- ------------------------------------------------------------------ Mutkarten
local function mit(mut, v, vorher)
    setup()
    if vorher ~= nil then vorher() end
    local args = Gr.args("klein", nil, v)
    args.mut = mut
    return D.waehlen(1, args, conn)
end
T.ok(not mit("ehrenwort"), "ohne Auftragsbuch nicht waehlbar")
T.ok(Gr.meldung("hw_bank_gr_mut_nicht") ~= nil, "mit Grund")
T.ok(mit("keine"), "ueberspringen"); T.eq(darl().mutkarte, nil, "keine Karte")

T.ok(mit("schuldenbremse"), "Schuldenbremse")
T.eq(darl().mutkarte.wert, 10000, "10 % vom Darlehen")
maschine(60000, "m"); f1.money = 500000
T.ok(B.finanz.sonder(1, vertrag().id, 10000, conn), "extra getilgt")
local rest = vertrag().rest
monate(6)
T.eq(darl().mutkarte.s, "ok", "geschafft"); T.eq(darl().et[1].s, "ok", "Hauptvertrag auch")
T.ok(vertrag().rest < rest - 5000 - 10000 + 1, "beide Erlasse"); T.ok(brief("hw_bank_gr_post_mut_ja") ~= nil, "Brief")
sauber("Mutkarte geschafft")

T.ok(mit("schuldenbremse"), "noch einmal"); maschine(60000, "m")
monate(6)
T.eq(darl().et[1].s, "ok", "Hauptvertrag bleibt geschafft"); T.eq(darl().mutkarte.s, "gebrochen", "Karte gebrochen")
T.eq(vertrag(2).betrag, D.euro(8000), "kleine Strafe"); T.eq(vertrag(2).monate, 12, "12 Raten")
sauber("Mutkarte gebrochen")

-- Auftragsbuch: Vertraege, Lose, Stammkunden, Lohnfabrik ueber die Haken
local AK = { book = { rep = { [1] = { a = 8, b = 2 } } }, getRepLevel = function(p) return p >= 8 and 3 or 1 end,
    closeContract = function(c, state) c.state = state end, notifyFarm = function() end }
local function mitBuch()
    local altEnv = HW.access.env
    HW.access.env = function(mod, name) if mod == "FS25_Auftragsketten" then return AK end return altEnv(mod, name) end
end
T.ok(mit("ehrenwort", nil, mitBuch), "Ehrenwort"); darl().mutkarte.wert = 2
T.ok(D.hakenAuftragsbuch(), "Haken")
for _ = 1, 2 do AK.closeContract({ kind = "season", farmId = 1, state = "active" }, "done") end
AK.closeContract({ kind = "season", farmId = 1, state = "offer" }, "done")
AK.closeContract({ kind = "lot", farmId = 1, state = "active" }, "done")
AK.closeContract({ kind = "season", farmId = 2, state = "active" }, "done")
AK.closeContract({ kind = "season", farmId = 1, state = "active" }, "missed")
T.eq(darl().mut.done, 2, "erfuellt"); T.eq(darl().mut.lose, 1, "Los"); T.eq(darl().mut.missed, 1, "verpasst")
local _, ok = D.mutStand(1, darl()); T.ok(ok, "zwei erfuellt, einer verpasst: gehalten")
darl().mut.missed = 3
_, ok = D.mutStand(1, darl()); T.ok(not ok, "zu viele verpasst")
darl().mutkarte = { id = "stammkunde", wert = 1, s = "offen" }
local n; n, ok = D.mutStand(1, darl()); T.eq(n, 1, "ein Stammkunde"); T.ok(ok, "reicht")
buche(900, "missionIncome"); AK.notifyFarm(1, "akb_farm_tollPaid", "Muehle", "1000", "Mehl", "$900")
monate(1)
T.eq(D.einnahmen(darl(), "auftraege"), 0, "Lohnfabrik-Geld ueber den Haken erkannt")

T.ok(mit("alterFreund"), "alter Freund")
D.gekauft(1, { uniqueId = "neu", age = 12, operatingTime = 0, getName = function() return "n" end }, 100)
D.gekauft(1, { uniqueId = "alt", age = 70, operatingTime = 3600000, getName = function() return "a" end }, 100)
maschine(100, "alt", 1, { operatingTime = 3 * 3600000 })
HW.vehicles.find = function(_, uid) for _, v in ipairs(g_currentMission.vehicleSystem.vehicles) do if v.uniqueId == uid then return v end end end
T.eq((D.mutStand(1, darl())), 2, "zwei Stunden mit dem alten")

T.ok(mit("bunterAcker"), "Bunter Acker")
local altFrucht = g_fruitTypeManager
g_fruitTypeManager = { getFruitTypeIndexByFillTypeIndex = function(_, i) return i <= 5 and i or nil end }
local altName = g_fillTypeManager.getFillTypeNameByIndex
g_fillTypeManager.getFillTypeNameByIndex = function(_, i) return "WARE" .. i end
D.mutErnte(1, 12000, 1); D.mutErnte(1, 9999, 2); D.mutErnte(1, 50000, 3); D.mutErnte(1, 50000, 9); D.mutErnte(2, 50000, 4)
T.eq((D.mutStand(1, darl())), 2, "nur Feldfruechte ab 10.000 l, nur vom eigenen Hof")
D.mutErnte(1, 1, 2)
T.eq((D.mutStand(1, darl())), 3, "die dritte Frucht")
Stub.save(); setup({ keepFiles = true, welt = "alt" })
T.eq((D.mutStand(1, darl())), 3, "gespeichert")
g_fruitTypeManager = altFrucht; g_fillTypeManager.getFillTypeNameByIndex = altName

T.ok(mit("winterfest"), "Winterfest")
darl().et[1].nach = 24
for i = 1, 24 do buche(100, "soldMilk"); buche(999, "harvestIncome"); monate(1) end
T.eq(darl().mut.winter, 300, "nur Dezember bis Februar des letzten Jahrs, ohne Ernte")
-- welche drei Monate: je Kalendermonat ein anderer Betrag
T.ok(mit("winterfest"), "Winterfest noch einmal")
darl().et[1].nach = 24
local erwartet, ab = 0, HW.month() + 12
for i = 1, 24 do
    local kal = HW.monthOfYear()
    if HW.month() >= ab and (kal == 12 or kal <= 2) then erwartet = erwartet + kal * 1000 end
    buche(kal * 1000, "soldMilk"); monate(1)
end
T.eq(erwartet, 15000, "Aufbau: Dezember, Januar, Februar")
T.eq(darl().mut.winter, erwartet, "Dezember bis Februar, nicht Oktober bis Dezember")
