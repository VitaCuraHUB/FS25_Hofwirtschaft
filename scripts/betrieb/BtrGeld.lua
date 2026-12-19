-- FS25_Hofwirtschaft - Betrieb (btr): Filter auf Belastungen ueber den Kern-Dienst HW.money.onCharge.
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

-- S: Filter beim Kern anmelden (Dienst HW.money.onCharge, Vertrag v3). Der Kern haelt den einen Haken auf
-- g_currentMission:addMoney, prueft Server, Sperrflag und Betrag und reicht nur Belastungen dieser Statistik herein.
function B.install()
    if not HW.isServer() then return false end
    local function filter(farmId, betrag, moneyType)
        return B.filter(betrag, farmId, moneyType)
    end
    local ok1 = HW.money.onCharge("btr", "wagePayment", filter)
    local ok2 = HW.money.onCharge("btr", "statisticFieldLease", filter)
    B.installed = ok1 and ok2 and HW.money.installChargeHook() == true
    if not B.installed then
        HW.warnOnce("btr:addMoney", "btr: Belastungs-Filter nicht gesetzt - Helferlohn-Faktor und Pacht-Vorauszahlung ruhen")
    end
    return B.installed
end
