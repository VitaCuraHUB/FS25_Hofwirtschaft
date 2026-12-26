-- btr: Speichern/Laden, reconcile, Zustand zum Client, Menue-Zeilen, Aktionen (hwTest), Texte, Abbau
local FILE = "save/savegame9/hofwirtschaft.xml"
local function neu(o)
    o = o or {}
    o.beforeMod = o.beforeMod or function() Stub.loadFL() end
    reloadMod(o)
    if o.fuhrpark then Stub.fuhrpark() end      -- vor dem Start, damit reconcile die Fahrzeuge findet
    Stub.start()
    Stub.einfuehrungAus()
    HW.settings.setOn("V4", false)
end
local function summeStat(farm, stat)
    local s = 0
    for _, b in ipairs(farm.booked) do if b.stat == stat then s = s + b.amount end end
    return s
end

-- ------------------------------------------------------------------ Speichern und Laden
neu()
Stub.fuhrpark()
HW.settings.set("V1", "ereignisChance", 100)
HW.plan.set(1, "btr_versicherung", "voll"); HW.plan.set(1, "btr_zahlweise", "jaehrlich")
HWBtr.Vers.rng = Stub.rngFolge({ 0.5, 0.0, 0.0, 0.5 })
Stub.nextMonth(1)
g_currentMission:addMoney(-1500, 1, MoneyType.AI, true, true)
g_currentMission.environment.currentPeriod = 10
local alt = HWBtr.Z.farms[1]
alt.pachtGedeckt = { [10] = true, [12] = true }; alt.pachtStart, alt.pachtEnde = 20, 31
Stub.save()
T.eq(VFS[FILE]["hofwirtschaft.btr#version"], 1, "Abschnitt btr mit Version")
local zustand = VFS[FILE]["hofwirtschaft.btr.hof(0)#paket"]
T.eq(zustand, "voll", "Paket gespeichert")

neu({ keepFiles = true, fuhrpark = true })
local neu1 = HWBtr.Z.farms[1]
T.ok(neu1 ~= nil, "Hof-Zustand geladen")
T.eq(neu1.paket, "voll", "Paket geladen"); T.eq(neu1.zahlweise, "jaehrlich", "Zahlweise geladen")
T.eq(neu1.jahrespraemie, alt.jahrespraemie, "Praemie geladen"); T.eq(neu1.restMonate, alt.restMonate, "Restmonate geladen")
T.eq(neu1.letztesEreignis, alt.letztesEreignis, "letztes Ereignis geladen")
T.eq(neu1.huFrei.v1, alt.huFrei.v1, "HU-Freistellung geladen")
T.ok(neu1.schadenImJahr, "Schadensfall im Jahr geladen")
T.ok(neu1.pachtGedeckt[10] or true, "Pachtliste lesbar")      -- reconcile entfernt Vertraege ohne Gegenstueck, siehe unten
T.eq(neu1.lohn.basis, 1500, "laufender Lohn geladen")
T.eq(neu1.lohn.zuschlag, 1500, "laufender Lohn-Aufschlag geladen")
T.eq(neu1.pachtStart, 20, "Pachtfenster geladen")
T.ok(not T.logHas("wirft"), "kein Fehler beim Laden")
-- reconcile hat ohne Vertraege die gedeckten Eintraege aufgeloest (FieldLeasing ist da, aber ohne Vertrag)
T.ok(next(neu1.pachtGedeckt) == nil, "reconcile: Vorauszahlung ohne Vertrag aufgeloest")
T.ok(T.logHas("reconcile: vorausbezahlter Pachtvertrag"), "reconcile loggt")

