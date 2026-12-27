-- FS25_Hofwirtschaft - Menue: die Seite im Spielmenue. Gehoert dem Kern. Nur Client.
-- Aufbau wie die Seiten des Grundspiels mit Unterkategorien:
--   Kopfzeile mit Titel und Kontostand
--   Reiterleiste mit Pfeilen: Geld | Startpaket | Foerderung | Amt | Jahr | Verwaltung (nur Admins);
--   ohne die Liste "Heute" (kein Wirt) davor die Uebersicht
--   links die Liste der Eintraege in Gruppen, rechts Ueberschrift, Stand, Fliesstext und Wertetabelle
--   Reiter "Foerderung": statt dessen die Kartenliste (PGSeite.lua baut sie in den Behaelter hwKartenBox)
--   Aktionen des gewaehlten Eintrags als Knoepfe in der Fussleiste; mehr als drei -> "Weitere Aktionen"
-- Inhalt, Umbruch und Zeilenarten kommen aus HWMenu.lua (U.entries, U.displayRows; offline getestet).
-- Im Spiel gelaufen (0.3.91 bis 0.4.93): Einhaengen vor den Einstellungen, Reiterleiste, Kontostand, beide Listen,
-- Fussleiste, Auswahldialog. UNGETESTET (0.5): Zeilenarten mit eigener Hoehe, Farben, graue Knoepfe.

HWMenuFrame = { installed = false }

local F = HWMenuFrame
local TAB_KEYS = { "uebersicht", "geld", "start", "foerder", "amt", "jahr", "admin" }     -- Plaetze der Reiter im XML, in dieser Reihenfolge

-- Farben (linear, wie die Profile des Spiels). "gut" ist das Gruen der Spielmenues.
F.FARBEN = {
    gut = { 0.22323, 0.40724, 0.00368, 1 }, warnung = { 0.91000, 0.45000, 0.02000, 1 }, schlecht = { 0.80000, 0.06000, 0.04000, 1 },
    grau = { 0.26000, 0.26000, 0.26000, 1 }, weiss = { 1, 1, 1, 1 }, label = { 0.62000, 0.62000, 0.62000, 1 },
    absatz = { 0.48000, 0.48000, 0.48000, 1 }, schwarz = { 0, 0, 0, 1 },
}
local C = F.FARBEN

local function T(key, ...) return HW.menu.text(key, ...) end

local function setText(element, text)
    if element ~= nil and element.setText ~= nil then element:setText(tostring(text or "")) end
end

-- Farbe setzen. fest = true: sie bleibt auch, wenn die Liste die Zeile "auswaehlt" (Detailfeld).
local function paint(element, farbe, fest)
    if element == nil or element.setTextColor == nil or farbe == nil then return end
    element:setTextColor(farbe[1], farbe[2], farbe[3], farbe[4])
    if fest then
        element.textSelectedColor = farbe
        element.textFocusedSelectedColor = farbe
        element.textHighlightedSelectedColor = farbe
        element.textHighlightedColor = farbe
        element.textFocusedColor = farbe
    end
end

local function show(element, visible)
    if element ~= nil and element.setVisible ~= nil then element:setVisible(visible) end
end

-- welche Listenzelle ein Eintrag der linken Liste braucht (je Art eine feste Hoehe)
function F.listenTyp(e)
    if e == nil then return "eintrag" end
    if e.kopf then return "gruppe" end
    if e.status == nil or e.status == "" then
        return HW.menu.passt(e.titel, "voll") and "breit" or "hoch"
    end
    if HW.menu.passt(e.titel, "titel") and HW.menu.passt(e.status, "status") then return "eintrag" end
    return "hoch"      -- Stand unter den Titel statt abschneiden
end

local DETAIL_TYP = { text = "absatz", kopf = "kopf", zeile = "zeile", drei = "drei", betrag = "betrag", wahl = "wahl",
    leer = "leer", luft = "luft" }
function F.detailTyp(row)
    local typ = row ~= nil and DETAIL_TYP[row.kind] or "absatz"
    return row ~= nil and row.eng and (typ .. "Eng") or typ
end

