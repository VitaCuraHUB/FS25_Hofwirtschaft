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
    T.eq(ids, "rl,pg,amt,bank,btr,probe", "alle fuenf Module und das Probe-Modul angemeldet: " .. ids)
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
