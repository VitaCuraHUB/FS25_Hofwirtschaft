-- FS25_Hofwirtschaft - Konsolenbefehle (Bauplan 2.2). Gehoert dem Kern.
-- Eingabe auf dem Client, Ausfuehrung per HWActionEvent ("core") auf dem Server, nur Admin.
-- hwStatus, hwDump <modul>, hwSet <baustein> an|aus, hwTest <modul> <fall>, hwAbbau stehen.
-- hwTest <modul> selbst ruft selfTest des Moduls; jeder andere Fall geht als onAction(farmId, "test", {fall}, true) ans Modul.
-- hwMonat [n] = Zeitraffer bis zum n-ten Monatswechsel (HWMonth.startFastForward), hwMonat 0 stoppt ihn.
-- Testfaelle, Selbsttest, Zeitraffer und das Abschalten der Einfuehrung gibt es NUR in Testversionen (HW.isTestVersion);
-- in fertigen Versionen sind hwTest und hwMonat gar nicht erst angemeldet.
-- G0 Punkt 11: Auf Alex' Client oeffnet sich die Konsole NICHT. Deshalb gibt es jede dieser Aktionen als
-- Zeile im Reiter "Verwaltung" der Menueseite (HWMenu.lua); die Konsolenbefehle bleiben als Zweitweg.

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
        local ok = farmId ~= 0 and HW.plan.set(farmId, tostring(args.key or args[1]), tostring(args.wert or args[2]))
        if ok then HW.net.setState("core", 0) end
        return reply(connection, farmId, { ok and "Jahresplanung gespeichert" or "Jahresplanung: unbekannte Wahl" })
    end
    if name == "menu" then
        -- Menue-Daten des eigenen Hofs neu senden (jeder Spieler fuer seinen Hof)
        HW.net.setState("core", 0)
        if farmId ~= 0 then
            if HW.modules.btr ~= nil and HW.isModuleOn("btr") then HW.net.setState("btr", farmId) end      -- Versicherungspreise von heute
            HW.menu.push(farmId)
        end
        return {}
    end
    if not isAdmin then
        return reply(connection, farmId, { "Nur fuer Admins." })
    end
    if not HW.isTestVersion() and (name == "test" or name == "monat" or name == "zeitraffer"
        or (name == "wert" and tostring(args[2]) == "introMonate")) then
        return reply(connection, farmId, { "Diese Funktion gibt es nur in Testversionen." })
    end
    if name == "status" then
        return reply(connection, farmId, C.status())
    elseif name == "set" then
        local baustein, wert = tostring(args[1]), tostring(args[2])
        if wert ~= "an" and wert ~= "aus" then return reply(connection, farmId, { "Aufruf: hwSet <baustein> an|aus" }) end
        local ok = HW.settings.setOn(baustein, wert == "an")
        return reply(connection, farmId, { ok and ("Baustein " .. baustein .. " ist jetzt " .. wert) or ("Unbekannter Baustein: " .. baustein) })
    elseif name == "umschalten" then
        -- Baustein umschalten (Auswahl in der Verwaltung): an -> aus, aus -> an
        local baustein = tostring(args.wert or args[1])
        if HW.settings.bausteine[baustein] == nil then return reply(connection, farmId, { "Unbekannter Baustein: " .. baustein }) end
        local an = not HW.settings.isOn(baustein)
        HW.settings.setOn(baustein, an)
        return reply(connection, farmId, { "Baustein " .. baustein .. " ist jetzt " .. (an and "an" or "aus") })
    elseif name == "modul" then
        local id, wert = tostring(args[1]), tostring(args[2])
        if wert ~= "an" and wert ~= "aus" then return reply(connection, farmId, { "Aufruf: hwModul <modul> an|aus" }) end
        local ok = HW.settings.setModule(id, wert == "an")
        return reply(connection, farmId, { ok and string.format("Modul %s: %s", id, tostring(HW.moduleStatus[id])) or ("Unbekanntes Modul: " .. id) })
    elseif name == "wert" then
        local ok = HW.settings.set(tostring(args[1]), tostring(args[2]), args[3])
        return reply(connection, farmId, { ok and string.format("Einstellung %s.%s = %s", tostring(args[1]), tostring(args[2]),
            tostring(HW.settings.get(tostring(args[1]), tostring(args[2])))) or "Unbekannte Einstellung oder kein Zahlenwert" })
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
        -- Antwort auch als Fenster an den, der gedrueckt hat: sonst sieht man im Reiter Verwaltung nicht, ob der Knopf ankam
        if connection ~= nil or HW.isClient() then
            HW.notifyTo(connection, farmId, "fenster", "hw_core_konsole", string.format("%s %s: %s", id, tostring(args[2]), ok and tostring(res) or "Fehler (siehe Log)"))
        end
        return reply(connection, farmId, { string.format("hwTest %s %s: %s", id, tostring(args[2]), ok and tostring(res) or "Fehler (siehe Log)") })
    elseif name == "monat" or name == "zeitraffer" then
        local n = tonumber(args[1]) or 1
        if n <= 0 then return reply(connection, farmId, { HW.monthRun.stopFastForward("von Hand") }) end
        return reply(connection, farmId, { HW.monthRun.startFastForward(n) })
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
    if HW.isTestVersion() then
        addConsoleCommand("hwTest", "Hofwirtschaft: Testfall ausloesen. Aufruf: hwTest <modul> <fall>", "cmdTest", C)
        addConsoleCommand("hwMonat", "Hofwirtschaft: Zeitraffer bis zum n-ten Monatswechsel, 0 = stoppen. Aufruf: hwMonat [n]", "cmdMonat", C)
    end
    addConsoleCommand("hwAbbau", "Hofwirtschaft: Abbau vor dem Entfernen der Mod. Aufruf: hwAbbau ja", "cmdAbbau", C)
    C.registered = true
    return true
end
