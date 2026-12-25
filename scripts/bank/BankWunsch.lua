-- FS25_Hofwirtschaft - Bank: die Wunschmaschine (ab 1.2.0). Ein Hof merkt genau EINE neue Maschine vor; die Bank sagt in
-- Worten, wie weit er davon entfernt ist, und meldet sich, sobald es geht. Kein Sparkonto, keine Prozente, keine Punkte.
--   st.wunsch = { xml (Netz-Schreibweise), name, preis, cfg, wer, monat,
--                 stand = "anfang"|"weg"|"halb"|"nah"|"geht", told (hoechstes schon gesagtes Wort, 1..5),
--                 meldMonat (letzte Meldung), unter (Monate unter told), grund, anz, rate }
-- Entscheiden und melden nur auf dem Server. Geprueft wird beim Merken und an jedem Monatswechsel (nach der Einstufung).
-- Spieltests: Pruefbefehle 137 bis 175, 495 bis 622, 649 bis 659 und 701 bis 710 (Dedicated Server und Bild); mit echtem zweiten PC noch offen.

local B = HWBank
local Q = HWBankBonitaet

local W = {}
B.wunsch = W

local ANZ_MAX = 30          -- bis zu so viel Prozent Anzahlung rechnet die Bank beim Wunsch
-- so viel Prozent des Wunschpreises sagt die Bank heute schon zu -> Wort
local KLEINER = { { 0.7, "nah" }, { 0.5, "halb" }, { 0.3, "weg" } }
local RANG = { anfang = 1, weg = 2, halb = 3, nah = 4, geht = 5 }
local ABSTAND = 2           -- nie oefter als alle so viele Monate eine Meldung
local ERNEUT = 3            -- so viele Monate unter dem Gesagten, dann darf es wieder gemeldet werden

-- alte Spielstaende (weit / nah / geht, gemeldet, nahGemeldet)
local function uebersetzen(w)
    if RANG[w.stand] == nil then w.stand = "anfang" end
    if tonumber(w.told) == nil then
        w.told = w.gemeldet and RANG.geht or (w.nahGemeldet and RANG.nah or RANG[w.stand])
    end
    w.gemeldet, w.nahGemeldet, w.ohne, w.weit = nil, nil, nil, nil
end

local function round(x) return math.floor((tonumber(x) or 0) + 0.5) end

-- Ablehnungsgrund der Bank -> was hilft (Textschluessel). Unbekanntes uebersetzt die Bankpost.
local HILFT = {
    sperre = "hw_bank_mittel_rueckstand", einnahmen = "hw_bank_mittel_einnahmen", ausweg_gross = "hw_bank_mittel_einnahmen",
    hof = "hw_bank_mittel_schulden", raten = "hw_bank_mittel_vertraege", eins = "hw_bank_mittel_vertraege",
    gross = "hw_bank_wunsch_mittel_gross", max = "hw_bank_wunsch_mittel_anzahlen", wert = "hw_bank_wunsch_mittel_anzahlen",
    gegen = "hw_bank_wunsch_mittel_anzahlen", ausweg = "hw_bank_wunsch_mittel_zeit",
    schulden = "hw_bank_wunsch_mittel_gross", kritisch = "hw_bank_wunsch_mittel_zeit",
    gruenderjahr = "hw_bank_wunsch_mittel_gruenderjahr", zweckfremd = "hw_bank_mittel_zweck",
}

local function hilft(farmId, st, grund)
    if HILFT[grund] ~= nil then return HILFT[grund] end
    return "hw_bank_mittel_" .. (B.post.punktAus(grund) or B.post.punkt(farmId, st))
end

-- ------------------------------------------------------------------ Pruefung (Server)

-- die laengste Laufzeit, die die Bank diesem Hof gerade fuer Neugeraete gibt
local function laengste(farmId, st)
    local b, _, p = B.akte.rechne(farmId, st, B.manager(), HW.month(), false)
    p = B.gruender.fuerMaschinen(farmId, st, p)
    local lzMax = Q.laufzeitMax(b.stufe, false, p)
    local monate = B.finanz.LAUFZEITEN[1]
    for _, m in ipairs(B.finanz.LAUFZEITEN) do
        if m <= lzMax then monate = m end
    end
    return monate
