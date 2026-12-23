-- Amt: je behobenem Befund ein Test (ab-01, ab-03, ab-06, ab-07, ab-14, ab-15, Hof geloescht, fertige Version)
local function setup(o)
    reloadMod(o or {})
    Stub.start()
    Stub.amt.useLoop()
    Stub.amt.endIntro()
    Stub.amt.setMonth(39)
    g_farmManager:getFarmById(1).money = 500000
    g_farmManager:getFarmById(2).money = 500000
end

-- ------------------------------------------------------------------ ab-01: nur echte Hoefe mit Mitgliedern
setup()
g_farmManager:getFarmById(2).players = {}
local ids = HW.amt.farmIds()
T.eq(table.concat(ids, ","), "1", "Hof ohne Mitglieder faellt aus der Liste (ab-01)")
T.ok(not HW.amt.istHof(14), "Rundgang-Hof 14 ist kein Hof")
T.ok(not HW.amt.istHof(0), "Zuschauer ist kein Hof")
T.ok(HW.amt.hofExistiert(2), "der leere Hof besteht aber weiter (sein Stand ruht nur)")

-- ------------------------------------------------------------------ ab-06: Honorare und ab wann es sich lohnt
setup()
local T1 = HW.amt.tax
T.eq(T1.honorar("ja"), 1200, "Berater 1.200"); T.eq(T1.honorar("kanzlei"), 3000, "Kanzlei 3.000")
T.eq(T1.lohntAb("ja"), 24000, "Berater lohnt ab 24.000 Steuer (5 %)")
T.eq(T1.lohntAb("kanzlei"), 30000, "Kanzlei lohnt ab 30.000 Steuer (10 %)")
local plan = T1.planText()
local satz = HW.menu.cell(plan)
T.ok(string.find(satz, "%s", 1, true) == nil and string.find(satz, "%d", 1, true) == nil, "Erklaertext ohne offenen Platzhalter: " .. satz)
T.ok(string.find(satz, "24000 EUR", 1, true) ~= nil, "nennt die Schwelle als Geld")
T.eq(T1.planFolge(), "hw_amt_folge_berater", "Folge im Jahr")
Stub.amt.setMonth(49)
T.eq(T1.planFolge(), "hw_amt_folge_berater_januar", "Folge im Januar")

-- ------------------------------------------------------------------ ab-03: eigene Buchungsarten im Abschluss
local s = HW.amt.rules.abschluss({ [40] = {
        { statistic = "hw_ein", amount = 1000 }, { statistic = "hw_aus", amount = -400 },
        { statistic = "hw_neutral", amount = 50000 }, { statistic = "harvestIncome", amount = 200 } } },
    37, 48, { hw_ein = "einnahme", hw_aus = "ausgabe", hw_neutral = "neutral" })
T.eq(s.umsatz, 1200, "eigene Einnahme zaehlt zum Umsatz, Umschichtung nicht")
T.eq(s.kosten, 400, "eigene Ausgabe zaehlt zu den Kosten")

-- ------------------------------------------------------------------ ab-14: unbekannte Arten aus Testversionen
setup()
local arten = HW.amt.report.hwArten({ amt_berater = -1200, probe_irgendwas = -99999, amt_vorauszahlung = -5000 })
T.eq(arten.amt_berater, -1200, "angemeldete Art zaehlt")
T.eq(arten.probe_irgendwas, nil, "unbekannte Art (Testversion) zaehlt nicht")
T.eq(arten.amt_vorauszahlung, nil, "Vorauszahlung ist kein Verlust durch Hofwirtschaft")

-- ------------------------------------------------------------------ ab-15: Kreditrahmen der Hausbank vor BankCredit
setup()
Stub.amt.limit[1] = 80000
T.eq(HW.amt.grants.kreditrahmen(1), 80000, "ohne Hausbank-Angabe: BankCredit")
HW.facts.register("bank", "hofkreditRahmen", function() return 30000 end)
T.eq(HW.amt.grants.kreditrahmen(1), 30000, "Hausbank geht vor")

-- ------------------------------------------------------------------ Hof geloescht: Stand weg
setup()
local S = HW.amt.S
S.vz[2] = { [3] = { basis = 1, rate = 1, summe = 0, gezahlt = {} } }
S.berater[2] = { aktiv = true, jahr = 3, gezahlt = 1200 }
S.hinweis[2] = { x = 1 }
S.grants.weg = { farm = 2, nachfristBis = 0, offen = {}, zusage = 0, verfall = 0 }
S.grants.bleibt = { farm = 1, nachfristBis = 0, offen = {}, zusage = 0, verfall = 0 }
HW.onFarmDeleted(2)
T.eq(S.vz[2], nil, "Vorauszahlungen weg"); T.eq(S.berater[2], nil, "Berater weg"); T.eq(S.hinweis[2], nil, "Merker weg")
T.eq(S.grants.weg, nil, "Zuschuss-Stand des Hofs weg"); T.ok(S.grants.bleibt ~= nil, "anderer Hof bleibt")

-- ------------------------------------------------------------------ eigene Knoepfe und fertige Version
setup()
for _, name in ipairs({ "berater_ja", "berater_nein", "berater_kanzlei" }) do
    T.ok(not HW.net.runAction("amt", name, {}, 1, false, nil), "keine eigene Aktion " .. name .. " (T57, ab-08)")
end
setup({ testVersion = false })
T.ok(not HW.isTestVersion(), "fertige Version")
T.ok(not HW.net.runAction("amt", "test", { "irgendwas" }, 1, true, nil), "keine Testfaelle in der fertigen Version")
