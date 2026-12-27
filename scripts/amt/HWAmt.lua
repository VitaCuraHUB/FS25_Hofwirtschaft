-- FS25_Hofwirtschaft - Amt - Antraege und Steuern (Modul 3), Kuerzel "amt".
-- Diese Datei steht fest in modDesc.xml (Stub des Kerns). Weitere Dateien laedt sie per HW.include nach.
--   AmtRules.lua   reine Rechenlogik (offline testbar)
--   AmtState.lua   Zustand, Speichern/Laden, Hilfen
--   AmtGrants.lua  A1 Zuschuss-Verfahren, A3-light Nachweise mit Nachfrist
--   AmtFoerder.lua   Regel 2 der Zuschuesse, Meldung beim Bau, Rueckforderung, Karten
--   AmtBaumenue.lua  Rueckfrage im Baumenue (Spieler-PC)
--   AmtTax.lua     S7 Vorauszahlungen, S9 Steuerberater
--   AmtReport.lua  S10 Jahresabschluss, Steuerprognose
-- Regeln: MODULE-ANLEITUNG.md. Offline getestet, im Spiel noch nicht geprueft.

HW.amt = HW.amt or {}

HW.include("btr", "HWPreis.lua")
HW.include("amt", "AmtRules.lua")
HW.include("amt", "AmtState.lua")
HW.include("amt", "AmtGrants.lua")
HW.include("amt", "AmtFoerder.lua")
HW.include("amt", "AmtBaumenue.lua")
HW.include("amt", "AmtTax.lua")
HW.include("amt", "AmtReport.lua")

local A = HW.amt
local S = A.S

-- Geldarten zur Skript-Ladezeit anmelden (eigene Statistik gibt es hier nicht: nur vorhandene)
A.tax.registerKinds()
A.foerder.registerKinds()

