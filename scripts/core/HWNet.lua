-- FS25_Hofwirtschaft - Netzwerk (Bauplan 2.2). Gehoert dem Kern.
--   HWStateEvent    Server -> Client   Zustand eines Moduls fuer einen Hof (farmId 0 = global), mit Revision,
--                                      Text in Bloecken
--   HWRequestEvent  Client -> Server   "das habe ich" (Liste Modul/Hof/Revision); Antwort nur bei Abweichung.
--                                      Hoechstens alle 5 s je Verbindung.
--   HWActionEvent   Client -> Server   Aktion eines Moduls. Hof und Admin-Recht prueft der Server an der
--                                      Verbindung, nie an Client-Angaben.
--   HWNoticeEvent   Server -> Client   Meldung (Sammelzeile, wichtige Einblendung, Konsolen-Antwort)
-- UNGETESTET im Spiel: alle vier Events, Beitritts-Abgleich, Ermittlung von Hof und Admin an der Verbindung.

HW.net = {
    BLOCK = 900,            -- Zeichen je Textblock
    REQUEST_MIN_MS = 5000,
    POLL_MS = 10000,
    states = {},            -- Server: modulId -> farmId -> { rev, text }
    client = {},            -- Client: modulId -> farmId -> { rev, text }
    lastRequest = {},       -- Server: connection -> Zeit
    clock = 0,
    pollTimer = 0,
    synced = false,         -- Client: Server hat "gleicher Stand" bestaetigt
    notices = {},           -- Client: zuletzt empfangene Meldungen (fuer Menue und Tests)
}

local N = HW.net

-- ------------------------------------------------------------------ Hilfen

