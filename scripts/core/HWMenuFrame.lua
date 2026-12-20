-- FS25_Hofwirtschaft - Menue: die Seite im Spielmenue (ab 0.3.90 neu). Gehoert dem Kern. Nur Client.
-- Aufbau wie RedTapes und BankCredits Seiten, gebaut aus den Bausteinen und Profilen des Grundspiels:
--   Kopfzeile mit Titel und Kontostand
--   Reiterleiste mit Pfeilen: Uebersicht | Mein Hof | Bank und Vertraege | Jahr | Verwaltung
--   links die Liste der Eintraege, rechts das Detailfeld (Ueberschrift, Stand, Beschreibung, Bild, Tabelle)
--   Aktionen des gewaehlten Eintrags als Knoepfe in der Fussleiste; mehr als drei -> "Weitere Aktionen"
-- Die Eintraege selbst kommen aus HWMenu.lua (U.entries, offline getestet).
-- Im Spiel gelaufen (Lauf 0.3.91): Einhaengen vor den Einstellungen, Reiterleiste, Kontostand, beide Listen,
-- Fussleiste, Auswahldialog. UNGETESTET (0.3.93): Themen-Bloecke, Umbruch, neues Symbol, Reiterbreite.

HWMenuFrame = { installed = false }

local F = HWMenuFrame
local TAB_KEYS = { "uebersicht", "hof", "bank", "jahr", "admin" }

local function T(key, ...) return HW.menu.text(key, ...) end

local function setText(element, text)
    if element ~= nil and element.setText ~= nil then element:setText(tostring(text or "")) end
end

