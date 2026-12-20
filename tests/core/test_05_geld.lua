-- Geld: Arten, eigene Statistik, Buchen mit Sperrflag, Leitplanken, Steuer- und Bonitaetswirkung
local P
local function setup(o)
    o = o or {}
    o.afterCore = function()
        P = Stub.probeModule()
        HW.registerModule(P)
        T.ok(HW.money.registerKind("probe_praemie", { stat = "vehicleRunningCost" }), "Art mit vorhandener Statistik")
        T.ok(HW.money.registerKind("probe_auszahlung", { eigen = true, stat = "hwInsurancePayout", tax = "einnahme", bonitaet = false, textKey = "hw_core_titel" }), "Art mit eigener Statistik")
        T.ok(HW.money.registerKind("probe_bonus", { eigen = true, stat = "hwBonus", tax = "neutral", bonitaet = true, textKey = "hw_core_titel" }), "eigene Statistik mit Bonitaet")
        T.ok(HW.money.registerKind("probe_gebuehr", { eigen = true, stat = "hwFee", tax = "ausgabe", bonitaet = false, textKey = "hw_core_titel" }), "eigene Statistik als Ausgabe")
        T.ok(HW.money.registerKind("probe_bussgeld", { stat = "propertyMaintenance", leitplanke = "bussgeld" }), "Art mit Leitplanke Bussgeld")
        T.ok(HW.money.registerKind("probe_zuschuss", { stat = "harvestIncome", leitplanke = "praemie" }), "Art mit Leitplanke Praemie")
    end
    reloadMod(o)
end

setup()
T.ok(not HW.money.registerKind("x", { eigen = true, stat = "hwX" }), "eigene Statistik ohne tax/bonitaet/textKey abgelehnt")
T.ok(not HW.money.registerKind("y", { eigen = true, stat = "hwInsurancePayout", tax = "neutral", bonitaet = false, textKey = "k" }), "gleiche Statistik mit anderer Wirkung abgelehnt")
T.ok(not HW.money.registerKind("z", { stat = "other", leitplanke = "gibtsnicht" }), "unbekannte Leitplanke abgelehnt")
T.ok(FinanceStats.statNameToIndex.hwInsurancePayout ~= nil, "eigene Statistik steht zur Ladezeit in FinanceStats")
T.eq(HW.money.findType("hwInsurancePayout"), nil, "MoneyType noch nicht registriert (Phase 2)")
T.eq(HW.money.book(1, -100, "probe_auszahlung"), 0, "book vor Phase 2 (kein MoneyType): nichts gebucht, kein Fehler")

Stub.start()
local own = HW.money.findType("hwInsurancePayout")
T.ok(own ~= nil, "eigener MoneyType nach Phase 2")
T.ok(own.id > MoneyType.LOAN_INTEREST.id, "eigener MoneyType entsteht NACH BankCredits Typen")
T.eq(own.customEnv, "FS25_Hofwirtschaft", "MoneyType traegt die eigene Mod-Umgebung")
T.eq(HW.money.findType("vehicleRunningCost"), MoneyType.VEHICLE_RUNNING_COSTS, "vorhandene Statistik wird namentlich aufgeloest")
T.eq(g_i18n:getText("finance_hwInsurancePayout"), "Hofwirtschaft", "Text der Finanzseite wird aufgeloest")
T.eq(g_i18n:getText("finance_other"), "Sonstiges", "fremde Finanztexte unberuehrt")
T.eq(g_i18n:getText("rt_ui_policyFine"), "Bussgeld", "RTs I18N-Huelle wirkt weiter")
T.ok(Stub.BC.IncomeTracker.TRACKED_STATS.hwBonus, "Bonitaet: eigene Statistik bei BC eingetragen")
T.ok(not Stub.BC.IncomeTracker.TRACKED_STATS.hwInsurancePayout, "bonitaet=false: nicht eingetragen")

-- buchen
local farm = g_farmManager:getFarmById(1)
farm.booked = {}
T.eq(HW.money.book(1, -1200.4, "probe_praemie"), -1200, "gebuchter Betrag ist eine Ganzzahl")
T.eq(farm.money, 98800, "Kontostand")
T.eq(farm.booked[1].stat, "vehicleRunningCost", "Statistik der Buchung")
T.eq(farm.booked[1].locked, true, "Sperrflag ist waehrend der Buchung gesetzt")
T.eq(HW.money.isBooking(), false, "Sperrflag ist danach wieder frei")
T.eq(HW.money.book(1, 0.2, "probe_praemie"), 0, "Betrag 0 wird nicht gebucht")
T.eq(HW.money.book(1, -5, "gibtsnicht"), 0, "unbekannte Art: nichts gebucht")
T.eq(HW.money.book(0, -5, "probe_praemie"), 0, "Hof 0: nichts gebucht")
T.eq(HW.money.book(99, -5, "probe_praemie"), 0, "unbekannter Hof: nichts gebucht, kein Fehler nach aussen")
T.eq(HW.money.isBooking(), false, "Sperrflag frei nach gescheiterter Buchung")
T.eq(HW.money.book(1, 0 / 0, "probe_praemie"), 0, "NaN wird nicht gebucht")