local function splitBlocks(text)
    local blocks = {}
    local pos = 1
    while pos <= #text do
        blocks[#blocks + 1] = string.sub(text, pos, pos + N.BLOCK - 1)
        pos = pos + N.BLOCK
    end
    return blocks
end

local function writeText(streamId, text)
    local blocks = splitBlocks(text or "")
    streamWriteInt32(streamId, #blocks)
    for _, b in ipairs(blocks) do streamWriteString(streamId, b) end
end

local function readText(streamId)
    local n = streamReadInt32(streamId)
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

local function connectionsOfFarm(farmId)
    local list = {}
    pcall(function()
        for conn, player in pairs(g_currentMission.connectionsToPlayer or {}) do
            if farmId == 0 or (player ~= nil and player.farmId == farmId) then list[#list + 1] = conn end
        end
    end)
    return list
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
    local def = HW.modules[modulId]
    if def == nil or type(def.encodeState) ~= "function" then return nil end
    local ok, text = HW.call(modulId, "encodeState", farmId)
    if not ok or type(text) ~= "string" then return nil end
    return text
end

local function apply(modulId, farmId, text)
    if modulId == "core" then return HW.settings.applyCore(text) end
    if modulId == "menu" then return HW.menu.apply(farmId, text) end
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
    for _, conn in ipairs(connectionsOfFarm(farmId)) do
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
    N.answerRequest(connection, {})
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

-- C: bei Hofwechsel den Zustand des neuen Hofs anfordern
function N.onFarmChanged()
    N.synced = false
    N.pollTimer = N.POLL_MS
end

-- SC: je Frame. Client fragt alle 10 s nach, bis der Server den gleichen Stand bestaetigt.
function N.update(dt)
    N.clock = N.clock + dt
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

-- S: Aktion ausfuehren. farmId und isAdmin stammen von der Verbindung.
function N.runAction(modulId, name, args, farmId, isAdmin, connection)
    if modulId == "core" then
        return HW.console.run(name, args, farmId, isAdmin, connection)
    end
    if HW.state() ~= "normal" or HW.modules[modulId] == nil or not HW.isModuleOn(modulId) then return false end
    local ok, res = HW.call(modulId, "onAction", farmId, name, args, isAdmin, connection)
    return ok and res ~= false
end

-- S: Hat der Spieler hinter der Verbindung im Hof das Recht name ("BUY_VEHICLE", "SELL_VEHICLE", "TRANSFER_MONEY")?
-- Dasselbe Recht prueft das Spiel beim normalen Kauf. Ohne Verbindung (Server selbst, Einzelspieler, Test) gilt ja.
-- Kennt das Spiel das Recht oder die Abfrage nicht, gilt ebenfalls ja und es steht einmal im Log.
-- UNGETESTET im Spiel (Name der Rechte nach Farm.PERMISSION.SELL_VEHICLE, das eine Mod im Archiv benutzt).
function N.hasPermission(connection, farmId, name)
    if connection == nil then return true end
    local perm = type(Farm) == "table" and type(Farm.PERMISSION) == "table" and Farm.PERMISSION[name] or nil
    if perm == nil or g_currentMission == nil or type(g_currentMission.getHasPlayerPermission) ~= "function" then
        HW.warnOnce("perm:" .. tostring(name), "Hof-Recht " .. tostring(name) .. " ist im Spiel nicht abfragbar - nicht geprueft")
        return true
    end
    local ok, res = pcall(function() return g_currentMission:getHasPlayerPermission(perm, connection, farmId) end)
    if not ok then
        HW.warnOnce("permcall:" .. tostring(name), "Hof-Recht " .. tostring(name) .. ": Abfrage wirft: " .. tostring(res))
        return true
    end
    return res == true
end

-- ------------------------------------------------------------------ Meldungen

local function encodeArgs(args)
    return HW.codec.encode(args or {})
end

-- S: Meldung an alle Verbindungen eines Hofs (farmId 0 = alle)
function N.sendNotice(farmId, stufe, textKey, args, connection)
    if not HW.isServer() then return false end
    local text = encodeArgs(args)
    local targets = connection ~= nil and { connection } or connectionsOfFarm(farmId)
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
    local text = textKey
    pcall(function()
        local raw = g_i18n:getText(textKey, HW.modName)
        if stufe == "sammel" and textKey == "hw_core_sammelzeile" then
            text = string.format(raw, g_i18n:formatMoney(args[1] or 0, 0, true, true), args[2] or 0)
        elseif stufe == "konsole" then
            text = tostring(args[1] or "")
        else
            -- Argumente in der Sprache des Clients (Textschluessel, Geld, Monat); Zahlen bleiben Zahlen fuer %d
            local shown = {}
            local n = 0
            for i, a in pairs(args) do
                if type(i) == "number" then
                    if i > n then n = i end
                    if type(a) == "number" then shown[i] = a else shown[i] = HW.menu.cell(a) end
                end
            end
            for i = 1, n do if shown[i] == nil then shown[i] = "" end end
            text = string.format(raw, unpackFn(shown, 1, n))
        end
    end)
    N.notices[#N.notices + 1] = { farmId = farmId, stufe = stufe, textKey = textKey, text = text, monat = HW.month() }
    if #N.notices > 80 then table.remove(N.notices, 1) end
    HW.menu.changed()
    if stufe == "konsole" then
        print("[Hofwirtschaft] " .. tostring(text))
        return text
    end
    if stufe == "info" then return text end      -- stille Zeile fuer die Uebersicht
    if stufe == "fenster" then
        -- Antwort auf eine Anfrage des Spielers: als Fenster mit OK, damit man sie ganz lesen kann (Lauf 0.3.94:
        -- die Einblendung oben rechts wurde von der Anzeige einer anderen Mod verdeckt)
        local okD = pcall(function() InfoDialog.show(text) end)
        if okD then return text end
        stufe = "wichtig"
    end
    pcall(function()
        local kind = FSBaseMission.INGAME_NOTIFICATION_INFO
        if stufe == "wichtig" then kind = FSBaseMission.INGAME_NOTIFICATION_CRITICAL end
        g_currentMission:addIngameNotification(kind, text)
    end)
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
    streamWriteInt32(streamId, #self.vehicles)
    for _, vehicle in ipairs(self.vehicles) do NetworkUtil.writeNodeObject(streamId, vehicle) end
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
    self:run(connection)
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
    streamWriteInt32(streamId, #self.known)
    for _, kn in ipairs(self.known) do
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
    self.argText = readText(streamId)
    self:run(connection)
end

function HWActionEvent:run(connection)
    if not HW.isServer() or connection == nil then return end
    local args = HW.codec.decode(self.argText)
    if type(args) ~= "table" then args = {} end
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
    self:run(connection)
end

function HWNoticeEvent:run(connection)
    if connection ~= nil and connection.getIsServer ~= nil and not connection:getIsServer() then return end
    N.receiveNotice(self.farmId, self.stufe, self.textKey, self.argText)
end
