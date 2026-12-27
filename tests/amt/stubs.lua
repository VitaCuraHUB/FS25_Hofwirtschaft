-- Attrappen fuer Modul 3 (Amt). Wird nach tests/core/stubs.lua geladen und ERWEITERT Stub.loadRT/Stub.loadBC.
-- Nachgebaut aus dem echten Code (zum Lesen entpackt aus D:\AlexHub\archiv\FS25_RedTape\1.0.3.0 bzw.
-- FS25_BankCredit\1.1.0.1). Die Zeilenangaben stehen bei den Funktionen. Nur ASCII.
-- Die Datei ist passiv, solange niemand Stub.loadRT aufruft: sie wird fuer JEDEN Test geladen.

Stub.amt = { mahn = {}, limit = {}, land = {}, outstanding = {}, avgIncome = {} }
local X = Stub.amt

-- Monat setzen: fortlaufender Monat m (wie RedTape.getCumulativeMonth) -> Periode/Jahr der Umgebung
function X.setMonth(m)
    local moy = ((m - 1) % 12) + 1
    local cumYear = math.floor((m - 1) / 12)
    local env = g_currentMission.environment
    if moy >= 3 then
        env.currentYear = cumYear + 1
        env.currentPeriod = moy - 2
    else
        env.currentYear = cumYear
        env.currentPeriod = moy + 10
    end
end

-- Einfuehrungsphase aller Amt-Bausteine beenden (sonst gelten nur Hinweise)
function X.endIntro()
    for _, b in ipairs({ "A1", "A3", "S7", "S9", "S10" }) do HW.settings.introStart[b] = 1 end
end

function X.startIntro()
    for _, b in ipairs({ "A1", "A3", "S7", "S9", "S10" }) do HW.settings.introStart[b] = HW.month() end
end

-- ein Posten fuer die Steuer: lineItems[farm][monat] = { {statistic=, amount=} } (TaxSystem.lua:309-332)
function X.item(farmId, month, stat, amount)
    local ts = Stub.RT.TaxSystemInstance()
    ts.lineItems[farmId] = ts.lineItems[farmId] or {}
    ts.lineItems[farmId][month] = ts.lineItems[farmId][month] or {}
    table.insert(ts.lineItems[farmId][month], { statistic = stat, amount = amount, farmId = farmId })
    local known = false
    for _, f in ipairs(ts.farms) do if f == farmId then known = true end end
    if not known then table.insert(ts.farms, farmId) end
end

function X.setLand(farmId, ha)
    X.land[farmId] = ha
    g_farmlandManager = { farmlands = {} }
    for fid, h in pairs(X.land) do
        g_farmlandManager.farmlands[fid] = { id = fid, farmId = fid, field = { getAreaHa = function() return h end } }
    end
end

local origLoadRT = Stub.loadRT
local origLoadBC = Stub.loadBC

