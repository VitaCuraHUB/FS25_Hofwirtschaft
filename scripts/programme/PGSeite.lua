-- FS25_Hofwirtschaft - Modul 2 Programme: die Menueseite "Foerderung". Nur Spieler-PC.
--   Kopf mit Titel und Kontostand, Reiter Angebote | Laeuft | Zuschuesse, darunter EINE Spalte mit grossen Karten
--   (SmoothList, drei je Bildschirm), Knoepfe der gewaehlten Karte in der Fussleiste, jeder mit Rueckfrage.
-- Die Karten baut der Server (PGKarten.lua), sie kommen mit dem Zustand "pg" (PG.client[farmId].karten).
-- Aufbau und Bedienung wie HWMenuFrame.lua. Rein rechnende Teile (HWFoerder.*) sind offline getestet; das Aussehen,
-- Maus, Tastatur und Controller sind im Spiel UNGETESTET.
-- NIE menu:updatePages() o. ae. bei geschlossenem Menue aufrufen (hat den Beitritt blockiert). Nur ASCII.

HWFoerder = { installed = false, TABS = { "angebot", "laeuft", "zuschuss" } }

local S = HWFoerder

-- Farben (linear)
S.FARBEN = {
    testen = { 0.02000, 0.26000, 0.62000, 1 }, aufgabe = { 0.91000, 0.30000, 0.01000, 1 }, geld = { 0.22323, 0.40724, 0.00368, 1 },
    endet = { 0.85000, 0.60000, 0.02000, 1 }, grau = { 0.18000, 0.18000, 0.18000, 1 }, weiss = { 1, 1, 1, 1 },
    label = { 0.45000, 0.45000, 0.45000, 1 }, blass = { 0.32000, 0.32000, 0.32000, 1 }, warnung = { 0.91000, 0.45000, 0.02000, 1 },
}
local C = S.FARBEN

local function T(key, ...) return HW.menu.text(key, ...) end

-- Wort und Farbe der Karte
function S.wort(k)
    if k.status == "gesperrt" then return "hw_pgs_wort_" .. (k.sorte or "geld"), "grau" end
    if k.status == "geschafft" then return "hw_pgs_wort_geschafft", "geld" end
    if k.status == "endet" then return "hw_pgs_wort_endet", "endet" end
    if k.status == "wartet" and string.sub(tostring(k.id), 1, 6) == "waise:" then return "hw_pgs_wort_waise", "endet" end
    if k.status == "zugesagt" then return "hw_pgs_wort_zugesagt", "geld" end
    if k.status == "gezahlt" then return "hw_pgs_wort_gezahlt", "geld" end
    local sorte = k.sorte or "geld"
    local farbe = (sorte == "testen" or sorte == "aufgabe") and sorte or "geld"
    return "hw_pgs_wort_" .. sorte, farbe
end