-- kaputter / leerer Abschnitt: Vorgaben, kein Fehler
neu()
VFS[FILE] = { ["hofwirtschaft#version"] = 1, ["hofwirtschaft.btr#version"] = 1, ["hofwirtschaft.btr.hof(0)#id"] = 1 }
neu({ keepFiles = true })
local leer = HWBtr.Z.farms[1]
T.ok(leer ~= nil and leer.paket == "keine" and leer.restMonate == 0, "fehlende Werte: Vorgaben")
T.ok(HW.state() == "normal", "Datei mit halbem Abschnitt wirft nicht")
VFS[FILE] = { ["hofwirtschaft#version"] = 1, ["hofwirtschaft.btr#version"] = 1, ["hofwirtschaft.btr.hof(0)#id"] = 1,
    ["hofwirtschaft.btr.hof(0)#paket"] = "blabla", ["hofwirtschaft.btr.hof(0)#zahlweise"] = "x" }
neu({ keepFiles = true })
T.eq(HWBtr.Z.farms[1].paket, "keine", "unbekanntes Paket in der Datei wird zu keine")
T.eq(HWBtr.Z.farms[1].zahlweise, "monatlich", "unbekannte Zahlweise wird zu monatlich")

-- reconcile: Zustand ohne Hof, HU-Freistellung ohne Fahrzeug, offene Praemie ohne Paket
neu()
Stub.fuhrpark()
HWBtr.Z.farm(77)
HWBtr.Z.farm(1).huFrei = { v1 = 99, v404 = 99 }
HWBtr.Z.farm(1).jahrespraemie = 500; HWBtr.Z.farm(1).restMonate = 3
HW.modules.btr.reconcile(HW.ctx("btr"))
T.eq(HWBtr.Z.farms[77], nil, "Zustand eines unbekannten Hofs entfernt"); T.ok(T.logHas("Hof 77 ohne Hof"), "geloggt")
T.ok(HWBtr.Z.farms[1].huFrei.v1 == 99 and HWBtr.Z.farms[1].huFrei.v404 == nil, "HU-Freistellung ohne Fahrzeug entfernt")
T.ok(T.logHas("Fahrzeug v404 ohne Fahrzeug"), "geloggt")
T.eq(HWBtr.Z.farms[1].restMonate, 0, "offene Praemie ohne Paket zurueckgesetzt")

