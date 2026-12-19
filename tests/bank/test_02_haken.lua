-- Bank: Haken in BankCredit auf dem Server - B1 Obergrenze, B6 Rahmen und Zins, B7 Sperre, B9 Haushaltspruefung,
-- Sicherheiten; Abschalten je Baustein; Einfuehrungsphase
reloadMod{}
Stub.start()
local B, R = HWBank, HWBankRegeln
local mgr = Bank.mgr()
T.eq(HW.moduleStatus.bank, "an", "Modul bank ist an")
T.ok(not T.logHas("WARNUNG"), "Start ohne Warnung")
local ok, text = HW.call("bank", "selfTest", HW.ctx("bank"))
T.ok(ok and text == true, "Selbsttest ok")
for _, h in ipairs(B.HAKEN) do
    T.ok(HW.hooks.isWrapped(Stub.BC[h[1]], h[2]), "Haken sitzt: " .. h[1] .. "." .. h[2])
end

-- ------------------------------------------------------------------ B1 Obergrenze je Hof
T.eq(mgr.bankService:getTotalCapacity(), 5000000, "Bankkapazitaet 500.000 x 10")
T.eq(mgr.bankService:getConcentrationLimit(), 5000000, "B1: ein Hof darf den ganzen Rahmen nutzen")
T.eq(Stub.BC.BankService.CONCENTRATION_CAP, 0.25, "BankCredits Konstante bleibt unangetastet")
HW.settings.setOn("B1", false)
T.eq(mgr.bankService:getConcentrationLimit(), 1250000, "B1 aus: BankCredits 25 % gelten wieder")
HW.settings.setOn("B1", true)
HW.settings.set("B1", "hofAnteil", 50)
T.eq(mgr.bankService:getConcentrationLimit(), 2500000, "B1: Anteil einstellbar")
HW.settings.set("B1", "hofAnteil", 100)
mgr.ledger.equity = 5000000
T.eq(mgr.bankService:getConcentrationLimit(), 16000000, "B1: nie ueber 16 Mio. (Float32)")
mgr.ledger.equity = 500000

-- ------------------------------------------------------------------ B6 Rahmen und Zins
Stub.assets[1] = 200000
local st = B.hof(1)
T.eq(st.score, 50, "Start-Score 50")
st.score = 85
T.eq(mgr.creditService:getBorrowerLimit(1, mgr.repository), 200000, "Einfuehrungsphase: Score wirkt noch nicht")
T.eq(mgr.creditService:evaluateLoan(1, 50000, 900, mgr.rateModel, mgr.repository, 1).effectiveRate, 3.5, "Einfuehrungsphase: Zins unveraendert")
Bank.ohneEinfuehrung()
T.near(mgr.creditService:getBorrowerLimit(1, mgr.repository), 260000, "Score 85: Rahmen +30 %")
local ev = mgr.creditService:evaluateLoan(1, 50000, 900, mgr.rateModel, mgr.repository, 1)
T.near(ev.effectiveRate, 2.5, "Score 85: Zins -1,0"); T.eq(ev.risk.level, 1, "Risiko unveraendert")
st.score = 50
T.near(mgr.creditService:getBorrowerLimit(1, mgr.repository), 200000, "Score 50: Rahmen unveraendert")
T.near(mgr.creditService:evaluateLoan(1, 50000, 900, mgr.rateModel, mgr.repository, 1).effectiveRate, 3.5, "Score 50: Zins unveraendert")
st.score = 60
T.near(mgr.creditService:getBorrowerLimit(1, mgr.repository), 215000, "Score 60 stufenlos: Rahmen +7,5 %")
HW.settings.set("B6", "stufenlos", 0)
T.near(mgr.creditService:getBorrowerLimit(1, mgr.repository), 200000, "Score 60 in Klassen: noch kein Plus")
HW.settings.set("B6", "stufenlos", 1)
st.score = 20
T.near(mgr.creditService:getBorrowerLimit(1, mgr.repository), 150000, "Score 20: Rahmen -25 %")
T.near(mgr.creditService:evaluateLoan(1, 50000, 900, mgr.rateModel, mgr.repository, 1).effectiveRate, 4.5, "Score 20: Zins +1,0")
T.near(mgr.creditService:getBorrowerLimit(2, mgr.repository), 80000, "Hof 2 hat seinen eigenen Score")
HW.settings.setOn("B6", false)
T.near(mgr.creditService:getBorrowerLimit(1, mgr.repository), 200000, "B6 aus: Rahmen wie BankCredit")
T.near(mgr.creditService:evaluateLoan(1, 50000, 900, mgr.rateModel, mgr.repository, 1).effectiveRate, 3.5, "B6 aus: Zins wie BankCredit")
HW.settings.setOn("B6", true)
T.ok(HW.intro("B6"), "B6 wieder an: Einfuehrung beginnt neu")
Bank.ohneEinfuehrung()
st.score = 100
mgr.rateModel.currentRate = 1.25
T.near(mgr.creditService:evaluateLoan(1, 50000, 900, mgr.rateModel, mgr.repository, 1).effectiveRate, 0.5, "Zins nie unter 0,5 %")
mgr.rateModel.currentRate = 3.5
st.score = 50
-- der Zins wirkt bis in die Auszahlung
st.score = 90
local loan = mgr.loanService:disburse(1, 40000, 1, 60)
T.near(loan.interestRate, 2.5, "ausgezahlter Kredit traegt den Zins mit Score-Vorteil")
T.near(loan.monthlyPayment, R.annuitaet(40000, 2.5, 60), "Rate passt zum Zins")
loan.paidOff = true
mgr.ledger.totalOutstanding = 0
st.score = 50

