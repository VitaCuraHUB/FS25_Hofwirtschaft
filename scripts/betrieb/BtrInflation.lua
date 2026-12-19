-- FS25_Hofwirtschaft - Betrieb (btr): V4 Inflation und Leitzins. Kommt als letzter Baustein.
-- Jaehrlich im Januar: neues Preisniveau (HW.setIndex) fuer die EIGENEN Betraege der Hofwirtschaft
-- (Helferlohn, Praemien, Selbstbehalte, Schaeden, Buss- und Gebuehren der anderen Module). KEIN Eingriff in
-- Verkaufspreise (Balance, E-044). Leitzins = BankCredits dynamischer Basissatz (nur gelesen). Dazu eine
-- Wirtschaftsnachricht im Januar.

HWBtr = HWBtr or {}
HWBtr.Infl = {}
local I = HWBtr.Infl

I.rng = function() return math.random() end

local function s(name) return HW.settings.get("V4", name) end

-- S: im Januar-Monatslauf, VOR Praemien und Pacht (die rechnen mit dem neuen Preisniveau)
function I.jahreslauf(monat)
    if not HW.settings.isOn("V4") then return false end
    if HW.monthOfYear(monat) ~= 1 then return false end
    local g = HWBtr.Z.global
    local jahr = HW.yearOf(monat)
    if g.inflationJahr >= jahr then return false end
    local rate = BtrCalc.inflationsrate(s("inflationProzent") or 2, s("inflationSchwankung") or 0, I.rng(), 0, s("inflationMax") or 4)
    local alt = HW.index()
    local neu = BtrCalc.neuerIndex(alt, rate)
    HW.setIndex("btr", neu)
    g.inflationJahr = jahr
    g.rate = rate
    g.leitzins = BtrGame.leitzins() or 0
    HW.log("btr", string.format("Januar: Inflation %s %%, Preisniveau %.4f -> %.4f, Leitzins %s", BtrCalc.dezimal(rate), alt, neu,
        g.leitzins > 0 and (BtrCalc.zinsText(g.leitzins) .. " %") or "unbekannt"))
    I.nachricht(jahr)
    return true
end

-- Wirtschaftsnachricht an alle Hoefe (einmal je Jahr)
function I.nachricht(jahr)
    local g = HWBtr.Z.global
    if g.nachrichtJahr >= jahr then return end
    g.nachrichtJahr = jahr
    for _, farmId in ipairs(BtrGame.farmIds()) do
        if g.leitzins > 0 then
            HW.notify(farmId, "wichtig", "hw_btr_nachricht_inflation", BtrCalc.dezimal(g.rate), BtrCalc.zinsText(g.leitzins))
        else
            HW.notify(farmId, "wichtig", "hw_btr_nachricht_inflation_ohne", BtrCalc.dezimal(g.rate))
        end
    end
end

function I.anzeige()
    local g = HWBtr.Z.global or HWBtr.Z.neuGlobal()
    local leit = BtrGame.leitzins()
    return { rate = g.rate, jahr = g.inflationJahr, index = HW.index(), leitzins = leit or g.leitzins or 0, aktiv = HW.settings.isOn("V4") }
end
