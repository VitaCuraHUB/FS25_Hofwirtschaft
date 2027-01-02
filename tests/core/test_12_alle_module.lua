-- Alle Module zusammen (Vorlauf fuer die Testversion): laden, 14 Monate, speichern, neu laden - ohne Fehler
local function run(o)
    o.alle, o.rl, o.pg = true, true, true      -- rl und pg erweitern ihre RedTape-Attrappe nur mit diesem Schalter
    o.probeModul = true
    reloadMod(o)
    local ok, err = pcall(Stub.start)
    T.ok(ok, "Start mit allen Modulen: " .. tostring(err))
    return ok
end

if run({}) then
    local ids = table.concat(HW.moduleOrder, ",")
    T.eq(ids, "rl,pg,amt,bank,btr,brett,jahr,probe", "alle sieben Module und das Probe-Modul angemeldet: " .. ids)
    for _, id in ipairs(HW.moduleOrder) do T.eq(HW.moduleStatus[id], "an", "Modul an: " .. id) end
    local conn = Stub.newConnection(1, true)
    Stub.join(conn)
    local ok, err = pcall(Stub.nextMonth, 14)
    T.ok(ok, "14 Monatswechsel mit allen Modulen: " .. tostring(err))
    T.eq(HW.state(), "normal", "Zustand normal")
    local okS, errS = pcall(Stub.save)
    T.ok(okS, "Speichern: " .. tostring(errS))
    local okM, rows = pcall(HW.menu.collect, 1)
    T.ok(okM and #rows > 0, "Menue-Abschnitte aller Module berechenbar")
    local warn = {}
    for line in string.gmatch(modLog(), "[^\n]+") do
        -- zwei Warnungen stammen nur aus der pg-Attrappe (sie ersetzt RTScheme ohne diese beiden Funktionen)
        if string.find(line, "WARNUNG", 1, true) and not string.find(line, "Zielfunktion fehlt: RTScheme.", 1, true) then warn[#warn + 1] = line end
    end
    T.eq(#warn, 0, "keine Warnung im Log; erste: " .. tostring(warn[1]))
    reloadMod{ alle = true, rl = true, pg = true, probeModul = true, keepFiles = true }
    local ok2, err2 = pcall(Stub.start)
    T.ok(ok2, "Neustart mit Spielstand: " .. tostring(err2))
    T.eq(HW.state(), "normal", "nach dem Laden: Zustand normal")
    local ok3, err3 = pcall(Stub.nextMonth, 2)
    T.ok(ok3, "zwei weitere Monate: " .. tostring(err3))
end

-- Menue mit den echten Zeilen aller Module: jeder Reiter laesst sich darstellen (Server-Daten -> Client-Zeilen)
if HW ~= nil and HW.menu ~= nil then
    local data = HW.codec.decode(HW.menu.encode(1))
    T.ok(type(data) == "table" and #data.sections >= 5, "Menue-Daten aller Module kodierbar: " .. tostring(data and #data.sections))
    HW.menu.client[1] = data
    SAMPLE = {}
    for _, tab in ipairs(HW.menu.TABS) do
        local ok, rows = pcall(HW.menu.rows, 1, tab, true)
        T.ok(ok and #rows > 0, "Reiter " .. tab .. " darstellbar: " .. tostring(ok and #rows or rows))
        if ok then
            for i, r in ipairs(rows) do
                T.ok(type(r.c1) == "string" and type(r.c2) == "string" and type(r.c3) == "string", "Zeile " .. tab .. "/" .. i .. " hat drei Texte")
                if not string.find(r.c1 .. r.c2 .. r.c3, "Missing", 1, true) == false then SAMPLE[#SAMPLE + 1] = tab .. ": FEHLENDER TEXT " .. r.c1 .. " | " .. r.c2 end
                if i <= 400 then realPrintFn(string.format("MENU %s | %s | %s | %s%s", tab, r.c1, r.c2, r.c3, r.action and ("  [" .. r.action.modul .. "." .. r.action.name .. "]") or "")) end
            end
        end
    end
end
