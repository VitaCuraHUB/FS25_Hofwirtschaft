-- FS25_Hofwirtschaft - Betrieb (Modul 5), Kuerzel "btr". Steht fest in modDesc.xml; weitere Dateien lade ich
-- mit HW.include aus scripts/betrieb/ nach.
--   V1 Versicherungen (Maschinenbruch, Hagel, Tier)   BtrVersicherung.lua
--   V2 Lohnkosten fuer Helfer                          BtrLohn.lua, BtrGeld.lua (Haken auf addMoney)
--   V3 Feldpacht (Ergaenzung zu FS25_FieldLeasing)     BtrPacht.lua
--   V4 Inflation und Leitzins                          BtrInflation.lua
--   V5 Skonto bei Jahresvorauszahlung (Stufe 1)        in BtrVersicherung.lua und BtrPacht.lua
-- Rechenlogik rein in BtrCalc.lua; Spielzugriff gebuendelt in BtrGame.lua; Zustand/Speichern in BtrZustand.lua.
-- ALLES hier ist im Spiel UNGETESTET; offline getestet ist die Rechenlogik und die Anbindung gegen die Attrappen.

HWBtr = HWBtr or {}

HW.include("btr", "BtrCalc.lua")
HW.include("btr", "BtrGame.lua")
HW.include("btr", "BtrZustand.lua")
HW.include("btr", "BtrGeld.lua")
HW.include("btr", "BtrLohn.lua")
HW.include("btr", "BtrVersicherung.lua")
HW.include("btr", "BtrPacht.lua")
HW.include("btr", "BtrInflation.lua")
HW.include("btr", "BtrMenu.lua")

HWBtr.Calc = BtrCalc
HWBtr.Z.reset()

-- Skonto-Zaehler des laufenden Kalenderjahres (fuer Anzeige und Bericht)
function HWBtr.merkeErsparnis(farmId, betrag)
    if betrag == nil or betrag <= 0 then return end
    local f = HWBtr.Z.farm(farmId)
    local jahr = HW.yearOf()
    if f.ersparnisJahr ~= jahr then f.ersparnis = 0 end
    f.ersparnisJahr = jahr
    f.ersparnis = f.ersparnis + betrag
end

-- Einstellungen: { baustein, name, vorgabe, min, max }. Alle Startwerte ungeeicht (siehe ABGABE-btr.md).
local SETTINGS = {
    -- V1 Versicherung
    { "V1", "maschPromille", 10, 0, 100 },        -- Maschinenpraemie in Promille vom Zeitwert der Fahrzeuge je Jahr
    { "V1", "minBasis", 600, 0, 50000 },          -- Mindestpraemie Maschinen je Jahr
    { "V1", "praemieHagelHa", 15, 0, 500 },       -- Zuschlag Hagel je ha bestellter Flaeche (nur Paket voll)
    { "V1", "praemieTier", 5, 0, 200 },           -- Zuschlag Tier je Tier (nur Paket voll)
    { "V1", "sfProKlasse", 8, 0, 20 },            -- Schadenfreiheitsrabatt in Prozent je Klasse
    { "V1", "sfMax", 5, 0, 10 },                  -- hoechste Klasse
    { "V1", "huRabatt", 10, 0, 30 },              -- Rabatt in Prozent bei bestandener HU (braucht Modul 1)
    { "V1", "selbstbehaltBasis", 1000, 0, 20000 },
    { "V1", "selbstbehaltVoll", 500, 0, 20000 },
    { "V1", "hagelJeHa", 150, 0, 2000 },
    { "V1", "hagelDeckel", 15000, 0, 200000 },
    { "V1", "tierJeTier", 25, 0, 500 },
    { "V1", "tierDeckel", 8000, 0, 100000 },
    { "V1", "ereignisChance", 20, 0, 100 },       -- Prozent je erlaubtem Monat
    { "V1", "ereignisSperre", 6, 0, 24 },         -- Monate nach Einfuehrung ohne Ereignis
    { "V1", "ereignisAbstand", 3, 1, 12 },        -- hoechstens 1 Ereignis je so viele Monate
    { "V1", "ereignisOhne", 1, 0, 1 },            -- 1 = Ereignisse treffen auch Hoefe ohne Versicherung
    { "V1", "schadenMinPct", 15, 1, 90 },         -- Schadenssprung am Fahrzeug in Prozentpunkten
    { "V1", "schadenMaxPct", 35, 1, 90 },
    { "V1", "huFreiMonate", 2, 0, 12 },           -- HU-frei nach regulierter Auszahlung
    { "V1", "kuendigungsfrist", 1, 0, 6 },        -- Monate vor Laufzeitende, bis zu denen Kuendigung/Wechsel in der Jahresplanung stehen muss
    -- V2 Helferlohn
    { "V2", "lohnFaktor", 2.0, 1.5, 3.0 },
    { "V2", "lohnNeben", 20, 0, 50 },             -- Nebenkosten in Prozent des Monatslohns
    { "V2", "lohnHinweis", 10000, 0, 1000000 },   -- Hinweis ab so viel Lohn im Monat
    { "V2", "grundlohnStunde", 1500, 100, 20000 },-- NUR Schaetzung fuer die Stundenanzeige; am Spiel messen
    -- V3 Pacht
    { "V3", "pachtMinMonate", 12, 12, 36 },
    -- V4 Inflation
    { "V4", "inflationProzent", 2.0, 0, 4 },
    { "V4", "inflationSchwankung", 0.5, 0, 2 },
    { "V4", "inflationMax", 4, 0, 10 },
    -- V5 Skonto
    { "V5", "skontoProzent", 3, 0, 10 },
}

