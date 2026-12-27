-- FS25_Hofwirtschaft - Ablauf (Bauplan 2.2). Gehoert dem Kern. Wird als LETZTE Datei geladen.
-- Phase 1  loadMap                 Einstellungen (Server), Schutzschicht, Monats-Haken, onRegister
-- Phase 2  loadMission00Finished   nach BankCredit: MoneyTypes, Bonitaet, Spielstand laden, onBankReady
--                                  (liegt BC noch nicht vor, wandert Phase 2 vor RTs onStartMission)
-- Phase 3  onStartMission          Instanzen, reconcile, onStart, Konsole
-- G0-Lauf 19.12.2026 (Paket 6, Server und Client gleich): BankCredit ist schon zur Skript-Ladezeit erreichbar,
--   RedTapes Tabellen ab loadMap; loadMap von Hofwirtschaft laeuft VOR RedTapes loadMap (Listener 11 gegen 16),
--   also bevor RedTape seinen Spielstand liest. In loadMission00Finished sind mission.RedTape, mission.bankManager,
--   RTs MoneyTypes und IncomeTracker.TRACKED_STATS da. Die Rueckfaelle (Schutzschicht zu vier Zeitpunkten,
--   Phase 2 verschieben) bleiben fuer andere Pakete/Reihenfolgen stehen.
-- UNGETESTET im Spiel: alle Haken dieser Datei (die Probe hat dieselben Stellen nur mitgelesen).

HW.main = { phase1Done = false, phase2Done = false, phase3Done = false, preStartHooked = false, registered = {} }

local A = HW.main

-- Modul an/aus nach Betriebszustand, vorhandenen Fremd-Mods und freigegebenen Versionen
function A.updateModuleStatus()
    for _, id in ipairs(HW.moduleOrder) do
        local def = HW.modules[id]
        local old = HW.moduleStatus[id]
        local status, grund = "an", nil
        if string.sub(old or "", 1, 14) == "aus: reconcile" then
            status, grund = old, { key = "hw_core_grund_fehler" }
        elseif not HW.settings.isModuleEnabled(id) then
            status, grund = "aus: abgeschaltet", { key = "hw_core_grund_aus" }
        else
            local needs = { { def.needs.redTape, HW.access.RT, "RedTape" }, { def.needs.bankCredit, HW.access.BC, "BankCredit" } }
            for _, n in ipairs(needs) do
                if n[1] then
                    if not HW.access.present(n[2]) then
                        status, grund = "aus: " .. n[3] .. " fehlt", { key = "hw_core_grund_fehlt", n[3] }
                    elseif (HW.isServer() and not HW.access.released(n[2]))
                        or (not HW.isServer() and HW.settings.clientUsable ~= nil and HW.settings.clientUsable[n[2]] == false) then
                        status = "aus: Version von " .. n[3] .. " nicht freigegeben"
                        grund = { key = "hw_core_grund_version", n[3], HW.access.version(n[2]) or "?" }
                    end
                end
            end
        end
        if status == "an" and A.phase1Done and not A.registered[id] then
            status, grund = "aus: Neustart noetig", { key = "hw_core_grund_neustart" }    -- onRegister lief nicht
        end
        HW.moduleReason[id] = grund
        if status ~= old then
            HW.moduleStatus[id] = status
            HW.log(id, "Modul " .. status)
        end
        -- fachliche Haken des Moduls ruhen, die Schutzschicht bleibt
        HW.hooks.setEnabled(id, status == "an")
    end
end

local function installGuards()
    HW.money.installTextHook()
    HW.rt.install()
    HW.money.installTaxHook()
    HW.vehicles.installSpawnGuard()
    HW.monthRun.install()
end

-- ------------------------------------------------------------------ Phase 1

