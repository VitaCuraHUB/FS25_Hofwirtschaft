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
--   BankFinanz.lua    Fahrzeugfinanzierung,  BankHofkredit.lua  Hofkredit
--   Fuer andere Mods (nur Server): HWBank.sachEinnahme (Lohn als Fahrzeug), HWBank.geschenk (Maschine als Geschenk)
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

HW.include("btr", "HWPreis.lua")         -- gemeinsame Rundung mit Preisniveau
HW.include("bank", "BankRegeln.lua")
HW.include("bank", "BankBonitaet.lua")      -- reine Rechenlogik der neuen Bonitaet (ab 0.3.99); bis dahin nur von Tests benutzt
HW.include("bank", "BankZustand.lua")
HW.include("bank", "BankHaken.lua")
HW.include("bank", "BankMonat.lua")
HW.include("bank", "BankAktionen.lua")
HW.include("bank", "BankAnzeige.lua")
HW.include("bank", "BankFinanz.lua")
-- Hofkredit direkt bei unserer Bank (B.hk). pcall: fehlt die Datei, laeuft der Rest der Bank trotzdem
do
    local ok, err = pcall(HW.include, "bank", "BankHofkredit.lua")
    if not ok then HW.log(B.ID, "BankHofkredit.lua nicht geladen: " .. tostring(err)) end
end
HW.include("bank", "BankVerzug.lua")       -- Raten-Einzug, Rueckstand, eine Mahnleiter je Hof (ab 0.4.90)
HW.include("bank", "BankPost.lua")         -- Bankpost, Jahresgespraech, Dispo, Auskunft des Steuerberaters (ab 0.4.90)
HW.include("bank", "BankAkte.lua")         -- Akte und Einstufung je Hof (ab 0.3.99)
HW.include("bank", "BankGruender.lua")     -- Gruenderjahr neu gegruendeter Hoefe
HW.include("bank", "BankPakete.lua")       -- die Startpakete (Daten, erzeugt von tools/pakete.py)
HW.include("bank", "BankMessung.lua")      -- Startpakete: Ziele messen
HW.include("bank", "BankDarlehen.lua")     -- Startpakete: Waehlen, Vertrag, Etappen
HW.include("bank", "BankFolgen.lua")       -- Startpakete: Folgen, Ausstieg, Ueberweisungssperre
HW.include("bank", "BankPfand.lua")        -- Startpakete: Pfand und Insolvenzverfahren
HW.include("bank", "BankMutkarten.lua")    -- Startpakete: freiwillige Mutkarte
HW.include("bank", "BankPaketAnzeige.lua") -- Startpakete: Abschnitt im Menue
HW.include("bank", "BankWunsch.lua")       -- die Wunschmaschine (ab 1.2.0)
HW.include("bank", "BankZiel.lua")         -- das Jahresziel mit der Bank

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
-- Erloes einer Versteigerung: eigene Zeile, damit er nicht als "Darlehenskapital" erscheint; keine Betriebseinnahme
HW.money.registerKind("bank_fz_erloes", { eigen = true, stat = "hwBankVersteigerung", tax = "neutral", bonitaet = false,
    textKey = "hw_bank_fin_versteigerung" })
-- Vertragsgebuehr einer Finanzierung (ab 0.3.99): Kreditkosten wie der Zins
HW.money.registerKind("bank_fz_gebuehr", { stat = "bankLoanInterest" })
-- Auszahlung eines Fahrzeugkredits (der Kauf selbst geht ueber den Laden des Spiels): reine Umbuchung
HW.money.registerKind("bank_fz_auszahlung", { eigen = true, stat = "hwBankFzAuszahlung", tax = "neutral", bonitaet = false,
    textKey = "hw_bank_fin_auszahlung" })
