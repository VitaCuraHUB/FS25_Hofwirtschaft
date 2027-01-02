-- FS25_Hofwirtschaft - Netzwerk (Bauplan 2.2). Gehoert dem Kern.
--   HWStateEvent    Server -> Client   Zustand eines Moduls fuer einen Hof (farmId 0 = global), mit Revision,
--                                      Text in Bloecken
--   HWRequestEvent  Client -> Server   "das habe ich" (Liste Modul/Hof/Revision); Antwort nur bei Abweichung.
--                                      Hoechstens alle 5 s je Verbindung.
--   HWActionEvent   Client -> Server   Aktion eines Moduls. Hof und Admin-Recht prueft der Server an der
--                                      Verbindung, nie an Client-Angaben.
--   HWNoticeEvent   Server -> Client   Meldung (Sammelzeile, wichtige Einblendung, Konsolen-Antwort)
-- Zustand "hof" (je Hof): Jahresplanung und gespeicherte Meldungen dieses Hofs - nie die anderer Hoefe.
-- UNGETESTET im Spiel: alle vier Events, Beitritts-Abgleich, Ermittlung von Hof und Admin an der Verbindung.

HW.net = {
    BLOCK = 900,            -- Zeichen je Textblock
    MAX_BLOCKS = 2000,      -- Obergrenze beim Lesen (Server -> Client)
    MAX_BLOCKS_AKTION = 100,-- Obergrenze beim Lesen einer Aktion vom Spieler-PC
    JOIN_DELAY = 8000,      -- ms nach dem Beitritt, bis "Seit deinem letzten Besuch" kommt (HUD ist dann da)
    REQUEST_MIN_MS = 5000,
    POLL_MS = 10000,
    states = {},            -- Server: modulId -> farmId -> { rev, text }
    client = {},            -- Client: modulId -> farmId -> { rev, text }
    lastRequest = {},       -- Server: connection -> Zeit
    clock = 0,
    pollTimer = 0,
    synced = false,         -- Client: Server hat "gleicher Stand" bestaetigt
    notices = {},           -- Client: zuletzt empfangene Meldungen (fuer Menue und Tests)
    windows = {},           -- Client: wartende Fenster { text, farmId } (das Spiel hat nur EIN InfoDialog)
    pendingJoin = {},       -- Server: connection -> { t, bis } fuer die Beitritts-Meldung
}

local N = HW.net

-- ------------------------------------------------------------------ Hilfen

