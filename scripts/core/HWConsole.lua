-- FS25_Hofwirtschaft - Konsolenbefehle (Bauplan 2.2). Gehoert dem Kern.
-- Eingabe auf dem Client, Ausfuehrung per HWActionEvent ("core") auf dem Server, nur Admin.
-- hwStatus, hwDump <modul>, hwSet <baustein> an|aus, hwTest <modul> <fall>, hwAbbau stehen.
-- hwTest <modul> selbst ruft selfTest des Moduls; jeder andere Fall geht als onAction(farmId, "test", {fall}, true) ans Modul.
-- hwMonat [n] ist NICHT umgesetzt: welche Spiel-Funktion die Zeit setzt, ist ungeprueft.
-- G0-ABHAENGIG: Punkt 11 (ist die Konsole auf Alex' Client an). Jede Aktion gibt es spaeter auch als Knopf.

HW.console = { registered = false }

local C = HW.console

local function reply(connection, farmId, lines)
    for _, line in ipairs(lines) do
        HW.log("core", line)
        if connection ~= nil then
            HW.net.sendNotice(farmId, "konsole", "hw_core_konsole", { line }, connection)
        end
    end
    return lines
end

function C.status()
    local lines = {}
    lines[#lines + 1] = string.format("Hofwirtschaft %s (API %d) Zustand=%s %s Monat=%d Index=%.3f", HW.VERSION, HW.API,
        HW.state(), HW.stateReason(), HW.month(), HW.index())
    lines[#lines + 1] = "RedTape: " .. HW.access.status(HW.access.RT)
    lines[#lines + 1] = "BankCredit: " .. HW.access.status(HW.access.BC)
    for _, id in ipairs(HW.moduleOrder) do
        local parts = {}
        for _, b in ipairs(HW.modules[id].bausteine) do
            parts[#parts + 1] = b .. "=" .. (HW.settings.isOn(b) and (HW.intro(b) and "ein(Einfuehrung)" or "ein") or "aus")
        end
        lines[#lines + 1] = string.format("Modul %s: %s [%s]", id, HW.moduleStatus[id], table.concat(parts, " "))
    end
    lines[#lines + 1] = "Haken: " .. table.concat(HW.hooks.list(), "; ")
    lines[#lines + 1] = string.format("Monatslauf: RT-Haken=%s BC-Haken=%s Laeufe=%d", tostring(HW.monthRun.rtHooked),
        tostring(HW.monthRun.bcHooked), HW.monthRun.runs)
    return lines
end

-- S: fuehrt einen Kern-Befehl aus. Liefert die Antwortzeilen.
function C.run(name, args, farmId, isAdmin, connection)
    args = args or {}
    if name == "plan" then
        -- Jahresplanung: darf jeder Hof fuer sich selbst
        local ok = farmId ~= 0 and HW.plan.set(farmId, tostring(args[1]), tostring(args[2]))
        if ok then HW.net.setState("core", 0) end
        return reply(connection, farmId, { ok and "Jahresplanung gespeichert" or "Jahresplanung: unbekannte Wahl" })
    end
    if not isAdmin then
        return reply(connection, farmId, { "Nur fuer Admins." })
    end
    if name == "status" then
        return reply(connection, farmId, C.status())
    elseif name == "set" then
        local baustein, wert = tostring(args[1]), tostring(args[2])
        if wert ~= "an" and wert ~= "aus" then return reply(connection, farmId, { "Aufruf: hwSet <baustein> an|aus" }) end
        local ok = HW.settings.setOn(baustein, wert == "an")
        return reply(connection, farmId, { ok and ("Baustein " .. baustein .. " ist jetzt " .. wert) or ("Unbekannter Baustein: " .. baustein) })
    elseif name == "dump" then
        local id = tostring(args[1])
        if HW.modules[id] == nil then return reply(connection, farmId, { "Unbekanntes Modul: " .. id }) end
        local ok, text = HW.call(id, "encodeState", farmId)
        return reply(connection, farmId, { string.format("Modul %s Hof %s: %s", id, tostring(farmId), ok and tostring(text) or "(kein Zustand)") })
    elseif name == "test" then
        local id = tostring(args[1])
        if HW.modules[id] == nil then return reply(connection, farmId, { "Aufruf: hwTest <modul> <fall>" }) end
        if tostring(args[2]) == "selbst" then
            local okS, gut, text = HW.call(id, "selfTest", HW.ctx(id))
            return reply(connection, farmId, { string.format("Selbsttest %s: %s %s", id, (okS and gut) and "ok" or "NICHT ok", tostring(text or "")) })
        end
        local ok, res = HW.call(id, "onAction", farmId, "test", { args[2], args[3] }, true)
        return reply(connection, farmId, { string.format("hwTest %s %s: %s", id, tostring(args[2]), ok and tostring(res) or "Fehler (siehe Log)") })
    elseif name == "monat" then
        return reply(connection, farmId, { "hwMonat ist noch nicht umgesetzt (Zeitraffer-Funktion ungeprueft). Rueckfall: Tage je Monat = 1 und hoechster Zeitraffer." })
    elseif name == "abbau" then
        if tostring(args[1]) ~= "ja" then
            return reply(connection, farmId, { "Abbau entfernt alle Hofwirtschaft-Eintraege aus RedTape und BankCredit. Vorher Backup! Bestaetigen mit: hwAbbau ja" })
        end
        return reply(connection, farmId, HW.main.teardown())
    end
    return reply(connection, farmId, { "Unbekannter Befehl: " .. tostring(name) })
end

local function send(name, ...)
    HW.net.sendAction("core", name, { ... })
    return "Hofwirtschaft: gesendet (Antwort im Log / in der Konsole)"
end

function C:cmdStatus() return send("status") end
function C:cmdDump(modul) return send("dump", modul) end
function C:cmdSet(baustein, wert) return send("set", baustein, wert) end
function C:cmdTest(modul, fall, extra) return send("test", modul, fall, extra) end
function C:cmdMonat(n) return send("monat", n) end
function C:cmdAbbau(ja) return send("abbau", ja) end

-- Phase 3. UNGETESTET im Spiel.
function C.register()
    if C.registered or type(addConsoleCommand) ~= "function" then return false end
    addConsoleCommand("hwStatus", "Hofwirtschaft: Zustand, Module, Haken", "cmdStatus", C)
    addConsoleCommand("hwDump", "Hofwirtschaft: Zustand eines Moduls. Aufruf: hwDump <modul>", "cmdDump", C)
    addConsoleCommand("hwSet", "Hofwirtschaft: Baustein schalten. Aufruf: hwSet <baustein> an|aus", "cmdSet", C)
    addConsoleCommand("hwTest", "Hofwirtschaft: Testfall ausloesen. Aufruf: hwTest <modul> <fall>", "cmdTest", C)
    addConsoleCommand("hwMonat", "Hofwirtschaft: Zeitraffer (noch nicht umgesetzt)", "cmdMonat", C)
    addConsoleCommand("hwAbbau", "Hofwirtschaft: Abbau vor dem Entfernen der Mod. Aufruf: hwAbbau ja", "cmdAbbau", C)
    C.registered = true
    return true
end
