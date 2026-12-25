-- FS25_Hofwirtschaft - Knopf "Finanzieren" im Kauffenster des Ladens (ab 0.3.91). Gehoert dem Kern. Nur Client.
-- Der Knopf wird neben "Kaufen" gestellt, indem der Kaufen-Knopf des Fensters geklont wird (uebliche Bauart
-- von Mods, die das Kauffenster erweitern). Was der Knopf tut, sagt ein Anbieter (Modul bank):
--   HW.shop.setProvider("bank", {
--       moeglich = function(storeItem) return true end,                  -- C: Knopf aktiv?
--       stufen   = function(farmId, preis) return { anzahlungen = { 0, 10, 20 }, laufzeiten = { 24, 36, 48 } } end,   -- C
--       rechne   = function(farmId, preis, anzahlungProzent, monate) return { anzahlung, betrag, zins, rate, gesamt } end,  -- C
--       aktion   = "fz_antrag",                                           -- Name der Aktion an das Modul
--   })
-- Ablauf (Weg B): Fenster -> Aktion an den Server { xml, anzahlung, monate, cfg, preis, rate, sale, nr } -> die Bank
-- schreibt den Kredit gut (HW.vehicles.vorschussOeffnen) und antwortet "fz_freigabe" { nr, preis } -> der Spieler-PC
-- loest den normalen Kauf des Kauffensters aus (Farbe und Kennzeichen wie gewaehlt). Kommt das nicht zustande
-- (Fenster gewechselt, Geld kommt nicht an), schickt er "fz_storno" { nr }.
-- Antwort der Vorab-Auskunft (fz_auskunft): { nr, ampel, text, anzahlung, betrag, zins, rate, gebuehr, gesamt
-- [, pause, zinsRate, gegenPct, gegenMonate] } - pause/zinsRate: tilgungsfreie Monate und Zins je Monat darin; gegenPct/gegenMonate erlauben "Vorschlag der Bank uebernehmen".
-- UNGETESTET im Spiel: Knopf, Fensterlayout, der ausgeloeste Kauf (ShopConfigScreen.onCallback).

HW.shop = { provider = nil, installed = false, gesendet = {}, offen = nil, wartet = nil, nachlauf = nil }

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

-- Preis, den das Kauffenster gerade zeigt (mit Ausstattung); sonst der Preis des Ladens, bei Gebrauchten der des Angebots
function S.screenPrice(screen, storeItem, sale)
    local price = nil
    pcall(function() price = tonumber(screen.totalPrice) end)
    if price == nil or price <= 0 then
        if sale ~= nil then price = sale.preis
        else price = HW.vehicles.priceOf(storeItem.xmlFilename, S.screenConfig(screen)) end
    end
    return math.floor((tonumber(price) or tonumber(storeItem.price) or 0) + 0.5)
end

-- gewaehlte Ausstattung des Kauffensters als einfache Tabelle (Name -> Nummer); leer, wenn nicht lesbar.
-- Farbe und Kennzeichen braucht der Server nicht: der Kauf selbst kommt aus dem Kauffenster.
function S.screenConfig(screen)
    local cfg = {}
    pcall(function()
        for key, v in pairs(screen.configurations or {}) do
            if type(key) == "string" and type(v) == "number" and v >= 1 and v == math.floor(v) then cfg[key] = v end
        end
    end)
    return cfg
end

-- ------------------------------------------------------------------ Liefergebuehr der Mod FS25_storeDeliveries
-- Die Mod bucht bei jedem Fahrzeugkauf (neu und gebraucht) zusaetzlich 2,5 % vom Preis ab, hoechstens 5000, ab 25.
-- Sie tut das nur, solange ein eigener Lieferort gesetzt ist - das weiss sicher nur der Server (ein spaeter
-- beigetretener Spieler-PC erfaehrt es von der Mod nicht). Deshalb fragt der Spieler-PC nach (Core-Aktion).
S.LIEFER_MOD = "FS25_storeDeliveries"
S.liefer = nil          -- C: letzte Antwort { an, satz, max }