-- ------------------------------------------------------------------ Callbacks

local function geschuetzt(name, fn, ...)
    local ok, err = pcall(fn, ...)
    if not ok then HW.warnOnce("btr:" .. name, string.format("btr: %s wirft: %s", name, tostring(err))) end
    return ok
end

-- Erklaertexte der Planung (Lauf 0.3.91: "was deckt die Versicherung, was kostet sie?"). Laufen auf dem Spieler-PC;
-- die Werte kommen aus den Einstellungen des Servers (reisen mit dem Abgleich), sonst gelten die Vorgaben.
function HWBtr.versicherungText()
    local function g(name) return HW.settings.get("V1", name) or 0 end
    return { key = "hw_btr_plan_versicherung_text",
        { geld = g("selbstbehaltBasis") },
        { geld = g("hagelJeHa") }, { geld = g("hagelDeckel") }, { geld = g("tierJeTier") }, { geld = g("tierDeckel") },
        { geld = g("selbstbehaltVoll") },
        tostring(g("maschPromille")), { geld = g("minBasis") }, { geld = g("praemieHagelHa") }, { geld = g("praemieTier") } }
end

function HWBtr.zahlweiseText()
    return { key = "hw_btr_plan_zahlweise_text", tostring(HW.settings.get("V5", "skontoProzent") or 0) }
end