-- ------------------------------------------------------------------ B7 Kreditsperre
Stub.assets[1] = 2000000
local check = mgr.loanService:canDisburse(1, 100000, 1, 60)
T.ok(check.ok, "ohne Sperre: Zusage")
st.sperre = true
check = mgr.loanService:canDisburse(1, 100000, 1, 60)
T.ok(not check.ok, "Kreditsperre: abgelehnt"); T.eq(check.reason, "risk_refused", "in BankCredits Form (risk_refused)")
T.eq(check.hw, "sperre", "Grund fuer eigene Aktionen"); T.ok(check.evaluation ~= nil, "Bewertung bleibt fuer die Anzeige erhalten")
T.eq(mgr.loanService:disburse(1, 100000, 1, 60), nil, "Kreditsperre: keine Auszahlung")
HW.settings.setOn("B7", false)
T.ok(mgr.loanService:canDisburse(1, 100000, 1, 60).ok, "B7 aus: Sperre wirkt nicht")
HW.settings.setOn("B7", true)
st.sperre = false

-- ------------------------------------------------------------------ B9 Haushaltspruefung fuer ALLE Kredite
T.ok(mgr.loanService:canDisburse(1, 300000, 1, 60).ok, "ohne Historie gilt nur die Sicherheiten-Grenze")
st.schnitt, st.monate = 10000, 12      -- Stand letzter Monatswechsel: 10.000 im Monat -> 40 % = 4.000 Raten
T.ok(mgr.loanService:canDisburse(1, 100000, 1, 60).ok, "100.000 auf 5 Jahre (Rate 1.819): passt")
check = mgr.loanService:canDisburse(1, 300000, 1, 60)
T.ok(not check.ok, "300.000 auf 5 Jahre (Rate 5.457): abgelehnt"); T.eq(check.hw, "haushalt", "Grund Haushalt")
T.eq(check.reason, "risk_refused", "nach aussen nur 'abgelehnt'")
T.ok(mgr.loanService:canDisburse(1, 300000, 1, 120).ok, "300.000 auf 10 Jahre (Rate 2.967): passt")
local alt = Bank.kredit(1, 150000, 60)       -- laufender Hofkredit, Rate 2.729
T.near(B.ratenBestand(1, mgr.repository), alt.monthlyPayment, "laufende Raten des Hofs")
check = mgr.loanService:canDisburse(1, 100000, 1, 60)
T.ok(not check.ok and check.hw == "haushalt", "mit grossem Hofkredit: weitere 100.000 auf 5 Jahre abgelehnt")
T.ok(mgr.loanService:canDisburse(1, 100000, 1, 120).ok, "laengere Laufzeit: geht")
T.ok(mgr.loanService:canDisburse(1, 50000, 1, 60).ok, "kleinerer Betrag: geht")
HW.settings.set("B9", "quote", 60)
T.ok(mgr.loanService:canDisburse(1, 100000, 1, 60).ok, "Quote einstellbar (60 %)")
HW.settings.set("B9", "quote", 40)
HW.settings.setOn("B9", false)
T.ok(mgr.loanService:canDisburse(1, 100000, 1, 60).ok, "B9 aus: keine Haushaltspruefung")
HW.settings.setOn("B9", true)
T.ok(HW.intro("B9"), "nach dem Wiedereinschalten beginnt die Einfuehrung neu")
T.ok(mgr.loanService:canDisburse(1, 100000, 1, 60).ok, "Einfuehrungsphase: Haushaltspruefung lehnt noch nicht ab")
Bank.ohneEinfuehrung()
T.ok(not mgr.loanService:canDisburse(1, 100000, 1, 60).ok, "nach der Einfuehrung: abgelehnt")
st.monate = 2
T.ok(mgr.loanService:canDisburse(1, 100000, 1, 60).ok, "zu kurze Historie (2 Monate): nur Sicherheiten")
st.monate = 12
-- BankCredits eigene Ablehnung bleibt BankCredits
check = mgr.loanService:canDisburse(1, 4000000, 1, 240)
T.ok(not check.ok and check.hw == nil, "BankCredits eigene Ablehnung traegt keinen HW-Grund"); T.eq(check.reason, "limit_exceeded", "limit_exceeded bleibt")
-- revolvierende Linie: Zins auf den gezogenen Betrag zaehlt als Rate
alt.paidOff = true
local rev = Bank.kredit(1, 100000, 0, 8.5, 3)
rev.restAmount = 60000
T.near(B.ratenBestand(1, mgr.repository), 60000 * 0.085 / 12, "Linie: Zins auf den gezogenen Betrag")
rev.paidOff = true

