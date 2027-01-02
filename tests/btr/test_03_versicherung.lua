-- btr V1/V5: Versicherung, Praemie, Zahlweise, Schadensereignisse, Schadenfreiheit, HU
local farm
local function neu(o)
    o = o or {}
    reloadMod(o)
    Stub.start()
    Stub.einfuehrungAus()
    HW.settings.setOn("V4", false)      -- Preisniveau bleibt 1,0, solange ein Test es nicht selbst setzt
    HW.settings.set("V1", "praemieHagelHa", 15)    -- Rechenweg der Praemie mit den alten, runden Zahlen; Vorgabe 60 steht in test_07_wetter
    Stub.fuhrpark()
    farm = g_farmManager:getFarmById(1)
    farm.booked = {}
end
local function summeStat(stat)
    local s = 0
    for _, b in ipairs(farm.booked) do if b.stat == stat then s = s + b.amount end end
    return s
end

-- ohne Wahl: keine Versicherung, keine Praemie (nur die Ereignis-Chance 0 gesetzt, damit nichts passiert)
neu()
HW.settings.set("V1", "ereignisChance", 0)
Stub.nextMonth(2)
T.eq(HWBtr.Z.farms[1].paket, "keine", "ohne Wahl bleibt es bei keiner Versicherung")
T.eq(summeStat("vehicleRunningCost"), 0, "ohne Wahl keine Praemie")

-- Vertragsmodell (Entscheidung Alex): Der Vertrag laeuft IMMER ein Jahr ab Beginn. Einstieg im April (Monat 4):
-- volle Jahrespraemie 3.000 in zwoelf Raten zu 250, Laufzeit bis Monat 16.
neu()
HW.settings.set("V1", "ereignisChance", 0)
HW.plan.set(1, "btr_versicherung", "basis")
Stub.nextMonth(1)    -- April
local f = HWBtr.Z.farms[1]
T.eq(f.paket, "basis", "Versicherung beginnt zum Monatswechsel")
T.eq(f.jahrespraemie, 3000, "volle Jahrespraemie, auch beim Einstieg mitten im Kalenderjahr")
T.eq(f.vertragBis, 16, "Vertrag laeuft zwoelf Monate (Monat 4 bis vor Monat 16)")
T.eq(f.restMonate, 11, "eine von zwoelf Raten gezahlt")
T.eq(summeStat("vehicleRunningCost"), -250, "erste Rate 250 als vehicleRunningCost (Betriebsausgabe)")
Stub.nextMonth(11)    -- bis zum letzten Vertragsmonat (Monat 15)
f = HWBtr.Z.farms[1]
T.eq(f.restMonate, 0, "alle zwoelf Raten gezahlt"); T.eq(f.bezahlt, 3000, "gezahlt = Jahrespraemie")
T.eq(summeStat("vehicleRunningCost"), -3000, "Summe der Raten")
-- Laufzeitende ohne Kuendigung: verlaengert sich um ein Jahr; schadenfreies Jahr -> Klasse 1 -> 8 % Rabatt auf 3.000
Stub.nextMonth(1)
f = HWBtr.Z.farms[1]
T.eq(f.paket, "basis", "ohne Kuendigung verlaengert sich der Vertrag"); T.eq(f.vertragBis, 28, "um genau ein Jahr")
T.eq(f.sf, 1, "schadenfreies Jahr: Klasse 1"); T.eq(f.jahrespraemie, 2760, "neue Jahrespraemie mit 8 % Rabatt"); T.eq(f.restMonate, 11, "Rate 1 von 12 gezahlt")
T.eq(summeStat("vehicleRunningCost"), -3000 - 230, "erste Rate des zweiten Jahres 2760/12 = 230")

-- Paket wechselt erst zum Laufzeitende
neu()
HW.settings.set("V1", "ereignisChance", 0)
HW.plan.set(1, "btr_versicherung", "basis"); Stub.nextMonth(1)
HW.plan.set(1, "btr_versicherung", "voll"); Stub.nextMonth(3)
T.eq(HWBtr.Z.farms[1].paket, "basis", "Wechsel auf Voll mitten im Vertragsjahr gilt noch nicht")
local rows = HWBtr.Menu.bankRows(1)
local gefunden, laufzeit = false, false
for _, r in ipairs(rows) do
    if r.textKey == "hw_btr_row_vers_wechsel_voll" then gefunden = true end
    if r[1] == "hw_btr_l_bis" then laufzeit = true end
