-- FS25_Hofwirtschaft - Betrieb (Modul 5), Kuerzel "btr". Steht fest in modDesc.xml; weitere Dateien lade ich
-- mit HW.include aus scripts/betrieb/ nach.
--   V1 Versicherungen (Maschinenbruch, Hagel, Tier)   BtrVersicherung.lua
--   V2 Lohnkosten fuer Helfer                          BtrLohn.lua, BtrGeld.lua (Haken auf addMoney)
--   V3 Feldpacht (Ergaenzung zu FS25_FieldLeasing)     BtrPacht.lua
--   V4 Inflation und Leitzins                          BtrInflation.lua
--   V5 Skonto bei Jahresvorauszahlung (Stufe 1)        in BtrVersicherung.lua und BtrPacht.lua
-- Rechenlogik rein in BtrCalc.lua; Spielzugriff gebuendelt in BtrGame.lua; Zustand/Speichern in BtrZustand.lua.
-- Offline getestet (Rechenlogik und Anbindung gegen Attrappen); im Spiel noch nicht geprueft.

HWBtr = HWBtr or {}

HW.include("btr", "HWPreis.lua")
HW.include("btr", "BtrCalc.lua")
HW.include("btr", "BtrWetterCalc.lua")
HW.include("btr", "BtrGame.lua")
HW.include("btr", "BtrZustand.lua")
HW.include("btr", "BtrGeld.lua")
HW.include("btr", "BtrLohn.lua")
HW.include("btr", "BtrVersicherung.lua")
HW.include("btr", "BtrWetter.lua")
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

