-- FS25_Hofwirtschaft - Programme (Modul 2), Kuerzel "pg".
-- Eintrag aus modDesc.xml (Stub des Kerns, hier gefuellt). Weitere Dateien: scripts/programme/PG*.lua
--   PGRechnen.lua   reine Rechenlogik (offline getestet)
--   PGLeihe.lua     Leihmaschinen aus dem Haendlerbestand (nur Server)
--   PGLogik.lua     Laufzeit: Annahme, Monatslauf, Kauf, P3/P4/P8/P9/P11
--   PGProgramme.lua Katalog der Programme und ihre RedTape-Eintraege
--   PGKarten.lua    Karten und Aktionen der Seite "Foerderung" (Server)
--   PGSeite.lua     die Seite (Spieler-PC), PGRedTape.lua blendet Red Tapes Unterseiten aus
-- Regeln: MODULE-ANLEITUNG.md. Alles hier ist im Spiel UNGETESTET.
-- Nur ASCII (Umlaute stehen in l10n/parts/pg_*.xml).

HW.include("btr", "HWPreis.lua")        -- gemeinsame Rundung mit Preisniveau
HW.include("pg", "PGRechnen.lua")
HW.include("pg", "PGLeihe.lua")
HW.include("pg", "PGLogik.lua")
HW.include("pg", "PGAufgaben.lua")
HW.include("pg", "PGLeihbuch.lua")
HW.include("pg", "PGProgramme.lua")
HW.include("pg", "PGKarten.lua")          -- Karten der Seite "Foerderung" (Server)
HW.include("pg", "PGRedTape.lua")         -- Red Tapes Unterseiten ausblenden (Spieler-PC)
HW.include("pg", "PGSeite.lua")           -- die Seite "Foerderung" (Spieler-PC)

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

-- menueKultur und menueZuschuss sind seit 1.6.0 nicht mehr im Menue angemeldet (Seite "Foerderung": PGKarten.lua);
-- sie bleiben als Datenquelle mit ihren Tests.