-- Steuerwirkung bei RT: kein "Uncategorised", eigene Einordnung
HW.money.book(1, 5000, "probe_auszahlung")     -- steuerpflichtige Einnahme
HW.money.book(1, 700, "probe_bonus")            -- neutral
HW.money.book(1, -300, "probe_gebuehr")         -- Ausgabe
local st = g_currentMission.RedTape.TaxSystem:statement(1)
T.eq(st.totalTaxableIncome, 5000, "Auszahlung ist steuerpflichtige Einnahme")
T.eq(st.totalExpenses, 1200 + 300, "Praemie (vorhandene Statistik) und Gebuehr sind Ausgaben")
T.ok(not T.logHas("Uncategorised"), "kein Uncategorised im Log")
-- BankCredits Tilgung ist eine Umbuchung: RedTape kennt die Statistik nicht, der Kern haelt die Warnzeile zurueck
local ts = g_currentMission.RedTape.TaxSystem
local leer = { totalExpenses = 0, totalTaxableIncome = 0, totalTaxedIncome = 0 }
ts:categoriseLineItem({ statistic = "bankLoanPrincipal", amount = -4000 }, leer)
T.ok(not T.logHas("Uncategorised"), "Tilgung von BankCredit: keine Warnzeile")
T.eq(leer.totalExpenses + leer.totalTaxableIncome, 0, "und steuerlich nichts")
ts:categoriseLineItem({ statistic = "ganzFremd", amount = -1 }, leer)
T.ok(T.logHas("Uncategorised"), "andere unbekannte Statistiken meldet RedTape weiter selbst")
-- Bonitaet bei BC
T.eq(Stub.income[1], 700, "BC zaehlt nur die Art mit bonitaet=true")

-- Leitplanken
T.eq(HW.money.book(2, -8000, "probe_bussgeld"), -5000, "einzelnes Bussgeld hoechstens 5.000")
for _ = 1, 3 do HW.money.book(2, -5000, "probe_bussgeld") end
T.eq(HW.money.book(2, -5000, "probe_bussgeld"), -5000, "fuenftes Bussgeld passt noch (25.000 im Jahr)")
T.eq(HW.money.book(2, -5000, "probe_bussgeld"), 0, "sechstes Bussgeld: Jahresdeckel erreicht")
T.eq(HW.money.book(2, 70000, "probe_zuschuss"), 60000, "Praemien hoechstens 60.000 im Jahr")
T.eq(HW.money.book(2, 10, "probe_zuschuss"), 0, "Praemien-Deckel erreicht")
Stub.nextMonth(10)   -- Monat 13 = neues Jahr
T.eq(HW.yearOf(), 1, "neues Jahr")
T.eq(HW.money.book(2, -1000, "probe_bussgeld"), -1000, "neues Jahr: Deckel wieder frei")

-- Jahressummen "durch Hofwirtschaft" (S10)
local kosten, einnahmen = HW.money.total(1, 0)
T.eq(kosten, 1500, "Kosten durch Hofwirtschaft, Hof 1, Jahr 0"); T.eq(einnahmen, 5700, "Einnahmen durch Hofwirtschaft")

-- Client bucht nie
setup({ server = false })
Stub.start()
T.eq(HW.money.book(1, -100, "probe_praemie"), 0, "Client: book bucht nichts")
T.eq(g_farmManager:getFarmById(1).money, 100000, "Client: Kontostand unveraendert")
T.ok(HW.money.findType("hwInsurancePayout") ~= nil, "Client: eigener MoneyType ist registriert")

-- MoneyType-IDs Server = Client (gleiche Reihenfolge der Registrierung)
local clientIds = {}
for _, s in ipairs({ "hwBonus", "hwFee", "hwInsurancePayout" }) do clientIds[s] = HW.money.findType(s).id end
setup()
Stub.start()
for s, id in pairs(clientIds) do T.eq(HW.money.findType(s).id, id, "MoneyType-ID Server = Client: " .. s) end

-- ohne BC und ohne RT
setup({ rt = false, bc = false })
Stub.start()
T.eq(HW.money.book(1, 250, "probe_auszahlung"), 250, "ohne Fremd-Mods: Buchung laeuft")

-- Zustand schutz: nichts buchen
HW.setState("schutz", "Test")
T.eq(HW.money.book(1, 250, "probe_auszahlung"), 0, "schutz: keine Buchung")
