-- FS25_Hofwirtschaft - Geld (Bauplan 2.2). Gehoert dem Kern.
-- Einzige Buchungsstelle: HW.money.book(farmId, betrag, art). Nur Server, mit Sperrflag.
-- Zwei Sorten von Arten:
--   vorhandene Statistik: HW.money.registerKind("btr_praemie", { stat = "vehicleRunningCost" })
--   eigene Statistik:     HW.money.registerKind("btr_auszahlung", { eigen = true, stat = "hwInsurancePayout",
--                             tax = "einnahme"|"ausgabe"|"neutral", bonitaet = false, textKey = "hw_btr_fin_auszahlung" })
-- Optional: leitplanke = "bussgeld" | "praemie" (Jahresdeckel aus den Einstellungen, Kern kuerzt).
-- G0-Lauf 19.12.2026: MoneyType.register vergibt selbst eine fortlaufende ID und zaehlt LAST_ID nicht hoch
--   (RT zaehlt von Hand, BC nicht; BCs IDs 45/46 liegen ueber LAST_ID 44, eine spaete Registrierung bekam auf
--   Server und Client die 47). HW zaehlt LAST_ID deshalb NICHT hoch. Farm.changeBalance laeuft nur auf dem Server.
-- OFFEN: Punkt 10 (negatives Konto).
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

local function buche(farmId, betrag, art, rueck)
    if not HW.isServer() then
        HW.warnOnce("bookclient", "HW.money.book wurde auf einem Client gerufen (" .. tostring(art) .. ") - ignoriert")
        return 0
    end
    if not rueck and HW.state() ~= "normal" then return 0 end
    local def = M.kinds[art]
    if def == nil then
        HW.warnOnce("bookkind:" .. tostring(art), "unbekannte Geld-Art: " .. tostring(art))
        return 0
    end
    if type(betrag) ~= "number" or betrag ~= betrag or farmId == nil or farmId == 0 then return 0 end
    betrag = betrag >= 0 and math.floor(betrag + 0.5) or -math.floor(-betrag + 0.5)
    if betrag == 0 then return 0 end
    -- ein geloeschter Hof: addMoney kehrt im Spiel still zurueck, die Buchung waere nur scheinbar geschehen
    if g_farmManager ~= nil and g_farmManager:getFarmById(farmId) == nil then
        HW.warnOnce("bookfarm:" .. tostring(farmId), "Hof " .. tostring(farmId) .. " gibt es nicht - nichts gebucht (" .. art .. ")")
        return 0
    end

    local jahr = HW.yearOf()
    local leitplanke = not rueck and def.leitplanke or nil
    if leitplanke ~= nil then
        local size = math.abs(betrag)
        if leitplanke == "bussgeld" then
            size = math.min(size, HW.settings.get("core", "bussgeldMax") or size)
        end
        size = math.min(size, capRemaining(farmId, jahr, leitplanke))
        if size <= 0 then
            HW.log("core", string.format("Leitplanke %s erreicht: Hof %s, %s wird nicht gebucht", leitplanke, tostring(farmId), art))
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

    if leitplanke ~= nil then
        M.deckel[farmId] = M.deckel[farmId] or {}
        M.deckel[farmId][jahr] = M.deckel[farmId][jahr] or {}
        M.deckel[farmId][jahr][leitplanke] = (M.deckel[farmId][jahr][leitplanke] or 0) + math.abs(betrag)
    end
    -- in die Sammelmeldung kommt nur, was der Monatswechsel selbst bucht (nicht Kaeufe, Auszahlungen, Klicks)
    if HW.monthRun ~= nil and (HW.monthRun.running or 0) > 0 then
        local s = M.sammel[farmId]
        if s == nil then
            s = { summe = 0, posten = 0 }
            M.sammel[farmId] = s
        end
        s.summe = s.summe + betrag
        s.posten = s.posten + 1
    end
    M.jahr[farmId] = M.jahr[farmId] or {}
    M.jahr[farmId][jahr] = M.jahr[farmId][jahr] or {}
    M.jahr[farmId][jahr][art] = (M.jahr[farmId][jahr][art] or 0) + betrag
    return betrag
end

