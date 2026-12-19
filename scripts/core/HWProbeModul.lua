-- FS25_Hofwirtschaft - Probe-Modul des Kerns (AP7). Gehoert dem Kern.
-- Ein kleines, vollstaendiges Modul gegen den Vertrag - Vorlage fuer Modul-Sitzungen und Pruefstueck fuer Lauf T1.
-- Es meldet sich NUR in Testversionen an (0.x.9y). In einer normalen Version bleiben die IDs 1099 und 1199
-- Platzhalter der Schutzschicht.
-- Was es tut (Baustein K0):
--   * Richtlinie 1099 und Programm 1199 bei RedTape registrieren (ohne Strafe, ohne Fahrzeuge)
--   * jeden Monat je Hof genau EINE Buchung von -100 (vorhandene Statistik vehicleRunningCost) und im
--     Bank-Monat genau EINE von +40 (eigene Statistik hwProbeGutschrift, steuerpflichtig, zaehlt bei BC nicht)
--   * Zaehler je Hof speichern, zum Client senden, im Menue zeigen
--   * Kauf und Verkauf mitzaehlen (HW.vehicles)
--   * Testfaelle: "buchen" (eine Buchung sofort), "wichtig" (eine wichtige Einblendung)

HWProbeModul = { farms = {} }

local P = HWProbeModul
local ID = "probe"

local function farm(farmId)
    local f = P.farms[farmId]
    if f == nil then
        f = { monate = 0, bankMonate = 0, kosten = 0, gutschrift = 0, kaeufe = 0, verkaeufe = 0, pruefungen = 0, letzterMonat = 0 }
        P.farms[farmId] = f
    end
    return f
end