function Stub.loadRT()
    origLoadRT()
    local E = Stub.RT
    X.bauEreignisse()           -- im Spiel gibt es Bauen und Verkaufen immer
    local rtGetCum = E.RedTape.getCumulativeMonth

    g_storeManager.items["buildings/halle.xml"] = { name = "Maschinenhalle" }
    g_storeManager.items["buildings/silo.xml"] = { name = "Getreidesilo" }

    -- "Spielstand" von RedTape: Tests koennen AMT_SAVED_GRANTS (Tabelle id -> Antrag) setzen; sie liegt nach loadMap im GrantSystem
    local origLoadMap = E.RedTape.loadMap
    function E.RedTape:loadMap()
        origLoadMap(self)
        for id, g in pairs(AMT_SAVED_GRANTS or {}) do
            local copy = {}
            for k, v in pairs(g) do copy[k] = v end
            self.GrantSystem.grants[id] = copy
        end
    end

    -- Zugriff auf die einzige TaxSystem-Instanz (nach loadMap)
    function E.TaxSystemInstance() return g_currentMission.RedTape.TaxSystem end

    -- ---------------------------------------------------------------- Politik (PolicySystem.lua:342-470)
    local oldPSnew = E.RTPolicySystem.new
    E.RTPolicySystem.TIER = { A = 1, B = 2, C = 3, D = 4 }
    function E.RTPolicySystem.new()
        local o = oldPSnew()
        o.warnings, o.points = {}, {}
        return o
    end
    function E.RTPolicySystem:getProgressForFarm(farmId)       -- vereinfacht: Stufe aus Stub.amt.tier
        return { points = 0, tier = X.tier or 4 }
    end

    -- ---------------------------------------------------------------- Ereignisse
    E.RTGrantStatusUpdateEvent = {}
    local SU_mt = Class(E.RTGrantStatusUpdateEvent, Event)
    InitEventClass(E.RTGrantStatusUpdateEvent, "RTGrantStatusUpdateEvent")
    function E.RTGrantStatusUpdateEvent.emptyNew() return Event.new(SU_mt) end
    function E.RTGrantStatusUpdateEvent.new(farmId, grantId, newStatus, approvedAmount)     -- GrantStatusUpdateEvent.lua:9-17
        local self = E.RTGrantStatusUpdateEvent.emptyNew()
        self.farmId, self.grantId, self.newStatus, self.approvedAmount = farmId, grantId, newStatus, approvedAmount or 0
        return self
    end
    function E.RTGrantStatusUpdateEvent:writeStream(streamId)
        streamWriteInt32(streamId, self.farmId); streamWriteString(streamId, self.grantId)
        streamWriteInt32(streamId, self.newStatus); streamWriteFloat32(streamId, self.approvedAmount)
    end
    function E.RTGrantStatusUpdateEvent:readStream(streamId, connection)
        self.farmId = streamReadInt32(streamId); self.grantId = streamReadString(streamId)
        self.newStatus = streamReadInt32(streamId); self.approvedAmount = streamReadFloat32(streamId)
        self:run(connection)
    end
    function E.RTGrantStatusUpdateEvent:run(connection)        -- GrantStatusUpdateEvent.lua:37-47
        if not connection:getIsServer() then
            g_server:broadcastEvent(E.RTGrantStatusUpdateEvent.new(self.farmId, self.grantId, self.newStatus, self.approvedAmount))
        end
        g_currentMission.RedTape.GrantSystem:updateGrantStatus(self.grantId, self.newStatus, self.approvedAmount)
    end

    E.RTGrantApplicationEvent = {}
    local GA_mt = Class(E.RTGrantApplicationEvent, Event)
    InitEventClass(E.RTGrantApplicationEvent, "RTGrantApplicationEvent")
    function E.RTGrantApplicationEvent.emptyNew() return Event.new(GA_mt) end
    X.grantCounter = 0
    function E.RTGrantApplicationEvent.new(farmId, xmlFile, price, grantId)        -- GrantApplicationEvent.lua:10-17
        local self = E.RTGrantApplicationEvent.emptyNew()
        X.grantCounter = X.grantCounter + 1
        self.farmId, self.xmlFile, self.price = farmId, xmlFile, price
        self.grantId = grantId or ("G" .. X.grantCounter)
        return self
    end
    function E.RTGrantApplicationEvent:writeStream(streamId)
        streamWriteInt32(streamId, self.farmId); streamWriteString(streamId, self.xmlFile)
        streamWriteFloat32(streamId, self.price); streamWriteString(streamId, self.grantId)
    end
    function E.RTGrantApplicationEvent:readStream(streamId, connection)
        self.farmId = streamReadInt32(streamId); self.xmlFile = streamReadString(streamId)
        self.price = streamReadFloat32(streamId); self.grantId = streamReadString(streamId)
        self:run(connection)
    end
    function E.RTGrantApplicationEvent:run(connection)         -- GrantApplicationEvent.lua:34-43
        if not connection:getIsServer() then
            g_server:broadcastEvent(E.RTGrantApplicationEvent.new(self.farmId, self.xmlFile, self.price, self.grantId))
        end
        g_currentMission.RedTape.GrantSystem:applyForGrant(self.farmId, self.xmlFile, self.price, self.grantId)
    end

    -- Steuer
    E.RTTaxStatementPaidEvent = {}
    local TP_mt = Class(E.RTTaxStatementPaidEvent, Event)
    InitEventClass(E.RTTaxStatementPaidEvent, "RTTaxStatementPaidEvent")
    function E.RTTaxStatementPaidEvent.emptyNew() return Event.new(TP_mt) end
    function E.RTTaxStatementPaidEvent.new(farmId, amountPaid)         -- TaxStatementPaidEvent.lua:11-16
        local self = E.RTTaxStatementPaidEvent.emptyNew()
        self.farmId, self.amountPaid = farmId, amountPaid
        return self
    end
    function E.RTTaxStatementPaidEvent:writeStream(streamId)
        streamWriteInt32(streamId, self.farmId); streamWriteFloat32(streamId, self.amountPaid)
    end
    function E.RTTaxStatementPaidEvent:readStream(streamId, connection)
        self.farmId = streamReadInt32(streamId); self.amountPaid = streamReadFloat32(streamId)
        self:run(connection)
    end
    function E.RTTaxStatementPaidEvent:run(connection)         -- TaxStatementPaidEvent.lua:35-44
        if not connection:getIsServer() then
            g_server:broadcastEvent(E.RTTaxStatementPaidEvent.new(self.farmId, self.amountPaid))
        end
        g_currentMission.RedTape.TaxSystem:markTaxStatementAsPaid(self.farmId, self.amountPaid)
        g_farmManager:getFarmById(self.farmId):changeBalance(-self.amountPaid, MoneyType.TAX_PAID)
    end

    E.RTNewTaxStatementEvent = {}
    function E.RTNewTaxStatementEvent.new(statement) return { statement = statement, writeStream = function() end,
        run = function(self) g_currentMission.RedTape.TaxSystem:storeTaxStatement(self.statement) end } end

    -- Schleife Client -> Server wie im Einzelspieler/Host: das Ereignis laeuft sofort auf dem Server
    local loop = { getIsServer = function() return false end }
    function loop:sendEvent(ev) ev:run(self) end
    X.loop = loop

    -- ---------------------------------------------------------------- Zuschuesse (GrantSystem.lua)
    E.RTGrantSystem = E.RTGrantSystem or {}
    local GS = E.RTGrantSystem
    GS.STATUS = { PENDING = 1, APPROVED = 2, REJECTED = 3, COMPLETE = 4 }
    GS.APPLICATION_COST = 500
    GS.MIN_PRICE_FOR_GRANT, GS.COOLDOWN_PERIOD_MONTHS, GS.hwOriginal = 80000, 6, nil
    function GS:onPlaceablePurchased(farmId, xmlFilename)      -- GrantSystem.lua: erste passende Zusage auszahlen
        for _, grant in pairs(self.grants) do
            if grant.farmId == farmId and grant.xmlFile == xmlFilename and grant.status == GS.STATUS.APPROVED then
                g_farmManager:getFarmById(farmId):changeBalance(grant.amount, MoneyType.GRANT_RECEIVED)
                self:updateGrantStatus(grant.id, GS.STATUS.COMPLETE, grant.amount)
                return
            end
        end
    end
    MoneyType.GRANT_APPLICATION_COST = MoneyType.register("grantApplicationCost", "rt_ui_grantApplicationCost")
    MoneyType.GRANT_RECEIVED = MoneyType.register("grantReceived", "rt_ui_grantReceived")
    local GS_mt = { __index = GS }
    function GS.new() return setmetatable({ grants = {}, rtEvents = {} }, GS_mt) end
    function GS:periodChanged()                                -- GrantSystem.lua:154-160
        Stub.rtLog[#Stub.rtLog + 1] = "grant"
        self:processGrantApplications()
    end
    function GS:processGrantApplications()                     -- Original: wuerfelt (Z. 168-198). Attrappe: genehmigt alles Faellige.
        local month = E.RedTape.getCumulativeMonth()
        local ids = {}
        for id in pairs(self.grants) do ids[#ids + 1] = id end
        table.sort(ids)
        for _, id in ipairs(ids) do
            local grant = self.grants[id]
            if grant.status == GS.STATUS.PENDING and grant.assessmentMonth <= month then
                Stub.rtLog[#Stub.rtLog + 1] = "rt-wuerfel:" .. id
                g_client:getServerConnection():sendEvent(E.RTGrantStatusUpdateEvent.new(grant.farmId, id, GS.STATUS.APPROVED, grant.price * 0.3))
            end
        end
    end
    function GS:getGrantPercentageForTier(tier) return 0.30 + 0.01 * (4 - tier) end        -- vereinfacht: ohne Zufall
    function GS:applyForGrant(farmId, xmlFile, price, grantId)  -- GrantSystem.lua:229-256
        g_farmManager:getFarmById(farmId):changeBalance(-GS.APPLICATION_COST, MoneyType.GRANT_APPLICATION_COST)
        local month = E.RedTape.getCumulativeMonth()
        self.grants[grantId] = { id = grantId, farmId = farmId, xmlFile = xmlFile, price = price, status = GS.STATUS.PENDING,
            applicationMonth = month, assessmentMonth = month + (X.assessmentDelay or 3), amount = 0 }
        return grantId
    end
    function GS:updateGrantStatus(grantId, newStatus, approvedAmount)      -- GrantSystem.lua:316-350 (ohne Ereignisprotokoll)
        local grant = self.grants[grantId]
        if not grant then return end
        grant.status = newStatus
        if newStatus == GS.STATUS.APPROVED then grant.amount = approvedAmount
        else grant.completionMonth = E.RedTape.getCumulativeMonth() end
        self.rtEvents[#self.rtEvents + 1] = { grantId = grantId, status = newStatus }
    end
    function GS:canFarmApplyForGrant(farmId)                   -- GrantSystem.lua:~370-395
        local month = E.RedTape.getCumulativeMonth()
        for _, grant in pairs(self.grants) do
            if grant.farmId == farmId then
                if grant.status == GS.STATUS.PENDING or grant.status == GS.STATUS.APPROVED then return false end
                if grant.status == GS.STATUS.COMPLETE and (month - (grant.completionMonth or 0)) < GS.COOLDOWN_PERIOD_MONTHS then return false end
            end
        end
        return true
    end

    -- ---------------------------------------------------------------- Steuer (TaxSystem.lua)
    local TS = E.RTTaxSystem
    TS.TAX_CALCULATION_MONTH, TS.TAX_PAYMENT_MONTH = 4, 9
    MoneyType.TAX_PAID = MoneyType.register("taxCost", "rt_ui_taxCost")
    local TS_mt = { __index = TS }
    function TS.new()
        return setmetatable({ lineItems = {}, taxStatements = {}, farms = {}, customRates = {}, lossRollover = {} }, TS_mt)
    end
    function TS:getTaxRate(farmId) return X.taxRate or 0.2 end
    E.RTTaxStatement = {}
    function E.RTTaxStatement.new()
        return { farmId = -1, month = E.RedTape.getCumulativeMonth(), totalTaxableIncome = 0, totalTaxedIncome = 0,
            totalExpenses = 0, totalTax = 0, taxRate = 0.2, notes = {}, paid = false, lossRolloverUsed = 0, lossRolloverGenerated = 0 }
    end
    function TS:generateTaxStatement(farmId, startMonth, endMonth, finalizeRollover)    -- TaxSystem.lua:431-510
        finalizeRollover = finalizeRollover or false
        local st = E.RTTaxStatement.new()
        st.farmId = farmId
        st.taxRate = self:getTaxRate(farmId)
        for month, items in pairs(self.lineItems[farmId] or {}) do
            if month >= startMonth and month <= endMonth then
                for _, item in ipairs(items) do self:categoriseLineItem(item, st) end
            end
        end
        local base = st.totalTaxedIncome - st.totalExpenses
        local existing = self.lossRollover[farmId] or 0
        if base < 0 then
            if finalizeRollover then self.lossRollover[farmId] = math.min(existing + math.abs(base), 5000000) end
            st.totalTax = 0
        else
            local used = math.min(existing, base)
            if finalizeRollover then self.lossRollover[farmId] = existing - used end
            st.totalTax = math.floor((base - used) * st.taxRate)
        end
        return st
    end
    function TS:createAnnualTaxStatements()                    -- TaxSystem.lua:512-520
        local minMonth, maxMonth = E.RedTape.getCumulativeMonth() - 12, E.RedTape.getCumulativeMonth() - 1
        for _, farmId in ipairs(self.farms) do
            local st = self:generateTaxStatement(farmId, minMonth, maxMonth, true)
            g_client:getServerConnection():sendEvent(E.RTNewTaxStatementEvent.new(st))
        end
    end
    function TS:storeTaxStatement(st)                          -- TaxSystem.lua:527-540
        for i, existing in ipairs(self.taxStatements) do
            if existing.farmId == st.farmId then self.taxStatements[i] = st; return end
        end
        table.insert(self.taxStatements, st)
    end
    function TS:processTaxStatements()                         -- TaxSystem.lua:542-554
        if g_currentMission:getIsServer() then
            for _, st in ipairs(self.taxStatements) do
                if not st.paid then
                    g_client:getServerConnection():sendEvent(E.RTTaxStatementPaidEvent.new(st.farmId, st.totalTax))
                end
            end
        end
    end
    function TS:markTaxStatementAsPaid(farmId, amountPaid)     -- TaxSystem.lua:557-566
        for _, st in ipairs(self.taxStatements) do
            if st.farmId == farmId then st.paid = true; st.amountPaid = amountPaid; return end
        end
    end
    function TS:getCurrentYearTaxToDate(farmId)                -- TaxSystem.lua:568-579
        local cum = E.RedTape.getCumulativeMonth()
        local month = E.RedTape.periodToMonth(g_currentMission.environment.currentPeriod)
        local back = (month - TS.TAX_CALCULATION_MONTH + 12) % 12
        return self:generateTaxStatement(farmId, cum - back, cum, false)
    end
    function TS:periodChanged()                                -- TaxSystem.lua:284-306 (ohne Aufraeumen)
        Stub.rtLog[#Stub.rtLog + 1] = "tax"
        local month = E.RedTape.periodToMonth(g_currentMission.environment.currentPeriod)
        if month == TS.TAX_CALCULATION_MONTH then self:createAnnualTaxStatements() end
        if month == TS.TAX_PAYMENT_MONTH then self:processTaxStatements() end
    end
end

function Stub.loadBC()
    origLoadBC()
    local E = Stub.BC
    -- CreditService.lua:210-232, IncomeTracker.lua:165
    function E.CreditService:getCurrentOutstanding(farmId, repository) return X.outstanding[farmId] or 0 end
    function E.CreditService:getBorrowerLimit(farmId, repository)
        if X.limit[farmId] ~= nil then return X.limit[farmId] end
        return 0
    end
    function E.IncomeTracker:getSafeAvgIncome(farmId) return X.avgIncome[farmId] or 0 end
    Mission00.loadMission00Finished = Utils.appendedFunction(Mission00.loadMission00Finished, function()
        g_currentMission.bankManager.repository = {}
    end)
end

-- Nur auf Wunsch: Ereignisse an den Server laufen sofort auf dem Server (wie im Einzelspieler/Host).
-- Die Kern-Tests brauchen weiter die aufzeichnende Verbindung (Stub.toServer), deshalb nicht global.
function X.useLoop()
    g_client = { getServerConnection = function() return X.loop end }
end

-- Antraege wie vor der Regel 2 (Gebuehr, RedTapes Wuerfelmonat, Aussicht bzw. alte Nachweise): so liegen sie im Spielstand
function X.alteRegel()
    HW.amt.foerder.neu = function() return false end
    HW.amt.foerder.schalter()
end

-- Spiel: Bauen (BuyPlaceableEvent mit RedTapes angehaengter Funktion) und Verkaufen/Abreissen (SellPlaceableEvent)
function X.bauEreignisse()
    PlaceableLoadingState = { OK = 1, ERROR = 2 }
    BuyPlaceableEvent = { onPlaceableBoughtCallback = function(self, placeable, loadingState)
        if loadingState == PlaceableLoadingState.OK then
            g_currentMission.RedTape.GrantSystem:onPlaceablePurchased(placeable:getOwnerFarmId(), placeable.xmlFile.filename)
        end
    end }
    SellPlaceableEvent = { run = function(self, connection)
        local p = self.placeable
        if self.abgelehnt then return end
        g_farmManager:getFarmById(p.farm):changeBalance(self.forFullPrice and p.price or p.price / 2, MoneyType.SHOP_PROPERTY_SELL)
        p.markedForDeletion = true
    end }
end

function X.gebaeude(uid, xml, preis, farm)
    local p = { farm = farm or 1, price = preis, xmlFile = { filename = xml } }
    function p:getUniqueId() return uid end
    function p:getOwnerFarmId() return self.farm end
    function p:getPrice() return self.price end
    return p
end
