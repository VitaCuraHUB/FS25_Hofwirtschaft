-- FS25_Hofwirtschaft - Betrieb (btr): V2 Lohnkosten fuer Helfer.
-- Das Spiel bucht den Helferlohn selbst (MoneyType.AI, Statistik wagePayment, bei RedTape Betriebsausgabe).
-- btr multipliziert diese Belastungen auf dem Weg (BtrGeld) mit Einstellung x Preisniveau und bucht einmal im
-- Monat die Nebenkosten als Prozent des Monatslohns. In der Einfuehrungsphase gilt Faktor 1 (nur Anzeige).

HWBtr = HWBtr or {}
HWBtr.Lohn = {}
local L = HWBtr.Lohn

local function s(name) return HW.settings.get("V2", name) end

-- aktueller Gesamtfaktor auf den Grundlohn
function L.faktor()
    if not HW.settings.isOn("V2") or HW.intro("V2") then return 1.0 end
    return BtrCalc.lohnFaktor(s("lohnFaktor") or 2.0, HW.index())
end

-- vom Haken gerufen: amount < 0 ist die Belastung des Spiels. Liefert den angepassten Betrag.
function L.onLohn(farmId, amount)
    local f = HWBtr.Z.farm(farmId)
    local faktor = L.faktor()
    local neu, extra = BtrCalc.lohnMitFaktor(amount, faktor)
    f.lohn.basis = f.lohn.basis - amount          -- positiv
    f.lohn.zuschlag = f.lohn.zuschlag - extra     -- positiv
    return neu
end

-- Grundlohn je Stunde Helferarbeit (nur fuer die Stundenschaetzung): wie das Spiel rechnet (AIJobFieldWork
-- 0,0005 je Millisekunde, gebucht mit EconomyManager.getCostMultiplier), sonst der eingestellte Wert.
function L.grundlohnStunde()
    local ok, faktor = pcall(function() return EconomyManager.getCostMultiplier() end)
    if ok and type(faktor) == "number" and faktor > 0 then return 0.0005 * 3600000 * faktor end
    return s("grundlohnStunde") or 1800
end

-- laufende Zahlen fuer die Anzeige
function L.anzeige(farmId)
    local f = HWBtr.Z.farms[farmId]
    local basis, zuschlag = 0, 0
    local vor = { basis = 0, zuschlag = 0, neben = 0 }
    if f ~= nil then basis, zuschlag, vor = f.lohn.basis, f.lohn.zuschlag, f.vor end
    local gesamt = basis + zuschlag
    local faktor = L.faktor()
    local grund = L.grundlohnStunde()
    return {
        lohn = BtrCalc.rund(gesamt),
        stunden = BtrCalc.stunden(basis, grund),
        satz = BtrCalc.rund(grund * faktor),
        faktor = faktor,
        vormonat = BtrCalc.rund(vor.basis + vor.zuschlag + vor.neben),
        vorNeben = BtrCalc.rund(vor.neben),
        ampel = BtrCalc.lohnAmpel(gesamt, s("lohnHinweis") or 10000),
        einfuehrung = HW.settings.isOn("V2") and HW.intro("V2"),
    }
end

-- S, im Monatslauf: Nebenkosten buchen, Monatssummen in den Vormonat schieben
function L.monatslauf(farmId, monat)
    if not HW.settings.isOn("V2") then return end
    local f = HWBtr.Z.farm(farmId)
    local gesamt = f.lohn.basis + f.lohn.zuschlag
    local neben = 0
    if not HW.intro("V2") then
        neben = BtrCalc.nebenkosten(gesamt, s("lohnNeben") or 0)
        if neben > 0 then
            HW.money.book(farmId, -neben, "btr_lohn_neben")
        end
    end
    f.vor = { basis = f.lohn.basis, zuschlag = f.lohn.zuschlag, neben = neben }
    f.lohn = { basis = 0, zuschlag = 0 }
    local grenze = s("lohnHinweis") or 10000
    if grenze > 0 and gesamt + neben >= grenze then
        HW.sammel(farmId, "hw_btr_lohn_hinweis", { geld = BtrCalc.rund(gesamt + neben) })
        HW.log("btr", string.format("Hof %d: Helferlohn im Monat %s Euro (ueber der Hinweisgrenze)", farmId, BtrCalc.eur(gesamt + neben)))
    end
end
