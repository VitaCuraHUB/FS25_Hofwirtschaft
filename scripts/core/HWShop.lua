-- FS25_Hofwirtschaft - Knopf "Finanzieren" im Kauffenster des Ladens (ab 0.3.91). Gehoert dem Kern. Nur Client.
-- Der Knopf wird neben "Kaufen" gestellt, indem der Kaufen-Knopf des Fensters geklont wird (uebliche Bauart
-- von Mods, die das Kauffenster erweitern). Was der Knopf tut, sagt ein Anbieter (Modul bank):
--   HW.shop.setProvider("bank", {
--       moeglich = function(storeItem) return true end,                  -- C: Knopf aktiv?
--       stufen   = function(farmId, preis) return { anzahlungen = { 0, 10, 20 }, laufzeiten = { 24, 36, 48 } } end,   -- C
--       rechne   = function(farmId, preis, anzahlungProzent, monate) return { anzahlung, betrag, zins, rate, gesamt } end,  -- C
--       aktion   = "fz_antrag",                                           -- Name der Aktion an das Modul
--   })
-- Ablauf: Anzahlung waehlen -> Laufzeit waehlen (jede Zeile zeigt Zins, Rate und Gesamtzahlung fuer genau diese
-- Wahl) -> Zusammenfassung bestaetigen -> Aktion an den Server { xml, anzahlung, monate, cfg }.
-- Der Server rechnet Preis, Zins und Entscheidung selbst (HW.vehicles.priceOf); die Zahlen hier sind die Vorschau.
-- UNGETESTET im Spiel: der Knopf (ShopConfigScreen.setStoreItem, buyButton), die Felder des Fensters fuer die
-- gewaehlte Ausstattung. Scheitert das Einhaengen, steht eine WARNUNG im Client-Log.

HW.shop = { provider = nil, installed = false }

local S = HW.shop

local function T(key, ...) return HW.menu.text(key, ...) end

function S.setProvider(modulId, def)
    if type(def) ~= "table" or type(def.stufen) ~= "function" or type(def.aktion) ~= "string" then return false end
    -- Zahlen kommen entweder vom Anbieter selbst (rechne, auf dem Spieler-PC) oder als Vorab-Auskunft vom Server (auskunft)
    if type(def.rechne) ~= "function" and type(def.auskunft) ~= "string" then return false end
    def.modul = modulId
    S.provider = def
    return true
end

local function providerOn()
    local p = S.provider
    return p ~= nil and HW.state() == "normal" and (HW.modules[p.modul] == nil or HW.isModuleOn(p.modul))
end

-- Preis, den das Kauffenster gerade zeigt (mit Ausstattung); sonst der Listenpreis
function S.screenPrice(screen, storeItem)
    local price = nil
    pcall(function() price = tonumber(screen.totalPrice) end)
    if price == nil or price <= 0 then
        price = HW.vehicles.priceOf(storeItem.xmlFilename, S.screenConfig(screen))
    end
    return math.floor((tonumber(price) or tonumber(storeItem.price) or 0) + 0.5)
end

-- gewaehlte Ausstattung des Kauffensters als einfache Tabelle (Name -> Nummer); leer, wenn nicht lesbar
function S.screenConfig(screen)
    local cfg = {}
    pcall(function()
        for key, v in pairs(screen.configurations or {}) do
            -- nur Name -> ganze Zahl: so prueft und laedt der Server die Ausstattung (Farbdaten und Kennzeichen reisen nicht mit)
            if type(key) == "string" and type(v) == "number" and v >= 1 and v == math.floor(v) then cfg[key] = v end
        end
    end)
    return cfg
end

-- ------------------------------------------------------------------ das Fenster "Fahrzeug finanzieren" (ab 0.3.92)
-- EIN Fenster, wie Alex es beschrieben hat: Anzahlung und Laufzeit als Auswahlfelder; Zins, Monatsrate und
-- Gesamtzahlung aendern sich sichtbar mit; Bestaetigen schickt die Anfrage an die Bank.
-- Bauart wie die Dialoge des Spiels (MessageDialog + XML). Laesst sich das Fenster nicht laden oder zeigen,
-- greift der Rueckfall S.startListen (zwei Auswahllisten) und im Client-Log steht eine WARNUNG.
-- UNGETESTET im Spiel.