end
T.ok(gefunden, "Menue zeigt den vorgemerkten Wechsel"); T.ok(laufzeit, "Menue zeigt Laufzeit und Kuendigungstermin")
do
    local da = false
    for _, r in ipairs(rows) do if r.textKey == "hw_btr_row_vers_preis" then da = true end end
    T.ok(da, "Satz: der laufende Vertrag bleibt beim alten Beitrag")
end
Stub.nextMonth(8)    -- Monat 15: noch im alten Vertragsjahr
T.eq(HWBtr.Z.farms[1].paket, "basis", "bis zum Laufzeitende gilt Basis")
Stub.nextMonth(1)    -- Monat 16: Laufzeitende
T.eq(HWBtr.Z.farms[1].paket, "voll", "zum Laufzeitende gilt Voll"); T.eq(HWBtr.Z.farms[1].vertragBis, 28, "neues Vertragsjahr")

-- Kuendigung nur zum Laufzeitende, keine Erstattung mitten im Jahr
neu()
HW.settings.set("V1", "ereignisChance", 0)
HW.plan.set(1, "btr_versicherung", "basis"); Stub.nextMonth(1)
HW.plan.set(1, "btr_versicherung", "keine"); Stub.nextMonth(2)
T.eq(HWBtr.Z.farms[1].paket, "basis", "Kuendigung wirkt nicht mitten im Vertragsjahr")
Stub.nextMonth(9)    -- Monat 15
T.eq(HWBtr.Z.farms[1].paket, "basis", "bis zum Laufzeitende versichert")
T.eq(summeStat("vehicleRunningCost"), -3000, "das ganze Jahr wird bezahlt, keine Erstattung")
Stub.nextMonth(1)    -- Monat 16
T.eq(HWBtr.Z.farms[1].paket, "keine", "zum Laufzeitende endet die Versicherung")
T.eq(HWBtr.Z.farms[1].restMonate, 0, "keine Raten mehr")
local vor = summeStat("vehicleRunningCost")
Stub.nextMonth(3)
T.eq(summeStat("vehicleRunningCost"), vor, "nach der Kuendigung wird nichts mehr berechnet")

-- Kuendigungsfrist: zu spaet gekuendigt -> der Vertrag verlaengert sich um ein Jahr (Frist 1 Monat)
neu()
HW.settings.set("V1", "ereignisChance", 0)
HW.plan.set(1, "btr_versicherung", "basis"); Stub.nextMonth(1)      -- Beginn Monat 4, laeuft bis 16
T.eq(HWBtr.Vers.kuendbarBis(HWBtr.Z.farms[1]), 14, "Kuendigung muss bis Ende Monat 14 in der Jahresplanung stehen")
Stub.nextMonth(11)                                                   -- Monat 15 (letzter Vertragsmonat)
HW.plan.set(1, "btr_versicherung", "keine")                          -- zu spaet
local conn = Stub.newConnection(1, false)
Stub.nextMonth(1)                                                    -- Monat 16
T.eq(HWBtr.Z.farms[1].paket, "basis", "zu spaet gekuendigt: Vertrag verlaengert sich"); T.eq(HWBtr.Z.farms[1].vertragBis, 28, "um ein Jahr")
local hinweis = false
for _, p in ipairs(conn.sent) do if p.className == "HWNoticeEvent" and p.event.textKey == "hw_btr_vertrag_verlaengert_frist" then hinweis = true end end
T.ok(hinweis, "der Hof erfaehrt, dass die Kuendigung zu spaet kam")
Stub.nextMonth(12)                                                   -- Monat 28: jetzt stand die Kuendigung rechtzeitig
T.eq(HWBtr.Z.farms[1].paket, "keine", "ein Jahr spaeter endet der Vertrag")
-- rechtzeitig: Wahl im vorletzten Monat gesetzt, beim Monatswechsel in den letzten Monat gesehen
neu()
HW.settings.set("V1", "ereignisChance", 0)
HW.plan.set(1, "btr_versicherung", "basis"); Stub.nextMonth(1)
Stub.nextMonth(10)                                                   -- Monat 14
HW.plan.set(1, "btr_versicherung", "keine")
Stub.nextMonth(2)                                                    -- Monat 16
T.eq(HWBtr.Z.farms[1].paket, "keine", "rechtzeitig gekuendigt (ein Monat vor Ablauf): Vertrag endet")

