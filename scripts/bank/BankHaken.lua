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
--   LoanService.canDisburse             neue Kredite nur bei unserer Bank; Freigabe unserer Auszahlung; B7 Sperre
--   LoanService.drawRevolving           alte Kreditlinien: nur noch zurueckzahlen
--   BankFrame.onClickNewLoan            Hinweis auf unsere Seite statt BankCredits Assistent (nicht Teil des Selbsttests)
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

-- Freigabe B.hkFreigabe = { farmId, betrag, monate, zins, risiko }: gesetzt nur, waehrend der Server seinen eigenen
-- Hofkredit auszahlt (BankHofkredit.lua). Dann gilt unsere Pruefung samt Zins; BankCredit prueft nur noch seine Kasse.
local function hakenZusage(orig, self, farmId, requestedAmount, loanType, durationMonths, ...)
    local t = B.hkFreigabe
    if HW.isServer() and t ~= nil and t.farmId == farmId and t.betrag == requestedAmount and t.monate == durationMonths and loanType == 1 then
        if self.bankService:getAvailableCapacity() < requestedAmount
            -- DARLEHEN 1.2.0: beim Aufstocken faellt die abgeloeste Restschuld gleich wieder weg
            or self.bankService:getFarmExposure(farmId, self.repository) + requestedAmount - (t.abloesen or 0)
                > self.bankService:getConcentrationLimit() then
            return { ok = false, reason = "concentration_exceeded", hw = "bank_voll" }
        end
        return { ok = true, evaluation = { effectiveAmount = requestedAmount, effectiveRate = t.zins,
            risk = { level = t.risiko, amountCapRatio = 1 }, dscr = 0, ltv = 0 } }
    end
    local res = orig(self, farmId, requestedAmount, loanType, durationMonths, ...)
    if type(res) ~= "table" or res.ok ~= true then return res end
    -- neue Kredite gibt es nur noch auf unserer Seite "Hofkredite"
    if B.an("B9") then return abgelehnt(res, "neu_gesperrt") end
    local s = B.sicht(farmId)
    if s == nil then return res end
    -- offener Rueckstand, Mahnung, Kreditsperre: kein neuer Hofkredit
    if B.an("B7") and s.sperre then return abgelehnt(res, "sperre") end
    return res
end

-- Ziehen aus einer Kreditlinie laeuft bei BankCredit OHNE canDisburse (Recherche 20.12.2026). Mit unserem Hofkredit
-- werden alte Linien nur noch zurueckgezahlt; sonst gilt wenigstens die Sperre bei offenen Zahlungen.
local function hakenZiehen(orig, self, loan, amount, ...)
    if HW.isServer() and type(loan) == "table" then
        if B.an("B9") then
            HW.log(B.ID, string.format("Hof %s: Ziehen aus der Kreditlinie abgelehnt (nur noch Rueckzahlung)", tostring(loan.farmId)))
            HW.notify(loan.farmId, "hinweis", "hw_bankv_hk_linie_gesperrt")
            return
        end
        local s = B.sicht(loan.farmId)
        if B.an("B7") and s ~= nil and s.sperre then
            HW.log(B.ID, string.format("Hof %s: Ziehen aus der Kreditlinie abgelehnt (Zahlungen offen)", tostring(loan.farmId)))
            HW.notify(loan.farmId, "hinweis", "hw_bank_bon_g_sperre")
            return
        end
    end
    return orig(self, loan, amount, ...)
end

-- ------------------------------------------------------------------ Sicherheiten

-- SC. BankCredit zaehlt Bargeld nur, wenn es positiv ist (CreditService.lua:94-105):
--   - ein negativer Kontostand wird hier von den Sicherheiten abgezogen (B3),
--   - Festgeld zaehlt als Sicherheit (B4),
--   - die Restschuld der Fahrzeugfinanzierungen zaehlt ab.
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
    return math.max(0, wert)
end

-- ------------------------------------------------------------------ Umsatz und laufende Kosten (nur beobachten, nur Server)