-- Klasse erst auf dem Client anlegen (auf dem Dedicated Server wird sie nie gebraucht)
local function createFrame()
    local cls = {}
    local mt = Class(cls, TabbedMenuFrameElement)
    local frame = TabbedMenuFrameElement.new(nil, mt)
    frame.name = "hwMenuFrame"
    frame.hwTab = 1
    frame.hwEntries = {}
    frame.hwShown = {}
    frame.hwSelected = 1
    frame.hwButtons = { { inputAction = InputAction.MENU_BACK } }

    -- ---------------------------------------------------------------- Daten

    function cls:hwFarmId() return HW.net.ownFarmId() end

    function cls:hwEntry() return self.hwEntries[self.hwSelected] end

    function cls:hwTabKey()
        return TAB_KEYS[self.hwTab] or TAB_KEYS[1]
    end

    -- beide Listen haengen an der Seite; welche gefragt ist, sagt das Listen-Element
    function cls:getNumberOfSections() return 1 end
    function cls:getTitleForSectionHeader() return "" end
    function cls:getNumberOfItemsInSection(list)
        if list == self.hwDetailList then return #self.hwShown end
        return #self.hwEntries
    end
    function cls:populateCellForItemInSection(list, section, index, cell)
        if list == self.hwDetailList then
            -- Anzeigezeilen aus HW.menu.displayRows: Fliesstext, Zwischenueberschrift, Text+Betrag, drei Spalten, Leerzeile
            local row = self.hwShown[index] or { kind = "leer" }
            local k = row.kind
            setText(cell:getAttribute("head"), k == "kopf" and row.c1 or "")
            setText(cell:getAttribute("wide"), k == "text" and row.c1 or "")
            setText(cell:getAttribute("long"), k == "betrag" and row.c1 or "")
            setText(cell:getAttribute("cell1"), k == "zeile" and row.c1 or "")
            setText(cell:getAttribute("cell2"), k == "zeile" and row.c2 or "")
            setText(cell:getAttribute("cell3"), (k == "zeile" or k == "betrag") and row.c3 or "")
            -- feine Linie unter Zeilen mit Wert und unter Ueberschriften
            pcall(function()
                local line = cell:getAttribute("line")
                if line ~= nil then line:setVisible(k == "zeile" or k == "kopf" or k == "betrag") end
            end)
        else
            local e = self.hwEntries[index] or {}
            setText(cell:getAttribute("group"), e.kopf and e.titel or "")
            setText(cell:getAttribute("title"), e.kopf and "" or e.titel)
            setText(cell:getAttribute("status"), e.kopf and "" or e.status)
        end
    end
    function cls:onListSelectionChanged(list, section, index)
        if list == self.hwDetailList then return end
        local e = self.hwEntries[index]
        -- eine Zwischenueberschrift ist kein Eintrag: zum naechsten echten Eintrag springen
        if e ~= nil and e.kopf then
            local ziel = self:hwNextEntry(index)
            if ziel ~= index then
                pcall(function() self.hwList:setSelectedIndex(ziel) end)
                index = ziel
            end
        end
        if index ~= self.hwSelected then
            self.hwSelected = index
            self:hwShowDetail()
        end
    end

    -- naechster echter Eintrag ab index (vorwaerts, sonst rueckwaerts)
    function cls:hwNextEntry(index)
        for i = index, #self.hwEntries do
            if not self.hwEntries[i].kopf then return i end
        end
        for i = index, 1, -1 do
            if not self.hwEntries[i].kopf then return i end
        end
        return index
    end

    -- ---------------------------------------------------------------- Anzeige

    function cls:hwReload()
        local isAdmin = HW.menu.isAdminClient()
        self.hwEntries = HW.menu.entries(self:hwFarmId(), self:hwTabKey(), isAdmin)
        if self.hwSelected > #self.hwEntries then self.hwSelected = 1 end
        self.hwSelected = self:hwNextEntry(self.hwSelected)
        setText(self.hwHeaderText, T("hw_core_titel"))
        if self.hwList ~= nil then
            self.hwList:reloadData()
            pcall(function() self.hwList:setSelectedIndex(self.hwSelected) end)
        end
        self:hwShowDetail()
    end

    function cls:hwShowDetail()
        local e = self:hwEntry() or { titel = "", status = "", text = "", rows = {}, actions = {} }
        setText(self.hwDetailTitle, e.titel)
        setText(self.hwDetailStatus, e.status)
        self.hwShown = HW.menu.displayRows(e)
        local image = HW.menu.imageOf(e.bild)
        if self.hwDetailImage ~= nil then
            pcall(function()
                self.hwDetailImage:setVisible(image ~= nil)
                if image ~= nil then self.hwDetailImage:setImageFilename(image) end
            end)
        end
        if self.hwDetailList ~= nil then self.hwDetailList:reloadData() end
        self:hwUpdateButtons()
    end

    -- Fussleiste: bis zu drei Aktionen direkt; sind es mehr, zwei direkt und "Weitere Aktionen" als Auswahl
    function cls:hwUpdateButtons()
        local e = self:hwEntry()
        local actions = (e ~= nil and e.actions) or {}
        local inputs = { InputAction.MENU_ACTIVATE, InputAction.MENU_EXTRA_1, InputAction.MENU_EXTRA_2 }
        local buttons = { { inputAction = InputAction.MENU_BACK } }
        local direkt = #actions <= 3 and #actions or 2
        for i = 1, direkt do
            local a = actions[i]
            buttons[#buttons + 1] = { inputAction = inputs[i], text = a.titel, callback = function() self:hwRun(a) end }
        end
        if #actions > 3 then
            buttons[#buttons + 1] = { inputAction = inputs[3], text = T("hw_core_btn_weitere"), callback = function() self:hwMore() end }
        end
        self.hwButtons = buttons
        self:setMenuButtonInfoDirty()
    end

    function cls:getMenuButtonInfo() return self.hwButtons end

    -- ---------------------------------------------------------------- Aktionen

    -- Fragen einer Aktion der Reihe nach stellen (Auswahldialog des Spiels), dann senden
    function cls:hwAsk(a, i, antworten)
        local fragen = a.action.wahl or {}
        if i > #fragen then
            local args = HW.menu.choiceArgs(a.action, antworten)
            if args ~= nil then HW.menu.runAction(a, args) end
            return
        end
        local frage = fragen[i]
        OptionDialog.show(function(index)
            if index == nil or index < 1 then return end      -- abgebrochen: nichts senden
            antworten[i] = index
            self:hwAsk(a, i + 1, antworten)
        end, T("hw_core_titel"), T(frage.titel or "hw_core_wahl"), HW.menu.choiceTexts(frage))
    end

    function cls:hwRun(a)
        if a == nil or a.action == nil then return end
        local function go()
            if type(a.action.wahl) == "table" and #a.action.wahl > 0 then
                self:hwAsk(a, 1, {})
            else
                HW.menu.runAction(a)
            end
        end
        if a.action.confirm then
            YesNoDialog.show(function(yes)
                if yes then go() end
            end, nil, T("hw_core_rueckfrage", tostring(a.titel)))
        else
            go()
        end
    end

    function cls:hwMore()
        local e = self:hwEntry()
        if e == nil or #e.actions == 0 then return end
        local namen = {}
        for i, a in ipairs(e.actions) do namen[i] = a.titel end
        OptionDialog.show(function(index)
            if index == nil or index < 1 or e.actions[index] == nil then return end
            self:hwRun(e.actions[index])
        end, T("hw_core_titel"), T("hw_core_btn_weitere"), namen)
    end

    -- ---------------------------------------------------------------- Reiter

    function cls:hwSetTab(i)
        if self.subCategoryPaging ~= nil then
            pcall(function() self.subCategoryPaging:setState(i, true) end)
        end
        if self.hwTab ~= i then
            self.hwTab = i
            self.hwSelected = 1
            self:hwReload()
        end
    end
    function cls:onClickTab1() self:hwSetTab(1) end
    function cls:onClickTab2() self:hwSetTab(2) end
    function cls:onClickTab3() self:hwSetTab(3) end
    function cls:onClickTab4() self:hwSetTab(4) end
    function cls:onClickTab5() self:hwSetTab(5) end

    -- vom Umschalter mit den Pfeilen (und von setState) gerufen
    function cls:updateSubCategoryPages(state)
        local i = tonumber(state) or 1
        if self.subCategoryPaging ~= nil and self.subCategoryPaging.getState ~= nil then
            i = self.subCategoryPaging:getState() or i
        end
        if i ~= self.hwTab then
            self.hwTab = i
            self.hwSelected = 1
            self:hwReload()
        end
    end

    function cls:hwSetupTabs()
        if self.subCategoryTabs == nil or self.subCategoryPaging == nil then return end
        local texts = {}
        for i, tab in pairs(self.subCategoryTabs) do
            -- die Beschriftung steht schon im XML: nur so bekommt der Reiter (und seine Markierung) die Breite des Textes
            tab:setVisible(true)
            local function selected() return i == self.subCategoryPaging:getState() end
            local bg = tab:getDescendantByName("background")
            if bg ~= nil then bg.getIsSelected = selected end
            tab.getIsSelected = selected
            texts[#texts + 1] = tostring(i)
        end
        self.subCategoryBox:invalidateLayout()
        self.subCategoryPaging:setTexts(texts)
        self.subCategoryPaging:setSize(self.subCategoryBox.maxFlowSize + 140 * g_pixelSizeScaledX)
    end

    -- ---------------------------------------------------------------- Kontostand

    function cls:hwMoney()
        local farm = g_farmManager:getFarmById(self:hwFarmId())
        if farm == nil or self.currentBalanceText == nil then return end
        pcall(function()
            local profile = farm.money <= -1 and ShopMenu.GUI_PROFILE.SHOP_MONEY_NEGATIVE or ShopMenu.GUI_PROFILE.SHOP_MONEY
            self.currentBalanceText:applyProfile(profile, nil, true)
        end)
        setText(self.currentBalanceText, g_i18n:formatMoney(farm.money, 0, true, false))
        pcall(function()
            self.shopMoneyBox:invalidateLayout()
            self.shopMoneyBoxBg:setSize(self.shopMoneyBox.flowSizes[1] + 60 * g_pixelSizeScaledX)
        end)
    end

    -- ---------------------------------------------------------------- Lebenslauf der Seite

    function cls:onGuiSetupFinished()
        TabbedMenuFrameElement.onGuiSetupFinished(self)
        for _, list in ipairs({ self.hwList, self.hwDetailList }) do
            list:setDataSource(self)
            list:setDelegate(self)
        end
    end

    function cls:onFrameOpen()
        TabbedMenuFrameElement.onFrameOpen(self)
        local ok, err = pcall(function() self:hwSetupTabs() end)
        if not ok then HW.warnOnce("menutabs", "Reiterleiste der Menueseite: " .. tostring(err)) end
        pcall(function() self:hwMoney() end)
        if g_messageCenter ~= nil and MessageType ~= nil and MessageType.MONEY_CHANGED ~= nil then
            g_messageCenter:subscribe(MessageType.MONEY_CHANGED, self.hwMoney, self)
        end
        HW.menu.onChanged = function() self:hwReload() end
        HW.net.sendAction("core", "menu", {})
        self:hwReload()
    end

    function cls:onFrameClose()
        TabbedMenuFrameElement.onFrameClose(self)
        HW.menu.onChanged = nil
        if g_messageCenter ~= nil and g_messageCenter.unsubscribeAll ~= nil then g_messageCenter:unsubscribeAll(self) end
    end

    return frame
end

-- Seite an die Stelle VOR den Einstellungen ruecken (die Einstellungen bleiben der letzte Eintrag).
-- Drei Listen des Spielmenues fuehren die Reihenfolge; gleiche Umsortierung wie beim Einhaengen der Fremd-Mods.
local function moveBefore(menu, frame, anchor)
    if anchor == nil then return false end
    local function move(list, pick)
        local from, to = nil, nil
        for i, item in ipairs(list) do
            local el = pick(item)
            if el == frame then from = i end
            if el == anchor then to = i end
        end
        if from == nil or to == nil or from == to then return end
        local item = table.remove(list, from)
        if from < to then to = to - 1 end
        table.insert(list, to, item)
    end
    move(menu.pagingElement.elements, function(x) return x end)
    move(menu.pagingElement.pages, function(x) return x.element end)
    if menu.pageFrames ~= nil then move(menu.pageFrames, function(x) return x end) end
    return true
end

-- Phase 3, nur Client. Jeder Schritt wird geloggt, wenn er scheitert; das Spiel laeuft dann ohne Seite weiter.
function F.install()
    if F.installed or g_dedicatedServer ~= nil then return false end
    local step = "start"
    local ok, err = pcall(function()
        local menu = g_inGameMenu
        if menu == nil or menu.hwMenuFrame ~= nil then
            F.installed = menu ~= nil
            return
        end
        step = "Profile"
        g_gui:loadProfiles(HW.dir .. "gui/guiProfiles.xml")
        step = "Klasse"
        local frame = createFrame()
        step = "loadGui"
        g_gui:loadGui(HW.dir .. "gui/HWMenuFrame.xml", "hwMenuFrame", frame, true)
        step = "controlIDs"
        if menu.controlIDs ~= nil then menu.controlIDs["hwMenuFrame"] = nil end
        menu.hwMenuFrame = frame
        step = "addElement"
        menu.pagingElement:addElement(frame)
        step = "exposeControlsAsFields"
        menu:exposeControlsAsFields("hwMenuFrame")
        step = "einsortieren"
        local sorted = false
        pcall(function() sorted = moveBefore(menu, frame, menu.pageSettings) end)
        step = "updatePageMapping"
        menu.pagingElement:updateAbsolutePosition()
        menu.pagingElement:updatePageMapping()
        step = "registerPage"
        menu:registerPage(frame, nil, function() return true end)
        step = "addPageTab"
        -- weisse Form auf durchsichtigem Grund (das Spiel faerbt Menue-Symbole selbst ein)
        menu:addPageTab(frame, Utils.getFilename("images/menuIcon.dds", HW.dir), GuiUtils.getUVs({ 0, 0, 1024, 1024 }))
        step = "einsortieren2"
        pcall(function() sorted = moveBefore(menu, frame, menu.pageSettings) or sorted end)
        step = "rebuildTabList"
        menu:rebuildTabList()
        F.frame = frame
        F.installed = true
        HW.log("core", "Menueseite Hofwirtschaft eingehaengt" .. (sorted and " (vor den Einstellungen)" or " (am Ende - Einstellungen nicht gefunden)"))
    end)
    if not ok then
        HW.warnOnce("menupage", "Menueseite nicht eingehaengt, Schritt '" .. step .. "': " .. tostring(err))
    end
    return F.installed
end
