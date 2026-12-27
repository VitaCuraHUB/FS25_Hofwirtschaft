-- Amt: 36 Monate am Stueck mit Invarianten (Vorauszahlungen, September-Abbuchung, Steuerberater, Zuschuesse,
-- Meldungen) - einmal durchgehend und einmal mit Speichern/Laden in der Mitte: gleiches Ergebnis.
local START, ENDE = 39, 75          -- Maerz Jahr 3 bis Maerz Jahr 6
local conn, welt

local function farm(id) return g_farmManager:getFarmById(id) end
local function ts() return g_currentMission.RedTape.TaxSystem end
local function grants() return g_currentMission.RedTape.GrantSystem.grants end

local function monatsPosten(m)
    local moy = ((m - 1) % 12) + 1
    for _, id in ipairs({ 1, 2 }) do
        if moy == 8 or moy == 9 or moy == 10 then Stub.amt.item(id, m, "harvestIncome", 80000) end
        Stub.amt.item(id, m, "vehicleRunningCost", -6000)
    end
    Stub.amt.item(14, m, "harvestIncome", 50000)       -- Rundgang-Hof des Spiels: RedTape rechnet ihn mit (ab-01)
end

-- der Rundgang-Hof des Spiels (Nummer 14): RedTape bucht auch bei ihm, die Mod nicht
local function hof14()
    local f = Farm.new(14, 100000)
    g_farmManager.farms[#g_farmManager.farms + 1] = f
    g_farmManager.farmIdToFarm[14] = f
end

local function setup()
    reloadMod{}
    Stub.start()
    Stub.amt.useLoop()
    Stub.amt.endIntro()
    Stub.amt.alteRegel()
    Stub.amt.setMonth(START)
    Stub.amt.setLand(1, 8)
    Stub.amt.tier = 4
    farm(1).money = 500000
    farm(2).money = 500000
    farm(2).players = {}                -- Hof ohne Mitglieder
    hof14()
    -- Steuerjahr 2 mit Gewinn: so gibt es schon im ersten Jahr Vorauszahlungen
    Stub.amt.item(1, 30, "harvestIncome", 200000)
    Stub.amt.item(1, 31, "vehicleRunningCost", -50000)
    conn = Stub.newConnection(1, false)
    welt = { bezahlt = {}, erstattet = {}, gebucht = {}, steuer = {}, gebuehren = 0, berater = 0, start = 500000 }
    local book = HW.money.book
    HW.money.book = function(farmId, betrag, art)
        local b = book(farmId, betrag, art)
        welt.gebucht[#welt.gebucht + 1] = { farm = farmId, art = art, betrag = b, monat = HW.month() }
        return b
    end
end

local function summe(farmId, art, von, bis)
    local n = 0
    for _, g in ipairs(welt.gebucht) do
        if g.farm == farmId and (art == nil or g.art == art) and (von == nil or (g.monat >= von and g.monat <= bis)) then n = n + g.betrag end
    end
    return n
end

local function schritt()
    local m = HW.month() + 1
    monatsPosten(m - 1)
    local moy = ((m - 1) % 12) + 1
    Stub.nextMonth(1)
    if moy == 9 then
        for _, st in ipairs(ts().taxStatements) do
            if st.farmId == 1 then
                local jahr = HW.amt.rules.statementTaxYear(st.month)
                local v = (HW.amt.S.vz[1] or {})[jahr]
                welt.steuer[#welt.steuer + 1] = { jahr = jahr, bescheid = st.totalTax, abgebucht = st.amountPaid or 0,
                    voraus = v and v.summe or 0, erstattet = summe(1, "amt_erstattung", m, m) }
            end
        end
    end
    g_messageCenter:publish(MessageType.HOUR_CHANGED)
    if moy == 2 and m < 72 then
        local ev = Stub.RT.RTGrantApplicationEvent.new(1, "buildings/halle.xml", 120000, "G" .. m)
        ev:run(conn)
        welt.gebuehren = welt.gebuehren + 1
    end
end

local function lauf(speichernBei)
    setup()
    HW.plan.set(1, "steuerberater", "ja")
    while HW.month() < ENDE do
        schritt()
        if HW.month() == speichernBei then
            local S0 = { grants = grants(), lineItems = ts().lineItems, statements = ts().taxStatements, farms = ts().farms,
                verlust = ts().lossRollover, geld1 = farm(1).money, geld2 = farm(2).money,
                periode = g_currentMission.environment.currentPeriod, jahr = g_currentMission.environment.currentYear,
                welt = welt }
            Stub.save()
            reloadMod{ keepFiles = true }
            Stub.start()
            Stub.amt.alteRegel()
            Stub.amt.useLoop()
            Stub.amt.setLand(1, 8)
            Stub.amt.tier = 4
            g_currentMission.environment.currentPeriod, g_currentMission.environment.currentYear = S0.periode, S0.jahr
            local t = ts()
            for k in pairs(grants()) do grants()[k] = nil end
            for k, v in pairs(S0.grants) do grants()[k] = v end
            t.lineItems, t.taxStatements, t.farms, t.lossRollover = S0.lineItems, S0.statements, S0.farms, S0.verlust
            farm(1).money, farm(2).money = S0.geld1, S0.geld2
            farm(2).players = {}
            hof14()
            conn = Stub.newConnection(1, false)
            welt = S0.welt
            local book = HW.money.book
            HW.money.book = function(farmId, betrag, art)
                local b = book(farmId, betrag, art)
                welt.gebucht[#welt.gebucht + 1] = { farm = farmId, art = art, betrag = b, monat = HW.month() }
                return b
            end
        end
    end
    local bild = { geld = farm(1).money, vz = {}, berater = HW.amt.S.berater[1] and HW.amt.S.berater[1].jahr or 0, steuer = welt.steuer,
        offen = 0 }
    for jahr, v in pairs(HW.amt.S.vz[1] or {}) do bild.vz[#bild.vz + 1] = jahr .. ":" .. v.summe .. ":" .. tostring(v.abgerechnet) end
    table.sort(bild.vz)
    bild.vz = table.concat(bild.vz, "|")
    for _ in pairs(grants()) do bild.offen = bild.offen + 1 end
    return bild
end

local function pruefen(name, bild)
    -- jeder September: Vorauszahlungen + Abbuchung - Erstattung = Bescheid
    T.ok(#welt.steuer >= 3, name .. ": drei September mit Bescheid (" .. #welt.steuer .. ")")
    local mitVoraus = 0
    for _, s in ipairs(welt.steuer) do
        T.eq(s.voraus + s.abgebucht - s.erstattet, s.bescheid, name .. ": Jahr " .. s.jahr .. ": voraus " .. s.voraus
            .. " + Abbuchung " .. s.abgebucht .. " - Erstattung " .. s.erstattet .. " = Bescheid")
        if s.voraus > 0 then mitVoraus = mitVoraus + 1 end
    end
    T.ok(mitVoraus >= 2, name .. ": mindestens zwei Jahre mit angerechneten Vorauszahlungen (" .. mitVoraus .. ")")
    -- Konto: jede Veraenderung ist erklaert
    local abgebucht = 0
    for _, s in ipairs(welt.steuer) do abgebucht = abgebucht + s.abgebucht end
    T.eq(bild.geld, welt.start + summe(1) - abgebucht - welt.gebuehren * 500, name .. ": Kontostand = Start + Buchungen - Steuer - Gebuehren")
    -- Steuerberater: genau einmal je Januar, nie doppelt
    T.eq(summe(1, "amt_berater"), -3 * 1200, name .. ": dreimal Honorar (Januar Jahr 4, 5, 6)")
    -- der Rundgang-Hof und der Hof ohne Mitglieder zahlen nichts
    T.eq(summe(14), 0, name .. ": Rundgang-Hof: keine Buchung"); T.eq(summe(2), 0, name .. ": Hof ohne Mitglieder: keine Buchung")
    T.eq(HW.amt.S.vz[14], nil, name .. ": kein Stand fuer Hof 14"); T.eq(HW.amt.S.vz[2], nil, name .. ": kein Stand fuer den leeren Hof")
    -- keine Fenster, keine roten Einblendungen; keine Fehler im Log
    local laut = {}
    for _, p in ipairs(conn.sent) do
        if p.className == "HWNoticeEvent" and (p.event.stufe == "wichtig" or p.event.stufe == "fenster") then laut[#laut + 1] = p.event.textKey end
    end
    T.eq(table.concat(laut, ","), "", name .. ": keine Fenster/rote Einblendung aus dem Amt")
    T.ok(not T.logHas("wirft"), name .. ": kein Fehler im Log")
    T.ok(bild.offen <= 2, name .. ": Zuschuesse bleiben nicht liegen")
end

local a = lauf(nil)
pruefen("durchgehend", a)
local b = lauf(57)
pruefen("mit Speichern/Laden in Monat 57", b)
T.eq(b.geld, a.geld, "Speichern/Laden: gleicher Kontostand am Ende")
T.eq(b.vz, a.vz, "Speichern/Laden: gleiche Vorauszahlungen")
T.eq(b.berater, a.berater, "Speichern/Laden: gleicher Berater-Stand")
T.eq(#b.steuer, #a.steuer, "Speichern/Laden: gleich viele Bescheide")
