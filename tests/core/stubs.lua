-- Attrappen fuer die Offline-Tests: Spiel-Grundgeruest plus RedTape und BankCredit.
-- Gehoert dem Kern. Module legen eigene Attrappen unter tests/<modul>/stubs.lua ab (werden danach geladen).
-- Die Attrappen bilden nur nach, was der Kern beruehrt - sie sind KEIN Modell des Spiels.
-- Jede Fremd-Mod lebt in einer eigenen Tabelle (wie eine Mod-Umgebung): FS25_RedTape.<Name>, FS25_BankCredit.<Name>.
--
-- Optionen (reloadMod{...}): server=true, dedicated=true, rt=true, bc=true, rtFirst=false (RedTape VOR Hofwirtschaft
-- geladen), rtVersion, bcVersion, keepFiles=false (virtuelle Dateien behalten), envAccess=true (Mod-Umgebung erreichbar)

local opts = STUB_OPTS or {}
local function opt(name, default)
    if opts[name] == nil then return default end
    return opts[name]
end

print = function(...) realPrintFn(...) end

Stub = { opts = opts, log = {}, shown = {}, consoleCommands = {}, toServer = {}, rtLog = {} }
if not opt("keepFiles", false) or VFS == nil then VFS = {} end

function Stub.note(text) Stub.log[#Stub.log + 1] = text end

-- ------------------------------------------------------------------ Grundgeruest

g_currentModDirectory = MOD_ROOT
g_currentModName = "FS25_Hofwirtschaft"

function Class(t, parent)
    if parent ~= nil then setmetatable(t, { __index = parent }) end
    return { __index = t }
end

Utils = {}
function Utils.appendedFunction(old, new)
    return function(...)
        if old ~= nil then old(...) end
        return new(...)
    end
end
function Utils.prependedFunction(old, new)
    return function(...)
        new(...)
        if old ~= nil then return old(...) end
    end
end
function Utils.overwrittenFunction(old, new)
    return function(self, ...) return new(self, old, ...) end
end
function Utils.getFilename(f, d) return d .. f end

MessageType = { PERIOD_CHANGED = 1, HOUR_CHANGED = 2, PLAYER_FARM_CHANGED = 3 }
g_messageCenter = { subs = {} }
function g_messageCenter:subscribe(t, cb, target)
    self.subs[t] = self.subs[t] or {}
    table.insert(self.subs[t], { cb, target })
end
function g_messageCenter:publish(t, ...)
    for _, s in ipairs(self.subs[t] or {}) do
        if s[2] ~= nil then s[1](s[2], ...) else s[1](...) end
    end
end

MoneyType = { LAST_ID = 0 }
function MoneyType.register(statistic, title, customEnv)
    MoneyType.LAST_ID = MoneyType.LAST_ID + 1
    return { id = MoneyType.LAST_ID, statistic = statistic, title = title, customEnv = customEnv }
end
MoneyType.OTHER = MoneyType.register("other", "finance_other")
MoneyType.SHOP_VEHICLE_BUY = MoneyType.register("newVehiclesCost", "finance_newVehiclesCost")
MoneyType.VEHICLE_RUNNING_COSTS = MoneyType.register("vehicleRunningCost", "finance_vehicleRunningCost")
MoneyType.PROPERTY_MAINTENANCE = MoneyType.register("propertyMaintenance", "finance_propertyMaintenance")
MoneyType.AI = MoneyType.register("wagePayment", "finance_wagePayment")
MoneyType.HARVEST_INCOME = MoneyType.register("harvestIncome", "finance_harvestIncome")

FinanceStats = { statNames = { "other", "newVehiclesCost", "vehicleRunningCost", "propertyMaintenance", "wagePayment",
    "harvestIncome", "loanInterest" }, statNameToIndex = {} }
for i, n in ipairs(FinanceStats.statNames) do FinanceStats.statNameToIndex[n] = i end

Farm = {}
local Farm_mt = Class(Farm)
function Farm.new(farmId, money)
    return setmetatable({ farmId = farmId, money = money or 0, booked = {} }, Farm_mt)
end
function Farm:changeBalance(amount, moneyType)
    self.money = self.money + amount
    self.booked[#self.booked + 1] = { amount = amount, stat = moneyType and moneyType.statistic, locked = HW ~= nil and HW.money ~= nil and HW.money.locked }
end

g_farmManager = { farms = { Farm.new(1, 100000), Farm.new(2, 50000) }, farmIdToFarm = {} }
for _, f in ipairs(g_farmManager.farms) do g_farmManager.farmIdToFarm[f.farmId] = f end
function g_farmManager:getFarmById(id) return self.farmIdToFarm[id] end

local isServer = opt("server", true)
local dedicated = opt("dedicated", isServer)
g_dedicatedServer = dedicated and {} or nil

g_currentMission = {
    environment = { currentPeriod = 1, currentYear = 1 },      -- Periode 1 = Monat 3 (Maerz)
    missionInfo = { savegameDirectory = "save/savegame9", savegameIndex = 9 },
    connectionsToPlayer = {},
    ownFarmId = 1,
}
function g_currentMission:getIsServer() return isServer end
function g_currentMission:getIsClient() return not dedicated end
function g_currentMission:getFarmId() return self.ownFarmId end
function g_currentMission:addMoney(amount, farmId, moneyType, addChange, forceShow)
    local farm = g_farmManager:getFarmById(farmId)
    if farm == nil then return end      -- wie im Spiel: fehlender Hof = still nichts gebucht (pk-08)
    farm:changeBalance(amount, moneyType)
end
function g_currentMission:addIngameNotification(kind, text) Stub.shown[#Stub.shown + 1] = { kind = kind, text = text } end
g_currentMission.userManager = { getUserByConnection = function(_, conn)
    return { getIsMasterUser = function() return conn.isAdmin == true end,
        getUniqueUserId = function() return conn.uid or "" end, getNickname = function() return conn.uid or "" end }
end, getUserIdByConnection = function(_, conn) return conn.userId end }

FSBaseMission = { INGAME_NOTIFICATION_INFO = 1, INGAME_NOTIFICATION_CRITICAL = 2 }
function FSBaseMission.onStartMission() end
function FSBaseMission.onConnectionFinishedLoading(mission, connection) end
Mission00 = {}
function Mission00.loadMission00Finished() end
FSCareerMissionInfo = {}
function FSCareerMissionInfo.saveToXMLFile() end

g_modEventListeners = {}
function addModEventListener(l) table.insert(g_modEventListeners, l) end
function addConsoleCommand(name, desc, fn, target) Stub.consoleCommands[name] = { fn = fn, target = target } end
function source(path) loadFileFn(path) end
function getUserProfileAppPath() return "profile/" end
function createFolder(path) end

g_modIsLoaded = {}
local modVersions = {}
g_modManager = { getModByName = function(_, name)
    if modVersions[name] == nil then return nil end
    return { version = modVersions[name], modName = name }
end }

-- Fahrzeugkauf und -verkauf, nachgebaut nach dem G0-Lauf (Server-Log 19.12.2026):
--   Kauf:    BuyVehicleData.buy -> ... -> Geld gebucht -> BuyVehicleData.onBought(data, fahrzeuge, 1, ...)
--   Verkauf: SellVehicleEvent.run bucht soldVehicles, danach wird das Fahrzeug entfernt
FarmManager = { SPECTATOR_FARM_ID = 14 }
VehicleLoadingState = { OK = 1, ERROR = 2 }
MoneyType.SHOP_VEHICLE_SELL = MoneyType.register("soldVehicles", "finance_soldVehicles")
table.insert(FinanceStats.statNames, "soldVehicles"); FinanceStats.statNameToIndex.soldVehicles = #FinanceStats.statNames
BuyVehicleData = {}
local BuyVehicleData_mt = Class(BuyVehicleData)
function BuyVehicleData.new() return setmetatable({ price = 0, ownerFarmId = 0 }, BuyVehicleData_mt) end
function BuyVehicleData:onBought(vehicles, state, args)
    Stub.note("onBought orig")
    return "fertig"
end
-- Stub.buy(farmId, preis [, opts]) spielt einen Kauf durch und liefert das Fahrzeug
function Stub.buy(farmId, preis, o)
    o = o or {}
    local data = BuyVehicleData.new()
    data.price, data.ownerFarmId, data.leaseVehicle = preis, farmId, o.lease
    local vehicles = {}
    for i = 1, (o.count or 1) do
        vehicles[i] = { configFileName = "data/vehicles/test" .. i .. ".xml", ownerFarmId = farmId, price = preis, uniqueId = "veh" .. i }
        Stub.vehicles[#Stub.vehicles + 1] = vehicles[i]
    end
    if not o.failed and not o.lease and g_farmManager:getFarmById(farmId) ~= nil then g_currentMission:addMoney(-preis, farmId, MoneyType.SHOP_VEHICLE_BUY, true, false) end
    data:onBought(o.failed and {} or vehicles, o.failed and VehicleLoadingState.ERROR or VehicleLoadingState.OK, {})
    return vehicles[1], vehicles
end
SellVehicleEvent = {}
local SellVehicleEvent_mt = Class(SellVehicleEvent)
function SellVehicleEvent.new(vehicle, price, multiplier, isDirectSell) return setmetatable({ vehicle = vehicle, sellPrice = price, multiplier = multiplier, isDirectSell = isDirectSell }, SellVehicleEvent_mt) end
SellVehicleEvent.SELL_NO_PERMISSION = 3
-- wie im Spiel: fuenf Werte, sonst scheitert das Schreiben
function SellVehicleEvent.newServerToClient(state, sellPrice, isDirectSell, isOwned, ownerFarmId)
    local e = setmetatable({ state = state, sellPrice = sellPrice, isDirectSell = isDirectSell, isOwned = isOwned, ownerFarmId = ownerFarmId, antwort = true }, SellVehicleEvent_mt)
    return e
end
Stub.sellAnswers = {}
EconomyManager = { DIRECT_SELL_MULTIPLIER = 1.2 }
NetworkUtil = { getObjectId = function(v) return type(v) == "table" and v.objectId or nil end }
-- Mod-Pfade: auf jedem Rechner ein anderer Ordner, im Netz "$moddir$Mod/datei.xml"
function NetworkUtil.convertToNetworkFilename(f) return (string.gsub(f, "^.*/mods/", "$moddir$")) end
function NetworkUtil.convertFromNetworkFilename(f) return (string.gsub(f, "^%$moddir%$", "S:/server/mods/")) end
g_currentMission.vehicleSaleSystem = { items = {} }
function g_currentMission.vehicleSaleSystem:removeSale(item)
    for i = #self.items, 1, -1 do if self.items[i] == item then table.remove(self.items, i) end end
end
Farm.PERMISSION = { BUY_VEHICLE = "buyVehicle", SELL_VEHICLE = "sellVehicle", TRANSFER_MONEY = "transferMoney" }
function g_currentMission:getHasPlayerPermission(perm, connection, farmId)
    if Stub.permThrows then error("Rechte kaputt") end
    return not (type(connection) == "table" and connection.verboten ~= nil and connection.verboten[perm])
end
function SellVehicleEvent:writeStream()
    if self.antwort and (self.sellPrice == nil or self.isDirectSell == nil or self.isOwned == nil or self.ownerFarmId == nil) then error("Antwort unvollstaendig") end
end
function SellVehicleEvent:run(connection)
    if self.antwort then
        -- Antwort des Servers auf dem Spieler-PC: Das Spiel schliesst sein Warte-Fenster und zeigt eine Meldung
        if Stub.answerThrows then error("Antwort kaputt") end
        Stub.sellAnswers[#Stub.sellAnswers + 1] = self
        Stub.waitOpen = false
        if not Stub.answerSilent then InfoDialog.show("Spiel: keine Berechtigung") end
        return
    end
    if Stub.sellThrows then error("Verkauf wirft") end
    if self.sellPrice ~= nil and self.sellPrice ~= 0 then
        g_currentMission:addMoney(self.sellPrice, self.vehicle.ownerFarmId, MoneyType.SHOP_VEHICLE_SELL, true, false)
    end
    Stub.note("sell orig")
end
Stub.vehicles = {}
function g_currentMission:setTimeScale(scale)
    if Stub.noTimeScale then error("setTimeScale fehlt") end
    self.missionInfo.timeScale = scale
end
g_currentMission.missionInfo.timeScale = 5

-- Menue (nur was HWMenuFrame.install beruehrt)
InputAction = { MENU_BACK = "MENU_BACK", MENU_ACTIVATE = "MENU_ACTIVATE", MENU_EXTRA_1 = "MENU_EXTRA_1", MENU_EXTRA_2 = "MENU_EXTRA_2" }
GuiUtils = { getUVs = function(u) return u end }
TabbedMenuFrameElement = {}
function TabbedMenuFrameElement.new(_, mt) return setmetatable({}, mt) end
function TabbedMenuFrameElement:onGuiSetupFinished() end
function TabbedMenuFrameElement:onFrameOpen() end
function TabbedMenuFrameElement:onFrameClose() end
function TabbedMenuFrameElement:setMenuButtonInfoDirty() self.dirty = (self.dirty or 0) + 1 end
local function fakeText() return { setText = function(self, t) self.text = t end, setVisible = function(self, v) self.visible = v end,
    applyProfile = function(self, p) self.profile = p end, getDescendantByName = function(self, n) self[n] = self[n] or {}; return self[n] end } end
local function fakeList() return { reloads = 0, setDataSource = function(l, d) l.source = d end, setDelegate = function(l, d) l.delegate = d end,
    reloadData = function(l) l.reloads = l.reloads + 1 end, setSelectedIndex = function(l, i) l.selected = i end } end
g_pixelSizeScaledX = 1
ShopMenu = { GUI_PROFILE = { SHOP_MONEY = "money", SHOP_MONEY_NEGATIVE = "moneyNegative" } }
MessageType.MONEY_CHANGED = 4
MessageType.FARM_DELETED = 5
function g_messageCenter:unsubscribeAll(target)
    for _, subs in pairs(self.subs) do
        for i = #subs, 1, -1 do if subs[i][2] == target then table.remove(subs, i) end end
    end
end
g_gui = { profiles = {}, loaded = {} }
function g_gui:loadProfiles(path) self.profiles[#self.profiles + 1] = path end
MessageDialog = {}
function MessageDialog.new(target, mt) return setmetatable({}, mt) end
function MessageDialog:onLoad() end
function MessageDialog:onOpen() end
function MessageDialog:close() self.closed = (self.closed or 0) + 1 end
function g_gui:showDialog(name)
    if Stub.dialogShowFails then error("Dialog nicht anzeigbar") end
    self.shown = name
    if Stub.dialogShowNil then return nil end
    self.loaded[name]:onOpen()
    return self.loaded[name]
end
function g_gui:loadGui(path, name, frame)
    self.loaded[name] = frame
    if name == "HWFinanzDialog" then
        if Stub.dialogLoadFails then error("XML kaputt") end
        if Stub.dialogLoadSilent then return end       -- wie im Spiel: Fehler im XML, loadGui wirft nicht
        local function option() return { state = 1, setTexts = function(o, t) o.texts = t end, setState = function(o, i) o.state = i end, getState = function(o) return o.state end } end
        for _, id in ipairs({ "hwfTitle", "hwfPrice", "hwfLabelAnz", "hwfLabelLz", "hwfLine1", "hwfLine2", "hwfLine3", "hwfLine4", "hwfLine5", "hwfLine6", "hwfOk", "hwfBack" }) do frame[id] = fakeText() end
        frame.hwfAnz, frame.hwfLz = option(), option()
        frame:onLoad()
        return
    end
    for _, id in ipairs({ "hwHeaderText", "hwDetailTitle", "hwDetailStatus", "hwDetailText", "hwDetailActions", "currentBalanceText" }) do frame[id] = fakeText() end
    frame.hwList, frame.hwDetailList = fakeList(), fakeList()
    frame.hwDetailImage = { setVisible = function(self, v) self.visible = v end, setImageFilename = function(self, f) self.file = f end }
    frame.subCategoryTabs = { fakeText(), fakeText(), fakeText(), fakeText(), fakeText(), fakeText(), fakeText() }
    frame.subCategoryBox = { maxFlowSize = 500, invalidateLayout = function() end }
    frame.subCategoryPaging = { state = 1, setTexts = function(self, t) self.texts = t end, setSize = function(self, w) self.width = w end,
        getState = function(self) return self.state end,
        setState = function(self, i, force) self.state = i; if force then frame:updateSubCategoryPages(i) end end }
    frame.shopMoneyBox = { flowSizes = { 100 }, invalidateLayout = function() end }
    frame.shopMoneyBoxBg = { setSize = function(self, w) self.width = w end }
    frame:onGuiSetupFinished()
end
-- Spielmenue mit vier Seiten des Spiels; die Einstellungen stehen am Ende
local function seite(name) return { name = name } end
g_inGameMenu = { controlIDs = {}, pages = {}, pageSettings = seite("settings"), pageStatistics = seite("statistics") }
g_inGameMenu.pagingElement = { elements = { seite("map"), g_inGameMenu.pageStatistics, g_inGameMenu.pageSettings }, pages = {},
    updateAbsolutePosition = function() end, updatePageMapping = function() end }
for i, el in ipairs(g_inGameMenu.pagingElement.elements) do g_inGameMenu.pagingElement.pages[i] = { element = el } end
g_inGameMenu.pageFrames = { g_inGameMenu.pagingElement.elements[1], g_inGameMenu.pageStatistics, g_inGameMenu.pageSettings }
function g_inGameMenu.pagingElement:addElement(el) table.insert(self.elements, el); table.insert(self.pages, { element = el }) end
function g_inGameMenu:exposeControlsAsFields() end
function g_inGameMenu:registerPage(frame) self.pages[#self.pages + 1] = frame end
function g_inGameMenu:addPageTab(frame, icon) self.icon = icon; table.insert(self.pageFrames, frame) end
function g_inGameMenu:rebuildTabList() self.rebuilt = true end
YesNoDialog = { show = function(cb, target, text) Stub.dialog = { cb = cb, text = text } end }

-- Laden und Auslieferung (nachgebaut nach RedTape Scheme.lua:350-372 und dem Kauffenster anderer Mods)
VehiclePropertyState = { OWNED = 2, LEASED = 3, MISSION = 4 }
StoreSpecies = { VEHICLE = "vehicle" }
StoreItemUtil = { loadSpecsFromXML = function() end, getDefaultPrice = function(item, cfg) return item.price + ((cfg or {}).extra or 0) end }
g_currentMission.vehicleSystem = { vehicles = {} }
g_currentMission.storeSpawnPlaces, g_currentMission.usedStorePlaces = {}, {}
function Stub.vehicle(farmId, xml, price)
    Stub.vehicleNr = (Stub.vehicleNr or 0) + 1
    local v = { configFileName = xml, ownerFarmId = farmId, price = price, uniqueId = "fz" .. Stub.vehicleNr, sellPrice = math.floor(price * 0.8), objectId = 500 + Stub.vehicleNr }
    function v:getSellPrice() return self.sellPrice end
    function v:getFullName() return "Fahrzeug " .. self.uniqueId end
    function v:getOwnerFarmId() return self.ownerFarmId end
    function v:delete() self.deleted = true end
    function v:setOperatingTime(t) self.operatingTime = t end
    function v:setDamageAmount(d) self.damage = d end
    function v:addWearAmount(w) self.wear = (self.wear or 0) + w end
    function v:getDamageAmount() return self.damage or 0 end
    function v:getWearTotalAmount() return self.wear or 0 end
    table.insert(g_currentMission.vehicleSystem.vehicles, v)
    return v
end
VehicleLoadingData = {}
local VLD_mt = Class(VehicleLoadingData)
function VehicleLoadingData.new() return setmetatable({ isValid = true }, VLD_mt) end
function VehicleLoadingData:setFilename(f) self.filename = f; self.isValid = g_storeManager.items[f] ~= nil end
function VehicleLoadingData:setConfigurations(c) self.cfg = c end
function VehicleLoadingData:setLoadingPlace() end
function VehicleLoadingData:setPropertyState(s) self.state = s end
function VehicleLoadingData:setOwnerFarmId(f) self.farmId = f end
function VehicleLoadingData:load(cb, target, args)
    Stub.lastLoad = self
    if Stub.deliverFails then return cb(target, {}, VehicleLoadingState.ERROR, args) end
    local v = Stub.vehicle(self.farmId, self.filename, g_storeManager.items[self.filename].price)
    v.propertyState, v.cfg = self.state, self.cfg
    cb(target, { v }, VehicleLoadingState.OK, args)
end
-- Kauffenster des Ladens
ShopConfigScreen = {}
local SCS_mt = Class(ShopConfigScreen)
function ShopConfigScreen.new()
    local parent = { children = {}, invalidateLayout = function() end }
    local function button(name)
        local b = { name = name, parent = parent, text = "Kaufen" }
        function b:clone(p) local c = { parent = p }; for k, v in pairs(self) do c[k] = v end; table.insert(p.children, c); return c end
        function b:setText(t) self.text = t end
        function b:setVisible(v) self.visible = v end
        function b:setDisabled(d) self.disabled = d end
        return b
    end
    return setmetatable({ buyButton = button("buyButton"), configurations = {} }, SCS_mt)
end
function ShopConfigScreen:setStoreItem(storeItem, vehicle, saleItem) self.storeItem = storeItem; self.saleItem = saleItem; return "orig" end
function ShopConfigScreen:updateButtons(storeItem, vehicle, saleItem) return "knoepfe" end
InfoDialog = { show = function(text) Stub.info = text; Stub.infos = (Stub.infos or 0) + 1 end }

g_storeManager = { items = {} }
function g_storeManager:getItemByXMLFilename(path) return self.items[path] end

-- I18N: Texte je Mod-Umgebung, wie im Spiel (fehlender Text -> "Missing ...")
I18N = {}
local I18N_mt = Class(I18N)
function I18N:getText(text, modEnv)
    local env = self.texts[modEnv or "_global"] or {}
    local v = env[text]
    if v == nil and modEnv ~= nil then v = self.texts._global[text] end
    if v == nil then return "Missing '" .. tostring(text) .. "' in l10n" end
    return v
end
function I18N:formatMoney(v) return string.format("%d EUR", v) end
g_i18n = setmetatable({ texts = { _global = { finance_other = "Sonstiges", ui_month3 = "Maerz", ui_month9 = "September" } } }, I18N_mt)

-- ------------------------------------------------------------------ XML-Dateien (virtuell)

local xmlHandles = {}
local nextHandle = 0
local function newHandle(h)
    nextHandle = nextHandle + 1
    xmlHandles[nextHandle] = h
    return nextHandle
end
function fileExists(path) return VFS[path] ~= nil end
function loadXMLFile(name, path)
    local stored = VFS[path]
    if type(stored) ~= "table" then return 0 end     -- fehlt oder kaputt (VFS[path] = "KAPUTT")
    local data = {}
    for key, v in pairs(stored) do data[key] = v end
    return newHandle({ path = path, data = data })
end
function createXMLFile(name, path, root)
    if Stub.readOnly then return 0 end
    return newHandle({ path = path, data = { [root] = true } })
end
function saveXMLFile(h)
    local x = xmlHandles[h]
    local copy = {}
    for key, v in pairs(x.data) do copy[key] = v end
    VFS[x.path] = copy
    Stub.writes = (Stub.writes or 0) + 1
end
function delete(h) xmlHandles[h] = nil end
function hasXMLProperty(h, key)
    local data = xmlHandles[h].data
    if data[key] ~= nil then return true end
    local n = #key
    for stored in pairs(data) do
        if string.sub(stored, 1, n) == key then
            local c = string.sub(stored, n + 1, n + 1)
            if c == "." or c == "#" then return true end
        end
    end
    return false
end
local function setter(h, key, v) xmlHandles[h].data[key] = v end
setXMLInt, setXMLFloat, setXMLBool, setXMLString = setter, setter, setter, setter
function getXMLInt(h, key) local v = xmlHandles[h].data[key]; if v == nil then return nil end; return tonumber(v) and math.floor(tonumber(v)) or nil end
function getXMLFloat(h, key) local v = xmlHandles[h].data[key]; if v == nil then return nil end; return tonumber(v) end
function getXMLBool(h, key) local v = xmlHandles[h].data[key]; if v == nil then return nil end; return v == true or v == "true" end
function getXMLString(h, key) local v = xmlHandles[h].data[key]; if v == nil or v == true and not string.find(key, "#") then return nil end; return tostring(v) end

-- ------------------------------------------------------------------ Netz

Event = {}
function Event.new(mt) return setmetatable({}, mt) end
function InitEventClass(cls, name) cls.className = name end

local function writer(kind) return function(stream, v) stream.items[#stream.items + 1] = { kind, v } end end
local function reader(kind) return function(stream)
    local item = stream.items[stream.pos]
    if item == nil or item[1] ~= kind then error("Stream: erwartet " .. kind .. ", gefunden " .. tostring(item and item[1])) end
    stream.pos = stream.pos + 1
    return item[2]
end end
streamWriteString, streamReadString = writer("s"), reader("s")
streamWriteInt32, streamReadInt32 = writer("i"), reader("i")
streamWriteBool, streamReadBool = writer("b"), reader("b")
streamWriteFloat32, streamReadFloat32 = writer("f"), reader("f")

-- Ereignis ueber die Leitung schicken: schreiben, neu anlegen, lesen (ruft run)
function Stub.transmit(event, receivingConnection)
    local stream = { items = {}, pos = 1 }
    event:writeStream(stream, receivingConnection)
    local cls = getmetatable(event).__index
    local copy = cls.emptyNew()
    copy:readStream(stream, receivingConnection)
    return copy, stream
end

-- Verbindung, wie der SERVER sie zu einem Client haelt
function Stub.newConnection(farmId, isAdmin)
    local conn = { sent = {}, isAdmin = isAdmin == true, farmId = farmId }
    function conn:getIsServer() return false end
    function conn:sendEvent(event)
        local stream = { items = {}, pos = 1 }
        event:writeStream(stream, self)
        self.sent[#self.sent + 1] = { class = getmetatable(event).__index, className = getmetatable(event).__index.className, event = event, stream = stream }
    end
    g_currentMission.connectionsToPlayer[conn] = { farmId = farmId }
    return conn
end

-- Verbindung, wie ein CLIENT sie zum Server haelt
Connection = {}
Stub.serverConnection = setmetatable({ getIsServer = function() return true end }, { __index = Connection })
function Connection:sendEvent(event)
    local stream = { items = {}, pos = 1 }
    event:writeStream(stream, self)
    local mt = getmetatable(event)
    Stub.toServer[#Stub.toServer + 1] = { className = mt and mt.__index.className or "fremd", stream = stream, event = event }
end
g_client = { getServerConnection = function() return Stub.serverConnection end }
g_server = isServer and { broadcastEvent = function(_, event)
    for conn in pairs(g_currentMission.connectionsToPlayer) do conn:sendEvent(event) end
end } or nil

-- gespeicherten Datenstrom auf der Gegenseite einspielen
function Stub.deliver(packet, connection)
    local copy = _G[packet.className].emptyNew()     -- Klasse der AKTUELL geladenen Mod, nicht die des Senders
    copy:readStream({ items = packet.stream.items, pos = 1 }, connection)
    return copy
end

-- ------------------------------------------------------------------ Attrappe RedTape (eigene Umgebung E)

function Stub.loadRT()
    local E = {}
    g_modIsLoaded.FS25_RedTape = true
    modVersions.FS25_RedTape = opt("rtVersion", "1.0.3.0")
    g_i18n.texts.FS25_RedTape = { rt_policy_a = "RT-Richtlinie A", rt_scheme_a = "RT-Programm A", rt_ui_policyFine = "Bussgeld" }

    E.RedTape = {}
    function E.RedTape.periodToMonth(period)
        period = period + 2
        if period > 12 then period = period - 12 end
        return period
    end
    function E.RedTape.getCumulativeMonth()
        local month = E.RedTape.periodToMonth(g_currentMission.environment.currentPeriod)
        local year = g_currentMission.environment.currentYear - 1
        if month < 3 then year = year + 1 end
        return (year * 12) + month
    end

    E.RTPolicies = {
        [1] = { id = 1, name = "rt_policy_a", description = "rt_policy_a", report_description = "rt_policy_a",
            probability = 0.8, evaluationInterval = 1,
            activate = function() end,
            evaluate = function(info, policy, farmId, tier)
                Stub.rtLog[#Stub.rtLog + 1] = "eval1:" .. farmId
                if Stub.rtPolicy1Throws then error("RT-Original wirft") end
                return { { cell1 = "orig", cell2 = "", cell3 = "" } }
            end },
    }
    E.RTSchemes = {
        [1] = { id = 1, name = "rt_scheme_a", description = "rt_scheme_a", report_description = "rt_scheme_a",
            duplicationKey = "A", tiers = { [1] = {} }, selectionProbability = 1, availabilityProbability = 1,
            initialise = function() end, selected = function() end,
            evaluate = function() Stub.rtLog[#Stub.rtLog + 1] = "schemeEval1" end },
    }

    E.RTPolicy = {}
    local RTPolicy_mt = Class(E.RTPolicy)
    function E.RTPolicy.new(index)
        return setmetatable({ id = "p" .. tostring(index), policyIndex = index or -1, nextEvaluationMonth = -1,
            evaluationCount = 0, evaluationReports = {} }, RTPolicy_mt)
    end
    function E.RTPolicy:getName() return g_i18n:getText(E.RTPolicies[self.policyIndex].name) end
    function E.RTPolicy:getDescription() return g_i18n:getText(E.RTPolicies[self.policyIndex].description) end
    function E.RTPolicy:getReportDescription() return g_i18n:getText(E.RTPolicies[self.policyIndex].report_description) end
    function E.RTPolicy:evaluate()      -- wie das Original: bricht ab, wenn evaluate wirft oder der Eintrag fehlt
        local info = E.RTPolicies[self.policyIndex]
        local month = E.RedTape.getCumulativeMonth()
        if month < self.nextEvaluationMonth then return end
        for _, farm in pairs(g_farmManager.farmIdToFarm) do
            local report = info.evaluate(info, self, farm.farmId, 1)
            if report ~= nil then
                for _, line in pairs(report) do line.cell1 = tostring(line.cell1 or "") end
            end
            self.evaluationReports[farm.farmId] = report
        end
        self.evaluationCount = self.evaluationCount + 1
        self.nextEvaluationMonth = month + info.evaluationInterval
    end

    E.RTScheme = {}
    local RTScheme_mt = Class(E.RTScheme)
    function E.RTScheme.new(index, farmId)
        return setmetatable({ id = "s" .. tostring(index), schemeIndex = index or -1, farmId = farmId, tier = 1, props = {}, vehicles = {} }, RTScheme_mt)
    end
    function E.RTScheme:getName() return g_i18n:getText(E.RTSchemes[self.schemeIndex].name) end
    function E.RTScheme:getDescription()
        local info = E.RTSchemes[self.schemeIndex]
        if info.descriptionFunction ~= nil then return info.descriptionFunction(info, self) end
        return g_i18n:getText(info.description)
    end
    function E.RTScheme:getReportDescription() return g_i18n:getText(E.RTSchemes[self.schemeIndex].report_description) end
    function E.RTScheme:evaluate()
        local info = E.RTSchemes[self.schemeIndex]
        info.evaluate(info, self, self.tier)
    end

    function E.RTScheme:onSpawnedVehicle(vehicles, state, loadingInfo)
        if state == VehicleLoadingState.OK then
            for _, v in pairs(vehicles) do table.insert(self.vehicles, v) end
        else
            self.failedToLoadVehicles = true
            for _, v in pairs(vehicles) do v.deleted = true end
            if self.vehiclesToLoad == nil then error("invalid argument #1 to 'clear' (table expected, got nil)") end   -- G0 Punkt 8
            self.spawnedVehicles = false
            for _, v in pairs(self.vehicles) do v.deleted = true end
            self.vehicles = {}
        end
    end
    function E.RTScheme:removeVehicles()
        for _, v in pairs(self.vehicles or {}) do v.deleted = true end
        self.vehicles = {}
    end

    E.RTSchemeEndedEvent = {}
    function E.RTSchemeEndedEvent.new(id, farmId) return { rtEnded = id, farmId = farmId, writeStream = function() end } end

    E.RTPolicySystem = { DESIRED_POLICY_COUNT = 1, TIER = { A = 1, B = 2, C = 3, D = 4 } }
    local PS_mt = Class(E.RTPolicySystem)
    function E.RTPolicySystem.new() return setmetatable({ policies = {} }, PS_mt) end
    function E.RTPolicySystem:periodChanged()
        if Stub.rtPolicySystemThrows then error("PolicySystem wirft") end
        for _, policy in ipairs(self.policies) do
            local ok, err = pcall(policy.evaluate, policy)
            if not ok then Stub.note("RedTape Error: policy evaluate failed: " .. tostring(err)) end
        end
        self:generatePolicies()
    end
    function E.RTPolicySystem:generatePolicies()   -- ohne Zufall: nimmt freie Eintraege mit Wahrscheinlichkeit > 0 der Reihe nach
        local inUse = {}
        for _, p in ipairs(self.policies) do inUse[p.policyIndex] = true end
        local ids = {}
        for id in pairs(E.RTPolicies) do ids[#ids + 1] = id end
        table.sort(ids)
        for _, id in ipairs(ids) do
            if #self.policies >= E.RTPolicySystem.DESIRED_POLICY_COUNT then break end
            if not inUse[id] and E.RTPolicies[id].probability > 0 then
                local p = E.RTPolicy.new(id)
                E.RTPolicies[id].activate(E.RTPolicies[id], p, 0)
                table.insert(self.policies, p)
            end
        end
    end

    E.RTSchemeSystem = { OPEN_SCHEMES_PER_TIER = 1 }
    local SS_mt = Class(E.RTSchemeSystem)
    function E.RTSchemeSystem.new() return setmetatable({ availableSchemes = { [1] = {} }, activeSchemesByFarm = {} }, SS_mt) end
    function E.RTSchemeSystem:periodChanged()
        for _, schemes in pairs(self.activeSchemesByFarm) do
            for _, scheme in pairs(schemes) do
                local ok, err = pcall(scheme.evaluate, scheme)
                if not ok then Stub.note("RedTape Error: scheme evaluate failed: " .. tostring(err)) end
            end
        end
        local month = E.RedTape.getCumulativeMonth()
        local expired = {}
        for _, schemes in pairs(self.availableSchemes) do
            for _, scheme in pairs(schemes) do
                local info = E.RTSchemes[scheme.schemeIndex]
                -- wie das Original: ungeschuetzter Zugriff (SchemeSystem.lua:165-166)
                if info.offerMonths ~= nil then
                    table.insert(expired, scheme)
                elseif info.getExpiryMonth ~= nil then
                    local m = info.getExpiryMonth(info, scheme)
                    if m ~= nil and m <= month then table.insert(expired, scheme) end
                end
            end
        end
        for _, scheme in pairs(expired) do
            for _, schemes in pairs(self.availableSchemes) do
                for i = #schemes, 1, -1 do
                    if schemes[i] == scheme then table.remove(schemes, i) end
                end
            end
            Stub.rtLog[#Stub.rtLog + 1] = "expired:" .. scheme.schemeIndex
        end
        Stub.rtLog[#Stub.rtLog + 1] = "schemes"
    end

    E.RTTaxSystem = {}
    local TS_mt = Class(E.RTTaxSystem)
    function E.RTTaxSystem.new() return setmetatable({ lineItems = {} }, TS_mt) end
    function E.RTTaxSystem:periodChanged() Stub.rtLog[#Stub.rtLog + 1] = "tax" end
    function E.RTTaxSystem:getTaxedAmount(lineItem) return math.abs(lineItem.amount) end
    function E.RTTaxSystem:categoriseLineItem(lineItem, st)
        local expense = { vehicleRunningCost = true, propertyMaintenance = true, wagePayment = true, newVehiclesCost = true }
        local income = { harvestIncome = true }
        local ignore = { policyFine = true, taxCost = true }
        if expense[lineItem.statistic] then
            st.totalExpenses = st.totalExpenses + math.abs(lineItem.amount)
        elseif income[lineItem.statistic] then
            st.totalTaxableIncome = st.totalTaxableIncome + math.abs(lineItem.amount)
            st.totalTaxedIncome = st.totalTaxedIncome + self:getTaxedAmount(lineItem, st)
        elseif not ignore[lineItem.statistic] then
            print("Warning: Uncategorised tax line item statistic '" .. tostring(lineItem.statistic) .. "'")
        end
    end
    function E.RTTaxSystem:statement(farmId)
        local st = { totalExpenses = 0, totalTaxableIncome = 0, totalTaxedIncome = 0 }
        for _, item in ipairs(self.lineItems[farmId] or {}) do self:categoriseLineItem(item, st) end
        return st
    end

    E.RTGrantSystem = {}
    local GS_mt = Class(E.RTGrantSystem)
    function E.RTGrantSystem.new() return setmetatable({}, GS_mt) end
    function E.RTGrantSystem:periodChanged() Stub.rtLog[#Stub.rtLog + 1] = "grant" end

    function E.RedTape:loadMap()
        g_currentMission.RedTape = self
        self.PolicySystem = E.RTPolicySystem.new()
        self.SchemeSystem = E.RTSchemeSystem.new()
        self.TaxSystem = E.RTTaxSystem.new()
        self.GrantSystem = E.RTGrantSystem.new()
        g_messageCenter:subscribe(MessageType.PERIOD_CHANGED, E.RedTape.periodChanged)   -- als Wert abonniert
        if Stub.rtSavedPolicies ~= nil then      -- "Spielstand": aktive Richtlinien und Programme
            for _, idx in ipairs(Stub.rtSavedPolicies) do table.insert(self.PolicySystem.policies, E.RTPolicy.new(idx)) end
        end
        if Stub.rtSavedOffers ~= nil then
            for _, idx in ipairs(Stub.rtSavedOffers) do table.insert(self.SchemeSystem.availableSchemes[1], E.RTScheme.new(idx)) end
        end
        if Stub.rtSavedActive ~= nil then
            self.SchemeSystem.activeSchemesByFarm[1] = {}
            for _, idx in ipairs(Stub.rtSavedActive) do table.insert(self.SchemeSystem.activeSchemesByFarm[1], E.RTScheme.new(idx, 1)) end
        end
    end
    function E.RedTape:periodChanged()      -- wie RedTape.lua:150-161: vier ungeschuetzte Aufrufe, dann Zaehler nullen
        local rt = g_currentMission.RedTape
        if not g_currentMission:getIsServer() then return end
        rt.PolicySystem:periodChanged()
        rt.SchemeSystem:periodChanged()
        rt.TaxSystem:periodChanged()
        rt.GrantSystem:periodChanged()
        Stub.rtLog[#Stub.rtLog + 1] = "reset"
    end
    function E.RedTape:onStartMission()
        Farm.changeBalance = Utils.appendedFunction(Farm.changeBalance, function(farm, amount, moneyType)
            if not g_currentMission:getIsServer() or moneyType == nil or moneyType.statistic == "other" then return end
            local tax = g_currentMission.RedTape.TaxSystem
            tax.lineItems[farm.farmId] = tax.lineItems[farm.farmId] or {}
            table.insert(tax.lineItems[farm.farmId], { amount = amount, statistic = moneyType.statistic })
        end)
    end
    FSBaseMission.onStartMission = Utils.prependedFunction(FSBaseMission.onStartMission, E.RedTape.onStartMission)

    local rtTexts = { rt_ui_policyFine = true, finance_policyFine = true }
    I18N.getText = Utils.overwrittenFunction(I18N.getText, function(self, superFunc, text, modEnv)
        if modEnv == nil and rtTexts[text] then return superFunc(self, text, "FS25_RedTape") end
        return superFunc(self, text, modEnv)
    end)

    addModEventListener(E.RedTape)
    Stub.RT = E
    if opt("envAccess", true) then FS25_RedTape = E end
end

-- ------------------------------------------------------------------ Attrappe BankCredit (eigene Umgebung E)

function Stub.loadBC()
    local E = {}
    g_modIsLoaded.FS25_BankCredit = true
    modVersions.FS25_BankCredit = opt("bcVersion", "1.1.0.1")
    g_i18n.texts.FS25_BankCredit = { bank_label_interest = "Kreditzinsen" }
    Stub.assets = { [1] = 200000, [2] = 80000 }
    Stub.income = {}

    table.insert(FinanceStats.statNames, "bankLoanInterest")
    FinanceStats.statNameToIndex.bankLoanInterest = #FinanceStats.statNames

    E.BankCredit = { manager = nil }
    E.IncomeTracker = {}
    local IT_mt = Class(E.IncomeTracker)
    function E.IncomeTracker.new() return setmetatable({}, IT_mt) end
    function E.IncomeTracker:initialize()
        if E.IncomeTracker.TRACKED_STATS == nil then
            E.IncomeTracker.TRACKED_STATS = { harvestIncome = true, schemePayout = true }
        end
        Farm.changeBalance = Utils.appendedFunction(Farm.changeBalance, function(farm, amount, moneyType)
            if E.BankCredit.manager ~= nil then E.BankCredit.manager.incomeTracker:onMoneyChange(amount, farm.farmId, moneyType) end
        end)
    end
    function E.IncomeTracker:onMoneyChange(amount, farmId, moneyType)
        if amount <= 0 then return end
        local stat = moneyType and moneyType.statistic
        if stat == nil or not E.IncomeTracker.TRACKED_STATS[stat] then return end
        Stub.income[farmId] = (Stub.income[farmId] or 0) + amount
    end

    E.LoanService = {}
    -- gezogener Betrag einer Kreditlinie: laeuft bei BankCredit ohne canDisburse (LoanService.lua:389)
    function E.LoanService:drawRevolving(loan, amount)
        loan.restAmount = (loan.restAmount or 0) + amount
        g_currentMission:addMoney(amount, loan.farmId, MoneyType.OTHER, true, true)
        return true
    end
    local LS_mt = Class(E.LoanService)
    function E.LoanService.new() return setmetatable({}, LS_mt) end
    function E.LoanService:collectAll()
        Stub.rtLog[#Stub.rtLog + 1] = "collectAll"
        if Stub.bcCollectThrows then error("collectAll wirft") end
    end

    E.CreditService = {}
    local CS_mt = Class(E.CreditService)
    function E.CreditService.new() return setmetatable({}, CS_mt) end
    function E.CreditService:getLiquidatedAssets(farmId, repository) return Stub.assets[farmId] or 0 end

    local function loadedMission()
        MoneyType.LOAN_INTEREST = MoneyType.register("bankLoanInterest", "bank_label_interest")
        local manager = { incomeTracker = E.IncomeTracker.new(), loanService = E.LoanService.new(), creditService = E.CreditService.new() }
        E.BankCredit.manager = manager
        g_currentMission.bankManager = manager
        manager.incomeTracker:initialize()
        g_messageCenter:subscribe(MessageType.PERIOD_CHANGED, function()
            if g_currentMission:getIsServer() then manager.loanService:collectAll() end
        end, E.BankCredit)
    end
    Mission00.loadMission00Finished = Utils.appendedFunction(Mission00.loadMission00Finished, loadedMission)

    Stub.BC = E
    if opt("envAccess", true) then FS25_BankCredit = E end
end

FS25_RedTape, FS25_BankCredit = nil, nil
HW, HWIds = nil, nil

-- ------------------------------------------------------------------ Ablauf steuern

-- Spielstart: loadMap aller Mods (in Lade-Reihenfolge), loadMission00Finished, onStartMission
function Stub.start()
    for _, l in ipairs(g_modEventListeners) do
        if l.loadMap ~= nil then l:loadMap() end
    end
    Mission00.loadMission00Finished()
    FSBaseMission.onStartMission()
end

-- einen Monat weiter und PERIOD_CHANGED ausloesen
function Stub.nextMonth(n)
    for _ = 1, (n or 1) do
        local env = g_currentMission.environment
        env.currentPeriod = env.currentPeriod + 1
        if env.currentPeriod > 12 then
            env.currentPeriod = 1
            env.currentYear = env.currentYear + 1
        end
        g_messageCenter:publish(MessageType.PERIOD_CHANGED)
    end
end

-- Monat springen, ohne PERIOD_CHANGED fuer die uebersprungenen Monate
function Stub.skipMonths(n)
    local env = g_currentMission.environment
    for _ = 1, n do
        env.currentPeriod = env.currentPeriod + 1
        if env.currentPeriod > 12 then
            env.currentPeriod = 1
            env.currentYear = env.currentYear + 1
        end
    end
end

function Stub.update(ms)
    for _, l in ipairs(g_modEventListeners) do
        if l.update ~= nil then l:update(ms) end
    end
end

function Stub.save() FSCareerMissionInfo.saveToXMLFile() end

function Stub.join(connection) FSBaseMission.onConnectionFinishedLoading(g_currentMission, connection) end

-- kleines Beispielmodul gegen den Vertrag (fuer Kern-Tests). Liefert die Definition.
function Stub.probeModule(extra)
    local def = {
        id = "probe", bausteine = { "K0" }, needs = { redTape = false, bankCredit = false },
        settings = { { "K0", "betrag", 100, 0, 1000 } },
        calls = {}, state = { zaehler = 0 },
        reconcile = function(ctx) end,
    }
    local function rec(name) return function(...) def.calls[#def.calls + 1] = name; def["last_" .. name] = { ... } end end
    def.onRegister, def.onBankReady, def.onStart = rec("onRegister"), rec("onBankReady"), rec("onStart")
    def.onMonth = function(ctx, monat) def.calls[#def.calls + 1] = "onMonth:" .. monat end
    def.onBankMonth = function(ctx, monat) def.calls[#def.calls + 1] = "onBankMonth:" .. monat end
    def.reconcile = rec("reconcile")
    def.onSave = function(xmlFile, key) setXMLInt(xmlFile, key .. "#zaehler", def.state.zaehler) end
    def.onLoad = function(xmlFile, key, version) def.state.zaehler = getXMLInt(xmlFile, key .. "#zaehler") or 0; def.loadedVersion = version end
    def.encodeState = function(farmId) return HW.codec.encode({ farm = farmId, zaehler = def.state.zaehler }) end
    def.applyState = function(farmId, text) def.applied = { farmId = farmId, data = HW.codec.decode(text) } end
    def.onAction = function(farmId, name, args, isAdmin) def.action = { farmId = farmId, name = name, args = args, isAdmin = isAdmin }; return true end
    def.teardown = rec("teardown")
    for key, v in pairs(extra or {}) do def[key] = v end
    return def
end
