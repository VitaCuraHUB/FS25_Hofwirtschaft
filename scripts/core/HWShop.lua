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
    if type(def) ~= "table" or type(def.rechne) ~= "function" or type(def.stufen) ~= "function" or type(def.aktion) ~= "string" then return false end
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
            if type(key) == "string" and (type(v) == "number" or type(v) == "string") then cfg[key] = v end
        end
    end)
    return cfg
end

-- C: der Dialog in drei Schritten. ask = Auswahldialog, confirm = Ja/Nein-Dialog (austauschbar fuer Tests)
function S.start(storeItem, preis, cfg)
    local p = S.provider
    if not providerOn() or storeItem == nil or preis == nil or preis <= 0 then return false end
    local farmId = HW.net.ownFarmId()
    local stufen = p.stufen(farmId, preis)
    if type(stufen) ~= "table" or #(stufen.anzahlungen or {}) == 0 or #(stufen.laufzeiten or {}) == 0 then
        InfoDialog.show(T("hw_core_fin_nicht"))
        return false
    end
    local anzTexte = {}
    for i, pct in ipairs(stufen.anzahlungen) do
        anzTexte[i] = T("hw_core_fin_anz_zeile", pct, HW.menu.cell({ geld = math.floor(preis * pct / 100 + 0.5) }))
    end
    OptionDialog.show(function(i1)
        if i1 == nil or i1 < 1 or stufen.anzahlungen[i1] == nil then return end
        local pct = stufen.anzahlungen[i1]
        local lzTexte, angebote = {}, {}
        for i, monate in ipairs(stufen.laufzeiten) do
            local a = p.rechne(farmId, preis, pct, monate)
            angebote[i] = a
            lzTexte[i] = T("hw_core_fin_lz_zeile", monate, string.format("%.2f", a.zins), HW.menu.cell({ geld = a.rate }), HW.menu.cell({ geld = a.gesamt }))
        end
        OptionDialog.show(function(i2)
            if i2 == nil or i2 < 1 or angebote[i2] == nil then return end
            local a = angebote[i2]
            local monate = stufen.laufzeiten[i2]
            YesNoDialog.show(function(yes)
                if not yes then return end
                HW.net.sendAction(p.modul, p.aktion, { xml = storeItem.xmlFilename, anzahlung = pct, monate = monate, cfg = cfg or {} })
            end, nil, T("hw_core_fin_zusammen", tostring(storeItem.name or ""), HW.menu.cell({ geld = preis }), HW.menu.cell({ geld = a.anzahlung }),
                HW.menu.cell({ geld = a.betrag }), monate, string.format("%.2f", a.zins), HW.menu.cell({ geld = a.rate }), HW.menu.cell({ geld = a.gesamt })))
        end, T("hw_core_fin_titel"), T("hw_core_fin_lz_frage", pct), lzTexte)
    end, T("hw_core_fin_titel"), T("hw_core_fin_anz_frage", HW.menu.cell({ geld = preis })), anzTexte)
    return true
end

-- Knopf am Kauffenster anlegen bzw. auffrischen (bei jedem Fahrzeugwechsel im Fenster)
function S.refreshButton(screen, storeItem)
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
    local ok = providerOn() and storeItem ~= nil and storeItem.saleItem == nil
    if ok and type(p.moeglich) == "function" then ok = p.moeglich(storeItem) == true end
    if ok and StoreSpecies ~= nil and storeItem.species ~= nil then ok = storeItem.species == StoreSpecies.VEHICLE end
    button.onClickCallback = function()
        local preis = S.screenPrice(screen, storeItem)
        S.start(storeItem, preis, S.screenConfig(screen))
    end
    pcall(function() button:setVisible(providerOn()) end)
    pcall(function() button:setDisabled(not ok) end)
    pcall(function() buy.parent:invalidateLayout() end)
    return true
end

-- Phase 3, nur Client
function S.install()
    if S.installed or g_dedicatedServer ~= nil then return false end
    if type(ShopConfigScreen) ~= "table" or type(ShopConfigScreen.setStoreItem) ~= "function" then
        HW.warnOnce("shophook", "Kauffenster (ShopConfigScreen.setStoreItem) nicht gefunden - kein Knopf 'Finanzieren'")
        return false
    end
    S.installed = HW.hooks.wrap(ShopConfigScreen, "setStoreItem", "shop", function(orig, self, storeItem, ...)
        local res = { orig(self, storeItem, ...) }
        local ok, err = pcall(S.refreshButton, self, storeItem)
        if not ok then HW.warnOnce("shopbutton2", "Knopf 'Finanzieren': " .. tostring(err)) end
        local unpackFn = unpack or table.unpack
        return unpackFn(res)
    end, { label = "ShopConfigScreen.setStoreItem" }) == true
    return S.installed
end