-- Fragen einer Aktion der Reihe nach stellen (Auswahldialog des Spiels)
local function fragen(a, i, antworten, fertig)
    local liste = a.action.wahl or {}
    if i > #liste then
        fertig(antworten)
        return
    end
    local frage = liste[i]
    OptionDialog.show(function(index)
        if index == nil or index < 1 then return end      -- abgebrochen: nichts senden
        antworten[i] = index
        fragen(a, i + 1, antworten, fertig)
    end, T("hw_core_buero_name"), T(frage.titel or "hw_core_wahl"), HW.menu.choiceTexts(frage))
end

-- erst waehlen, dann die Rueckfrage (sie nennt die Wahl und die Folge), dann senden. hof() = der Hof der Seite.
function F.senden(a, hof)
    if a ~= nil and a.lokal ~= nil then a.lokal() return end      -- nur am eigenen PC: andere Seite oeffnen
    if a == nil or a.action == nil then return end
    if a.aus ~= nil then
        InfoDialog.show(T("hw_core_knopf_aus", a.titel, a.aus))
        return
    end
    local farm = hof()
    local function senden(args)
        -- Hof gewechselt, waehrend der Dialog offen war: die Rueckfrage galt dem alten Hof
        if hof() == farm then HW.menu.runAction(a, args) end
    end
    fragen(a, 1, {}, function(antworten)
        local args = HW.menu.choiceArgs(a.action, antworten)
        if args == nil then return end
        if a.action.confirm then
            YesNoDialog.show(function(yes)
                if yes then senden(args) end
            end, nil, HW.menu.confirmText(a, antworten))
        else
            senden(args)
        end
    end)
end