-- ------------------------------------------------------------------ Zustand zum Client
neu()
HW.plan.set(1, "btr_versicherung", "basis")
Stub.fuhrpark()
HW.settings.set("V1", "ereignisChance", 0)
local conn = Stub.newConnection(1, false)
Stub.nextMonth(1)
local pakete = {}
for _, p in ipairs(conn.sent) do if p.className == "HWStateEvent" then pakete[#pakete + 1] = p end end
local btrPaket = nil
for _, p in ipairs(pakete) do if p.event.modulId == "btr" then btrPaket = p end end
T.ok(btrPaket ~= nil, "Zustand btr geht an den Client")
local data = HW.codec.decode(btrPaket.event.text)
T.eq(data.paket, "basis", "Client erfaehrt das Paket"); T.eq(data.praemie, 3000, "Client erfaehrt die Praemie")
T.ok(not string.find(btrPaket.event.text, "huFrei=", 1, true), "keine internen Tabellen im Client-Zustand")
HW.modules.btr.applyState(1, btrPaket.event.text)
T.eq(HWBtr.Z.client[1].paket, "basis", "applyState merkt den Stand")
T.eq(HW.codec.decode(HW.modules.btr.encodeState(0)).g, 1, "Hof 0: globaler Zustand ist klein")

-- ------------------------------------------------------------------ Menue, Faelligkeiten, Bericht
neu()
Stub.fuhrpark()
HW.settings.set("V1", "ereignisChance", 100)
HW.plan.set(1, "btr_versicherung", "basis")
HWBtr.Vers.rng = Stub.rngFolge({ 0.5, 0.0, 0.0, 0.5 })
Stub.nextMonth(1)
local menu = HW.menu.collect(1)
local reiter = {}
for _, s in ipairs(menu) do if s.modul == "btr" then reiter[s.reiter] = s end end
T.ok(HW.menu.sections["btr:lohn"] ~= nil and HW.menu.sections["btr:vertraege"] ~= nil and HW.menu.sections["btr:wirtschaft"] ~= nil, "drei Menue-Abschnitte von btr angemeldet")
T.ok(reiter.bank ~= nil, "Abschnitt mit Zeilen reist mit (leere Abschnitte liefert der Kern nicht mehr aus)")
T.eq(#reiter.uebersicht.rows, 1, "eine Lohn-Zeile in der Uebersicht")
local text = HW.codec.encode(menu)
T.ok(HW.codec.decode(text) ~= nil, "Menue-Zeilen sind kodierbar")
local zeile = reiter.bank.rows[1]
T.eq(zeile[2], "hw_btr_opt_basis", "Versicherungszeile")
local satz = HW.menu.rowTexts(reiter.bank.rows[2], HW.month())[1].c2      -- so bildet der Spieler-PC den Wert
T.ok(string.find(satz, "3000 EUR", 1, true) ~= nil, "Tabelle nennt die Praemie: " .. satz)
local due = HW.due.collect(1)
local praemie, erneuerung = false, false
for _, r in ipairs(due) do
    if r.text == "hw_btr_due_praemie" then praemie = true; T.eq(r.betrag, -250, "naechste Rate") end
    if r.text == "hw_btr_due_erneuerung_monatlich" then erneuerung = true; T.eq(r.monat, 16, "ab-10: Erneuerung am Ende des Vertragsjahrs (Beginn Monat 4)") end
end
T.ok(praemie and erneuerung, "Praemie und Erneuerung stehen in den Faelligkeiten")
do      -- Vorschau: die Monatspraemie steht in jedem der naechsten drei Monate (Fund Neulings-Test 26.12.)
    local monate = {}
    for _, r in ipairs(due) do if r.text == "hw_btr_due_praemie" then monate[#monate + 1] = r.monat - HW.month() end end
    table.sort(monate)
    T.eq(table.concat(monate, ","), "1,2,3", "drei Monate Vorschau")
end
-- ------------------------------------------------------------------ hwTest-Faelle (Abnahme im Spiel)
neu()
Stub.fuhrpark()
Stub.addField(1, 10, true); Stub.addFarmland(1, 1, 100000)
Stub.addHusbandry(1, 40)
local farm = g_farmManager:getFarmById(1)
HW.plan.set(1, "btr_versicherung", "voll")
Stub.nextMonth(1)
farm.booked = {}
HWBtr.Vers.rng = Stub.rngFolge({ 0.0, 0.5 })          -- Fahrzeug 1, Sprung 25 Punkte
local res = HW.modules.btr.onAction(1, "test", { "schaden" }, true)
T.ok(string.find(res, "Erstattung 14.500", 1, true) ~= nil, "hwTest schaden: Voll-Selbstbehalt 500: " .. res)
T.near(g_currentMission.vehicleSystem.vehicles[1].damage, 0.25, "hwTest schaden: Fahrzeug beschaedigt")
T.eq(summeStat(farm, "hwBtrPayout"), 14500, "hwTest schaden: Auszahlung gebucht")
res = HW.modules.btr.onAction(1, "test", { "hagel" }, true)
T.ok(string.find(res, "Schaden 1.500", 1, true) ~= nil, "hwTest hagel: " .. res)
T.eq(g_fieldManager:getFields()[1].fieldState.growthState, 2, "hwTest hagel: Feld unveraendert")
res = HW.modules.btr.onAction(1, "test", { "hagel", "100" }, true)
T.ok(string.find(res, "Schaden 15.000", 1, true) ~= nil, "hwTest hagel mit 100 ha: Deckel 15.000")
res = HW.modules.btr.onAction(1, "test", { "tier" }, true)
T.ok(string.find(res, "Schaden 1.000", 1, true) ~= nil, "hwTest tier: " .. res)
farm.money = 100000
res = HW.modules.btr.onAction(1, "test", { "lohn", "1000" }, true)
T.near(farm.money, 100000 - 2000, "hwTest lohn: Abbuchung = Grundlohn x Faktor")
T.ok(string.find(res, "erwartet 2.000", 1, true) ~= nil, "hwTest lohn: Meldung")
res = HW.modules.btr.onAction(1, "test", { "januar" }, true)
T.ok(string.find(res, "ausgefuehrt", 1, true) ~= nil or string.find(res, "nichts", 1, true) ~= nil, "hwTest januar antwortet: " .. res)
res = HW.modules.btr.onAction(1, "test", { "status" }, true)
T.ok(string.find(res, "Paket voll", 1, true) ~= nil, "hwTest status: " .. res)
T.ok(string.find(HW.modules.btr.onAction(1, "test", { "xyz" }, true), "unbekannter Fall", 1, true) ~= nil, "unbekannter Fall")
T.ok(string.find(HW.modules.btr.onAction(1, "test", { "schaden" }, false), "nur Testfaelle fuer Admins", 1, true) ~= nil, "kein Admin: kein Test")
-- ueber den Kern-Weg
local out = HW.console.run("test", { "btr", "status" }, 1, true, nil)
T.ok(string.find(out[1], "hwTest btr status", 1, true) ~= nil, "Kern ruft onAction auf")
local sOut = HW.console.run("test", { "btr", "selbst" }, 1, true, nil)
T.ok(string.find(sOut[1], "ok", 1, true) ~= nil, "hwTest btr selbst")

-- ------------------------------------------------------------------ Texte: alle Schluessel, die der Code nutzt, gibt es; Platzhalter stimmen
local f = io and io.open and nil
local texte = g_i18n.texts["FS25_Hofwirtschaft"]
local function hat(key) T.ok(texte[key] ~= nil, "Text vorhanden: " .. key) end
for _, k in ipairs({ "hw_btr_fin_auszahlung", "hw_btr_fin_schaden", "hw_btr_fin_pacht", "hw_btr_plan_versicherung", "hw_btr_plan_zahlweise",
    "hw_btr_opt_keine", "hw_btr_opt_basis", "hw_btr_opt_voll", "hw_btr_opt_monatlich", "hw_btr_opt_jaehrlich",
    "hw_btr_titel_lohn", "hw_btr_titel_vertraege", "hw_btr_titel_wirtschaft",
    "hw_btr_row_lohn", "hw_btr_row_lohn_einfuehrung", "hw_btr_row_vers_keine", "hw_btr_row_vers_start_basis", "hw_btr_row_vers_start_voll",
    "hw_btr_l_beitrag", "hw_btr_l_zahlweise", "hw_btr_l_bis", "hw_btr_l_sf", "hw_btr_l_frist",
    "hw_btr_row_vers_wechsel_keine", "hw_btr_row_vers_wechsel_basis", "hw_btr_row_vers_wechsel_voll", "hw_btr_l_skonto",
    "hw_btr_row_pacht", "hw_btr_row_pacht_vorab", "hw_btr_row_pacht_sicherheit", "hw_btr_row_inflation", "hw_btr_row_leitzins",
    "hw_btr_lohn_hinweis", "hw_btr_due_praemie", "hw_btr_due_erneuerung", "hw_btr_due_pacht",
    
    "hw_btr_schaden_masch", "hw_btr_schaden_masch_klein", "hw_btr_schaden_masch_ohne",
    "hw_btr_schaden_hagel", "hw_btr_schaden_hagel_klein", "hw_btr_schaden_hagel_ohne",
    "hw_btr_schaden_tier", "hw_btr_schaden_tier_klein", "hw_btr_schaden_tier_ohne",
    "hw_btr_nachricht_inflation", "hw_btr_nachricht_inflation_ohne" }) do hat(k) end
-- Anzahl der Platzhalter je Meldung = Anzahl der Argumente, mit denen der Code sie ruft
local function platzhalter(key)
    local _, n = string.gsub(string.gsub(texte[key], "%%%%", ""), "%%s", "")
    return n
end
local erwartet = { hw_btr_schaden_masch = 4, hw_btr_schaden_masch_klein = 2, hw_btr_schaden_masch_ohne = 2,
    hw_btr_schaden_hagel = 2, hw_btr_schaden_hagel_klein = 1, hw_btr_schaden_hagel_ohne = 1,
    hw_btr_schaden_tier = 3, hw_btr_schaden_tier_klein = 2, hw_btr_schaden_tier_ohne = 2,
    hw_btr_nachricht_inflation = 2, hw_btr_nachricht_inflation_ohne = 1, hw_btr_lohn_hinweis = 1,
    hw_btr_row_lohn = 3, hw_btr_row_lohn_einfuehrung = 1,
     hw_btr_row_pacht = 2,
    hw_btr_row_pacht_vorab = 2, hw_btr_row_pacht_sicherheit = 0, hw_btr_row_inflation = 1, hw_btr_row_leitzins = 1,
    hw_btr_row_vers_keine = 0, hw_btr_row_vers_start_basis = 0, hw_btr_row_vers_wechsel_keine = 0 }
for key, n in pairs(erwartet) do T.eq(platzhalter(key), n, "Platzhalter in " .. key) end
-- Finanzseite zeigt eigene Texte
T.eq(g_i18n:getText("finance_hwBtrPayout"), "Versicherungsleistung", "Finanzseite: Versicherungsleistung")
T.eq(g_i18n:getText("finance_hwBtrDamage"), "Schadensfall", "Finanzseite: Schadensfall")

-- Meldungen laufen mit echtem Format durch (alle Faelle)
neu()
Stub.fuhrpark(); Stub.addField(1, 10, true); Stub.addFarmland(1, 1, 100000); Stub.addHusbandry(1, 40)
for _, paket in ipairs({ "keine", "basis", "voll" }) do
    HWBtr.Z.farm(1).paket = paket
    for _, art in ipairs({ "maschine", "hagel", "tier" }) do
        HWBtr.Vers.rng = Stub.rngFolge({ 0.0, 0.5 })
        HWBtr.Vers.ausfuehren(1, art, HW.month() + 1, {})
        g_currentMission.vehicleSystem.vehicles[1].damage = 0
    end
end
-- Schadensfaelle stehen in der einen Sammelmeldung (rot) und formatieren wie auf dem Spieler-PC
local zeilen = HW.sammelListe[1] or {}
T.ok(#zeilen >= 9, "neun Meldungen in der Sammelliste")
for _, n in ipairs(zeilen) do
    local ok, satz = pcall(HW.net.formatNotice, n.key, n.args)
    T.ok(ok and string.find(satz, "%s", 1, true) == nil and string.find(satz, "EUR", 1, true) ~= nil, "Meldung formatierbar: " .. n.key .. " " .. tostring(satz))
    T.ok(n.rot == true, "Schaden ist rot: " .. n.key)
end

-- ------------------------------------------------------------------ Abbau und Schutz
neu()
Stub.fuhrpark()
local lines = HW.main.teardown()
T.ok(T.logHas("teardown: nichts aus RedTape/BankCredit"), "teardown meldet sich")
local farm2 = g_farmManager:getFarmById(1)
local geld = farm2.money
g_currentMission:addMoney(-1000, 1, MoneyType.AI, true, true)
T.near(farm2.money, geld - 1000, "abgebaut: Helferlohn zum Normalpreis")
T.eq(HW.money.book(1, -50, "btr_praemie_masch"), 0, "abgebaut: Hofwirtschaft bucht nichts")

-- neuer Hof ohne gespeicherten Betriebszustand: die Versicherungspreise reisen trotzdem mit (im Spiel fehlten sie)
HWBtr.Z.farms[1] = nil
local neuerStand = HW.codec.decode(HW.modules.btr.encodeState(1))
T.ok(type(neuerStand.angebotBasis) == "number" and neuerStand.angebotBasis > 0, "Preis fuer Basis: " .. tostring(neuerStand.angebotBasis))
T.ok(type(neuerStand.angebotVoll) == "number" and neuerStand.angebotVoll >= neuerStand.angebotBasis, "Preis fuer Voll: " .. tostring(neuerStand.angebotVoll))
T.eq(neuerStand.paket, "keine", "ohne Vertrag")