end

-- erste glatte Zusage mit hoechstens ANZ_MAX Anzahlung (ohne Kulanz: die ist Glueckssache) und die letzte Antwort
local function zusage(farmId, st, fzg, monate)
    local letzte = nil
    for _, pct in ipairs(B.finanz.ANZAHLUNGEN) do
        if pct <= ANZ_MAX then
            letzte = B.finanz.entscheide(farmId, st, fzg, pct, monate)
            if letzte.art == "zusage" and not letzte.kulanz then return letzte, letzte end
        end
    end
    return nil, letzte
end

-- liefert stand, { grund, anz, rate }
function W.lage(farmId, st, fzg)
    if B.gruender.nurEins(farmId, st, "fz") then return "anfang", { grund = "gruenderjahr" } end
    local monate = laengste(farmId, st)
    local r, letzte = zusage(farmId, st, fzg, monate)
    if r ~= nil then
        if B.kontostand(farmId) >= B.finanz.sofort(r, fzg.preis) then return "geht", { anz = r.anzahlung, rate = r.rate } end
        -- nur noch das Geld zum Anzahlen fehlt
        return "nah", { grund = "anzahlung", anz = round(B.finanz.sofort(r, fzg.preis)) }
    end
    local grund = letzte ~= nil and (letzte.gruende[1] or (letzte.art == "gegen" and "gegen")) or nil
    for _, stufe in ipairs(KLEINER) do
        local klein = {}
        for k, v in pairs(fzg) do klein[k] = v end
        klein.preis, klein.wert = round(fzg.preis * stufe[1]), round(fzg.wert * stufe[1])
        if zusage(farmId, st, klein, monate) ~= nil then return stufe[2], { grund = grund } end
    end
    return "anfang", { grund = grund }
end

local function melden(farmId, st, art, ...)
    B.post.brief(farmId, st, { key = "hw_bank_post_wunsch_" .. art, ... })
    HW.notify(farmId, "hinweis", "hw_bank_wunsch_msg_" .. art, ...)
end

-- neu bewerten; gemeldet wird nur, wenn es ein Wort weiter geht als schon gesagt, hoechstens alle ABSTAND Monate
-- (rueckwaerts nie). beimMerken = der Spieler hat den Wunsch gerade erst gesetzt: die Seite sagt es ihm selbst.
local function bewerte(farmId, st, fzg, beimMerken)
    local w = st.wunsch
    uebersetzen(w)
    local stand, info = W.lage(farmId, st, fzg)
    w.stand, w.preis, w.grund, w.anz, w.rate = stand, fzg.preis, info.grund, info.anz, info.rate
    local rang, monat = RANG[stand], HW.month()
    if beimMerken then
        w.told, w.unter = rang, 0
        if stand ~= "geht" then return stand end
    else
        w.unter = rang < w.told and (w.unter or 0) + 1 or 0
        if w.unter >= ERNEUT then w.told, w.unter = rang, 0 end
        if rang <= w.told or (w.meldMonat ~= nil and monat - w.meldMonat < ABSTAND) then return stand end
        w.told = rang
    end
    w.meldMonat = monat
    if stand == "geht" then
        melden(farmId, st, "geht", w.name, { geld = w.anz }, { geld = w.rate })
    elseif stand == "nah" then
        melden(farmId, st, "nah", w.name)
    else
        HW.notify(farmId, "hinweis", "hw_bank_wunsch_msg_weiter", w.name, "hw_bank_wunsch_stand_" .. stand)
    end
    return stand
end