S.dialog = nil

-- reine Anzeige-Logik (offline getestet): Zeilen des Fensters fuer eine Wahl
function S.dialogTexte(preis, pct, monate, a)
    return {
        preis = T("hw_core_fin_d_preis", HW.menu.cell({ geld = preis })),
        zeile1 = T("hw_core_fin_d_anzahlung", HW.menu.cell({ geld = a.anzahlung })),
        zeile2 = T("hw_core_fin_d_bank", HW.menu.cell({ geld = a.betrag })),
        zeile3 = T("hw_core_fin_d_zins", string.format("%.2f", a.zins), monate),
        zeile4 = T("hw_core_fin_d_rate", HW.menu.cell({ geld = a.rate })),
        zeile5 = T("hw_core_fin_d_gesamt", HW.menu.cell({ geld = a.gesamt }), HW.menu.cell({ geld = a.gesamt - preis })),
    }
end

-- reine Anzeige-Logik (offline getestet): Zeilen des Fensters aus einer Vorab-Auskunft des Servers (ab 0.3.99).
-- a = { ampel = "gruen" | "gelb" | "rot", text = Zelle, anzahlung, betrag, zins, rate, gebuehr, gesamt } oder nil (Antwort fehlt noch)
function S.auskunftTexte(preis, monate, a)
    if type(a) ~= "table" then
        return { preis = T("hw_core_fin_d_preis", HW.menu.cell({ geld = preis })), zeile1 = "", zeile2 = "", zeile3 = "", zeile4 = T("hw_core_fin_d_wartet"),
            zeile5 = "", antwort = "" }
    end
    local t = { preis = T("hw_core_fin_d_preis", HW.menu.cell({ geld = preis })), zeile1 = "", zeile2 = "", zeile3 = "", zeile4 = "", zeile5 = "" }
    if type(a.rate) == "number" then
        t.zeile1 = T("hw_core_fin_d_anzahlung", HW.menu.cell({ geld = a.anzahlung }))
        t.zeile2 = T("hw_core_fin_d_bank", HW.menu.cell({ geld = a.betrag }))
        t.zeile3 = T("hw_core_fin_d_zins", string.format("%.2f", a.zins), monate)
        t.zeile4 = T("hw_core_fin_d_rate", HW.menu.cell({ geld = a.rate }))
        t.zeile5 = T("hw_core_fin_d_gesamt_gebuehr", HW.menu.cell({ geld = a.gesamt }), HW.menu.cell({ geld = a.gebuehr or 0 }))
    end
    t.antwort = T("hw_core_fin_d_ampel_" .. tostring(a.ampel or "rot")) .. " " .. HW.menu.cell(a.text)
    return t
end

local AMPEL_FARBE = { gruen = { 0.45, 0.85, 0.35, 1 }, gelb = { 1, 0.8, 0.2, 1 }, rot = { 1, 0.4, 0.35, 1 } }

