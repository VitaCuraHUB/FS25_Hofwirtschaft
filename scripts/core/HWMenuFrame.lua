-- FS25_Hofwirtschaft - Menue: die Seite im Spielmenue (Bauplan 2.2, AP5). Gehoert dem Kern. Nur Client.
-- Einhaengen nach dem Muster RedTape/Courseplay; genau diese Schritte hat die Probe im G0-Lauf auf Alex'
-- Client ohne Fehler ausgefuehrt (G0 Punkt 7). Die Seite ist bewusst schlicht: eine Liste mit drei Spalten.
-- Bedienung ueber die Knopfleiste unten:
--   "Naechster Reiter"   wechselt Uebersicht -> Mein Hof -> Bank & Vertraege -> Jahr (-> Verwaltung fuer Admins)
--   "Ausfuehren"         fuehrt die markierte Zeile aus, wenn sie mit ">" beginnt (bei heiklen Aktionen mit Rueckfrage)
--   "Aktualisieren"      holt die Daten neu vom Server
-- Die Zeilen selbst kommen aus HWMenu.lua (dort offline getestet).
-- UNGETESTET im Spiel: alles in dieser Datei ausser den Einhaenge-Schritten (Liste, Knopfleiste, Dialoge).

HWMenuFrame = { installed = false }

local F = HWMenuFrame

local function T(key, ...) return HW.menu.text(key, ...) end

-- Klasse erst auf dem Client anlegen (auf dem Dedicated Server wird sie nie gebraucht)
local function createFrame()
    local cls = {}
    local mt = Class(cls, TabbedMenuFrameElement)
    local frame = TabbedMenuFrameElement.new(nil, mt)
    frame.name = "hwMenuFrame"
    frame.hwTab = 1
    frame.hwRows = {}
    frame.hwSelected = 1

    -- Datenquelle der Liste
    function cls:getNumberOfSections() return 1 end
    function cls:getNumberOfItemsInSection(list, section) return #self.hwRows end
    function cls:getTitleForSectionHeader(list, section) return "" end
    function cls:populateCellForItemInSection(list, section, index, cell)
        local row = self.hwRows[index] or {}
        local c1, c2, c3 = tostring(row.c1 or ""), tostring(row.c2 or ""), tostring(row.c3 or "")
        -- Zeilen ohne zweite und dritte Spalte duerfen die ganze Breite nutzen (lange Saetze der Module)
        local wide = cell:getAttribute("wide")
        local breit = wide ~= nil and c2 == "" and c3 == ""
        if wide ~= nil then wide:setText(breit and c1 or "") end
        cell:getAttribute("cell1"):setText(breit and "" or c1)
        cell:getAttribute("cell2"):setText(c2)
        cell:getAttribute("cell3"):setText(c3)
    end
    function cls:onListSelectionChanged(list, section, index)
        self.hwSelected = index
        self:hwUpdateButtons()
    end

    function cls:hwFarmId() return HW.net.ownFarmId() end

    function cls:hwTabs() return HW.menu.tabs(HW.menu.isAdminClient()) end

    function cls:hwReload()
        local tabs = self:hwTabs()
        if self.hwTab > #tabs then self.hwTab = 1 end
        local tab = tabs[self.hwTab]
        self.hwRows = HW.menu.rows(self:hwFarmId(), tab, HW.menu.isAdminClient())
        if self.hwSelected > #self.hwRows then self.hwSelected = 1 end
        if self.hwTabText ~= nil then self.hwTabText:setText(string.format("%s  (%d/%d)", T("hw_core_tab_" .. tab), self.hwTab, #tabs)) end
        if self.hwHeaderText ~= nil then self.hwHeaderText:setText(T("hw_core_titel")) end
        if self.hwList ~= nil then self.hwList:reloadData() end
        self:hwUpdateButtons()
    end

    function cls:hwUpdateButtons()
        local row = self.hwRows[self.hwSelected]
        if self.hwBtnRun ~= nil then self.hwBtnRun.disabled = not (row ~= nil and row.action ~= nil) end
        self:setMenuButtonInfoDirty()
    end

    function cls:hwNextTab()
        self.hwTab = self.hwTab + 1
        self.hwSelected = 1
        self:hwReload()
    end

    function cls:hwRefresh()
        HW.net.sendAction("core", "menu", {})
        self:hwReload()
    end

    -- Fragen einer Aktion der Reihe nach stellen (Auswahldialog des Spiels, wie in ServerRules), dann senden
    function cls:hwAsk(row, i, antworten)
        local fragen = row.action.wahl or {}
        if i > #fragen then
            local args = HW.menu.choiceArgs(row.action, antworten)
            if args ~= nil then HW.menu.run(row, args) end
            return
        end
        local frage = fragen[i]
        OptionDialog.show(function(index)
            if index == nil or index < 1 then return end      -- abgebrochen: nichts senden
            antworten[i] = index
            self:hwAsk(row, i + 1, antworten)
        end, T("hw_core_titel"), T(frage.titel or "hw_core_wahl"), HW.menu.choiceTexts(frage))
    end

    function cls:hwRun()
        local row = self.hwRows[self.hwSelected]
        if row == nil or row.action == nil then return end
        local function go()
            if type(row.action.wahl) == "table" and #row.action.wahl > 0 then
                self:hwAsk(row, 1, {})
            else
                HW.menu.run(row)
            end
        end
        if row.action.confirm then
            YesNoDialog.show(function(yes)
                if yes then go() end
            end, nil, T("hw_core_rueckfrage", tostring(row.c1)))
        else
            go()
        end
    end

    function cls:getMenuButtonInfo() return self.hwButtons end

    function cls:onGuiSetupFinished()
        TabbedMenuFrameElement.onGuiSetupFinished(self)
        if self.hwList ~= nil then
            self.hwList:setDataSource(self)
            self.hwList:setDelegate(self)
        end
    end

    function cls:onFrameOpen()
        TabbedMenuFrameElement.onFrameOpen(self)
        HW.menu.onChanged = function() self:hwReload() end
        HW.net.sendAction("core", "menu", {})
        self:hwReload()
    end

    function cls:onFrameClose()
        TabbedMenuFrameElement.onFrameClose(self)
        HW.menu.onChanged = nil
    end

    frame.hwBtnRun = { inputAction = InputAction.MENU_ACTIVATE, text = T("hw_core_btn_ausfuehren"),
        callback = function() frame:hwRun() end, disabled = true }
    frame.hwButtons = {
        { inputAction = InputAction.MENU_BACK },
        frame.hwBtnRun,
        { inputAction = InputAction.MENU_EXTRA_1, text = T("hw_core_btn_reiter"), callback = function() frame:hwNextTab() end },
        { inputAction = InputAction.MENU_EXTRA_2, text = T("hw_core_btn_aktualisieren"), callback = function() frame:hwRefresh() end },
    }
    return frame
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
        step = "updatePageMapping"
        menu.pagingElement:updateAbsolutePosition()
        menu.pagingElement:updatePageMapping()
        step = "registerPage"
        menu:registerPage(frame, nil, function() return true end)
        step = "addPageTab"
        menu:addPageTab(frame, Utils.getFilename("icon_hofwirtschaft.dds", HW.dir), GuiUtils.getUVs({ 0, 0, 1024, 1024 }))
        step = "rebuildTabList"
        menu:rebuildTabList()
        F.frame = frame
        F.installed = true
        HW.log("core", "Menueseite Hofwirtschaft eingehaengt")
    end)
    if not ok then
        HW.warnOnce("menupage", "Menueseite nicht eingehaengt, Schritt '" .. step .. "': " .. tostring(err))
    end
    return F.installed
end
