-- Attrappen des Bank-Moduls: erweitert die BankCredit-Attrappe des Kerns (tests/core/stubs.lua) um das,
-- was Modul 4 beruehrt. Nachgebaut nach BankCredit 1.1.0.1 (D:\AlexHub\archiv\FS25_BankCredit\1.1.0.1),
-- Datei und Zeile stehen je Funktion dabei. Ohne Netz-Ereignisse und ohne Oberflaeche.
-- Diese Datei wird fuer ALLE Tests geladen (auch tests/core): sie aendert nichts am Verhalten, das der
-- Kern prueft (collectAll loggt und wirft wie zuvor).

local kernLoadBC = Stub.loadBC

function g_currentMission:getMoney(farmId)
    local farm = g_farmManager:getFarmById(farmId or self.ownFarmId)
    return farm ~= nil and farm.money or 0
end
g_currentMission.vehicleSystem = { vehicles = {} }
function g_currentMission.vehicleSystem:getVehicleByUniqueId(uid)
    for _, v in ipairs(self.vehicles) do
        if v.uniqueId == uid then return v end
    end
    return nil
end

FarmManager = { SPECTATOR_FARM_ID = 0 }
Logging = { warning = function(...) end, error = function(...) end }

Stub.inventory = {}     -- farmId -> Wert der Vorraete nach BankCredits Abschlag (getInventoryValue)