function A:loadMap()
    HW.access.phase = 1
    if HW.isServer() then HW.settings.load() end
    A.updateModuleStatus()
    installGuards()
    for _, id in ipairs(HW.moduleOrder) do
        if HW.isModuleOn(id) then
            A.registered[id] = true
            HW.call(id, "onRegister", HW.ctx(id))
        end
    end
    A.phase1Done = true
    HW.rt.install()
    -- spaet vorangestellt: laeuft VOR RedTapes onStartMission (dort kann sofort periodChanged laufen)
    if not A.preStartHooked and FSBaseMission ~= nil then
        FSBaseMission.onStartMission = Utils.prependedFunction(FSBaseMission.onStartMission, A.preStart)
        A.preStartHooked = true
    end
    HW.log("core", string.format("Hofwirtschaft %s geladen (%s), Module: %d, RedTape: %s, BankCredit: %s", HW.VERSION,
        HW.isServer() and "Server" or "Client", #HW.moduleOrder, HW.access.status(HW.access.RT), HW.access.status(HW.access.BC)))
end

-- ------------------------------------------------------------------ Phase 2

local function bcReady()
    if not HW.access.present(HW.access.BC) then return true end
    return g_currentMission ~= nil and g_currentMission.bankManager ~= nil
end

function A.phase2(force)
    if A.phase2Done then return end
    if not force and not bcReady() then
        HW.log("core", "Phase 2 verschoben: BankCredit ist noch nicht bereit")
        return
    end
    A.phase2Done = true
    HW.access.phase = 2
    installGuards()
    HW.money.installCollateralHook()
    HW.money.setupTypes()
    if HW.isServer() then
        HW.save.load()
        A.updateModuleStatus()
        if HW.state() == "normal" then HW.settings.markIntro(HW.month()) end
    end
    HW.rt.refresh()
    for _, id in ipairs(HW.moduleOrder) do
        if HW.isModuleOn(id) then HW.call(id, "onBankReady", HW.ctx(id)) end
    end
end

function A.onLoadMission00Finished()
    A.phase2(false)
end

-- laeuft vor RedTapes onStartMission
function A.preStart()
    HW.rt.install()
    A.phase2(true)
end

-- ------------------------------------------------------------------ Phase 3

function A.onStartMission()
    if A.phase3Done then return end
    A.phase2(true)
    A.phase3Done = true
    HW.access.phase = 3
    HW.money.setupBonitaet()
    HW.money.installChargeHook()
    HW.vehicles.install()
    if HW.isServer() then
        if not HW.isTestVersion() then HW.rt.purgeProbe() end
        A.resetTimeScale()
        HW.save.reconcile()
        HW.net.setState("core", 0)
    end
    HW.heute.installServer()      -- Post anderer Mods (auch auf dem Dedicated Server)
    for _, id in ipairs(HW.moduleOrder) do
        if HW.isModuleOn(id) then HW.call(id, "onStart", HW.ctx(id)) end
    end
    if HW.isServer() and g_farmManager ~= nil then    -- Jahresplanung und Meldungen je Hof bereitstellen
        for _, farm in pairs(g_farmManager.farms or {}) do
            if HW.vehicles.isRealFarm(farm.farmId) then HW.net.setState("hof", farm.farmId) end
        end
    end
    HW.console.register()
    HWMenuFrame.install()
    if HWFoerder ~= nil then        -- ausgeschaltetes Modul: die Seite blendet sich selbst aus
        HWFoerder.install()       -- Seite "Foerderung" (nur Spieler-PC)
        PGRT.install()            -- erst danach Red Tapes Unterseiten ausblenden
    end
    HW.offen.install()
    HW.heute.install()
    HW.shop.install()
    HW.vehicles.installSellConfirm()
    if g_messageCenter ~= nil and MessageType ~= nil and MessageType.PLAYER_FARM_CHANGED ~= nil then
        g_messageCenter:subscribe(MessageType.PLAYER_FARM_CHANGED, HW.net.onFarmChanged, HW.net)
    end
    if g_messageCenter ~= nil and MessageType ~= nil and MessageType.FARM_DELETED ~= nil then
        g_messageCenter:subscribe(MessageType.FARM_DELETED, A.onFarmDeleted, A)
    end
    HW.log("core", "Start abgeschlossen, Zustand: " .. HW.state())
end

-- ein Zeitraffer, der vor einem Neustart im Spielstand stehen geblieben ist, wird zurueckgestellt
function A.resetTimeScale()
    pcall(function()
        local tempo = g_currentMission.missionInfo.timeScale
        if type(tempo) == "number" and tempo >= HW.monthRun.FF_SCALE then
            g_currentMission:setTimeScale(1)
            HW.log("core", string.format("Spieltempo stand nach dem Laden noch auf Zeitraffer (%s) - auf 1 gestellt", tostring(tempo)))
        end
    end)
end

function A.onFarmDeleted(_, farmId)
    HW.onFarmDeleted(farmId)
end

function A:update(dt)
    HW.settings.update(dt)
    HW.net.update(dt)
    HW.monthRun.update(dt)
    HW.offen.update(dt)
    HW.heute.update(dt)
    if HW.vehicles.update ~= nil then HW.vehicles.update(dt) end
    -- einmal je Minute (echte Zeit) duerfen Module auf dem Server etwas nachziehen: Callback onMinute()
    if HW.isServer() and HW.state() == "normal" then
        A.minute = (A.minute or 0) + (tonumber(dt) or 0)
        if A.minute >= 60000 then
            A.minute = 0
            for _, id in ipairs(HW.moduleOrder) do
                if HW.isModuleOn(id) and type(HW.modules[id].onMinute) == "function" then HW.call(id, "onMinute") end
            end
        end
    end
end

-- ------------------------------------------------------------------ Speichern, Beitritt

function A.onSave()
    if HW.isServer() and A.phase2Done then
        local ok, res, grund = pcall(HW.save.save)
        if not ok or (res == false and grund ~= "gesperrt") then A.saveFailed(ok and grund or res) end
    end
end

-- Speichern darf nie still scheitern: ins Log und einmal je Sitzung an verbundene Admins
function A.saveFailed(grund)
    if not HW.warnOnce("savefail", "Speichern gescheitert: " .. tostring(grund)) then return end
    pcall(function()
        for conn, player in pairs(g_currentMission.connectionsToPlayer or {}) do
            local farmId, isAdmin = HW.net.identify(conn)
            if isAdmin then HW.notifyTo(conn, farmId, "wichtig", "hw_core_speichern_fehler") end
        end
    end)
end

function A.onConnectionFinishedLoading(mission, connection)
    if HW.isServer() and connection ~= nil then
        pcall(HW.net.onJoin, connection)
    end
end

-- ------------------------------------------------------------------ Abbau (Stufe 2 des Abschaltwegs, AP8: Rahmen)

-- S: jedes Modul raeumt in teardown auf, der Kern setzt RT-Werte zurueck, Zustand "abgebaut" wird gespeichert.
-- Sicherheitsnetz: der Kern nimmt danach selbst alle HW-IDs aus RedTapes Zustand (HW.rt.purgeState).
-- Der Client wird nicht zwangsweise getrennt; die Antwort sagt dem Admin, dass er speichern und neu verbinden soll.
function A.teardown()
    local lines = {}
    if not HW.isServer() then return { "Abbau nur auf dem Server." } end
    if HW.state() == "schutz" then
        return { "Abbau nicht moeglich: Hofwirtschaft laeuft nur mit Schutzschicht (" .. HW.stateReason() .. ")." }
    end
    for _, id in ipairs(HW.moduleOrder) do
        if type(HW.modules[id].teardown) == "function" then
            local ok, err = HW.call(id, "teardown", HW.ctx(id))
            lines[#lines + 1] = string.format("Abbau %s: %s", id, ok and "ok" or ("FEHLER " .. tostring(err)))
        end
    end
    HW.monthRun.stopFastForward("Abbau")
    local np, no, na = HW.rt.purgeState()
    lines[#lines + 1] = string.format("Aus RedTape entfernt: %d Richtlinien, %d offene Programme, %d aktive Programme", np, no, na)
    local nv = HW.rt.resetForeignValues()
    HW.setState("abgebaut", "hwAbbau")
    HW.rt.resetForeignValues()
    lines[#lines + 1] = string.format("RedTape-Werte zurueckgesetzt: %d", nv)
    local ok = HW.save.save()
    lines[#lines + 1] = ok and "Zustand 'abgebaut' gespeichert. JETZT: Spiel speichern (damit auch RedTape und BankCredit den Stand schreiben), dann trennen und neu verbinden."
        or "ACHTUNG: Zustand konnte nicht gespeichert werden."
    lines[#lines + 1] = "Vor dem Entfernen der Mod: tools\\pruef-abbau.ps1 auf den Spielstandordner."
    return lines
end

-- ------------------------------------------------------------------ Haken zur Skript-Ladezeit

installGuards()     -- falls RedTape vor Hofwirtschaft geladen wurde, greift die Schutzschicht schon jetzt

if Mission00 ~= nil then
    Mission00.loadMission00Finished = Utils.appendedFunction(Mission00.loadMission00Finished, A.onLoadMission00Finished)
end
if FSBaseMission ~= nil then
    FSBaseMission.onStartMission = Utils.appendedFunction(FSBaseMission.onStartMission, A.onStartMission)
    if FSBaseMission.onConnectionFinishedLoading ~= nil then
        FSBaseMission.onConnectionFinishedLoading = Utils.appendedFunction(FSBaseMission.onConnectionFinishedLoading,
            A.onConnectionFinishedLoading)
    end
end
if FSCareerMissionInfo ~= nil and FSCareerMissionInfo.saveToXMLFile ~= nil then
    FSCareerMissionInfo.saveToXMLFile = Utils.appendedFunction(FSCareerMissionInfo.saveToXMLFile, A.onSave)
end

addModEventListener(A)