local function onRegister(ctx)
    A.grants.install()
    A.foerder.install()
    A.grants.installBaumenue()
    A.tax.install()

    HW.plan.register("amt", { key = "steuerberater", titel = "hw_amt_plan_steuerberater", optionen = { "nein", "ja", "kanzlei" },
        optionTexte = { nein = "hw_amt_opt_nein", ja = "hw_amt_opt_ja", kanzlei = "hw_amt_opt_kanzlei" }, start = "nein", vorgabe = "wie_vorjahr",
        beschreibung = A.tax.planText, folge = A.tax.planFolge, optionWert = A.tax.optionWert, wertTitel = "hw_amt_wert_jahr" })

    HW.due.add("amt", function(farmId)
        local list = A.grants.due(farmId)
        for _, r in ipairs(A.tax.due(farmId)) do list[#list + 1] = r end
        return list
    end)

    HW.menu.registerSection("amt", { key = "amt:antraege", reiter = "hof", titel = "hw_amt_sec_antraege", rows = A.grants.rows })
    HW.menu.registerSection("amt", { key = "amt:steuer", reiter = "hof", titel = "hw_amt_sec_steuer", rows = A.tax.rows })
    HW.menu.registerSection("amt", { key = "amt:prognose", reiter = "jahr", titel = "hw_amt_sec_prognose",
        gruppe = "hw_amt_g_berichte", rows = A.report.prognoseRows })
    HW.menu.registerSection("amt", { key = "amt:abschluss", reiter = "jahr", titel = "hw_amt_sec_abschluss",
        gruppe = "hw_amt_g_berichte", rows = A.report.rows })
end

-- Waisen in beide Richtungen aufloesen (RedTape.xml und hofwirtschaft.xml sind getrennte Dateien)
local function reconcile(ctx)
    local gs = A.grants.system()
    if gs == nil then return end
    local st = A.grants.statusIds()
    local ids = {}
    for id in pairs(S.grants) do ids[#ids + 1] = id end
    table.sort(ids)
    for _, id in ipairs(ids) do
        local grant = (gs.grants or {})[id]
        if grant == nil or (grant.status ~= st.PENDING and grant.status ~= st.APPROVED) then
            HW.log("amt", "reconcile: Zuschuss-Zustand ohne laufenden Antrag entfernt: " .. tostring(id))
            S.grants[id] = nil
        end
    end
    local gids = {}
    for id in pairs(gs.grants or {}) do gids[#gids + 1] = id end
    table.sort(gids)
    for _, id in ipairs(gids) do
        local grant = gs.grants[id]
        if grant.status == st.APPROVED and S.grants[id] == nil then
            HW.log("amt", "reconcile: Zusage ohne Zustand, Frist beginnt neu: " .. tostring(id))
            A.grants.neuerZustand(grant)    -- zusage = 0: onMonth setzt die Frist
        end
    end
    -- Staende von Hoefen, die es nicht gibt (geloescht, Rundgang-Hof aus 0.4.x, ab-01)
    local fremd = {}
    for _, map in ipairs({ S.vz, S.berater, S.hinweis, S.bauHist }) do
        for farmId in pairs(map) do
            if not A.hofExistiert(farmId) then fremd[farmId] = true end
        end
    end
    for _, e in pairs(S.gebaut) do
        if not A.hofExistiert(e.farm) then fremd[e.farm] = true end
    end
    for farmId in pairs(fremd) do
        HW.log("amt", string.format("reconcile: Stand von Hof %s ohne Hof - entfernt", tostring(farmId)))
        A.hofVergessen(farmId)
    end
    -- Vorauszahlungen eines Steuerjahres, dessen Bescheid nicht mehr da ist, bleiben stehen (reine Anzeige)
end

local function onMonth(ctx, monat)
    A.foerder.schalter()
    A.grants.onMonth(monat)
    A.foerder.pflege(monat)
    A.tax.onMonth(monat)
    A.hinweisAufraeumen(monat)
    for _, farmId in ipairs(A.farmIds()) do A.push(farmId) end
end

-- Der Steuerberater wird allein im Hofmanagement gewaehlt (Kern-Aktion "plan", Recht "Geld ueberweisen").
local function onAction(farmId, name, args, isAdmin)
    if name == "test" and isAdmin then return A.selfAction(farmId, args) end
    return false
end

-- hwTest amt <fall>: nur Anzeige und Rechenprobe, bucht nichts
function A.selfAction(farmId, args)
    local fall = type(args) == "table" and (args[1] or args.fall) or nil
    if fall == "zeilen" then
        local n = 0
        for _, sec in ipairs(HW.menu.collect(farmId)) do
            if sec.modul == "amt" then n = n + #sec.rows end
        end
        HW.log("amt", "hwTest rows: " .. n .. " Zeilen")
        return true
    end
    return false
end

local function selfTest(ctx)
    local R = A.rules
    local ab = R.vzAbrechnung(10000, 8000)
    if ab.zahlen ~= 2000 or ab.erstattung ~= 0 then return false, "Abrechnung falsch" end
    if R.taxYear(16) ~= 1 or R.taxYear(15) ~= 0 then return false, "Steuerjahr falsch" end
    return true, ""
end

HW.registerModule({
    id = "amt",
    bausteine = { "A1", "A3", "S7", "S9", "S10" },
    needs = { redTape = true, bankCredit = false },
    saveVersion = 1,
    tests = HW.isTestVersion() and { "zeilen" } or {},
    onFarmDeleted = function(farmId) A.hofVergessen(farmId) end,
    settings = {
        { "A1", "zusageMonate", 6, 1, 24 },
        { "A3", "eigenanteilProzent", 50, 0, 100 },
        { "A3", "mindestflaecheHa", 5, 0, 500 },
        { "A3", "nachfristMonate", 1, 0, 3 },
        { "S7", "quartalProzent", 20, 0, 50 },
        { "S7", "freibetrag", 10000, 0, 1000000 },
        { "S9", "honorar", 1200, 0, 100000 },
        { "S9", "rabattProzent", 5, 0, 30 },
        { "S9", "kanzleiHonorar", 3000, 0, 200000 },      -- zweite, teurere Stufe (Idee Alex): mehr Nachlass
        { "S9", "kanzleiRabatt", 10, 0, 30 },
    },
    onRegister = onRegister,
    onStart = function(ctx) A.foerder.schalter() end,
    onMonth = onMonth,
    onHour = function(ctx) A.foerder.schalter(); A.tax.onHour() end,
    onSave = A.onSave,
    onLoad = A.onLoad,
    reconcile = reconcile,
    encodeState = A.encodeState,
    applyState = A.applyState,
    onAction = onAction,
    selfTest = selfTest,
    teardown = function(ctx)
        A.foerder.schalter(true)      -- RedTapes Werte zurueck
        -- Der Amt-Teil legt nichts in RedTapes Zustand ab (kein eigener Eintrag, keine eigenen IDs). Die Huellen
        -- reichen durch, sobald der Zustand "abgebaut" ist.
        -- Entscheidung Alex (19.12.2026): Beim Abbau werden offene Vorauszahlungen erstattet - ohne Hofwirtschaft
        -- kuerzt niemand mehr den Septemberbescheid, der Hof wuerde sonst doppelt zahlen.
        local n, summe = 0, 0
        for farmId, jahre in pairs(A.S.vz or {}) do
            for _, v in pairs(jahre) do
                local offen = (not v.abgerechnet) and (tonumber(v.summe) or 0) or 0
                if offen > 0 then
                    local booked = HW.money.book(farmId, offen, "amt_erstattung")
                    if booked > 0 then
                        v.abgerechnet = true
                        n = n + 1
                        summe = summe + booked
                        HW.notify(farmId, "hinweis", "hw_amt_vz_abbau_erstattet", { geld = booked })
                    end
                end
            end
        end
        HW.log("amt", string.format("Abbau: %d offene Vorauszahlungen erstattet (%d Euro); keine Eintraege in RedTape/BankCredit zu entfernen", n, summe))
    end,
})