-- S, je Monatswechsel nach der Einstufung. Liefert den Stand, "weg" oder nil (kein Wunsch / nicht pruefbar).
function W.monat(farmId, st)
    local w = st.wunsch
    if w == nil or not B.an("B9") then return nil end
    local item = HW.vehicles.resolveItem(w.xml)
    if item == nil or not HW.vehicles.finanzierbar(item) or not HW.vehicles.rulesAllow(farmId, item) then
        st.wunsch = nil
        HW.log(B.ID, string.format("Hof %d: Wunschmaschine %s nicht mehr im Laden oder gesperrt - gestrichen", farmId, tostring(w.xml)))
        B.post.brief(farmId, st, { key = "hw_bank_post_wunsch_weg", w.name })
        return "weg"
    end
    local fzg = B.finanz.fahrzeug(farmId, { xml = w.xml, cfg = w.cfg, leise = true })
    if fzg == nil then return nil end
    return bewerte(farmId, st, fzg, false)
end

-- ------------------------------------------------------------------ Aktionen (Server)

local function darf(farmId, connection)
    if HW.net.hasPermission(connection, farmId, "BUY_VEHICLE") then return true end
    HW.log(B.ID, string.format("Hof %d: Wunschmaschine abgelehnt (kein Recht 'Fahrzeuge kaufen' im Hof)", farmId))
    HW.notifyTo(connection, farmId, "fenster", "hw_bank_fin_recht")
    return false
end

-- args = { xml, cfg, preis }: Fahrzeug, Preis und Ausstattung bestimmt der Server. Nur neue Maschinen.
function W.setzen(farmId, args, connection)
    if not B.an("B9") then
        HW.notifyTo(connection, farmId, "fenster", "hw_bank_fin_aus")
        return false
    end
    if not darf(farmId, connection) then return false end
    local fzg, key = B.finanz.fahrzeug(farmId, { xml = args.xml, cfg = args.cfg, preis = args.preis, leise = true })
    if fzg ~= nil and not HW.vehicles.finanzierbar(fzg.item) then fzg, key = nil, "hw_bank_fin_unbekannt" end
    if fzg ~= nil and not HW.vehicles.rulesAllow(farmId, fzg.item) then fzg, key = nil, "hw_bank_fin_regeln" end
    if fzg == nil then
        B.sende(farmId)
        HW.notifyTo(connection, farmId, "fenster", key)
        return false
    end
    local st = B.hof(farmId)
    local name = tostring(fzg.item.name or fzg.xml)
    st.wunsch = { xml = HW.vehicles.netFilename(fzg.item.xmlFilename or fzg.xml), name = name, preis = fzg.preis, cfg = fzg.cfg,
        wer = (HW.net.userOf(connection)), monat = HW.month(), stand = "anfang", told = 1 }
    HW.notify(farmId, "hinweis", "hw_bank_wunsch_msg_gemerkt", name)
    local ok, err = pcall(bewerte, farmId, st, fzg, true)
    if not ok then HW.warnOnce("wunsch", "Bank: Wunschmaschine nicht bewertbar: " .. tostring(err)) end
    B.sende(farmId)
    return true
end

-- args = { xml }: was der Knopf gezeigt hat (ein zweiter Spieler hat vielleicht schon etwas anderes gemerkt)
function W.streichen(farmId, args, connection)
    if not darf(farmId, connection) then return false end
    local st = B.farms[farmId]
    if st == nil or st.wunsch == nil or (args.xml ~= nil and args.xml ~= st.wunsch.xml) then
        B.sende(farmId)
        return false
    end
    st.wunsch = nil
    HW.notifyTo(connection, farmId, "hinweis", "hw_bank_wunsch_msg_gestrichen")
    B.sende(farmId)
    return true
end

-- S: gekauft (bar, auf Raten oder gebraucht) - der Wunsch ist erfuellt
function W.gekauft(farmId, vehicle)
    local st = B.farms[farmId]
    local w = st ~= nil and st.wunsch or nil
    if w == nil or type(vehicle) ~= "table" then return false end
    local item = HW.vehicles.resolveItem(w.xml)
    if item == nil or HW.vehicles.resolveItem(vehicle.configFileName) ~= item then return false end
    st.wunsch = nil
    HW.notify(farmId, "hinweis", "hw_bank_wunsch_msg_erfuellt", w.name)
    B.sende(farmId)
    return true
end