local function realFarms()
    local list = {}
    if g_farmManager == nil then return list end
    for _, f in pairs(g_farmManager.farms or {}) do
        if HW.vehicles.isRealFarm(f.farmId) then list[#list + 1] = f.farmId end
    end
    table.sort(list)
    return list
end

local function push(farmId)
    HW.net.setState(ID, farmId)
    HW.menu.push(farmId)
end

local def = {
    id = ID,
    bausteine = { "K0" },
    needs = { redTape = false, bankCredit = false },
    saveVersion = 1,
    settings = { { "K0", "monatsKosten", 100, 0, 1000 }, { "K0", "bankGutschrift", 40, 0, 1000 } },
    tests = { "buchen", "wichtig" },
}

function def.onRegister(ctx)
    HW.money.registerKind("probe_kosten", { stat = "vehicleRunningCost" })
    HW.money.registerKind("probe_gutschrift", { eigen = true, stat = "hwProbeGutschrift", tax = "einnahme",
        bonitaet = false, textKey = "hw_core_probe_gutschrift" })

    HW.rt.registerPolicy(HWIds.get("KERN_PROBE_RICHTLINIE"), {
        name = "hw_core_probe_richtlinie", description = "hw_core_probe_richtlinie_text",
        report_description = "hw_core_probe_richtlinie_bericht",
        probability = 1, periodicReward = 0, periodicPenalty = 0, evaluationInterval = 1,
        activate = function() end,
        evaluate = function(info, policy, farmId, tier)
            local f = farm(farmId)
            f.pruefungen = f.pruefungen + 1
            return { { cell1 = "Probe", cell2 = "Monat " .. tostring(HW.month()), cell3 = tostring(f.pruefungen) } }
        end,
    })

    local tiers = {}
    local ps = HW.access.env(HW.access.RT, "RTPolicySystem")
    for _, t in pairs(type(ps) == "table" and type(ps.TIER) == "table" and ps.TIER or {}) do tiers[t] = {} end
    HW.rt.registerScheme(HWIds.get("KERN_PROBE_PROGRAMM"), {
        name = "hw_core_probe_programm", description = "hw_core_probe_programm_text",
        report_description = "hw_core_probe_programm_bericht",
        duplicationKey = "HW_KERN_PROBE", tiers = tiers, selectionProbability = 1, availabilityProbability = 1,
        initialise = function() end,
        selected = function() end,
        evaluate = function(info, scheme, tier)
            return { { cell1 = "Probe-Programm", cell2 = "Monat " .. tostring(HW.month()), cell3 = "" } }
        end,
    })

    HW.vehicles.onBought(function(farmId, vehicle, preis)
        farm(farmId).kaeufe = farm(farmId).kaeufe + 1
        HW.log(ID, string.format("Kauf gemeldet: Hof %s, Preis %s", tostring(farmId), tostring(preis)))
        push(farmId)
    end)
    HW.vehicles.onSold(function(farmId, vehicle, erloes)
        farm(farmId).verkaeufe = farm(farmId).verkaeufe + 1
        HW.log(ID, string.format("Verkauf gemeldet: Hof %s, Erloes %s", tostring(farmId), tostring(erloes)))
        push(farmId)
    end)

    HW.due.add(ID, function(farmId)
        return { { monat = HW.month() + 1, text = "hw_core_probe_kosten", betrag = -HW.settings.get("K0", "monatsKosten") } }
    end)
    HW.report.add(ID, function(farmId, jahr)
        local kosten, einnahmen = HW.money.total(farmId, jahr)
        return { { text = "hw_core_probe_kosten", betrag = -kosten, hw = true }, { text = "hw_core_probe_gutschrift", betrag = einnahmen, hw = true } }
    end)
    HW.menu.registerSection(ID, {
        reiter = "uebersicht", titel = "hw_core_probe_titel",
        rows = function(farmId)
            local f = farm(farmId)
            return {
                { "hw_core_probe_monate", f.monate, { monat = f.letzterMonat } },
                { "hw_core_probe_kosten", "", { geld = f.kosten } },
                { "hw_core_probe_gutschrift", f.bankMonate, { geld = f.gutschrift } },
                { "hw_core_probe_fahrzeuge", { key = "hw_core_probe_kv", f.kaeufe, f.verkaeufe }, "" },
                { "hw_core_probe_pruefungen", f.pruefungen, HW.intro("K0") },
            }
        end,
        actions = { { name = "buchen", titel = "hw_core_probe_btn_buchen", admin = true } },
    })
end

function def.onMonth(ctx, monat)
    for _, farmId in ipairs(realFarms()) do
        local f = farm(farmId)
        local booked = HW.money.book(farmId, -HW.settings.get("K0", "monatsKosten"), "probe_kosten")
        f.monate = f.monate + 1
        f.kosten = f.kosten + booked
        f.letzterMonat = monat
        HW.log(ID, string.format("onMonth %d: Hof %d gebucht %d (Lauf %d)", monat, farmId, booked, f.monate))
        push(farmId)
    end
end

function def.onBankMonth(ctx, monat)
    for _, farmId in ipairs(realFarms()) do
        local f = farm(farmId)
        local booked = HW.money.book(farmId, HW.settings.get("K0", "bankGutschrift"), "probe_gutschrift")
        f.bankMonate = f.bankMonate + 1
        f.gutschrift = f.gutschrift + booked
        HW.log(ID, string.format("onBankMonth %d: Hof %d gebucht %d (Lauf %d)", monat, farmId, booked, f.bankMonate))
        push(farmId)
    end
end

local FIELDS = { "monate", "bankMonate", "kosten", "gutschrift", "kaeufe", "verkaeufe", "pruefungen", "letzterMonat" }

function def.onSave(xmlFile, key)
    local ids = {}
    for farmId in pairs(P.farms) do ids[#ids + 1] = farmId end
    table.sort(ids)
    for i, farmId in ipairs(ids) do
        local k = string.format("%s.hof(%d)", key, i - 1)
        setXMLInt(xmlFile, k .. "#farmId", farmId)
        for _, field in ipairs(FIELDS) do setXMLInt(xmlFile, k .. "#" .. field, P.farms[farmId][field]) end
    end
end

function def.onLoad(xmlFile, key, version)
    P.farms = {}
    local i = 0
    while true do
        local k = string.format("%s.hof(%d)", key, i)
        if not hasXMLProperty(xmlFile, k) then break end
        local farmId = getXMLInt(xmlFile, k .. "#farmId")
        if farmId ~= nil then
            local f = farm(farmId)
            for _, field in ipairs(FIELDS) do f[field] = getXMLInt(xmlFile, k .. "#" .. field) or 0 end
        end
        i = i + 1
    end
end

-- Waisen: Zaehler fuer Hoefe, die es nicht mehr gibt, werden verworfen und geloggt
function def.reconcile(ctx)
    local known = {}
    for _, farmId in ipairs(realFarms()) do known[farmId] = true end
    for farmId in pairs(P.farms) do
        if not known[farmId] then
            HW.log(ID, "reconcile: Zaehler fuer unbekannten Hof " .. tostring(farmId) .. " verworfen")
            P.farms[farmId] = nil
        end
    end
end

function def.onStart(ctx)
    if ctx.isServer then
        for _, farmId in ipairs(realFarms()) do HW.net.setState(ID, farmId) end
    end
    HW.log(ID, string.format("Probe-Modul bereit (%s), Richtlinie %d, Programm %d", ctx.isServer and "Server" or "Client",
        HWIds.get("KERN_PROBE_RICHTLINIE"), HWIds.get("KERN_PROBE_PROGRAMM")))
end

function def.encodeState(farmId)
    if farmId == 0 then return HW.codec.encode({}) end
    return HW.codec.encode(farm(farmId))
end

function def.applyState(farmId, text)
    local data = HW.codec.decode(text)
    if type(data) == "table" then P.farms[farmId] = data end
end

function def.onAction(farmId, name, args, isAdmin)
    if not isAdmin or not HW.vehicles.isRealFarm(farmId) then return false end
    local fall = name == "test" and tostring(args[1]) or name
    if fall == "buchen" then
        local booked = HW.money.book(farmId, -HW.settings.get("K0", "monatsKosten"), "probe_kosten")
        farm(farmId).kosten = farm(farmId).kosten + booked
        push(farmId)
        return "gebucht " .. tostring(booked)
    elseif fall == "wichtig" then
        HW.notify(farmId, "wichtig", "hw_core_probe_wichtig", HW.month())
        return "Einblendung gesendet"
    end
    return false
end

function def.selfTest(ctx)
    local missing = {}
    if HW.money.findType("vehicleRunningCost") == nil then missing[#missing + 1] = "MoneyType vehicleRunningCost" end
    if HW.money.findType("hwProbeGutschrift") == nil then missing[#missing + 1] = "MoneyType hwProbeGutschrift" end
    if HW.access.present(HW.access.RT) then
        local policies = HW.access.env(HW.access.RT, "RTPolicies")
        if type(policies) ~= "table" or rawget(policies, 1099) == nil or rawget(policies, 1099).hwPlaceholder then
            missing[#missing + 1] = "Richtlinie 1099"
        end
        if not HW.monthRun.rtHooked then missing[#missing + 1] = "Monats-Haken RedTape" end
    end
    if HW.access.present(HW.access.BC) and not HW.monthRun.bcHooked then missing[#missing + 1] = "Monats-Haken BankCredit" end
    if ctx.isServer and not HW.vehicles.hooked then missing[#missing + 1] = "Kauf/Verkauf-Haken" end
    if #missing > 0 then return false, "fehlt: " .. table.concat(missing, ", ") end
    return true, "alles da"
end

function def.teardown(ctx)
    P.farms = {}
end

if HW.isTestVersion() then
    HW.registerModule(def)
end
P.def = def
