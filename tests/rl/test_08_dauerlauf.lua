-- Modul 1 (rl): 36 Monate mit allen Richtlinien, wechselnder Bewirtschaftung, Neustart in der Mitte - Invarianten
local C
local function setup(o)
    o = o or {}
    o.rl = true
    reloadMod(o)
end
local fehler = {}
local function inv(ok, text) if not ok then fehler[#fehler + 1] = text .. " (Monat " .. HW.month() .. ")" end end

local function welt()
    Stub.rl.addAcker(1, 1, 30, {}, {})
    Stub.rl.addAcker(1, 2, 12, {}, {})
    Stub.rl.addAcker(1, 3, 6, {}, {})
    Stub.rl.addStall(1, 20)
    Stub.rl.addFahrzeug(1, "a", "Traktor", 150000, 0.1)
    Stub.rl.addFahrzeug(1, "b", "Drescher", 300000, 0.1)
    Stub.rl.addFahrzeug(2, "c", "Traktor 2", 90000, 0.9)
    Stub.rl.addAcker(2, 4, 10, {}, {})
end
local felder = {}
local function monat()
    local m = HW.month()
    local jahr = math.floor((m - 1) / 12)
    local kal = ((m - 1) % 12) + 1
    local arten = (jahr % 2 == 0) and { "WHEAT", "BARLEY", "CANOLA" } or { "MAIZE", "MAIZE", "MAIZE" }
    for nr = 1, 4 do
        local data = felder[nr]
        data.fruitHistory[m] = { name = arten[((nr - 1) % 3) + 1], growthState = 4 }
        local frucht = (kal >= 10 or kal <= 2) and (jahr % 2 == 0 and arten[((nr - 1) % 3) + 1] or nil) or arten[((nr - 1) % 3) + 1]
        Stub.rl.setzeFrucht(nr, frucht, 4)
    end
    -- Schaden waechst, Werkstatt nur jedes zweite Jahr
    for _, v in ipairs(g_currentMission.vehicleSystem.vehicles) do
        v.damage = math.min(1, v.damage + 0.07)
        if kal == 12 and jahr % 2 == 0 then v.damage = 0.05 end
    end
end

setup()
welt()
for nr = 1, 4 do felder[nr] = Stub.rl.farmland[nr] end
Stub.start()
Stub.rl.keineEinfuehrung()
for i = 1, 36 do
    monat()
    if i == 19 then
        -- Neustart mitten im Lauf: Zustand aus dem Spielstand
        local merk = { v = HW.rl.state.verstoss[1].R3 or 0, b = HW.rl.state.bussgeld[1] }
        local stand = HW.month()
        Stub.save()
        local alteFelder = felder
        setup({ keepFiles = true })
        welt()
        for nr = 1, 4 do
            for m, e in pairs(alteFelder[nr].fruitHistory) do Stub.rl.farmland[nr].fruitHistory[m] = e end
            felder[nr] = Stub.rl.farmland[nr]
        end
        Stub.start()
        Stub.rl.keineEinfuehrung()
        while HW.month() < stand do Stub.skipMonths(1) end
        inv((HW.rl.state.verstoss[1].R3 or 0) == merk.v, "Verstoss-Zaehler nach Neustart")
    end
    Stub.nextMonth(1)
    local jahr = HW.yearOf()
    for fid = 1, 2 do
        local t = (HW.rl.state.bussgeld[fid] or {})[jahr] or {}
        inv((t.gesamt or 0) <= (HW.settings.get("core", "bussgeldJahrMax") or 25000), "Jahresdeckel Bussgeld Hof " .. fid)
        inv((t.r6 or 0) <= HW.rl.einstellungen().R6.jahresDeckel * HW.index() + 1, "Jahresdeckel HU Hof " .. fid)
        for _, z in ipairs(HW.rl.zeilenFuer(fid)) do
            local text = HW.rl.zeileText(z, HW.month())
            inv(z.droht >= 0, "negative Drohung in Zeile " .. z.nr)
            inv(not string.find(text.warum .. text.stand, "Missing", 1, true) and not string.find(text.warum .. text.stand, "%%s"), "Text in Zeile " .. z.nr)
        end
    end
    inv(HW.moduleStatus.rl == "an", "Modul rl ist nicht mehr an")
end
T.eq(#fehler, 0, "Dauerlauf 36 Monate ohne Verletzung: " .. table.concat(fehler, "; "))
T.ok(not T.logHas(" wirft"), "kein Modul-Fehler im Log")
local punkte, strafen = 0, 0
for _, e in ipairs(Stub.rl.events) do
    if e.kind == "points" then punkte = punkte + 1 elseif e.kind == "fine" then strafen = strafen + 1 end
end
T.ok(punkte >= 3, "Richtlinien wurden geprueft (" .. punkte .. " Punkte-Ereignisse, " .. strafen .. " Bussgelder)")