local function onRegister(ctx)
    -- Jahresplanung (Kern zeigt sie im Reiter "Jahr")
    HW.plan.register("btr", { key = "btr_versicherung", optionen = { "keine", "basis", "voll" }, start = "keine",
        titel = "hw_btr_plan_versicherung", beschreibung = HWBtr.versicherungText, optionTexte = { keine = "hw_btr_opt_keine", basis = "hw_btr_opt_basis", voll = "hw_btr_opt_voll" } })
    HW.plan.register("btr", { key = "btr_zahlweise", optionen = { "monatlich", "jaehrlich" }, start = "monatlich",
        titel = "hw_btr_plan_zahlweise", beschreibung = HWBtr.zahlweiseText, optionTexte = { monatlich = "hw_btr_opt_monatlich", jaehrlich = "hw_btr_opt_jaehrlich" } })

    -- Geld-Arten. Vorhandene Statistik: Wirkung bei RedTape/BankCredit wie dort vorgegeben (Betriebsausgabe).
    HW.money.registerKind("btr_praemie_masch", { stat = "vehicleRunningCost" })
    HW.money.registerKind("btr_praemie_sach", { stat = "propertyMaintenance" })
    HW.money.registerKind("btr_lohn_neben", { stat = "wagePayment" })
    -- Eigene Statistiken: Auszahlung steuerpflichtig, zaehlt bei BankCredit nicht; Schaden Betriebsausgabe
    HW.money.registerKind("btr_auszahlung", { eigen = true, stat = "hwBtrPayout", tax = "einnahme", bonitaet = false, textKey = "hw_btr_fin_auszahlung" })
    HW.money.registerKind("btr_schaden", { eigen = true, stat = "hwBtrDamage", tax = "ausgabe", bonitaet = false, textKey = "hw_btr_fin_schaden" })
    -- Pacht (FieldLeasing-Statistik): als Betriebsausgabe einordnen. Nur wenn die Mod da ist, sonst entstuende eine
    -- Statistik ohne MoneyType.
    if BtrGame.flVorhanden() then
        HW.money.registerKind("btr_pacht_vorab", { eigen = true, stat = "statisticFieldLease", tax = "ausgabe", bonitaet = false, textKey = "hw_btr_fin_pacht" })
    end

    -- Bank: Pachtland ist keine Sicherheit (Server und Client gleich)
    HW.collateral.addAdjuster("btr", HWBtr.Pacht.sicherheit)

    -- Menue-Zeilen, Faelligkeiten, Jahresbericht
    HWBtr.Menu.register()
    HW.due.add("btr", function(farmId)
        local rows = HWBtr.Vers.faellig(farmId)
        for _, r in ipairs(HWBtr.Pacht.faellig(farmId)) do rows[#rows + 1] = r end
        return rows
    end)
    HW.report.add("btr", HWBtr.Vers.bericht)
end

local function onBankReady(ctx)
    if ctx.isServer then HWBtr.Geld.install() end
end

local function onStart(ctx)
    if ctx.isServer then
        geschuetzt("mindestdauer", HWBtr.Pacht.mindestdauer)
    end
end

local function onMonth(ctx, monat)
    geschuetzt("inflation", HWBtr.Infl.jahreslauf, monat)
    for _, farmId in ipairs(BtrGame.farmIds()) do
        geschuetzt("lohn", HWBtr.Lohn.monatslauf, farmId, monat)
        geschuetzt("versicherung", HWBtr.Vers.monatslauf, farmId, monat)
        geschuetzt("pacht", HWBtr.Pacht.monatslauf, farmId, monat)
        if HW.net ~= nil then HW.net.setState("btr", farmId) end
    end
end

local function reconcile(ctx)
    local Z = HWBtr.Z
    local vorhanden = {}
    for _, id in ipairs(BtrGame.farmIds()) do vorhanden[id] = true end
    for _, farmId in ipairs(Z.sortedFarmIds()) do
        if not vorhanden[farmId] then
            HW.log("btr", string.format("reconcile: Zustand von Hof %d ohne Hof - entfernt", farmId))
            Z.farms[farmId] = nil
        end
    end
    for _, farmId in ipairs(Z.sortedFarmIds()) do
        local f = Z.farms[farmId]
        -- HU-Freistellung ohne Fahrzeug
        local ids = {}
        for _, v in ipairs(BtrGame.fahrzeuge(farmId)) do ids[tostring(BtrGame.fahrzeugId(v))] = true end
        for uid in pairs(f.huFrei) do
            if not ids[tostring(uid)] then
                HW.log("btr", string.format("reconcile: HU-Freistellung fuer Fahrzeug %s ohne Fahrzeug (Hof %d) - entfernt", tostring(uid), farmId))
                f.huFrei[uid] = nil
            end
        end
        -- vorausbezahlte Pacht ohne Vertrag
        if BtrGame.flNutzbar() then
            local vertraege = {}
            for _, v in ipairs(BtrGame.pachtVertraege(farmId)) do vertraege[v.farmlandId] = true end
            for fl in pairs(f.pachtGedeckt) do
                if not vertraege[fl] then
                    HW.log("btr", string.format("reconcile: vorausbezahlter Pachtvertrag fuer Farmland %s ohne Vertrag (Hof %d) - entfernt", tostring(fl), farmId))
                    f.pachtGedeckt[fl] = nil
                end
            end
        end
        -- unsinnige Raten
        if f.paket == "keine" and (f.restMonate ~= 0 or f.jahrespraemie ~= 0) then
            HW.log("btr", string.format("reconcile: Hof %d ohne Paket, aber mit offener Praemie - zurueckgesetzt", farmId))
            f.jahrespraemie, f.praemieMasch, f.restMonate, f.bezahlt = 0, 0, 0, 0
        end
    end
end

-- hwTest btr <fall>: Testfaelle fuer die Abnahme. Nur Admin (vom Kern geprueft). Liefert einen Text.
local function onAction(farmId, name, args, isAdmin)
    if name ~= "test" or not isAdmin then return "btr: nur Testfaelle fuer Admins" end
    local fall = tostring((args and (args[1] or args.fall)) or "")
    local extra = args and (args[2] or args.extra)
    local monat = HW.month()
    local f = HWBtr.Z.farm(farmId)
    if fall == "schaden" or fall == "hagel" or fall == "tier" then
        local art = (fall == "schaden") and "maschine" or fall
        local opt = {}
        if art == "hagel" then opt.ha = tonumber(extra) or BtrGame.bestellteHa(farmId) end
        if art == "tier" then opt.tiere = tonumber(extra) or BtrGame.tiere(farmId) end
        local res, grund = HWBtr.Vers.ausfuehren(farmId, art, monat, opt)
        if res == nil then return "btr " .. fall .. ": nichts passiert (" .. tostring(grund) .. ")" end
        return string.format("btr %s: Schaden %s, Erstattung %s, Selbstbehalt %s, Paket %s%s", fall, BtrCalc.eur(res.schaden),
            BtrCalc.eur(res.erstattung), BtrCalc.eur(res.selbstbehalt), f.paket, res.fahrzeug and (", Fahrzeug " .. res.fahrzeug) or "")
    elseif fall == "lohn" then
        local betrag = tonumber(extra) or 1000
        local faktor = HWBtr.Lohn.faktor()
        local ok = pcall(function() g_currentMission:addMoney(-betrag, farmId, MoneyType.AI, true, true) end)
        return string.format("btr lohn: %s Euro Grundlohn gebucht (%s), Faktor jetzt %.2f, erwartet %s Euro", BtrCalc.eur(betrag),
            ok and "ok" or "Fehler", faktor, BtrCalc.eur(betrag * faktor))
    elseif fall == "januar" then
        HWBtr.Z.global.inflationJahr = -1
        HWBtr.Z.global.nachrichtJahr = -1
        -- Pseudo-Januar: naechster Januar-Monat nach dem aktuellen
        local ok = HWBtr.Infl.jahreslauf(HWBtr.Vers.naechsterJanuar(monat))
        return string.format("btr januar: %s, Preisniveau jetzt %.4f", ok and "ausgefuehrt" or "nichts (V4 aus?)", HW.index())
    elseif fall == "status" then
        local a = HWBtr.Lohn.anzeige(farmId)
        return string.format("btr: Paket %s, Zahlweise %s, Praemie %s (Rest %d Monate), SF %d, Lohn laufend %s, Lohnfaktor %.2f, Index %.4f, FieldLeasing %s",
            f.paket, f.zahlweise, BtrCalc.eur(f.jahrespraemie), f.restMonate, f.sf, BtrCalc.eur(a.lohn), a.faktor, HW.index(),
            BtrGame.flNutzbar() and "ja" or "nein")
    end
    return "btr: unbekannter Fall '" .. fall .. "' (schaden, hagel [ha], tier [anzahl], lohn [betrag], januar, status)"
end

local function selfTest(ctx)
    local fehler = {}
    local function pruefe(ok, text) if not ok then fehler[#fehler + 1] = text end end
    local p = { flottenwert = 400000, hektar = 50, tiere = 10, sfKlasse = 0, index = 1 }
    local s = HWBtr.Vers.calcSettings()
    pruefe(BtrCalc.jahrespraemie("voll", p, s) > BtrCalc.jahrespraemie("basis", p, s), "Paket voll nicht teurer als basis")
    pruefe(BtrCalc.skonto(10000, 3) == 9700, "Skonto 3 % von 10.000")
    pruefe(HW.money.kinds["btr_auszahlung"] ~= nil, "Geld-Art btr_auszahlung fehlt")
    if ctx.isServer then
        pruefe(HWBtr.Geld.installed, "Haken auf addMoney nicht gesetzt (Helferlohn und Pacht-Vorauszahlung ruhen)")
    end
    if #fehler > 0 then return false, table.concat(fehler, "; ") end
    return true, ""
end

local function teardown(ctx)
    -- btr schreibt nichts in RedTape oder BankCredit; der Haken auf addMoney reicht im Zustand "abgebaut" durch,
    -- die FieldLeasing-Mindestlaufzeit bleibt, wie sie ist. Vor dem Entfernen der Mod Pachten kuendigen (Bauplan 7).
    HW.log("btr", "teardown: nichts aus RedTape/BankCredit zu entfernen")
end

HW.registerModule({
    id = "btr",
    tests = { "schaden", "hagel", "tier", "lohn", "januar", "status" },
    bausteine = { "V1", "V2", "V3", "V4", "V5" },
    -- Entscheidung Alex (19.12.2026): Feldpacht vorerst OHNE - FieldLeasing kommt nicht ins Paket. V3 startet "aus";
    -- der Code bleibt, es gibt keine Abhaengigkeit. Einschalten: Verwaltung oder hofwirtschaft.xml.
    bausteineAus = { "V3" },
    needs = { redTape = false, bankCredit = false },
    saveVersion = 1,
    settings = SETTINGS,
    onRegister = onRegister,
    onBankReady = onBankReady,
    onStart = onStart,
    onMonth = onMonth,
    onSave = function(xmlFile, key) HWBtr.Z.save(xmlFile, key) end,
    onLoad = function(xmlFile, key, version) HWBtr.Z.load(xmlFile, key, version) end,
    reconcile = reconcile,
    encodeState = function(farmId) return HWBtr.Z.encode(farmId) end,
    applyState = function(farmId, text) HWBtr.Z.apply(farmId, text) end,
    onAction = onAction,
    selfTest = selfTest,
    teardown = teardown,
})