function Stub.loadBC()
    kernLoadBC()
    local E = Stub.BC

    table.insert(FinanceStats.statNames, "bankLoanPrincipal")
    FinanceStats.statNameToIndex.bankLoanPrincipal = #FinanceStats.statNames

    -- ---------------------------------------------------------------- Loan (Loan.lua:6-8, 21-40)
    E.Loan = { TYPE = { ANNUITY = 1, BULLET = 2, REVOLVING = 3 },
        RISK = { LOW = 1, MODERATE = 2, HIGH = 3, CRITICAL = 4, REFUSED = 5 }, PAYOFF_EPSILON = 1 }
    local Loan = E.Loan
    function Loan.isPayoffAmount(restAmount, amount)      -- Loan.lua:14-16
        return restAmount ~= nil and amount ~= nil and (amount >= restAmount or restAmount - amount < Loan.PAYOFF_EPSILON)
    end
    function Loan.new()
        return { id = 0, farmId = 0, type = 1, amount = 0, restAmount = 0, interestRate = 0, riskLevel = 1, duration = 0,
            restDuration = 0, dscr = 0, ltv = 0, paidOff = false, createdDay = 0, monthlyPayment = 0 }
    end

    -- ---------------------------------------------------------------- BankRepository (BankRepository.lua:12-84)
    E.BankRepository = {}
    local Repo_mt = Class(E.BankRepository)
    function E.BankRepository.new() return setmetatable({ loans = {}, nextId = 1 }, Repo_mt) end
    function E.BankRepository:getNextId()
        local id = self.nextId
        self.nextId = self.nextId + 1
        return id
    end
    function E.BankRepository:add(loan)
        self.loans[loan.id] = loan
        if loan.id >= self.nextId then self.nextId = loan.id + 1 end
    end
    function E.BankRepository:getById(id) return self.loans[id] end
    function E.BankRepository:getActive()
        local list = {}
        for _, loan in pairs(self.loans) do
            if not loan.paidOff then table.insert(list, loan) end
        end
        return list
    end
    function E.BankRepository:getByFarm(farmId)
        local list = {}
        for _, loan in pairs(self.loans) do
            if loan.farmId == farmId then table.insert(list, loan) end
        end
        return list
    end

    -- ---------------------------------------------------------------- InterestRateModel (InterestRateModel.lua:28-32, 156-189)
    E.InterestRateModel = { TYPE_SPREAD = { [1] = 0.0, [2] = 0.75, [3] = 5.0 } }
    local Rate_mt = Class(E.InterestRateModel)
    function E.InterestRateModel.new(rate) return setmetatable({ currentRate = rate or 3.5 }, Rate_mt) end
    function E.InterestRateModel:getRate() return self.currentRate end
    function E.InterestRateModel:getTypeSpread(loanType) return E.InterestRateModel.TYPE_SPREAD[loanType] or 0.0 end
    function E.InterestRateModel:getRateForRiskAndType(riskLevel, loanType)
        local surcharge = { [1] = 0.0, [2] = 0.75, [3] = 2.0, [4] = 5.0 }
        return self.currentRate + (surcharge[riskLevel] or 0.0) + (E.InterestRateModel.TYPE_SPREAD[loanType] or 0.0)
    end

    -- ---------------------------------------------------------------- BankService (BankService.lua:6-7, 47-75, 113-127)
    E.BankService = { DEFAULT_LEVERAGE = 10, CONCENTRATION_CAP = 0.25 }
    local BS_mt = Class(E.BankService)
    function E.BankService.new(ledger) return setmetatable({ ledger = ledger }, BS_mt) end
    function E.BankService:getLeverageRatio() return E.BankService.DEFAULT_LEVERAGE end
    function E.BankService:getTotalCapacity() return self.ledger.equity * self:getLeverageRatio() end
    function E.BankService:getAvailableCapacity()      -- ohne Verlustvorsorge
        return math.max(0, self:getTotalCapacity() - self.ledger.totalOutstanding)
    end
    function E.BankService:onInterestReceived(amount) self.ledger.equity = self.ledger.equity + amount end
    function E.BankService:onLoanDisbursed(loan) self.ledger.totalOutstanding = self.ledger.totalOutstanding + loan.amount end
    function E.BankService:onRepaymentReceived(principal) self.ledger.totalOutstanding = math.max(0, self.ledger.totalOutstanding - principal) end
    function E.BankService:getFarmExposure(farmId, repository)
        local total = 0
        for _, loan in pairs(repository:getByFarm(farmId)) do
            if not loan.paidOff then total = total + loan.restAmount end
        end
        return total
    end
    function E.BankService:getConcentrationLimit() return self:getTotalCapacity() * E.BankService.CONCENTRATION_CAP end

    -- ---------------------------------------------------------------- IncomeTracker (IncomeTracker.lua:83-91, 118-167)
    local IT = E.IncomeTracker
    function IT:getCurrentPeriodIndex()
        local env = g_currentMission.environment
        return (env.currentYear * 12) + env.currentPeriod
    end
    function IT:onMoneyChange(amount, farmId, moneyType)      -- IncomeTracker.lua:70-77
        if amount <= 0 then return end
        if farmId == nil or farmId <= 0 then return end
        local stat = moneyType and moneyType.statistic
        if stat == nil or not IT.TRACKED_STATS[stat] then return end
        Stub.income[farmId] = (Stub.income[farmId] or 0) + amount      -- wie die Kern-Attrappe
        self.history = self.history or {}
        local idx = self:getCurrentPeriodIndex()
        self.history[farmId] = self.history[farmId] or {}
        self.history[farmId][idx] = (self.history[farmId][idx] or 0) + amount
    end
    function IT:getWeightedAvg(farmId, periodCount, decay)
        decay = decay or 0.8
        local farmHistory = self.history and self.history[farmId]
        if farmHistory == nil then return 0 end
        local currentIdx = self:getCurrentPeriodIndex()
        local weightedSum, weightSum, weight = 0, 0, 1.0
        for i = 0, periodCount - 1 do
            weightedSum = weightedSum + (farmHistory[currentIdx - i] or 0) * weight
            weightSum = weightSum + weight
            weight = weight * decay
        end
        if weightSum == 0 then return 0 end
        return weightedSum / weightSum
    end
    function IT:hasHistory(farmId)
        local h = self.history and self.history[farmId]
        if h == nil then return false end
        for _ in pairs(h) do return true end
        return false
    end
    function IT:getSafeAvgIncome(farmId) return self:getWeightedAvg(farmId, 12, 0.8) end
    function IT:onPeriodChanged()        -- IncomeTracker.lua:172-185
        local cutoff = self:getCurrentPeriodIndex() - 11
        for _, farmHistory in pairs(self.history or {}) do
            for idx in pairs(farmHistory) do
                if idx < cutoff then farmHistory[idx] = nil end
            end
        end
    end

    -- ---------------------------------------------------------------- CreditService (CreditService.lua:139-296)
    local CS = E.CreditService      -- getLiquidatedAssets liefert der Kern (Stub.assets)
    function CS:getInventoryValue(farmId) return Stub.inventory[farmId] or 0 end
    function CS:getCurrentOutstanding(farmId, repository)
        local total = 0
        for _, loan in pairs(repository:getByFarm(farmId)) do
            if not loan.paidOff then total = total + loan.restAmount end
        end
        return total
    end
    function CS:getLTV(farmId, requestedAmount, repository)
        local assets = self:getLiquidatedAssets(farmId, repository)
        if assets <= 0 then return math.huge end
        local outstanding = repository and self:getCurrentOutstanding(farmId, repository) or 0
        return (outstanding + requestedAmount) / assets
    end
    function CS:getDSCR(farmId, monthlyPayment)
        if monthlyPayment <= 0 then return math.huge end
        local income = self.incomeTracker:getSafeAvgIncome(farmId)
        if income <= 0 then
            if not self.incomeTracker:hasHistory(farmId) then return math.huge end
            return 0
        end
        return income / monthlyPayment
    end
    function CS:getBorrowerLimit(farmId, repository)
        local assets = self:getLiquidatedAssets(farmId, repository)
        local income = self.incomeTracker:getSafeAvgIncome(farmId)
        local outstanding = self:getCurrentOutstanding(farmId, repository)
        return math.max(0, assets + income * 24 - outstanding)
    end
    function CS:scoreRisk(dscr, ltv)
        if dscr >= 1.50 and ltv <= 0.60 then return { level = 1, amountCapRatio = 1.00 } end
        if dscr >= 1.25 and ltv <= 0.75 then return { level = 2, amountCapRatio = 1.00 } end
        if dscr >= 1.00 and ltv <= 0.90 then return { level = 3, amountCapRatio = 1.00 } end
        if dscr >= 0.80 and ltv <= 0.95 then return { level = 4, amountCapRatio = 0.50 } end
        return { level = 5, amountCapRatio = 0.00 }
    end
    function CS:evaluateLoan(farmId, requestedAmount, monthlyPayment, rateModel, repository, loanType)
        local ltv = self:getLTV(farmId, requestedAmount, repository)
        local dscr = self:getDSCR(farmId, monthlyPayment)
        local risk = self:scoreRisk(dscr, ltv)
        return {
            risk = risk,
            effectiveAmount = requestedAmount * risk.amountCapRatio,
            typeSpread = rateModel:getTypeSpread(loanType or 1),
            effectiveRate = rateModel:getRateForRiskAndType(risk.level, loanType or 1),
            dscr = dscr, ltv = ltv,
        }
    end
    function CS:getEffectiveLimit(farmId, bankAvailableCapacity, repository, bankService)
        local limit = math.min(self:getBorrowerLimit(farmId, repository), bankAvailableCapacity)
        if bankService ~= nil then
            local room = math.max(0, bankService:getConcentrationLimit() - bankService:getFarmExposure(farmId, repository))
            limit = math.min(limit, room)
        end
        return limit
    end

    -- ---------------------------------------------------------------- LoanService (LoanService.lua:46-384)
    local LS = E.LoanService
    local kernCollectAll = LS.collectAll
    function LS:calculateAnnuityPayment(amount, annualRate, durationMonths)
        local r = annualRate / 100 / 12
        if r == 0 then return amount / durationMonths end
        return amount * r * (1 + r) ^ durationMonths / ((1 + r) ^ durationMonths - 1)
    end
    function LS:getMonthlyPayment(amount, annualRate, durationMonths, loanType)
        if loanType == Loan.TYPE.ANNUITY then return self:calculateAnnuityPayment(amount, annualRate, durationMonths) end
        return amount * (annualRate / 100) / 12
    end
    function LS:canDisburse(farmId, requestedAmount, loanType, durationMonths)     -- LoanService.lua:85-133
        if farmId == nil or farmId <= 0 then return { ok = false, reason = "invalid_farm" } end
        if requestedAmount == nil or requestedAmount <= 0 then return { ok = false, reason = "invalid_amount" } end
        local available = self.bankService:getAvailableCapacity()
        local effectiveLimit = self.creditService:getEffectiveLimit(farmId, available, self.repository, self.bankService)
        if requestedAmount > effectiveLimit then return { ok = false, reason = "limit_exceeded" } end
        if self.bankService:getFarmExposure(farmId, self.repository) + requestedAmount > self.bankService:getConcentrationLimit() then
            return { ok = false, reason = "concentration_exceeded" }
        end
        local monthlyPayment = self:getMonthlyPayment(requestedAmount, self.rateModel:getRate(), durationMonths, loanType)
        local evaluation = self.creditService:evaluateLoan(farmId, requestedAmount, monthlyPayment, self.rateModel, self.repository, loanType)
        if evaluation.risk.level == Loan.RISK.REFUSED then return { ok = false, reason = "risk_refused", evaluation = evaluation } end
        if evaluation.effectiveRate ~= self.rateModel:getRate() and evaluation.risk.amountCapRatio == 1.0 then
            local pass1Level = evaluation.risk.level
            local effectivePayment = self:getMonthlyPayment(evaluation.effectiveAmount, evaluation.effectiveRate, durationMonths, loanType)
            local pass2 = self.creditService:evaluateLoan(farmId, evaluation.effectiveAmount, effectivePayment, self.rateModel, self.repository, loanType)
            if pass2.risk.level >= pass1Level then evaluation = pass2 end
        end
        if evaluation.risk.level == Loan.RISK.REFUSED then return { ok = false, reason = "risk_refused", evaluation = evaluation } end
        return { ok = true, evaluation = evaluation }
    end
    function LS:disburse(farmId, requestedAmount, loanType, durationMonths)        -- LoanService.lua:141-193
        local check = self:canDisburse(farmId, requestedAmount, loanType, durationMonths)
        if not check.ok then return nil end
        local evaluation = check.evaluation
        local loan = Loan.new()
        loan.id = self.repository:getNextId()
        loan.farmId, loan.type = farmId, loanType
        loan.amount, loan.restAmount = evaluation.effectiveAmount, evaluation.effectiveAmount
        loan.interestRate, loan.riskLevel = evaluation.effectiveRate, evaluation.risk.level
        loan.duration, loan.restDuration = durationMonths, durationMonths
        loan.monthlyPayment = self:getMonthlyPayment(loan.amount, loan.interestRate, durationMonths, loanType)
        g_currentMission:addMoney(loan.amount, farmId, MoneyType.LOAN_PRINCIPAL, true, true)
        self.bankService:onLoanDisbursed(loan)
        self.repository:add(loan)
        return loan
    end
    function LS:collectMonthlyPayment(loan)                                        -- LoanService.lua:197-295
        if loan.paidOff then return end
        if loan.type == Loan.TYPE.REVOLVING then
            local charge = loan.restAmount * (loan.interestRate / 100) / 12 + (loan.amount - loan.restAmount) * 0.01 / 12
            if charge > 0 then g_currentMission:addMoney(-charge, loan.farmId, MoneyType.LOAN_INTEREST, true, true) end
            return
        end
        local interestPortion = loan.restAmount * (loan.interestRate / 100) / 12
        local principalPortion = loan.monthlyPayment - interestPortion
        if loan.type == Loan.TYPE.BULLET and loan.restDuration == 1 then principalPortion = loan.restAmount end
        if Loan.isPayoffAmount(loan.restAmount, principalPortion) then
            principalPortion = loan.restAmount
            loan.paidOff, loan.restDuration, loan.restAmount = true, 0, 0
        else
            loan.restAmount = math.floor((loan.restAmount - principalPortion) * 100 + 0.5) / 100
            loan.restDuration = loan.restDuration - 1
            if loan.restDuration <= 0 then loan.paidOff = true end
        end
        g_currentMission:addMoney(-interestPortion, loan.farmId, MoneyType.LOAN_INTEREST, true, true)
        if principalPortion > 0 then g_currentMission:addMoney(-principalPortion, loan.farmId, MoneyType.LOAN_PRINCIPAL, true, true) end
        self.bankService:onInterestReceived(interestPortion)
        self.bankService:onRepaymentReceived(principalPortion, loan.riskLevel)
    end
    function LS:collectAll()                                                       -- LoanService.lua:298-304
        kernCollectAll(self)         -- Log-Eintrag und Stub.bcCollectThrows wie in der Kern-Attrappe
        if not g_currentMission:getIsServer() or self.repository == nil then return end
        if self.incomeTracker ~= nil then self.incomeTracker:onPeriodChanged() end    -- im Spiel ein frueherer Abonnent
        for _, loan in pairs(self.repository:getActive()) do self:collectMonthlyPayment(loan) end
    end
    function LS:earlyRepayment(loan, amount)                                       -- LoanService.lua:310-384
        if not g_currentMission:getIsServer() or loan.paidOff or amount == nil or amount <= 0 then return 0 end
        amount = math.min(amount, loan.restAmount)
        if Loan.isPayoffAmount(loan.restAmount, amount) then amount = loan.restAmount end
        local penalty = amount * ((Stub.bcPenalty or 3.0) / 100)      -- BankSettings: Vorgabe 3,0 %
        g_currentMission:addMoney(-amount, loan.farmId, MoneyType.LOAN_PRINCIPAL, true, true)
        if penalty > 0 then
            g_currentMission:addMoney(-penalty, loan.farmId, MoneyType.LOAN_INTEREST, true, true)
            self.bankService:onInterestReceived(penalty)
        end
        if amount >= loan.restAmount then
            loan.paidOff, loan.restAmount, loan.restDuration = true, 0, 0
        else
            loan.restAmount = math.floor((loan.restAmount - amount) * 100 + 0.5) / 100
            if loan.monthlyPayment > 0 and loan.type == Loan.TYPE.ANNUITY then
                local r = loan.interestRate / 100 / 12
                local x = loan.restAmount * r / loan.monthlyPayment
                if r > 0 and x < 1 then
                    loan.restDuration = math.ceil(-math.log(1 - x) / math.log(1 + r))
                elseif r > 0 then
                    loan.restDuration = 1
                else
                    loan.restDuration = math.ceil(loan.restAmount / loan.monthlyPayment)
                end
            end
        end
        self.bankService:onRepaymentReceived(amount, loan.riskLevel)
        return penalty
    end

    -- ---------------------------------------------------------------- Aufbau wie Main.lua:118-143
    -- Laeuft nach dem loadedMission der Kern-Attrappe und vor Hofwirtschafts Phase 2.
    Mission00.loadMission00Finished = Utils.appendedFunction(Mission00.loadMission00Finished, function()
        local manager = g_currentMission.bankManager
        if manager == nil then return end
        MoneyType.LOAN_PRINCIPAL = MoneyType.register("bankLoanPrincipal", "bank_label_principal")
        manager.ledger = { equity = 500000, totalOutstanding = 0 }      -- BankSettings: Startkapital 500.000, Hebel 10
        manager.rateModel = E.InterestRateModel.new(3.5)
        manager.repository = E.BankRepository.new()
        manager.bankService = E.BankService.new(manager.ledger)
        manager.incomeTracker.history = {}
        manager.creditService.incomeTracker = manager.incomeTracker
        local ls = manager.loanService
        ls.bankService, ls.creditService, ls.repository, ls.rateModel = manager.bankService, manager.creditService, manager.repository, manager.rateModel
        ls.incomeTracker = manager.incomeTracker
    end)