-- Gebuehr eines Hofkredits unserer Bank
HW.money.registerKind("bank_hk_gebuehr", { stat = "bankLoanInterest" })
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
        { "B3", "dispoUmsatzMonate", 6, 1, 12 },      -- so viele davon brauchen Einnahmen
        { "B3", "dispoMax", 250000, 10000, 2000000 },
        { "B3", "dispoMin", 10000, 0, 1000000 },          -- kleinster Rahmen eines bewilligten Dispos
        { "B3", "dispoRuheMonate", 6, 0, 36, "server" },  -- so lange nach einer Kuendigung kein Dispo
        { "B3", "dispoKuerzFrist", 2, 0, 12 },            -- Monate zwischen Ankuendigung und Kuerzung
        { "B3", "dispoEinkauf", 1, 0, 1, "server" },      -- 1 = im Dispo-Rahmen laesst sich einkaufen (HWDispo)
        { "B3", "dispoReserve", 2000, 0, 100000, "server" },  -- so viel Rahmen bleibt beim Einkaufen mindestens frei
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
        { "B7", "schonungRaten", 3, 0, 24, "server" },    -- ab so vielen Raten Rueckstand laeuft die Mahnleiter auch ohne Anwesenheit (0 = nie)
        { "B7", "verwertung", 1, 0, 1, "server" },        -- 1 = bei monatelangem Kontoverzug holt die Bank auch nicht finanzierte Fahrzeuge, nie das letzte Zugfahrzeug
        { "B7", "warnAb", 80, 50, 100 },
        -- B6 Einstufung
        { "B6", "jahresMonat", 1, 1, 12 },                -- Monat des Jahresgespraechs
        -- B9 Fahrzeugfinanzierung und Hofkredit (die uebrigen Zahlen der Pruefung stehen als bon_* in BankBonitaet.lua)
        { "B9", "fenster", 12, 3, 12 },
        { "B9", "fzPfandVerlust", 50, 0, 90 },        -- Versteigerung: so viel Prozent unter dem Verkaufswert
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
        for _, farmId in ipairs(B.hofIds()) do
            if B.farms[farmId] == nil then
                B.hof(farmId)
                B.sende(farmId)     -- neu gegruendeter Hof: sofort seine Bank-Seiten
            else
                pcall(B.gruender.kennen, farmId, B.farms[farmId])      -- wer hat gegruendet (auch ohne Antrag)
                pcall(B.akte.auffrischen, farmId)
                HW.net.setState(B.ID, farmId)
            end
        end
        B.finanz.minute()
        B.akte.minute()
        B.darlehen.minute()
        B.darlehen.spielMinute()
    end,
    selfTest = function(ctx) return B.selfTest(ctx) end,
    teardown = function(ctx) B.teardown(ctx) end,
    -- geloeschter Hof: sein Bank-Zustand darf nicht an der Hofnummer haengen bleiben (Durchsicht K13)
    onFarmDeleted = function(farmId)
        B.gruender.geloescht(farmId)
        -- Schuld bei der Person merken und BankCredits Kredite der Nummer erledigen - auch wenn die Bank den Hof
        -- noch nicht kannte
        local ok, err = pcall(B.darlehen.hofGeloescht, farmId, B.farms[farmId])
        if not ok then HW.log(B.ID, "Hof geloescht: Schulden nicht uebernommen: " .. tostring(err)) end
        if B.farms[farmId] ~= nil then
            B.farms[farmId] = nil
            HW.log(B.ID, string.format("Hof %d wurde geloescht - Bank-Zustand (Vertraege, Festgeld, Akte) entfernt", farmId))
        end
    end,
})

-- ------------------------------------------------------------------ Phasen

