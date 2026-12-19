-- FS25_Hofwirtschaft - Programme (Modul 2), Kuerzel "pg".
-- Eintrag aus modDesc.xml (Stub des Kerns, hier gefuellt). Weitere Dateien: scripts/programme/PG*.lua
--   PGRechnen.lua   reine Rechenlogik (offline getestet)
--   PGLeihe.lua     Leihliste (leihliste.xml, nur Server)
--   PGLogik.lua     Laufzeit: Annahme, Monatslauf, Kauf, P3/P4/P8/P9/P11
--   PGProgramme.lua Katalog der Programme und ihre RedTape-Eintraege
-- Regeln: MODULE-ANLEITUNG.md. Alles hier ist im Spiel UNGETESTET.
-- Nur ASCII (Umlaute stehen in l10n/parts/pg_*.xml).

HW.include("pg", "PGRechnen.lua")
HW.include("pg", "PGLeihe.lua")
HW.include("pg", "PGLogik.lua")
HW.include("pg", "PGProgramme.lua")

PG = PG or {}

-- ------------------------------------------------------------------ Hilfen fuer Menue, Faelligkeiten, Bericht (Server)

local function hofIds()
    local ids = {}
    pcall(function()
        for _, farm in pairs(g_farmManager.farms) do
            if farm.farmId ~= nil and farm.farmId ~= 0 and HW.vehicles.isRealFarm(farm.farmId) then ids[#ids + 1] = farm.farmId end
        end
    end)
    return ids
end

local function programmName(p) return PG.T("hw_pg_" .. p.prog .. "_name") end

-- Zellen: Textschluessel, Zahlen und { geld = }, { key = } - fertige Saetze gibt es hier nicht (Vertrag v2, Abschnitt 8)
function PG.menueZeilen(farmId)
    local rows = {}
    local jahr = HW.yearOf()
    if HW.settings.isOn("P3") and PG.s.p3.cur ~= nil and PG.s.p3.jahr == jahr then
        rows[#rows + 1] = { "hw_pg_menu_kultur", { key = "fillType_" .. string.lower(PG.s.p3.cur) }, "hw_pg_menu_kultur_info" }
    end
    for _, a in ipairs(PG.aktive(farmId)) do
        local sch, prog = a.scheme, a.prog
        local ende = tonumber(sch.props.endMonth)
        local info = ""
        if ende ~= nil then info = { key = "hw_pg_menu_bis", math.max(0, ende - HW.month()) } end
        local status = sch.props.titel or sch.props.titelKultur or ""
        if prog.art == "auflage" then
            local run = PG.s.run[sch.id]
            status = status .. " - " .. PGR.stundenText(run ~= nil and run.stunden or 0, tonumber(sch.props.stunden) or 0) .. " h"
        end
        rows[#rows + 1] = { "hw_pg_" .. prog.prog .. "_name", status, info }
    end
    local p8 = PG.hof(farmId).p8
    for _, k in ipairs(p8.kaeufe) do
        local z = PGR.p8Zuschuss(k.preis, PG.cfg("P8", "prozent"), PG.cfg("P8", "max"), HW.index())
        local rest = math.max(0, k.monat + PG.cfg("P8", "antragMonate") - 1 - HW.month())
        rows[#rows + 1] = { "hw_pg_p8_zuschuss_name", k.name, { key = "hw_pg_menu_p8_antrag_info", { geld = z }, rest },
            aktion = "p8_beantragen", args = { k.uid }, confirm = true }
    end
    for _, h in ipairs(p8.halt) do
        local rueck = PGR.p8Rueckzahlung(h.zuschuss, PG.cfg("P8", "haltefrist"), HW.month() - (h.von or HW.month()))
        rows[#rows + 1] = { "hw_pg_menu_halt", h.name, { key = "hw_pg_menu_halt_info", math.max(0, h.bis - HW.month()), { geld = rueck } } }
    end
    return rows
end

function PG.faelligkeiten(farmId)
    local rows = {}
    for _, a in ipairs(PG.aktive(farmId)) do
        local sch, prog = a.scheme, a.prog
        local ende = tonumber(sch.props.endMonth)
        if ende ~= nil and (prog.art == "test" or prog.art == "auflage" or (prog.art == "kultur" and sch.props.mit == "1")) then
            local run = PG.s.run[sch.id]
            local preis = PG.preisJetzt(sch, prog, run)
            rows[#rows + 1] = { monat = ende, text = { key = "hw_pg_due_abholung", sch.props.titel or "", { geld = preis } }, betrag = 0 }
        elseif ende ~= nil and prog.art == "bluehstreifen" then
            rows[#rows + 1] = { monat = ende, text = "hw_pg_due_bluehstreifen", betrag = 0 }
        end
    end
    local p8 = PG.hof(farmId).p8
    for _, h in ipairs(p8.halt) do
        rows[#rows + 1] = { monat = h.bis, text = { key = "hw_pg_due_haltefrist", h.name }, betrag = 0 }
    end
    for _, k in ipairs(p8.kaeufe) do
        rows[#rows + 1] = { monat = k.monat + PG.cfg("P8", "antragMonate") - 1, text = { key = "hw_pg_due_p8_antrag", k.name }, betrag = 0 }
    end
    return rows
end

function PG.jahresBericht(farmId, jahr)
    local rows = {}
    local z = PG.hof(farmId).jahr[jahr]
    if z == nil then return rows end
    if z.praemie ~= 0 then rows[#rows + 1] = { text = "hw_pg_bericht_jahr_praemie", betrag = z.praemie, hw = true } end
    if z.gebuehr ~= 0 then rows[#rows + 1] = { text = "hw_pg_bericht_jahr_gebuehr", betrag = z.gebuehr, hw = true } end
    if z.rueck ~= 0 then rows[#rows + 1] = { text = "hw_pg_bericht_jahr_rueck", betrag = z.rueck, hw = true } end
    return rows
end

-- einmalig, sobald ein Programm laeuft, ein Kauf vorgemerkt ist oder die Kultur des Jahres feststeht
function PG.menueAnmelden()
    if PG.menueDa then return true end
    if HW.menu.registerSection("pg", { reiter = "hof", titel = "hw_pg_menu_titel", rows = PG.menueZeilen }) then
        PG.menueDa = true
    end
    return PG.menueDa == true
end

-- ------------------------------------------------------------------ RedTapes eigene Kulturfoerderung stilllegen (P3)

function PG.kulturFoerderungAus()
    local ids = HW.access.env(HW.access.RT, "RTSchemeIds")
    if type(ids) ~= "table" or ids.CROP_PROMOTION == nil or type(HW.rt.override) ~= "function" then return false end
    return HW.rt.override("pg", "RTSchemes", ids.CROP_PROMOTION, "availabilityProbability", 0)
end

-- ------------------------------------------------------------------ Modul-Callbacks

local function onRegister(ctx)
    -- Geld-Arten (vorhandene Statistiken: RedTape und BankCredit geben Steuer- und Bonitaetswirkung vor)
    HW.money.registerKind("pg_praemie", { stat = "schemePayout", leitplanke = "praemie" })      -- steuerfrei, zaehlt bei BC als Einkommen
    HW.money.registerKind("pg_rueckzahlung", { stat = "schemePayout" })                          -- Rueckzahlung P8 (negativ)
    HW.money.registerKind("pg_gebuehr", { stat = "vehicleRunningCost" })                         -- Leihgebuehr P2 (Betriebsausgabe)
    HW.plan.register("pg", { key = "p3_maschine", titel = "hw_pg_plan_p3", optionen = { "ohne", "mit" },
        optionTexte = { ohne = "hw_pg_bericht_ohne", mit = "hw_pg_bericht_mit" }, start = "ohne", vorgabe = "wie_vorjahr" })
    if HW.isServer() then
        local ok, n = PGL.laden()
        HW.log("pg", ok and string.format("Leihliste geladen: %d Eintraege (Paket %s)", n, PGL.paket) or ("Leihliste: " .. tostring(n)))
    end
    local n = PG.registriereAlle()
    HW.log("pg", string.format("%d Programme registriert (%s)", n, HW.isServer() and "Server" or "Client"))
    if not PG.angemeldet then
        PG.angemeldet = true
        HW.vehicles.onBought(function(farmId, vehicle, preis) PG.p8Gekauft(farmId, vehicle, preis) end)
        HW.vehicles.onSold(function(farmId, vehicle, erloes) PG.p8Verkauft(farmId, vehicle, erloes) end)
        HW.due.add("pg", PG.faelligkeiten)
        HW.report.add("pg", PG.jahresBericht)
        -- Der Menue-Abschnitt "Programme" meldet sich erst an, wenn es etwas zu zeigen gibt (PG.menueAnmelden):
        -- so steht kein leerer Abschnitt im Reiter "Mein Hof".
    end
end

local function onStart(ctx)
    if not HW.isServer() then return end
    PGL.pruefe()
    local teile = {}
    for _, p in ipairs(PG.PROGRAMME) do
        if p.art == "test" or p.art == "auflage" then
            teile[#teile + 1] = string.format("%s=%d", p.prog, PGL.anzahl(p.kategorien))
        end
    end
    HW.log("pg", "Gueltige Leihlisten-Eintraege je Programm: " .. table.concat(teile, ", "))
    for _, stufe in ipairs(PGR.STUFEN) do
        HW.log("pg", string.format("Stufe %s: Schlepper %d, Drescher %d, Hackfrucht %d", stufe, PGL.anzahl({ "schlepper" }, stufe),
            PGL.anzahl({ "drescher" }, stufe), PGL.anzahl({ "ruebenroder", "kartoffelroder" }, stufe)))
    end
    PG.registriereAlle()        -- Wahrscheinlichkeiten nach der Pruefung (leere Liste -> 0)
    for _, _ in ipairs(PG.alleAktiven()) do PG.menueAnmelden(); break end
    HW.rt.refresh()
    if HW.settings.isOn("P3") then PG.kulturFoerderungAus() end
end

local function onMonth(ctx, monat)
    if ctx.nachgeholt or HW.state() ~= "normal" then return end
    local mj = HW.monthOfYear(monat)
    if mj == 1 and HW.settings.isOn("P3") then
        local kultur, neu = PG.p3Jahresziehung(HW.yearOf(monat))
        if kultur ~= nil and neu then
            for _, farmId in ipairs(hofIds()) do
                PG.melde(farmId, "wichtig", "hw_pg_msg_kultur_des_jahres", PG.kulturTitel(kultur))
            end
        end
    end
    if HW.settings.isOn("P3") then PG.kulturMaschinenStellen() end
    PG.p8Pflege(monat)
    PG.registriereAlle()        -- Angebotsfenster der Kultur des Jahres (bis Ende des Saatfensters) neu setzen
    HW.net.setState("pg", 0)
    for _, farmId in ipairs(hofIds()) do HW.menu.push(farmId) end
end

local function onHour(ctx)
    if HW.state() ~= "normal" then return end
    for _, a in ipairs(PG.alleAktiven()) do
        if a.prog.art == "auflage" then PG.messeStunden(a.scheme, "test") end
    end
end

local function onSave(xmlFile, key)
    setXMLString(xmlFile, key .. "#daten", HW.codec.encode(PG.s))
end

local function onLoad(xmlFile, key, version)
    local data = HW.codec.decode(getXMLString(xmlFile, key .. "#daten") or "")
    local s = PG.neuerZustand()
    if type(data) == "table" then
        for k, v in pairs(data) do
            if s[k] ~= nil and type(v) == type(s[k]) then s[k] = v end
        end
        if type(s.p3.drawn) ~= "table" then s.p3.drawn = {} end
    end
    PG.s = s
end

local function reconcile(ctx)
    -- laufende Programme ohne Zustand, Zustand ohne Programm, Haltefristen ohne Fahrzeug
    local aktiv = {}
    for _, a in ipairs(PG.alleAktiven()) do
        aktiv[a.scheme.id] = true
        if PG.s.run[a.scheme.id] == nil then
            PG.lauf(a.scheme, a.prog.art)
            HW.log("pg", string.format("reconcile: Programm %s (Hof %s) hatte keinen Zustand - neu angelegt", a.prog.prog, tostring(a.scheme.farmId)))
        end
    end
    for id in pairs(PG.s.run) do
        if not aktiv[id] then
            PG.s.run[id] = nil
            HW.log("pg", "reconcile: Zustand ohne Programm entfernt: " .. tostring(id))
        end
    end
    for farmId, f in pairs(PG.s.farm) do
        for i = #f.p8.halt, 1, -1 do
            local uid = f.p8.halt[i].uid
            local vorhanden = true
            pcall(function()
                if g_currentMission.vehicleSystem ~= nil and g_currentMission.vehicleSystem.getVehicleByUniqueId ~= nil then
                    vorhanden = g_currentMission.vehicleSystem:getVehicleByUniqueId(uid) ~= nil
                end
            end)
            if not vorhanden then
                table.remove(f.p8.halt, i)
                HW.log("pg", string.format("reconcile: Haltefrist ohne Fahrzeug (Hof %s, %s) entfernt", tostring(farmId), tostring(uid)))
            end
        end
    end
end

local function encodeState(farmId)
    local p3 = PG.s.p3
    local t = { kultur = p3.cur or "", jahr = p3.jahr or 0 }
    if farmId ~= 0 then
        local p8 = PG.hof(farmId).p8
        t.halt = #p8.halt
        t.offen = #p8.kaeufe
    end
    return HW.codec.encode(t)
end

local function applyState(farmId, text)
    PG.client = PG.client or {}
    PG.client[farmId] = HW.codec.decode(text)
end

local function onAction(farmId, name, args, isAdmin)
    args = args or {}
    if name == "p8_beantragen" then
        local ok, grund = PG.p8Antrag(farmId, args.uid or args[1])
        if not ok then PG.melde(farmId, "wichtig", grund or "hw_pg_msg_p8_unbekannt") end
        HW.menu.push(farmId)
        return ok
    elseif name == "test" and isAdmin then
        local fall = tostring(args[1])
        if fall == "liste" then
            local zaehler = PGL.pruefe()
            local teile = {}
            for k, v in pairs(zaehler) do teile[#teile + 1] = k .. "=" .. v end
            table.sort(teile)
            HW.log("pg", "hwTest liste: " .. table.concat(teile, ", "))
            return table.concat(teile, ", ")
        elseif fall == "kultur" then
            local kultur = PG.p3Jahresziehung(HW.yearOf())
            return tostring(kultur)
        elseif fall == "stunden" then
            local n = 0
            for _, a in ipairs(PG.alleAktiven()) do
                if a.prog.art == "auflage" then n = n + 1; HW.log("pg", string.format("Stunden %s: %.2f", a.scheme.props.titel or "?", PG.messeStunden(a.scheme, "test"))) end
            end
            return n .. " Auflagen-Tests"
        end
        return "unbekannter Fall (liste, kultur, stunden)"
    end
    return false
end

local function selfTest(ctx)
    local fehlend = {}
    for _, p in ipairs(PG.PROGRAMME) do
        if p.id == nil then fehlend[#fehlend + 1] = p.key
        elseif HW.rt.schemes[p.id] == nil then fehlend[#fehlend + 1] = p.prog end
    end
    if #fehlend > 0 then return false, "nicht registriert: " .. table.concat(fehlend, ", ") end
    if HW.isServer() and not PGL.geladen then return true, "Programme registriert, aber keine Leihliste - P1/P2 ruhen" end
    return true, string.format("%d Programme registriert, %d Leihlisten-Eintraege", #PG.PROGRAMME, #PGL.eintraege)
end

-- Abbau (Stufe 2): Leihfahrzeuge zurueck, laufende und offene Programme aus RedTape entfernen
local function teardown(ctx)
    local ss = PG.schemeSystem()
    if ss ~= nil then
        for _, a in ipairs(PG.alleAktiven()) do
            local sch = a.scheme
            pcall(function() sch:endScheme() end)
            local liste = ss.activeSchemesByFarm[a.farmId]
            for i = #liste, 1, -1 do
                if liste[i] == sch then table.remove(liste, i) end
            end
        end
        for _, offene in pairs(ss.availableSchemes or {}) do
            for i = #offene, 1, -1 do
                if PG.progFuerIndex(offene[i].schemeIndex) ~= nil then table.remove(offene, i) end
            end
        end
    end
    PG.s.run = {}
    HW.log("pg", "Abbau: Programme entfernt (die Kulturfoerderung von RedTape stellt der Kern ueber HW.rt.override wieder her)")
end

HW.registerModule({
    id = "pg",
    bausteine = { "P1", "P2", "P3", "P4", "P8", "P9", "P11" },
    needs = { redTape = true, bankCredit = false },
    saveVersion = 1,
    tests = { "liste", "kultur", "stunden" },
    settings = PG.EINSTELLUNGEN,
    onRegister = onRegister,
    onStart = onStart,
    onMonth = onMonth,
    onHour = onHour,
    onSave = onSave,
    onLoad = onLoad,
    reconcile = reconcile,
    encodeState = encodeState,
    applyState = applyState,
    onAction = onAction,
    selfTest = selfTest,
    teardown = teardown,
})
