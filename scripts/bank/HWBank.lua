-- FS25_Hofwirtschaft - Bank (Modul 4), Kuerzel "bank".
-- Diese Datei steht fest in modDesc.xml und laedt die uebrigen Dateien aus scripts/bank/ nach.
-- Regeln: MODULE-ANLEITUNG.md (Abschnitt 7 = Alex' Vorgaben fuer Dispo und Haushaltspruefung).
--
--   BankRegeln.lua    reine Rechenlogik (Score, Haushaltspruefung, Dispo-Antrag, Mahnleiter, Zinsen, Ampel)
--   BankZustand.lua   Zustand je Hof (Server), Speichern/Laden, Abgleich zum Client
--   BankHaken.lua     Haken in BankCredit (ueber HW.hooks.wrap, auf Server UND Client gleich)
--   BankMonat.lua     Monatslauf nach BankCredits Rateneinzug (nur Server)
--   BankAktionen.lua  Aktionen vom Client (Dispo-Antrag, Festgeld, Fahrzeugkredit, Tests), Kauf/Verkauf
--   BankAnzeige.lua   Menue-Zeilen, Faelligkeiten (B12), Jahreszeilen (S10)
--
-- UNGETESTET im Spiel: alles. Offline getestet gegen Attrappen: tests/bank/.
-- Nur ASCII, gueltig fuer Luau und Lua 5.1.

HWBank = {
    ID = "bank",
    SAVE_VERSION = 2,       -- 2: Akte der neuen Bonitaet (st.bon); aeltere Staende werden beim ersten Zugriff uebernommen
    BC_INDEX_OFFSET = 10,   -- BankCredit zaehlt Perioden als Jahr*12+Periode (IncomeTracker.lua:118-121);
                            -- HW.month() ist (Jahr-1)*12+Periode+2  ->  bcIndex = monat + 10
    ZINS_MIN = 0.5,         -- kein Kreditzins unter 0,5 %, auch nicht mit bester Zahlungshistorie
    MAX_FESTGELD = 20,
    farms = {},             -- S: farmId -> Zustand (BankZustand.lua)
    client = {},            -- C: farmId -> vom Server gelieferte Sicht
}

local B = HWBank

HW.include("bank", "BankRegeln.lua")
HW.include("bank", "BankBonitaet.lua")      -- reine Rechenlogik der neuen Bonitaet (ab 0.3.99); bis dahin nur von Tests benutzt
HW.include("bank", "BankZustand.lua")
HW.include("bank", "BankHaken.lua")
HW.include("bank", "BankMonat.lua")
HW.include("bank", "BankAktionen.lua")
HW.include("bank", "BankAnzeige.lua")
HW.include("bank", "BankFinanz.lua")
HW.include("bank", "BankVerzug.lua")       -- Raten-Einzug, Rueckstand, eine Mahnleiter je Hof (ab 0.4.90)
HW.include("bank", "BankPost.lua")         -- Bankpost, Jahresgespraech, Dispo, Auskunft des Steuerberaters (ab 0.4.90)
HW.include("bank", "BankAkte.lua")         -- Akte und Einstufung je Hof (ab 0.3.99)

-- ------------------------------------------------------------------ Geld-Arten (Skript-Ladezeit)

-- Sollzins, Mahngebuehr und Erstattung laufen ueber BankCredits Statistik "bankLoanInterest":
-- RedTape fuehrt sie als Ausgabe (TaxSystem.lua:384), BankCredit zaehlt sie nicht als Einkommen.
HW.money.registerKind("bank_sollzins", { stat = "bankLoanInterest" })
HW.money.registerKind("bank_mahngebuehr", { stat = "bankLoanInterest", leitplanke = "bussgeld" })
HW.money.registerKind("bank_erstattung", { stat = "bankLoanInterest" })
-- Guthaben- und Festgeldzins: steuerpflichtige Einnahme, zaehlt bei der Bank nicht als Betriebseinkommen
HW.money.registerKind("bank_zinsertrag", { eigen = true, stat = "hwBankZinsertrag", tax = "einnahme", bonitaet = false,
    textKey = "hw_bank_fin_zinsertrag" })
-- Fahrzeugfinanzierung (BankFinanz.lua): Anzahlung = Fahrzeugkauf, Zins = Kreditzins (Betriebsausgabe bei RedTape),
-- Tilgung = reine Umbuchung (wie BankCredits bankLoanPrincipal; die Statistik gibt es nur mit BankCredit)
HW.money.registerKind("bank_fz_anzahlung", { stat = "newVehiclesCost" })
HW.money.registerKind("bank_fz_zins", { stat = "bankLoanInterest" })
HW.money.registerKind("bank_fz_tilgung", { stat = "bankLoanPrincipal" })
-- Vertragsgebuehr einer Finanzierung (ab 0.3.99): Kreditkosten wie der Zins
HW.money.registerKind("bank_fz_gebuehr", { stat = "bankLoanInterest" })
-- Festgeld anlegen/auszahlen: reine Umbuchung
HW.money.registerKind("bank_festgeld", { eigen = true, stat = "hwBankFestgeld", tax = "neutral", bonitaet = false,
    textKey = "hw_bank_fin_festgeld" })

-- ------------------------------------------------------------------ Anmeldung

HW.registerModule({
    id = B.ID,
    tests = HW.isTestVersion() and { "status", "einnahmen", "alter", "note", "verzug", "mahn", "jahr", "zurueck", "g10" } or { "status" },       -- Zeilen im Reiter Verwaltung (nur Admin); g10 NUR auf einer Spielstand-Kopie
    bausteine = { "B1", "B3", "B4", "B6", "B7", "B9", "B12" },
    needs = { redTape = false, bankCredit = true },
    saveVersion = B.SAVE_VERSION,
    settings = B.akte.settings({
        -- B1 Obergrenze je Hof: Anteil an der Bankkapazitaet in Prozent, harte Grenze wegen Float32
        { "B1", "hofAnteil", 100, 25, 100 },
        { "B1", "hofMax", 16000000, 0, 16000000 },
        -- B3 geduldeter Ueberzug (Alex: ca. 10.000 Euro zu 25 %) und Dispo auf Antrag
        { "B3", "ueberzugMax", 10000, 0, 100000 },
        { "B3", "ueberzugZins", 25, 0, 60 },
        { "B3", "dispoAufschlag", 7, 0, 20 },         -- Zins des bewilligten Dispos = Basiszins + Aufschlag
        { "B3", "dispoFenster", 6, 3, 12 },           -- betrachtete Monate beim Antrag
        { "B3", "dispoUmsatzMonate", 6, 1, 12 },      -- so viele davon brauchen Einnahmen
        { "B3", "dispoFaktor", 1.5, 0.5, 6 },         -- Rahmen = durchschnittliche Monatseinnahmen mal Faktor
        { "B3", "dispoMax", 250000, 10000, 2000000 },
        { "B3", "dispoMin", 10000, 0, 1000000 },          -- kleinster Rahmen eines bewilligten Dispos
        { "B3", "dispoRuheMonate", 6, 0, 36, "server" },  -- so lange nach einer Kuendigung kein Dispo
        { "B3", "dispoKuerzFrist", 2, 0, 12 },            -- Monate zwischen Ankuendigung und Kuerzung
        { "B3", "dispoSchrumpf", 10, 0, 100 },        -- Rahmen sinkt hoechstens um so viel Prozent je Monat
        { "B3", "dispoSperrfrist", 3, 0, 24 },        -- Monate bis zum naechsten Antrag nach einer Ablehnung
        { "B3", "dispoMinScore", 40, 0, 100 },
        -- B7 Mahnleiter
        { "B7", "mahnGebuehr", 250, 0, 5000 },
        { "B7", "ruecklastGebuehr", 50, 0, 1000 },        -- je geplatzter Rate
        { "B7", "verzugAufschlag", 5, 0, 20 },            -- Zinspunkte auf Rueckstand und auf das Minus jenseits der Linie
        { "B7", "planMonate", 36, 6, 120 },               -- Restschuldplan nach Abholung oder Rueckgabe
        { "B7", "rueckgabeAnteil", 70, 0, 100 },          -- freiwillige Rueckgabe: so viel Prozent vom Verkaufswert
        { "B7", "pfandQuote", 30, 0, 100, "server" },     -- Pfaendung: Anteil der Monatseinnahmen
        { "B7", "pauseMonate", 3, 1, 12 },                -- Bankgespraech: Tilgungspause
        { "B7", "streckMonate", 24, 6, 60 },              -- Bankgespraech: laengere Laufzeit
        { "B7", "streckZins", 0.5, 0, 3 },
        { "B7", "schonungRaten", 3, 0, 24, "server" },    -- ab so vielen Raten Rueckstand laeuft die Mahnleiter auch ohne Anwesenheit (0 = nie; wartet auf Alex)
        { "B7", "verwertung", 0, 0, 1, "server" },        -- 1 = bei monatelangem Kontoverzug holt die Bank auch nicht finanzierte Fahrzeuge (wartet auf Alex, F-20)
        { "B6", "jahresMonat", 1, 1, 12 },                -- Monat des Jahresgespraechs
        { "B7", "verzugZins", 12, 0, 40 },
        { "B7", "warnAb", 80, 50, 100 },
        { "B7", "scoreStufe2", 10, 0, 50 },
        { "B7", "scoreStufe3", 25, 0, 50 },
        -- B6 Zahlungshistorie
        { "B6", "gut", 70, 51, 99 },
        { "B6", "sehrGut", 85, 52, 100 },
        { "B6", "schwach", 30, 1, 49 },
        { "B6", "rahmenGut", 15, 0, 100 },
        { "B6", "rahmenSehrGut", 30, 0, 100 },
        { "B6", "rahmenSchwach", 25, 0, 90 },
        { "B6", "zinsGut", 0.5, 0, 3 },
        { "B6", "zinsSehrGut", 1.0, 0, 3 },
        { "B6", "zinsSchwach", 1.0, 0, 5 },
        { "B6", "stufenlos", 1, 0, 1 },
        { "B6", "ratenPlusJahr", 6, 0, 12 },
        { "B6", "tilgKlein", 25000, 0, 1000000 },
        { "B6", "tilgGross", 100000, 0, 5000000 },
        { "B6", "tilgPlusKlein", 5, 0, 30 },
        { "B6", "tilgPlusGross", 10, 0, 30 },
        { "B6", "tilgMinRaten", 6, 0, 60 },
        -- B9 Haushaltspruefung und Fahrzeugkredit (die Quote wird dem Spieler nie angezeigt)
        { "B9", "quote", 40, 30, 60 },
        { "B9", "minMonate", 3, 1, 12 },
        { "B9", "fenster", 12, 3, 12 },
        { "B9", "fzBeleihung", 45, 0, 80 },           -- das Fahrzeug sichert so viel Prozent seines Kredits selbst
        { "B9", "fzMin", 5000, 0, 100000 },
        -- Fahrzeugfinanzierung im Kauffenster (BankFinanz.lua)
        { "B9", "fzAufschlag", 2, 0, 10 },            -- Zinspunkte ueber dem Bankzins
        { "B9", "fzAnzBonus", 0.5, 0, 2 },            -- Zinspunkte weniger je 10 % Anzahlung
        { "B9", "fzAnzBonusMax", 1.5, 0, 5 },         -- hoechstens so viel
        { "B9", "fzLzAufschlag", 0.25, 0, 2 },        -- Zinspunkte mehr je Jahr Laufzeit ueber zwei Jahre
        { "B9", "fzMinScore", 30, 0, 100 },           -- darunter lehnt die Bank ab
        { "B9", "fzScoreFertig", 5, 0, 25 },          -- Punkte fuer eine sauber beendete Finanzierung
        { "B9", "fzScoreVerpasst", 10, 0, 50 },       -- Abzug je nicht abbuchbarer Rate
        { "B9", "fzAnzahlMax", 8, 1, 30 },            -- hoechstens so viele Finanzierungen je Hof
        { "B9", "fzMax", 1000000, 10000, 16000000 },  -- hoechster Kreditbetrag einer Finanzierung
        { "B9", "fzSummeMax", 2500000, 0, 50000000 }, -- hoechste Summe aller Restschulden eines Hofs (0 = keine Grenze)
        { "B9", "fzNeuAnzahlung", 30, 0, 50 },        -- neuer Kunde / Einfuehrung: Mindestanzahlung in Prozent
        { "B9", "fzRatenNeu", 3500, 0, 100000 },      -- neuer Kunde / Einfuehrung: so viel Monatsrate insgesamt traut die Bank dem Hof zu (0 = keine Grenze)
        { "B9", "fzPfandRaten", 4, 0, 12 },           -- so viele Raten in Folge offen: die Bank holt das Fahrzeug (0 = nie)
        { "B9", "fzPfandVerlust", 50, 0, 90 },        -- Versteigerung: so viel Prozent unter dem Verkaufswert
        { "B9", "fzScorePfand", 20, 0, 50 },          -- Abzug in der Zahlungshistorie bei einer Versteigerung
        { "B9", "fzGebrauchtAufschlag", 1, 0, 5 },    -- Zinspunkte mehr bei einem Gebrauchtangebot
        -- Risiko ueber alle Finanzierungen zusammen (verdeckt, siehe BankFinanz.lua "Risiko der Bank")
        { "B9", "fzSicherheit", 60, 0, 100 },         -- so viel Prozent des Kaufpreises gelten der Bank als sicher verwertbar
        { "B9", "fzSicherheitMonat", 1, 0, 5 },       -- je Monat Alter so viel Prozent weniger (hoechstens die Haelfte)
        { "B9", "fzRisikoBasis", 20000, 0, 1000000 }, -- so viel Ungedecktes traut die Bank jedem Hof zu
        { "B9", "fzRisikoMonate", 4, 0, 24 },         -- dazu so viele durchschnittliche Monatseinnahmen
        { "B9", "zusageMonate", 1, 1, 6 },
        { "B9", "fzKaufAnteil", 50, 0, 100 },         -- Kaufpreis muss mindestens so viel Prozent des Kredits sein
        -- B4 Guthabenzins und Festgeld
        { "B4", "abschlag", 2.5, 0, 6 },
        { "B4", "bonus3", 0.5, 0, 5 },
        { "B4", "bonus6", 1.0, 0, 5 },
        { "B4", "bonus12", 1.5, 0, 5 },
        { "B4", "festgeldMin", 25000, 1000, 1000000 },
        { "B4", "festgeldBeleihung", 80, 0, 100 },
        -- B12 Ampel: so viel Prozent der Abfluesse sollen als Polster uebrig bleiben
        { "B12", "puffer", 33, 0, 100 },
    }),
    onRegister = function(ctx) B.onRegister(ctx) end,
    onBankReady = function(ctx) end,
    onStart = function(ctx) B.onStart(ctx) end,
    onBankMonth = function(ctx, monat) B.onBankMonth(ctx, monat) end,
    onSave = function(xmlFile, key) B.onSave(xmlFile, key) end,
    onLoad = function(xmlFile, key, version) B.onLoad(xmlFile, key, version) end,
    reconcile = function(ctx) B.reconcile(ctx) end,
    encodeState = function(farmId) return B.encodeState(farmId) end,
    applyState = function(farmId, text) B.applyState(farmId, text) end,
    onAction = function(farmId, name, args, isAdmin, connection) return B.onAction(farmId, name, args, isAdmin, connection) end,
    -- nach einem Umbau in der Werkstatt hat ein Fahrzeug eine neue Objekt-Nummer: Sicht der Hoefe mit Finanzierung
    -- nachziehen (es geht nur etwas ueber die Leitung, wenn sich der Stand geaendert hat)
    onMinute = function()
        -- Sicht der Hoefe nachziehen: Objekt-Nummern finanzierter Fahrzeuge (Umbau in der Werkstatt) und die Luft fuer
        -- Hofkredite (ein neuer Hofkredit ueber BankCredits Assistenten loest bei uns sonst nichts aus). Es geht nur
        -- etwas ueber die Leitung, wenn sich der Stand geaendert hat.
        for farmId in pairs(B.farms) do
            pcall(B.akte.auffrischen, farmId)
            HW.net.setState(B.ID, farmId)
        end
        B.finanz.minute()
        B.akte.minute()
    end,
    selfTest = function(ctx) return B.selfTest(ctx) end,
    teardown = function(ctx) B.teardown(ctx) end,
})

-- ------------------------------------------------------------------ Phasen

-- SC Phase 1: Klassen von BankCredit sind ab loadMap erreichbar (G0 Punkt 1) -> Haken setzen.
function B.onRegister(ctx)
    B.installHooks()
    HW.plan.register(B.ID, { key = "bank_festgeld", titel = "hw_bank_plan_festgeld", optionen = { "verlaengern", "auslaufen" },
        optionTexte = { verlaengern = "hw_bank_plan_verlaengern", auslaufen = "hw_bank_plan_auslaufen" }, start = "verlaengern" })
    if not B.zuhoererGesetzt then
        B.zuhoererGesetzt = true
        HW.vehicles.onBought(function(farmId, vehicle, preis) B.onGekauft(farmId, vehicle, preis) end)
        HW.vehicles.onSold(function(farmId, vehicle, erloes)
            B.onVerkauft(farmId, vehicle, erloes)
            B.finanz.verkauft(farmId, vehicle, erloes)
        end)
    end
    B.registerAnzeige()
    -- Tatsachen fuer andere Module (Kern-Dienst HW.facts / HW.dunning): Amt (A3-Nachweis), Betrieb (V1-Takt)
    B.finanz.register()
    HW.facts.register(B.ID, "mahnstufe", function(farmId) return math.min(3, B.hof(farmId).mahn.stufe or 0) end)
    HW.facts.register(B.ID, "kreditsperre", function(farmId) return B.akte.sperre(B.hof(farmId)) end)
end

-- SC Phase 3: Haken, die in Phase 1 noch fehlten, nachziehen; Zustand aller Hoefe zum Client.
function B.onStart(ctx)
    B.installHooks()
    if HW.isServer() then
        -- ein Zeitraffer, der vor einem Neustart im Spielstand stehen geblieben ist, wird zurueckgestellt (Durchsicht K14)
        pcall(function()
            local tempo = g_currentMission.missionInfo.timeScale
            if type(tempo) == "number" and HW.monthRun ~= nil and tempo >= (HW.monthRun.FF_SCALE or 6000) then
                g_currentMission:setTimeScale(1)
                HW.log(B.ID, string.format("Spieltempo stand nach dem Laden noch auf Zeitraffer (%s) - auf 1 zurueckgestellt", tostring(tempo)))
            end
        end)
        -- geloeschter Hof: sein Bank-Zustand darf nicht an der Hofnummer haengen bleiben (Durchsicht K13)
        pcall(function()
            if MessageType.FARM_DELETED ~= nil and not B.hofAbo then
                B.hofAbo = true
                g_messageCenter:subscribe(MessageType.FARM_DELETED, function(_, farmId)
                    if type(farmId) == "number" and B.farms[farmId] ~= nil then
                        B.farms[farmId] = nil
                        HW.log(B.ID, string.format("Hof %d wurde geloescht - Bank-Zustand (Vertraege, Festgeld, Akte) entfernt", farmId))
                    end
                end, B)
            end
        end)
        -- Tierkaeufe mitzaehlen: sie werden von den Einnahmen abgezogen (BankAkte.lua). UNGETESTET: Name der Statistik.
        HW.money.onCharge(B.ID, "newAnimalsCost", B.akte.tierkauf)
        for _, farmId in ipairs(B.hofIds()) do
            B.hof(farmId)
            B.sende(farmId)
        end
    end
end

-- S, hwTest bank selbst: Haken, Geld-Arten, Zugriff auf BankCredit.
function B.selfTest(ctx)
    local fehlt = {}
    for _, h in ipairs(B.HAKEN) do
        local klasse = HW.access.env(HW.access.BC, h[1])
        if not HW.hooks.isWrapped(klasse, h[2]) then fehlt[#fehlt + 1] = h[1] .. "." .. h[2] end
    end
    for _, stat in ipairs({ "bankLoanInterest", "hwBankZinsertrag", "hwBankFestgeld" }) do
        if HW.money.findType(stat) == nil then fehlt[#fehlt + 1] = "MoneyType " .. stat end
    end
    local mgr = B.manager()
    if mgr == nil then
        fehlt[#fehlt + 1] = "bankManager"
    else
        for _, name in ipairs({ "repository", "loanService", "creditService", "bankService", "rateModel", "incomeTracker" }) do
            if mgr[name] == nil then fehlt[#fehlt + 1] = "bankManager." .. name end
        end
    end
    if #fehlt > 0 then return false, "fehlt: " .. table.concat(fehlt, ", ") end
    local hoefe = 0
    for _ in pairs(B.farms) do hoefe = hoefe + 1 end
    return true, string.format("%d Haken, 3 Statistiken, %d Hoefe, Basiszins %.2f", #B.HAKEN, hoefe, B.basisZins(mgr))
end
