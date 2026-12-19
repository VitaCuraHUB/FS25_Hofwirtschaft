-- FS25_Hofwirtschaft - Betrieb (btr): V3 Feldpacht (Ergaenzung zur fertigen Mod FS25_FieldLeasing 1.0.0.1)
-- FieldLeasing kann selbst: Farmland pachten/kuendigen (Kartenmenue), monatliche Pacht = Kaufpreis x Faktor/100/12,
-- Mindestlaufzeit (Vorgabe 12 Monate, einstellbar). btr ergaenzt:
--   * Pachtland zaehlt bei der Bank NICHT als Sicherheit (HW.collateral, Server und Client gleich)
--   * Pacht ist steuerlich Betriebsausgabe (eigene Statistik-Einordnung bei RedTape ueber HW.money)
--   * Mindestlaufzeit mindestens 12 Monate (hebt FieldLeasings Wert beim Start an, falls niedriger)
--   * V5 Skonto: Jahresvorauszahlung der Pacht statt monatlicher Zahlung (Filter in BtrGeld)

HWBtr = HWBtr or {}
HWBtr.Pacht = {}
local P = HWBtr.Pacht

local function s(baustein, name) return HW.settings.get(baustein, name) end

function P.aktiv()
    return HW.settings.isOn("V3") and BtrGame.flNutzbar()
end

-- ------------------------------------------------------------------ Bank: Pachtland ist keine Sicherheit (SC)

-- Summe der Kaufpreise des gepachteten Farmlands eines Hofs
function P.pachtPreise(farmId)
    local sum = 0
    for _, v in ipairs(BtrGame.pachtVertraege(farmId)) do
        sum = sum + BtrGame.farmlandPreis(v.farmlandId, v.price)
    end
    return sum
end

-- Anpasser fuer HW.collateral: BankCredit zaehlt Farmland, das dem Hof gehoert, mit seinem Preis x LIQUIDITY.farmland.
-- Gepachtetes Land gehoert dem Hof (FieldLeasing setzt die Eigentuemerschaft), wird hier wieder abgezogen.
function P.sicherheit(farmId, wert)
    if not P.aktiv() or HW.intro("V3") then return wert end
    local liq = BtrGame.liquiditaetFarmland()
    if liq == nil then return wert end
    local neu = BtrCalc.sicherheitenOhnePacht(wert, P.pachtPreise(farmId), liq)
    return neu
end

-- ------------------------------------------------------------------ Mindestlaufzeit (S)

function P.mindestdauer()
    if not P.aktiv() then return false end
    local ziel = s("V3", "pachtMinMonate") or 12
    local aktuell = BtrGame.flMindestdauer()
    if aktuell ~= nil and aktuell < ziel then
        local ok = BtrGame.flSetzeMindestdauer(ziel)
        HW.log("btr", string.format("FieldLeasing-Mindestlaufzeit von %s auf %d Monate angehoben: %s", tostring(aktuell), ziel, tostring(ok)))
        return ok
    end
    return false
end

-- ------------------------------------------------------------------ Pacht-Belastung unterwegs (S, BtrGeld)

-- Monatliche Pacht eines Vertrags nach der Formel von FieldLeasing (price x Faktor/100/12)
local function vertragMonat(v)
    local prozent = BtrGame.flProzent()
    if prozent == nil then return 0 end
    return BtrCalc.pachtMonat(v.price, prozent)
end

-- vorausbezahlter Monatsbetrag der noch bestehenden, gedeckten Vertraege
function P.gedecktMonat(farmId)
    local f = HWBtr.Z.farms[farmId]
    if f == nil then return 0 end
    local sum = 0
    for _, v in ipairs(BtrGame.pachtVertraege(farmId)) do
        if f.pachtGedeckt[v.farmlandId] then sum = sum + vertragMonat(v) end
    end
    return sum
end