-- S: aktueller Stand aus der fremden Mod, nur gelesen
function S.lieferStand()
    local res = { an = false }
    pcall(function()
        if not HW.access.present(S.LIEFER_MOD) then return end
        local sd = HW.access.env(S.LIEFER_MOD, "StoreDeliveries")
        local satz, max = tonumber(sd.money.delivery.rate), tonumber(sd.money.delivery.maxCharge)
        if sd.isLoaded == true and satz ~= nil and satz > 0 and satz < 1 and max ~= nil and max > 0 then
            res = { an = true, satz = satz, max = max }
        end
    end)
    return res
end

-- C: Stand beim Server erfragen (ohne die Mod: nichts)
function S.lieferFragen()
    if HW.access.present(S.LIEFER_MOD) then HW.net.sendAction("core", "lieferinfo", {}) end
end

function S.lieferAntwort(daten)
    S.liefer = type(daten) == "table" and daten or nil
    local dlg = S.dialog
    if dlg ~= nil and dlg.hwOffen and dlg.hwCtx ~= nil then dlg:hwZeigen() end
end

-- SC: Gebuehr fuer einen Fahrzeugkauf zu diesem Preis (0 = keine). stand: Server = S.lieferStand(); ohne = Antwort
-- des Servers auf dem Spieler-PC
function S.lieferGebuehr(preis, stand)
    local l, p = stand or S.liefer, tonumber(preis)
    if l == nil or l.an ~= true or p == nil or p <= 25 then return 0 end
    return math.floor(math.min(p * l.satz, l.max) + 0.5)
end

-- ------------------------------------------------------------------ das Fenster "Fahrzeug finanzieren" (ab 0.3.92)
-- EIN Fenster, wie Alex es beschrieben hat: Anzahlung und Laufzeit als Auswahlfelder; Zins, Monatsrate und
-- Gesamtzahlung aendern sich sichtbar mit; Bestaetigen schickt die Anfrage an die Bank.
-- Bauart wie die Dialoge des Spiels (MessageDialog + XML). Laesst sich das Fenster nicht laden oder zeigen,
-- greift der Rueckfall S.startListen (zwei Auswahllisten) und im Client-Log steht eine WARNUNG.
-- UNGETESTET im Spiel.

S.dialog = nil

local AMPEL_FARBE = { gruen = { 0.45, 0.85, 0.35, 1 }, gelb = { 1, 0.8, 0.2, 1 }, rot = { 1, 0.4, 0.35, 1 } }
S.ZEILEN = { "preis", "anzahlung", "bank", "rate", "zins", "gebuehr", "gesamt" }
S.ZUSATZ = 2        -- Zeilen darunter (hwfL8, hwfL9): Liefergebuehr (nur wenn sie anfaellt) und "Jetzt vom Konto"

-- Betraege im Menue und in Meldungen laufen ueber DIE eine Geldformatierung (HW.money.text). Hier gesetzt, weil
-- diese Datei nach HWMenu.lua geladen wird.
HW.menu.geld = HW.money.text

local function geld(n) return HW.menu.cell({ geld = n }) end

-- reine Anzeige-Logik: der Knopf "Als Wunschmaschine merken" (der Anbieter liefert provider.wunsch = { aktion, ist }).
-- Nur fuer neue Maschinen und nur, wenn die Bank ein Angebot gerechnet hat und es nicht gruen ist.
function S.wunschKnopf(ctx, a)
    local w = ctx.provider.wunsch
    if w == nil or ctx.sale ~= nil or type(a) ~= "table" or a.ampel == "gruen" or type(a.rate) ~= "number" then return nil end
    if w.ist(ctx.farmId, ctx.xml) then return { text = T("hw_core_fin_ist_wunsch"), aktiv = false } end
    return { text = T("hw_core_fin_btn_wunsch"), aktiv = HW.menu.darf("BUY_VEHICLE") }
end

