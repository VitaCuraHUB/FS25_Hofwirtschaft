-- FS25_Hofwirtschaft - Monatslauf (Bauplan 2.2). Gehoert dem Kern. Nur Server.
-- Mit RT:  onMonth kommt aus der umhuellten RTGrantSystem.periodChanged (letzter Schritt in RTs Monatslauf,
--          vor dem Zuruecksetzen der Monatszaehler).
-- Mit BC:  onBankMonth kommt nach der umhuellten LoanService.collectAll.
-- Ohne RT bzw. BC: eigenes Abo auf PERIOD_CHANGED als Rueckfall.
-- Je Modul wird der zuletzt verarbeitete Monat gespeichert (gegen Doppel- und Auslass-Laeufe).
-- G0-ABHAENGIG: Punkt 3 (Reihenfolge der PERIOD_CHANGED-Abonnenten). Der Rueckfall haengt nicht davon ab,
--   die Reihenfolge "RT vor BC oder umgekehrt" kann aber fuer Module wichtig sein (ctx.monat ist in beiden gleich).

HW.monthRun = {
    rtHooked = false,
    bcHooked = false,
    subscribed = false,
    MAX_NACHHOLEN = 12,
    runs = 0,
    running = 0,        -- > 0, waehrend Module ihren Monatswechsel rechnen (Sammelmeldung)
}

local R = HW.monthRun

-- kind: "m" (onMonth) oder "b" (onBankMonth)
local function runKind(kind, fnName, monat)
    if not HW.isServer() or HW.state() ~= "normal" then return 0 end
    local count = 0
    for _, id in ipairs(HW.moduleOrder) do
        local def = HW.modules[id]
        if not HW.isModuleOn(id) and type(def[fnName]) == "function" then
            -- ruhendes Modul: der Monat gilt als erledigt, damit beim Wiedereinschalten nichts nachgebucht wird
            local key = kind .. ":" .. id
            if (HW.save.lastMonth[key] or 0) < monat then HW.save.lastMonth[key] = monat end
        end
        if HW.isModuleOn(id) and type(def[fnName]) == "function" then
            local key = kind .. ":" .. id
            local last = HW.save.lastMonth[key]
            if last ~= nil and last >= monat then
                HW.log(id, string.format("%s fuer Monat %d uebersprungen (schon verarbeitet bis %d)", fnName, monat, last))
            else
                local from = monat
                if last ~= nil and monat - last > 1 then
                    from = math.max(last + 1, monat - R.MAX_NACHHOLEN + 1)
                    HW.log(id, string.format("%s holt %d ausgelassene Monate nach", fnName, monat - from))
                end
                for m = from, monat do
                    local ctx = HW.ctx(id)
                    ctx.monat = m
                    ctx.nachgeholt = m < monat
                    -- vor dem Aufruf vormerken: ein Fehler mitten im Lauf fuehrt nie zu einem zweiten Lauf
                    HW.save.lastMonth[key] = m
                    R.running = R.running + 1
                    HW.call(id, fnName, ctx, m)     -- pcall: der Zaehler geht immer wieder herunter
                    R.running = R.running - 1
                    count = count + 1
                end
            end
        end
    end
    return count
end

-- Frisches Spiel: RedTapes onStartMission ruft periodChanged, bevor reconcile und onStart gelaufen sind (Phase 2).
-- Dieser Monat wird nicht gerechnet (und auch nicht als erledigt vorgemerkt).
local function tooEarly()
    if HW.access.phase >= 3 then return false end
    HW.warnOnce("monthearly", "Monatswechsel vor dem Spielstart uebersprungen (Module sind noch nicht bereit)")
    return true
end

function R.runMonth(monat)
    if tooEarly() then return 0 end
    monat = monat or HW.month()
    local n = runKind("m", "onMonth", monat)
    R.runs = R.runs + 1
    R.finish("m", monat)
    return n
end

function R.runBankMonth(monat)
    if tooEarly() then return 0 end
    monat = monat or HW.month()
    local n = runKind("b", "onBankMonth", monat)
    R.finish("b", monat)
    return n
end

-- Sammelzeile erst, wenn beide Teile desselben Monats durch sind
R.done = {}
function R.finish(kind, monat)
    R.done[kind] = monat
    if R.done.m == R.done.b and R.flushed ~= monat then
        R.flushed = monat
        if HW.state() == "normal" then
            HW.settings.markIntro(monat)
            HW.money.flushSammel()
            HW.each("onMonthEnd")            -- alle Module sind durch: wer Anzeigen hat, sendet sie neu
            HW.net.setState("core", 0)
            for _, farmId in ipairs(HW.net.connectedFarms()) do HW.menu.push(farmId) end
        end
    end