-- Belastung von FieldLeasing (amount < 0): im vorausbezahlten Zeitraum entfaellt der gedeckte Teil.
function P.onPacht(farmId, amount)
    local f = HWBtr.Z.farm(farmId)
    local m = HW.month()
    -- Merker fuer den Januar-Lauf: hat FieldLeasing in diesem Monat schon belastet? (G3: Reihenfolge ungemessen)
    if f.beob == nil or f.beob.monat ~= m then f.beob = { monat = m, betrag = 0 } end
    f.beob.betrag = f.beob.betrag - amount
    -- eine bezahlte Vorauszahlung gilt auch, wenn V3/V5 inzwischen ausgeschaltet wurden (nur FieldLeasing muss da sein)
    if not BtrGame.flNutzbar() or f.pachtStart < 0 or m < f.pachtStart or m > f.pachtEnde then return amount end
    if f.erlass == nil or f.erlass.monat ~= m then f.erlass = { monat = m, betrag = 0 } end
    local rest, erlass = BtrCalc.pachtErlass(P.gedecktMonat(farmId), f.erlass.betrag, -amount)
    f.erlass.betrag = f.erlass.betrag + erlass
    return -rest
end

-- ------------------------------------------------------------------ Monatslauf (S)

function P.monatslauf(farmId, monat)
    if not P.aktiv() or not HW.settings.isOn("V5") then return end
    local f = HWBtr.Z.farm(farmId)
    if HW.monthOfYear(monat) ~= 1 then return end
    -- altes Jahr abschliessen
    f.pachtGedeckt = {}
    f.pachtStart, f.pachtEnde = -1, -1
    if HWBtr.Vers == nil or HW.plan.get(farmId, "btr_zahlweise") ~= "jaehrlich" then return end
    local liste = BtrGame.pachtVertraege(farmId)
    if #liste == 0 then return end
    local summe = 0
    local gedeckt = {}
    for _, v in ipairs(liste) do
        summe = summe + vertragMonat(v)
        gedeckt[v.farmlandId] = true
    end
    -- hat FieldLeasing den Januar schon belastet, deckt die Vorauszahlung nur noch 11 Monate
    local schonBelastet = f.beob ~= nil and f.beob.monat == monat and f.beob.betrag > 0
    local start = schonBelastet and (monat + 1) or monat
    local monate = schonBelastet and 11 or 12
    local netto, ersparnis, brutto = BtrCalc.pachtJahrVorab(summe * monate / 12, s("V5", "skontoProzent") or 0)
    local gebucht = HW.money.book(farmId, -netto, "btr_pacht_vorab")
    if gebucht == 0 then
        HW.log("btr", string.format("Hof %d: Pacht-Vorauszahlung konnte nicht gebucht werden - es bleibt bei monatlicher Zahlung", farmId))
        return
    end
    f.pachtGedeckt = gedeckt
    f.pachtStart, f.pachtEnde = start, monat + 11
    f.pachtVorab = -gebucht
    HWBtr.merkeErsparnis(farmId, ersparnis)
    HW.log("btr", string.format("Hof %d: Pacht fuer %d Monate im Voraus bezahlt: %s Euro (Skonto %s Euro)", farmId, monate,
        BtrCalc.eur(netto), BtrCalc.eur(ersparnis)))
end

-- ------------------------------------------------------------------ Anzeige, Faelligkeiten

function P.anzeige(farmId)
    local liste = BtrGame.pachtVertraege(farmId)
    local monat = 0
    for _, v in ipairs(liste) do monat = monat + vertragMonat(v) end
    local f = HWBtr.Z.farms[farmId]
    local vorab = f ~= nil and f.pachtStart >= 0 and HW.month() >= f.pachtStart and HW.month() <= f.pachtEnde
    return { anzahl = #liste, monat = BtrCalc.rund(monat), vorab = vorab == true, bis = f and f.pachtEnde or -1,
        sicherheitAbzug = BtrCalc.rund(P.pachtPreise(farmId) * (BtrGame.liquiditaetFarmland() or 0)) }
end

function P.faellig(farmId)
    local rows = {}
    if not P.aktiv() then return rows end
    local a = P.anzeige(farmId)
    if a.anzahl > 0 and not a.vorab then
        rows[#rows + 1] = { monat = HW.month() + 1, text = "hw_btr_due_pacht", betrag = -a.monat }
    end
    return rows
end
