-- FS25_Hofwirtschaft - Bank: Haken in BankCredit 1.1.0.1. Nur ueber HW.hooks.wrap, nie zurueckgebaut.
-- Alle Haken sitzen auf Server UND Client und rechnen nur mit Werten, die auf beiden Seiten gleich sind:
--   Einstellungen (HW.settings.get, kommen als Zustand "core"), die Sicht des Hofs (B.sicht, kommt als
--   Zustand "bank") und BankCredits eigener, von BankCredit selbst abgeglichener Bestand.
-- Grund: Der Kreditassistent rechnet Rahmen, Zins und Zusage auf dem Client (TakeLoanWizard.lua:212, 375),
-- der Server rechnet beim Auszahlen neu und lehnt bei Abweichung stumm ab (LoanRequestEvent.lua:74).
--
-- Haken:
--   BankService.getConcentrationLimit   B1  Obergrenze je Hof (BankService.lua:125-127)
--   CreditService.getBorrowerLimit      B6  Kreditrahmen nach Zahlungshistorie (CreditService.lua:224-229)
--   CreditService.evaluateLoan          B6  Zins nach Zahlungshistorie (CreditService.lua:259-276)
--   LoanService.canDisburse             B7  Kreditsperre, B9 Haushaltspruefung (LoanService.lua:85-133)
-- Sicherheiten (CreditService.getLiquidatedAssets) gehoeren dem Kern: HW.collateral.addAdjuster.

local B = HWBank
local R = HWBankRegeln

B.HAKEN = {
    { "BankService", "getConcentrationLimit" },
    { "CreditService", "getBorrowerLimit" },
    { "CreditService", "evaluateLoan" },
    { "LoanService", "canDisburse" },
    { "LoanService", "drawRevolving" },
}

-- B6 wirkt auf Rahmen und Zins erst nach der Einfuehrungsphase
function B.b6Wirkt()
    return B.an("B6")
end

-- ------------------------------------------------------------------ die vier Haken

local function hakenHofGrenze(orig, self, ...)
    if not B.an("B1") then return orig(self, ...) end
    local kapazitaet = self:getTotalCapacity()
    if type(kapazitaet) ~= "number" then return orig(self, ...) end
    return R.hofGrenze(kapazitaet, B.cfg("B1", "hofAnteil"), B.cfg("B1", "hofMax"))
end

-- Der Rahmenfaktor nach Punkten ist entfallen (ab 0.3.99): Ueber einen neuen Hofkredit entscheidet die Auslastung
-- des Hofs (hakenZusage). Der Haken bleibt als Durchreiche, damit hwTest und alte Staende nichts vermissen.
local function hakenRahmen(orig, self, farmId, ...)
    return orig(self, farmId, ...)
end

-- Zins des Hofkredits nach der Einstufung der Bank (Note 0..4)
local function hakenZins(orig, self, farmId, ...)
    local ev = orig(self, farmId, ...)
    if type(ev) ~= "table" or type(ev.effectiveRate) ~= "number" or not B.an("B6") then return ev end
    local s = B.sicht(farmId)
    if s == nil then return ev end
    local delta = HWBankBonitaet.P.hkZins[(tonumber(s.stufe) or 2) + 1] or 0
    if delta ~= 0 then
        ev.effectiveRate = math.max(B.ZINS_MIN, ev.effectiveRate + delta)
        ev.hwZinsDelta = delta
    end
    return ev
end

-- Ablehnung in BankCredits eigener Form. "risk_refused" zeigt im Assistenten den allgemeinen Text
-- "abgelehnt" (TakeLoanWizard.lua:463-464) - ohne Zahl. Das Feld hw nennt den Grund nur fuer eigene Aktionen.
local function abgelehnt(res, grund)
    return { ok = false, reason = "risk_refused", evaluation = res.evaluation, hw = grund }
end

local function hakenZusage(orig, self, farmId, requestedAmount, loanType, durationMonths, ...)
    local res = orig(self, farmId, requestedAmount, loanType, durationMonths, ...)
    if type(res) ~= "table" or res.ok ~= true then return res end
    local s = B.sicht(farmId)
    if s == nil then return res end
    -- offener Rueckstand, Mahnung, Kreditsperre: kein neuer Hofkredit
    if B.an("B7") and s.sperre then return abgelehnt(res, "sperre") end
    -- Auslastung des ganzen Hofs: die zusaetzliche Rate muss in die Luft passen, die die Bank dem Hof laesst
    -- (am Monatswechsel und nach jeder Bank-Aktion vom Server gerechnet, auf beiden Seiten dieselbe Zahl)
    if B.an("B9") then
        local ev = res.evaluation or {}
        local betrag = ev.effectiveAmount or requestedAmount
        local zins = ev.effectiveRate or B.basisZins()
        -- kalkulatorisch aus dem Betrag (Norm-Laufzeit), unabhaengig von Kreditart und gewaehlter Laufzeit (Durchsicht S1)
        local rateNeu = B.akte.hkRate(betrag, zins)
        if type(rateNeu) == "number" and rateNeu > (tonumber(s.hkLuft) or 0) then return abgelehnt(res, "haushalt") end
    end
    return res