-- Einstellungen: { baustein, name, vorgabe, min, max }.
local SETTINGS = {
    -- V1 Versicherung
    -- Eichung (ab-05): Schadenquote je nach Hof 45-75 % (Simulation; vorher 12-25 %)
    { "V1", "maschPromille", 3.5, 0, 100 },       -- Maschinenpraemie in Promille vom Zeitwert der Fahrzeuge je Jahr
    { "V1", "minBasis", 300, 0, 50000 },          -- Mindestpraemie Maschinen je Jahr
    { "V1", "praemieHagelHa", 55, 0, 500 },       -- Zuschlag Hagel und Sturm je ha Feldflaeche (nur Paket voll); geeicht auf ca. 65 % Schadenquote (Bericht entwurf-wetter)
    { "V1", "praemieTier", 15, 0, 200 },           -- Zuschlag Tier je Tier (nur Paket voll)
    { "V1", "sfProKlasse", 8, 0, 20 },            -- Schadenfreiheitsrabatt in Prozent je Klasse
    { "V1", "sfMax", 5, 0, 10 },                  -- hoechste Klasse
    { "V1", "huRabatt", 10, 0, 30 },              -- Rabatt in Prozent bei bestandener HU (braucht Modul 1)
    { "V1", "selbstbehaltBasis", 500, 0, 20000 },
    { "V1", "selbstbehaltVoll", 500, 0, 20000 },
    { "V1", "hagelJeHa", 150, 0, 2000 },         -- nur Wuerfel-Hagel (wetterAn = 0, hwTest)
    { "V1", "hagelDeckel", 15000, 0, 200000 },    -- nur Wuerfel-Hagel
    -- Unwetter aus dem Spielwetter (Entscheidung 3)
    { "V1", "wetterAn", 1, 0, 1 },                -- 1 = Hagel/Sturm folgen dem Spielwetter; 0 = alter Wuerfel
    { "V1", "hagelRueckfall", 0, 0, 1 },          -- 1 = Karte ohne Hagelwetter: Wuerfel-Hagel mit hagelRueckfallN je Jahr
    { "V1", "hagelRueckfallN", 2, 0, 12 },
    { "V1", "hagelJahr", 1.5, 0, 10 },            -- Prozent des Wertes der empfindlichen Frucht, im Mittel je Jahr (unabhaengig von Karte und Tagen je Monat); das Spiel zerstoert zusaetzlich selbst unter 1 % je Hagel
    { "V1", "hagelTreffer", 25, 5, 100 },         -- Prozent der Felder, die ein durchschnittlicher Hagel trifft
    { "V1", "hagelFeldMax", 50, 5, 100 },         -- hoechster Schaden an einem Feld in Prozent seines Wertes
    { "V1", "hagelEreignisMax", 15, 1, 100 },     -- hoechster Schaden je Hagel in Prozent des Wertes aller empfindlichen Fruechte des Hofs
    { "V1", "sturmGrad", 10, 0, 100 },            -- Prozent des Fruchtwertes eines vom Twister beruehrten Feldes, die im Mittel zerstoert sind (Bahn schneidet nur einen Teil)
    { "V1", "sturmSchneise", 60, 10, 300 },       -- Meter links und rechts der Twisterbahn
    { "V1", "wetterEigenanteil", 10, 0, 50 },     -- Prozent vom Schaden, die der Hof selbst traegt (Voll)
    { "V1", "wetterBagatell", 0, 0, 5000 },       -- Schaeden darunter zahlt die Versicherung nicht (0 = jeder Schaden; bei vielen Tagen je Monat kommen viele kleine Hagel)
    { "V1", "wetterMeldung", 500, 0, 50000 },     -- ab diesem Schaden eine ruhige Einblendung, darunter nur die stille Zeile im Monatsbericht
    { "V1", "ertragErsatz", 3000, 0, 20000 },     -- Euro je ha, wenn der Ertragswert nicht aus dem Spiel gelesen werden kann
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
    { "V2", "grundlohnStunde", 1800, 100, 20000 },-- Ersatz fuer die Stundenanzeige, falls das Spiel den Satz nicht nennt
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

-- Erklaertexte der Planung: was deckt die Versicherung, was kostet sie? Laufen auf dem Spieler-PC; die Werte
-- kommen aus den Einstellungen des Servers (reisen mit dem Abgleich), sonst gelten die Vorgaben.
function HWBtr.versicherungText()
    local function g(name) return HW.settings.get("V1", name) or 0 end
    -- feste Betraege mit Preisniveau, wie die Rechnung sie nimmt
    local function geld(name) return { geld = HW.preis(g(name)) } end
    local function satz(name) return { geld = BtrCalc.rund(g(name) * HW.index()) } end      -- Satz je Tier / je ha
    -- Hagel und Sturm kommen aus dem Wetter des Spiels; gibt es sie hier nicht, sagt der Text es ehrlich.
    -- Die Jahrespreise stehen rechts in der Auswahltabelle, hier nur, was gedeckt ist.
    local ok, lage = pcall(HWBtr.Wetter.lage)
    local modus = ok and lage.hagel or "wuerfel"
    if modus == "wetter" or modus == "rueckfall" then
        return { key = "hw_btr_plan_versicherung_text_wetter", geld("selbstbehaltBasis"), tostring(g("wetterEigenanteil")),
            satz("tierJeTier"), geld("tierDeckel"), geld("selbstbehaltVoll") }
    elseif modus == "keiner" then
        return { key = "hw_btr_plan_versicherung_text_ohnehagel", geld("selbstbehaltBasis"), satz("tierJeTier"),
            geld("tierDeckel"), geld("selbstbehaltVoll") }
    end
    return { key = "hw_btr_plan_versicherung_text", geld("selbstbehaltBasis"), satz("hagelJeHa"), geld("hagelDeckel"),
        satz("tierJeTier"), geld("tierDeckel"), geld("selbstbehaltVoll") }
end

function HWBtr.zahlweiseText()
    return { key = "hw_btr_plan_zahlweise_text", tostring(HW.settings.get("V5", "skontoProzent") or 0) }
end

-- Jahrespraemie von heute fuer Basis und Voll (Server); der Spieler-PC bekommt sie mit dem btr-Zustand
function HWBtr.angebot(farmId)
    local ok1, basis = pcall(HWBtr.Vers.praemie, farmId, "basis")
    local ok2, voll = pcall(HWBtr.Vers.praemie, farmId, "voll")
    if not (ok1 and ok2) then return nil, nil end
    return basis, voll
end

-- Jahrespreis je Moeglichkeit (rechte Spalte der Auswahltabelle); auf dem Spieler-PC aus dem btr-Zustand
function HWBtr.optionWert(farmId, option)
    if option == "keine" then return { geld = 0 } end
    local basis, voll
    if HW.isServer() then
        basis, voll = HWBtr.angebot(farmId)
    else
        local c = HWBtr.Z.client[farmId]
        if c ~= nil then basis, voll = c.angebotBasis, c.angebotVoll end
    end
    local preis = voll
    if option == "basis" then preis = basis end
    if preis == nil then return "" end
    return { geld = preis }
end

-- Folge in der Rueckfrage der Planung: Laufzeit, Fristen und was es fuer diesen Hof kostet
function HWBtr.versicherungFolge(farmId)
    local frist = HW.settings.get("V1", "kuendigungsfrist") or 1
    local basis, voll
    if HW.isServer() then
        basis, voll = HWBtr.angebot(farmId)
    else
        local c = HWBtr.Z.client[farmId]
        if c ~= nil then basis, voll = c.angebotBasis, c.angebotVoll end
    end
    if basis ~= nil and voll ~= nil then
        return { key = "hw_btr_folge_versicherung_preis", { geld = basis }, { geld = voll }, HW.anzahl(frist, "hw_btr_n_monat_1", "hw_btr_n_monate") }
    end
    return { key = "hw_btr_folge_versicherung", HW.anzahl(frist, "hw_btr_n_monat_1", "hw_btr_n_monate") }
end

function HWBtr.zahlweiseFolge()
    return { key = "hw_btr_folge_zahlweise", tostring(HW.settings.get("V5", "skontoProzent") or 0) }
end

-- Schon beim Laden anmelden, auch bei abgeschaltetem Modul: der Spieler-PC kennt die Einstellung nicht, und
-- Server und Spieler muessen dieselben Finanz-Statistiken und MoneyTypes haben.
function HWBtr.geldArten()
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
end
HWBtr.geldArten()

local function onRegister(ctx)
    -- Jahresplanung (Kern zeigt sie im Reiter "Jahr")
    HW.plan.register("btr", { key = "btr_versicherung", optionen = { "keine", "basis", "voll" }, start = "keine",
        titel = "hw_btr_plan_versicherung", beschreibung = HWBtr.versicherungText, folge = HWBtr.versicherungFolge, optionWert = HWBtr.optionWert, wertTitel = "hw_btr_wert_jahr", optionTexte = { keine = "hw_btr_opt_keine", basis = "hw_btr_opt_basis", voll = "hw_btr_opt_voll" } })
    HW.plan.register("btr", { key = "btr_zahlweise", optionen = { "monatlich", "jaehrlich" }, start = "monatlich",
        titel = "hw_btr_plan_zahlweise", beschreibung = HWBtr.zahlweiseText, folge = HWBtr.zahlweiseFolge, optionTexte = { monatlich = "hw_btr_opt_monatlich", jaehrlich = "hw_btr_opt_jaehrlich" } })

    HWBtr.geldArten()

    -- Bank: Pachtland ist keine Sicherheit (Server und Client gleich)
    HW.collateral.addAdjuster("btr", HWBtr.Pacht.sicherheit)

    -- Menue-Zeilen, Faelligkeiten, Jahresbericht
    HWBtr.Menu.register()
    HW.due.add("btr", function(farmId)
        local rows = HWBtr.Vers.faellig(farmId)
        for _, r in ipairs(HWBtr.Pacht.faellig(farmId)) do rows[#rows + 1] = r end
        return rows
    end)
end

local function onBankReady(ctx)
    if ctx.isServer then HWBtr.Geld.install() end
end

local function onStart(ctx)
    if ctx.isServer then
        geschuetzt("mindestdauer", HWBtr.Pacht.mindestdauer)
        geschuetzt("wetter", HWBtr.Wetter.start)
    end
end

local function onHour(ctx)
    geschuetzt("wetter", HWBtr.Wetter.onHour)
end

local function onMinute()
    geschuetzt("wetter", HWBtr.Wetter.onMinute)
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

-- Hof geloescht: alles, was an seiner Nummer haengt, weg (die Nummer wird neu vergeben)
local function onFarmDeleted(farmId)
    local Z = HWBtr.Z
    Z.farms[farmId] = nil
    Z.client[farmId] = nil
    local sturm = Z.global ~= nil and Z.global.sturm or nil
    if sturm ~= nil then
        local vorne = tostring(farmId) .. ":"
        local weg = {}
        for k in pairs(sturm.treffer) do
            if string.sub(k, 1, #vorne) == vorne then weg[#weg + 1] = k end
        end
        for _, k in ipairs(weg) do sturm.treffer[k] = nil end
        HWBtr.Wetter.sturmCache = nil
    end
end

-- Gibt es den Hof noch? Ein Hof ohne Mitglieder bleibt bestehen (sein Vertrag ruht nur), Zuschauer und der
-- Rundgang-Hof des Spiels zaehlen nicht.
local function hofExistiert(farmId)
    local fm = type(FarmManager) == "table" and FarmManager or {}
    if farmId == fm.SPECTATOR_FARM_ID or farmId == (fm.GUIDED_TOUR_FARM_ID or 14) or farmId == (fm.INVALID_FARM_ID or 15) then return false end
    if g_farmManager == nil or type(g_farmManager.getFarmById) ~= "function" then return true end
    local ok, farm = pcall(g_farmManager.getFarmById, g_farmManager, farmId)
    if not ok then return true end
    return type(farm) == "table" and farm.isSpectator ~= true
end

local function reconcile(ctx)
    local Z = HWBtr.Z
    for _, farmId in ipairs(Z.sortedFarmIds()) do
        if not hofExistiert(farmId) then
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
    tests = HW.isTestVersion() and { "schaden", "hagel", "tier", "lohn", "januar", "status" } or {},
    onFarmDeleted = onFarmDeleted,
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
    onHour = onHour,
    onMinute = onMinute,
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