-- reine Anzeige-Logik (offline getestet): Werte der Zeilen, Antwort der Bank und Hauptknopf.
-- a = Antwort der Vorab-Auskunft bzw. Rechnung des Anbieters; nil = Antwort fehlt noch. mitAuskunft = Bank entscheidet
function S.zeilen(preis, monate, a, mitAuskunft)
    local t = { werte = { preis = geld(preis), anzahlung = "-", bank = "-", rate = "-", zins = "-", gebuehr = "-", gesamt = "-" },
        antwort = "", farbe = nil, ok = T("hw_core_fin_ok_warten"), okAktiv = false, vorschlag = false }
    local liefer = S.lieferGebuehr(preis)
    local jetzt = { key = "jetzt", wert = "-" }
    t.zusatz = { jetzt }
    if liefer > 0 then t.zusatz = { { key = "liefer", wert = geld(liefer) }, jetzt } end
    if type(a) ~= "table" then
        if mitAuskunft then t.antwort = T("hw_core_fin_d_wartet") end
        return t
    end
    if type(a.rate) == "number" then
        local w = t.werte
        w.anzahlung = geld(a.anzahlung)
        w.bank = geld(a.betrag)
        if (tonumber(a.pause) or 0) > 0 then     -- tilgungsfrei: Rate vorher und nachher
            w.rate = T("hw_core_fin_w_rate_pause", a.pause, geld(a.zinsRate), monate, geld(a.rate))
        else
            w.rate = T("hw_core_fin_w_rate", geld(a.rate), monate)
        end
        w.zins = T("hw_core_fin_w_zins", a.zins)
        w.gebuehr = geld(a.gebuehr or 0)
        jetzt.wert = geld((tonumber(a.anzahlung) or 0) + (tonumber(a.gebuehr) or 0) + liefer)
        w.gesamt = T("hw_core_fin_w_gesamt", geld(a.gesamt), geld(math.max(0, (a.gesamt or preis) - preis)))
    end
    if not mitAuskunft then
        t.ok, t.okAktiv = T("hw_core_fin_ok_gruen"), true
        return t
    end
    t.antwort = T("hw_core_fin_antwort") .. " " .. HW.menu.cell(a.text)
    t.farbe = AMPEL_FARBE[a.ampel or "rot"]
    if a.ampel == "gruen" then
        t.ok, t.okAktiv = T("hw_core_fin_ok_gruen"), true
    elseif a.ampel == "gelb" and (tonumber(a.gegenPct) ~= nil or tonumber(a.gegenMonate) ~= nil) then
        t.ok, t.okAktiv, t.vorschlag = T("hw_core_fin_ok_gelb"), true, true
    else
        t.ok = T("hw_core_fin_ok_rot")
        t.abgelehnt = true      -- dann ohne den Hinweis zu Farbe und Kennzeichen
    end
    if not t.abgelehnt and (tonumber(a.pause) or 0) > 0 then t.antwort = t.antwort .. "\n" .. T("hw_core_fin_d_pause", a.pause) end
    return t
end

local function indexVon(liste, wert)
    for i, v in ipairs(liste or {}) do
        if v == wert then return i end
    end
    return nil
end