-- Karten eines Reiters (nil = noch keine Daten vom Server)
function S.karten(farmId, reiter)
    local c = PG.client ~= nil and PG.client[farmId] or nil
    if c == nil or c.karten == nil then return nil end
    local out = {}
    for _, k in ipairs(c.karten) do
        if type(k) == "table" and k.reiter == reiter then out[#out + 1] = k end
    end
    return out
end

-- der freundliche Satz eines leeren Reiters
function S.leerText(farmId, reiter, karten)
    if farmId == nil or farmId == 0 then return T("hw_pgs_leer_hof") end
    if karten == nil then return T("hw_pgs_leer_laedt") end
    return T("hw_pgs_leer_" .. reiter)
end

-- Ersatzzeichen, wenn es kein Bild gibt (nie eine leere Flaeche): Feld, Tier, Geld, sonst neutral
function S.zeichen(k)
    if k.sorte == "geld" or k.sorte == nil then
        if k.revier == "tiere" then return "Tier" end
        if k.revier == "feld" then return "Feld" end
        return "Geld"
    end
    return "Neutral"
end

-- Breiten der Textfelder in den Karten (Bezugs-Pixel, mit etwas Reserve fuer die Schaetzung)
local RAND = 0.95

local function zuBreit(text, breite, groesse, bold)
    return HW.menu.textWidth(tostring(text or ""), groesse, bold) > breite * RAND
end

-- bricht ein Text in der normalen Karte um?
function S.umbricht(i)
    for n = 1, 4 do
        if zuBreit(i.zeilen[n], 1025, 18) then return true end
    end
    return zuBreit(string.upper(i.titel or ""), 1185, 24, true) or zuBreit(i.grund, 1185, 18, true) or zuBreit(i.von, 915, 16)
end

-- Kartenart: mehrere Geraete -> alle Bilder; langer Text -> hoehere Karte; sonst drei je Bildschirm
function S.zellart(i)
    if #i.bilder > 1 then return "karteMehr" end
    if S.umbricht(i) then return "karteLang" end
    return "karte"
end

S.BILDER = 8          -- Plaetze nebeneinander; gibt es mehr, nennt der letzte alle uebrigen Namen

-- Belegung der Plaetze: { pfad, name }
function S.plaetze(bilder)
    local out = {}
    for n, g in ipairs(bilder) do
        if n <= S.BILDER then
            out[n] = { pfad = g.pfad, name = g.name }
        else
            out[S.BILDER].name = out[S.BILDER].name .. " + " .. g.name
        end
    end
    return out
end

-- Inhalt einer Karte als fertige Texte (in der Sprache des Spielers)
function S.inhalt(k)
    local wort, farbe = S.wort(k)
    local von = HW.menu.cell(k.von)
    if k.revier == "feld" or k.revier == "tiere" then
        local r = T("hw_pgs_revier_" .. k.revier)
        von = von ~= "" and (von .. "  -  " .. r) or r
    end
    local b = k.balken
    local ratio = nil
    if type(b) == "table" and (tonumber(b.soll) or 0) > 0 then
        ratio = math.max(0, math.min(1, (tonumber(b.ist) or 0) / b.soll))
    end
    local bilder = {}
    for _, g in ipairs(type(k.bilder) == "table" and k.bilder or {}) do
        bilder[#bilder + 1] = { pfad = g.pfad, name = HW.menu.cell(g.name) }
    end
    return { bilder = bilder, zeichen = S.zeichen(k), wort = T(wort), farbe = farbe, von = von, titel = HW.menu.cell(k.titel),
        zeilen = { HW.menu.cell(k.bekommst), HW.menu.cell(k.tust), HW.menu.cell(k.bis), HW.menu.cell(k.ende) },
        ratio = ratio, balkenText = ratio ~= nil and HW.menu.cell(b.text) or "",
        gesperrt = k.status == "gesperrt", haken = k.status == "geschafft",
        grund = (k.status == "gesperrt" or (k.status == "wartet" and k.grund ~= nil)) and HW.menu.cell(k.grund) or nil,
        bild = k.bild }
end

-- Bild zum Shop-Pfad vom Server (der Mod-Ordner liegt auf jedem PC woanders)
function S.bild(pfad)
    if type(pfad) ~= "string" or pfad == "" then return nil end
    local item = PG.shopEintrag(pfad)
    return item ~= nil and item.imageFilename or HW.menu.imageOf(pfad)
end

-- Knoepfe der gewaehlten Karte, hoechstens drei
function S.knoepfe(k)
    local out = {}
    for _, kn in ipairs(k ~= nil and k.knoepfe or {}) do
        if #out < 3 then
            out[#out + 1] = { titel = HW.menu.cell(kn.titel), aktion = kn.aktion, frage = kn.frage, recht = kn.recht,
                aus = not HW.menu.darf(kn.recht) }
        end
    end
    return out
end

-- Vor dem Annehmen am eigenen PC pruefen, was sicher nicht geht (kein Platz am Shop, Hofrolle ...)
function S.sperre(farmId, id)
    local ok, text = pcall(function()
        local ss = PG.schemeSystem()
        for _, offene in pairs(ss ~= nil and ss.availableSchemes or {}) do
            for _, o in pairs(offene) do
                if tostring(o.id) == id then
                    local prog = PG.progFuerIndex(o.schemeIndex)
                    if prog == nil then return nil end
                    return PG.anmeldeSperre(farmId, prog, o)
                end
            end
        end
        return nil
    end)
    if ok then return text end
    return nil
end

-- ------------------------------------------------------------------ Klasse (erst auf dem Client anlegen)

local function setText(element, text)
    if element ~= nil and element.setText ~= nil then element:setText(tostring(text or "")) end
end

local function show(element, visible)
    if element ~= nil and element.setVisible ~= nil then element:setVisible(visible) end
end

local function paint(element, farbe)
    if element == nil or element.setTextColor == nil then return end
    element:setTextColor(farbe[1], farbe[2], farbe[3], farbe[4])
    element.textSelectedColor, element.textFocusedSelectedColor = farbe, farbe
    element.textHighlightedSelectedColor, element.textHighlightedColor, element.textFocusedColor = farbe, farbe, farbe
end

local function faerbe(element, farbe)
    if element == nil then return end
    element.color = { farbe[1], farbe[2], farbe[3], farbe[4] }
end

-- Bild samt vollem Ausschnitt setzen: das Profil baseReference zeigt sonst nur einen Farbpunkt des Bildes (Test im Spiel 27.12.2026)
local function setzeBild(element, datei)
    if element == nil then return end
    pcall(function()
        element:setImageFilename(datei)
        element:setImageUVs(nil, 0, 0, 0, 1, 1, 0, 1, 1)
    end)
end

function S.createFrame()
    local cls = {}
    local mt = Class(cls, TabbedMenuFrameElement)
    local frame = TabbedMenuFrameElement.new(nil, mt)
    frame.name = "hwFoerderFrame"
    frame.hwfTab = 1
    frame.hwfKarten = {}
    frame.hwfSelected = 1
    frame.hwfSelId = nil
    frame.hwfHof = nil
    frame.hwfButtons = { { inputAction = InputAction.MENU_BACK } }

    function cls:hwfFarmId() return HW.net.ownFarmId() end
    function cls:hwfReiter() return S.TABS[self.hwfTab] or S.TABS[1] end
    function cls:hwfKarte() return self.hwfKarten[self.hwfSelected] end

    -- ---------------------------------------------------------------- Liste

    function cls:getNumberOfSections() return 1 end
    function cls:getTitleForSectionHeader() return "" end
    function cls:getNumberOfItemsInSection() return #self.hwfKarten end
    function cls:getCellTypeForItemInSection(list, section, index)
        local k = self.hwfKarten[index]
        if k == nil then return "karte" end
        return S.zellart(S.inhalt(k))
    end

    function cls:populateCellForItemInSection(list, section, index, cell)
        local k = self.hwfKarten[index]
        if k == nil then return end
        local i = S.inhalt(k)
        local gesperrt = i.gesperrt
        local farbe = C[i.farbe] or C.geld
        local function e(name) return cell:getAttribute(name) end
        faerbe(e("streifen"), farbe)
        setText(e("wort"), i.wort)
        paint(e("wort"), farbe == C.grau and C.label or farbe)
        setText(e("von"), i.von)
        paint(e("von"), C.label)
        setText(e("titel"), i.titel)
        paint(e("titel"), gesperrt and C.blass or C.weiss)
        for n = 1, 4 do
            setText(e("w" .. n), i.zeilen[n])
            paint(e("w" .. n), gesperrt and C.blass or C.weiss)
            paint(e("l" .. n), C.label)
        end
        local bild = S.bild(i.bild)
        local img = e("bild")
        if img ~= nil then
            show(img, true)
            setzeBild(img, bild or (HW.dir .. "images/zeichen" .. i.zeichen .. ".dds"))
        end
        if #i.bilder > 1 then
            local plaetze = S.plaetze(i.bilder)
            for n = 1, S.BILDER do
                local p = plaetze[n]
                local gbild, gname = e("gbild" .. n), e("gname" .. n)
                show(gbild, p ~= nil)
                show(gname, p ~= nil)
                if p ~= nil then
                    local datei = S.bild(p.pfad) or (HW.dir .. "images/zeichenNeutral.dds")
                    setzeBild(gbild, datei)
                    setText(gname, p.name)
                    paint(gname, gesperrt and C.blass or C.weiss)
                end
            end
        end
        show(e("schleier"), gesperrt)
        show(e("grund"), i.grund ~= nil)          -- auch bei "wartet" (Nachfrist), dann ohne Grauschleier
        setText(e("grund"), i.grund or "")
        paint(e("grund"), C.warnung)
        local bg, fill = e("balkenBg"), e("balken")
        local mitBalken = i.ratio ~= nil and i.grund == nil
        show(bg, mitBalken)
        show(fill, mitBalken and i.ratio > 0)
        show(e("balkenText"), mitBalken)
        setText(e("balkenText"), i.balkenText)
        if mitBalken and bg ~= nil and fill ~= nil and bg.absSize ~= nil and i.ratio > 0 then
            faerbe(fill, farbe)
            fill:setSize(bg.absSize[1] * i.ratio, nil)
        end
        local haken = e("haken")
        show(haken, i.haken)
        if i.haken then setzeBild(haken, HW.dir .. "images/haken.dds") end
    end

    function cls:onListSelectionChanged(list, section, index)
        if index ~= self.hwfSelected then
            self.hwfSelected = index
            local k = self.hwfKarten[index]
            self.hwfSelId = k ~= nil and k.id or nil
        end
        self:hwfUpdateButtons()
    end

    -- ---------------------------------------------------------------- Anzeige

    function cls:hwfReload()
        local farm = self:hwfFarmId()
        if self.hwfHof ~= farm then     -- Hofwechsel: Auswahl vergessen und den Stand des neuen Hofs anfordern
            self.hwfHof = farm
            self.hwfSelected, self.hwfSelId = 1, nil
            if farm ~= 0 then HW.net.sendAction("pg", "oeffnen", {}) end
        end
        local karten = farm ~= 0 and S.karten(farm, self:hwfReiter()) or nil
        self.hwfKarten = karten or {}
        local ziel = nil
        for i, k in ipairs(self.hwfKarten) do
            if self.hwfSelId ~= nil and k.id == self.hwfSelId then ziel = i break end
        end
        self.hwfSelected = ziel or math.max(1, math.min(self.hwfSelected, #self.hwfKarten))
        self.hwfSelId = self.hwfKarten[self.hwfSelected] ~= nil and self.hwfKarten[self.hwfSelected].id or nil
        setText(self.hwfHeaderText, T("hw_pgs_titel"))
        show(self.hwfLeer, #self.hwfKarten == 0)
        setText(self.hwfLeer, #self.hwfKarten == 0 and S.leerText(farm, self:hwfReiter(), karten) or "")
        if self.hwfList ~= nil then
            local sel = self.hwfSelected
            self.hwfList:reloadData(true)
            if #self.hwfKarten > 0 then pcall(function() self.hwfList:setSelectedIndex(sel) end) end
        end
        self:hwfUpdateButtons()
    end

    function cls:hwfUpdateButtons()
        local inputs = { InputAction.MENU_ACTIVATE, InputAction.MENU_EXTRA_1, InputAction.MENU_EXTRA_2 }
        local buttons = { { inputAction = InputAction.MENU_BACK } }
        local k = self:hwfKarte()
        for i, kn in ipairs(S.knoepfe(k)) do
            buttons[#buttons + 1] = { inputAction = inputs[i], text = kn.titel, disabled = kn.aus,
                callback = function() self:hwfRun(kn, k) end }
        end
        self.hwfButtons = buttons
        self:setMenuButtonInfoDirty()
    end

    function cls:getMenuButtonInfo() return self.hwfButtons end

    -- ---------------------------------------------------------------- Aktionen: Rueckfrage, dann senden

    function cls:hwfRun(kn, k)
        if kn == nil or k == nil then return end
        if kn.aus then
            InfoDialog.show(T("hw_core_knopf_aus", kn.titel, T("hw_core_aus_recht")))
            return
        end
        local hof = self:hwfFarmId()
        if kn.aktion == "annehmen" then
            local sperre = S.sperre(hof, k.id)
            if sperre ~= nil then
                InfoDialog.show(sperre)
                return
            end
        end
        local frage = kn.frage ~= nil and HW.menu.cell(kn.frage) or T("hw_core_rueckfrage", kn.titel)
        local id, aktion = k.id, kn.aktion
        YesNoDialog.show(function(yes)
            -- Hof gewechselt, waehrend der Dialog offen war: die Rueckfrage galt dem alten Hof
            if yes and self:hwfFarmId() == hof then HW.net.sendAction("pg", aktion, { id = id }) end
        end, nil, frage)
    end

    -- Doppelklick: der erste Knopf der Karte (mit Rueckfrage)
    function cls:onDoppelklick()
        local k = self:hwfKarte()
        local kn = S.knoepfe(k)[1]
        if kn ~= nil then self:hwfRun(kn, k) end
    end

    -- ---------------------------------------------------------------- Reiter

    function cls:hwfChangeTab(i)
        if i < 1 or i > #S.TABS then i = 1 end
        if self.hwfTab ~= i then
            self.hwfTab = i
            self.hwfSelected, self.hwfSelId = 1, nil
            self:hwfReload()
        end
    end

    function cls:hwfSetTab(i)
        if self.subCategoryPaging ~= nil then pcall(function() self.subCategoryPaging:setState(i, true) end) end
        self:hwfChangeTab(i)
    end

    function cls:onClickTab1() self:hwfSetTab(1) end
    function cls:onClickTab2() self:hwfSetTab(2) end
    function cls:onClickTab3() self:hwfSetTab(3) end

    function cls:updateSubCategoryPages(state)
        local i = tonumber(state) or 1
        if self.subCategoryPaging ~= nil and self.subCategoryPaging.getState ~= nil then
            i = self.subCategoryPaging:getState() or i
        end
        self:hwfChangeTab(i)
    end

    function cls:hwfSetupTabs()
        if self.subCategoryTabs == nil or self.subCategoryPaging == nil then return end
        local texts = {}
        for i = 1, #S.TABS do texts[i] = tostring(i) end
        for i, tab in pairs(self.subCategoryTabs) do
            tab:setVisible(true)
            local function selected() return i == self.subCategoryPaging:getState() end
            local bg = tab:getDescendantByName("background")
            if bg ~= nil then bg.getIsSelected = selected end
            tab.getIsSelected = selected
        end
        self.subCategoryBox:invalidateLayout()
        self.subCategoryPaging:setTexts(texts)
        self.subCategoryPaging:setSize(self.subCategoryBox.maxFlowSize + 140 * g_pixelSizeScaledX)
        pcall(function() self.subCategoryPaging:setState(self.hwfTab, true) end)
    end

    -- ---------------------------------------------------------------- Kontostand

    function cls:hwfMoney()
        local farm = g_farmManager:getFarmById(self:hwfFarmId())
        if farm == nil or self.currentBalanceText == nil then return end
        pcall(function()
            local profile = farm.money <= -1 and ShopMenu.GUI_PROFILE.SHOP_MONEY_NEGATIVE or ShopMenu.GUI_PROFILE.SHOP_MONEY
            self.currentBalanceText:applyProfile(profile, nil, true)
        end)
        setText(self.currentBalanceText, HW.menu.geld(farm.money))
        pcall(function()
            self.shopMoneyBox:invalidateLayout()
            self.shopMoneyBoxBg:setSize(self.shopMoneyBox.flowSizes[1] + 60 * g_pixelSizeScaledX)
        end)
    end

    -- ---------------------------------------------------------------- Lebenslauf der Seite

    function cls:onGuiSetupFinished()
        TabbedMenuFrameElement.onGuiSetupFinished(self)
        self.hwfList:setDataSource(self)
        self.hwfList:setDelegate(self)
    end

    function cls:onFrameOpen()
        TabbedMenuFrameElement.onFrameOpen(self)
        self.hwfOffen = true
        local ok, err = pcall(function() self:hwfSetupTabs() end)
        if not ok then HW.warnOnce("pgs:tabs", "Reiterleiste der Seite Foerderung: " .. tostring(err)) end
        pcall(function() self:hwfMoney() end)
        if g_messageCenter ~= nil and MessageType ~= nil and MessageType.MONEY_CHANGED ~= nil then
            g_messageCenter:subscribe(MessageType.MONEY_CHANGED, self.hwfMoney, self)
        end
        self.hwfOnChanged = function() self:hwfReload() end
        HW.menu.onChanged = self.hwfOnChanged
        self.hwfHof = nil          -- beim Oeffnen immer frisch anfordern
        self:hwfReload()
        pcall(function() self:hwfListeVerlassen() end)
        pcall(function() FocusManager:setFocus(self.hwfList) end)
    end

    -- Steuerkreuz "hoch" auf der ersten Karte: zu den Reitern (wie HWMenuFrame)
    function cls:hwfListeVerlassen()
        local list = self.hwfList
        if list == nil or FocusManager == nil then return end
        if not list.hwfVerlassen then
            list.hwfVerlassen = true
            local original = list.shouldFocusChange
            list.shouldFocusChange = function(l, direction, ...)
                if direction == FocusManager.TOP and (self.hwfSelected or 1) <= 1 then return true end
                if original ~= nil then return original(l, direction, ...) end
                return true
            end
        end
        if FocusManager.linkElements ~= nil and self.subCategoryPaging ~= nil then
            FocusManager:linkElements(list, FocusManager.TOP, self.subCategoryPaging)
        end
    end

    function cls:onFrameClose()
        TabbedMenuFrameElement.onFrameClose(self)
        self.hwfOffen = false
        if HW.menu.onChanged == self.hwfOnChanged then HW.menu.onChanged = nil end
        if g_messageCenter ~= nil and g_messageCenter.unsubscribeAll ~= nil then g_messageCenter:unsubscribeAll(self) end
    end

    return frame
end

-- neue Daten vom Server: nur die offene Seite neu zeichnen
function S.onKarten(farmId)
    local frame = S.frame
    if frame ~= nil and frame.hwfOffen and farmId == frame:hwfFarmId() then
        local ok, err = pcall(function() frame:hwfReload() end)
        if not ok then HW.warnOnce("pgs:reload", "Seite Foerderung: " .. tostring(err)) end
    end
end

-- Phase 3, nur Client, wie HWMenuFrame.install (Seite hinter "Hofwirtschaft", vor den Einstellungen)
function S.install()
    if S.installed or g_dedicatedServer ~= nil then return false end
    local step = "start"
    local ok, err = pcall(function()
        local menu = g_inGameMenu
        if menu == nil or menu.hwFoerderFrame ~= nil then
            S.installed = menu ~= nil
            return
        end
        step = "Profile"
        g_gui:loadProfiles(HW.dir .. "gui/foerderProfiles.xml")
        step = "Klasse"
        local frame = S.createFrame()
        step = "loadGui"
        g_gui:loadGui(HW.dir .. "gui/HWFoerderFrame.xml", "hwFoerderFrame", frame, true)
        step = "controlIDs"
        if menu.controlIDs ~= nil then menu.controlIDs["hwFoerderFrame"] = nil end
        menu.hwFoerderFrame = frame
        step = "addElement"
        menu.pagingElement:addElement(frame)
        step = "exposeControlsAsFields"
        menu:exposeControlsAsFields("hwFoerderFrame")
        step = "einsortieren"
        pcall(function() HWMenuFrame.moveBefore(menu, frame, menu.pageSettings) end)
        step = "updatePageMapping"
        menu.pagingElement:updateAbsolutePosition()
        menu.pagingElement:updatePageMapping()
        step = "registerPage"
        menu:registerPage(frame, nil, function() return HW.isModuleOn("pg") ~= false end)
        step = "addPageTab"
        menu:addPageTab(frame, Utils.getFilename("images/foerderIcon.dds", HW.dir), GuiUtils.getUVs({ 0, 0, 1024, 1024 }))
        step = "einsortieren2"
        pcall(function() HWMenuFrame.moveBefore(menu, frame, menu.pageSettings) end)
        step = "rebuildTabList"
        menu:rebuildTabList()
        S.frame = frame
        S.installed = true
        HW.log("pg", "Menueseite Foerderung eingehaengt")
    end)
    if not ok then
        HW.warnOnce("pgs:seite", "Menueseite Foerderung nicht eingehaengt, Schritt '" .. step .. "': " .. tostring(err))
    end
    return S.installed
end
