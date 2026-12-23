-- btr: 36 Monate am Stueck (neue Vorgaben) mit Versicherung Voll, Schadensfaellen und Kuendigung - Invarianten,
-- und derselbe Lauf mit Speichern/Laden in der Mitte: gleiches Ergebnis.
local MONATE = 36
local farm

-- fester Zufall: eigener Generator, damit zwei Laeufe identisch sind
local function zufall(seed)
    local x = seed
    return function()
        x = (x * 1103515245 + 12345) % 2147483648
        return x / 2147483648
    end
end

local buch

local function haken()
    local book = HW.money.book
    HW.money.book = function(farmId, betrag, art)
        local b = book(farmId, betrag, art)
        buch[#buch + 1] = { farm = farmId, art = art, betrag = b, monat = HW.month() }
        return b
    end
end

local function welt()
    Stub.einfuehrungAus()
    HW.settings.setOn("V4", false)
    g_currentMission.vehicleSystem.vehicles = {}
    Stub.addVehicle(1, "v1", 200000, 0.05)
    Stub.addVehicle(1, "v2", 100000, 0.05)
    Stub.addHusbandry(1, 40)
    farm = g_farmManager:getFarmById(1)
end

local function lauf(speichernNach)
    reloadMod{ neueVorgaben = true }
    Stub.start()
    welt()
    farm.money = 500000
    g_farmManager:getFarmById(2).players = {}
    buch = {}
    haken()
    local rng = zufall(7)
    HWBtr.Vers.rng = rng
    local r = { raten = {}, start = farm.money }
    HW.plan.set(1, "btr_versicherung", "voll")
    for i = 1, MONATE do
        if i == 20 then HW.plan.set(1, "btr_versicherung", "keine") end      -- kuendigen: wirkt zum Laufzeitende
        Stub.nextMonth(1)
        g_messageCenter:publish(MessageType.HOUR_CHANGED)
        local f = HWBtr.Z.farms[1]
        r.raten[#r.raten + 1] = { monat = HW.month(), paket = f.paket, bis = f.vertragBis, praemie = f.jahrespraemie, bezahlt = f.bezahlt }
        if i == speichernNach then
            local geld, periode, jahr = farm.money, g_currentMission.environment.currentPeriod, g_currentMission.environment.currentYear
            local schaden = {}
            for _, v in ipairs(g_currentMission.vehicleSystem.vehicles) do schaden[v.uniqueId] = v.damage end
            Stub.save()
            reloadMod{ neueVorgaben = true, keepFiles = true }
            g_currentMission.environment.currentPeriod, g_currentMission.environment.currentYear = periode, jahr
            Stub.start()
            welt()
            for _, v in ipairs(g_currentMission.vehicleSystem.vehicles) do v.damage = schaden[v.uniqueId] end
            farm.money = geld
            g_farmManager:getFarmById(2).players = {}
            haken()
            HWBtr.Vers.rng = rng
        end
    end
    r.ende = farm.money
    r.buch = buch
    r.log = modLog()
    return r
end

local function pruefen(name, r)
    local summe, praemien, ausz, fremd = 0, 0, 0, 0
    for _, b in ipairs(r.buch) do
        if b.farm == 1 then
            summe = summe + b.betrag
            if b.art == "btr_praemie_masch" or b.art == "btr_praemie_sach" then praemien = praemien - b.betrag end
            if b.art == "btr_auszahlung" then ausz = ausz + b.betrag end
        else
            fremd = fremd + 1
        end
    end
    T.eq(fremd, 0, name .. ": der Hof ohne Mitglieder bekommt keine Buchung")
    T.eq(r.ende, r.start + summe, name .. ": Konto = Start + Buchungen")
    -- je Vertragsjahr genau die Jahrespraemie (nie doppelt, nie mehr)
    local jahre, zahl = {}, 0
    for _, z in ipairs(r.raten) do
        if z.paket ~= "keine" then
            if jahre[z.bis] == nil then zahl = zahl + 1 end
            jahre[z.bis] = z
        end
    end
    local soll = 0
    for _, z in pairs(jahre) do
        T.eq(z.bezahlt, z.praemie, name .. ": Vertragsjahr bis Monat " .. z.bis .. " voll und nur einmal bezahlt")
        soll = soll + z.praemie
    end
    T.eq(praemien, soll, name .. ": Summe aller Raten = Summe der Jahrespraemien")
    T.eq(zahl, 2, name .. ": zwei Vertragsjahre, nach der Kuendigung keines mehr")
    T.eq(r.raten[#r.raten].paket, "keine", name .. ": Kuendigung hat gewirkt")
    T.ok(ausz >= 0, name .. ": Auszahlungen nie negativ")
    T.ok(string.find(r.log, "wirft", 1, true) == nil, name .. ": kein Fehler im Log")
end

local a = lauf(nil)
pruefen("durchgehend", a)
local faelle = 0
for _, b in ipairs(a.buch) do if b.art == "btr_schaden" or b.art == "btr_auszahlung" then faelle = faelle + 1 end end
local b = lauf(17)
pruefen("mit Speichern/Laden", b)
T.eq(b.ende, a.ende, "Speichern/Laden: gleicher Kontostand am Ende")
T.eq(#b.raten, #a.raten, "Speichern/Laden: gleich viele Monate")
T.eq(b.raten[24].bis, a.raten[24].bis, "Speichern/Laden: gleiche Laufzeit")
T.ok(faelle > 0, "im Lauf gab es Schadensfaelle (" .. faelle .. ")")
