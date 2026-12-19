-- FS25_Hofwirtschaft - Geld (Bauplan 2.2). Gehoert dem Kern.
-- Einzige Buchungsstelle: HW.money.book(farmId, betrag, art). Nur Server, mit Sperrflag.
-- Zwei Sorten von Arten:
--   vorhandene Statistik: HW.money.registerKind("btr_praemie", { stat = "vehicleRunningCost" })
--   eigene Statistik:     HW.money.registerKind("btr_auszahlung", { eigen = true, stat = "hwInsurancePayout",
--                             tax = "einnahme"|"ausgabe"|"neutral", bonitaet = false, textKey = "hw_btr_fin_auszahlung" })
-- Optional: leitplanke = "bussgeld" | "praemie" (Jahresdeckel aus den Einstellungen, Kern kuerzt).
-- G0-ABHAENGIG: Punkt 4 (MoneyType-IDs Server = Client bei spaeter Registrierung, LAST_ID),
--               Punkt 5 (Farm.changeBalance auf Clients), Punkt 10 (negatives Konto).
-- UNGETESTET im Spiel: g_currentMission:addMoney als Buchungsweg, Anzeige auf der Finanzseite.

HW.money = {
    kinds = {},          -- art -> def
    kindOrder = {},
    ownStats = {},       -- stat -> def (nur eigene Statistik)
    types = {},          -- stat -> MoneyType-Objekt (spaet aufgeloest)
    locked = false,      -- Sperrflag: true, waehrend HW selbst bucht
    sammel = {},         -- farmId -> { summe, posten }   (laufender Monat, fuer die Sammelzeile)
    jahr = {},           -- farmId -> jahr -> art -> summe  (S10: Kosten/Einnahmen durch Hofwirtschaft)
    deckel = {},         -- farmId -> jahr -> leitplanke -> verbrauchte Summe
    BUMP_LAST_ID = false,  -- G0 Punkt 4: RT zaehlt MoneyType.LAST_ID nach register selbst hoch, BC nicht
}

local M = HW.money
local TAX = { einnahme = true, ausgabe = true, neutral = true }
local LEITPLANKE = { bussgeld = "bussgeldJahrMax", praemie = "praemienJahrMax" }