-- Jahreszahlung mit Skonto (V5): 3.000 minus 3 % = 2.910, einmal je Vertragsjahr
neu()
HW.settings.set("V1", "ereignisChance", 0)
HW.plan.set(1, "btr_versicherung", "basis"); HW.plan.set(1, "btr_zahlweise", "jaehrlich")
Stub.nextMonth(1)
T.eq(summeStat("vehicleRunningCost"), -2910, "Jahresvorauszahlung mit 3 % Skonto")
T.eq(HWBtr.Z.farms[1].restMonate, 0, "keine weiteren Raten")
T.eq(HWBtr.Z.farms[1].ersparnis, 90, "Skonto-Ersparnis gemerkt")
Stub.nextMonth(3)
T.eq(summeStat("vehicleRunningCost"), -2910, "in den Folgemonaten nichts")
-- wer fuers Jahr gezahlt hat, kann nicht mitten drin kuendigen: kein Geld zurueck, Schutz bleibt
HW.plan.set(1, "btr_versicherung", "keine"); Stub.nextMonth(2)
T.eq(HWBtr.Z.farms[1].paket, "basis", "Jahreszahler bleibt bis zum Laufzeitende versichert")
T.eq(summeStat("vehicleRunningCost"), -2910, "keine Erstattung")
-- Skonto aus
neu()
HW.settings.set("V1", "ereignisChance", 0)
HW.settings.setOn("V5", false)
HW.plan.set(1, "btr_versicherung", "basis"); HW.plan.set(1, "btr_zahlweise", "jaehrlich")
Stub.nextMonth(1)
T.eq(summeStat("vehicleRunningCost"), -3000, "V5 aus: Jahreszahlung ohne Skonto")

-- Voll: Hagel- und Tierzuschlag als propertyMaintenance
neu()
HW.settings.set("V1", "ereignisChance", 0)
Stub.addField(1, 40, true); Stub.addFarmland(1, 1, 100000)
Stub.addHusbandry(1, 20)
HW.plan.set(1, "btr_versicherung", "voll"); HW.plan.set(1, "btr_zahlweise", "jaehrlich")
Stub.nextMonth(1)     -- April: Frucht steht
f = HWBtr.Z.farms[1]
-- Maschinen 3.000 + Hagel 40 ha x 15 + Tiere 20 x 5 = 3.700, minus 3 % = 3.589
T.eq(f.jahrespraemie, 3700, "Voll: Jahrespraemie")
T.eq(summeStat("vehicleRunningCost"), -2910, "Maschinenteil als vehicleRunningCost (nach Skonto)")
T.eq(summeStat("propertyMaintenance"), -679, "Sachteil als propertyMaintenance (nach Skonto)")
T.eq(summeStat("vehicleRunningCost") + summeStat("propertyMaintenance"), -3589, "Summe mit Skonto")

-- Praemie wird vom Preisniveau mitgenommen
neu()
HW.settings.set("V1", "ereignisChance", 0)
HW.setIndex("btr", 1.1)
HW.plan.set(1, "btr_versicherung", "basis"); Stub.nextMonth(1)
T.eq(HWBtr.Z.farms[1].jahrespraemie, 3300, "Praemie 3.000 x 1,1")

-- ------------------------------------------------------------------ Schadensereignisse

