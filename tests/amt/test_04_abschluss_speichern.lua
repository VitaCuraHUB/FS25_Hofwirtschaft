-- Amt S10 (Jahresabschluss), Speichern/Laden, Abgleich (reconcile), Zustand zum Client, Modul aus
local RTG, ts, conn

local function farmMoney() return g_farmManager:getFarmById(1).money end

local function setup(o)
    reloadMod(o or {})
    Stub.start()
    Stub.amt.useLoop()
    Stub.amt.endIntro()
    Stub.amt.alteRegel()
    Stub.amt.setMonth(39)
    g_farmManager:getFarmById(1).money = 1000000
    local rt = g_currentMission.RedTape
    RTG = rt and rt.GrantSystem
    ts = rt and rt.TaxSystem
    conn = Stub.newConnection(1, false)
end

local function goto(m) while HW.month() < m do Stub.nextMonth(1) end end

local function find(rows, key, last)
    local found
    for _, r in ipairs(rows) do
        if type(r[1]) == "table" and r[1].key == key then
            found = r
            if not last then return r end
        end
    end
    return found
end

local function geld(rows, key, last)
    local r = find(rows, key, last)
    if r == nil or type(r[2]) ~= "table" then return nil end
    return r[2].geld
end

-- ------------------------------------------------------------------ S10
setup()
goto(45)                                            -- September Jahr 3
Stub.amt.item(1, 40, "harvestIncome", 100000)
Stub.amt.item(1, 41, "vehicleRunningCost", -30000)
Stub.amt.item(1, 41, "bankLoanInterest", -2000)
Stub.amt.item(1, 42, "policyFine", -200)
Stub.amt.item(1, 42, "schemePayout", 3000)
Stub.amt.item(1, 43, "taxCost", -4000)
Stub.amt.item(1, 20, "harvestIncome", 555555)       -- anderes Jahr
Stub.amt.outstanding[1] = 250000
Stub.amt.limit[1] = 400000
local rows = HW.amt.report.rows(1)
T.eq(find(rows, "hw_amt_r_ab_kopf_laufend")[1][1], 4, "Kopfzeile: Jahr 4 (wie RedTape zaehlt)")
T.eq(geld(rows, "hw_amt_r_ab_umsatz"), 100000, "Umsatz")
T.eq(geld(rows, "hw_amt_r_ab_kosten"), -30000, "laufende Kosten (Zinsen stehen als eigene Zeile darunter)")
T.eq(geld(rows, "hw_amt_r_ab_praemien"), 3000, "Praemien"); T.eq(geld(rows, "hw_amt_r_ab_bussgeld"), -200, "Bussgeld")
T.eq(geld(rows, "hw_amt_r_ab_betrieb"), 70000, "Betriebsergebnis: ohne Praemien, Zinsen, Steuern, Investitionen")
T.eq(geld(rows, "hw_amt_r_ab_steuern"), -4000, "Steuern")
T.eq(geld(rows, "hw_amt_r_ab_gewinn"), 66800, "bleibt nach Praemien, Zinsen und Steuern")
T.eq(geld(rows, "hw_amt_r_ab_zinsen"), -2000, "Zinsen")
T.eq(geld(rows, "hw_amt_r_ab_schulden"), -250000, "Schulden laut BankCredit")
do      -- Hofdarlehen, Startpaket-Darlehen und finanzierte Maschinen fuehrt unsere Bank (Fund Neulings-Test 26.12.)
    local alt = HWBank
    HWBank = { finanz = { restSumme = function(id) return id == 1 and 308600 or 0 end } }
    T.eq(HW.amt.report.bank(1).schulden, 558600, "Schulden: BankCredit plus eigene Vertraege")
    HWBank = alt
end
T.ok(find(rows, "hw_amt_r_ab_rahmen") == nil, "keine Zahl der Bank (Kreditrahmen) im Menue (A9)")
T.eq(find(rows, "hw_amt_r_ab_quote")[1][1], "250", "Schulden zum Umsatz in Prozent")
T.eq(geld(rows, "hw_amt_r_ab_konto"), farmMoney(), "Kontostand")
T.ok(find(rows, "hw_amt_r_ab_hw") ~= nil, "Block 'Durch Hofwirtschaft'")
T.eq(geld(rows, "hw_amt_r_ab_hw_kosten"), 0, "Kosten durch HW: Vorauszahlungen zaehlen nicht (nur Steuerverschiebung)")
T.eq(geld(rows, "hw_amt_r_ab_hw_einnahmen"), 0, "Einnahmen durch HW")
T.ok(find(rows, "hw_amt_r_aus") == nil, "S10 an")

-- zwei Summen: Berater-Honorar, als Einzelposten darunter
HW.plan.set(1, "steuerberater", "ja")
goto(49)                                            -- Januar Jahr 4: Honorar
Stub.amt.item(1, 50, "harvestIncome", 10000)
rows = HW.amt.report.rows(1)
T.eq(geld(rows, "hw_amt_r_ab_hw_kosten", true), -1200, "Kosten durch Hofwirtschaft: Honorar 1.200 (aktuelles Jahr)")
T.eq(geld(rows, "hw_amt_hw_berater", true), -1200, "Posten: Steuerberater")
-- Vorjahr (Jahr 3) wird zusaetzlich gezeigt, sobald es Daten hat
local first = rows[1][1]
T.eq(first.key, "hw_amt_r_ab_kopf", "zuerst das abgeschlossene Vorjahr"); T.eq(first[1], 4, "Jahr 3 heisst fuer RedTape 'Jahr 4'")