end

-- Ziehen aus einer Kreditlinie laeuft bei BankCredit OHNE canDisburse (Recherche 20.12.2026). Bei offenem Rueckstand
-- oder Mahnung gibt die Bank auch darueber kein neues Geld. Nur auf dem Server wirksam (dort wird gebucht).
local function hakenZiehen(orig, self, loan, amount, ...)
    if HW.isServer() and B.an("B7") and type(loan) == "table" then
        local s = B.sicht(loan.farmId)
        if s ~= nil and s.sperre then
            HW.log(B.ID, string.format("Hof %s: Ziehen aus der Kreditlinie abgelehnt (Zahlungen offen)", tostring(loan.farmId)))
            HW.notify(loan.farmId, "wichtig", "hw_bank_bon_eins", { key = "hw_bank_bon_g_sperre" })
            return
        end
    end
    return orig(self, loan, amount, ...)
end

-- ------------------------------------------------------------------ Sicherheiten

-- SC. BankCredit zaehlt Bargeld nur, wenn es positiv ist (CreditService.lua:94-105):
--   - ein negativer Kontostand wird hier von den Sicherheiten abgezogen (B3),
--   - Festgeld zaehlt als Sicherheit (B4),
--   - waehrend der Server einen Fahrzeugkredit prueft, sichert das Fahrzeug einen Teil seines Kredits (B9).
local function sicherheiten(farmId, wert)
    local s = B.sicht(farmId)
    if s ~= nil and (s.festgeld or 0) > 0 then
        -- auch bei abgeschaltetem B4: laufende Festgelder bleiben bis zur Faelligkeit Sicherheit
        wert = wert + s.festgeld * (B.cfg("B4", "festgeldBeleihung") or 0) / 100
    end
    if B.an("B3") then
        local geld = B.kontostand(farmId)
        if geld < 0 then wert = wert + geld end
    end
    -- ein finanziertes Fahrzeug gehoert bis zur letzten Rate der Bank: seine Restschuld zaehlt nicht als Sicherheit
    -- fuer einen Hofkredit (Durchsicht M6; auf Server und Spieler-PC gleich, aus derselben Sicht)
    if s ~= nil and (s.fzRest or 0) > 0 then wert = wert - s.fzRest end
    local antrag = B.fzAntrag
    if antrag ~= nil and antrag.farmId == farmId then
        wert = wert + antrag.betrag * (B.cfg("B9", "fzBeleihung") or 0) / 100
    end
    return math.max(0, wert)
end

-- ------------------------------------------------------------------ Einbau

local HAKEN_FN = {
    ["BankService.getConcentrationLimit"] = hakenHofGrenze,
    ["CreditService.getBorrowerLimit"] = hakenRahmen,
    ["CreditService.evaluateLoan"] = hakenZins,
    ["LoanService.canDisburse"] = hakenZusage,
    ["LoanService.drawRevolving"] = hakenZiehen,
}

-- SC, mehrfach aufrufbar (derselbe Besitzer ersetzt seinen Eintrag). Liefert die Zahl gesetzter Haken.
function B.installHooks()
    local gesetzt = 0
    for _, h in ipairs(B.HAKEN) do
        local klasse = HW.access.env(HW.access.BC, h[1])
        local label = h[1] .. "." .. h[2]
        if type(klasse) == "table" and type(klasse[h[2]]) == "function" then
            if HW.hooks.wrap(klasse, h[2], B.ID, HAKEN_FN[label], { label = label }) then gesetzt = gesetzt + 1 end
        else
            HW.warnOnce("bankhaken:" .. label, "Bank: Zielfunktion nicht erreichbar: " .. label)
        end
    end
    HW.collateral.addAdjuster(B.ID, sicherheiten)
    -- Tierverkaeufe mitzaehlen: Haken an BankCredits Einkommenszaehlung (nur beobachten, nichts veraendern)
    local tracker = HW.access.env(HW.access.BC, "IncomeTracker")
    if type(tracker) == "table" and type(tracker.onMoneyChange) == "function" then
        HW.hooks.wrap(tracker, "onMoneyChange", B.ID, function(orig, self, amount, farmId, moneyType, ...)
            if HW.isServer() and type(moneyType) == "table" and moneyType.statistic == "soldAnimals" then
                pcall(B.akte.tierverkauf, farmId, amount)
            end
            return orig(self, amount, farmId, moneyType, ...)
        end, { label = "IncomeTracker.onMoneyChange" })
    end
    return gesetzt
end