end

-- Haken setzen (Phase 1 fuer RT-Klassen, Phase 2 fuer BC). Mehrfach aufrufbar.
function R.install()
    local grant = HW.access.env(HW.access.RT, "RTGrantSystem")
    if not R.rtHooked and type(grant) == "table" then
        local ok = HW.hooks.wrap(grant, "periodChanged", "month", function(orig, self, ...)
            orig(self, ...)
            if HW.isServer() then R.runMonth() end
        end, { label = "RTGrantSystem.periodChanged" })
        R.rtHooked = ok == true
    end
    local loans = HW.access.env(HW.access.BC, "LoanService")
    if not R.bcHooked and type(loans) == "table" then
        local ok = HW.hooks.wrap(loans, "collectAll", "month", function(orig, self, ...)
            orig(self, ...)
            if HW.isServer() then R.runBankMonth() end
        end, { label = "LoanService.collectAll" })
        R.bcHooked = ok == true
    end
    if not R.subscribed and g_messageCenter ~= nil and MessageType ~= nil then
        g_messageCenter:subscribe(MessageType.PERIOD_CHANGED, R.onPeriodChanged, R)
        if MessageType.HOUR_CHANGED ~= nil then
            g_messageCenter:subscribe(MessageType.HOUR_CHANGED, R.onHourChanged, R)
        end
        R.subscribed = true
    end
end

-- ------------------------------------------------------------------ Zeitraffer (Ersatz fuer "hwMonat")
-- Die Uhr wird NICHT gestellt. Der Server laesst die Spielzeit nur schneller laufen, bis n Monatswechsel
-- vorbei sind; alle Mods erleben echte Stunden- und Monatswechsel. Danach gilt wieder das alte Tempo.
-- Sicherung: spaetestens nach MAX_MS echter Zeit wird zurueckgestellt.
-- UNGETESTET im Spiel: g_currentMission:setTimeScale und das hoechste zulaessige Tempo.
R.ff = nil
R.FF_SCALE = 6000
R.FF_MAX_MS = 15 * 60 * 1000

local function currentScale()
    local scale = nil
    pcall(function() scale = g_currentMission.missionInfo.timeScale end)
    return tonumber(scale) or 1
end

function R.startFastForward(months)
    if not HW.isServer() then return "Zeitraffer nur auf dem Server." end
    if R.ff ~= nil then
        R.ff.left = months
        return string.format("Zeitraffer laeuft schon, jetzt noch %d Monatswechsel.", months)
    end
    local old = currentScale()
    local ok, err = pcall(function() g_currentMission:setTimeScale(R.FF_SCALE) end)
    if not ok then return "Zeitraffer nicht moeglich: " .. tostring(err) end
    R.ff = { left = months, old = old, elapsed = 0 }
    HW.log("core", string.format("Zeitraffer an (Tempo %d, vorher %s) fuer %d Monatswechsel", R.FF_SCALE, tostring(old), months))
    return string.format("Zeitraffer laeuft bis zum %d. Monatswechsel (hoechstens %d Minuten).", months, R.FF_MAX_MS / 60000)
end

function R.stopFastForward(reason)
    if R.ff == nil then return "Es laeuft kein Zeitraffer." end
    local old = R.ff.old
    R.ff = nil
    pcall(function() g_currentMission:setTimeScale(old) end)
    HW.log("core", string.format("Zeitraffer aus (%s), Tempo wieder %s", tostring(reason), tostring(old)))
    return "Zeitraffer beendet (" .. tostring(reason) .. ")."
end

function R.update(dt)
    if R.ff == nil then return end
    R.ff.elapsed = R.ff.elapsed + dt
    if R.ff.elapsed >= R.FF_MAX_MS then R.stopFastForward("Zeitgrenze") end
end

-- Rueckfall ohne RT bzw. ohne BC
function R.onPeriodChanged()
    if not HW.isServer() then return end
    if R.ff ~= nil then
        R.ff.left = R.ff.left - 1
        if R.ff.left <= 0 then R.stopFastForward("Monatswechsel erreicht") end
    end
    if not R.rtHooked then R.runMonth() end
    if not R.bcHooked then R.runBankMonth() end
end

function R.onHourChanged()
    if not HW.isServer() or HW.state() ~= "normal" then return end
    for _, id in ipairs(HW.moduleOrder) do
        if HW.isModuleOn(id) and type(HW.modules[id].onHour) == "function" then
            HW.call(id, "onHour", HW.ctx(id))
        end
    end
end