-- Maschinenbruch mit Basis-Paket
neu()
HW.settings.set("V1", "ereignisChance", 100)
HW.plan.set(1, "btr_versicherung", "basis")
HWBtr.Vers.rng = Stub.rngFolge({ 0.5, 0.0, 0.0, 0.5 })      -- Chance, Art=Maschine, Fahrzeug 1, Sprung 25 Punkte
local geld0 = farm.money
Stub.nextMonth(1)
local v1 = g_currentMission.vehicleSystem.vehicles[1]
T.near(v1.damage, 0.25, "Maschinenbruch: Schaden am Fahrzeug springt um 25 Punkte")
T.eq(HWBtr.Z.farms[1].letztesEreignis, HW.month(), "Ereignis gemerkt")
-- Reparatur 200.000 x 0,3 x 0,25 = 15.000; Selbstbehalt 1.000; Erstattung 14.000
T.eq(summeStat("hwBtrPayout"), 14000, "Erstattung = Reparatur minus Selbstbehalt")
T.eq(summeStat("vehicleRunningCost"), -250, "Praemie weiter als Betriebsausgabe")
T.near(farm.money, geld0 + 14000 - 250, "Kontostand")
T.eq(HWBtr.Z.farms[1].huFrei.v1, HW.month() + 2, "Fahrzeug zwei Monate HU-frei")
T.eq(HWBtr.huFreiBis(1, "v1"), HW.month() + 2, "Modul 1 kann die Freistellung abfragen")
T.eq(HWBtr.Z.farms[1].schadenImJahr, true, "regulierter Schaden gemerkt (Schadenfreiheit)")
-- Steuer: Auszahlung ist steuerpflichtige Einnahme, Praemie Ausgabe; bei BankCredit zaehlt sie nicht
local st = g_currentMission.RedTape.TaxSystem:statement(1)
T.eq(st.totalTaxableIncome, 14000, "Auszahlung bei RedTape steuerpflichtig")
T.eq(st.totalExpenses, 250, "Praemie bei RedTape Betriebsausgabe")
T.ok(not T.logHas("Uncategorised"), "kein Uncategorised im Log")
T.eq(Stub.income[1], nil, "Auszahlung zaehlt bei BankCredit nicht als Einkommen")
T.ok(T.logHas("Schadensereignis maschine"), "Ereignis steht im Log")
-- Takt: im naechsten Monat kein weiteres Ereignis
HWBtr.Vers.rng = Stub.rngFolge({ 0.5, 0.0, 0.0, 0.5 })
local v2d = g_currentMission.vehicleSystem.vehicles[2].damage
Stub.nextMonth(1)
T.near(g_currentMission.vehicleSystem.vehicles[2].damage, v2d, "Takt: kein zweites Ereignis im Folgemonat")
Stub.nextMonth(1)
T.near(g_currentMission.vehicleSystem.vehicles[2].damage, v2d, "Takt: auch nicht im uebernaechsten Monat")
Stub.nextMonth(1)
T.ok(HWBtr.Z.farms[1].letztesEreignis == HW.month(), "nach drei Monaten wieder ein Ereignis")
-- Schadenfreiheit: Schaden im Jahr kostet zwei Klassen (Klasse 0 bleibt 0)
HW.settings.set("V1", "ereignisChance", 0)
Stub.nextMonth(12)
T.eq(HWBtr.Z.farms[1].sf, 0, "regulierter Schaden: keine Schadenfreiheit gesammelt")

-- Selbstbehalt hoeher als Schaden: nichts erstattet, kein HU-frei, kein Schadensfall fuer die Klasse
neu()
HW.settings.set("V1", "ereignisChance", 100); HW.settings.set("V1", "schadenMinPct", 1); HW.settings.set("V1", "schadenMaxPct", 1)
HW.plan.set(1, "btr_versicherung", "basis")
HWBtr.Vers.rng = Stub.rngFolge({ 0.5, 0.0, 0.0, 0.0 })       -- 1 Punkt: 200.000 x 0,3 x 0,01 = 600
Stub.nextMonth(1)
T.eq(summeStat("hwBtrPayout"), 0, "Schaden unter dem Selbstbehalt: keine Erstattung")
T.eq(HWBtr.Z.farms[1].huFrei.v1, nil, "ohne Auszahlung keine HU-Freistellung")
T.eq(HWBtr.Z.farms[1].schadenImJahr, false, "ohne Auszahlung kein Schadensfall")