local function createDialog()
    local cls = {}
    local mt = Class(cls, MessageDialog)
    local dlg = MessageDialog.new(nil, mt)
    local IDS = { "hwfTitle", "hwfPrice", "hwfLabelAnz", "hwfAnz", "hwfLabelLz", "hwfLz", "hwfLine1", "hwfLine2", "hwfLine3", "hwfLine4", "hwfLine5", "hwfLine6", "hwfOk", "hwfBack" }

    function cls:onLoad()
        MessageDialog.onLoad(self)
        if self.registerControls ~= nil then self:registerControls(IDS) end
    end

    local function set(el, text)
        if el ~= nil and el.setText ~= nil then el:setText(tostring(text or "")) end
    end

    function cls:hwWahl()
        local ctx = self.hwCtx
        return ctx.stufen.anzahlungen[self.hwAnzIndex] or ctx.stufen.anzahlungen[1], ctx.stufen.laufzeiten[self.hwLzIndex] or ctx.stufen.laufzeiten[1]
    end

    function cls:hwAngebot()
        local ctx = self.hwCtx
        local pct, monate = self:hwWahl()
        if ctx.provider.auskunft ~= nil then return pct, monate, self.hwAntwort end
        return pct, monate, ctx.provider.rechne(ctx.farmId, ctx.preis, pct, monate, ctx.sale ~= nil)
    end

    -- Zeilen neu setzen. Mit Vorab-Auskunft: aus der letzten Antwort des Servers (nil = Antwort fehlt noch).
    function cls:hwZeigen()
        local ctx = self.hwCtx
        local pct, monate, a = self:hwAngebot()
        if ctx.provider.auskunft ~= nil then
            local t = S.auskunftTexte(ctx.preis, monate, a)
            set(self.hwfPrice, t.preis)
            set(self.hwfLine1, t.zeile1); set(self.hwfLine2, t.zeile2); set(self.hwfLine3, t.zeile3)
            set(self.hwfLine4, t.zeile4); set(self.hwfLine5, t.zeile5); set(self.hwfLine6, t.antwort)
            pcall(function()
                local farbe = AMPEL_FARBE[type(a) == "table" and a.ampel or ""]
                if farbe ~= nil and self.hwfLine6.setTextColor ~= nil then self.hwfLine6:setTextColor(farbe[1], farbe[2], farbe[3], farbe[4]) end
            end)
            return
        end
        local t = S.dialogTexte(ctx.preis, pct, monate, a)
        set(self.hwfPrice, t.preis)
        set(self.hwfLine1, t.zeile1); set(self.hwfLine2, t.zeile2); set(self.hwfLine3, t.zeile3)
        set(self.hwfLine4, t.zeile4); set(self.hwfLine5, t.zeile5)
    end

    -- nach jeder Aenderung der Wahl: mit Vorab-Auskunft den Server fragen (die Antwort traegt dieselbe Nummer)
    function cls:hwRefresh()
        local ctx = self.hwCtx
        if ctx.provider.auskunft ~= nil then
            local pct, monate = self:hwWahl()
            S.frageNr = (S.frageNr or 0) + 1
            self.hwFrage, self.hwAntwort = S.frageNr, nil
            HW.net.sendAction(ctx.provider.modul, ctx.provider.auskunft, { xml = ctx.xml, anzahlung = pct, monate = monate, cfg = ctx.cfg or {},
                preis = ctx.preis, sale = ctx.sale, nr = S.frageNr })
        end
        self:hwZeigen()
    end

    -- C: Antwort des Servers auf eine Vorab-Auskunft
    function cls:hwAuskunft(daten)
        if type(daten) ~= "table" or self.hwCtx == nil or tonumber(daten.nr) ~= self.hwFrage then return end      -- veraltete Antwort
        self.hwAntwort = daten
        self:hwZeigen()
    end

    function cls:onOpen()
        MessageDialog.onOpen(self)
        local ctx = self.hwCtx
        if ctx == nil then return end
        set(self.hwfTitle, T("hw_core_fin_titel") .. ": " .. tostring(ctx.name or ""))
        set(self.hwfLabelAnz, T("hw_core_fin_d_label_anz"))
        set(self.hwfLabelLz, T("hw_core_fin_d_label_lz"))
        set(self.hwfOk, T("hw_core_fin_d_ok"))
        if ctx.provider.auskunft == nil then set(self.hwfLine6, T(ctx.sale ~= nil and "hw_core_fin_d_gebraucht" or "hw_core_fin_d_hinweis")) end
        local anz, lz = {}, {}
        for i, pct in ipairs(ctx.stufen.anzahlungen) do anz[i] = T("hw_core_fin_d_anz_wahl", pct, HW.menu.cell({ geld = math.floor(ctx.preis * pct / 100 + 0.5) })) end
        for i, m in ipairs(ctx.stufen.laufzeiten) do lz[i] = T("hw_core_fin_d_lz_wahl", m) end
        self.hwAnzIndex = ctx.startAnz or 1
        self.hwLzIndex = ctx.startLz or math.min(3, #lz)
        if self.hwfAnz ~= nil then
            self.hwfAnz:setTexts(anz)
            self.hwfAnz:setState(self.hwAnzIndex, false)
        end
        if self.hwfLz ~= nil then
            self.hwfLz:setTexts(lz)
            self.hwfLz:setState(self.hwLzIndex, false)
        end
        self:hwRefresh()
    end

    function cls:onChangeAnz(state)
        self.hwAnzIndex = tonumber(state) or (self.hwfAnz ~= nil and self.hwfAnz:getState()) or 1
        self:hwRefresh()
    end

    function cls:onChangeLz(state)
        self.hwLzIndex = tonumber(state) or (self.hwfLz ~= nil and self.hwfLz:getState()) or 1
        self:hwRefresh()
    end

    function cls:onClickOk()
        local ctx = self.hwCtx
        local pct, monate, a = self:hwAngebot()
        -- liegt eine Antwort vor und sie ist nicht gruen, bleibt das Fenster offen: erst die Wahl aendern (Durchsicht K4).
        -- OHNE Antwort wird trotzdem gesendet - kaeme die Vorab-Auskunft nie an, waere Finanzieren sonst eine Sackgasse.
        if ctx ~= nil and ctx.provider.auskunft ~= nil and type(a) == "table" and a.ampel ~= "gruen" then return end
        self:close()
        if ctx ~= nil then
            -- Preis und Rate, die der Spieler gesehen hat, reisen mit: weicht die Rechnung des Servers ab, lehnt er ab.
            -- Ohne Antwort auf die Vorab-Auskunft reist keine Rate mit; der Server entscheidet dann allein.
            HW.net.sendAction(ctx.provider.modul, ctx.provider.aktion, { xml = ctx.xml, anzahlung = pct, monate = monate, cfg = ctx.cfg or {},
                preis = ctx.preis, rate = type(a) == "table" and a.rate or nil, sale = ctx.sale })
        end
    end

    function cls:onClickBack()
        self:close()      -- abgebrochen: nichts senden
    end

    return dlg
end

-- C: Fenster laden (einmal). Liefert true, wenn es bereitsteht.
function S.loadDialog()
    if S.dialog ~= nil then return true end
    local ok, err = pcall(function()
        local dlg = createDialog()
        g_gui:loadGui(HW.dir .. "gui/HWFinanzDialog.xml", "HWFinanzDialog", dlg)
        -- loadGui wirft bei einem Fehler im XML nicht: ohne die Auswahlfelder ist das Fenster nicht brauchbar
        if dlg.hwfAnz == nil or dlg.hwfLz == nil then error("Auswahlfelder fehlen nach dem Laden (Fehler im XML oder in einem Profil)") end
        S.dialog = dlg
    end)
    if not ok then
        HW.warnOnce("findialog", "Finanzierungsfenster nicht ladbar, Rueckfall auf Auswahllisten: " .. tostring(err))
        S.dialog = nil
    end
    return S.dialog ~= nil
end

-- C: Finanzierung fuer ein Fahrzeug anbieten. Erst das eine Fenster; scheitert es, die zwei Auswahllisten.
-- sale = { id, preis, op } bei einem Gebrauchtangebot (sonst nil)
function S.start(storeItem, preis, cfg, sale)
    local p = S.provider
    if not providerOn() or storeItem == nil or preis == nil or preis <= 0 then return false end
    local farmId = HW.net.ownFarmId()
    local stufen = p.stufen(farmId, preis)
    if type(stufen) ~= "table" or #(stufen.anzahlungen or {}) == 0 or #(stufen.laufzeiten or {}) == 0 then
        InfoDialog.show(T("hw_core_fin_nicht"))
        return false
    end
    if S.loadDialog() then
        S.dialog.hwCtx = { provider = p, farmId = farmId, preis = preis, stufen = stufen, xml = HW.vehicles.netFilename(storeItem.xmlFilename),
            name = storeItem.name, cfg = cfg, sale = sale }
        -- showDialog wirft bei einem kaputten Fenster nicht, sondern liefert nil: deshalb den Rueckgabewert pruefen
        local shown = nil
        local ok, err = pcall(function() shown = g_gui:showDialog("HWFinanzDialog") end)
        if ok and shown ~= nil then return true end
        HW.warnOnce("findialogshow", "Finanzierungsfenster nicht anzeigbar, Rueckfall auf Auswahllisten: " .. tostring(ok and "showDialog liefert nichts" or err))
    end
    return S.startListen(storeItem, preis, cfg, stufen, sale)
end

-- C: Rueckfall - der Dialog in drei Schritten mit den Auswahllisten des Spiels
function S.startListen(storeItem, preis, cfg, stufen, sale)
    local p = S.provider
    local farmId = HW.net.ownFarmId()
    local anzTexte = {}
    for i, pct in ipairs(stufen.anzahlungen) do
        anzTexte[i] = T("hw_core_fin_anz_zeile", pct, HW.menu.cell({ geld = math.floor(preis * pct / 100 + 0.5) }))
    end
    OptionDialog.show(function(i1)
        if i1 == nil or i1 < 1 or stufen.anzahlungen[i1] == nil then return end
        local pct = stufen.anzahlungen[i1]
        local lzTexte, angebote = {}, {}
        for i, monate in ipairs(stufen.laufzeiten) do
            if p.rechne ~= nil then
                local a = p.rechne(farmId, preis, pct, monate, sale ~= nil)
                angebote[i] = a
                lzTexte[i] = T("hw_core_fin_lz_zeile", monate, string.format("%.2f", a.zins), HW.menu.cell({ geld = a.rate }), HW.menu.cell({ geld = a.gesamt }))
            else
                angebote[i] = {}        -- Zahlen kennt nur der Server: er antwortet mit einem Fenster
                lzTexte[i] = T("hw_core_fin_d_lz_wahl", monate)
            end
        end
        OptionDialog.show(function(i2)
            if i2 == nil or i2 < 1 or angebote[i2] == nil then return end
            local a = angebote[i2]
            local monate = stufen.laufzeiten[i2]
            local function senden()
                HW.net.sendAction(p.modul, p.aktion, { xml = HW.vehicles.netFilename(storeItem.xmlFilename), anzahlung = pct, monate = monate, cfg = cfg or {},
                    preis = preis, rate = a.rate, sale = sale })
            end
            if a.rate == nil then
                YesNoDialog.show(function(yes) if yes then senden() end end, nil,
                    T("hw_core_fin_zusammen_kurz", tostring(storeItem.name or ""), HW.menu.cell({ geld = preis }), pct, monate))
                return
            end
            YesNoDialog.show(function(yes)
                if not yes then return end
                senden()
            end, nil, T("hw_core_fin_zusammen", tostring(storeItem.name or ""), HW.menu.cell({ geld = preis }), HW.menu.cell({ geld = a.anzahlung }),
                HW.menu.cell({ geld = a.betrag }), monate, string.format("%.2f", a.zins), HW.menu.cell({ geld = a.rate }), HW.menu.cell({ geld = a.gesamt })))
        end, T("hw_core_fin_titel"), T("hw_core_fin_lz_frage", pct), lzTexte)
    end, T("hw_core_fin_titel"), T("hw_core_fin_anz_frage", HW.menu.cell({ geld = preis })), anzTexte)
    return true
end

-- C: das Gebrauchtangebot, das das Kauffenster gerade zeigt, als kleine Tabelle fuer den Server (oder nil)
function S.saleOf(screen, saleItem)
    local sale = saleItem or screen.saleItem
    if type(sale) ~= "table" then return nil end
    local preis = tonumber(sale.price)
    if preis == nil or preis <= 0 then return nil end
    return { id = (type(sale.id) == "number" or type(sale.id) == "string") and sale.id or nil, preis = math.floor(preis + 0.5),
        op = tonumber(sale.operatingTime) }
end

-- Knopf am Kauffenster anlegen bzw. auffrischen (bei jedem Fahrzeugwechsel im Fenster)
-- vehicle ~= nil = Umbau eines eigenen Fahrzeugs in der Werkstatt: dort gibt es den Knopf nicht (Durchsicht S1).
-- saleItem ~= nil = Gebrauchtangebot: finanzierbar (Wunsch Alex 20.12.2026). Der Grund fuer S1 - das Fenster zeigt
-- einen anderen Preis als den Neupreis - ist dort so geloest: Der Server nimmt Preis, Ausstattung und Zustand aus
-- SEINEM Angebot und lehnt ab, wenn der gezeigte Preis davon abweicht.
function S.refreshButton(screen, storeItem, vehicle, saleItem)
    local kaufbar = vehicle == nil
    screen.hwKaufbar = kaufbar
    local buy = screen.buyButton
    if buy == nil then
        HW.warnOnce("shopbutton", "Kauffenster: Kaufen-Knopf nicht gefunden - kein Knopf 'Finanzieren'")
        return false
    end
    local button = screen.hwFinanceButton
    if button == nil then
        button = buy:clone(buy.parent)
        button.name = "hwFinanceButton"
        button.inputActionName = "MENU_EXTRA_2"
        screen.hwFinanceButton = button
        if screen.buyUsedButton ~= nil then
            HW.log("core", "Hinweis: im Kauffenster gibt es schon einen Zusatzknopf einer anderen Mod auf derselben Taste; 'Finanzieren' bleibt per Maus klickbar")
        end
        HW.log("core", "Knopf 'Finanzieren' im Kauffenster angelegt")
    end
    button.text = T("hw_core_btn_finanzieren")
    pcall(function() button:setText(T("hw_core_btn_finanzieren")) end)
    local p = S.provider
    local ok = providerOn() and storeItem ~= nil and kaufbar
    if ok and type(p.moeglich) == "function" then ok = p.moeglich(storeItem) == true end
    if ok and StoreSpecies ~= nil and storeItem.species ~= nil then ok = storeItem.species == StoreSpecies.VEHICLE end
    button.onClickCallback = function()
        if not screen.hwKaufbar then return end      -- Umbau in der Werkstatt: nie finanzieren
        local sale = S.saleOf(screen, saleItem)
        if sale == nil and (saleItem ~= nil or screen.saleItem ~= nil) then return end      -- Gebrauchtangebot ohne lesbaren Preis
        local preis = sale ~= nil and sale.preis or S.screenPrice(screen, storeItem)
        S.start(storeItem, preis, sale == nil and S.screenConfig(screen) or {}, sale)
    end
    pcall(function() button:setVisible(providerOn() and kaufbar) end)
    pcall(function() button:setDisabled(not ok) end)
    pcall(function() buy.parent:invalidateLayout() end)
    return true
end

-- Phase 3, nur Client
function S.install()
    if S.installed or g_dedicatedServer ~= nil then return false end
    -- Antwort des Servers auf die Vorab-Auskunft ans offene Fenster reichen
    HW.net.onReply("fz_auskunft", function(daten)
        if S.dialog ~= nil and S.dialog.hwAuskunft ~= nil then S.dialog:hwAuskunft(daten) end
    end)
    if type(ShopConfigScreen) ~= "table" or type(ShopConfigScreen.setStoreItem) ~= "function" then
        HW.warnOnce("shophook", "Kauffenster (ShopConfigScreen.setStoreItem) nicht gefunden - kein Knopf 'Finanzieren'")
        return false
    end
    S.installed = HW.hooks.wrap(ShopConfigScreen, "setStoreItem", "shop", function(orig, self, storeItem, vehicle, saleItem, ...)
        local res = { orig(self, storeItem, vehicle, saleItem, ...) }
        local ok, err = pcall(S.refreshButton, self, storeItem, vehicle, saleItem)
        if not ok then HW.warnOnce("shopbutton2", "Knopf 'Finanzieren': " .. tostring(err)) end
        local unpackFn = unpack or table.unpack
        return unpackFn(res)
    end, { label = "ShopConfigScreen.setStoreItem" }) == true
    -- das Fenster frischt seine Knoepfe auch ohne Fahrzeugwechsel auf: dort denselben Zustand nachziehen
    if type(ShopConfigScreen.updateButtons) == "function" then
        HW.hooks.wrap(ShopConfigScreen, "updateButtons", "shop", function(orig, self, storeItem, vehicle, saleItem, ...)
            local res = { orig(self, storeItem, vehicle, saleItem, ...) }
            pcall(function()
                local button = self.hwFinanceButton
                if button == nil then return end
                -- hier nur ABschalten (Werkstatt): ob finanziert werden kann, entscheidet setStoreItem
                if vehicle ~= nil then
                    self.hwKaufbar = false
                    button:setVisible(false)
                    button:setDisabled(true)
                end
            end)
            local unpackFn = unpack or table.unpack
            return unpackFn(res)
        end, { label = "ShopConfigScreen.updateButtons" })
    end
    return S.installed
end