end

-- ------------------------------------------------------------------ Hilfen fuer die Bank-Tests

Bank = {}

function Bank.mgr() return g_currentMission.bankManager end
function Bank.farm(farmId) return g_farmManager:getFarmById(farmId) end

-- Einnahme eines Hofs buchen, so dass BankCredit sie zaehlt
function Bank.einnahme(farmId, betrag)
    g_currentMission:addMoney(betrag, farmId, MoneyType.HARVEST_INCOME, true, true)
end

-- Kontostand setzen, ohne dass es als Einnahme zaehlt
function Bank.setzeKonto(farmId, betrag)
    Bank.farm(farmId).money = betrag
end

-- Kredit direkt in BankCredits Bestand legen (wie ein frueher aufgenommener Kredit), ohne Auszahlung
function Bank.kredit(farmId, betrag, monate, zins, loanType)
    local mgr = Bank.mgr()
    local loan = Stub.BC.Loan.new()
    loan.id = mgr.repository:getNextId()
    loan.farmId, loan.type = farmId, loanType or 1
    loan.amount, loan.restAmount = betrag, betrag
    loan.interestRate = zins or 3.5
    loan.duration, loan.restDuration = monate, monate
    loan.monthlyPayment = mgr.loanService:getMonthlyPayment(betrag, loan.interestRate, monate, loan.type)
    mgr.repository:add(loan)
    mgr.bankService:onLoanDisbursed(loan)
    return loan
