-- FS25_Hofwirtschaft - Menue: Daten, Eintraege und Anzeigezeilen (Bauplan 2.2, AP5). Gehoert dem Kern.
-- Eine Seite "Buero" (Geld und Amt) im Spielmenue mit den Reitern Geld, Startpaket, Foerderung, Amt, Jahr und
-- (nur fuer Admins) Verwaltung; ohne die Liste "Heute" davor die Uebersicht. Die Seite selbst steht in
-- HWMenuFrame.lua / gui/, die Karten des Reiters Foerderung in programme/PGSeite.lua.
-- Das Menue laeuft auf dem Client, die Daten liegen auf dem Server: Abschnitte, Faelligkeiten und
-- Aktionen werden auf dem SERVER berechnet und als Zustand "menu" je Hof geliefert.
--
-- Module:
--   HW.menu.registerSection("<id>", { reiter = "geld", titel = "hw_bank_titel",
--       rows = function(farmId) return { ... } end,            -- S
--       actions = { { name = "kuendigen", titel = "hw_bank_btn_kuendigen" } },
--       beschreibung = "hw_x_text",     -- Fliesstext ueber der Tabelle
--       gruppe = "hw_x_gruppe",         -- Ueberschrift in der linken Liste (sonst die des Moduls)
--       reihenfolge = 10,               -- Platz innerhalb der Gruppe (kleiner = weiter oben)
--       nurAdmin = true,                -- nur fuer Admins sichtbar
--       nurOhneWirt = true })           -- nur ohne die Liste "Heute" (dort steht dasselbe schon)
--   reiter = "foerder" wird nicht als Tabelle gezeigt: dort stehen die Karten (ohne Karten erscheint er unter "amt").
--   titel darf auch function(farmId) sein (Server), dann ist key = "..." Pflicht.
--   Zwischenueberschrift: Zeile mit kopf = true (alle Zeilenformen).
--   Tabelle mit Betrag rechts: { "hw_x_beschriftung", { geld = n } } oder { "hw_x", "", { geld = n } }.
--   Wahlseiten (HW.plan.register): optionWert = function(farmId, option) -> Zelle (Spalte rechts),
--       wertTitel = "hw_x" (Spaltenkopf), zeilen = function(farmId) -> Zeilen wie bei rows (unter der Wahl).
--   Eine Zeile ist eine Liste von bis zu drei Zellen. Eine Zelle ist
--       ein Text          "frei"            oder ein Textschluessel "hw_bank_x" (wird beim Client uebersetzt)
--       eine Zahl         1234
--       { geld = 1234 }                     Geldbetrag in der Waehrung des Clients
--       { key = "hw_bank_x", 3, "abc" }     Textschluessel mit Platzhaltern (%d, %s)
--       { monat = 27 }                      fortlaufender Monat als "Maerz, Jahr 3"
--   Zeile optional: farbe = "gut"|"warnung"|"schlecht" (auch stil = "ok"|"warn"|"rot", ampel = "gruen"|...)
--   Optional traegt die Zeile selbst eine Aktion:  { "Vertrag 3", { geld = 500 }, aktion = "kuendigen", args = { 3 } }
--   Jede Aktion (Zeile, r.aktionen[i], section.actions[i]) kennt optional:
--       confirm = true          Rueckfrage
--       folge = "hw_x" | {key,...}   eigener Satz in der Rueckfrage (Pflicht bei Geld oder nicht umkehrbar)
--       wahl = { ... }          Auswahl statt Zahleneingabe (siehe U.choiceTexts)
--       aus = "hw_x" | {key,...}     Knopf ist grau, die Seite nennt diesen Grund (section.actions: auch function(farmId))
--       recht = "TRANSFER_MONEY"     ohne dieses Hof-Recht ist der Knopf grau
--   HW.menu.push(farmId)  S: Daten dieses Hofs neu senden.

HW.menu = {
    sections = {}, order = {}, client = {},
    REITER = { uebersicht = true, start = true, geld = true, foerder = true, amt = true, jahr = true },
    ALT = { hof = "amt", bank = "geld" },       -- alte Namen der Reiter
    TABS = { "uebersicht", "geld", "start", "foerder", "amt", "jahr", "admin" },      -- "start" nur, solange es etwas zeigt
}

local U = HW.menu
local unpackFn = unpack or table.unpack

-- wo die Jahreswahlen eines Moduls stehen (sonst Jahr); die Leihmaschine haengt an der Foerderkarte
U.PLAN_REITER = { bank = "geld", btr = "geld", amt = "amt", pg = "foerder" }

-- Themen je Modul (linke Liste) und je Wahl der Planung
U.GRUPPE = { rl = "hw_core_g_richtlinien", pg = "hw_core_g_programme", amt = "hw_core_g_amt", bank = "hw_core_g_konto",
    btr = "hw_core_g_vertraege", brett = "hw_brett_g", probe = "hw_core_g_test" }
U.GRUPPE_PLAN = { btr = "hw_core_g_vertraege", amt = "hw_core_g_amt", bank = "hw_core_g_sparen", pg = "hw_core_g_programme" }
-- feste Reihenfolge der Gruppen; jede Gruppe steht genau einmal in der Liste
U.RANG = {
    hw_core_g_testhilfen = 5, hw_core_g_ueberblick = 10, hw_core_g_programme = 30, hw_core_g_richtlinien = 45, hw_brett_g = 46,
    hw_bank_gr_g_euer = 6, hw_bank_gr_g_info = 7, hw_bank_gr_g_ohne = 11, hw_bank_gr_g_mit = 12, hw_bank_gr_g_lesen = 13,
    hw_core_g_amt = 48, hw_core_g_bank = 50, hw_core_g_konto = 51, hw_core_g_leihen = 52, hw_core_g_sparen = 54, hw_core_g_vertraege = 60, hw_core_g_planung = 65,
    hw_core_g_test = 68, hw_core_g_sonst = 70, hw_core_g_server = 80, hw_core_g_module = 90,
    hw_core_g_tests = 97,
}