-- SC: ist diese Maschine (Netz-Schreibweise) der Wunsch des Hofs?
function W.ist(farmId, xml)
    local gemerkt = nil
    if HW.isServer() then
        local st = B.farms[farmId]
        gemerkt = st ~= nil and st.wunsch ~= nil and st.wunsch.xml or nil
    else
        gemerkt = B.client[farmId] ~= nil and B.client[farmId].wunsch or nil
    end
    return gemerkt ~= nil and gemerkt == xml
end

-- ------------------------------------------------------------------ Menue (Seite "Bank und Vertraege")

function W.zeilen(farmId)
    local st = B.farms[farmId]
    local w = st ~= nil and st.wunsch or nil
    if w == nil then return {} end
    uebersetzen(w)
    local zeilen = {
        { text = "hw_bank_wunsch_zeile", a = w.name, b = round(w.preis), aktion = "wunsch_weg", aktionTitel = "hw_bank_wunsch_btn_weg",
            args = { xml = w.xml }, recht = "BUY_VEHICLE" },
        { text = "hw_bank_wunsch_bank", a = "hw_bank_wunsch_stand_" .. w.stand, stil = w.stand == "geht" and "ok" or nil },
    }
    if w.stand == "geht" then
        zeilen[#zeilen + 1] = { text = "hw_bank_wunsch_machbar", a = round(w.anz), b = round(w.rate) }
    elseif w.grund == "anzahlung" then
        zeilen[#zeilen + 1] = { text = "hw_bank_wunsch_fehlt", a = round(w.anz) }
    else
        zeilen[#zeilen + 1] = { text = "hw_bank_wunsch_hilft", a = hilft(farmId, st, w.grund) }
    end
    return zeilen
end

-- ------------------------------------------------------------------ Speichern und Laden

function W.save(xml, key, st)
    if type(st.wunsch) == "table" then setXMLString(xml, key .. "#wunsch", HW.codec.encode(st.wunsch)) end
end

function W.load(xml, key, st)
    local text = getXMLString(xml, key .. "#wunsch")
    local w = type(text) == "string" and text ~= "" and HW.codec.decode(text) or nil
    st.wunsch = type(w) == "table" and type(w.xml) == "string" and type(w.name) == "string" and w or nil
    if st.wunsch ~= nil then uebersetzen(st.wunsch) end
end

-- ------------------------------------------------------------------ Anmeldung

local HAKEN = "bank_wunsch"

function W.register()
    -- Knopf im Finanzierungsfenster des Ladens
    if HW.shop.provider ~= nil and HW.shop.provider.modul == B.ID then
        HW.shop.provider.wunsch = { aktion = "wunsch_setzen", ist = W.ist }
    end
    HW.menu.registerSection(B.ID, { key = "bank:wunsch", reiter = "bank", titel = "hw_bank_wunsch_titel", gruppe = "hw_core_g_leihen", reihenfolge = 70,
        rows = W.zeilen, actions = {} })
    -- nach der Einstufung: der Monatsbrief ist der letzte Schritt des Monatslaufs
    HW.hooks.wrap(B.post, "monat", HAKEN, function(orig, farmId, st, ...)
        orig(farmId, st, ...)
        local ok, err = pcall(W.monat, farmId, st)
        if not ok then HW.warnOnce("wunschmonat", "Bank: Wunschmaschine am Monatswechsel: " .. tostring(err)) end
    end, { label = "HW.bank.post.monat (Wunschmaschine)" })
    HW.hooks.wrap(B, "onAction", HAKEN, function(orig, farmId, name, args, isAdmin, connection)
        if name == "wunsch_setzen" or name == "wunsch_weg" then
            if not HW.isServer() or farmId == nil or farmId <= 0 then return false end
            args = type(args) == "table" and args or {}
            if name == "wunsch_setzen" then return W.setzen(farmId, args, connection) end
            return W.streichen(farmId, args, connection)
        end
        return orig(farmId, name, args, isAdmin, connection)
    end, { label = "HWBank.onAction (Wunschmaschine)" })
    if not W.zuhoert then
        W.zuhoert = true
        HW.vehicles.onBought(W.gekauft)
    end
end