end

-- n Monate laufen lassen; vor jedem Monatswechsel bekommt der Hof "einnahme" (zaehlt fuer den alten Monat)
function Bank.monate(n, farmId, einnahme)
    for _ = 1, n do
        if einnahme ~= nil and einnahme > 0 then Bank.einnahme(farmId, einnahme) end
        Stub.nextMonth(1)
    end
end

-- Meldungen, die als "wichtig" an eine Verbindung gingen: Liste der Textschluessel
function Bank.wichtig(conn)
    local list = {}
    for _, p in ipairs(conn.sent) do
        if p.className == "HWNoticeEvent" and p.event.stufe == "wichtig" then list[#list + 1] = p.event.textKey end
    end
    return list
end

-- Einfuehrungsphase ueberspringen (Tests der Regeln nach der Einfuehrung)
function Bank.ohneEinfuehrung()
    for _, b in ipairs({ "B1", "B3", "B4", "B6", "B7", "B9", "B12" }) do HW.settings.introStart[b] = -100 end
end

-- Menue-Zeile eines Abschnitts mit diesem Textschluessel (oder nil)
function Bank.zeile(zeilen, text)
    for _, z in ipairs(zeilen) do
        if z.text == text then return z end
    end
    return nil
end

-- ------------------------------------------------------------------ neue Bonitaet (ab 0.3.99)

-- Die Bank kennt den Hof: 24 Monate Einnahmen (umsatzMonat je Monat), Kundenalter und Einstufung gesetzt.
-- stufe: 0 kritisch .. 4 ausgezeichnet (Vorgabe 2 = solide). Liefert die Akte (st.bon).
function Bank.kunde(farmId, umsatzMonat, stufe, alter)
    -- Tests ohne Glueck: keine Kulanz (z1 = 0), das Gegenangebot wird immer genannt (z2 = 0)
    HWBankBonitaet.zufall = function() return 0 end
    local st = HWBank.hof(farmId)
    local monat = HW.month()
    st.einnahmen = {}
    for m = monat - 24, monat - 1 do st.einnahmen[m] = umsatzMonat or 0 end
    st.bon = nil
    local b = HWBank.akte.von(farmId, st)
    -- die Einstufung wird immer gerechnet: der Verlauf wird so gesetzt, dass die gewuenschte Note herauskommt
    stufe = stufe or 2
    b.gutschrift, b.beendet, b.eintraege, b.serie, b.stufe, b.zaehler = 0, {}, {}, 0, nil, 0
    if stufe == 0 then
        b.alter = alter or 12
        b.eintraege = { { art = "k", gewicht = 45, frist = 36, gefangen = false } }
    elseif stufe == 1 then
        b.alter = alter or 3
    elseif stufe == 2 then
        b.alter = alter or 12
    elseif stufe == 3 then
        b.alter, b.serie = alter or 12, 12
        b.beendet = { { betrag = 64000, raten = 24, monat = monat - 1 } }
    else
        b.alter, b.serie = alter or 24, 20
        b.beendet = { { betrag = 64000, raten = 24, monat = monat - 2 }, { betrag = 64000, raten = 24, monat = monat - 1 } }
    end
    HWBank.akte.rechne(farmId, st, Bank.mgr(), monat, false)
    -- KERN 1.2.0: Mindest-Umsaetze je Stufe deckeln; der Helfer SETZT die Stufe (Tests anderer Regeln)
    if b.stufe ~= stufe and (b.deckelGrund ~= nil or b.stufe > stufe) then b.stufe = stufe end
    if b.stufe ~= stufe then error("Bank.kunde: Einstufung " .. tostring(b.stufe) .. " statt " .. stufe .. " (Punkte " .. tostring(b.n) .. ")") end
    return b
end

-- alte Tests rechnen ohne Vertragsgebuehr
function Bank.ohneGebuehr()
    HW.settings.set("B6", "bon_gebuehr", 0)
    HW.settings.set("B6", "bon_gebuehrMin", 0)
end

-- letzte Meldung an eine Verbindung: Textschluessel und Argumente (ohne die stillen Antworten der Vorab-Auskunft)
function Bank.letzte(conn, stufe)
    for i = #conn.sent, 1, -1 do
        local pk = conn.sent[i]
        if pk.className == "HWNoticeEvent" and pk.event.stufe ~= "antwort" and (stufe == nil or pk.event.stufe == stufe) then
            return pk.event.textKey, HW.codec.decode(pk.event.argText) or {}, pk.event
        end
    end
end

-- Grund einer Ablehnung der neuen Pruefung: Schluessel der (ersten) Text-Zelle im Fenster "hw_bank_bon_eins"
function Bank.grund(conn)
    local key, args = Bank.letzte(conn)
    if key ~= "hw_bank_bon_eins" then return key end
    local zelle = args[1]
    if type(zelle) == "table" and zelle.key == "hw_bank_bon_zwei" then return zelle[1].key, zelle[2].key end
    return type(zelle) == "table" and zelle.key or nil
end

-- ------------------------------------------------------------------ finanzierter Kauf (Weg B)
-- Nach fz_antrag loest der Spieler-PC den normalen Kauf aus, das Spiel bucht den Preis und liefert das Fahrzeug
-- (Ablauf und Haken des Kerns: tests/core/test_16_vorschuss.lua). Hier nur das Ergebnis.
function Bank.kaufBereit() HW.vehicles.vorschussBereit = true end

function Bank.kaufe(farmId)
    local p = HW.vehicles.vorschuss.liste[farmId or 1]
    if p == nil then return nil end
    local v = { configFileName = p.item.xmlFilename, ownerFarmId = p.farmId, price = p.preis, sellPrice = p.preis * 0.85,
        uniqueId = "fzkauf" .. (#g_currentMission.vehicleSystem.vehicles + 1) }
    function v:getSellPrice() return self.sellPrice end
    function v:getOwnerFarmId() return self.ownerFarmId end
    function v:getName() return p.item.name end
    function v:delete()
        self.deleted = true
        for i, x in ipairs(g_currentMission.vehicleSystem.vehicles) do
            if x == self then table.remove(g_currentMission.vehicleSystem.vehicles, i) break end
        end
    end
    table.insert(g_currentMission.vehicleSystem.vehicles, v)
    g_currentMission:addMoney(-p.preis, p.farmId, MoneyType.SHOP_VEHICLE_BUY, true, false)
    HW.vehicles.vorschussErfuellt(p, {}, { v })
    return v
end