local function createDialog()
    local cls = {}
    local mt = Class(cls, MessageDialog)
    local dlg = MessageDialog.new(nil, mt)
    local IDS = { "hwfTitle", "hwfLabelAnz", "hwfAnz", "hwfLabelLz", "hwfLz", "hwfHint", "hwfAnswer", "hwfOk", "hwfBack",
        "hwfSepOk", "hwfWunsch", "hwfSepWunsch" }
    for i = 1, #S.ZEILEN + S.ZUSATZ do
        IDS[#IDS + 1] = "hwfL" .. i
        IDS[#IDS + 1] = "hwfW" .. i
    end
    IDS[#IDS + 1] = "hwfSep9"

    function cls:onLoad()
        MessageDialog.onLoad(self)
        if self.registerControls ~= nil then self:registerControls(IDS) end
        -- eigene Taste fuer den Wunsch-Knopf (Tastatur und Controller), sonst haette er die von "Bestaetigen"
        local knopf = self.hwfWunsch
        if knopf ~= nil and type(knopf.setInputAction) == "function" then pcall(knopf.setInputAction, knopf, "MENU_EXTRA_1") end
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
        local _, monate, a = self:hwAngebot()
        local t = S.zeilen(ctx.preis, monate, a, ctx.provider.auskunft ~= nil)
        for i, key in ipairs(S.ZEILEN) do set(self["hwfW" .. i], t.werte[key]) end
        for i = 1, S.ZUSATZ do
            local nr, z = #S.ZEILEN + i, t.zusatz[i]
            set(self["hwfL" .. nr], z ~= nil and T("hw_core_fin_l_" .. z.key) or "")
            set(self["hwfW" .. nr], z ~= nil and z.wert or "")
        end
        pcall(function() if self.hwfSep9.setVisible ~= nil then self.hwfSep9:setVisible(t.zusatz[2] ~= nil) end end)
        set(self.hwfAnswer, t.antwort)
        pcall(function() if self.hwfHint.setVisible ~= nil then self.hwfHint:setVisible(not t.abgelehnt) end end)
        pcall(function()
            if t.farbe ~= nil and self.hwfAnswer.setTextColor ~= nil then self.hwfAnswer:setTextColor(t.farbe[1], t.farbe[2], t.farbe[3], t.farbe[4]) end
        end)
        set(self.hwfOk, t.ok)
        pcall(function() if self.hwfOk.setDisabled ~= nil then self.hwfOk:setDisabled(not t.okAktiv) end end)
        self:hwZeigenWunsch(t, a)
    end

    -- bei Rot macht der Wunsch-Knopf dem toten "Nicht moeglich" Platz (drei Knoepfe nur bei Gelb)
    function cls:hwZeigenWunsch(t, a)
        local wk = S.wunschKnopf(self.hwCtx, a)
        local function sichtbar(el, an)
            if el ~= nil and el.setVisible ~= nil then pcall(el.setVisible, el, an) end
        end
        sichtbar(self.hwfWunsch, wk ~= nil)
        sichtbar(self.hwfSepWunsch, wk ~= nil)
        local ohneOk = wk ~= nil and t.abgelehnt == true
        sichtbar(self.hwfOk, not ohneOk)
        sichtbar(self.hwfSepOk, not ohneOk)
        if wk ~= nil then
            set(self.hwfWunsch, wk.text)
            pcall(function() if self.hwfWunsch.setDisabled ~= nil then self.hwfWunsch:setDisabled(not wk.aktiv) end end)
        end
        pcall(function() self.hwfBack.parent:invalidateLayout() end)
    end

    function cls:onClickWunsch()
        local ctx = self.hwCtx
        if ctx == nil then return end
        local _, _, a = self:hwAngebot()
        local wk = S.wunschKnopf(ctx, a)
        if wk == nil or not wk.aktiv then return end
        self:close()
        HW.net.sendAction(ctx.provider.modul, ctx.provider.wunsch.aktion, { xml = ctx.xml, cfg = ctx.cfg or {}, preis = ctx.preis })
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
        self.hwOffen = true
        set(self.hwfTitle, T("hw_core_fin_titel") .. ": " .. tostring(ctx.name or ""))
        set(self.hwfLabelAnz, T("hw_core_fin_d_label_anz"))
        set(self.hwfLabelLz, T("hw_core_fin_d_label_lz"))
        for i, key in ipairs(S.ZEILEN) do set(self["hwfL" .. i], T("hw_core_fin_l_" .. key)) end
        local hinweis = T("hw_core_fin_d_farbe")
        if ctx.sale ~= nil then hinweis = T("hw_core_fin_d_gebraucht") .. " " .. hinweis end
        set(self.hwfHint, hinweis)
        local anz, lz = {}, {}
        for i, pct in ipairs(ctx.stufen.anzahlungen) do anz[i] = T("hw_core_fin_d_anz_wahl", pct, geld(math.floor(ctx.preis * pct / 100 + 0.5))) end
        for i, m in ipairs(ctx.stufen.laufzeiten) do lz[i] = T("hw_core_fin_d_lz_wahl", m) end
        -- Start: 20 % Anzahlung, 60 Monate (Vorgabe des Anbieters oder diese), sonst die erste bzw. dritte Stufe
        self.hwAnzIndex = indexVon(ctx.stufen.anzahlungen, ctx.stufen.startAnz or 20) or 1
        self.hwLzIndex = indexVon(ctx.stufen.laufzeiten, ctx.stufen.startLz or 60) or math.min(3, #lz)
        if self.hwfAnz ~= nil then
            self.hwfAnz:setTexts(anz)
            self.hwfAnz:setState(self.hwAnzIndex, false)
        end
        if self.hwfLz ~= nil then
            self.hwfLz:setTexts(lz)
            self.hwfLz:setState(self.hwLzIndex, false)
        end
        self:hwRefresh()
        -- ohne Maus: beim Oeffnen liegt der Fokus auf der Anzahlung (sonst auf dem zuletzt benutzten Knopf oder nirgends)
        if self.hwfAnz ~= nil and FocusManager ~= nil then pcall(FocusManager.setFocus, FocusManager, self.hwfAnz) end
    end

    function cls:onClose()
        self.hwOffen = false
        if MessageDialog.onClose ~= nil then MessageDialog.onClose(self) end
    end

    function cls:onChangeAnz(state)
        self.hwAnzIndex = tonumber(state) or (self.hwfAnz ~= nil and self.hwfAnz:getState()) or 1
        self:hwRefresh()
    end

    function cls:onChangeLz(state)
        self.hwLzIndex = tonumber(state) or (self.hwfLz ~= nil and self.hwfLz:getState()) or 1
        self:hwRefresh()
    end

    -- Vorschlag der Bank in die Auswahl uebernehmen (dann neu fragen)
    function cls:hwUebernehmen(a)
        local ctx = self.hwCtx
        self.hwAnzIndex = indexVon(ctx.stufen.anzahlungen, tonumber(a.gegenPct)) or self.hwAnzIndex
        self.hwLzIndex = indexVon(ctx.stufen.laufzeiten, tonumber(a.gegenMonate)) or self.hwLzIndex
        if self.hwfAnz ~= nil then self.hwfAnz:setState(self.hwAnzIndex, false) end
        if self.hwfLz ~= nil then self.hwfLz:setState(self.hwLzIndex, false) end
        self:hwRefresh()
    end

    function cls:onClickOk()
        local ctx = self.hwCtx
        if ctx == nil then self:close() return end
        local pct, monate, a = self:hwAngebot()
        if ctx.provider.auskunft ~= nil then
            local t = S.zeilen(ctx.preis, monate, a, true)
            if not t.okAktiv then return end                    -- Antwort fehlt oder Nein: erst die Wahl aendern
            if t.vorschlag then self:hwUebernehmen(a) return end
        end
        self:close()
        S.sendeAntrag(ctx, pct, monate, type(a) == "table" and a.rate or nil)
    end

    function cls:onClickBack()
        self:close()      -- abgebrochen: nichts senden
    end

    return dlg
end

-- ------------------------------------------------------------------ Antrag -> Freigabe -> Kauf
S.FREIGABE_WARTE_MS = 5000       -- so lange darf der Kontostand auf dem Spieler-PC nachkommen
S.NACHLAUF_MS = 3000             -- danach Storno (der Server ignoriert es, wenn der Kauf laeuft)

-- C: Antrag an die Bank. ctx = { provider, screen, preis, xml, cfg, sale, item }
function S.sendeAntrag(ctx, pct, monate, rate)
    S.frageNr = (S.frageNr or 0) + 1
    local nr = S.frageNr
    S.offen = { nr = nr, preis = ctx.preis, screen = ctx.screen, item = ctx.item, sale = ctx.sale, modul = ctx.provider.modul }
    S.gesendet[nr] = ctx.provider.modul
    -- erst merken, dann senden: beim Host und im Einzelspieler kommt die Freigabe im selben Aufruf zurueck
    HW.net.sendAction(ctx.provider.modul, ctx.provider.aktion, { xml = ctx.xml, anzahlung = pct, monate = monate, cfg = ctx.cfg or {},
        preis = ctx.preis, rate = rate, sale = ctx.sale, nr = nr })
    return nr
end

-- passt das Kauffenster noch zum Antrag? (gleiches Fenster offen, gleicher Artikel, gleicher Preis)
function S.fensterPasst(ctx)
    local screen = ctx.screen
    if type(screen) ~= "table" or type(screen.onCallback) ~= "function" or screen.storeItem == nil then return false end
    if g_gui ~= nil and g_gui.currentGuiName ~= nil and g_gui.currentGuiName ~= "ShopConfigScreen" then return false end
    if ctx.item ~= nil and screen.storeItem.xmlFilename ~= ctx.item.xmlFilename then return false end
    return S.screenPrice(screen, screen.storeItem, ctx.sale) == ctx.preis
end

local function storno(nr, zeigen)
    local modul = S.gesendet[nr] or (S.provider ~= nil and S.provider.modul) or "bank"
    HW.net.sendAction(modul, "fz_storno", { nr = nr })
    if zeigen then
        HW.log("core", "Finanzierter Kauf nicht ausgeloest - Storno an den Server")
        InfoDialog.show(T("hw_core_fin_abbruch"))
    end
end

local function eigenesGeld()
    local farm = g_farmManager ~= nil and g_farmManager:getFarmById(HW.net.ownFarmId()) or nil
    return farm ~= nil and tonumber(farm.money) or 0
end

-- C: Freigabe der Bank. Doppelt (Host) wird ignoriert; eine veraltete eigene wird storniert.
function S.freigabe(daten)
    local nr = type(daten) == "table" and tonumber(daten.nr) or nil
    if nr == nil or nr == S.letzteNr then return "doppelt" end
    local ctx = S.offen
    if ctx == nil or ctx.nr ~= nr then
        if S.gesendet[nr] == nil then return "fremd" end
        storno(nr, false)
        return "veraltet"
    end
    S.letzteNr, S.offen = nr, nil
    if not S.fensterPasst(ctx) then
        storno(nr, true)
        return "storno"
    end
    -- gekauft wird erst im naechsten Frame (beim Host kommt die Freigabe mitten im Klick auf unser Fenster)
    S.wartet = { ctx = ctx, rest = S.FREIGABE_WARTE_MS }
    return "warten"
end

-- C: warten, bis der Kontostand da ist (die Pruefung des Spiels), dann den Kauf wie "Kaufen" -> "Ja" ausloesen
function S.freigabeUpdate(dt)
    local w = S.wartet
    if w == nil then return nil end
    w.rest = w.rest - (tonumber(dt) or 0)
    if not S.fensterPasst(w.ctx) then
        S.wartet = nil
        storno(w.ctx.nr, true)
        return "storno"
    end
    if eigenesGeld() >= w.ctx.preis then
        S.wartet = nil
        local ok, err = pcall(w.ctx.screen.onCallback, w.ctx.screen, false)
        if not ok then
            HW.warnOnce("fzkauf", "Finanzierter Kauf laesst sich nicht ausloesen: " .. tostring(err))
            storno(w.ctx.nr, true)
            return "storno"
        end
        S.nachlauf = { nr = w.ctx.nr, rest = S.NACHLAUF_MS }
        return "kauf"
    end
    if w.rest <= 0 then
        S.wartet = nil
        storno(w.ctx.nr, true)
        return "storno"
    end
    return "warten"
end

-- C, je Frame (HW.vehicles.update)
function S.update(dt)
    if g_dedicatedServer ~= nil then return end
    dt = tonumber(dt) or 0
    S.freigabeUpdate(dt)
    local n = S.nachlauf
    if n ~= nil then
        n.rest = n.rest - dt
        if n.rest <= 0 then
            S.nachlauf = nil
            storno(n.nr, false)
        end
    end
    -- Hofwechsel: das Fenster gilt fuer den alten Hof (MP-13)
    local dlg = S.dialog
    if dlg ~= nil and dlg.hwOffen and dlg.hwCtx ~= nil and HW.net.ownFarmId() ~= dlg.hwCtx.farmId then
        dlg.hwOffen = false
        pcall(function() dlg:close() end)
    end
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
-- sale = { id, preis, op } bei einem Gebrauchtangebot (sonst nil); screen = das Kauffenster (fuer den Kauf danach)
function S.start(storeItem, preis, cfg, sale, screen)
    local p = S.provider
    if not providerOn() or storeItem == nil or preis == nil or preis <= 0 then return false end
    local farmId = HW.net.ownFarmId()
    S.lieferFragen()
    local stufen = p.stufen(farmId, preis)
    if type(stufen) ~= "table" or #(stufen.anzahlungen or {}) == 0 or #(stufen.laufzeiten or {}) == 0 then
        InfoDialog.show(T("hw_core_fin_nicht"))
        return false
    end
    if S.loadDialog() then
        S.dialog.hwCtx = { provider = p, farmId = farmId, preis = preis, stufen = stufen, xml = HW.vehicles.netFilename(storeItem.xmlFilename),
            name = storeItem.name, cfg = cfg, sale = sale, screen = screen, item = storeItem }
        -- showDialog wirft bei einem kaputten Fenster nicht, sondern liefert nil: deshalb den Rueckgabewert pruefen
        local shown = nil
        local ok, err = pcall(function() shown = g_gui:showDialog("HWFinanzDialog") end)
        if ok and shown ~= nil then return true end
        HW.warnOnce("findialogshow", "Finanzierungsfenster nicht anzeigbar, Rueckfall auf Auswahllisten: " .. tostring(ok and "showDialog liefert nichts" or err))
    end
    return S.startListen(storeItem, preis, cfg, stufen, sale, screen)
end

-- C: Rueckfall - der Dialog in drei Schritten mit den Auswahllisten des Spiels
function S.startListen(storeItem, preis, cfg, stufen, sale, screen)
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
                lzTexte[i] = T("hw_core_fin_lz_zeile", monate, HW.menu.cell(a.zins), HW.menu.cell({ geld = a.rate }), HW.menu.cell({ geld = a.gesamt }))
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
                S.sendeAntrag({ provider = p, screen = screen, preis = preis, xml = HW.vehicles.netFilename(storeItem.xmlFilename),
                    cfg = cfg, sale = sale, item = storeItem }, pct, monate, a.rate)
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
                HW.menu.cell({ geld = a.betrag }), monate, HW.menu.cell(a.zins), HW.menu.cell({ geld = a.rate }), HW.menu.cell({ geld = a.gesamt })))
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
        -- setInputAction laedt auch das Tastenbild neu; sonst zeigt der Knopf die Taste von "Kaufen"
        if type(button.setInputAction) == "function" then pcall(button.setInputAction, button, "MENU_EXTRA_2") end
        button.inputActionName = "MENU_EXTRA_2"
        screen.hwFinanceButton = button
        if screen.buyUsedButton ~= nil then
            HW.log("core", "Hinweis: im Kauffenster gibt es schon einen Zusatzknopf einer anderen Mod auf derselben Taste; 'Finanzieren' bleibt per Maus klickbar")
        end
        HW.log("core", "Knopf 'Finanzieren' im Kauffenster angelegt")
    end
    S.lieferFragen()        -- Stand frisch fuer das Finanzierungsfenster und die Dispo-Rueckfrage
    button.text = T("hw_core_btn_finanzieren")
    pcall(function() button:setText(T("hw_core_btn_finanzieren")) end)
    local p = S.provider
    local ok = providerOn() and storeItem ~= nil and kaufbar
    if ok and type(p.moeglich) == "function" then ok = p.moeglich(storeItem) == true end
    if ok then ok = HW.vehicles.finanzierbar(storeItem, saleItem or screen.saleItem) end
    button.onClickCallback = function()
        if not screen.hwKaufbar then return end      -- Umbau in der Werkstatt: nie finanzieren
        local sale = S.saleOf(screen, saleItem)
        if sale == nil and (saleItem ~= nil or screen.saleItem ~= nil) then return end      -- Gebrauchtangebot ohne lesbaren Preis
        S.start(storeItem, S.screenPrice(screen, storeItem, sale), S.screenConfig(screen), sale, screen)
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
    HW.net.onReply("fz_freigabe", function(daten) S.freigabe(daten) end)
    HW.net.onReply("hw_liefer", S.lieferAntwort)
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