function M.registerKind(art, def)
    if type(art) ~= "string" or type(def) ~= "table" or type(def.stat) ~= "string" then
        HW.log("core", "Geld-Art abgelehnt: " .. tostring(art))
        return false
    end
    if def.eigen then
        if not TAX[def.tax] or type(def.bonitaet) ~= "boolean" or type(def.textKey) ~= "string" then
            HW.log("core", "Geld-Art abgelehnt (eigene Statistik braucht tax, bonitaet, textKey): " .. art)
            return false
        end
        local other = M.ownStats[def.stat]
        if other ~= nil and (other.tax ~= def.tax or other.bonitaet ~= def.bonitaet) then
            HW.log("core", "Geld-Art abgelehnt (Statistik " .. def.stat .. " ist schon anders angemeldet): " .. art)
            return false
        end
        M.ownStats[def.stat] = def
        -- Eintrag in FinanceStats zur Ladezeit, auf Server und Client gleich
        if FinanceStats ~= nil and FinanceStats.statNameToIndex ~= nil and FinanceStats.statNameToIndex[def.stat] == nil then
            table.insert(FinanceStats.statNames, def.stat)
            FinanceStats.statNameToIndex[def.stat] = #FinanceStats.statNames
        end
    elseif def.tax ~= nil or def.bonitaet ~= nil then
        HW.log("core", "Hinweis: " .. art .. " nutzt eine vorhandene Statistik - tax/bonitaet werden ignoriert (RT und BC geben die Wirkung vor)")
    end
    if def.leitplanke ~= nil and LEITPLANKE[def.leitplanke] == nil then
        HW.log("core", "Geld-Art abgelehnt (unbekannte Leitplanke): " .. art)
        return false
    end
    if M.kinds[art] == nil then M.kindOrder[#M.kindOrder + 1] = art end
    def.art = art
    M.kinds[art] = def
    return true
end

-- Phase 2 (nach RT und BC): MoneyTypes der eigenen Statistiken registrieren, BC-Bonitaet eintragen.
function M.setupTypes()
    local stats = {}
    for stat in pairs(M.ownStats) do stats[#stats + 1] = stat end
    table.sort(stats)   -- feste Reihenfolge, damit die IDs auf Server und Client gleich entstehen
    for _, stat in ipairs(stats) do
        local def = M.ownStats[stat]
        if M.types[stat] == nil then
            local existing = M.findType(stat)
            if existing ~= nil then
                M.types[stat] = existing     -- Skripte wurden nicht neu geladen: nichts doppelt registrieren
            else
                local ok, mt = pcall(MoneyType.register, stat, def.textKey, HW.modName)
                if ok and mt ~= nil then
                    M.types[stat] = mt
                    if M.BUMP_LAST_ID and MoneyType.LAST_ID ~= nil then MoneyType.LAST_ID = MoneyType.LAST_ID + 1 end
                    HW.log("core", string.format("MoneyType registriert: %s id=%s", stat, tostring(mt.id)))
                else
                    HW.warnOnce("moneytype:" .. stat, "MoneyType laesst sich nicht registrieren: " .. stat)
                end
            end
        end
    end
    M.setupBonitaet()
end

-- BC zaehlt Einkommen nur nach Statistik (IncomeTracker.TRACKED_STATS entsteht erst in BCs Phase)
function M.setupBonitaet()
    local tracker = HW.access.env(HW.access.BC, "IncomeTracker")
    if type(tracker) ~= "table" or type(tracker.TRACKED_STATS) ~= "table" then return false end
    for stat, def in pairs(M.ownStats) do
        if def.bonitaet then tracker.TRACKED_STATS[stat] = true end
    end
    return true
end

-- MoneyType spaet und namentlich aufloesen (nie ueber feste IDs)
function M.findType(stat)
    if M.types[stat] ~= nil then return M.types[stat] end
    if type(MoneyType) ~= "table" then return nil end
    for _, v in pairs(MoneyType) do
        if type(v) == "table" and v.statistic == stat then
            return v
        end
    end
    return nil
end

function M.isBooking()
    return M.locked
end

local function capRemaining(farmId, jahr, leitplanke)
    local max = HW.settings.get("core", LEITPLANKE[leitplanke]) or 0
    local used = ((M.deckel[farmId] or {})[jahr] or {})[leitplanke] or 0
    return math.max(0, max - used)
end

-- S: bucht betrag (negativ = Kosten) auf den Hof. Liefert den wirklich gebuchten Betrag (0 = nichts).
function M.book(farmId, betrag, art)
    if not HW.isServer() then
        HW.warnOnce("bookclient", "HW.money.book wurde auf einem Client gerufen (" .. tostring(art) .. ") - ignoriert")
        return 0
    end
    if HW.state() ~= "normal" then return 0 end
    local def = M.kinds[art]
    if def == nil then
        HW.warnOnce("bookkind:" .. tostring(art), "unbekannte Geld-Art: " .. tostring(art))
        return 0
    end
    if type(betrag) ~= "number" or betrag ~= betrag or farmId == nil or farmId == 0 then return 0 end
    betrag = betrag >= 0 and math.floor(betrag + 0.5) or -math.floor(-betrag + 0.5)
    if betrag == 0 then return 0 end

    local jahr = HW.yearOf()
    if def.leitplanke ~= nil then
        local size = math.abs(betrag)
        if def.leitplanke == "bussgeld" then
            size = math.min(size, HW.settings.get("core", "bussgeldMax") or size)
        end
        size = math.min(size, capRemaining(farmId, jahr, def.leitplanke))
        if size <= 0 then
            HW.log("core", string.format("Leitplanke %s erreicht: Hof %s, %s wird nicht gebucht", def.leitplanke, tostring(farmId), art))
            return 0
        end
        betrag = betrag < 0 and -size or size
    end

    local moneyType = M.findType(def.stat)
    if moneyType == nil then
        HW.warnOnce("booktype:" .. def.stat, "kein MoneyType fuer Statistik " .. def.stat .. " - nichts gebucht")
        return 0
    end

    M.locked = true
    local ok, err = pcall(function()
        g_currentMission:addMoney(betrag, farmId, moneyType, true, false)
    end)
    M.locked = false
    if not ok then
        HW.warnOnce("bookfail:" .. art, "Buchung gescheitert (" .. art .. "): " .. tostring(err))
        return 0
    end

    if def.leitplanke ~= nil then
        M.deckel[farmId] = M.deckel[farmId] or {}
        M.deckel[farmId][jahr] = M.deckel[farmId][jahr] or {}
        M.deckel[farmId][jahr][def.leitplanke] = (M.deckel[farmId][jahr][def.leitplanke] or 0) + math.abs(betrag)
    end
    local s = M.sammel[farmId]
    if s == nil then
        s = { summe = 0, posten = 0 }
        M.sammel[farmId] = s
    end
    s.summe = s.summe + betrag
    s.posten = s.posten + 1
    M.jahr[farmId] = M.jahr[farmId] or {}
    M.jahr[farmId][jahr] = M.jahr[farmId][jahr] or {}
    M.jahr[farmId][jahr][art] = (M.jahr[farmId][jahr][art] or 0) + betrag
    return betrag
end

-- S: Sammelzeile je Hof ausgeben und Monatszaehler leeren (HWMonth ruft das am Ende des Monatslaufs)
function M.flushSammel()
    local done = {}
    for farmId, s in pairs(M.sammel) do
        if s.posten > 0 and HW.net ~= nil then
            HW.net.sendNotice(farmId, "sammel", "hw_core_sammelzeile", { s.summe, s.posten })
            done[#done + 1] = { farmId = farmId, summe = s.summe, posten = s.posten }
        end
    end
    M.sammel = {}
    HW.notices.sammel = {}
    return done
end

-- S: Summen "durch Hofwirtschaft" fuer ein Jahr -> kosten (positiv), einnahmen, je Art
function M.total(farmId, jahr)
    local kosten, einnahmen = 0, 0
    local arten = (M.jahr[farmId] or {})[jahr] or {}
    for _, v in pairs(arten) do
        if v < 0 then kosten = kosten - v else einnahmen = einnahmen + v end
    end
    return kosten, einnahmen, arten
end

function M.exportState()
    return { jahr = M.jahr, deckel = M.deckel }
end

function M.importState(data)
    M.jahr = type(data.jahr) == "table" and data.jahr or {}
    M.deckel = type(data.deckel) == "table" and data.deckel or {}
end

-- ------------------------------------------------------------------ Haken (nur der Kern)

-- Text "finance_<stat>" der Finanzseite: RT und BC ueberschreiben I18N.getText; die Kern-Huelle
-- reicht eigene Schluessel in die eigene Mod-Umgebung.
function M.installTextHook()
    if type(I18N) ~= "table" then return false end
    return HW.hooks.wrap(I18N, "getText", "guard", function(orig, self, text, modEnv)
        if modEnv == nil and type(text) == "string" then
            if string.sub(text, 1, 8) == "finance_" then
                local def = M.ownStats[string.sub(text, 9)]
                if def ~= nil then return orig(self, def.textKey, HW.modName) end
            elseif string.sub(text, 1, 3) == "hw_" then
                return orig(self, text, HW.modName)
            end
        end
        return orig(self, text, modEnv)
    end, { label = "I18N.getText" })
end

-- RT-Steuer: eigene Statistiken einordnen, damit kein "Uncategorised" im Log steht.
-- Besitzer "guard": die Einordnung gilt auch, wenn HW ruht (alte Zeilen bleiben in RTs Steuerliste).
function M.installTaxHook()
    local tax = HW.access.env(HW.access.RT, "RTTaxSystem")
    if type(tax) ~= "table" then return false end
    return HW.hooks.wrap(tax, "categoriseLineItem", "guard", function(orig, self, lineItem, taxStatement)
        local def = lineItem ~= nil and M.ownStats[lineItem.statistic] or nil
        if def == nil then return orig(self, lineItem, taxStatement) end
        local amount = math.abs(lineItem.amount or 0)
        if def.tax == "einnahme" then
            taxStatement.totalTaxableIncome = taxStatement.totalTaxableIncome + amount
            taxStatement.totalTaxedIncome = taxStatement.totalTaxedIncome + self:getTaxedAmount(lineItem, taxStatement)
        elseif def.tax == "ausgabe" then
            taxStatement.totalExpenses = taxStatement.totalExpenses + amount
        end
    end, { label = "RTTaxSystem.categoriseLineItem" })
end

-- BC-Sicherheiten: geteilter Haken, Module melden Anpasser ueber HW.collateral.addAdjuster
function M.installCollateralHook()
    local credit = HW.access.env(HW.access.BC, "CreditService")
    if type(credit) ~= "table" then return false end
    return HW.hooks.wrap(credit, "getLiquidatedAssets", "collateral", function(orig, self, farmId, ...)
        local wert = orig(self, farmId, ...)
        if type(wert) ~= "number" then return wert end
        return HW.collateral.apply(farmId, wert)
    end, { label = "CreditService.getLiquidatedAssets" })
end
