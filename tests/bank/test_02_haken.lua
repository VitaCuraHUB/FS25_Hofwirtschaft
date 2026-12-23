-- Bank: Haken in BankCredit auf dem Server - B1 Obergrenze, B6 Rahmen und Zins, B7 Sperre, neue Kredite nur noch bei
-- unserer Bank (B9, Freigabe B.hkFreigabe), alte Kreditlinien, Sicherheiten; Abschalten je Baustein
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

-- ------------------------------------------------------------------ B6 Zins nach Einstufung (ab 0.3.99; der Rahmenfaktor ist entfallen)
Stub.assets[1] = 200000
local st = B.hof(1)
local function zins() return mgr.creditService:evaluateLoan(1, 50000, 900, mgr.rateModel, mgr.repository, 1).effectiveRate end
Bank.kunde(1, 50000, 2)
T.near(mgr.creditService:getBorrowerLimit(1, mgr.repository), 200000, "Rahmen wie BankCredit: kein Faktor nach Punkten mehr")
T.near(zins(), 3.5, "solide: Zins unveraendert")
local ev = mgr.creditService:evaluateLoan(1, 50000, 900, mgr.rateModel, mgr.repository, 1)
T.eq(ev.risk.level, 1, "Risiko unveraendert")
Bank.kunde(1, 50000, 4); T.near(zins(), 2.5, "ausgezeichnet: Zins -1,0")
Bank.kunde(1, 50000, 3); T.near(zins(), 3.0, "gut: Zins -0,5")
Bank.kunde(1, 50000, 1); T.near(zins(), 4.0, "vorsichtig: Zins +0,5")
Bank.kunde(1, 50000, 0); T.near(zins(), 4.5, "kritisch: Zins +1,0")
T.near(mgr.creditService:getBorrowerLimit(2, mgr.repository), 80000, "Hof 2 hat seinen eigenen Rahmen")
HW.settings.setOn("B6", false)
T.near(zins(), 3.5, "B6 aus: Zins wie BankCredit")
HW.settings.setOn("B6", true)
Bank.kunde(1, 50000, 4)
mgr.rateModel.currentRate = 1.25
T.near(zins(), 0.5, "Zins nie unter 0,5 %")
mgr.rateModel.currentRate = 3.5
-- der Zins wirkt bis in die Auszahlung (BankCredits eigener Antrag: nur noch mit abgeschaltetem B9)
HW.settings.setOn("B9", false)
local loan = mgr.loanService:disburse(1, 40000, 1, 60)
T.near(loan.interestRate, 2.5, "ausgezahlter Kredit traegt den Zins der Einstufung")
T.near(loan.monthlyPayment, R.annuitaet(40000, 2.5, 60), "Rate passt zum Zins")
loan.paidOff = true
mgr.ledger.totalOutstanding = 0
Bank.kunde(1, 50000, 2)

-- ------------------------------------------------------------------ B7 Kreditsperre (BankCredits Antrag, B9 aus)
Stub.assets[1] = 2000000
local check = mgr.loanService:canDisburse(1, 100000, 1, 60)
T.ok(check.ok, "ohne Sperre: Zusage")
st.mahn.stufe = 2
check = mgr.loanService:canDisburse(1, 100000, 1, 60)
T.ok(not check.ok, "Kreditsperre: abgelehnt"); T.eq(check.reason, "risk_refused", "in BankCredits Form (risk_refused)")
T.eq(check.hw, "sperre", "Grund fuer eigene Aktionen"); T.ok(check.evaluation ~= nil, "Bewertung bleibt fuer die Anzeige erhalten")
T.eq(mgr.loanService:disburse(1, 100000, 1, 60), nil, "Kreditsperre: keine Auszahlung")
HW.settings.setOn("B7", false)
T.ok(mgr.loanService:canDisburse(1, 100000, 1, 60).ok, "B7 aus: Sperre wirkt nicht")
HW.settings.setOn("B7", true)
st.mahn.stufe = 0
HW.settings.setOn("B9", true)