-- Kultur des Jahres: Frucht, Stand des Hofs, wie man mitmacht
function PG.menueKultur(farmId)
    if not HW.settings.isOn("P3") then return {} end
    local cur = PG.s.p3.jahr == HW.yearOf() and PG.s.p3.cur or nil
    if cur == nil then return { { "hw_pg_menu_kultur_noch" } } end
    local stand, maschine = nil, nil
    for _, a in ipairs(PG.aktive(farmId)) do
        if a.prog.art == "kultur" and a.scheme.props.fruitType == cur then
            stand = a.scheme.props.mit == "1" and "hw_pg_bericht_mit" or "hw_pg_bericht_ohne"
            if a.scheme.props.mit == "1" then maschine = PG.maschineStand(a.scheme) end
        end
    end
    local offen = HW.monthOfYear() <= PG.kulturInfo(cur).saatEnde
    local rows = {
        { "hw_pg_bericht_kultur", PG.kulturKey(cur) },
        { "hw_pg_menu_teilnahme", stand or (offen and "hw_pg_menu_offen" or "hw_pg_menu_vorbei"), farbe = stand ~= nil and "gut" or nil },
    }
    local ha, soll = PG.kulturFlaeche(farmId, cur), PG.cfg("P3", "minHa")
    rows[#rows + 1] = { "hw_pg_menu_kultur_flaeche", { key = "hw_pg_menu_kultur_flaeche_wert", PGR.komma(ha), PGR.zahl(soll) },
        farbe = ha + 1e-9 >= soll and "gut" or "warnung" }
    if maschine ~= nil then rows[#rows + 1] = { "hw_pg_menu_kultur_maschine", maschine } end
    rows[#rows + 1] = { "hw_pg_menu_kultur_info" }
    return rows
end

-- Wo ist die Leihmaschine, wann kommt sie?
function PG.maschineStand(scheme)
    local run = PG.s.run[scheme.id]
    if run ~= nil and run.gestellt then return "hw_pg_menu_masch_da" end
    local kultur = scheme.props.fruitType
    if PG.ernteLaeuft(kultur) then return "hw_pg_menu_masch_bald" end
    local mj, ernte = HW.monthOfYear(), PG.kulturInfo(kultur).ernte
    if mj >= ernte then return "hw_pg_menu_masch_spaet" end
    return { key = "hw_pg_menu_masch_kommt", { monat = HW.month() + ernte - mj } }
end

-- Satz auf der Wahlseite im Hofmanagement (Server und Spieler-PC)
function PG.planWann(farmId)
    local cur = PG.s.p3.cur
    if not HW.isServer() then
        local c = PG.client ~= nil and (PG.client[farmId] or PG.client[0]) or nil
        cur = c ~= nil and c.kultur or nil
    end
    if cur == nil or cur == "" then return "hw_pg_plan_p3_wann_allg" end
    return { key = "hw_pg_plan_p3_wann", PG.ernteName(cur) }
end

-- je gekaufter Maschine ein eigener Eintrag mit Knopf "Zuschuss beantragen"
function PG.menueZuschuss(farmId)
    if not HW.settings.isOn("P8") then return {} end
    local rows = {}
    for _, k in ipairs(PG.hof(farmId).p8.kaeufe) do
      if not PG.p8Weg(farmId, k.uid) then
        local z = PG.p8Betrag(k)
        local ende = k.monat + PG.p8Frist(k) - 1
        local info = { key = "hw_pg_menu_p8_antrag_info", { geld = z }, { monat = ende } }
        if ende <= HW.month() then info = { key = "hw_pg_menu_p8_antrag_letzter", { geld = z } } end
        rows[#rows + 1] = { k.name, { geld = z }, info, eintrag = true,
            aktion = "p8_beantragen", aktionTitel = "hw_pg_btn_zuschuss", args = { k.uid }, confirm = true,
            folge = { key = "hw_pg_p8_folge_kurz", PG.monate(PG.p8Halt(k)) } }
      end
    end
    if #rows == 0 then rows[1] = { "hw_pg_menu_p8_leer" } end
    return rows
end

local function zuschussText()
    return { key = "hw_amtf_p8_seite", PG.cfg("P8", "prozent"), { geld = PGR.mal(PG.cfg("P8", "max"), HW.index()) } }
end

-- Dauertest mit Auflage, die mit diesem Monat endet und noch nicht erfuellt ist (in der Einfuehrung kostet es nichts)
function PG.offenAuflage(sch, prog, run, ende)
    if prog.art ~= "auflage" or HW.intro("P2") or PG.istNeu(sch) then return nil end
    local monate = tonumber(sch.props.monate) or 1
    local ist = run ~= nil and run.stunden or 0
    if PG.p2Fertig(sch, ist, monate) then return nil end
    local rest = math.max(0, PG.p2Soll(sch, monate) - ist)
    local text = { key = "hw_pg_offen_auflage", sch.props.titel or "", PGR.komma(rest) }
    if rest < 1 - 1e-9 then text = { key = "hw_pg_offen_auflage_min", sch.props.titel or "", tostring(math.ceil(rest * 60 - 1e-6)) } end
    return { bis = ende - 1, text = text,
        folge = "hw_pg_offen_auflage_folge", ort = "hw_pgs_ort_laeuft" }
end

function PG.faelligkeiten(farmId)
    local rows = {}
    for _, a in ipairs(PG.aktive(farmId)) do
        local sch, prog = a.scheme, a.prog
        local ende = tonumber(sch.props.endMonth)
        if ende ~= nil and (prog.art == "test" or prog.art == "auflage" or (prog.art == "kultur" and sch.props.mit == "1")) then
            local run = PG.s.run[sch.id]
            local preis = PG.preisJetzt(sch, prog, run)
            rows[#rows + 1] = { monat = ende, text = { key = "hw_pg_due_abholung", sch.props.titel or "", { geld = preis } }, betrag = 0,
                offen = PG.offenAuflage(sch, prog, run, ende) }
        elseif ende ~= nil and prog.art == "bluehstreifen" then
            rows[#rows + 1] = { monat = ende, text = "hw_pg_due_bluehstreifen", betrag = 0 }
        end
    end
    local p8 = PG.hof(farmId).p8
    for _, h in ipairs(p8.halt) do
        rows[#rows + 1] = { monat = h.bis, text = { key = "hw_pg_due_haltefrist", h.name }, betrag = 0 }
    end
    local frei = HW.settings.isOn("P8") and PGR.p8JahrFrei(p8.jahr, HW.yearOf())     -- nur ein Zuschuss im Jahr
    for _, k in ipairs(p8.kaeufe) do
        local bis = k.monat + PG.p8Frist(k) - 1
        local offen = nil
        if frei and PGR.p8AntragOffen(k.monat, HW.month(), PG.p8Frist(k)) and not PG.p8Weg(farmId, k.uid)
            and PG.praemieRest(farmId) > 0 then
            local z = math.min(PG.p8Betrag(k), PG.praemieRest(farmId))
            offen = { bis = bis, art = "zuschuss", betrag = z, text = { key = "hw_pg_offen_zuschuss", k.name, { geld = z } },
                folge = "hw_pg_offen_zuschuss_folge", ort = "hw_pgs_ort_zuschuss" }
        end
        rows[#rows + 1] = { monat = bis, text = { key = "hw_pg_due_p8_antrag", k.name }, betrag = 0, offen = offen }
    end
    return rows
end

-- ein kurzer Verweis auf "Mein Hof"; alles Weitere steht auf der Seite "Foerderung"
function PG.menueVerweis()
    return { { "hw_pgs_verweis" } }
end

function PG.menueAnmelden()
    HW.menu.registerSection("pg", { key = "pg:foerderung", reiter = "hof", titel = "hw_pgs_titel", rows = PG.menueVerweis,
        seite = "hwFoerderFrame", reihenfolge = 10 })
end

-- ------------------------------------------------------------------ Praemien-Deckel fuer RedTapes eigene Auszahlungen

-- was in diesem Jahr an Praemien noch gebucht werden darf (derselbe Topf wie HW.money.book mit leitplanke "praemie")
function PG.praemieRest(farmId)
    local max = HW.settings.get("core", "praemienJahrMax") or 0
    local used = ((HW.money.deckel[farmId] or {})[HW.yearOf()] or {}).praemie or 0
    return math.max(0, max - used)
end

local function praemieZaehlen(farmId, betrag)
    local jahr = HW.yearOf()
    HW.money.deckel[farmId] = HW.money.deckel[farmId] or {}
    HW.money.deckel[farmId][jahr] = HW.money.deckel[farmId][jahr] or {}
    HW.money.deckel[farmId][jahr].praemie = (HW.money.deckel[farmId][jahr].praemie or 0) + betrag
end

-- RedTape zahlt seine Programm-Praemien ueber RTSchemePayoutEvent (nicht ueber addMoney): dort deckeln
function PG.deckelHaken()
    local ev = HW.access.env(HW.access.RT, "RTSchemePayoutEvent")
    if type(ev) ~= "table" then return false end
    return HW.hooks.wrap(ev, "run", "pg", function(orig, self, ...)
        if HW.isServer() and HW.isModuleOn("pg") and type(self.amount) == "number" and self.amount > 0
            and HW.vehicles.isRealFarm(self.farmId) then
            local rest = PG.praemieRest(self.farmId)
            if rest <= 0 then
                HW.log("pg", string.format("Praemien-Deckel erreicht: Hof %s, %d nicht ausgezahlt", tostring(self.farmId), PGR.runden(self.amount)))
                HW.notify(self.farmId, "still", "hw_pg_msg_deckel")
                return
            end
            if self.amount > rest then self.amount = rest end
            praemieZaehlen(self.farmId, self.amount)
        end
        return orig(self, ...)
    end, { label = "RTSchemePayoutEvent.run" })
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
        optionTexte = { ohne = "hw_pg_bericht_ohne", mit = "hw_pg_bericht_mit" }, start = "ohne", vorgabe = "wie_vorjahr",
        beschreibung = PG.planWann,
        folge = function() return { key = "hw_pg_plan_p3_folge", PG.cfg("P3", "mitMaschineProzent") } end })
    PG.meldungHaken()
    PG.anmeldeHaken()
    PG.schemeHaken()
    local n = PG.registriereAlle()
    HW.log("pg", string.format("%d Programme registriert (%s)", n, HW.isServer() and "Server" or "Client"))
    if not PG.angemeldet then
        PG.angemeldet = true
        HW.vehicles.onBought(function(farmId, vehicle, preis)
            PG.p8Gekauft(farmId, vehicle, preis)
            PG.senden(farmId)
        end)
        HW.vehicles.onSold(function(farmId, vehicle, erloes)
            PG.p8Verkauft(farmId, vehicle, erloes)
            PG.senden(farmId)
        end)
        PG.bankHaken()
        HW.due.add("pg", PG.faelligkeiten)
    end
    PG.menueAnmelden()
end

local function onStart(ctx)
    if not HW.isServer() then return end
    local ok, n = PGL.laden()
    if ok then
        local b = PGL.bericht or {}
        HW.log("pg", string.format("Leihmaschinen aus dem Haendler: %d (geprueft %d, ohne Preis %d, ohne Motor %d, ohne Vorsatz %d, doppelt %d)",
            n, b.geprueft or 0, b.ohnePreis or 0, b.keinMotor or 0, b.ohnePartner or 0, b.doppelt or 0))
    else
        HW.log("pg", "Leihmaschinen: " .. tostring(n))
    end
    local teile = {}
    for _, p in ipairs(PG.PROGRAMME) do
        if p.art == "test" or p.art == "auflage" then
            teile[#teile + 1] = string.format("%s=%d", p.prog, PGL.anzahl(p.kategorien))
        end
    end
    HW.log("pg", "Leihmaschinen je Programm: " .. table.concat(teile, ", "))
    for _, stufe in ipairs(PGR.STUFEN) do
        HW.log("pg", string.format("Stufe %s: Schlepper %d, Drescher %d, Hackfrucht %d", stufe, PGL.anzahl({ "schlepper" }, stufe),
            PGL.anzahl({ "drescher" }, stufe), PGL.anzahl({ "ruebenroder", "kartoffelroder" }, stufe)))
    end
    PG.registriereAlle()        -- Wahrscheinlichkeiten nach dem Aufbau der Liste (leere Kategorie -> 0)
    HW.rt.refresh()
    PG.angeboteAuffrischen()
    for _, a in ipairs(PG.alleAktiven()) do PG.fahrzeugeNachladen(a.scheme) end
    PG.leihbuchStart()
    HW.money.onCharge("pg", "purchaseFuel", PG.dieselBuchen)
    HW.money.onCharge("pg", "other", PG.dieselBuchen)          -- Zapfsaeulen buchen als "other" (finance_purchaseFuel)
    PG.deckelHaken()
    PG.klickHaken()
    if HW.settings.isOn("P3") then PG.kulturFoerderungAus() end
end

local function onMonth(ctx, monat)
    if ctx.nachgeholt or HW.state() ~= "normal" then return end
    if HW.settings.isOn("P3") then
        -- auch wenn der Januar verpasst wurde: fehlt die Ziehung fuer dieses Jahr, jetzt nachholen
        local jahr = HW.yearOf(monat)
        local kultur = PG.p3Jahresziehung(jahr)
        if kultur ~= nil and PG.s.p3.gemeldet ~= jahr then
            PG.s.p3.gemeldet = jahr
            for _, farmId in ipairs(hofIds()) do
                PG.melde(farmId, "sammel", "hw_pg_msg_kultur_des_jahres", PG.kulturKey(kultur))
            end
        end
    end
    if HW.settings.isOn("P3") then PG.kulturMaschinenStellen("sammel") end
    PG.p8Pflege(monat)
    PG.leihbuchMonat(monat)
    PG.registriereAlle()        -- Angebotsfenster der Kultur des Jahres (bis Ende des Saatfensters) neu setzen
    HW.net.setState("pg", 0)
    for _, farmId in ipairs(hofIds()) do
        HW.net.setState("pg", farmId)
        HW.menu.push(farmId)
    end
end

-- Amt und Bank rechnen nach uns (Zusagen verfallen, Konto aendert sich): die Karten danach noch einmal
local function onMonthEnd()
    for _, farmId in ipairs(hofIds()) do HW.net.setState("pg", farmId) end     -- nur bei Aenderung wird gesendet
end

local function onHour(ctx)
    if HW.state() ~= "normal" then return end
    for _, a in ipairs(PG.alleAktiven()) do
        PG.fahrzeugeNachladen(a.scheme)
        if a.prog.art == "auflage" and not PG.istNeu(a.scheme) then PG.messeStunden(a.scheme, "test") end
    end
    PG.leihbuchStunde()
    -- angenommen, aber noch nicht gestellt, und die Ernte laeuft (auch nach dem Laden)
    if HW.settings.isOn("P3") then PG.kulturMaschinenStellen("hinweis", true) end
    for _, farmId in ipairs(hofIds()) do HW.net.setState("pg", farmId) end     -- nur bei Aenderung wird gesendet
end

local function onSave(xmlFile, key)
    PG.leihbuchSichern()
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
        if s.p3.gemeldet == nil then s.p3.gemeldet = s.p3.jahr end     -- Stand 0.4.x: schon angekuendigt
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

-- S: Zustand eines Hofs (mit den Karten) neu senden; unveraendert wird nichts gesendet
function PG.senden(farmId)
    if HW.isServer() and farmId ~= nil and HW.vehicles.isRealFarm(farmId) and HW.state() == "normal" then
        HW.net.setState("pg", farmId)
    end
end

local function encodeState(farmId)
    local p3 = PG.s.p3
    local t = { kultur = p3.cur or "", jahr = p3.jahr or 0 }
    if farmId ~= 0 then
        local p8 = PG.hof(farmId).p8
        t.halt = #p8.halt
        t.offen = #p8.kaeufe
        for _, a in ipairs(PG.aktive(farmId)) do
            if a.prog.art == "kultur" and a.scheme.props.mit == "1" then
                local geliefert, erfuellt = PG.kulturStandKauf(a.scheme)
                t.masch = geliefert and 1 or 0
                if erfuellt ~= nil then t.erf = erfuellt and 1 or 0 end
            end
        end
    end
    PG.zustandSchreiben(t, farmId)
    if farmId ~= 0 then
        local ok, karten = pcall(PG.karten, farmId)
        if ok then
            t.karten = karten
        else
            HW.warnOnce("pgs:karten", "Foerderkarten: " .. tostring(karten))
            t.karten = {}
        end
    end
    return HW.codec.encode(t)
end

local function applyState(farmId, text)
    PG.client = PG.client or {}
    PG.client[farmId] = HW.codec.decode(text)
    PG.zustandLesen(PG.client[farmId], farmId)
    HWFoerder.onKarten(farmId)
end

local function onAction(farmId, name, args, isAdmin, connection)
    args = args or {}
    if name == "oeffnen" then           -- die Seite "Foerderung" ist offen: Stand frisch rechnen
        PG.senden(farmId)
        return true
    elseif name == "annehmen" or name == "kaufen" or name == "zurueckgeben" or name == "beenden" then
        local ok = PG.seitenAktion(farmId, name, args.id, connection)
        PG.senden(farmId)
        HW.menu.push(farmId)
        return ok
    elseif name == "p8_beantragen" then
        -- die Karte heisst "p8:<uid>"; p8Antrag prueft Hof, Frist und Besitz selbst
        local uid = args.id ~= nil and string.match(tostring(args.id), "^p8:(.+)$") or args.uid or args[1]
        local ok, grund = PG.p8Antrag(farmId, uid, connection)
        if not ok then PG.antwort(connection, farmId, grund or "hw_pg_msg_p8_unbekannt") end
        PG.senden(farmId)
        HW.menu.push(farmId)
        return ok
    elseif name == "test" and isAdmin then
        local fall = tostring(args[1])
        if fall == "liste" then
            PGL.laden()
            local zaehler = PGL.zaehler or {}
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
    if HW.isServer() and not PGL.geladen then return true, "Programme registriert, aber keine Leihmaschine im Haendler - P1/P2 ruhen" end
    return true, string.format("%d Programme registriert, %d Leihmaschinen", #PG.PROGRAMME, #PGL.eintraege)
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
    onMonthEnd = onMonthEnd,
    onHour = onHour,
    onSave = onSave,
    onFarmDeleted = function(farmId) PG.hofGeloescht(farmId) end,
    onLoad = onLoad,
    reconcile = reconcile,
    encodeState = encodeState,
    applyState = applyState,
    onAction = onAction,
    selfTest = selfTest,
    teardown = teardown,
})