-- SC Phase 1: Klassen von BankCredit sind ab loadMap erreichbar (G0 Punkt 1) -> Haken setzen.
function B.onRegister(ctx)
    B.installHooks()
    HW.plan.register(B.ID, { key = "bank_festgeld", titel = "hw_bank_plan_festgeld", optionen = { "verlaengern", "auslaufen" },
        optionTexte = { verlaengern = "hw_bank_plan_verlaengern", auslaufen = "hw_bank_plan_auslaufen" }, start = "verlaengern" })
    if not B.zuhoererGesetzt then
        B.zuhoererGesetzt = true
        HW.vehicles.onSold(function(farmId, vehicle, erloes)
            B.finanz.verkauft(farmId, vehicle, erloes)
        end)
    end
    B.registerAnzeige()
    if B.hk ~= nil and type(B.hk.register) == "function" then B.hk.register() end
    -- Einkaufen im Dispo-Rahmen: die Bank sagt dem Kern, wie viel gerade frei ist
    HW.dispo.setProvider(B.ID, function(farmId) return B.dispoKaufkraft(farmId) end)
    -- Tatsachen fuer andere Module (Kern-Dienst HW.facts / HW.dunning): Amt (A3-Nachweis), Betrieb (V1-Takt)
    B.finanz.register()
    B.wunsch.register()     -- nach B.finanz.register: haengt seinen Knopf an den Anbieter des Ladens
    B.ziel.register()
    HW.facts.register(B.ID, "mahnstufe", function(farmId) return math.min(3, B.hof(farmId).mahn.stufe or 0) end)
    HW.facts.register(B.ID, "umsatz12", function(farmId) return HWBankBonitaet.umsatz(B.hof(farmId).einnahmen or {}, HW.month()) end)
    HW.facts.register(B.ID, "kreditsperre", function(farmId) return B.akte.sperre(B.hof(farmId)) end)
    -- Kreditrahmen fuer den Eigenanteil der Bau-Zuschuesse (Amt): was der Hof bei unserer Bank noch als Hofkredit
    -- bekaeme (aus der tragbaren Monatsrate). nil = es zaehlt BankCredits Rahmen. Bleibt auf dem Server.
    HW.facts.register(B.ID, "hofkreditRahmen", function(farmId) return B.hofkreditRahmen(farmId) end)
end

-- SC Phase 3: Haken, die in Phase 1 noch fehlten, nachziehen; Zustand aller Hoefe zum Client.
function B.onStart(ctx)
    B.installHooks()
    if g_dedicatedServer == nil then B.alteSeite() end
    if HW.isServer() then
        B.gruender.start()                 -- merken, welche Hoefe es schon gab (vor dem ersten B.hof)
        -- Tierkaeufe mitzaehlen: sie werden von den Einnahmen abgezogen (BankAkte.lua). UNGETESTET: Name der Statistik.
        HW.money.onCharge(B.ID, "newAnimalsCost", function(farmId, betrag)
            B.akte.tierkauf(farmId, betrag)
            B.darlehen.ausgabe(farmId, betrag, "newAnimalsCost")
        end)
        -- Startpakete: Zukauf abziehen, bezahlte Preise merken
        for _, stat in ipairs({ "purchasePallets", "purchaseBales" }) do
            HW.money.onCharge(B.ID, stat, function(farmId, betrag) B.darlehen.ausgabe(farmId, betrag, stat) end)
        end
        HW.vehicles.onBought(B.darlehen.gekauft)
        -- DARLEHEN 1.2.0: Zweckbindung des Hofdarlehens (Kauf und Verkauf von Gebaeuden und Land)
        HW.vehicles.onBalance(function(farmId, betrag, stat) B.hk.geldbewegung(farmId, betrag, stat) end)
        HW.vehicles.onZukauf(B.darlehen.zukauf)
        for _, farmId in ipairs(B.hofIds()) do
            local st = B.hof(farmId)
            B.altkredite(farmId)            -- Kredite aus der Zeit davor sind keine neuen Vertraege (E1)
            local heil, warum = pcall(B.darlehen.zukaufReparatur, farmId, st)
            if not heil then HW.log(B.ID, "Ballen-Korrektur fehlgeschlagen: " .. tostring(warum)) end
            local ok, err = pcall(B.akte.alterNachholen, farmId, st)
            if not ok then HW.warnOnce("alter:" .. tostring(farmId), "Bank: Kundenalter nicht nachtragbar: " .. tostring(err)) end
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