-- Bloecke nie mitten in einem Umlaut trennen (Folgebytes 128..191 gehoeren zum Zeichen davor)
local function splitBlocks(text)
    local blocks = {}
    local pos = 1
    while pos <= #text do
        local stop = pos + N.BLOCK - 1
        if stop < #text then
            local back = 0
            while back < 3 do
                local b = string.byte(text, stop + 1 - back)
                if b == nil or b < 128 or b > 191 then break end
                back = back + 1
            end
            stop = stop - back
        end
        blocks[#blocks + 1] = string.sub(text, pos, stop)
        pos = stop + 1
    end
    return blocks
end

local function writeText(streamId, text)
    local blocks = splitBlocks(text or "")
    streamWriteInt32(streamId, #blocks)
    for _, b in ipairs(blocks) do streamWriteString(streamId, b) end
end

-- nil bei unsinniger Blockzahl (veraenderter Spieler-PC): das Ereignis wird verworfen
local function readText(streamId, maxBlocks)
    local n = streamReadInt32(streamId)
    if n < 0 or n > (maxBlocks or N.MAX_BLOCKS) then
        HW.warnOnce("netblocks", "Ereignis mit " .. tostring(n) .. " Textbloecken verworfen")
        return nil
    end
    local parts = {}
    for i = 1, n do parts[i] = streamReadString(streamId) end
    return table.concat(parts)
end

-- Hof und Admin-Recht einer Verbindung (Server). UNGETESTET im Spiel.
function N.identify(connection)
    local farmId, isAdmin = 0, false
    pcall(function()
        local player = g_currentMission.connectionsToPlayer ~= nil and g_currentMission.connectionsToPlayer[connection] or nil
        if player == nil and g_currentMission.getPlayerByConnection ~= nil then
            player = g_currentMission:getPlayerByConnection(connection)
        end
        if player ~= nil and player.farmId ~= nil then farmId = player.farmId end
    end)
    pcall(function()
        local user = g_currentMission.userManager:getUserByConnection(connection)
        isAdmin = user ~= nil and user:getIsMasterUser() == true
    end)
    return farmId, isAdmin
end

-- ohneLokale: die eigene Verbindung im Einzelspiel/Host auslassen, weil dort zusaetzlich direkt zugestellt wird
local function connectionsOfFarm(farmId, ohneLokale)
    local list = {}
    pcall(function()
        for conn, player in pairs(g_currentMission.connectionsToPlayer or {}) do
            if (farmId == 0 or (player ~= nil and player.farmId == farmId))
                and not (ohneLokale and conn.getIsLocal ~= nil and conn:getIsLocal()) then
                list[#list + 1] = conn
            end
        end
    end)
    return list
end

local function echterHof(farmId)
    return HW.vehicles ~= nil and HW.vehicles.isRealFarm(farmId) == true
end

-- S: Hoefe, fuer die gerade jemand verbunden ist (ohne 0 und Zuschauer)
function N.connectedFarms()
    local seen, list = {}, {}
    pcall(function()
        for _, player in pairs(g_currentMission.connectionsToPlayer or {}) do
            local f = player ~= nil and player.farmId or nil
            if HW.vehicles.isRealFarm(f) and not seen[f] then
                seen[f] = true
                list[#list + 1] = f
            end
        end
    end)
    if HW.isClient() then
        local f = N.ownFarmId()
        if HW.vehicles.isRealFarm(f) and not seen[f] then list[#list + 1] = f end
    end
    table.sort(list)
    return list
end

local function encode(modulId, farmId)
    if modulId == "core" then return HW.settings.encodeCore() end
    if modulId == "menu" then return HW.menu.encode(farmId) end
    if modulId == "hof" then
        local notes = {}
        for _, n in ipairs(HW.noteStore.farms[farmId] or {}) do
            notes[#notes + 1] = { monat = n.monat, key = n.key, args = n.args, gelesen = n.gelesen, wichtig = n.wichtig,
                art = n.art, ort = n.ort, mod = n.mod, quelle = n.quelle }
        end
        local offen = HW.offen.stand(farmId)
        return HW.codec.encode({ plan = HW.plan.choices[farmId] or {}, notes = notes, offen = offen,
            heute = HW.heute.stand(farmId, offen) })
    end
    local def = HW.modules[modulId]
    if def == nil or type(def.encodeState) ~= "function" then return nil end
    local ok, text = HW.call(modulId, "encodeState", farmId)
    if not ok or type(text) ~= "string" then return nil end
    return text
end

local function apply(modulId, farmId, text)
    if modulId == "core" then return HW.settings.applyCore(text) end
    if modulId == "menu" then return HW.menu.apply(farmId, text) end
    if modulId == "hof" then
        local data = HW.codec.decode(text)
        if type(data) ~= "table" then return false end
        if not HW.isServer() then
            HW.plan.choices[farmId] = data.plan
            HW.noteStore.client[farmId] = data.notes
            HW.offen.client[farmId] = data.offen
            HW.heute.client[farmId] = data.heute
        end
        HW.menu.changed()
        HW.heute.neu()
        return true
    end
    if HW.modules[modulId] ~= nil then HW.call(modulId, "applyState", farmId, text) end
end

-- ------------------------------------------------------------------ Server: Zustand setzen und senden

-- S: Zustand neu kodieren und senden (farmId 0 = global). Unveraenderter Text wird nicht gesendet.
function N.setState(modulId, farmId)
    if not HW.isServer() then return false end
    farmId = farmId or 0
    local text = encode(modulId, farmId)
    if text == nil then return false end
    N.states[modulId] = N.states[modulId] or {}
    local st = N.states[modulId][farmId]
    if st ~= nil and st.text == text then return false end
    st = { rev = (st and st.rev or 0) + 1, text = text }
    N.states[modulId][farmId] = st
    for _, conn in ipairs(connectionsOfFarm(farmId, HW.isClient())) do
        conn:sendEvent(HWStateEvent.new(modulId, farmId, st.rev, text))
    end
    if HW.isClient() then    -- Einzelspieler / gehosteter Server: lokal uebernehmen
        N.receiveState(modulId, farmId, st.rev, text)
    end
    return true
end

-- S: alles, was der Client noch nicht oder anders hat. known = { {modul, farm, rev} }
function N.answerRequest(connection, known)
    local farmId = N.identify(connection)
    if echterHof(farmId) and (N.states.hof == nil or N.states.hof[farmId] == nil) then N.setState("hof", farmId) end
    local have = {}
    for _, kn in ipairs(known or {}) do have[kn[1] .. "|" .. kn[2]] = kn[3] end
    local sent = 0
    for modulId, farms in pairs(N.states) do
        for f, st in pairs(farms) do
            if (f == 0 or f == farmId) and have[modulId .. "|" .. f] ~= st.rev then
                connection:sendEvent(HWStateEvent.new(modulId, f, st.rev, st.text))
                sent = sent + 1
            end
        end
    end
    if sent == 0 then
        connection:sendEvent(HWStateEvent.new("_ok", 0, 0, ""))
    end
    return sent
end

-- S: Beitritt. Einstellungen neu lesen (der leere Server pausiert), Grundzustand senden.
function N.onJoin(connection)
    if not HW.isServer() then return end
    HW.settings.reload()
    N.setState("core", 0)
    N.lastRequest[connection] = nil
    N.pendingJoin[connection] = { t = 0, bis = HW.noteStore.nr }
    N.answerRequest(connection, {})
    HW.offen.bald()
end

-- ------------------------------------------------------------------ Server: wer hat was gesehen, Hofwechsel

local function seenKey(connection, farmId)
    local name, id = N.userOf(connection)
    if id == "" then id = name end
    return (id ~= "" and id or "?") .. ":" .. farmId
end

-- S: ein neuer Eintrag nr ist fuer alle gerade verbundenen Mitglieder des Hofs "gesehen"
function N.markSeen(farmId, nr)
    for _, conn in ipairs(connectionsOfFarm(farmId)) do
        if N.pendingJoin[conn] == nil then HW.noteStore.seen[seenKey(conn, farmId)] = nr end
    end
end

-- S: die EINE kurze Meldung beim Wiederkommen. bis = Stand beim Beitritt (spaetere Meldungen kamen schon live an)
function N.joinSummary(connection, farmId, bis)
    local S = HW.noteStore
    local key = seenKey(connection, farmId)
    local last = S.seen[key] or 0
    local n = 0
    for _, note in ipairs(S.farms[farmId] or {}) do
        if note.nr > last and note.nr <= bis and (HW.heute == nil or HW.heute.inPost == nil or HW.heute.inPost(note, S.farms[farmId])) then
            n = n + 1
        end
    end
    S.seen[key] = S.nr
    if n > 0 then
        N.sendNotice(farmId, "hinweis", n == 1 and "hw_core_seit_besuch1" or "hw_core_seit_besuch", { n }, connection)
    end
    return n
end

-- S: nach einem Hofwechsel sofort alles zum neuen Hof schicken (der Client muesste sonst 10 s und mehr warten)
function N.pushFarm(connection)
    local farmId = N.identify(connection)
    N.lastRequest[connection] = nil
    N.answerRequest(connection, {})
    if not echterHof(farmId) then return false end
    for _, id in ipairs(HW.moduleOrder) do
        if HW.isModuleOn(id) then N.setState(id, farmId) end
    end
    N.setState("hof", farmId)
    HW.menu.push(farmId)
    HW.offen.senden(farmId)
    if N.pendingJoin[connection] == nil then N.pendingJoin[connection] = { t = 0, bis = HW.noteStore.nr } end
    return true
end

-- ------------------------------------------------------------------ Client

function N.receiveState(modulId, farmId, rev, text)
    if modulId == "_ok" then
        N.synced = true
        return
    end
    if modulId == "core" then HW.menu.changed() end
    N.client[modulId] = N.client[modulId] or {}
    N.client[modulId][farmId] = { rev = rev, text = text }
    apply(modulId, farmId, text)
end

function N.ownFarmId()
    local farmId = 0
    pcall(function() farmId = g_currentMission:getFarmId() or 0 end)
    return farmId
end

-- C: Nachfrage mit dem eigenen Stand
function N.request()
    if g_client == nil or HW.isServer() then return false end
    local farmId = N.ownFarmId()
    local known = {}
    for modulId, farms in pairs(N.client) do
        for f, st in pairs(farms) do
            if f == 0 or f == farmId then known[#known + 1] = { modulId, f, st.rev } end
        end
    end
    g_client:getServerConnection():sendEvent(HWRequestEvent.new(known))
    return true
end

-- SC: Meldung PLAYER_FARM_CHANGED. Server: dem Wechsler den neuen Hof schicken. Client: Stand neu holen.
function N.onFarmChanged(_, player)
    if HW.isServer() then
        pcall(function()
            for conn, p in pairs(g_currentMission.connectionsToPlayer or {}) do
                if p == player then N.pushFarm(conn) end
            end
        end)
    end
    N.synced = false
    N.pollTimer = N.POLL_MS
end

-- C: der eigene Hof ist ein anderer: Meldungen und wartende Fenster des alten Hofs verschwinden
function N.clientFarmChanged(farmId)
    for _, list in ipairs({ N.notices, N.windows }) do
        for i = #list, 1, -1 do
            local f = list[i].farmId
            if f ~= nil and f ~= 0 and f ~= farmId then table.remove(list, i) end
        end
    end
    N.synced = false
    N.pollTimer = N.POLL_MS
    HW.menu.changed()
end

-- S: je Frame - Beitritts-Meldungen, geaenderte Meldungslisten, alte Verbindungen
local function updateServer(dt)
    local weg = {}
    for conn, p in pairs(N.pendingJoin) do
        p.t = p.t + dt
        if p.t >= N.JOIN_DELAY then
            local farmId = N.identify(conn)
            if echterHof(farmId) then
                N.joinSummary(conn, farmId, p.bis)
                weg[#weg + 1] = conn
            elseif p.t > 600000 then
                weg[#weg + 1] = conn
            end
        end
    end
    for _, conn in ipairs(weg) do N.pendingJoin[conn] = nil end
    local dirty = {}
    for farmId in pairs(HW.noteStore.dirty) do dirty[#dirty + 1] = farmId end
    if #dirty > 0 then
        HW.noteStore.dirty = {}
        table.sort(dirty)
        for _, farmId in ipairs(dirty) do N.setState("hof", farmId) end
    end
    N.pruneTimer = (N.pruneTimer or 0) + dt
    if N.pruneTimer >= 60000 then
        N.pruneTimer = 0
        local alive = g_currentMission ~= nil and g_currentMission.connectionsToPlayer or {}
        local tot = {}
        for conn in pairs(N.lastRequest) do if alive[conn] == nil then tot[#tot + 1] = conn end end
        for _, conn in ipairs(tot) do N.lastRequest[conn] = nil end
    end
end

-- SC: je Frame. Client fragt alle 10 s nach, bis der Server den gleichen Stand bestaetigt.
function N.update(dt)
    N.clock = N.clock + dt
    if HW.isServer() then
        if not N.rechteGemeldet and g_currentMission ~= nil then
            N.rechteGemeldet = true
            pcall(N.rechteTest)
        end
        updateServer(dt)
    end
    if HW.isClient() then
        local f = N.ownFarmId()
        if N.lastFarm ~= nil and f ~= N.lastFarm then N.clientFarmChanged(f) end
        N.lastFarm = f
        N.windowShown = false
        N.showNextWindow()
    end
    if HW.isServer() or g_client == nil then return end
    if N.synced then return end
    N.pollTimer = N.pollTimer + dt
    if N.pollTimer >= N.POLL_MS then
        N.pollTimer = 0
        N.request()
    end
end

-- C -> S: Aktion eines Moduls. args: Tabelle (wird kodiert).
function N.sendAction(modulId, name, args)
    if HW.isServer() then
        -- Einzelspieler / Host: direkt, mit Admin-Recht
        return N.runAction(modulId, name, args or {}, N.ownFarmId(), true, nil)
    end
    if g_client == nil then return false end
    g_client:getServerConnection():sendEvent(HWActionEvent.new(modulId, name, HW.codec.encode(args or {})))
    return true
end

-- Testhilfen und Zeitraffer gibt es nur in Testversionen (auch nicht ueber Konsole oder veraenderten Spieler-PC)
local NUR_TEST = { test = true, zeitraffer = true, monat = true }

-- S: Aktion ausfuehren. farmId und isAdmin stammen von der Verbindung.
function N.runAction(modulId, name, args, farmId, isAdmin, connection)
    args = args or {}
    if modulId == "core" then
        if not HW.isTestVersion() and (NUR_TEST[name] or (name == "wert" and tostring(args[2]) == "introMonate")) then
            N.sendNotice(farmId, "konsole", "hw_core_konsole", { "Diese Funktion gibt es nur in Testversionen." }, connection)
            return false
        end
        if name == "lieferinfo" then      -- nur lesend: gilt fuer jeden Spieler
            N.reply(connection, farmId, "hw_liefer", HW.shop.lieferStand())
            return true
        end
        if name == "gelesen" then
            if not echterHof(farmId) then return false end
            HW.noticesGelesen(farmId)
            return true
        end
        if name == "plan" and connection ~= nil then
            -- die Jahresplanung kostet den Hof Geld: echter Hof und Recht "Geld ueberweisen"
            if not echterHof(farmId) then
                HW.notifyTo(connection, farmId, "hinweis", "hw_core_ohne_hof")
                return false
            end
            if not N.hasPermission(connection, farmId, "TRANSFER_MONEY") then
                HW.notifyTo(connection, farmId, "fenster", "hw_core_recht_plan")
                return false
            end
        end
        if name == "menu" and echterHof(farmId) then HW.offen.senden(farmId) end     -- die Seite ist offen: frisch rechnen
        return HW.console.run(name, args, farmId, isAdmin, connection)
    end
    if HW.state() ~= "normal" or HW.modules[modulId] == nil or not HW.isModuleOn(modulId) then return false end
    -- Zuschauer und Spieler ohne Hof (Hof 0) loesen nichts aus - sie erfahren aber, warum
    if connection ~= nil and not echterHof(farmId) then
        HW.notifyTo(connection, farmId, "hinweis", "hw_core_ohne_hof")
        return false
    end
    if name == "test" and not HW.isTestVersion() then return false end
    local ok, res = HW.call(modulId, "onAction", farmId, name, args, isAdmin, connection)
    HW.offen.bald()
    return ok and res ~= false
end

-- Rechte. Ohne Verbindung (Server, Einzelspieler) immer ja. Mit Verbindung nie "ja" auf Verdacht: ist ein Recht nicht
-- abfragbar, entscheidet die Hofleitung; ist auch die nicht abfragbar, gilt nein (mit Meldung und Log).

-- nil = nicht abfragbar
local function rechtAbfragen(connection, farmId, name)
    local perm = type(Farm) == "table" and type(Farm.PERMISSION) == "table" and Farm.PERMISSION[name] or nil
    if perm == nil or g_currentMission == nil or type(g_currentMission.getHasPlayerPermission) ~= "function" then
        HW.warnOnce("perm:" .. tostring(name), "Hof-Recht " .. tostring(name) .. " ist im Spiel nicht abfragbar - es gilt die Hofleitung")
        return nil
    end
    local ok, res = pcall(function() return g_currentMission:getHasPlayerPermission(perm, connection, farmId) end)
    if not ok then
        HW.warnOnce("permcall:" .. tostring(name), "Hof-Recht " .. tostring(name) .. ": Abfrage wirft: " .. tostring(res))
        return nil
    end
    return res == true
end

-- nil = nicht abfragbar
local function leiterAbfragen(connection, farmId)
    local ok, res = pcall(function()
        local farm = g_farmManager:getFarmById(farmId)
        local userId = g_currentMission.userManager:getUserIdByConnection(connection)
        if type(farm.isUserFarmManager) == "function" then return farm:isUserFarmManager(userId) == true end
        local player = farm.userIdToPlayer[userId]
        if player == nil then return false end      -- gehoert nicht zum Hof
        assert(player.isFarmManager ~= nil, "isFarmManager fehlt")
        return player.isFarmManager == true
    end)
    if not ok then
        HW.warnOnce("farmmanager", "Hofleiter nicht abfragbar: " .. tostring(res))
        return nil
    end
    return res == true
end

local function unbekannt(connection, farmId, was)
    HW.warnOnce("rechtlos:" .. tostring(was), "Weder Hof-Recht noch Hofleitung abfragbar (" .. tostring(was) .. ") - abgelehnt")
    HW.notifyTo(connection, farmId, "hinweis", "hw_bankv_recht_unbekannt")
    return false
end

function N.hasPermission(connection, farmId, name)
    if connection == nil then return true end
    local res = rechtAbfragen(connection, farmId, name)
    if res == nil then res = leiterAbfragen(connection, farmId) end
    if res == nil then return unbekannt(connection, farmId, name) end
    return res
end

function N.isFarmManager(connection, farmId)
    if connection == nil then return true end
    local res = leiterAbfragen(connection, farmId)
    if res == nil then res = rechtAbfragen(connection, farmId, "TRANSFER_MONEY") end
    if res == nil then return unbekannt(connection, farmId, "Hofleitung") end
    return res
end

-- Selbsttest beim Start: eine Logzeile, ob Rechte und Hofleitung abfragbar sind (ohne Verbindung geprueft)
function N.rechteTest()
    local recht = type(Farm) == "table" and type(Farm.PERMISSION) == "table" and Farm.PERMISSION.TRANSFER_MONEY ~= nil
        and g_currentMission ~= nil and type(g_currentMission.getHasPlayerPermission) == "function"
    local leiter = false
    pcall(function()
        for _, farm in pairs(g_farmManager:getFarms()) do
            if type(farm.isUserFarmManager) == "function" or type(farm.userIdToPlayer) == "table" then leiter = true end
        end
    end)
    local text = string.format("Rechte-Selbsttest: Hof-Rechte %s, Hofleitung %s", recht and "abfragbar" or "NICHT abfragbar",
        leiter and "abfragbar" or "NICHT abfragbar")
    HW.log("core", text)
    return recht, leiter, text
end

-- ------------------------------------------------------------------ Meldungen

local function encodeArgs(args)
    return HW.codec.encode(args or {})
end

-- S: Meldung an alle Verbindungen eines Hofs (farmId 0 = alle)
function N.sendNotice(farmId, stufe, textKey, args, connection)
    if not HW.isServer() then return false end
    if stufe == "still" then stufe = "info" end     -- nur die Liste, keine Einblendung
    local text = encodeArgs(args)
    local targets = connection ~= nil and { connection } or connectionsOfFarm(farmId, HW.isClient())
    for _, conn in ipairs(targets) do
        local okS, errS = pcall(function() conn:sendEvent(HWNoticeEvent.new(farmId, stufe, textKey, text)) end)
        if not okS then HW.warnOnce("noticesend", "Meldung nicht sendbar: " .. tostring(errS)) end
    end
    if HW.isClient() and connection == nil then N.receiveNotice(farmId, stufe, textKey, text) end
    return true
end

local unpackFn = unpack or table.unpack

-- ------------------------------------------------------------------ Antworten mit Daten (ab 0.3.99)
-- S: N.reply(connection, farmId, name, daten) schickt eine kleine Tabelle an EINEN Spieler-PC (ohne Verbindung:
--    an den Hof, im Einzelspiel an sich selbst). C: N.onReply(name, fn) meldet den Empfaenger an: fn(daten, farmId).
-- Reist ueber denselben Weg wie die Meldungen (Stufe "antwort"), zeigt aber nichts an.
N.replyHandlers = {}

function N.onReply(name, fn)
    if type(name) ~= "string" or type(fn) ~= "function" then return false end
    N.replyHandlers[name] = fn
    return true
end

function N.reply(connection, farmId, name, daten)
    return N.sendNotice(farmId, "antwort", name, daten, connection)
end

-- S: Name und feste Kennung des Spielers hinter einer Verbindung (fuer "abgeschlossen von"). Ohne Verbindung
-- (Einzelspieler, Test) oder wenn das Spiel sie nicht nennt: "", "". UNGETESTET im Spiel.
function N.userOf(connection)
    local name, id = "", ""
    if connection == nil then return name, id end
    pcall(function()
        local user = g_currentMission.userManager:getUserByConnection(connection)
        if user == nil then return end
        if type(user.getNickname) == "function" then name = tostring(user:getNickname() or "") end
        if type(user.getUniqueUserId) == "function" then id = tostring(user:getUniqueUserId() or "") end
    end)
    return name, id
end

-- ------------------------------------------------------------------ Client: Fenster nacheinander
-- InfoDialog gibt es im Spiel nur einmal: ein zweites show ueberschreibt Text und Rueckruf des ersten. Darum eine
-- Warteschlange, die erst das naechste Fenster zeigt, wenn das vorige zu ist. UNGETESTET im Spiel.
N.MAX_WINDOWS = 3

local function notification(text, critical)
    pcall(function()
        local kind = critical and FSBaseMission.INGAME_NOTIFICATION_CRITICAL or FSBaseMission.INGAME_NOTIFICATION_INFO
        g_currentMission:addIngameNotification(kind, text)
    end)
end

function N.showNextWindow()
    local list = N.windows
    if #list == 0 then return false end
    local inst = type(InfoDialog) == "table" and InfoDialog.INSTANCE or nil
    if type(inst) == "table" and type(inst.isOpen) == "boolean" and (inst.isOpen or N.windowShown) then return false end
    if #list > N.MAX_WINDOWS then    -- Stau: zu einem Fenster zusammenfassen
        local texte = {}
        for i = 1, N.MAX_WINDOWS do texte[i] = list[i].text end
        local rest = #list - N.MAX_WINDOWS
        texte[#texte + 1] = HW.menu.text((rest == 1 and "hw_core_fenster_rest1" or "hw_core_fenster_rest") .. (HW.heute.wirt() and "_wirt" or ""), rest)
        N.windows = { { text = table.concat(texte, "\n\n"), farmId = list[1].farmId } }
        list = N.windows
    end
    local w = table.remove(list, 1)
    N.windowShown = true
    if not pcall(function() InfoDialog.show(w.text) end) then notification(w.text, true) end
    return true
end

function N.queueWindow(text, farmId)
    for _, w in ipairs(N.windows) do
        if w.text == text then return false end
    end
    N.windows[#N.windows + 1] = { text = text, farmId = farmId }
    N.showNextWindow()
    return true
end

-- ------------------------------------------------------------------ Client: Text bilden

-- Meldungstext in der Sprache des Clients (Textschluessel, Geld, Monat); Zahlen bleiben Zahlen fuer %d
function N.formatNotice(textKey, args)
    local mod = args ~= nil and args._mod or HW.modName
    local ok, raw = pcall(function() return g_i18n:getText(textKey, mod) end)
    if not ok or type(raw) ~= "string" or raw == "" or string.sub(raw, 1, 7) == "Missing" then raw = textKey end
    -- mit Wirt nennen manche Texte den neuen Ort: <schluessel>_wirt
    if mod == HW.modName and HW.heute.wirt() and N.hatText(textKey .. "_wirt") then
        raw = g_i18n:getText(textKey .. "_wirt", mod)
    end
    raw = HW.monthShift(raw)
    local shown = {}
    local n = 0
    for i, a in pairs(args or {}) do
        if type(i) == "number" then
            if i > n then n = i end
            if type(a) == "number" then shown[i] = a
            else shown[i] = HW.menu.cell(a) end
        end
    end
    for i = 1, n do if shown[i] == nil then shown[i] = "" end end
    if n == 0 and raw == textKey then return raw end      -- fertiger Satz einer anderen Mod
    return string.format(raw, unpackFn(shown, 1, n))
end

-- Text eines Eintrags der gespeicherten Liste
function N.noteText(n)
    if n.quelle == "brief" then      -- Bankpost: Zellen wie im Reiter Bankpost
        local zelle = { key = n.key }
        for i, a in pairs(n.args or {}) do zelle[i] = a end
        if HW.briefAktuell ~= nil then zelle = HW.briefAktuell(zelle) end
        return HW.menu.cell(zelle)
    end
    local ok, text = pcall(N.formatNotice, n.key, n.args)
    if ok then return text end
    return HW.menu.text(tostring(n.key))
end

-- ------------------------------------------------------------------ Bildschirm: EINE Zeile
-- Einblendungen brechen nicht um. Gibt es zu <key> einen Text <key>_kurz, zeigt der Bildschirm (hinweis, wichtig,
-- sammel) die Kurzfassung mit denselben Argumenten; Menue und Hinweisliste zeigen weiter den langen Text.
N.MAX_ZEICHEN = 110

local function zeichen(text)
    local _, n = string.gsub(text, "[^\128-\191]", "")
    return n
end
N.zeichen = zeichen

-- am Wortende kuerzen (nie mitten in einem Umlaut)
local function kuerze(text, max)
    if zeichen(text) <= max then return text end
    local out, len = "", 0
    for wort in string.gmatch(text, "%S+") do
        local n = zeichen(wort) + (len > 0 and 1 or 0)
        if len + n > max - 2 then break end
        out = len > 0 and (out .. " " .. wort) or wort
        len = len + n
    end
    return (string.gsub(out, "[%.,;:]+$", "")) .. " \226\128\166"
end

function N.hatText(key)
    local ok, text = pcall(function() return g_i18n:getText(key, HW.modName) end)
    return ok and type(text) == "string" and text ~= "" and text ~= key and string.sub(text, 1, 7) ~= "Missing"
end

-- C: Schluessel fuer den Bildschirm
function N.kurzKey(textKey)
    if type(textKey) == "string" and N.hatText(textKey .. "_kurz") then return textKey .. "_kurz" end
    return textKey
end

-- Die eine Sammelmeldung zum Monatswechsel: args = { summe, posten, zeilen, weitere, neueHinweise }
-- Kopf mit Betrag, dahinter die EINE wichtigste Zeile (kurz), dann "+ n weitere". Alles zusammen eine Zeile.
function N.formatSammel(args)
    local T = HW.menu.text
    local summe, zeilen = tonumber(args[1]) or 0, args[3] or {}
    local z = zeilen[1]
    local rot = false
    for i = 1, #zeilen do rot = rot or zeilen[i].rot == true end
    local rest, neu = (tonumber(args[4]) or 0) + math.max(0, #zeilen - 1), tonumber(args[5]) or 0

    local zeile = nil
    if z ~= nil then
        local ok, text = pcall(N.formatNotice, N.kurzKey(z.key), z.args)
        if not ok then text = tostring(z.key) end
        if not string.find(text, "[%.%!%?]$") then text = text .. "." end
        zeile = text
    end
    local ende = nil
    if zeile ~= nil then
        if rest + neu > 0 then ende = T(rest + neu == 1 and "hw_core_sammel_rest1" or "hw_core_sammel_rest", rest + neu) end
    elseif neu > 0 then
        ende = T(neu == 1 and "hw_core_sammel_neu1" or "hw_core_sammel_neu", neu)
    end

    local ort = HW.heute.wirt() and (" " .. T("hw_core_sammel_ort")) or ""
    local kopf = rot and "hw_core_sammel_achtung" or "hw_core_sammel_kopf"
    local function bauen(geldKey, mitte)
        local teile = {}
        if geldKey ~= nil then teile[#teile + 1] = T(geldKey, HW.money.text(math.abs(summe))) end
        if mitte ~= nil then teile[#teile + 1] = mitte end
        if ende ~= nil then teile[#teile + 1] = ende end
        return T(kopf, table.concat(teile, " "))
    end
    local lang, knapp = nil, nil
    if (tonumber(args[2]) or 0) > 0 and summe ~= 0 then
        lang = summe < 0 and "hw_core_sammel_ab" or "hw_core_sammel_zu"
        knapp = lang .. "_kurz"
    end
    local text = bauen(lang, zeile)
    if zeichen(text) > N.MAX_ZEICHEN then text = bauen(knapp, zeile) end      -- erst der Kopf kuerzer
    if zeichen(text) > N.MAX_ZEICHEN and zeile ~= nil then                    -- dann die Zeile
        text = bauen(knapp, kuerze(zeile, N.MAX_ZEICHEN - zeichen(bauen(knapp, "")) - 1))
    end
    if ort ~= "" and zeichen(text) + zeichen(ort) <= N.MAX_ZEICHEN then text = text .. ort end
    return text, rot
end

-- C: die Sammelzeile als kurze Saetze fuer die eine Meldung des Wirts ({ summe, posten, zeilen, ... })
function N.sammelSaetze(args)
    local out = {}
    local summe = tonumber(args[1]) or 0
    if (tonumber(args[2]) or 0) > 0 and summe ~= 0 then
        out[#out + 1] = HW.menu.text(summe < 0 and "hw_core_sammel_ab_kurz" or "hw_core_sammel_zu_kurz", HW.money.text(math.abs(summe)))
    end
    local z = (args[3] or {})[1]
    if z ~= nil then
        local ok, text = pcall(N.formatNotice, N.kurzKey(z.key), z.args)
        if ok then out[#out + 1] = text end
    end
    return out
end

-- C: Text bilden und zeigen. UNGETESTET im Spiel (Einblendung).
function N.receiveNotice(farmId, stufe, textKey, argText)
    local args = HW.codec.decode(argText) or {}
    if stufe == "antwort" then
        local fn = N.replyHandlers[textKey]
        if fn ~= nil then
            local okR, errR = pcall(fn, args, farmId)
            if not okR then HW.warnOnce("reply:" .. tostring(textKey), "Antwort " .. tostring(textKey) .. " wirft: " .. tostring(errR)) end
        end
        return nil
    end
    local text, rot = textKey, false
    pcall(function()
        if stufe == "sammel" and textKey == "hw_core_sammelzeile" then
            text, rot = N.formatSammel(args)
        elseif stufe == "konsole" then
            text = tostring(args[1] or "")
        else
            text = N.formatNotice(textKey, args)
        end
    end)
    -- der Beitrittssatz nennt die Uebersicht; mit Wirt gibt es sie nicht, und in der Post waere er sinnlos
    if (textKey == "hw_core_seit_besuch" or textKey == "hw_core_seit_besuch1") and HW.heute.wirt() then return text end
    N.notices[#N.notices + 1] = { farmId = farmId, stufe = stufe, textKey = textKey, text = text, monat = HW.month() }
    if #N.notices > 80 then table.remove(N.notices, 1) end
    HW.menu.changed()
    if stufe == "konsole" then
        print("[Hofwirtschaft] " .. tostring(text))
        return text
    end
    if stufe == "info" then return text end      -- stille Zeile fuer die Uebersicht
    -- mit Wirt (Liste "Heute"): nur Achtung und Quittung oben am Bildschirm, alles andere steht in der Post
    local art = (stufe == "achtung" or stufe == "quittung") and stufe or nil
    if art == nil and HW.heute.wirt() and (stufe == "hinweis" or stufe == "wichtig") then
        art = HW.heute.art(textKey)
        if art == "info" then return text end
    end
    if stufe == "fenster" then
        N.queueWindow(text, farmId)
        return text
    end
    local bild = text
    if stufe ~= "sammel" and N.kurzKey(textKey) ~= textKey then
        pcall(function() bild = N.formatNotice(N.kurzKey(textKey), args) end)
    end
    local rotes = stufe == "wichtig" or rot
    if art ~= nil then rotes = art == "achtung" end
    if stufe == "sammel" and textKey == "hw_core_sammelzeile"
        and HW.heute.monatAbgeben(farmId, N.sammelSaetze(args), function() notification(bild, rotes) end) then
        return text
    end
    notification(bild, rotes)
    return text
end

-- ------------------------------------------------------------------ gekaufte Leihmaschinen (Eigentum beim Client)
-- RedTape setzt propertyState bei seinem eigenen Testkauf auf jedem Rechner selbst. Fuer HW.vehicles.buyLoan
-- (laeuft nur auf dem Server) reicht dieses Ereignis den Besitzwechsel an die Clients weiter. UNGETESTET im Spiel.
function N.sendOwned(vehicles, farmId)
    if not HW.isServer() or g_server == nil or HWOwnedEvent == nil then return false end
    g_server:broadcastEvent(HWOwnedEvent.new(vehicles, farmId))
    return true
end

-- ------------------------------------------------------------------ Event-Klassen

HWOwnedEvent = {}
local HWOwnedEvent_mt = Class(HWOwnedEvent, Event)
InitEventClass(HWOwnedEvent, "HWOwnedEvent")

function HWOwnedEvent.emptyNew()
    return Event.new(HWOwnedEvent_mt)
end

function HWOwnedEvent.new(vehicles, farmId)
    local self = HWOwnedEvent.emptyNew()
    self.vehicles, self.farmId = vehicles or {}, farmId
    return self
end

function HWOwnedEvent:writeStream(streamId, connection)
    streamWriteInt32(streamId, self.farmId)
    local n = math.min(#self.vehicles, 20)       -- so viele liest die Gegenseite hoechstens
    streamWriteInt32(streamId, n)
    for i = 1, n do NetworkUtil.writeNodeObject(streamId, self.vehicles[i]) end
end

function HWOwnedEvent:readStream(streamId, connection)
    self.farmId = streamReadInt32(streamId)
    local n = math.min(streamReadInt32(streamId), 20)
    self.vehicles = {}
    for i = 1, n do self.vehicles[i] = NetworkUtil.readNodeObject(streamId) end
    self:run(connection)
end

function HWOwnedEvent:run(connection)
    if connection ~= nil and connection.getIsServer ~= nil and not connection:getIsServer() then return end
    local owned = VehiclePropertyState ~= nil and VehiclePropertyState.OWNED or nil
    for _, vehicle in pairs(self.vehicles) do
        pcall(function()
            if type(vehicle) == "table" and owned ~= nil then vehicle.propertyState = owned end
        end)
    end
end

HWStateEvent = {}
local HWStateEvent_mt = Class(HWStateEvent, Event)
InitEventClass(HWStateEvent, "HWStateEvent")

function HWStateEvent.emptyNew()
    return Event.new(HWStateEvent_mt)
end

function HWStateEvent.new(modulId, farmId, rev, text)
    local self = HWStateEvent.emptyNew()
    self.modulId, self.farmId, self.rev, self.text = modulId, farmId, rev, text
    return self
end

function HWStateEvent:writeStream(streamId, connection)
    streamWriteString(streamId, self.modulId)
    streamWriteInt32(streamId, self.farmId)
    streamWriteInt32(streamId, self.rev)
    writeText(streamId, self.text)
end

function HWStateEvent:readStream(streamId, connection)
    self.modulId = streamReadString(streamId)
    self.farmId = streamReadInt32(streamId)
    self.rev = streamReadInt32(streamId)
    self.text = readText(streamId)
    if self.text ~= nil then self:run(connection) end
end

function HWStateEvent:run(connection)
    if connection ~= nil and connection.getIsServer ~= nil and not connection:getIsServer() then return end   -- nur vom Server
    N.receiveState(self.modulId, self.farmId, self.rev, self.text)
end

HWRequestEvent = {}
local HWRequestEvent_mt = Class(HWRequestEvent, Event)
InitEventClass(HWRequestEvent, "HWRequestEvent")

function HWRequestEvent.emptyNew()
    return Event.new(HWRequestEvent_mt)
end

function HWRequestEvent.new(known)
    local self = HWRequestEvent.emptyNew()
    self.known = known or {}
    return self
end

function HWRequestEvent:writeStream(streamId, connection)
    local n = math.min(#self.known, 200)       -- so viele liest die Gegenseite hoechstens
    streamWriteInt32(streamId, n)
    for i = 1, n do
        local kn = self.known[i]
        streamWriteString(streamId, kn[1])
        streamWriteInt32(streamId, kn[2])
        streamWriteInt32(streamId, kn[3])
    end
end

function HWRequestEvent:readStream(streamId, connection)
    local n = math.min(streamReadInt32(streamId), 200)
    self.known = {}
    for i = 1, n do
        self.known[i] = { streamReadString(streamId), streamReadInt32(streamId), streamReadInt32(streamId) }
    end
    self:run(connection)
end

function HWRequestEvent:run(connection)
    if not HW.isServer() or connection == nil then return end
    local last = N.lastRequest[connection]
    if last ~= nil and N.clock - last < N.REQUEST_MIN_MS then return end
    N.lastRequest[connection] = N.clock
    N.answerRequest(connection, self.known)
end

HWActionEvent = {}
local HWActionEvent_mt = Class(HWActionEvent, Event)
InitEventClass(HWActionEvent, "HWActionEvent")

function HWActionEvent.emptyNew()
    return Event.new(HWActionEvent_mt)
end

function HWActionEvent.new(modulId, name, argText)
    local self = HWActionEvent.emptyNew()
    self.modulId, self.name, self.argText = modulId, name, argText
    return self
end

function HWActionEvent:writeStream(streamId, connection)
    streamWriteString(streamId, self.modulId)
    streamWriteString(streamId, self.name)
    writeText(streamId, self.argText)
end

function HWActionEvent:readStream(streamId, connection)
    self.modulId = streamReadString(streamId)
    self.name = streamReadString(streamId)
    self.argText = readText(streamId, N.MAX_BLOCKS_AKTION)
    if self.argText ~= nil then self:run(connection) end
end

function HWActionEvent:run(connection)
    if not HW.isServer() or connection == nil then return end
    local args = HW.codec.decode(self.argText)
    if type(args) ~= "table" then
        -- unlesbar ist nicht "ohne Angaben": sonst liefe z. B. Festgeld mit dem Mindestbetrag los
        HW.warnOnce("netargs", "Aktion mit unlesbaren Angaben verworfen")
        return
    end
    local farmId, isAdmin = N.identify(connection)
    N.runAction(self.modulId, self.name, args, farmId, isAdmin, connection)
end

HWNoticeEvent = {}
local HWNoticeEvent_mt = Class(HWNoticeEvent, Event)
InitEventClass(HWNoticeEvent, "HWNoticeEvent")

function HWNoticeEvent.emptyNew()
    return Event.new(HWNoticeEvent_mt)
end

function HWNoticeEvent.new(farmId, stufe, textKey, argText)
    local self = HWNoticeEvent.emptyNew()
    self.farmId, self.stufe, self.textKey, self.argText = farmId, stufe, textKey, argText
    return self
end

function HWNoticeEvent:writeStream(streamId, connection)
    streamWriteInt32(streamId, self.farmId)
    streamWriteString(streamId, self.stufe)
    streamWriteString(streamId, self.textKey)
    writeText(streamId, self.argText)
end

function HWNoticeEvent:readStream(streamId, connection)
    self.farmId = streamReadInt32(streamId)
    self.stufe = streamReadString(streamId)
    self.textKey = streamReadString(streamId)
    self.argText = readText(streamId)
    if self.argText ~= nil then self:run(connection) end
end

function HWNoticeEvent:run(connection)
    if connection ~= nil and connection.getIsServer ~= nil and not connection:getIsServer() then return end
    N.receiveNotice(self.farmId, self.stufe, self.textKey, self.argText)
end