-- ------------------------------------------------------------------ Sicherheiten
Stub.assets[1] = 200000
T.eq(mgr.creditService:getLiquidatedAssets(1, mgr.repository), 200000, "Konto im Plus: Sicherheiten unveraendert")
Bank.setzeKonto(1, -20000)
T.eq(mgr.creditService:getLiquidatedAssets(1, mgr.repository), 180000, "Minus auf dem Konto wird von den Sicherheiten abgezogen")
HW.settings.setOn("B3", false)
T.eq(mgr.creditService:getLiquidatedAssets(1, mgr.repository), 200000, "B3 aus: kein Abzug")
HW.settings.setOn("B3", true)
Bank.setzeKonto(1, -900000)
T.eq(mgr.creditService:getLiquidatedAssets(1, mgr.repository), 0, "Sicherheiten nie negativ")
Bank.setzeKonto(1, 100000)
st.festgeld[1] = { id = 1, betrag = 50000, laufzeit = 12, start = 3, ende = 15, satz100 = 250 }
T.eq(mgr.creditService:getLiquidatedAssets(1, mgr.repository), 240000, "Festgeld zaehlt zu 80 % als Sicherheit")
st.festgeld = {}

-- ------------------------------------------------------------------ Betriebszustand "schutz": alles reicht durch
st.score, st.sperre = 90, true
HW.setState("schutz", "Test")
T.near(mgr.creditService:getBorrowerLimit(1, mgr.repository), 200000, "schutz: Rahmen wie BankCredit")
T.eq(mgr.bankService:getConcentrationLimit(), 1250000, "schutz: Obergrenze wie BankCredit")
T.ok(mgr.loanService:canDisburse(1, 50000, 1, 60).ok, "schutz: keine Sperre, keine Haushaltspruefung")
T.ok(not T.logHas("wirft"), "kein Haken hat geworfen")