function U.registerSection(modulId, def)
    if type(def) == "table" and U.ALT[def.reiter] ~= nil then def.reiter = U.ALT[def.reiter] end
    if type(def) ~= "table" or not U.REITER[def.reiter] or type(def.rows) ~= "function"
        or not (type(def.titel) == "string" or (type(def.titel) == "function" and type(def.key) == "string")) then
        HW.log(modulId, "Menue-Abschnitt abgelehnt (reiter, titel, rows noetig)")
        return false
    end
    def.modul = modulId
    def.key = def.key or (modulId .. ":" .. def.titel)
    if U.sections[def.key] == nil then U.order[#U.order + 1] = def.key end
    U.sections[def.key] = def
    return true
end

-- ------------------------------------------------------------------ Server: Abschnitte berechnen

local function serverValue(v, farmId)
    if type(v) == "function" then
        local ok, res = pcall(v, farmId)
        if not ok then return nil end
        return res
    end
    return v
end

-- S: alle Abschnitte eines Hofs berechnen
function U.collect(farmId)
    local result = {}
    for _, key in ipairs(U.order) do
        local def = U.sections[key]
        if HW.modules[def.modul] == nil or HW.isModuleOn(def.modul) then
            local ok, rows = pcall(def.rows, farmId)
            if not ok then
                HW.warnOnce("menurows:" .. key, "Menue-Zeilen von " .. key .. " werfen: " .. tostring(rows))
                rows = {}
            end
            local actions = {}
            for i, a in ipairs(def.actions or {}) do
                actions[i] = { name = a.name, titel = a.titel, admin = a.admin == true, confirm = a.confirm == true, wahl = a.wahl,
                    folge = serverValue(a.folge, farmId), aus = serverValue(a.aus, farmId) or nil, recht = a.recht,
                    args = serverValue(a.args, farmId) }
            end
            rows = type(rows) == "table" and rows or {}
            if #rows > 0 or #actions > 0 then     -- Abschnitte ohne Zeilen und ohne Aktionen reisen nicht mit
                result[#result + 1] = { key = key, modul = def.modul, reiter = def.reiter, titel = serverValue(def.titel, farmId) or "",
                    rows = rows, actions = actions, beschreibung = serverValue(def.beschreibung, farmId), bild = def.bild,
                    gruppe = def.gruppe, reihenfolge = def.reihenfolge, nurAdmin = def.nurAdmin == true or nil, seite = def.seite,
                    nurOhneWirt = def.nurOhneWirt == true or nil }
            end
        end
    end
    return result
end

function U.encode(farmId)
    return HW.codec.encode({
        sections = U.collect(farmId),
        due = HW.due.collect(farmId),
        monat = HW.month(),
    })
end

-- C: vom Server gelieferter Stand
function U.apply(farmId, text)
    local data = HW.codec.decode(text)
    if type(data) ~= "table" then return false end
    U.client[farmId] = data
    U.changed()
    return true
end

function U.get(farmId)
    return U.client[farmId]
end

-- S: Menue-Daten eines Hofs neu senden
function U.push(farmId)
    return HW.net.setState("menu", farmId)
end

-- C: offene Seiten neu zeichnen. Jede Seite meldet sich unter ihrem Namen an; fn = nil meldet sie ab.
U.hoerer = {}

function U.hoeren(name, fn)
    U.hoerer[name] = fn
end

function U.changed()
    local namen = {}
    for name in pairs(U.hoerer) do namen[#namen + 1] = name end
    table.sort(namen)
    for _, name in ipairs(namen) do
        if U.hoerer[name] ~= nil then pcall(U.hoerer[name]) end
    end
end

-- ------------------------------------------------------------------ Texte und Zahlen (Client)

-- Dezimaltrennzeichen der Spielsprache (deutsch: Komma)
function U.komma()
    local sep = ","
    pcall(function()
        local s = g_i18n:formatNumber(0.5, 1, true)
        local m = string.match(tostring(s), "0(%D+)5")
        if m ~= nil then sep = m end
    end)
    return sep
end

function U.zahl(v)
    if v == math.floor(v) then return string.format("%d", v) end
    return (string.gsub(string.format("%.2f", v), "%.", U.komma()))
end

-- wie string.format, aber Kommazahlen mit dem Trennzeichen der Sprache; bei Fehlern bleibt der Text roh
local function fill(text, args)
    local i = 0
    local ok, res = pcall(string.gsub, text, "%%([%-%+ #0]*%d*%.?%d*)([%%sdif])", function(flags, conv)
        if conv == "%" then return "%" end
        i = i + 1
        local a = args[i]
        if a == nil then error("Platzhalter ohne Wert") end
        if conv == "s" then
            if type(a) == "number" then a = U.zahl(a) end
            return string.format("%" .. flags .. "s", tostring(a))
        end
        local s = string.format("%" .. flags .. conv, a)
        if conv == "f" then s = string.gsub(s, "%.", U.komma()) end
        return s
    end)
    if ok then return res end
    return text
end

local function T(key, ...)
    local text = key
    pcall(function() text = HW.monthShift(g_i18n:getText(key, HW.modName)) end)
    if select("#", ...) > 0 then return fill(text, { ... }) end
    return text
end
U.text = T

function U.geld(v)
    local text = tostring(v)
    pcall(function() text = g_i18n:formatMoney(v, 0, true, false) end)
    return text
end

function U.monthText(monat)
    local m = HW.monthOfYear(monat)
    local name = tostring(m)
    name = HW.monthName(m) or name
    return T("hw_core_monat", name, HW.yearOf(monat) + 1)
end

local function istSchluessel(a)
    return type(a) == "string" and (string.sub(a, 1, 3) == "hw_" or string.sub(a, 1, 3) == "rt_" or string.sub(a, 1, 9) == "fillType_")
end

-- Zelle zu Text (siehe Kopf)
-- ganze Zahl mit Tausenderzeichen (deutsch Punkt, englisch Komma: macht das Spiel)
function U.tausender(v)
    local t = nil
    pcall(function() t = g_i18n:formatNumber(math.floor(v + 0.5), 0) end)
    return t or string.format("%.0f", v)
end

function U.cell(v)
    local t = type(v)
    if v == nil then return "" end
    if t == "string" then
        if string.sub(v, 1, 3) == "hw_" then return T(v) end
        if string.sub(v, 1, 3) == "rt_" then      -- Texte von RedTape liegen in RedTapes Mod-Umgebung
            local text = v
            pcall(function() text = g_i18n:getText(v, HW.access.RT) end)
            return text
        end
        if string.sub(v, 1, 9) == "fillType_" then
            local name = v
            pcall(function()
                local ft = g_fillTypeManager:getFillTypeByName(string.sub(v, 10))
                if ft ~= nil and ft.title ~= nil then name = ft.title end
            end)
            return name
        end
        return v
    elseif t == "number" then
        return U.zahl(v)
    elseif t == "boolean" then
        return T(v and "hw_core_ja" or "hw_core_nein")
    elseif t == "table" then
        if v.geld ~= nil then
            return U.geld(v.geld)
        elseif v.monat ~= nil then
            return U.monthText(v.monat)
        elseif v.key ~= nil then
            local args = {}
            -- Standtexte ("%s von %s l"): grosse Zahlen mit Tausenderzeichen der Sprache
            local stand = string.match(v.key, "^hw_brett_s_") ~= nil or string.match(v.key, "^hw_jp_ui_s_") ~= nil
            for i, a in ipairs(v) do
                if type(a) == "table" or istSchluessel(a) then args[i] = U.cell(a)
                elseif stand and type(a) == "number" and math.abs(a) >= 1000 then args[i] = U.tausender(a)
                else args[i] = a end
            end
            return T(v.key, unpackFn(args))
        end
    end
    return tostring(v)
end

-- Gibt es den Text, und sind fuer jeden Platzhalter Werte da? Alte Spielstaende haben Meldungen und Briefe, deren
-- Text es nicht mehr gibt oder der heute mehr Werte braucht: die zeigen sonst den Schluessel oder "%s".
function U.vollstaendig(v)
    if type(v) == "string" then
        if string.sub(v, 1, 3) ~= "hw_" then return true end
        v = { key = v }
    end
    if type(v) ~= "table" or v.key == nil then return true end
    local ok, text = pcall(function() return g_i18n:getText(v.key, HW.modName) end)
    if not ok or type(text) ~= "string" or text == v.key or string.sub(text, 1, 7) == "Missing" then return false end
    local ohne = string.gsub(text, "%%%%", "")
    local _, n = string.gsub(ohne, "%%[%-%+ #0]*%d*%.?%d*[sdif]", "")
    for i = 1, n do
        if v[i] == nil then return false end
    end
    for i, a in pairs(v) do
        if type(i) == "number" and (type(a) == "table" or type(a) == "string") and not U.vollstaendig(a) then return false end
    end
    return true
end

-- Text einer Faelligkeit: Textschluessel, Zelle oder Schluessel mit Platzhaltern a, b, c (Zahl = Geld)
function U.dueText(d)
    if type(d.text) == "string" and (d.a ~= nil or d.b ~= nil or d.c ~= nil) then
        local args = {}
        for i, a in ipairs({ d.a, d.b, d.c }) do
            if type(a) == "number" then args[i] = U.geld(a) else args[i] = U.cell(a) end
        end
        for i = #args + 1, 3 do args[i] = "" end
        return fill(T(d.text), args)
    end
    return U.cell(d.text)
end

-- ------------------------------------------------------------------ Zeilen der Module (Client)

local function isAdminClient()
    if HW.isServer() and HW.isClient() then return true end      -- Einzelspieler / Host
    return g_currentMission ~= nil and g_currentMission.isMasterUser == true
end
U.isAdminClient = isAdminClient

-- stehen die Foerderkarten im Reiter "Foerderung"? (Einbau gelungen und das Modul laeuft)
function U.kartenDa()
    return HWFoerder ~= nil and HWFoerder.integriert == true and HW.modules.pg ~= nil and HW.isModuleOn("pg") ~= false
end

-- in welchem Reiter ein Abschnitt erscheint; nil = gar nicht
local function reiterVon(sec)
    if sec.nurOhneWirt and HW.heute.wirt() then return nil end
    local r = U.ALT[sec.reiter] or sec.reiter
    if r == "foerder" and not U.kartenDa() then return "amt" end
    return r
end

-- Reiter, die dieser Spieler sieht
local function hatInhalt(farmId, tab)
    for _, sec in ipairs((U.get(farmId) or {}).sections or {}) do
        if reiterVon(sec) == tab and (#(sec.rows or {}) > 0 or #(sec.actions or {}) > 0) then return true end
    end
    return false
end

function U.tabs(isAdmin, farmId)
    local list = {}
    local wirt = HW.heute.wirt()      -- dann steht "Was steht an?" in der Liste "Heute"
    if not wirt then HW.warnOnce("menu:wirt", "Keine Liste Heute von ServerRules: die Uebersicht bleibt") end
    for _, t in ipairs(U.TABS) do
        if (t ~= "admin" or isAdmin) and (t ~= "start" or hatInhalt(farmId, t)) and (t ~= "uebersicht" or not wirt)
            and (t ~= "foerder" or U.kartenDa()) then
            list[#list + 1] = t
        end
    end
    return list
end

local FARBE = { gut = "gut", warnung = "warnung", schlecht = "schlecht", grau = "grau",
    ok = "gut", warn = "warnung", rot = "schlecht", gruen = "gut", gelb = "warnung" }
function U.farbeVon(r)
    return FARBE[r.farbe or ""] or FARBE[r.stil or ""] or FARBE[r.ampel or ""]
end

local STIL = { gelb = "hw_core_stil_achtung", rot = "hw_core_stil_dringend" }

-- Eine Zeile eines Moduls in ein bis zwei Anzeigezeilen { c1, c2, c3, head, farbe, wort } wandeln. Vier Formen:
--   Liste von Zellen (Vertrag v2)                      { "hw_x", { geld = 5 }, 3 }
--   Text mit drei Platzhaltern (Bank)                  { text = "hw_bank_x", a, b, c, stil = "ok"|"warn"|"rot" }   Zahl = Geld
--   Text mit Argumentliste und Betrag (Betrieb)        { textKey = "hw_btr_x", args = {...}, betrag = n, ampel = "gruen"|"gelb"|"rot" }
--   Richtlinien-Zeile (rl, Tabelle R1)                 { nr, name, status, warum, ausloeser, stand, naechste, droht, ... }
function U.rowTexts(r, monat)
    local farbe = U.farbeVon(r)
    if type(r.textKey) == "string" then
        local args = {}
        for i, a in ipairs(r.args or {}) do args[i] = (type(a) == "table" or type(a) == "string") and U.cell(a) or a end
        local c1 = T(r.textKey)
        if #args > 0 then c1 = fill(c1, args) end
        -- das Ampelwort (c2) zeigt die Seite nicht an, sie faerbt stattdessen (wort = true)
        return { { c1 = c1, c2 = STIL[r.ampel] ~= nil and T(STIL[r.ampel]) or "", wort = STIL[r.ampel] ~= nil,
            head = r.kopf == true or nil,
            c3 = r.betrag ~= nil and U.geld(r.betrag) or "", farbe = farbe } }
    elseif (type(r.text) == "string" or type(r.text) == "table") and r[1] == nil and r.status == nil then
        local args = {}
        for i, a in ipairs({ r.a, r.b, r.c }) do
            if type(a) == "number" then args[i] = U.geld(a) else args[i] = U.cell(a) end
        end
        for i = #args + 1, 3 do args[i] = "" end
        -- Ueberschrift { text, kopf = true }; Bezeichnung links, Wert rechts { text, w, w3 }; sonst ein Satz.
        local c1 = type(r.text) == "table" and U.cell(r.text) or fill(T(r.text), args)      -- auch { key = "hw_x", Werte }
        if r.kopf then return { { c1 = c1, c2 = "", c3 = "", head = true } } end
        if r.w ~= nil then return { { c1 = c1, c2 = U.cell(r.w), c3 = r.w3 ~= nil and U.cell(r.w3) or "", farbe = farbe } } end
        return { { c1 = c1, c2 = "", c3 = "", farbe = farbe } }
    elseif type(r.name) == "string" and r.status ~= nil and HW.rl ~= nil and type(HW.rl.zeileText) == "function" then
        local ok, t = pcall(HW.rl.zeileText, r, monat or HW.month())
        if ok and type(t) == "table" then
            local out = { { c1 = tostring(t.name), c2 = tostring(t.warum), c3 = tostring(t.droht) } }
            local zweite = tostring(t.stand)
            if t.schonfrist ~= nil then zweite = zweite .. " - " .. tostring(t.schonfrist) end
            out[2] = { c1 = tostring(t.ausloeser), c2 = zweite, c3 = tostring(t.naechste) }
            return out
        end
    end
    return { { c1 = U.cell(r[1]), c2 = U.cell(r[2]), c3 = U.cell(r[3]), head = r.kopf == true or nil, farbe = farbe } }
end

-- Auswahl statt Zahleneingabe: eine Aktion kann Fragen mitbringen, jede mit festen Werten.
--   wahl = { { name = "betrag", titel = "hw_bank_wahl_betrag", werte = { 25000, 50000 }, geld = true },
--            { name = "jahre",  titel = "hw_bank_wahl_jahre",  werte = { 3, 5, 8 }, einheit = "hw_bank_jahre" } }
-- Die Seite fragt der Reihe nach (Auswahldialog des Spiels) und schickt args = { betrag = 50000, jahre = 5 }.
function U.choiceTexts(frage)
    local texts = {}
    for i, w in ipairs(frage.werte or {}) do
        if type(frage.texte) == "table" and frage.texte[i] ~= nil then
            texts[i] = U.cell(frage.texte[i])
        elseif frage.geld then
            texts[i] = U.geld(w)
        elseif frage.einheit ~= nil then
            texts[i] = T(frage.einheit, w)
        else
            texts[i] = U.cell(w)
        end
    end
    return texts
end

-- args einer Aktion nach beantworteten Fragen (antworten[i] = gewaehlter Index)
function U.choiceArgs(action, antworten)
    local args = {}
    for key, v in pairs(action.args or {}) do args[key] = v end
    for i, frage in ipairs(action.wahl or {}) do
        local idx = antworten[i]
        if idx == nil or frage.werte[idx] == nil then return nil end
        args[frage.name] = frage.werte[idx]
    end
    return args
end

-- Text der Rueckfrage: Knopfname (mit der getroffenen Wahl), die Folge als eigener Absatz, dann die Frage
function U.confirmText(a, antworten)
    local text = tostring(a.titel)
    local wahl = {}
    for i, frage in ipairs(a.action.wahl or {}) do
        local idx = antworten ~= nil and antworten[i] or nil
        -- frage.still = Nummer der Antwort "nichts davon": die Rueckfrage nennt sie nicht
        if idx ~= nil and idx ~= frage.still then wahl[#wahl + 1] = U.choiceTexts(frage)[idx] end
    end
    if #wahl > 0 then text = text .. ": " .. table.concat(wahl, ", ") end
    if a.action.folge ~= nil then
        text = text .. "\n\n" .. U.cell(a.action.folge)
    end
    return T("hw_core_rueckfrage", text)
end

-- C: Darf der eigene Spieler das im Hof? (nur fuer die Darstellung; der Server prueft selbst)
function U.darf(recht)
    if recht == nil or HW.isServer() then return true end
    local perm = type(Farm) == "table" and type(Farm.PERMISSION) == "table" and Farm.PERMISSION[recht] or nil
    if perm == nil or g_currentMission == nil or type(g_currentMission.getHasPlayerPermission) ~= "function" then return true end
    local ok, res = pcall(function() return g_currentMission:getHasPlayerPermission(perm) end)
    return not ok or res ~= false
end

-- ====================================================================================================
-- Eintraege fuer die Seite mit Liste (links) und Detailfeld (rechts).
--   * jeder angemeldete Abschnitt (registerSection) wird EIN Eintrag, seine Zeilen die Tabelle, seine Aktionen
--     und die Aktionen seiner Zeilen die Knoepfe
--   * Richtlinien-Zeilen (Modul rl) werden je Richtlinie ein eigener Eintrag
--   * optional am Abschnitt: beschreibung = "hw_x_text" (Text ueber der Tabelle), bild = "<xml des Fahrzeugs>"
--   * optional an einer Zeile: eintrag = true  -> die Zeile wird ein eigener Eintrag (c1 = Titel, c2 = Stand)
-- Ein Eintrag: { titel, status, statusFarbe, text, rows = { {c1,c2,c3,...} }, actions = { { titel, action, aus } }, bild }

local function entry(titel, status, gruppeKey)
    return { titel = tostring(titel or ""), status = tostring(status or ""), text = "", rows = {}, actions = {},
        gruppeKey = gruppeKey, gruppe = gruppeKey ~= nil and T(gruppeKey) or nil }
end

local function addAction(e, titel, modul, a)
    local text = tostring(titel or "")
    if string.sub(text, 1, 2) == "> " then text = string.sub(text, 3) end
    local aus = a.aus
    if aus == false or aus == "" then aus = nil end
    if aus == nil and not U.darf(a.recht) then aus = "hw_core_aus_recht" end
    local folge = a.folge
    if folge == "" then folge = nil end
    local ausKey = type(aus) == "table" and aus.key or aus
    e.actions[#e.actions + 1] = { titel = text, aus = aus ~= nil and U.cell(aus) or nil, ausKey = ausKey,
        action = { modul = modul, name = a.name, args = a.args or {}, confirm = a.confirm == true or folge ~= nil,
            wahl = type(a.wahl) == "table" and #a.wahl > 0 and a.wahl or nil, folge = folge } }
end

local function rowAction(r)
    return { name = r.aktion, args = r.args, confirm = r.confirm, wahl = r.wahl, folge = r.folge, aus = r.aus, recht = r.recht }
end

local function copyRow(e, row)
    e.rows[#e.rows + 1] = { c1 = row.c1, c2 = row.wort and "" or row.c2, c3 = row.c3, head = row.head, farbe = row.farbe }
end

-- Richtlinien: kurzer Stand in der Liste, betroffene zuerst
local RL_STAND = { achtung = { "hw_core_rl_kurz_achtung", "warnung", 1 }, aktiv = { "hw_core_rl_kurz_gilt", "gut", 2 },
    nicht = { "hw_core_rl_kurz_nicht", "grau", 4 }, aus = { "hw_core_rl_kurz_aus", "grau", 3 } }

local function ruleEntry(list, r, monat, gruppeKey)
    local ok, t = pcall(HW.rl.zeileText, r, monat or HW.month())
    if not ok or type(t) ~= "table" then return false end
    local art = RL_STAND[r.status]
    local e = entry(t.name, art ~= nil and T(art[1]) or t.status, gruppeKey)
    e.statusFarbe = art ~= nil and art[2] or nil
    e.reihenfolge = 500 + (art ~= nil and art[3] or 5)
    e.text = tostring(t.warum or "")
    local function wert(label, value, farbe)
        if value == nil or tostring(value) == "" then return end
        e.rows[#e.rows + 1] = { c1 = T(label), c2 = tostring(value), c3 = "", wert = true, farbe = farbe }
    end
    e.rows[#e.rows + 1] = { head = true, c1 = T("hw_core_rl_dein_stand"), c2 = "", c3 = "" }
    -- "Gilt ab" nur zeigen, solange die Richtlinie den Hof noch nicht betrifft (Lauf 0.3.91: Widerspruch)
    if r.status == "nicht" then
        wert("hw_core_rl_ausloeser", t.ausloeser)
    else
        wert("hw_core_rl_stand", t.stand, r.status == "achtung" and "warnung" or nil)
        wert("hw_core_rl_droht", t.droht, r.status == "achtung" and "warnung" or nil)
    end
    wert("hw_core_rl_naechste", t.naechste)
    wert("hw_core_rl_schonfrist", t.schonfrist)
    -- Anleitung (z. B. Baeume nachpflanzen): eine Zeile je Schritt
    local schritte = HW.rl.hilfe ~= nil and HW.rl.hilfe(r) or {}
    if #schritte > 0 then e.rows[#e.rows + 1] = { head = true, c1 = T(HW.rl.HILFE_TITEL), c2 = "", c3 = "" } end
    for _, key in ipairs(schritte) do e.rows[#e.rows + 1] = { c1 = T(key), c2 = "", c3 = "" } end
    list[#list + 1] = e
    return true
end

local function sectionGroup(sec)
    return sec.gruppe or U.GRUPPE[sec.modul] or "hw_core_g_sonst"
end

local function sectionVisible(sec, tab, isAdmin)
    return reiterVon(sec) == tab and (isAdmin or not sec.nurAdmin)
end

-- Seiten anderer Mods im Spielmenue: Knopf nur, wenn die Seite da ist
local SEITEN = { { feld = "hwFoerderFrame", titel = "hw_pgs_btn_oeffnen" }, { feld = "akbBookFrame", titel = "hw_core_btn_auftragsbuch" },
    { feld = "srBoardFrame", titel = "hw_core_btn_unserhof" } }

-- nur = nur die Seite mit diesem Feld (Abschnitt mit seite = "...")
function U.seitenKnoepfe(e, nur)
    -- die Foerderkarten stehen auf unserer Seite: der Knopf wechselt den Reiter
    if (nur == nil or nur == "hwFoerderFrame") and U.kartenDa() then
        e.actions[#e.actions + 1] = { titel = T("hw_pgs_btn_oeffnen"), lokal = function() HW.heute.oeffne("foerder") end }
    end
    for _, s in ipairs(SEITEN) do
        if (nur == nil or s.feld == nur) and g_inGameMenu ~= nil and g_inGameMenu[s.feld] ~= nil and g_inGameMenu.goToPage ~= nil then
            e.actions[#e.actions + 1] = { titel = T(s.titel), lokal = function()
                local ok, err = pcall(function() g_inGameMenu:goToPage(g_inGameMenu[s.feld]) end)
                if not ok then HW.warnOnce("menu:seite:" .. s.feld, "Seite oeffnen: " .. tostring(err)) end
            end }
        end
    end
end

local function sectionEntries(list, data, tab, isAdmin)
    for _, sec in ipairs(data.sections or {}) do
        if sectionVisible(sec, tab, isAdmin) then
            local gruppeKey = sectionGroup(sec)
            local e = entry(U.cell(sec.titel), "", gruppeKey)
            e.reihenfolge, e.sec = sec.reihenfolge, sec.key
            if sec.beschreibung ~= nil then e.text = U.cell(sec.beschreibung) end
            e.bild = sec.bild
            local einzeln = {}
            local zeilen = sec.rows or {}
            -- Richtlinien: nicht 14 einzelne, sondern der Stand beim Amt und sechs Gruppen
            if sec.modul == "rl" and HW.rl ~= nil and type(HW.rl.gruppenEintraege) == "function" then
                local ok, gruppen = pcall(HW.rl.gruppenEintraege, zeilen, data.monat, gruppeKey)
                if ok and #gruppen > 0 then
                    for _, g in ipairs(gruppen) do einzeln[#einzeln + 1] = g end
                    zeilen = {}
                elseif not ok then
                    HW.warnOnce("menu:gruppen", "Gruppen der Regeln: " .. tostring(gruppen))
                end
            end
            for _, r in ipairs(zeilen) do
                if type(r.name) == "string" and r.status ~= nil and HW.rl ~= nil and type(HW.rl.zeileText) == "function" then
                    ruleEntry(einzeln, r, data.monat, gruppeKey)
                else
                    local texts = U.rowTexts(r, data.monat)
                    if r.eintrag == true then
                        local own = entry(texts[1].c1, texts[1].wort and "" or texts[1].c2, r.gruppe or gruppeKey)
                        own.statusFarbe = texts[1].farbe
                        own.reihenfolge = sec.reihenfolge
                        own.text = texts[1].c3
                        own.bild = r.bild
                        if type(r.aktion) == "string" then
                            addAction(own, T(r.aktionTitel or "hw_core_btn_ausfuehren"), sec.modul, rowAction(r))
                        end
                        -- mehrere Knoepfe und eine eigene Tabelle am Eintrag (z. B. je Fahrzeugfinanzierung)
                        for _, a in ipairs(r.aktionen or {}) do addAction(own, T(a.titel), sec.modul, a) end
                        for _, z in ipairs(r.zeilen or {}) do
                            for _, row in ipairs(U.rowTexts(z, data.monat)) do copyRow(own, row) end
                        end
                        einzeln[#einzeln + 1] = own
                    else
                        for _, row in ipairs(texts) do copyRow(e, row) end
                        if type(r.aktion) == "string" then
                            addAction(e, r.aktionTitel ~= nil and T(r.aktionTitel) or texts[1].c1, sec.modul, rowAction(r))
                        end
                    end
                end
            end
            for _, a in ipairs(sec.actions or {}) do
                if isAdmin or not a.admin then addAction(e, T(a.titel), sec.modul, a) end
            end
            if sec.seite ~= nil then U.seitenKnoepfe(e, sec.seite) end
            if #e.rows > 0 or #e.actions > 0 then list[#list + 1] = e end
            for _, own in ipairs(einzeln) do list[#list + 1] = own end
        end
    end
end

-- ------------------------------------------------------------------ Module, die nicht laufen

local MODUL_NAME = { rl = "hw_core_mod_rl", pg = "hw_core_mod_pg", amt = "hw_core_mod_amt", bank = "hw_core_mod_bank",
    btr = "hw_core_mod_btr", brett = "hw_core_mod_brett", jahr = "hw_core_mod_jahr", probe = "hw_core_mod_probe" }
U.MODUL_NAME = MODUL_NAME
local function modulName(id) return T(MODUL_NAME[id] or "hw_core_mod_probe") end

-- Grund im Klartext, warum ein Modul ruht; nil, wenn es laeuft oder nicht angemeldet ist
function U.grund(id)
    if HW.modules[id] == nil or HW.isModuleOn(id) then return nil end
    local zelle = nil
    if type(HW.modulGrund) == "function" then
        local ok, res = pcall(HW.modulGrund, id)
        if ok then zelle = res end
    end
    if zelle == nil or zelle == "" then return T("hw_core_grund_fehlt_modul") end
    return U.cell(zelle)
end

local TAB_MODULE = { amt = { "rl", "pg", "amt" }, geld = { "bank" } }

-- je Grund ein Satz: "Richtlinien, Foerderprogramme: Die Mod RedTape fehlt."
local function ruheSaetze(ids)
    local gruende, namen = {}, {}
    for _, id in ipairs(ids) do
        local g = U.grund(id)
        if g ~= nil then
            if namen[g] == nil then gruende[#gruende + 1] = g; namen[g] = {} end
            namen[g][#namen[g] + 1] = modulName(id)
        end
    end
    local out = {}
    for _, g in ipairs(gruende) do out[#out + 1] = T("hw_core_ruht_satz", table.concat(namen[g], ", "), g) end
    return out
end

local function ruheEintrag(list, tab)
    local saetze = ruheSaetze(TAB_MODULE[tab] or {})
    if #saetze == 0 then return end
    local e = entry(T("hw_core_e_ruht"), "", tab == "geld" and "hw_core_g_konto" or "hw_core_g_richtlinien")
    e.reihenfolge = 0
    e.statusFarbe = "warnung"
    e.text = table.concat(saetze, "\n")
    list[#list + 1] = e
end

-- ------------------------------------------------------------------ Uebersicht

local function farmMoney(farmId)
    local money = nil
    pcall(function() money = g_farmManager:getFarmById(farmId).money end)
    return money
end

-- Satz zur Einfuehrungsphase (steht nur hier, einmal)
function U.einfuehrungsSatz()
    local ende = nil
    for _, b in ipairs(HW.settings.bausteinOrder) do
        if HW.settings.isOn(b) and HW.intro(b) then
            local m = HW.settings.introEnd(b)
            if ende == nil or m > ende then ende = m end
        end
    end
    if ende == nil then return nil end
    return T("hw_core_intro_satz", U.monthText(ende))
end

local function zustandsSatz()
    if HW.state() == "normal" then return nil end
    return T(HW.state() == "abgebaut" and "hw_core_abgebaut" or "hw_core_schutz", HW.stateReason())
end

local function betragText(b)
    if b < 0 then return "- " .. U.geld(-b) end
    return "+ " .. U.geld(b)
end

-- was beim naechsten Monatswechsel abgeht und dazukommt
local function naechsteSummen(data, jetzt)
    local ab, zu = 0, 0
    for _, d in ipairs(data.due or {}) do
        local b = d.betrag or 0
        if (d.monat or jetzt + 1) <= jetzt + 1 then
            if b < 0 then ab = ab - b else zu = zu + b end
        end
    end
    return ab, zu
end


-- "Was steht an?": reicht das Geld, dann je Monatswechsel ein Block mit Summe
local function standEintrag(farmId, data, jetzt)
    local ab, zu = naechsteSummen(data, jetzt)
    local e = entry(T("hw_core_e_stand"), ab > 0 and betragText(-ab) or U.monthText(jetzt), "hw_core_g_ueberblick")
    e.reihenfolge = 1
    local money = farmMoney(farmId)
    if money ~= nil and money + zu - ab < 0 then
        e.statusFarbe = "schlecht"
        e.rows[1] = { c1 = T("hw_core_geld_reicht_nicht", U.geld(ab - zu - money)), c2 = "", c3 = "", farbe = "schlecht" }
    end
    -- ganz oben: was vor dem Schlafen noch offen ist (alle Mods)
    local offen = HW.offen.sammeln(farmId)
    local block = {}
    if #offen == 0 then
        if HW.offen.bereit(farmId) then block[1] = { c1 = T("hw_core_offen_nichts"), c2 = "", c3 = "" } end
    else
        block[1] = { head = true, c1 = T("hw_core_offen_block"), c2 = "", c3 = "" }
        for i = 1, math.min(#offen, HW.offen.MAX_SEITE) do
            block[#block + 1] = { c1 = offen[i].text, c2 = offen[i].folge, c3 = offen[i].ort }
        end
        if #offen > HW.offen.MAX_SEITE then
            block[#block + 1] = { c1 = T("hw_core_offen_mehr", #offen - HW.offen.MAX_SEITE), c2 = "", c3 = "" }
        end
    end
    local tun = HW.offen.sammelnTun(farmId)
    if #tun > 0 then
        block[#block + 1] = { head = true, c1 = T("hw_core_tun_block"), c2 = "", c3 = "" }
        for i = 1, math.min(#tun, HW.offen.MAX_TUN) do
            block[#block + 1] = { c1 = tun[i].text, c2 = tun[i].stand, c3 = tun[i].ort }
        end
        if #tun > HW.offen.MAX_TUN then
            block[#block + 1] = { c1 = T("hw_core_tun_mehr", #tun - HW.offen.MAX_TUN), c2 = "", c3 = "" }
        end
    end
    U.seitenKnoepfe(e)
    -- steht das Konto schon im Block, braucht es die rote Zeile nicht noch einmal
    if offen[1] ~= nil and offen[1].konto and e.rows[1] ~= nil then table.remove(e.rows, 1) end
    for i, row in ipairs(block) do table.insert(e.rows, i, row) end
    local texte = {}
    local z = zustandsSatz()
    if z ~= nil then texte[#texte + 1] = z end
    for _, s in ipairs(ruheSaetze(HW.moduleOrder)) do texte[#texte + 1] = s end
    local intro = U.einfuehrungsSatz()
    if intro ~= nil then texte[#texte + 1] = intro end
    texte[#texte + 1] = T(HW.offen.hatTun() and "hw_core_e_stand_tun_text" or "hw_core_e_stand_text")
    e.text = table.concat(texte, "\n")

    U.buchungsBloecke(e, data, jetzt)
    return e
end

-- je Monatswechsel ein Block mit den Buchungen und den reinen Terminen
function U.buchungsBloecke(e, data, jetzt)
    local naechst = jetzt + 1
    local bloecke, nachMonat = {}, {}
    for _, d in ipairs(data.due or {}) do
        local m = math.max(d.monat or naechst, naechst)
        if nachMonat[m] == nil then
            nachMonat[m] = {}
            bloecke[#bloecke + 1] = m
        end
        table.insert(nachMonat[m], d)
    end
    table.sort(bloecke)
    for _, m in ipairs(bloecke) do
        e.rows[#e.rows + 1] = { head = true, c1 = T(m == naechst and "hw_core_due_jetzt" or "hw_core_due_monat", U.monthText(m)), c2 = "", c3 = "" }
        local summe, zahl = 0, 0
        -- erst die Buchungen mit Summe, darunter die reinen Termine
        for _, d in ipairs(nachMonat[m]) do
            local b = d.betrag or 0
            if b ~= 0 then
                e.rows[#e.rows + 1] = { c1 = U.dueText(d), c2 = "", c3 = betragText(b), betrag = true, farbe = b > 0 and "gut" or nil }
                summe, zahl = summe + b, zahl + 1
            end
        end
        if zahl > 1 then e.rows[#e.rows + 1] = { c1 = T("hw_core_due_summe"), c2 = "", c3 = betragText(summe), betrag = true } end
        for _, d in ipairs(nachMonat[m]) do
            -- Fristen dieses Monats stehen schon oben unter "Vor dem Schlafen erledigen"
            if (d.betrag or 0) == 0 and not (m == naechst and d.offen ~= nil) then
                e.rows[#e.rows + 1] = { c1 = U.dueText(d), c2 = "", c3 = T("hw_core_due_termin"), betrag = true, farbe = "grau" }
            end
        end
    end
    if #bloecke == 0 then e.rows[#e.rows + 1] = { c1 = T("hw_core_nichts_faellig"), c2 = "", c3 = "" } end
end

-- die Abschnitte der Uebersicht (Liquiditaet, Helferlohn ...) an einen Eintrag haengen; Zeilen mit
-- eintrag = true werden eigene Eintraege und kommen zurueck
function U.uebersichtAnhaengen(e, data, isAdmin)
    local secs = {}
    for i, sec in ipairs(data.sections or {}) do
        if sectionVisible(sec, "uebersicht", isAdmin) then secs[#secs + 1] = { sec = sec, i = i } end
    end
    table.sort(secs, function(a, b)
        local ra, rb = a.sec.reihenfolge or 500, b.sec.reihenfolge or 500
        if ra ~= rb then return ra < rb end
        return a.i < b.i
    end)
    local einzeln = {}      -- Zeilen mit eintrag = true: eigener kurzer Eintrag ganz oben
    for _, s in ipairs(secs) do
        local sec = s.sec
        local zeilen = {}
        for _, r in ipairs(sec.rows or {}) do
            if r.eintrag == true then
                local texts = U.rowTexts(r, data.monat)
                local own = entry(texts[1].c1, texts[1].c2, "hw_core_g_ueberblick")
                own.reihenfolge = 0
                own.text = texts[1].c3
                einzeln[#einzeln + 1] = own
            else
                zeilen[#zeilen + 1] = r
            end
        end
        if #zeilen > 0 then
            e.rows[#e.rows + 1] = { head = true, c1 = U.cell(sec.titel), c2 = "", c3 = "" }
            for _, r in ipairs(zeilen) do
                for _, row in ipairs(U.rowTexts(r, data.monat)) do copyRow(e, row) end
                if type(r.aktion) == "string" then addAction(e, T(r.aktionTitel or "hw_core_btn_ausfuehren"), sec.modul, rowAction(r)) end
            end
        end
        for _, a in ipairs(sec.actions or {}) do
            if isAdmin or not a.admin then addAction(e, T(a.titel), sec.modul, a) end
        end
    end
    return einzeln
end

-- "Geldlage": Konto, was beim naechsten Wechsel abgeht, dazu die Abschnitte der Module fuer die Uebersicht
local function geldEintrag(farmId, data, jetzt, isAdmin)
    local money = farmMoney(farmId)
    local e = entry(T("hw_core_e_geld"), money ~= nil and U.geld(money) or "", "hw_core_g_ueberblick")
    e.reihenfolge = 2
    e.text = T("hw_core_e_geld_text")
    local ab, zu = naechsteSummen(data, jetzt)
    if money ~= nil then
        local farbe = money < 0 and "schlecht" or nil
        e.statusFarbe = farbe
        e.rows[#e.rows + 1] = { c1 = T("hw_core_geld_konto"), c2 = U.geld(money), c3 = "", wert = true, farbe = farbe }
    end
    e.rows[#e.rows + 1] = { c1 = T("hw_core_geld_ab"), c2 = U.geld(ab), c3 = "", wert = true }
    if zu > 0 then e.rows[#e.rows + 1] = { c1 = T("hw_core_geld_zu"), c2 = U.geld(zu), c3 = "", wert = true, farbe = "gut" } end
    return e, U.uebersichtAnhaengen(e, data, isAdmin)
end

local function keptNotices(farmId)
    if type(HW.notices) ~= "function" then return {} end
    local ok, list = pcall(HW.notices, farmId)
    if ok and type(list) == "table" then return list end
    return {}
end

-- Text einer bleibenden Meldung: derselbe Weg wie bei den Einblendungen
local function noticeText(n)
    if type(HW.net.formatNotice) == "function" then
        local ok, text = pcall(HW.net.formatNotice, n.key, n.args)
        if ok then return text end
    end
    return T(n.key)
end

-- "Hinweise": erst die bleibenden Meldungen des Hofs, dann das seit dem Spielstart Gemeldete
local function hinweisEintrag(farmId)
    local e = entry(T("hw_core_e_hinweise"), "", "hw_core_g_ueberblick")
    e.reihenfolge = 3
    local kept = keptNotices(farmId)
    local gesehen, neu = {}, 0
    if #kept > 0 then
        e.rows[#e.rows + 1] = { head = true, c1 = T("hw_core_hinweise_wichtig"), c2 = "", c3 = "" }
        for i = #kept, 1, -1 do
            local n = kept[i]
            local text = noticeText(n)
            local wann = n.monat ~= nil and U.monthText(n.monat) or ""
            gesehen[text] = true
            if n.gelesen == false then neu = neu + 1 end
            if not gesehen[text .. "|" .. wann] then      -- dieselbe Meldung im selben Monat steht nur einmal da
                gesehen[text .. "|" .. wann] = true
                e.rows[#e.rows + 1] = { c1 = text, c2 = "", c3 = wann, betrag = true }
            end
        end
    end
    local sitzung = {}
    for i = #HW.net.notices, 1, -1 do
        local n = HW.net.notices[i]
        if n.stufe ~= "konsole" and (n.farmId == nil or n.farmId == 0 or n.farmId == farmId) and not gesehen[n.text] then
            sitzung[#sitzung + 1] = { c1 = tostring(n.text), c2 = "", c3 = n.monat ~= nil and U.monthText(n.monat) or "", betrag = true }
            if #sitzung >= 20 then break end
        end
    end
    if #sitzung > 0 then
        e.rows[#e.rows + 1] = { head = true, c1 = T("hw_core_meldungen"), c2 = "", c3 = "" }
        for _, row in ipairs(sitzung) do e.rows[#e.rows + 1] = row end
    end
    if #e.rows == 0 then
        e.text = T("hw_core_keine_meldungen")
    else
        e.text = T("hw_core_e_hinweise_text")
        if neu > 0 then
            e.status = T("hw_core_neu", neu)
            e.liesGelesen = true      -- die Seite meldet "gelesen", sobald der Eintrag angezeigt wird
        end
    end
    return e
end

local function overviewEntries(list, farmId, data, isAdmin)
    local jetzt = data.monat or HW.month()
    list[#list + 1] = standEintrag(farmId, data, jetzt)
    local geld, einzeln = geldEintrag(farmId, data, jetzt, isAdmin)
    list[#list + 1] = geld
    for _, e in ipairs(einzeln) do list[#list + 1] = e end
    list[#list + 1] = hinweisEintrag(farmId)
end

-- Mit Wirt entfaellt der Reiter Uebersicht: "Konto und Dispo" nimmt Liquiditaet und Helferlohn auf, darunter die
-- naechsten Abbuchungen. Die Post steht in der Liste "Heute".
local function geldOben(list, farmId, data, isAdmin)
    local jetzt = data.monat or HW.month()
    local konto = nil
    for _, e in ipairs(list) do
        if e.sec == "bank:konto" then konto = e break end
    end
    local einzeln
    if konto == nil then
        konto, einzeln = geldEintrag(farmId, data, jetzt, isAdmin)
        list[#list + 1] = konto
    else
        einzeln = U.uebersichtAnhaengen(konto, data, isAdmin)
        local money = farmMoney(farmId)
        if money ~= nil then
            konto.status, konto.statusFarbe = U.geld(money), money < 0 and "schlecht" or nil
        end
    end
    konto.reihenfolge, konto.gruppeKey, konto.gruppe = 1, "hw_core_g_konto", T("hw_core_g_konto")

    local ab = naechsteSummen(data, jetzt)
    local e = entry(T("hw_core_e_abbuchungen"), ab > 0 and betragText(-ab) or U.monthText(jetzt), "hw_core_g_konto")
    e.reihenfolge = 2
    local texte = {}
    local z = zustandsSatz()
    if z ~= nil then texte[#texte + 1] = z end
    for _, s in ipairs(ruheSaetze(HW.moduleOrder)) do texte[#texte + 1] = s end
    local intro = U.einfuehrungsSatz()
    if intro ~= nil then texte[#texte + 1] = intro end
    e.text = table.concat(texte, "\n")
    U.buchungsBloecke(e, data, jetzt)
    list[#list + 1] = e
    for _, x in ipairs(einzeln or {}) do
        x.gruppeKey, x.gruppe = "hw_core_g_konto", T("hw_core_g_konto")
        x.reihenfolge = 3
        list[#list + 1] = x
    end
end

-- ------------------------------------------------------------------ Jahreswahlen (beim jeweiligen Reiter)

local function planReiter(def)
    return U.PLAN_REITER[def.modul] or "jahr"
end

-- tab = nil und nur = Kennung: genau diese Wahl
local function planEntries(list, farmId, tab, nur)
    for _, key in ipairs(HW.plan.order) do
        local def = HW.plan.entries[key]
        if (tab == nil or planReiter(def) == tab) and (nur == nil or key == nur)
            and (HW.modules[def.modul] == nil or HW.isModuleOn(def.modul)) then
            local function optText(o)
                if type(def.optionTexte) == "table" and def.optionTexte[o] ~= nil then return U.cell(def.optionTexte[o]) end
                return tostring(o)
            end
            local current = HW.plan.get(farmId, key)
            local e = entry(def.titel ~= nil and T(def.titel) or key, optText(current), def.gruppe or U.GRUPPE_PLAN[def.modul] or "hw_core_g_planung")
            e.reihenfolge = def.reihenfolge or 80
            local besch = def.beschreibung
            if type(besch) == "function" then
                local okB, res = pcall(besch, farmId)
                besch = okB and res or nil
            end
            e.text = besch ~= nil and (U.cell(besch) .. "\n" .. T("hw_core_plan_text")) or T("hw_core_plan_text")
            local spalte = type(def.optionWert) == "function"
            e.rows[1] = { head = true, c1 = T("hw_core_plan_optionen"), c2 = "",
                c3 = spalte and def.wertTitel ~= nil and T(def.wertTitel) or "" }
            local texte = {}
            for i, o in ipairs(def.optionen) do
                texte[i] = optText(o)
                local preis = ""
                if spalte then
                    local okW, res = pcall(def.optionWert, farmId, o)
                    if okW and res ~= nil then preis = U.cell(res) end
                end
                e.rows[#e.rows + 1] = { c1 = texte[i], c2 = o == current and T("hw_core_plan_gewaehlt") or "", c3 = preis,
                    wert = true, wahl = spalte or nil, farbe = o == current and "gut" or nil }
            end
            if type(def.zeilen) == "function" then
                local okZ, zeilen = pcall(def.zeilen, farmId)
                for _, z in ipairs(okZ and type(zeilen) == "table" and zeilen or {}) do
                    for _, row in ipairs(U.rowTexts(z)) do copyRow(e, row) end
                end
            end
            local folge = def.folge
            if type(folge) == "function" then
                local okF, res = pcall(folge, farmId)
                folge = okF and res or nil
            end
            addAction(e, T("hw_core_btn_waehlen"), "core", { name = "plan", args = { key = key }, confirm = true,
                folge = folge or "hw_core_folge_plan", recht = "TRANSFER_MONEY",
                wahl = { { name = "wert", titel = def.titel or "hw_core_wahl", werte = def.optionen, texte = texte } } })
            list[#list + 1] = e
        end
    end
end

-- C: eine Jahreswahl als Eintrag (status = was gewaehlt ist, actions[1] = "Auswahl aendern"); nil ohne
function U.planEintrag(farmId, key)
    local list = {}
    planEntries(list, farmId, nil, key)
    return list[1]
end

-- ------------------------------------------------------------------ Verwaltung (nur Admin)

local function testHilfen(list)
    if not (HW.isTestVersion() and HW.modules.bank ~= nil) then return end
    local function hilfe(titel, text, knoepfe)
        local e = entry(T(titel), "", "hw_core_g_testhilfen")
        e.text = T(text)
        for _, k in ipairs(knoepfe) do addAction(e, T(k[1]), "bank", { name = "test", args = { k[2] } }) end
        list[#list + 1] = e
    end
    -- je Eintrag hoechstens zwei Knoepfe: so stehen sie alle direkt in der Fussleiste
    hilfe("hw_core_th_lage", "hw_core_th_lage_text", { { "hw_core_th_einnahmen", "einnahmen" }, { "hw_core_th_alter", "alter" } })
    hilfe("hw_core_th_pruefen", "hw_core_th_pruefen_text", { { "hw_core_th_note", "note" }, { "hw_core_th_status", "status" } })
    hilfe("hw_core_th_ausfall", "hw_core_th_ausfall_text", { { "hw_core_th_verzug", "verzug" }, { "hw_core_th_mahn", "mahn" } })
    hilfe("hw_core_th_aufraeumen", "hw_core_th_aufraeumen_text", { { "hw_core_th_jahr", "jahr" }, { "hw_core_th_zurueck", "zurueck" } })
end

local function fremdMod(name)
    if not HW.access.present(name) then return T("hw_core_mod_fehlt"), "schlecht" end
    local nutzbar = true
    if HW.isServer() then
        nutzbar = HW.access.usable(name) ~= false
    elseif HW.settings.clientUsable ~= nil then
        nutzbar = HW.settings.clientUsable[name] ~= false
    end
    if not nutzbar then return T("hw_core_mod_version"), "schlecht" end
    return T("hw_core_mod_da"), "gut"
end

local function statusEintrag()
    local normal = HW.state() == "normal"
    local e = entry(T("hw_core_admin_status_titel"), T(normal and "hw_core_zustand_laeuft" or "hw_core_zustand_haelt"), "hw_core_g_server")
    e.reihenfolge = 1
    e.statusFarbe = normal and "gut" or "schlecht"
    e.text = zustandsSatz() or T("hw_core_admin_status_text")
    local function wert(label, value, farbe)
        e.rows[#e.rows + 1] = { c1 = label, c2 = value, c3 = "", wert = true, farbe = farbe }
    end
    wert(T("hw_core_admin_version"), HW.VERSION)
    wert(T("hw_core_admin_zustand"), e.status, e.statusFarbe)
    wert(T("hw_core_admin_rt"), fremdMod(HW.access.RT))
    wert(T("hw_core_admin_bc"), fremdMod(HW.access.BC))
    e.rows[#e.rows + 1] = { head = true, c1 = T("hw_core_admin_module"), c2 = "", c3 = "" }
    for _, id in ipairs(HW.moduleOrder) do
        if id ~= "probe" or HW.isTestVersion() then
            local g = U.grund(id)
            wert(modulName(id), g == nil and T("hw_core_an") or g, g ~= nil and "warnung" or "gut")
        end
    end
    -- die technischen Antworten der Konsole braucht nur, wer testet; fertig zeigt die Tabelle oben alles
    local antwort = {}
    for i = #HW.net.notices, 1, -1 do
        local n = HW.net.notices[i]
        if n.stufe == "konsole" and HW.isTestVersion() then
            table.insert(antwort, 1, { c1 = tostring(n.text), c2 = "", c3 = "" })
            if #antwort >= 40 then break end
        end
    end
    if #antwort > 0 then
        e.rows[#e.rows + 1] = { head = true, c1 = T("hw_core_admin_antwort"), c2 = "", c3 = "" }
        for _, row in ipairs(antwort) do e.rows[#e.rows + 1] = row end
    end
    if HW.isTestVersion() then addAction(e, T("hw_core_admin_status"), "core", { name = "status" }) end
    return e
end

local function modulEintraege(list)
    for _, id in ipairs(HW.moduleOrder) do
        if id ~= "probe" or HW.isTestVersion() then
            local on = HW.settings.isModuleEnabled(id)
            local g = U.grund(id)
            local e = entry(modulName(id), T(g == nil and "hw_core_an" or "hw_core_aus"), "hw_core_g_module")
            e.statusFarbe = g == nil and "gut" or "grau"
            e.text = T((MODUL_NAME[id] or "hw_core_mod_probe") .. "_text")
            if g ~= nil then e.text = e.text .. "\n" .. g end
            local bausteine, texte = {}, {}
            e.rows[1] = { head = true, c1 = T("hw_core_admin_teile"), c2 = "", c3 = "" }
            for _, b in ipairs(HW.settings.bausteinOrder) do
                if HW.settings.bausteine[b] == id then
                    local an = HW.settings.isOn(b)
                    local name = T("hw_core_b_" .. b)
                    local stand = T(an and "hw_core_an" or "hw_core_aus")
                    e.rows[#e.rows + 1] = { c1 = name, c2 = stand, c3 = "", wert = true, farbe = an and "gut" or "grau" }
                    bausteine[#bausteine + 1] = b
                    texte[#texte + 1] = name .. " (" .. stand .. ")"
                end
            end
            if #bausteine == 0 then e.rows = {} end
            addAction(e, T(on and "hw_core_e_modul_aus" or "hw_core_e_modul_an"), "core",
                { name = "modul", args = { id, on and "aus" or "an" }, folge = on and "hw_core_folge_modul_aus" or "hw_core_folge_modul_an" })
            if #bausteine > 0 then
                addAction(e, T("hw_core_e_baustein"), "core", { name = "umschalten", folge = "hw_core_folge_baustein",
                    wahl = { { name = "wert", titel = "hw_core_e_baustein_frage", werte = bausteine, texte = texte } } })
            end
            list[#list + 1] = e
        end
    end
end

-- Zeitraffer, Einfuehrung und Testfaelle gibt es nur in Testversionen
local function testEintraege(list)
    if not HW.isTestVersion() then return end
    local z = entry(T("hw_core_e_zeit"), "", "hw_core_g_server")
    z.text = T("hw_core_e_zeit_text")
    addAction(z, T("hw_core_admin_zeitraffer"), "core", { name = "zeitraffer", args = { 1 } })
    addAction(z, T("hw_core_admin_zeitraffer_stop"), "core", { name = "zeitraffer", args = { 0 } })
    list[#list + 1] = z

    local intro = HW.settings.get("core", "introMonate") or 3
    local i = entry(T("hw_core_e_intro"), T("hw_core_admin_intro_stand", intro), "hw_core_g_server")
    i.text = T("hw_core_e_intro_text")
    addAction(i, T(intro > 0 and "hw_core_admin_intro_aus" or "hw_core_admin_intro_an"), "core",
        { name = "wert", args = { "core", "introMonate", intro > 0 and 0 or 3 } })
    list[#list + 1] = i

    for _, id in ipairs(HW.moduleOrder) do
        local e = entry(T("hw_core_admin_selbsttest", modulName(id)), "", "hw_core_g_tests")
        e.text = T("hw_core_admin_tests")
        addAction(e, T("hw_core_admin_selbsttest_btn"), "core", { name = "test", args = { id, "selbst" } })
        for _, fall in ipairs(HW.modules[id].tests or {}) do
            addAction(e, T("hw_core_admin_test", modulName(id), tostring(fall)), "core", { name = "test", args = { id, fall } })
        end
        list[#list + 1] = e
    end
end

local function adminEntries(list, isAdmin)
    if not isAdmin then
        local e = entry(T("hw_core_admin_nur"), "")
        e.text = T("hw_core_admin_nur_text")
        list[#list + 1] = e
        return
    end
    testHilfen(list)
    list[#list + 1] = statusEintrag()
    testEintraege(list)
    modulEintraege(list)
    if HW.rl ~= nil and type(HW.rl.seiteEintrag) == "function" then list[#list + 1] = HW.rl.seiteEintrag(addAction, entry) end
    local a = entry(T("hw_core_admin_abbau_titel"), "", "hw_core_g_server")
    a.reihenfolge = 900
    a.text = T("hw_core_e_abbau_text")
    addAction(a, T("hw_core_admin_abbau"), "core", { name = "abbau", args = { "ja" }, folge = "hw_core_folge_abbau" })
    list[#list + 1] = a
end

-- ------------------------------------------------------------------ Liste eines Reiters

-- stabil nach Gruppe (feste Reihenfolge) und reihenfolge; jede Gruppe steht zusammen
local function sortiert(list)
    local rang = {}
    for _, e in ipairs(list) do
        local name = e.gruppe or ""
        local r = e.gruppeKey ~= nil and (U.RANG[e.gruppeKey] or 70) or 0
        if rang[name] == nil or r < rang[name] then rang[name] = r end
    end
    local keys = {}
    for i, e in ipairs(list) do keys[i] = { e = e, i = i } end
    table.sort(keys, function(a, b)
        local ga, gb = a.e.gruppe or "", b.e.gruppe or ""
        if ga ~= gb then
            if rang[ga] ~= rang[gb] then return rang[ga] < rang[gb] end
            return ga < gb
        end
        local ra, rb = a.e.reihenfolge or 500, b.e.reihenfolge or 500
        if ra ~= rb then return ra < rb end
        return a.i < b.i
    end)
    local out = {}
    for i, k in ipairs(keys) do out[i] = k.e end
    return out
end

-- Zwischenueberschriften in der linken Liste: vor jedem neuen Thema eine Zeile (kopf = true)
function U.mitGruppen(list)
    local out, letzte = {}, nil
    for _, e in ipairs(list) do
        if e.gruppe ~= nil and e.gruppe ~= letzte then
            out[#out + 1] = { kopf = true, titel = tostring(e.gruppe), status = "", text = "", rows = {}, actions = {} }
        end
        letzte = e.gruppe
        out[#out + 1] = e
    end
    return out
end

-- C: Eintraege eines Reiters
function U.entries(farmId, tab, isAdmin)
    local list = {}
    tab = U.ALT[tab] or tab
    local data = U.get(farmId) or {}
    if tab == "admin" then
        adminEntries(list, isAdmin)
        return U.mitGruppen(sortiert(list))
    end
    if farmId == 0 then
        local e = entry(T("hw_core_e_keinhof"), "")
        e.text = T("hw_core_e_keinhof_text")
        return { e }
    end
    if tab == "uebersicht" then overviewEntries(list, farmId, data, isAdmin) end
    if tab ~= "uebersicht" and tab ~= "foerder" then planEntries(list, farmId, tab) end
    ruheEintrag(list, tab)
    -- die Abschnitte der Uebersicht stehen in "Geldlage", nicht noch einmal als eigene Eintraege
    if tab ~= "uebersicht" then sectionEntries(list, data, tab, isAdmin) end
    if tab == "geld" and HW.heute.wirt() then geldOben(list, farmId, data, isAdmin) end
    if #list == 0 then
        local laedt = U.get(farmId) == nil
        local e = entry(T(laedt and "hw_core_laedt" or "hw_core_leer"), "")
        if not laedt then e.text = T("hw_core_leer_text") end
        list[1] = e
    end
    return U.mitGruppen(sortiert(list))
end

-- C: dieselben Eintraege als flache Zeilenliste { c1, c2, c3 } (fuer Tests anderer Module)
function U.rows(farmId, tab, isAdmin)
    local rows = {}
    if tab == "admin" and not isAdmin then return rows end
    for _, e in ipairs(U.entries(farmId, tab, isAdmin)) do
        if not e.kopf then
            rows[#rows + 1] = { c1 = e.titel, c2 = e.status, c3 = "", head = true }
            if e.text ~= "" then rows[#rows + 1] = { c1 = e.text, c2 = "", c3 = "" } end
            for _, r in ipairs(e.rows) do rows[#rows + 1] = { c1 = r.c1, c2 = r.c2, c3 = r.c3, head = r.head } end
            for _, a in ipairs(e.actions) do rows[#rows + 1] = { c1 = "> " .. a.titel, c2 = "", c3 = "", action = a.action } end
        end
    end
    return rows
end

-- ------------------------------------------------------------------ Darstellung des Detailfelds (rein, offline getestet)
-- Listenzeilen des Spiels haben je Art eine feste Hoehe und sind einzeilig. Damit nichts mit "..." abgeschnitten
-- wird, bricht der Kern selbst um und misst dabei die Breite in Pixeln (Bezug 1920 x 1080).

-- Spaltenbreiten und Schriftgroessen wie in gui/HWMenuFrame.xml (etwas Rand abgezogen)
-- { Breite, Schriftgroesse, fett, Grossbuchstaben }; Titel der Liste fett gemessen, weil der markierte fett steht
U.BREITE = { text = { 930, 17 }, kopf = { 700, 17, true, true }, label = { 400, 17 }, wert = { 510, 18 },
    d1 = { 290, 17 }, d2 = { 400, 17 }, d3 = { 210, 18 }, blabel = { 710, 17 }, bwert = { 200, 18 },
    titel = { 265, 18, true }, voll = { 420, 18, true }, status = { 140, 16, true },
    wname = { 540, 17 }, wmarke = { 150, 17 }, wpreis = { 200, 18 } }

-- Gruende, die nur wiederholen, was die Seite schon zeigt: der Knopf bleibt grau, ohne Satz dazu
U.GRUND_TRIVIAL = { hw_bank_aus_kein_dispo = true, hw_bank_aus_kein_festgeld = true, hw_bank_aus_kein_rueckstand = true }

-- Textbreite in Bezugs-Pixeln; ohne Messfunktion (Tests) eine vorsichtige Schaetzung
function U.textWidth(text, size, bold)
    if type(getTextWidth) == "function" and g_pixelSizeScaledX ~= nil and g_pixelSizeScaledY ~= nil then
        local ok, w = pcall(function()
            if setTextBold ~= nil then setTextBold(bold == true) end
            local res = getTextWidth(size * g_pixelSizeScaledY, text)
            if setTextBold ~= nil then setTextBold(false) end
            return res / g_pixelSizeScaledX
        end)
        if ok and type(w) == "number" and w > 0 then return w end
    end
    local _, zeichen = string.gsub(text, "[^\128-\191]", "")
    return zeichen * size * (bold and 0.64 or 0.55)
end

function U.passt(text, art)
    local b = U.BREITE[art]
    if b[4] then text = string.upper(text) end
    return U.textWidth(text, b[2], b[3]) <= b[1]
end

-- ein einzelnes zu langes Wort an Zeichengrenzen teilen (nie abschneiden)
local function teile(wort, art, lines)
    local stueck = ""
    for zeichen in string.gmatch(wort, "[%z\1-\127\194-\244][\128-\191]*") do
        if stueck ~= "" and not U.passt(stueck .. zeichen, art) then
            lines[#lines + 1] = stueck
            stueck = zeichen
        else
            stueck = stueck .. zeichen
        end
    end
    return stueck
end

-- Umbruch an Wortgrenzen; "\n" bleibt ein Umbruch
function U.umbruch(text, art)
    local lines = {}
    for absatz in string.gmatch(tostring(text or "") .. "\n", "(.-)\n") do
        local line = ""
        for wort in string.gmatch(absatz, "%S+") do
            local probe = line == "" and wort or (line .. " " .. wort)
            if U.passt(probe, art) then
                line = probe
            else
                if line ~= "" then lines[#lines + 1] = line end
                line = U.passt(wort, art) and wort or teile(wort, art, lines)
            end
        end
        lines[#lines + 1] = line
    end
    while #lines > 1 and lines[#lines] == "" do table.remove(lines) end
    return lines
end

-- Liefert die Anzeigezeilen eines Eintrags: { kind, c1, c2, c3, farbe, linie }
--   kind: "text" Fliesstext ohne Linie | "kopf" Zwischenueberschrift | "zeile" Bezeichnung + Wert |
--         "drei" drei Spalten | "betrag" langer Text + Wert rechts | "wahl" Moeglichkeit + Marke + Preis |
--         "leer" Abstand | "luft" kleiner Abstand zwischen Linie und Fliesstext
--   eng = true: Teilzeile einer umbrochenen Tabellenzeile (niedriger)
function U.displayRows(e)
    local out = {}
    local function put(kind, c1, c2, c3, farbe, linie)
        out[#out + 1] = { kind = kind, c1 = c1 or "", c2 = c2 or "", c3 = c3 or "", farbe = farbe, linie = linie == true }
    end
    local function leer() if #out > 0 and out[#out].kind ~= "leer" then put("leer") end end
    local TABELLE = { zeile = true, drei = true, betrag = true, wahl = true }
    -- Fliesstext klebt nicht an der Linie darueber, eine Tabelle nicht am Text darueber
    local function luft(kind)
        local vor = out[#out]
        if vor == nil then return end
        if (kind == "text" and vor.linie) or (TABELLE[kind] and vor.kind == "text") then put("luft") end
    end
    -- Fliesstext: Zustandsfarbe nur bei Warnung und Fehler, "gut" bleibt ruhig
    local function absatz(text, farbe)
        if farbe == "gut" then farbe = nil end
        for _, line in ipairs(U.umbruch(text, "text")) do
            if line == "" then leer() else luft("text"); put("text", line, "", "", farbe) end
        end
    end
    -- mehrspaltige Zeile: jede Spalte fuer sich umbrechen; die Linie steht unter der letzten Teilzeile
    local function spalten(kind, werte, arten, farbe)
        local teil, n = {}, 1
        for i = 1, 3 do
            teil[i] = (werte[i] ~= "" and arten[i] ~= nil) and U.umbruch(werte[i], arten[i]) or {}
            if #teil[i] > n then n = #teil[i] end
        end
        luft(kind)
        for i = 1, n do
            put(kind, teil[1][i], teil[2][i], teil[3][i], farbe, i == n)
            if i < n then out[#out].eng = true end
        end
    end
    if e.text ~= nil and e.text ~= "" then
        absatz(e.text)
        leer()
    end
    local vorText = false
    for _, r in ipairs(e.rows or {}) do
        local c1, c2, c3 = tostring(r.c1 or ""), tostring(r.c2 or ""), tostring(r.c3 or "")
        local istText = false
        if r.head then
            leer()
            for _, line in ipairs(U.umbruch(c1, "kopf")) do put("kopf", line, "", "", nil, true) end
            out[#out].c3 = c3      -- Spaltenkopf rechts (Wahlseiten)
        elseif c2 == "" and c3 == "" and not r.wert then
            if vorText then leer() end      -- jede Aussage fuer sich
            absatz(c1, r.farbe)
            istText = true
        elseif r.wahl then
            spalten("wahl", { c1, c2, c3 }, { "wname", "wmarke", "wpreis" }, r.farbe)
        elseif c2 == "" and c3 ~= "" then
            spalten("betrag", { c1, "", c3 }, { "blabel", nil, "bwert" }, r.farbe)
        elseif c3 == "" and not U.passt(c1, "label") and U.passt(c2, "bwert") then
            -- kurzer Wert: die Beschriftung bekommt den Platz
            spalten("betrag", { c1, "", c2 }, { "blabel", nil, "bwert" }, r.farbe)
        elseif c3 == "" then
            spalten("zeile", { c1, c2 }, { "label", "wert" }, r.farbe)
        else
            spalten("drei", { c1, c2, c3 }, { "d1", "d2", "d3" }, r.farbe)
        end
        vorText = istText
    end
    -- graue Knoepfe: ruhig sagen, warum - jeder Grund nur einmal, Selbstverstaendliches gar nicht
    local gruende, knoepfe = {}, {}
    for _, a in ipairs(e.actions or {}) do
        if a.aus ~= nil and not U.GRUND_TRIVIAL[a.ausKey or ""] then
            if knoepfe[a.aus] == nil then gruende[#gruende + 1] = a.aus; knoepfe[a.aus] = {} end
            knoepfe[a.aus][#knoepfe[a.aus] + 1] = a.titel
        end
    end
    for i, grund in ipairs(gruende) do
        if i == 1 then leer() end
        absatz(T("hw_core_knopf_aus", table.concat(knoepfe[grund], ", "), grund), "grau")
    end
    while #out > 0 and out[#out].kind == "leer" do table.remove(out) end
    return out
end

-- C: Bilddatei zu einem Fahrzeug-XML (Shop-Bild) oder nil
function U.imageOf(xmlFilename)
    if type(xmlFilename) ~= "string" or xmlFilename == "" then return nil end
    local image = nil
    pcall(function()
        local item = g_storeManager:getItemByXMLFilename(xmlFilename)
        if item ~= nil then image = item.imageFilename end
    end)
    return image
end

-- C: Aktion eines Eintrags ausfuehren. args ersetzt die Argumente (nach einer Auswahl).
function U.runAction(a, args)
    if type(a) ~= "table" or type(a.action) ~= "table" or a.aus ~= nil then return false end
    return HW.net.sendAction(a.action.modul, a.action.name, args or a.action.args) ~= false
end
