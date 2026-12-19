-- FS25_Hofwirtschaft - Betrieb (btr): Haken auf g_currentMission:addMoney (Besitzer "btr", HW.hooks.wrap).
-- Zwei Zwecke, beide NUR auf dem Server und nie bei Buchungen von HW selbst (Sperrflag HW.money.isBooking):
--   V2  Helferlohn: Belastungen mit MoneyType.AI (Statistik wagePayment) werden mit dem Lohnfaktor multipliziert.
--   V5  Pacht:      Belastungen von FieldLeasing (Statistik statisticFieldLease) entfallen in einem
--                   vorausbezahlten Zeitraum (Skonto bei Jahresvorauszahlung).
-- Die Mod-Dateien von FieldLeasing werden nicht angefasst; sie buchen weiter selbst, der Betrag wird nur
-- unterwegs angepasst. WARNUNG: Ob der Helferlohn wirklich ueber addMoney laeuft, und ob PERIOD_CHANGED
-- von FieldLeasing vor oder nach unserem Monatslauf kommt (G3), ist ungemessen. Der Kern sollte spaeter einen
-- eigenen Dienst dafuer anbieten (KERN-WUNSCH.md).

HWBtr = HWBtr or {}
HWBtr.Geld = {}
local B = HWBtr.Geld

B.installed = false

-- Anpassung einer Belastung (amount < 0). Liefert den Betrag, der ans Spiel weitergereicht wird.
function B.filter(amount, farmId, moneyType)
    local stat = moneyType.statistic
    if stat == "wagePayment" then
        if moneyType == MoneyType.AI or MoneyType.AI == nil then
            return HWBtr.Lohn.onLohn(farmId, amount)
        end
    elseif stat == "statisticFieldLease" then
        return HWBtr.Pacht.onPacht(farmId, amount)
    end
    return amount
end

-- S: Haken setzen (einmal; derselbe Besitzer ersetzt nur seinen Eintrag)
function B.install()
    if not HW.isServer() then return false end
    local mission = g_currentMission
    if mission == nil or type(mission.addMoney) ~= "function" then
        HW.warnOnce("btr:addMoney", "btr: g_currentMission.addMoney fehlt - Helferlohn-Faktor und Pacht-Vorauszahlung ruhen")
        return false
    end
    local ok = HW.hooks.wrap(mission, "addMoney", "btr", function(orig, self, amount, farmId, moneyType, ...)
        local a = amount
        if HW.state() == "normal" and not HW.money.isBooking() and type(amount) == "number" and amount < 0
            and type(farmId) == "number" and farmId > 0 and type(moneyType) == "table" then
            a = B.filter(amount, farmId, moneyType)
            if a == 0 then return end        -- ganz erlassen: nichts ans Spiel geben
        end
        return orig(self, a, farmId, moneyType, ...)
    end, { label = "g_currentMission.addMoney" })
    B.installed = ok == true
    return B.installed
end