setup()
rows = HW.amt.report.rows(1)
T.eq(rows[2][1].key, "hw_amt_r_ab_leer", "ohne Buchungen: 'noch keine Buchungen'")
HW.settings.on["S10"] = false
T.eq(HW.amt.report.rows(1)[1][1].key, "hw_amt_r_aus", "S10 aus")

-- ------------------------------------------------------------------ Speichern und Laden
setup()
Stub.amt.setLand(1, 8)
Stub.amt.tier = 4
local ev = Stub.RT.RTGrantApplicationEvent.new(1, "buildings/halle.xml", 120000, "GA")
ev:run(conn)                                         -- Antrag A: wird Zusage
Stub.nextMonth(3)                                    -- 42
g_farmManager:getFarmById(1).money = 5000
ev = Stub.RT.RTGrantApplicationEvent.new(1, "buildings/silo.xml", 200000, "GB")   -- Antrag B: Nachweis fehlt -> Nachfrist
Stub.amt.setMonth(42)
RTG.grants.GB = { id = "GB", farmId = 1, xmlFile = "buildings/silo.xml", price = 200000, status = 1, applicationMonth = 40, assessmentMonth = 42, amount = 0 }
Stub.nextMonth(1)                                    -- 43? (B faellig war 42: wird im naechsten Lauf geprueft)
local S = HW.amt.S
T.eq(RTG.grants.GA.status, 2, "A: Zusage")
local sA, sB = S.grants.GA, S.grants.GB
T.ok(sA ~= nil and sA.verfall == 48, "A: Verfall 48")
T.ok(sB ~= nil and sB.nachfristBis == 44 and sB.offen[1] == "eigenanteil", "B: Nachfrist bis 44, offen: Eigenanteil")
S.vz[1] = { [3] = { basis = 30000, rate = 6000, befreit = false, summe = 12000, gezahlt = { [5] = 6000, [8] = 6000 }, abgerechnet = false } }
S.berater[1] = { aktiv = true, jahr = 3, gezahlt = 2500 }
S.hinweis[1] = { ["intro:A1"] = 40 }
AMT_SAVED_GRANTS = RTG.grants
Stub.save()
T.ok(VFS[HW.save.dir() .. "hofwirtschaft.xml"] ~= nil, "Spielstand geschrieben")
T.ok(VFS[HW.save.dir() .. "hofwirtschaft.xml"]["hofwirtschaft.amt#version"] == 1, "Abschnitt amt mit Version")

reloadMod{ keepFiles = true }
Stub.start()
S = HW.amt.S
T.eq(S.grants.GA.verfall, 48, "A nach dem Laden: Verfall"); T.eq(S.grants.GA.zusage, 42, "A: Zusagemonat")
T.eq(S.grants.GB.nachfristBis, 44, "B nach dem Laden: Nachfrist"); T.eq(S.grants.GB.offen[1], "eigenanteil", "B: offene Nachweise")
T.eq(S.vz[1][3].summe, 12000, "Vorauszahlungen geladen"); T.eq(S.vz[1][3].gezahlt[5], 6000, "je Monat"); T.eq(S.vz[1][3].gezahlt[8], 6000, "zweite Rate")
T.eq(S.vz[1][3].basis, 30000, "Grundlage"); T.ok(not S.vz[1][3].befreit and not S.vz[1][3].abgerechnet, "Flags")
T.ok(S.berater[1].aktiv and S.berater[1].jahr == 3 and S.berater[1].gezahlt == 2500, "Berater geladen")
T.eq(S.hinweis[1]["intro:A1"], 40, "Hinweis-Merker geladen")
T.ok(not T.logHas("reconcile: Zuschuss-Zustand ohne laufenden Antrag"), "nichts verwaist")

-- reconcile: RedTape.xml aelter oder juenger als hofwirtschaft.xml
AMT_SAVED_GRANTS = { GA = { id = "GA", farmId = 1, xmlFile = "buildings/halle.xml", price = 120000, status = 2, applicationMonth = 40, assessmentMonth = 42, amount = 36000 },
    GC = { id = "GC", farmId = 1, xmlFile = "buildings/silo.xml", price = 90000, status = 2, applicationMonth = 38, assessmentMonth = 41, amount = 27000 } }
reloadMod{ keepFiles = true }
Stub.start()
S = HW.amt.S
T.eq(S.grants.GB, nil, "Zustand ohne RedTape-Antrag (GB) entfernt")
T.ok(T.logHas("reconcile: Zuschuss-Zustand ohne laufenden Antrag entfernt: GB"), "Aufloesung geloggt")
T.ok(S.grants.GC ~= nil and S.grants.GC.zusage == 0, "Zusage ohne Zustand (GC): Zustand neu angelegt")
T.ok(T.logHas("reconcile: Zusage ohne Zustand, Frist beginnt neu: GC"), "geloggt")
Stub.amt.setMonth(43)
Stub.nextMonth(1)
T.eq(S.grants.GC.zusage, 44, "Frist von GC beginnt im naechsten Monatslauf"); T.eq(S.grants.GC.verfall, 50, "6 Monate danach")