-- SC: DIE Geldformatierung fuer Texte: Waehrung des Spielers, Minus immer vorn ("- EUR 5.200", nie "EUR -5.200")
function M.text(betrag)
    local v = tonumber(betrag) or 0
    local text = tostring(math.abs(v))
    pcall(function() text = g_i18n:formatMoney(math.abs(v), 0, true, false) end)
    if v <= -0.5 then return "- " .. text end
    return text
end

-- S: bucht betrag (negativ = Kosten) auf den Hof. Liefert den wirklich gebuchten Betrag (0 = nichts).
function M.book(farmId, betrag, art)
    return buche(farmId, betrag, art, false)
end

-- S: Rueckbuchung eines Vorschusses (Kauf abgebrochen): ohne Zustandspruefung und ohne Jahresdeckel, damit das
-- Geld auch zurueckkommt, wenn die Mod inzwischen ruht oder abgebaut wird. NUR fuer den Vorschuss.
function M.bookRueck(farmId, betrag, art)
    return buche(farmId, betrag, art, true)
end

-- ------------------------------------------------------------------ gemeinsamer Bussgeld-Jahresdeckel
-- Fuer Bussgelder, die NICHT ueber HW.money.book laufen (RedTapes WarnAndFine in Modul rl):
--   rest = HW.money.fineRest(farmId)          Euro, die dieses Jahr noch als Bussgeld moeglich sind
--   HW.money.fineBooked(farmId, betrag)       danach eintragen
-- Bussgelder ueber book(..., art mit leitplanke = "bussgeld") zaehlen in denselben Topf.
function M.fineRest(farmId)
    return capRemaining(farmId, HW.yearOf(), "bussgeld")
end

function M.fineBooked(farmId, betrag)
    betrag = math.abs(tonumber(betrag) or 0)
    if betrag <= 0 or farmId == nil then return false end
    local jahr = HW.yearOf()
    M.deckel[farmId] = M.deckel[farmId] or {}
    M.deckel[farmId][jahr] = M.deckel[farmId][jahr] or {}
    M.deckel[farmId][jahr].bussgeld = (M.deckel[farmId][jahr].bussgeld or 0) + betrag
    return true
end

-- ------------------------------------------------------------------ Filter auf Belastungen fremder Herkunft
-- HW.money.onCharge("<id>", "wagePayment", function(farmId, betrag, moneyType) return neuerBetrag end)    S
-- Wirkt auf g_currentMission:addMoney mit negativem Betrag und dieser Statistik - NICHT auf Buchungen von
-- HW.money.book. betrag und neuerBetrag sind negativ (Belastung); 0 = ganz erlassen. Mehrere Filter laufen in der
-- Reihenfolge der Anmeldung; ein werfender Filter wird uebergangen.
-- UNGETESTET im Spiel: ob Helferlohn und FieldLeasing-Pacht ueber addMoney laufen.
M.charge = { filters = {}, installed = false }

function M.onCharge(modulId, stat, fn)
    if type(stat) ~= "string" or type(fn) ~= "function" then return false end
    M.charge.filters[stat] = M.charge.filters[stat] or {}
    for _, f in ipairs(M.charge.filters[stat]) do
        if f.modul == modulId then
            f.fn = fn
            return true
        end
    end
    table.insert(M.charge.filters[stat], { modul = modulId, fn = fn })
    M.installChargeHook()
    return true
end

function M.installChargeHook()
    if M.charge.installed or not HW.isServer() then return M.charge.installed end
    local mission = g_currentMission
    if mission == nil or type(mission.addMoney) ~= "function" then return false end
    local ok = HW.hooks.wrap(mission, "addMoney", "charge", function(orig, self, amount, farmId, moneyType, ...)
        local a = amount
        if not M.locked and type(amount) == "number" and amount < 0 and type(farmId) == "number" and farmId > 0
            and type(moneyType) == "table" then
            for _, f in ipairs(M.charge.filters[moneyType.statistic] or {}) do
                if HW.modules[f.modul] == nil or HW.isModuleOn(f.modul) then
                    local okF, res = pcall(f.fn, farmId, a, moneyType)
                    if okF and type(res) == "number" and res <= 0 then
                        a = res
                    elseif not okF then
                        HW.warnOnce("charge:" .. f.modul .. ":" .. tostring(moneyType.statistic), "Belastungs-Filter von " .. f.modul .. " wirft: " .. tostring(res))
                    end
                end
            end
            if a == 0 then return end        -- ganz erlassen: nichts ans Spiel geben
        end
        return orig(self, a, farmId, moneyType, ...)
    end, { label = "g_currentMission.addMoney", lean = true })
    M.charge.installed = ok == true
    return M.charge.installed