-- ohne Versicherung: Maschinenschaden trifft trotzdem (Voreinstellung), ohne Erstattung
neu()
HW.settings.set("V1", "ereignisChance", 100)
HWBtr.Vers.rng = Stub.rngFolge({ 0.5, 0.0, 0.0, 0.5 })
Stub.nextMonth(1)
T.near(g_currentMission.vehicleSystem.vehicles[1].damage, 0.25, "ohne Versicherung: Schaden am Fahrzeug")
T.eq(summeStat("hwBtrPayout"), 0, "ohne Versicherung keine Erstattung")
-- ... ausser Alex schaltet es ab
neu()
HW.settings.set("V1", "ereignisChance", 100); HW.settings.set("V1", "ereignisOhne", 0)
HWBtr.Vers.rng = Stub.rngFolge({ 0.5, 0.0, 0.0, 0.5 })
Stub.nextMonth(1)
T.near(g_currentMission.vehicleSystem.vehicles[1].damage, 0, "ereignisOhne=0: Hof ohne Versicherung bleibt verschont")

-- Hagel (alter Wuerfel, wetterAn = 0): nur Geld, kein Eingriff in Feld. Der Hagel aus dem Spielwetter steht in test_07_wetter.
neu()
HW.settings.set("V1", "wetterAn", 0)
HW.settings.set("V1", "ereignisChance", 100)
Stub.addField(1, 10, true); Stub.addFarmland(1, 1, 100000)
HW.plan.set(1, "btr_versicherung", "voll")
HWBtr.Vers.rng = Stub.rngFolge({ 0.5, 0.60 })        -- Art: 0,6 x 100 = 60 -> Hagel (50..75)
local feldVorher = g_fieldManager:getFields()[1].fieldState.fruitTypeIndex
-- Fahrzeuge ohne Reparaturpreis, damit nur Hagel und Tier zur Wahl stehen
g_currentMission.vehicleSystem.vehicles = {}
local geld = farm.money
Stub.nextMonth(1)         -- April
T.eq(summeStat("hwBtrDamage"), -1500, "Hagel: 10 ha x 150 Euro als Schaden")
T.eq(summeStat("hwBtrPayout"), 1000, "Hagel: Voll erstattet 1.500 minus 500 Selbstbehalt")
T.eq(g_fieldManager:getFields()[1].fieldState.fruitTypeIndex, feldVorher, "Hagel greift nicht ins Feld ein")
T.eq(g_fieldManager:getFields()[1].fieldState.growthState, 2, "Wachstumsstand unveraendert")
T.eq(#g_currentMission.vehicleSystem.vehicles, 0, "Fahrzeugbestand unveraendert")
-- Basis deckt Hagel nicht
neu()
HW.settings.set("V1", "wetterAn", 0)
HW.settings.set("V1", "ereignisChance", 100)
Stub.addField(1, 10, true); Stub.addFarmland(1, 1, 100000)
HW.plan.set(1, "btr_versicherung", "basis")
HWBtr.Vers.rng = Stub.rngFolge({ 0.5, 0.60 })
g_currentMission.vehicleSystem.vehicles = {}
Stub.nextMonth(1)
T.eq(summeStat("hwBtrDamage"), -1500, "Hagel trifft auch das Basis-Paket"); T.eq(summeStat("hwBtrPayout"), 0, "Basis erstattet keinen Hagel")
-- Hagel nur mit stehender Frucht und nur im Sommerhalbjahr
neu()
HW.settings.set("V1", "wetterAn", 0)
HW.settings.set("V1", "ereignisChance", 100)
Stub.addField(1, 10, false); Stub.addFarmland(1, 1, 100000)
g_currentMission.vehicleSystem.vehicles = {}
HWBtr.Vers.rng = Stub.rngFolge({ 0.5, 0.60 })
Stub.nextMonth(1)
T.eq(summeStat("hwBtrDamage"), 0, "kein Hagel auf nacktem Feld")
neu()
HW.settings.set("V1", "wetterAn", 0)
HW.settings.set("V1", "ereignisChance", 100)
Stub.addField(1, 10, true); Stub.addFarmland(1, 1, 100000)
g_currentMission.vehicleSystem.vehicles = {}
HWBtr.Vers.rng = Stub.rngFolge({ 0.5, 0.60 })
g_currentMission.environment.currentPeriod = 10     -- Dezember; der naechste Monatswechsel ist Januar
Stub.nextMonth(1)
T.eq(summeStat("hwBtrDamage"), 0, "kein Hagel im Januar")

-- Tier: Tierarztrechnung, Tiere unveraendert
neu()
HW.settings.set("V1", "ereignisChance", 100)
Stub.addHusbandry(1, 40)
HW.plan.set(1, "btr_versicherung", "voll")
HWBtr.Vers.rng = Stub.rngFolge({ 0.5, 0.9 })
g_currentMission.vehicleSystem.vehicles = {}
Stub.nextMonth(1)
T.eq(summeStat("hwBtrDamage"), -1000, "Tier: 40 Tiere x 25 Euro")
T.eq(summeStat("hwBtrPayout"), 500, "Tier: Voll erstattet 1.000 minus 500")
T.eq(BtrGame.tiere(1), 40, "Tierbestand unveraendert")
-- ohne Tiere kein Tier-Ereignis
neu()
HW.settings.set("V1", "ereignisChance", 100)
g_currentMission.vehicleSystem.vehicles = {}
HWBtr.Vers.rng = Stub.rngFolge({ 0.5, 0.9 })
Stub.nextMonth(1)
T.eq(summeStat("hwBtrDamage"), 0, "ohne Tiere keine Tierarztrechnung")

-- Preisniveau wirkt auf Schaden, Selbstbehalt und Deckel
neu()
HW.settings.set("V1", "ereignisChance", 100)
Stub.addHusbandry(1, 40); HW.setIndex("btr", 1.1)
HW.plan.set(1, "btr_versicherung", "voll")
HWBtr.Vers.rng = Stub.rngFolge({ 0.5, 0.9 })
g_currentMission.vehicleSystem.vehicles = {}
Stub.nextMonth(1)
T.eq(summeStat("hwBtrDamage"), -1100, "Tierschaden x 1,1"); T.eq(summeStat("hwBtrPayout"), 550, "Selbstbehalt x 1,1")

-- Einfuehrungsphase: keine Ereignisse
reloadMod{}
Stub.start(); Stub.fuhrpark()
HW.settings.set("V1", "ereignisChance", 100)
HWBtr.Vers.rng = Stub.rngFolge({ 0.5, 0.0, 0.0, 0.5 })
Stub.nextMonth(2)
T.near(g_currentMission.vehicleSystem.vehicles[1].damage, 0, "Einfuehrung: kein Schadensereignis")
-- ... und in den ersten sechs Monaten danach auch nicht
reloadMod{}
Stub.start(); Stub.fuhrpark()
HW.settings.set("V1", "ereignisChance", 100)
HW.settings.introStart["V1"] = HW.month() - 4       -- Einfuehrung (3 Monate) vorbei, Sperre (6) nicht
HWBtr.Vers.rng = Stub.rngFolge({ 0.5, 0.0, 0.0, 0.5 })
Stub.nextMonth(1)
T.near(g_currentMission.vehicleSystem.vehicles[1].damage, 0, "Sperrfrist: kein Schadensereignis in den ersten 6 Monaten")
Stub.nextMonth(1)
T.ok(g_currentMission.vehicleSystem.vehicles[1].damage > 0, "danach gilt der Takt")

-- Mahnstufe 2: keine Ereignisse
neu()
HW.settings.set("V1", "ereignisChance", 100)
HW.dunning = { level = function() return 2 end }
HWBtr.Vers.rng = Stub.rngFolge({ 0.5, 0.0, 0.0, 0.5 })
Stub.nextMonth(1)
T.near(g_currentMission.vehicleSystem.vehicles[1].damage, 0, "Mahnstufe 2: kein Schadensereignis")
HW.dunning = { level = function() return 1 end }
Stub.nextMonth(1)
T.ok(g_currentMission.vehicleSystem.vehicles[1].damage > 0, "Mahnstufe 1 sperrt nicht")
HW.dunning = nil

-- Anbindung an Modul 1 (HU): Freistellung und Rabatt
neu()
HW.settings.set("V1", "ereignisChance", 100)
local freigestellt = {}
HW.tuev = { freistellen = function(farmId, uid, bis) freigestellt[#freigestellt + 1] = { farmId, uid, bis } end,
    bestanden = function(farmId) return true end }
HW.plan.set(1, "btr_versicherung", "basis")
HWBtr.Vers.rng = Stub.rngFolge({ 0.5, 0.0, 0.0, 0.5 })
Stub.nextMonth(1)
T.eq(HWBtr.Z.farms[1].jahrespraemie, 2700, "HU bestanden: 10 % Rabatt (3.000 x 0,9)")
T.eq(#freigestellt, 1, "Modul 1 wird ueber die Freistellung benachrichtigt"); T.eq(freigestellt[1][2], "v1", "richtiges Fahrzeug")
HW.tuev = { freistellen = function() error("kaputt") end, bestanden = function() error("kaputt") end }
HWBtr.Vers.rng = Stub.rngFolge({ 0.5, 0.0, 0.0, 0.5 })
Stub.nextMonth(3)
T.ok(not T.logHas("Modul btr.onMonth wirft"), "ein kaputter HU-Dienst bringt den Monatslauf nicht zu Fall")
HW.tuev = nil

-- Hof ohne Fahrzeuge: kein Maschinenereignis, keine Fehler
neu()
g_currentMission.vehicleSystem.vehicles = {}
HW.settings.set("V1", "ereignisChance", 100)
HW.plan.set(1, "btr_versicherung", "basis")
Stub.nextMonth(3)
T.eq(summeStat("hwBtrPayout"), 0, "ohne Fahrzeuge nichts zu erstatten")
T.eq(HWBtr.Z.farms[1].jahrespraemie, 600, "Mindestpraemie 600")

-- Baustein aus: nichts
neu()
HW.settings.setOn("V1", false)
HW.plan.set(1, "btr_versicherung", "basis")
Stub.nextMonth(3)
T.eq(summeStat("vehicleRunningCost"), 0, "V1 aus: keine Praemie")

-- Hagelpraemie richtet sich nach der Feldflaeche, auch wenn im Januar nichts steht
neu()
HW.settings.set("V1", "ereignisChance", 0)
Stub.addField(1, 40, false); Stub.addFarmland(1, 1, 100000)
HW.plan.set(1, "btr_versicherung", "voll")
g_currentMission.environment.currentPeriod = 10
Stub.nextMonth(1)         -- Januar, Feld ist nackt
T.eq(HWBtr.Z.farms[1].jahrespraemie, 3600, "Januar: 3.000 Maschinen + 40 ha x 15 Hagel (auch ohne stehende Frucht)")

-- 0.3.93: die Planung erklaert die Versicherung (Deckung, Selbstbehalt, Kosten) mit den Werten der Einstellungen
-- Hagel und Sturm aus dem Spielwetter (Vorgabe): der Text nennt Eigenanteil statt Hagel je ha
local vt = HW.menu.cell(HWBtr.versicherungText())
T.ok(string.find(vt, "Maschinenbruch", 1, true) ~= nil and string.find(vt, "1000 EUR", 1, true) ~= nil and string.find(vt, "500 EUR", 1, true) ~= nil, "Deckung und beide Selbstbehalte: " .. vt)
T.ok(string.find(vt, "Hagel und Sturm", 1, true) ~= nil and string.find(vt, "10 %", 1, true) ~= nil and string.find(vt, "Tier", 1, true) ~= nil, "Wetter-Text: Eigenanteil: " .. vt)
-- alter Wuerfel-Text (wetterAn = 0)
HW.settings.set("V1", "wetterAn", 0)
vt = HW.menu.cell(HWBtr.versicherungText())
T.ok(string.find(vt, "15000 EUR", 1, true) ~= nil, "Deckel (Wuerfel-Text)")
HW.settings.set("V1", "wetterAn", 1)
vt = HW.menu.cell(HWBtr.versicherungText())
T.ok(string.find(vt, "%s", 1, true) == nil, "kein offener Platzhalter")
T.ok(string.find(HW.menu.cell(HWBtr.zahlweiseText()), "3 %", 1, true) ~= nil, "Zahlweise nennt den Nachlass")
local planV
for _, e in ipairs(HW.menu.entries(1, "geld", false)) do if e.titel == "Versicherung" then planV = e end end
T.ok(planV ~= nil and string.find(planV.text, "Maschinenbruch", 1, true) ~= nil, "Eintrag Versicherung im Reiter Geld traegt die Erklaerung")