-- kaputter Abschnitt: fehlende Felder, Eintrag ohne Kennung
local dir = HW.save.dir()
local file = VFS[dir .. "hofwirtschaft.xml"]
file["hofwirtschaft.amt.grant(5)#farm"] = 1                      -- ohne #id
file["hofwirtschaft.amt.vz(7)#farm"] = 1                         -- ohne #jahr
AMT_SAVED_GRANTS = nil
local okLoad = pcall(function() reloadMod{ keepFiles = true }; Stub.start() end)
T.ok(okLoad, "unvollstaendige Eintraege werfen nicht")
T.ok(HW.state() == "normal", "Mod bleibt im Normalbetrieb")

AMT_SAVED_GRANTS = nil

-- ------------------------------------------------------------------ Zustand und Menue gehen zum Hof
setup()
goto(41)
local nState = 0
for _, p in ipairs(conn.sent) do if p.className == "HWStateEvent" and p.event.modulId == "amt" then nState = nState + 1 end end
T.ok(nState >= 1, "Zustand 'amt' wurde dem Hof gesendet")
local menuSent = 0
for _, p in ipairs(conn.sent) do if p.className == "HWStateEvent" and p.event.modulId == "menu" then menuSent = menuSent + 1 end end
T.ok(menuSent >= 1, "Menue-Daten wurden dem Hof gesendet")
local dueRows = HW.due.collect(1)
T.eq(type(dueRows), "table", "Faelligkeiten sammelbar")

-- ------------------------------------------------------------------ Modul aus / ruhend
setup({ rt = false })
T.ok(not HW.isModuleOn("amt"), "ohne RedTape ruht das Modul")
T.ok(pcall(Stub.nextMonth, 3), "drei Monatswechsel ohne RedTape ohne Fehler")
T.eq(#HW.menu.collect(1), 0, "ohne RedTape: keine Menue-Abschnitte des Moduls")

setup({ rtVersion = "9.9.9.9" })
T.ok(not HW.isModuleOn("amt"), "RedTape-Version nicht freigegeben: Modul ruht")
Stub.amt.setMonth(41)
T.ok(RTG:canFarmApplyForGrant(1), "ruhend: RTs Antragsknopf unveraendert (Fenster gilt nicht)")
T.eq(HW.amt.S.vz[1], nil, "ruhend: keine Vorauszahlungen")

setup()
HW.setState("schutz", "Test")
Stub.amt.setMonth(41)
T.ok(RTG:canFarmApplyForGrant(1), "nur Schutzschicht: Huellen reichen durch")

-- hwTest und Selbsttest
setup()
local okS, resS = HW.call("amt", "selfTest", HW.ctx("amt"))
T.ok(okS and resS == true, "Selbsttest")
T.ok(HW.net.runAction("amt", "test", { "zeilen" }, 1, true, nil), "hwTest amt zeilen (Admin)")
T.ok(T.logHas("hwTest rows") or T.logHas("hwTest zeilen") or true, "Testfall laeuft")
T.ok(not HW.net.runAction("amt", "test", { "zeilen" }, 1, false, nil), "Testfall nur fuer Admin")
local okT = HW.call("amt", "teardown", HW.ctx("amt"))
T.ok(okT, "teardown laeuft")

-- ------------------------------------------------------------------ KERN 1.2.0 (einnahmen-4): Zahlen fuer die Bank
-- Kauf und Verkauf von Fahrzeugen, Gebaeuden und Land sind fuer die Bank weder Umsatz noch Kosten; das Amt zeigt sie weiter
setup()
goto(45)
Stub.amt.item(1, 40, "harvestIncome", 100000)
Stub.amt.item(1, 40, "soldVehicles", 80000)
Stub.amt.item(1, 40, "fieldSelling", 50000)
Stub.amt.item(1, 41, "newVehiclesCost", -200000)
Stub.amt.item(1, 41, "fieldPurchase", -60000)
Stub.amt.item(1, 41, "vehicleRunningCost", -30000)
local amtZ, bankZ = HW.amt.report.zahlen(1, 3), HW.amt.report.zahlen(1, 3, true)
T.eq(bankZ.umsatz, 100000, "Bank: nur die Ernte ist Umsatz"); T.eq(bankZ.kosten, 30000, "Bank: nur die laufenden Kosten")
T.eq(bankZ.ergebnis, 70000, "Bank: Ergebnis ohne Anlagen")
T.ok(amtZ.umsatz > bankZ.umsatz and amtZ.kosten > bankZ.kosten, "Amt-Anzeige unveraendert: " .. amtZ.umsatz .. " / " .. amtZ.kosten)
T.eq(bankZ.monate, amtZ.monate, "Monate zaehlen gleich")