-- ------------------------------------------------------------------ B9: neue Kredite nur bei unserer Bank
local check
Bank.kunde(1, 16000, 2)         -- Ueberschuss 8.000 im Monat, solide: 60 % davon darf fuer Raten weggehen
T.eq(st.bon.hkLuft, 4800, "Luft fuer neue Hofkredit-Raten"); T.eq(B.sicht(1).hkLuft, 4800, "steht in der Sicht")
check = mgr.loanService:canDisburse(1, 100000, 1, 60)
T.ok(not check.ok, "BankCredits Antrag ist gesperrt, auch wenn er passen wuerde"); T.eq(check.hw, "neu_gesperrt", "Grund")
T.eq(check.reason, "risk_refused", "nach aussen nur 'abgelehnt'")
T.eq(mgr.loanService:disburse(1, 100000, 1, 60), nil, "keine Auszahlung ueber BankCredits Antrag")
-- unsere Freigabe: genau dieser Betrag, diese Laufzeit, dieser Hof; unser Zins
B.hkFreigabe = { farmId = 1, betrag = 100000, monate = 60, zins = 4.25, risiko = 2 }
check = mgr.loanService:canDisburse(1, 100000, 1, 60)
T.ok(check.ok, "mit Freigabe: Zusage"); T.near(check.evaluation.effectiveRate, 4.25, "unser Zins"); T.eq(check.evaluation.effectiveAmount, 100000, "ganzer Betrag")
T.ok(not mgr.loanService:canDisburse(1, 100001, 1, 60).ok, "anderer Betrag: keine Freigabe")
T.ok(not mgr.loanService:canDisburse(2, 100000, 1, 60).ok, "anderer Hof: keine Freigabe")
T.ok(not mgr.loanService:canDisburse(1, 100000, 2, 60).ok, "andere Kreditart: keine Freigabe")
B.hkFreigabe = { farmId = 1, betrag = 9000000, monate = 60, zins = 4.25, risiko = 2 }
check = mgr.loanService:canDisburse(1, 9000000, 1, 60)
T.ok(not check.ok and check.hw == "bank_voll", "die Kasse von BankCredit gilt auch fuer uns")
B.hkFreigabe = nil
-- die Luft rechnet die Akte weiter (Anzeige "frei / eng / zu")
local alt = Bank.kredit(1, 150000, 60)       -- laufender Hofkredit
T.near(B.ratenBestand(1, mgr.repository), alt.monthlyPayment, "laufende Raten des Hofs (tatsaechlich)")
B.akte.auffrischen(1)
T.eq(st.bon.hkLuft, math.floor(4800 - B.akte.hkRate(150000, alt.interestRate)), "der laufende Hofkredit nimmt Luft weg - nach seiner Restschuld")
alt.restAmount = 75000
B.akte.auffrischen(1)
T.eq(st.bon.hkLuft, math.floor(4800 - B.akte.hkRate(75000, alt.interestRate)), "Sondertilgung oeffnet: halbe Restschuld, halbe Last")
alt.restAmount = 150000
B.akte.auffrischen(1)
HW.settings.setOn("B9", false)
T.ok(mgr.loanService:canDisburse(1, 400000, 1, 60).ok, "B9 aus: BankCredit wie von Haus aus")
HW.settings.setOn("B9", true)
T.ok(not mgr.loanService:canDisburse(1, 400000, 1, 60).ok, "B9 wieder an: gilt sofort")
Bank.kunde(1, 0, 1)
T.eq(st.bon.hkLuft, 0, "ohne Einnahmen und mit Hofkredit: ausgeschoepft"); T.eq(st.bon.hkStatus, "zu", "Anzeige: ausgeschoepft")
Bank.kunde(1, 16000, 0)
T.eq(st.bon.hkLuft, 0, "Einstufung kritisch: kein neuer Hofkredit")
Bank.kunde(1, 16000, 2)
-- BankCredits eigene Ablehnung bleibt BankCredits
check = mgr.loanService:canDisburse(1, 4000000, 1, 240)
T.ok(not check.ok and check.hw == nil, "BankCredits eigene Ablehnung traegt keinen HW-Grund"); T.eq(check.reason, "limit_exceeded", "limit_exceeded bleibt")
-- alte Kreditlinie: ziehen gibt es nicht mehr
local linie = Bank.kredit(1, 100000, 0, 8.5, 3)
linie.restAmount = 10000
local geldVorher = Bank.farm(1).money
mgr.loanService:drawRevolving(linie, 5000)
T.eq(linie.restAmount, 10000, "Linie: nichts mehr gezogen"); T.eq(Bank.farm(1).money, geldVorher, "Linie: kein Geld")
linie.paidOff = true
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
st.mahn.stufe = 2
HW.setState("schutz", "Test")
T.near(mgr.creditService:getBorrowerLimit(1, mgr.repository), 200000, "schutz: Rahmen wie BankCredit")
T.eq(mgr.bankService:getConcentrationLimit(), 1250000, "schutz: Obergrenze wie BankCredit")
T.ok(mgr.loanService:canDisburse(1, 50000, 1, 60).ok, "schutz: keine Sperre, keine Haushaltspruefung")
T.ok(not T.logHas("wirft"), "kein Haken hat geworfen")