-- laufende Betriebsausgaben (Statistik der Buchung). NICHT dabei: Kauf von Fahrzeugen, Gebaeuden, Land und Tieren,
-- Kredite, Zinsen, Steuern, Ueberweisungen. Zugekaufte Ballen und Paletten sind Handelsware (eigene Reihe).
B.KOSTEN = { wagePayment = true, purchaseFuel = true, vehicleRunningCost = true, vehicleLeasingCost = true,
    purchaseSeeds = true, purchaseFertilizer = true, purchaseSaplings = true, purchaseWater = true,
    purchaseConsumable = true, animalUpkeep = true, propertyMaintenance = true, productionCosts = true }
local WARE = { purchasePallets = true, purchaseBales = true }

-- Fuellungen, die ein Hof selbst verbraucht: ihr Kauf ist kein Handel
local BETRIEBSMITTEL = { SEEDS = true, FERTILIZER = true, LIQUIDFERTILIZER = true, LIME = true, HERBICIDE = true,
    SILAGE_ADDITIVE = true, WATER = true, DIESEL = true, DEF = true, MINERAL_FEED = true, PIGFOOD = true, ROADSALT = true,
    POPLAR = true, TREESAPLINGS = true }

-- Handelsware = die Palette ist mit etwas gefuellt, das man verkaufen kann
function B.istHandelsware(vehicle)
    local ware = false
    pcall(function()
        for _, unit in pairs(vehicle.spec_fillUnit.fillUnits) do
            local name = g_fillTypeManager:getFillTypeNameByIndex(unit.fillType)
            if type(name) == "string" and name ~= "UNKNOWN" and (unit.fillLevel or 0) > 0 and not BETRIEBSMITTEL[name] then ware = true end
        end
    end)
    return ware
end

-- Bucht das Spiel diesen Kauf unter einer Art, die hakenKonto schon mitschreibt (Ballen, Duenger, Saatgut, Setzlinge)?
function B.kaufSchonGebucht(finanzart)
    local stat = HW.vehicles.finanzStatistik(finanzart)
    return stat ~= nil and (B.KOSTEN[stat] == true or WARE[stat] == true)
end