end

-- S: die EINE Sammelmeldung je Hof ausgeben und die Monatszaehler leeren (HWMonth ruft das am Ende des Monatslaufs).
-- Argumente: Summe, Posten, die wichtigste Zeile { {key, args, rot} }, weitere Zeilen, weitere neue Hinweise
M.SAMMEL_ZEILEN = 1     -- der Bildschirm hat nur eine Zeile: die wichtigste, der Rest als "+ n weitere"
function M.flushSammel()
    local farms, seen = {}, {}
    for _, map in ipairs({ HW.sammelListe, M.sammel, HW.noteStore.monatNeu }) do
        for farmId in pairs(map) do
            if not seen[farmId] then
                seen[farmId] = true
                farms[#farms + 1] = farmId
            end
        end
    end
    table.sort(farms)
    local done = {}
    for _, farmId in ipairs(farms) do
        local lines = HW.sammelListe[farmId] or {}
        local s = M.sammel[farmId] or { summe = 0, posten = 0 }
        local neu = HW.noteStore.monatNeu[farmId] or 0
        if HW.net ~= nil and ((s.posten > 0 and s.summe ~= 0) or #lines > 0 or neu > 0) then
            local zeigen = {}
            for _, rot in ipairs({ true, false }) do
                for _, n in ipairs(lines) do
                    if n.rot == rot and #zeigen < M.SAMMEL_ZEILEN then zeigen[#zeigen + 1] = n end
                end
            end
            for _, n in ipairs(lines) do HW.net.sendNotice(farmId, "info", n.key, n.args) end
            HW.net.sendNotice(farmId, "sammel", "hw_core_sammelzeile", { s.summe, s.posten, zeigen, #lines - #zeigen, neu })
            done[#done + 1] = { farmId = farmId, summe = s.summe, posten = s.posten, zeilen = #lines }
        end
    end
    M.sammel = {}
    HW.sammelListe = {}
    HW.noteStore.monatNeu = {}
    return done
end

-- S: Summen "durch Hofwirtschaft" fuer ein Jahr -> kosten (positiv), einnahmen, je Art
function M.total(farmId, jahr)
    local kosten, einnahmen = 0, 0
    local arten = {}
    for art, v in pairs((M.jahr[farmId] or {})[jahr] or {}) do
        -- Reste des Probe-Moduls aus Testversionen zaehlen in der fertigen Version nicht (ab-14)
        if M.kinds[art] ~= nil or string.sub(art, 1, 6) ~= "probe_" then
            arten[art] = v
            if v < 0 then kosten = kosten - v else einnahmen = einnahmen + v end
        end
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
                return HW.monthShift(orig(self, text, HW.modName))
            end
        end
        return orig(self, text, modEnv)
    end, { label = "I18N.getText", lean = true })
end

-- RT-Steuer: eigene Statistiken einordnen, damit kein "Uncategorised" im Log steht.
-- Besitzer "guard": die Einordnung gilt auch, wenn HW ruht (alte Zeilen bleiben in RTs Steuerliste).
-- hwProbeGutschrift: Restzeilen der Testversionen 0.4.x in alten Steuerlisten
M.NEUTRAL_FREMD = { bankLoanPrincipal = true, hwProbeGutschrift = true }

function M.installTaxHook()
    local tax = HW.access.env(HW.access.RT, "RTTaxSystem")
    if type(tax) ~= "table" then return false end
    return HW.hooks.wrap(tax, "categoriseLineItem", "guard", function(orig, self, lineItem, taxStatement)
        local def = lineItem ~= nil and M.ownStats[lineItem.statistic] or nil
        -- fremde Statistiken, die steuerlich nichts sind (Tilgung = Umbuchung): RedTape kennt sie nicht und
        -- schreibt sonst je Zeile "Uncategorised tax line item" ins Log (Lauf 0.3.91). Gerechnet wird dort ohnehin nichts.
        if def == nil and lineItem ~= nil and M.NEUTRAL_FREMD[lineItem.statistic] then return end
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