-- Klasse erst auf dem Client anlegen (auf dem Dedicated Server wird sie nie gebraucht)
local function createFrame()
    local cls = {}
    local mt = Class(cls, TabbedMenuFrameElement)
    local frame = TabbedMenuFrameElement.new(nil, mt)
    frame.name = "hwMenuFrame"
    frame.hwTab = 1                 -- der wievielte SICHTBARE Reiter
    frame.hwTabs = { TAB_KEYS[1] }  -- die sichtbaren Reiter
    frame.hwEntries = {}
    frame.hwKarten, frame.hwKartenPos, frame.hwKartenId = {}, 1, nil
    frame.hwShown = {}
    frame.hwSelected = 1
    frame.hwSelTitel = nil
    frame.hwButtons = { { inputAction = InputAction.MENU_BACK } }

    -- ---------------------------------------------------------------- Daten

    function cls:hwFarmId() return HW.net.ownFarmId() end

    function cls:hwEntry() return self.hwEntries[self.hwSelected] end

    function cls:hwTabKey()
        return self.hwTabs[self.hwTab] or TAB_KEYS[1]
    end

    -- beide Listen haengen an der Seite; welche gefragt ist, sagt das Listen-Element
    function cls:getNumberOfSections() return 1 end
    function cls:getTitleForSectionHeader() return "" end
    function cls:getNumberOfItemsInSection(list)
        if self.hwfList ~= nil and list == self.hwfList then return #self.hwKarten end
        if list == self.hwDetailList then return #self.hwShown end
        return #self.hwEntries
    end
    -- das Spiel fragt auch nach Index 0 und bei leerer Liste: immer eine gueltige Zellenart liefern
    function cls:getCellTypeForItemInSection(list, section, index)
        if self.hwfList ~= nil and list == self.hwfList then
            local k = self.hwKarten[index]
            if k == nil then return "karte" end
            if k.kopf then return "kopf" end
            return HWFoerder.zellart(HWFoerder.inhalt(k))
        end
        if list == self.hwDetailList then return F.detailTyp(self.hwShown[index]) end
        return F.listenTyp(self.hwEntries[index])
    end

    function cls:populateCellForItemInSection(list, section, index, cell)
        if self.hwfList ~= nil and list == self.hwfList then
            local k = self.hwKarten[index]
            if k ~= nil and k.kopf then
                setText(cell:getAttribute("group"), k.titel)
            else
                HWFoerder.karteFuellen(cell, k)
            end
            return
        end
        if list == self.hwDetailList then
            local row = self.hwShown[index] or { kind = "leer" }
            local k = row.kind
            local c1, c2, c3 = cell:getAttribute("c1"), cell:getAttribute("c2"), cell:getAttribute("c3")
            local farbe = row.farbe ~= nil and C[row.farbe] or nil
            setText(c1, row.c1)
            setText(c2, row.c2)
            setText(c3, row.c3)
            if k == "text" then
                paint(c1, farbe or C.absatz, true)
            elseif k == "kopf" then
                paint(c1, C.gut, true)
                paint(c3, C.label, true)
            elseif k == "zeile" then
                paint(c1, C.label, true)
                paint(c2, farbe or C.weiss, true)
            elseif k == "wahl" then
                paint(c1, C.label, true)
                paint(c2, farbe or C.weiss, true)
                paint(c3, farbe or C.weiss, true)
            elseif k == "drei" then
                paint(c1, C.label, true)
                paint(c2, farbe or C.weiss, true)
                paint(c3, farbe or C.weiss, true)
            elseif k == "betrag" then
                paint(c1, C.label, true)
                paint(c3, farbe or C.weiss, true)
            end
            show(cell:getAttribute("line"), row.linie == true)
        else
            local e = self.hwEntries[index] or {}
            local titel, status = cell:getAttribute("title"), cell:getAttribute("status")
            if e.kopf then
                setText(cell:getAttribute("group"), e.titel)
                return
            end
            setText(titel, e.titel)
            setText(status, e.status)
            paint(status, e.statusFarbe ~= nil and C[e.statusFarbe] or C.label)
            -- markiert: schwarz auf dem Gruen des Spiels
            if status ~= nil then
                status.textSelectedColor, status.textFocusedSelectedColor = C.schwarz, C.schwarz
                status.textHighlightedSelectedColor = C.schwarz
            end
        end
    end

    function cls:onListSelectionChanged(list, section, index)
        if self.hwfList ~= nil and list == self.hwfList then
            self:hwKarteGewaehlt(index)
            return
        end
        if list == self.hwDetailList then return end
        local e = self.hwEntries[index]
        -- eine Zwischenueberschrift ist kein Eintrag: in Laufrichtung zum naechsten echten Eintrag springen
        if e ~= nil and e.kopf then
            local ziel = self:hwNextEntry(index, index >= self.hwSelected and 1 or -1)
            if ziel ~= index then
                pcall(function() self.hwList:setSelectedIndex(ziel) end)
                index = ziel
            end
        end
        if index ~= self.hwSelected then
            self.hwSelected = index
            local now = self.hwEntries[index]
            self.hwSelTitel = now ~= nil and now.titel or nil
            self:hwShowDetail()
        end
    end

    -- naechster echter Eintrag ab index in Richtung dir (sonst Gegenrichtung)
    function cls:hwNextEntry(index, dir)
        dir = dir or 1
        for _, d in ipairs({ dir, -dir }) do
            local i = index
            while i >= 1 and i <= #self.hwEntries do
                if not self.hwEntries[i].kopf then return i end
                i = i + d
            end
        end
        return index
    end

    -- ---------------------------------------------------------------- Reiter Foerderung: die Kartenliste

    function cls:hwKarte()
        local k = self.hwKarten[self.hwKartenPos]
        if k == nil or k.kopf then return nil end
        return k
    end

    -- naechste Karte ab index in Richtung dir (Ueberschriften werden uebersprungen)
    function cls:hwNaechsteKarte(index, dir)
        for _, d in ipairs({ dir or 1, -(dir or 1) }) do
            local i = index
            while i >= 1 and i <= #self.hwKarten do
                if not self.hwKarten[i].kopf then return i end
                i = i + d
            end
        end
        return index
    end

    function cls:hwKarteGewaehlt(index)
        local k = self.hwKarten[index]
        if k ~= nil and k.kopf then
            local ziel = self:hwNaechsteKarte(index, index >= self.hwKartenPos and 1 or -1)
            if ziel ~= index then
                pcall(function() self.hwfList:setSelectedIndex(ziel) end)
                index = ziel
            end
        end
        if index ~= self.hwKartenPos then
            self.hwKartenPos = index
            local jetzt = self:hwKarte()
            self.hwKartenId = jetzt ~= nil and jetzt.id or nil
        end
        self:hwUpdateButtons()
    end

    function cls:hwKartenLaden()
        local farm = self:hwFarmId()
        if self.hwKartenHof ~= farm then      -- Hofwechsel oder Reiter neu geoeffnet: Stand anfordern
            if self.hwKartenHof ~= nil then self.hwKartenPos, self.hwKartenId = 1, nil end
            self.hwKartenHof = farm
            if farm ~= 0 then HW.net.sendAction("pg", "oeffnen", {}) end
        end
        local liste = farm ~= 0 and HWFoerder.liste(farm) or nil
        self.hwKarten = liste or {}
        local ziel = nil
        for i, k in ipairs(self.hwKarten) do
            if self.hwKartenId ~= nil and k.id == self.hwKartenId then ziel = i break end
        end
        ziel = ziel or math.max(1, math.min(self.hwKartenPos, #self.hwKarten))
        self.hwKartenPos = self:hwNaechsteKarte(ziel)
        local k = self:hwKarte()
        self.hwKartenId = k ~= nil and k.id or nil
        local leer = #self.hwKarten == 0
        show(self.hwfLeer, leer)
        setText(self.hwfLeer, leer and HWFoerder.leerText(farm, "buero", liste) or "")
        if self.hwfList ~= nil then
            local sel = self.hwKartenPos
            self.hwfList:reloadData(true)
            if not leer then pcall(function() self.hwfList:setSelectedIndex(sel) end) end
        end
        self:hwUpdateButtons()
    end

    -- Knoepfe der gewaehlten Karte, hoechstens drei
    function cls:hwKartenKnoepfe()
        local inputs = { InputAction.MENU_ACTIVATE, InputAction.MENU_EXTRA_1, InputAction.MENU_EXTRA_2 }
        local buttons = { { inputAction = InputAction.MENU_BACK } }
        local k = self:hwKarte()
        for i, kn in ipairs(HWFoerder.knoepfe(k)) do
            buttons[#buttons + 1] = { inputAction = inputs[i], text = kn.titel, disabled = kn.aus,
                callback = function() self:hwKartenKnopf(kn, k) end }
        end
        return buttons
    end

    function cls:hwKartenKnopf(kn, k)
        HWFoerder.ausfuehren(kn, k, function() return self:hwFarmId() end)
    end

    -- Doppelklick auf eine Karte: ihr erster Knopf
    function cls:onDoppelklick()
        local k = self:hwKarte()
        local kn = HWFoerder.knoepfe(k)[1]
        if kn ~= nil then self:hwKartenKnopf(kn, k) end
    end

    -- ---------------------------------------------------------------- Anzeige

    function cls:hwReload()
        local isAdmin = HW.menu.isAdminClient()
        if self.hwOffen and table.concat(HW.menu.tabs(isAdmin, self:hwFarmId()), " ") ~= table.concat(self.hwTabs, " ") then
            local ok, err = pcall(function() self:hwSetupTabs() end)
            if not ok then HW.warnOnce("menutabs", "Reiterleiste der Menueseite: " .. tostring(err)) end
        end
        local karten = self:hwTabKey() == "foerder"
        show(self.hwPage, not karten)
        show(self.hwKartenBox, karten)
        setText(self.hwHeaderText, T("hw_core_buero_titel"))
        if karten then
            self:hwKartenLaden()
            return
        end
        self.hwEntries = HW.menu.entries(self:hwFarmId(), self:hwTabKey(), isAdmin)
        -- nach neuen Daten beim selben Eintrag bleiben, auch wenn sich die Liste verschoben hat
        local ziel = nil
        if self.hwSelTitel ~= nil then
            for i, e in ipairs(self.hwEntries) do
                if not e.kopf and e.titel == self.hwSelTitel then ziel = i break end
            end
        end
        self.hwSelected = ziel or self.hwSelected
        if self.hwSelected > #self.hwEntries then self.hwSelected = 1 end
        self.hwSelected = self:hwNextEntry(self.hwSelected)
        self.hwSelTitel = self.hwEntries[self.hwSelected] ~= nil and self.hwEntries[self.hwSelected].titel or nil
        if self.hwList ~= nil then
            local sel = self.hwSelected
            self.hwList:reloadData(true)
            pcall(function() self.hwList:setSelectedIndex(sel) end)
        end
        self:hwShowDetail()
    end

    function cls:hwShowDetail()
        local e = self:hwEntry() or { titel = "", status = "", text = "", rows = {}, actions = {} }
        setText(self.hwDetailTitle, e.titel)
        setText(self.hwDetailStatus, e.status)
        paint(self.hwDetailStatus, e.statusFarbe ~= nil and C[e.statusFarbe] or C.label, true)
        self.hwShown = HW.menu.displayRows(e)
        local image = HW.menu.imageOf(e.bild)
        if self.hwDetailImage ~= nil then
            pcall(function()
                self.hwDetailImage:setVisible(image ~= nil)
                if image ~= nil then self.hwDetailImage:setImageFilename(image) end
            end)
        end
        if self.hwDetailList ~= nil then
            -- ein anderer Eintrag beginnt oben (Rollstand der Liste zuruecksetzen; beim selben Eintrag bleibt er)
            if self.hwDetailTitel ~= e.titel then
                local list = self.hwDetailList
                list.viewOffset, list.targetViewOffset, list.isMovingToTarget = 0, 0, false
            end
            self.hwDetailList:reloadData(true)
        end
        self.hwDetailTitel = e.titel
        -- Hinweise angeschaut: dem Server einmal je Oeffnen melden
        if e.liesGelesen and self.hwOffen and not self.hwGelesenGemeldet then
            self.hwGelesenGemeldet = true
            HW.net.sendAction("core", "gelesen", {})
        end
        self:hwUpdateButtons()
    end

    -- Fussleiste: bis zu drei Aktionen direkt; sind es mehr, zwei direkt und "Weitere Aktionen" als Auswahl.
    -- Was gerade geht, steht vorn; was nicht geht, ist grau (die Seite nennt den Grund).
    function cls:hwUpdateButtons()
        if self:hwTabKey() == "foerder" then
            self.hwButtons = self:hwKartenKnoepfe()
            self:setMenuButtonInfoDirty()
            return
        end
        local e = self:hwEntry()
        local actions = {}
        for _, a in ipairs((e ~= nil and e.actions) or {}) do
            if a.aus == nil then actions[#actions + 1] = a end
        end
        for _, a in ipairs((e ~= nil and e.actions) or {}) do
            if a.aus ~= nil then actions[#actions + 1] = a end
        end
        local inputs = { InputAction.MENU_ACTIVATE, InputAction.MENU_EXTRA_1, InputAction.MENU_EXTRA_2 }
        local buttons = { { inputAction = InputAction.MENU_BACK } }
        local direkt = #actions <= 3 and #actions or 2
        for i = 1, direkt do
            local a = actions[i]
            buttons[#buttons + 1] = { inputAction = inputs[i], text = a.titel, disabled = a.aus ~= nil,
                callback = function() self:hwRun(a) end }
        end
        if #actions > 3 then
            buttons[#buttons + 1] = { inputAction = inputs[3], text = T("hw_core_btn_weitere"),
                callback = function() self:hwMore(actions, direkt + 1) end }
        end
        self.hwButtons = buttons
        self:setMenuButtonInfoDirty()
    end

    function cls:getMenuButtonInfo() return self.hwButtons end

    -- ---------------------------------------------------------------- Aktionen

    function cls:hwRun(a)
        F.senden(a, function() return self:hwFarmId() end)
    end

    function cls:hwMore(actions, ab)
        if actions == nil then
            local e = self:hwEntry()
            actions, ab = (e ~= nil and e.actions) or {}, 1
        end
        local rest, namen = {}, {}
        for i = ab or 1, #actions do
            rest[#rest + 1] = actions[i]
            namen[#namen + 1] = actions[i].aus == nil and actions[i].titel or T("hw_core_knopf_nicht", actions[i].titel)
        end
        if #rest == 0 then return end
        OptionDialog.show(function(index)
            if index == nil or index < 1 or rest[index] == nil then return end
            self:hwRun(rest[index])
        end, T("hw_core_buero_name"), T("hw_core_btn_weitere"), namen)
    end

    -- ---------------------------------------------------------------- Reiter

    -- Zahl der Reiter, die dieser Spieler sieht (Verwaltung nur fuer Admins, immer der letzte)
    function cls:hwTabCount()
        return #self.hwTabs
    end

    function cls:hwChangeTab(i)
        if i < 1 or i > self:hwTabCount() then i = 1 end
        if self.hwTab ~= i then
            self.hwTab = i
            self.hwSelected = 1
            self.hwSelTitel = nil
            self.hwKartenPos, self.hwKartenId, self.hwKartenHof = 1, nil, nil
            self:hwReload()
        end
    end

    function cls:hwSetTab(i)
        if self.subCategoryPaging ~= nil then
            pcall(function() self.subCategoryPaging:setState(i, true) end)
        end
        self:hwChangeTab(i)
    end
    -- Platz im XML -> der wievielte sichtbare Reiter; nil = gerade ausgeblendet
    function cls:hwPlatz(slot)
        for i, key in ipairs(self.hwTabs) do
            if key == TAB_KEYS[slot] then return i end
        end
        return nil
    end
    function cls:hwKlick(slot)
        local i = self:hwPlatz(slot)
        if i ~= nil then self:hwSetTab(i) end
    end
    function cls:onClickTab1() self:hwKlick(1) end
    function cls:onClickTab2() self:hwKlick(2) end
    function cls:onClickTab3() self:hwKlick(3) end
    function cls:onClickTab4() self:hwKlick(4) end
    function cls:onClickTab5() self:hwKlick(5) end
    function cls:onClickTab6() self:hwKlick(6) end
    function cls:onClickTab7() self:hwKlick(7) end

    -- vom Umschalter mit den Pfeilen (und von setState) gerufen
    function cls:updateSubCategoryPages(state)
        local i = tonumber(state) or 1
        if self.subCategoryPaging ~= nil and self.subCategoryPaging.getState ~= nil then
            i = self.subCategoryPaging:getState() or i
        end
        self:hwChangeTab(i)
    end

    function cls:hwSetupTabs()
        local vorher = self:hwTabKey()
        self.hwTabs = HW.menu.tabs(HW.menu.isAdminClient(), self:hwFarmId())
        if self.subCategoryTabs == nil or self.subCategoryPaging == nil then return end
        local texts = {}
        for i = 1, #self.hwTabs do texts[i] = tostring(i) end
        for i, tab in pairs(self.subCategoryTabs) do
            -- die Beschriftung steht schon im XML: nur so bekommt der Reiter (und seine Markierung) die Breite des Textes
            tab:setVisible(self:hwPlatz(i) ~= nil)
            local function selected() return self:hwPlatz(i) == self.subCategoryPaging:getState() end
            local bg = tab:getDescendantByName("background")
            if bg ~= nil then bg.getIsSelected = selected end
            tab.getIsSelected = selected
        end
        self.subCategoryBox:invalidateLayout()
        self.subCategoryPaging:setTexts(texts)
        self.subCategoryPaging:setSize(self.subCategoryBox.maxFlowSize + 140 * g_pixelSizeScaledX)
        -- beim selben Reiter bleiben, auch wenn davor einer dazukommt oder verschwindet
        local neu = nil
        for i, key in ipairs(self.hwTabs) do
            if key == vorher then neu = i end
        end
        if neu == nil then
            neu, self.hwSelected, self.hwSelTitel = 1, 1, nil
        end
        if neu ~= self.hwTab or self.subCategoryPaging:getState() ~= neu then
            self.hwTab = neu
            pcall(function() self.subCategoryPaging:setState(neu, true) end)
        end
    end

    -- "Dorthin" aus der Liste Heute: den gewuenschten Reiter waehlen
    function cls:hwZielTab()
        local ziel = F.zielTab
        ziel = ziel ~= nil and (HW.menu.ALT[ziel] or ziel) or nil
        if ziel == "foerder" and not HW.menu.kartenDa() then ziel = "amt" end
        F.zielTab = nil
        for i, key in ipairs(self.hwTabs) do
            if key == ziel then self:hwSetTab(i) end
        end
    end

    -- ---------------------------------------------------------------- Kontostand

    function cls:hwMoney()
        local farm = g_farmManager:getFarmById(self:hwFarmId())
        if farm == nil or self.currentBalanceText == nil then return end
        pcall(function()
            local profile = farm.money <= -1 and ShopMenu.GUI_PROFILE.SHOP_MONEY_NEGATIVE or ShopMenu.GUI_PROFILE.SHOP_MONEY
            self.currentBalanceText:applyProfile(profile, nil, true)
        end)
        setText(self.currentBalanceText, HW.menu.geld(farm.money))     -- dieselbe Schreibweise wie in den Tabellen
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
        self.hwOffen = true
        self.hwGelesenGemeldet = false
        local ok, err = pcall(function() self:hwSetupTabs() end)
        if not ok then HW.warnOnce("menutabs", "Reiterleiste der Menueseite: " .. tostring(err)) end
        pcall(function() self:hwMoney() end)
        if g_messageCenter ~= nil and MessageType ~= nil and MessageType.MONEY_CHANGED ~= nil then
            g_messageCenter:subscribe(MessageType.MONEY_CHANGED, self.hwMoney, self)
        end
        HW.menu.hoeren("menu", function() self:hwReload() end)
        HW.net.sendAction("core", "menu", {})
        self.hwKartenHof = nil          -- beim Oeffnen immer frisch anfordern
        self:hwReload()
        pcall(function() self:hwZielTab() end)
        pcall(function() self:hwListeVerlassen() end)
        -- Tastatur: Auswahl beginnt in der linken Liste bzw. bei den Karten
        pcall(function()
            FocusManager:setFocus(self:hwTabKey() == "foerder" and self.hwfList or self.hwList)
        end)
    end

    -- Steuerkreuz "hoch" auf dem ersten Eintrag: die Liste verlassen (zu den Reitern). Sonst springt die Auswahl
    -- von der Zwischenueberschrift darueber sofort zurueck und die Reiter sind ohne Maus nicht erreichbar.
    function cls:hwListeVerlassen()
        if FocusManager == nil then return end
        local function einrichten(list, ganzOben)
            if list == nil then return end
            if not list.hwVerlassen then
                list.hwVerlassen = true
                local original = list.shouldFocusChange
                list.shouldFocusChange = function(l, direction, ...)
                    if direction == FocusManager.TOP and ganzOben() then return true end
                    if original ~= nil then return original(l, direction, ...) end
                    return true
                end
            end
            if FocusManager.linkElements ~= nil and self.subCategoryPaging ~= nil then
                FocusManager:linkElements(list, FocusManager.TOP, self.subCategoryPaging)
            end
        end
        einrichten(self.hwList, function() return (self.hwSelected or 1) <= self:hwNextEntry(1, 1) end)
        einrichten(self.hwfList, function() return (self.hwKartenPos or 1) <= self:hwNaechsteKarte(1, 1) end)
    end

    function cls:onFrameClose()
        TabbedMenuFrameElement.onFrameClose(self)
        self.hwOffen = false
        HW.menu.hoeren("menu", nil)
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

F.moveBefore = moveBefore     -- auch die Rueckfall-Seite "Foerderung" (PGSeite.lua) sortiert sich so ein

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
        step = "Karten"
        if HWFoerder ~= nil and HW.modules.pg ~= nil then HWFoerder.einbauen(frame) end      -- faengt Fehler selbst ab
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
        HW.log("core", "Menueseite Buero eingehaengt" .. (sorted and " (vor den Einstellungen)" or " (am Ende - Einstellungen nicht gefunden)"))
    end)
    if not ok then
        HW.warnOnce("menupage", "Menueseite nicht eingehaengt, Schritt '" .. step .. "': " .. tostring(err))
    end
    return F.installed
end