-- S: im Laden gekaufte Paletten und BigBags ohne eigene Finanzart: der Anteil der Handelsware wird vom Umsatz abgezogen,
-- der Rest (Futter, leere Paletten) zaehlt als laufende Kosten. Gebucht sind sie als sonstiger Kauf oder Fahrzeugkauf,
-- deshalb zaehlt sie hakenKonto nicht.
local function zukauf(farmId, preis, liste, finanzart)
    if B.kaufSchonGebucht(finanzart) then return end
    if type(liste) ~= "table" or #liste == 0 or (tonumber(preis) or 0) <= 0 then return end
    local n = 0
    for _, v in ipairs(liste) do
        if B.istHandelsware(v) then n = n + 1 end
    end
    local ware = math.floor(preis * n / #liste + 0.5)
    if ware > 0 then B.akte.ware(farmId, ware) end
    if preis - ware >= 1 then B.akte.kosten(farmId, math.floor(preis - ware + 0.5)) end
end

-- Protokollzeile zum Auswerten: Auftragsgeld und groessere sonstige Buchungen (aendert nichts)
local MESSEN = { missionIncome = true, other = true }
local function messZeile(farm, amount, moneyType)
    local stat = type(moneyType) == "table" and moneyType.statistic or nil
    if not MESSEN[stat] or math.abs(amount) < 500 or not HW.vehicles.isRealFarm(farm.farmId) then return end
    HW.log(B.ID, string.format("Buchung Hof %d: %s %+.0f", farm.farmId, stat, amount))
end

-- S: jede Kontobewegung eines Hofs (Farm.changeBalance laeuft nur auf dem Server)
local function hakenKonto(orig, farm, amount, moneyType, ...)
    if HW.isServer() and type(amount) == "number" and type(farm) == "table" then pcall(messZeile, farm, amount, moneyType) end
    if HW.isServer() and type(amount) == "number" and amount < 0 and type(moneyType) == "table" and type(farm) == "table" then
        local stat = moneyType.statistic
        if B.KOSTEN[stat] then
            pcall(B.akte.kosten, farm.farmId, -amount)
        elseif WARE[stat] then
            pcall(B.akte.ware, farm.farmId, -amount)
        end
    end
    return orig(farm, amount, moneyType, ...)
end

-- S: Lohn, der als Fahrzeug geliefert wurde (Aufruf aus dem Auftragsbuch, ohne Geldbuchung): zaehlt fuer die Bank und
-- fuer das Startpaket-Ziel wie Geld aus Auftraegen. Liefert true, wenn er vermerkt ist.
function B.sachEinnahme(farmId, betrag)
    betrag = math.floor((tonumber(betrag) or 0) + 0.5)
    if not HW.isServer() or type(farmId) ~= "number" or betrag <= 0 or B.farms[farmId] == nil then return false end
    if HW.modules[B.ID] ~= nil and not HW.isModuleOn(B.ID) then return false end
    if not B.akte.sachEinnahme(farmId, betrag) then return false end
    if B.darlehen ~= nil and not B.darlehen.insolvent(B.farms[farmId]) then
        pcall(B.darlehen.einnahme, farmId, betrag, "missionIncome")
    end
    HW.log(B.ID, string.format("Hof %d: Lohn als Fahrzeug im Wert von %d fuer die Bank vermerkt", farmId, betrag))
    return true
end

--- S: Maschine als Geschenk (Fund aus dem Auftragsbuch): sie zaehlt nicht als Maschine eines Startpaket-Ziels.
--- Liefert true, wenn sie vermerkt ist (nur bei Hoefen mit Startpaket-Zeit noetig).
function B.geschenk(farmId, uniqueId)
    local st = HW.isServer() and type(farmId) == "number" and B.farms[farmId] or nil
    if st == nil or st.gruend == nil or uniqueId == nil then return false end
    st.gruend.geschenk = st.gruend.geschenk or {}
    st.gruend.geschenk[tostring(uniqueId)] = true
    return true
end

-- ------------------------------------------------------------------ Einbau

local HAKEN_FN = {
    ["BankService.getConcentrationLimit"] = hakenHofGrenze,
    ["CreditService.getBorrowerLimit"] = hakenRahmen,
    ["CreditService.evaluateLoan"] = hakenZins,
    ["LoanService.canDisburse"] = hakenZusage,
    ["LoanService.drawRevolving"] = hakenZiehen,
}

-- C, mehrfach aufrufbar: BankCredits eigene Menueseite "Bank" ausblenden. Sie zeigt einen Kreditrahmen, der bei uns nicht gilt; Darlehen,
-- Sondertilgung und alte Kreditlinien stehen auf unserer Seite. Die Mod selbst bleibt unveraendert. Baustein B9 aus: Seite wie gewohnt.
-- Das Spielmenue fragt den Eintrag in pageEnablingPredicates bei jedem Oeffnen. Hier NIE menu:updatePages() aufrufen: bei geschlossenem
-- Menue oeffnet das die erste Seite (Karte) ohne Menue darum herum, und der Spieler kommt nicht mehr heraus (27.12.2026, Beitritt zum Server).
function B.alteSeite()
    local bc = HW.access.env(HW.access.BC, "BankCredit")
    local frame = type(bc) == "table" and bc.frame or nil
    local menu = g_inGameMenu
    if frame == nil or menu == nil then return false end
    if B.alteSeiteFertig == frame then return true end
    local fragen = menu.pageEnablingPredicates
    if type(fragen) ~= "table" or type(fragen[frame]) ~= "function" then
        HW.warnOnce("altebankseite", "Bank: Menueseite von BankCredit nicht gefunden, sie bleibt sichtbar")
        return false
    end
    local orig = fragen[frame]
    fragen[frame] = function(...)
        local ok, an = pcall(B.an, "B9")
        if ok and an then return false end
        return orig(...)
    end
    B.alteSeiteFertig = frame
    HW.log(B.ID, "Menueseite von BankCredit ausgeblendet")
    return true
end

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
    -- BankCredits Knopf "Neuer Kredit": Hinweis auf unsere Seite (nur Spieler-PC; der Server lehnt ohnehin ab)
    local seite = HW.access.env(HW.access.BC, "BankFrame")
    if type(seite) == "table" and type(seite.onClickNewLoan) == "function" then
        HW.hooks.wrap(seite, "onClickNewLoan", B.ID, function(orig, self, ...)
            if B.an("B9") then
                HW.net.receiveNotice(HW.net.ownFarmId(), "fenster", "hw_bankv_hk_bc_hinweis", "")
                return
            end
            return orig(self, ...)
        end, { label = "BankFrame.onClickNewLoan" })
    end
    HW.collateral.addAdjuster(B.ID, sicherheiten)
    -- laufende Kosten und zugekaufte Ware mitschreiben. UNGETESTET im Spiel.
    if HW.isServer() then
        if type(Farm) == "table" and type(Farm.changeBalance) == "function" then
            HW.hooks.wrap(Farm, "changeBalance", B.ID, hakenKonto, { label = "Farm.changeBalance" })
        end
        if not B.zukaufGemeldet and HW.vehicles ~= nil then B.zukaufGemeldet = HW.vehicles.onZukauf(zukauf) end
    end
    -- Ueberweisungen an andere Hoefe, solange ein Gruenderziel laeuft. UNGETESTET im Spiel.
    if type(TransferMoneyEvent) == "table" and type(TransferMoneyEvent.run) == "function" then
        HW.hooks.wrap(TransferMoneyEvent, "run", B.ID, function(orig, self, connection, ...)
            if HW.isServer() and B.darlehen ~= nil and not B.darlehen.darfUeberweisen(connection, self.amount) then return end
            return orig(self, connection, ...)
        end, { label = "TransferMoneyEvent.run" })
    end
    -- Startpakete: Vertraege und Lohnfabrik-Geld des Auftragsbuchs (nur beobachten). UNGETESTET im Spiel.
    if B.darlehen ~= nil and B.darlehen.hakenAuftragsbuch ~= nil then B.darlehen.hakenAuftragsbuch() end
    -- Wolle und Gemuese aus Gewaechshaeusern laufen im Spiel unter "Produkte": je Verkauf mitschreiben, damit sie beim
    -- Fabrikziel nicht zaehlen (sonst waere die Muellerin mit drei Folienhaeusern fertig, ohne je eine Fabrik zu betreiben)
    local KEINE_FABRIKWARE = { WOOL = true, TOMATO = true, LETTUCE = true, STRAWBERRY = true, SPRING_ONION = true, NAPACABBAGE = true,
        CHILLI = true, GARLIC = true, ENOKI = true, OYSTER = true }
    if type(SellingStation) == "table" and type(SellingStation.sellFillType) == "function" then
        HW.hooks.wrap(SellingStation, "sellFillType", B.ID, function(orig, self, farmId, fillDelta, fillType, ...)
            local erloes = orig(self, farmId, fillDelta, fillType, ...)
            if HW.isServer() and B.darlehen ~= nil then
                pcall(B.darlehen.mutErnte, farmId, fillDelta, fillType)
                pcall(function()
                    if not KEINE_FABRIKWARE[g_fillTypeManager:getFillTypeNameByIndex(fillType) or ""] then return end
                    local geld = tonumber(erloes) or fillDelta * self:getEffectiveFillTypePrice(fillType)
                    B.darlehen.wolle(farmId, math.floor(geld + 0.5))
                end)
            end
            return erloes
        end, { label = "SellingStation.sellFillType" })
    end
    -- Tierverkaeufe mitzaehlen: Haken an BankCredits Einkommenszaehlung (nur beobachten, nichts veraendern)
    local tracker = HW.access.env(HW.access.BC, "IncomeTracker")
    if type(tracker) == "table" and type(tracker.onMoneyChange) == "function" then
        HW.hooks.wrap(tracker, "onMoneyChange", B.ID, function(orig, self, amount, farmId, moneyType, ...)
            if HW.isServer() and type(moneyType) == "table" and B.darlehen ~= nil then
                pcall(B.darlehen.einnahme, farmId, amount, moneyType.statistic)      -- Gruenderziel: Auftraege und Produkte
            end
            if HW.isServer() and type(moneyType) == "table" then
                if moneyType.statistic == "soldAnimals" then
                    pcall(B.akte.tierverkauf, farmId, amount)
                elseif moneyType.statistic == "grantReceived" then
                    pcall(B.akte.zuschuss, farmId, amount)
                elseif moneyType.statistic == "missionIncome" then
                    pcall(B.akte.auftrag, farmId, amount)
                end
            end
            return orig(self, amount, farmId, moneyType, ...)
        end, { label = "IncomeTracker.onMoneyChange" })
        B.tierHaken = true      -- Tierverkaeufe werden gezaehlt: kein Abzug der Kaeufe im Kaufmonat noetig
    end
    return gesetzt
end
