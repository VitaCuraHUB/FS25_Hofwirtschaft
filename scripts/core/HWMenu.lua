-- FS25_Hofwirtschaft - Menue: Daten und Zeilen (Bauplan 2.2, AP5). Gehoert dem Kern.
-- Eine Seite "Hofwirtschaft" im Spielmenue mit den Reitern Uebersicht, Mein Hof, Bank & Vertraege, Jahr
-- und (nur fuer Admins) Verwaltung. Die Seite selbst steht in HWMenuFrame.lua / gui/.
-- Das Menue laeuft auf dem Client, die Daten liegen auf dem Server: Abschnitte, Faelligkeiten und
-- Aktionen werden auf dem SERVER berechnet und als Zustand "menu" je Hof geliefert.
-- Statt Konsole (G0 Punkt 11: auf Alex' Client nicht nutzbar) gibt es jede Admin- und Testaktion als Zeile
-- im Reiter Verwaltung.
--
-- Module:
--   HW.menu.registerSection("<id>", { reiter = "bank", titel = "hw_bank_titel",
--       rows = function(farmId) return { ... } end,            -- S
--       actions = { { name = "kuendigen", titel = "hw_bank_btn_kuendigen", admin = false, confirm = false } } })
--   Eine Zeile ist eine Liste von bis zu drei Zellen. Eine Zelle ist
--       ein Text          "frei"            oder ein Textschluessel "hw_bank_x" (wird beim Client uebersetzt)
--       eine Zahl         1234
--       { geld = 1234 }                     Geldbetrag in der Waehrung des Clients
--       { key = "hw_bank_x", 3, "abc" }     Textschluessel mit Platzhaltern (%d, %s)
--       { monat = 27 }                      fortlaufender Monat als "Maerz, Jahr 3"
--   Optional traegt die Zeile selbst eine Aktion:  { "Vertrag 3", { geld = 500 }, aktion = "kuendigen", args = { 3 } }
--   HW.menu.push(farmId)  S: Daten dieses Hofs neu senden.

HW.menu = {
    sections = {}, order = {}, client = {},
    REITER = { uebersicht = true, hof = true, bank = true, jahr = true },
    TABS = { "uebersicht", "hof", "bank", "jahr", "admin" },
}

local U = HW.menu
local unpackFn = unpack or table.unpack

function U.registerSection(modulId, def)
    if type(def) ~= "table" or not U.REITER[def.reiter] or type(def.titel) ~= "string" or type(def.rows) ~= "function" then
        HW.log(modulId, "Menue-Abschnitt abgelehnt (reiter, titel, rows noetig)")
        return false
    end
    def.modul = modulId
    def.key = def.key or (modulId .. ":" .. def.titel)
    if U.sections[def.key] == nil then U.order[#U.order + 1] = def.key end
    U.sections[def.key] = def
    return true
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
                actions[i] = { name = a.name, titel = a.titel, admin = a.admin == true, confirm = a.confirm == true, wahl = a.wahl }
            end
            rows = type(rows) == "table" and rows or {}
            if #rows > 0 or #actions > 0 then     -- Abschnitte ohne Zeilen und ohne Aktionen reisen nicht mit
                result[#result + 1] = { key = key, modul = def.modul, reiter = def.reiter, titel = def.titel,
                    rows = rows, actions = actions, beschreibung = def.beschreibung, bild = def.bild, gruppe = def.gruppe }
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

-- C: die offene Seite neu zeichnen (HWMenuFrame haengt sich hier ein)
function U.changed()
    if U.onChanged ~= nil then pcall(U.onChanged) end
end

-- ------------------------------------------------------------------ Texte (Client)

local function T(key, ...)
    local text = key
    pcall(function() text = g_i18n:getText(key, HW.modName) end)
    if select("#", ...) > 0 then
        local ok, res = pcall(string.format, text, ...)
        if ok then text = res end
    end
    return text
end
U.text = T

function U.monthText(monat)
    local m = HW.monthOfYear(monat)
    local name = tostring(m)
    pcall(function()
        local t = g_i18n:getText("ui_month" .. m)
        if type(t) == "string" and string.sub(t, 1, 7) ~= "Missing" then name = t end
    end)
    return T("hw_core_monat", name, HW.yearOf(monat) + 1)
end

-- Zelle zu Text (siehe Kopf)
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
        if v == math.floor(v) then return string.format("%d", v) end
        return string.format("%.2f", v)
    elseif t == "boolean" then
        return T(v and "hw_core_ja" or "hw_core_nein")
    elseif t == "table" then
        if v.geld ~= nil then
            local text = tostring(v.geld)
            pcall(function() text = g_i18n:formatMoney(v.geld, 0, true, true) end)
            return text
        elseif v.monat ~= nil then
            return U.monthText(v.monat)
        elseif v.key ~= nil then
            local args = {}
            for i, a in ipairs(v) do
                if type(a) == "table" or (type(a) == "string" and (string.sub(a, 1, 3) == "hw_" or string.sub(a, 1, 9) == "fillType_")) then
                    args[i] = U.cell(a)
                else
                    args[i] = a
                end
            end
            return T(v.key, unpackFn(args))
        end
    end
    return tostring(v)
end

-- Text einer Faelligkeit: Textschluessel, Zelle oder Schluessel mit Platzhaltern a, b, c (Zahl = Geld)
function U.dueText(d)
    if type(d.text) == "string" and (d.a ~= nil or d.b ~= nil or d.c ~= nil) then
        local args = {}
        for i, a in ipairs({ d.a, d.b, d.c }) do
            if type(a) == "number" then args[i] = U.cell({ geld = a }) else args[i] = U.cell(a) end
        end
        for i = #args + 1, 3 do args[i] = "" end
        local ok, res = pcall(string.format, T(d.text), unpackFn(args))
        if ok then return res end
    end
    return U.cell(d.text)
end

-- ------------------------------------------------------------------ Zeilen je Reiter (Client)

local function isAdminClient()
    if HW.isServer() and HW.isClient() then return true end      -- Einzelspieler / Host
    return g_currentMission ~= nil and g_currentMission.isMasterUser == true
end
U.isAdminClient = isAdminClient

-- Reiter, die dieser Spieler sieht
function U.tabs(isAdmin)
    local list = {}
    for _, t in ipairs(U.TABS) do
        if t ~= "admin" or isAdmin then list[#list + 1] = t end
    end
    return list
end

local STIL = { warn = "hw_core_stil_achtung", gelb = "hw_core_stil_achtung", rot = "hw_core_stil_dringend" }

local function fmt(text, args)
    local ok, res = pcall(string.format, text, unpackFn(args))
    return ok and res or text
end

-- Eine Zeile eines Moduls in ein bis zwei Anzeigezeilen wandeln. Vier Formen sind erlaubt:
--   Liste von Zellen (Vertrag v2)                      { "hw_x", { geld = 5 }, 3 }
--   Text mit drei Platzhaltern (Bank)                  { text = "hw_bank_x", a, b, c, stil = "ok"|"warn"|"rot" }   Zahl = Geld
--   Text mit Argumentliste und Betrag (Betrieb)        { textKey = "hw_btr_x", args = {...}, betrag = n, ampel = "gruen"|"gelb"|"rot" }
--   Richtlinien-Zeile (rl, Tabelle R1)                 { nr, name, status, warum, ausloeser, stand, naechste, droht, ... }
function U.rowTexts(r, monat)
    if type(r.textKey) == "string" then
        local args = {}
        for i, a in ipairs(r.args or {}) do args[i] = (type(a) == "table" or type(a) == "string") and U.cell(a) or a end
        return { { c1 = fmt(T(r.textKey), args), c2 = STIL[r.ampel] ~= nil and T(STIL[r.ampel]) or "",
            c3 = r.betrag ~= nil and U.cell({ geld = r.betrag }) or "" } }
    elseif type(r.text) == "string" and r[1] == nil and r.status == nil then
        local args = {}
        for i, a in ipairs({ r.a, r.b, r.c }) do
            if type(a) == "number" then args[i] = U.cell({ geld = a }) else args[i] = U.cell(a) end
        end
        for i = #args + 1, 3 do args[i] = "" end
        -- Formen (ab 0.4.92): Ueberschrift { text, kopf = true }; Bezeichnung links, Wert rechts { text, w, w3 }; sonst ein Satz.
        -- Die frueher angehaengte Spalte "Achtung" gibt es nicht mehr: sie stand mitten in der Zeile und glich einem Wert.
        local c1 = fmt(T(r.text), args)
        if r.kopf then return { { c1 = c1, c2 = "", c3 = "", head = true } } end
        if r.w ~= nil then return { { c1 = c1, c2 = U.cell(r.w), c3 = r.w3 ~= nil and U.cell(r.w3) or "" } } end
        return { { c1 = c1, c2 = "", c3 = "" } }
    elseif type(r.name) == "string" and r.status ~= nil and HW.rl ~= nil and type(HW.rl.zeileText) == "function" then
        local ok, t = pcall(HW.rl.zeileText, r, monat or HW.month())
        if ok and type(t) == "table" then
            local out = { { c1 = tostring(t.name), c2 = tostring(t.warum), c3 = tostring(t.droht) } }
            local zweite = tostring(t.stand)
            if t.schonfrist ~= nil then zweite = zweite .. " - " .. tostring(t.schonfrist) end
            out[2] = { c1 = "     " .. tostring(t.ausloeser), c2 = zweite, c3 = tostring(t.naechste) }
            return out
        end
    end
    return { { c1 = U.cell(r[1]), c2 = U.cell(r[2]), c3 = U.cell(r[3]) } }
end

local function sectionRows(rows, data, tab, isAdmin)
    for _, sec in ipairs(data.sections or {}) do
        if sec.reiter == tab then
            rows[#rows + 1] = { c1 = T(sec.titel), c2 = "", c3 = "", head = true }
            for _, r in ipairs(sec.rows or {}) do
                local list = U.rowTexts(r, data.monat)
                if type(r.aktion) == "string" then
                    list[1].action = { modul = sec.modul, name = r.aktion, args = r.args or {}, confirm = r.confirm == true, wahl = r.wahl }
                end
                for _, row in ipairs(list) do rows[#rows + 1] = row end
            end
            for _, a in ipairs(sec.actions or {}) do
                if isAdmin or not a.admin then
                    rows[#rows + 1] = { c1 = "> " .. T(a.titel), c2 = "", c3 = "",
                        action = { modul = sec.modul, name = a.name, args = {}, confirm = a.confirm, wahl = a.wahl } }
                end
            end
        end
    end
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
            texts[i] = U.cell({ geld = w })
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

local function overviewRows(rows, data)
    if HW.state() ~= "normal" then
        rows[#rows + 1] = { c1 = T(HW.state() == "abgebaut" and "hw_core_abgebaut" or "hw_core_schutz", HW.stateReason()), c2 = "", c3 = "" }
    end
    rows[#rows + 1] = { c1 = T("hw_core_heute"), c2 = U.monthText(data.monat or HW.month()), c3 = "" }
    local due = data.due or {}
    rows[#rows + 1] = { c1 = T("hw_core_faellig"), c2 = "", c3 = "", head = true }
    if #due == 0 then
        rows[#rows + 1] = { c1 = T("hw_core_nichts_faellig"), c2 = "", c3 = "" }
    end
    for _, d in ipairs(due) do
        rows[#rows + 1] = { c1 = U.monthText(d.monat or 0), c2 = U.dueText(d), c3 = U.cell({ geld = d.betrag or 0 }) }
    end
    local shown = 0
    for i = #HW.net.notices, 1, -1 do
        local n = HW.net.notices[i]
        if n.stufe ~= "konsole" then
            if shown == 0 then rows[#rows + 1] = { c1 = T("hw_core_meldungen"), c2 = "", c3 = "", head = true } end
            rows[#rows + 1] = { c1 = n.text, c2 = "", c3 = n.monat ~= nil and U.monthText(n.monat) or "" }
            shown = shown + 1
            if shown >= 12 then break end
        end
    end
end

local function planRows(rows, farmId)
    if #HW.plan.order == 0 then return end
    rows[#rows + 1] = { c1 = T("hw_core_jahresplanung"), c2 = "", c3 = T("hw_core_plan_hinweis"), head = true }
    for _, key in ipairs(HW.plan.order) do
        local def = HW.plan.entries[key]
        if HW.modules[def.modul] == nil or HW.isModuleOn(def.modul) then
            local current = HW.plan.get(farmId, key)
            local nextOpt = def.optionen[1]
            for i, o in ipairs(def.optionen) do
                if o == current then nextOpt = def.optionen[(i % #def.optionen) + 1] end
            end
            local function optText(o)
                if type(def.optionTexte) == "table" and def.optionTexte[o] ~= nil then return U.cell(def.optionTexte[o]) end
                return tostring(o)
            end
            rows[#rows + 1] = { c1 = def.titel ~= nil and T(def.titel) or key, c2 = optText(current), c3 = "> " .. optText(nextOpt),
                action = { modul = "core", name = "plan", args = { key, nextOpt } } }
        end
    end
end

local function adminRows(rows)
    local function act(text, name, args, confirm, c2)
        rows[#rows + 1] = { c1 = "> " .. text, c2 = c2 or "", c3 = "", action = { modul = "core", name = name, args = args or {}, confirm = confirm } }
    end
    rows[#rows + 1] = { c1 = T("hw_core_admin_titel"), c2 = string.format("%s (API %d)", HW.VERSION, HW.API), c3 = HW.state(), head = true }
    act(T("hw_core_admin_status"), "status")
    act(T("hw_core_admin_zeitraffer"), "zeitraffer", { 1 })
    act(T("hw_core_admin_zeitraffer_stop"), "zeitraffer", { 0 })
    act(T("hw_core_admin_neuladen"), "menu")
    local intro = HW.settings.get("core", "introMonate") or 3
    act(T(intro > 0 and "hw_core_admin_intro_aus" or "hw_core_admin_intro_an"), "wert", { "core", "introMonate", intro > 0 and 0 or 3 },
        false, T("hw_core_admin_intro_stand", intro))
    rows[#rows + 1] = { c1 = T("hw_core_admin_module"), c2 = "", c3 = "", head = true }
    for _, id in ipairs(HW.moduleOrder) do
        local on = HW.settings.isModuleEnabled(id)
        act(T("hw_core_admin_modul", id), "modul", { id, on and "aus" or "an" }, false, tostring(HW.moduleStatus[id]))
    end
    rows[#rows + 1] = { c1 = T("hw_core_admin_bausteine"), c2 = "", c3 = "", head = true }
    for _, b in ipairs(HW.settings.bausteinOrder) do
        local on = HW.settings.isOn(b)
        local stand = T(on and "hw_core_an" or "hw_core_aus")
        if on and HW.intro(b) then stand = stand .. " (" .. T("hw_core_einfuehrung_kurz") .. ")" end
        act(b .. " (" .. tostring(HW.settings.bausteine[b]) .. ")", "set", { b, on and "aus" or "an" }, false, stand)
    end
    rows[#rows + 1] = { c1 = T("hw_core_admin_tests"), c2 = "", c3 = "", head = true }
    for _, id in ipairs(HW.moduleOrder) do
        act(T("hw_core_admin_selbsttest", id), "test", { id, "selbst" }, false, tostring(HW.moduleStatus[id]))
        for _, fall in ipairs(HW.modules[id].tests or {}) do
            act(T("hw_core_admin_test", id, tostring(fall)), "test", { id, fall })
        end
    end
    rows[#rows + 1] = { c1 = T("hw_core_admin_abbau_titel"), c2 = "", c3 = "", head = true }
    act(T("hw_core_admin_abbau"), "abbau", { "ja" }, true)
    local lines = {}
    for i = #HW.net.notices, 1, -1 do
        local n = HW.net.notices[i]
        if n.stufe == "konsole" then
            table.insert(lines, 1, n.text)
            if #lines >= 14 then break end
        end
    end
    if #lines > 0 then
        rows[#rows + 1] = { c1 = T("hw_core_admin_antwort"), c2 = "", c3 = "", head = true }
        for _, line in ipairs(lines) do rows[#rows + 1] = { c1 = line, c2 = "", c3 = "" } end
    end
end

-- C: Zeilen eines Reiters. Jede Zeile { c1, c2, c3 [, head = true] [, action = { modul, name, args, confirm }] }
function U.rows(farmId, tab, isAdmin)
    local rows = {}
    local data = U.get(farmId) or {}
    if tab == "admin" then
        if isAdmin then adminRows(rows) end
        return rows
    end
    if tab == "uebersicht" then overviewRows(rows, data) end
    if tab == "jahr" then planRows(rows, farmId) end
    sectionRows(rows, data, tab, isAdmin)
    if #rows == 0 then
        rows[1] = { c1 = T(U.get(farmId) == nil and "hw_core_laedt" or "hw_core_leer"), c2 = "", c3 = "" }
    end
    return rows
end

-- C: Aktion einer Zeile ausfuehren (nach Rueckfrage und Auswahl). args ersetzt die Argumente der Zeile.
-- Liefert true, wenn etwas gesendet wurde.
function U.run(row, args)
    if type(row) ~= "table" or type(row.action) ~= "table" then return false end
    local a = row.action
    return HW.net.sendAction(a.modul, a.name, args or a.args) ~= false
end

-- ====================================================================================================
-- Eintraege fuer die Seite mit Liste (links) und Detailfeld (rechts), ab 0.3.90.
-- Vorbild im Aufbau ist RedTapes Menue: je Reiter eine Liste von Eintraegen; der gewaehlte Eintrag zeigt rechts
-- Ueberschrift, Beschreibung, eine Tabelle und - wenn vorhanden - ein Bild; seine Aktionen stehen als Knoepfe
-- in der Fussleiste. Module muessen dafuer nichts aendern:
--   * jeder angemeldete Abschnitt (registerSection) wird EIN Eintrag, seine Zeilen die Tabelle, seine Aktionen
--     und die Aktionen seiner Zeilen die Knoepfe
--   * Richtlinien-Zeilen (Modul rl) werden je Richtlinie ein eigener Eintrag
--   * optional am Abschnitt: beschreibung = "hw_x_text" (Text ueber der Tabelle), bild = "<xml des Fahrzeugs>"
--   * optional an einer Zeile: eintrag = true  -> die Zeile wird ein eigener Eintrag (c1 = Titel, c2 = Stand)
-- Ein Eintrag: { titel, status, text, rows = { {c1,c2,c3} }, actions = { { titel, action } }, bild }

local function trimAction(text)
    text = tostring(text or "")
    if string.sub(text, 1, 2) == "> " then text = string.sub(text, 3) end
    return text
end

local function entry(titel, status)
    return { titel = tostring(titel or ""), status = tostring(status or ""), text = "", rows = {}, actions = {} }
end

local function addAction(e, titel, modul, name, args, confirm, wahl)
    e.actions[#e.actions + 1] = { titel = trimAction(titel),
        action = { modul = modul, name = name, args = args or {}, confirm = confirm == true, wahl = wahl } }
end

local function ruleEntry(list, r, monat)
    local ok, t = pcall(HW.rl.zeileText, r, monat or HW.month())
    if not ok or type(t) ~= "table" then return false end
    local e = entry(t.name, t.status)
    e.text = tostring(t.warum or "")
    -- "Wird aktiv" nur zeigen, solange die Richtlinie den Hof noch nicht betrifft (Lauf 0.3.91: Widerspruch)
    if r.status == "nicht" then
        e.rows[#e.rows + 1] = { c1 = T("hw_core_rl_ausloeser"), c2 = tostring(t.ausloeser or ""), c3 = "" }
    else
        e.rows[#e.rows + 1] = { c1 = T("hw_core_rl_stand"), c2 = tostring(t.stand or ""), c3 = "" }
        e.rows[#e.rows + 1] = { c1 = T("hw_core_rl_droht"), c2 = tostring(t.droht or ""), c3 = "" }
    end
    e.rows[#e.rows + 1] = { c1 = T("hw_core_rl_naechste"), c2 = tostring(t.naechste or ""), c3 = "" }
    if t.schonfrist ~= nil then e.rows[#e.rows + 1] = { c1 = T("hw_core_rl_schonfrist"), c2 = tostring(t.schonfrist), c3 = "" } end
    list[#list + 1] = e
    return true
end

local function sectionEntries(list, data, tab, isAdmin)
    for _, sec in ipairs(data.sections or {}) do
        if sec.reiter == tab then
            local gruppe = T(sec.gruppe or U.GRUPPE[sec.modul] or "hw_core_g_sonst")
            local e = entry(T(sec.titel), "")
            e.gruppe = gruppe
            if sec.beschreibung ~= nil then e.text = U.cell(sec.beschreibung) end
            e.bild = sec.bild
            local einzeln = {}
            for _, r in ipairs(sec.rows or {}) do
                if type(r.name) == "string" and r.status ~= nil and HW.rl ~= nil and type(HW.rl.zeileText) == "function" then
                    ruleEntry(einzeln, r, data.monat)
                else
                    local texts = U.rowTexts(r, data.monat)
                    if r.eintrag == true then
                        local own = entry(texts[1].c1, texts[1].c2)
                        own.text = texts[1].c3
                        own.bild = r.bild
                        if type(r.aktion) == "string" then
                            addAction(own, T(r.aktionTitel or "hw_core_btn_ausfuehren"), sec.modul, r.aktion, r.args, r.confirm, r.wahl)
                        end
                        -- mehrere Knoepfe und eine eigene Tabelle am Eintrag (z. B. je Fahrzeugfinanzierung)
                        for _, a in ipairs(r.aktionen or {}) do
                            addAction(own, T(a.titel), sec.modul, a.name, a.args, a.confirm, a.wahl)
                        end
                        for _, z in ipairs(r.zeilen or {}) do
                            for _, row in ipairs(U.rowTexts(z, data.monat)) do own.rows[#own.rows + 1] = row end
                        end
                        einzeln[#einzeln + 1] = own
                    else
                        for _, row in ipairs(texts) do e.rows[#e.rows + 1] = row end
                        if type(r.aktion) == "string" then
                            addAction(e, r.aktionTitel ~= nil and T(r.aktionTitel) or texts[1].c1, sec.modul, r.aktion, r.args, r.confirm, r.wahl)
                        end
                    end
                end
            end
            for _, a in ipairs(sec.actions or {}) do
                if isAdmin or not a.admin then addAction(e, T(a.titel), sec.modul, a.name, {}, a.confirm, a.wahl) end
            end
            if #e.rows > 0 or #e.actions > 0 then list[#list + 1] = e end
            for _, own in ipairs(einzeln) do
                own.gruppe = gruppe
                list[#list + 1] = own
            end
        end
    end
end

local function overviewEntries(list, data)
    local jetzt = data.monat or HW.month()
    local e = entry(T("hw_core_e_stand"), U.monthText(jetzt))
    e.gruppe = T("hw_core_g_ueberblick")
    if HW.state() ~= "normal" then
        e.text = T(HW.state() == "abgebaut" and "hw_core_abgebaut" or "hw_core_schutz", HW.stateReason())
    else
        e.text = T("hw_core_e_stand_text")
    end
    -- je Monat ein Block mit Zwischenueberschrift und Summe
    local due = data.due or {}
    local monat, summe, zahl = nil, 0, 0
    local function abschluss()
        if monat ~= nil and zahl > 1 then e.rows[#e.rows + 1] = { c1 = T("hw_core_due_summe"), c2 = "", c3 = U.cell({ geld = summe }) } end
    end
    for _, d in ipairs(due) do
        if d.monat ~= monat then
            abschluss()
            monat, summe, zahl = d.monat, 0, 0
            local kopf = (d.monat or 0) <= jetzt + 1 and T("hw_core_due_jetzt", U.monthText(d.monat or 0)) or U.monthText(d.monat or 0)
            e.rows[#e.rows + 1] = { head = true, c1 = kopf, c2 = "", c3 = "" }
        end
        e.rows[#e.rows + 1] = { c1 = U.dueText(d), c2 = "", c3 = U.cell({ geld = d.betrag or 0 }), betrag = true }
        summe = summe + (d.betrag or 0)
        zahl = zahl + 1
    end
    abschluss()
    if #due == 0 then e.rows[1] = { c1 = T("hw_core_nichts_faellig"), c2 = "", c3 = "" } end
    list[#list + 1] = e

    local m = entry(T("hw_core_meldungen"), "")
    m.gruppe = e.gruppe
    local anzahl = 0
    for i = #HW.net.notices, 1, -1 do
        local n = HW.net.notices[i]
        if n.stufe ~= "konsole" then
            m.rows[#m.rows + 1] = { c1 = n.text, c2 = "", c3 = n.monat ~= nil and U.monthText(n.monat) or "", betrag = true }
            anzahl = anzahl + 1
            if anzahl >= 30 then break end
        end
    end
    if anzahl == 0 then m.text = T("hw_core_keine_meldungen") else m.status = tostring(anzahl) end
    list[#list + 1] = m
end

local function planEntries(list, farmId)
    for _, key in ipairs(HW.plan.order) do
        local def = HW.plan.entries[key]
        if HW.modules[def.modul] == nil or HW.isModuleOn(def.modul) then
            local function optText(o)
                if type(def.optionTexte) == "table" and def.optionTexte[o] ~= nil then return U.cell(def.optionTexte[o]) end
                return tostring(o)
            end
            local current = HW.plan.get(farmId, key)
            local e = entry(def.titel ~= nil and T(def.titel) or key, optText(current))
            e.gruppe = T(def.gruppe or U.GRUPPE_PLAN[def.modul] or "hw_core_g_planung")
            local besch = def.beschreibung
            if type(besch) == "function" then
                local okB, res = pcall(besch, farmId)
                besch = okB and res or nil
            end
            e.text = besch ~= nil and (U.cell(besch) .. " " .. T("hw_core_plan_text")) or T("hw_core_plan_text")
            local texte = {}
            for i, o in ipairs(def.optionen) do
                texte[i] = optText(o)
                e.rows[#e.rows + 1] = { c1 = texte[i], c2 = o == current and T("hw_core_plan_gewaehlt") or "", c3 = "" }
            end
            addAction(e, T("hw_core_btn_waehlen"), "core", "plan", { key = key }, false,
                { { name = "wert", titel = def.titel or "hw_core_wahl", werte = def.optionen, texte = texte } })
            list[#list + 1] = e
        end
    end
end

local function adminEntries(list, isAdmin)
    if not isAdmin then
        local e = entry(T("hw_core_admin_nur"), "")
        e.text = T("hw_core_admin_nur_text")
        -- Anmeldung als Admin gleich hier, ohne Umweg ueber die Spieleinstellungen (Wunsch Alex 20.12.2026)
        addAction(e, T("hw_core_admin_anmelden"), "menu", "admin_login")
        list[#list + 1] = e
        return
    end
    -- Testhilfen Bank: eigener Bereich ganz oben, nur in Testversionen, in Alltagssprache (ab 0.4.92)
    if HW.isTestVersion() and HW.modules.bank ~= nil then
        local gruppe = T("hw_core_g_testhilfen")
        local function hilfe(titel, text, knoepfe)
            local e = entry(T(titel), "")
            e.text = T(text)
            for _, k in ipairs(knoepfe) do addAction(e, T(k[1]), "bank", "test", { k[2] }) end
            e.gruppe = gruppe
            list[#list + 1] = e
        end
        hilfe("hw_core_th_lage", "hw_core_th_lage_text", { { "hw_core_th_einnahmen", "einnahmen" }, { "hw_core_th_alter", "alter" }, { "hw_core_th_note", "note" } })
        hilfe("hw_core_th_ausfall", "hw_core_th_ausfall_text", { { "hw_core_th_verzug", "verzug" }, { "hw_core_th_mahn", "mahn" } })
        hilfe("hw_core_th_aufraeumen", "hw_core_th_aufraeumen_text", { { "hw_core_th_jahr", "jahr" }, { "hw_core_th_zurueck", "zurueck" }, { "hw_core_th_status", "status" } })
    end
    local s = entry(T("hw_core_admin_status"), HW.state())
    s.text = string.format("Hofwirtschaft %s (API %d)", HW.VERSION, HW.API)
    for i = #HW.net.notices, 1, -1 do
        local n = HW.net.notices[i]
        if n.stufe == "konsole" then
            table.insert(s.rows, 1, { c1 = n.text, c2 = "", c3 = "" })
            if #s.rows >= 40 then break end
        end
    end
    addAction(s, T("hw_core_admin_status"), "core", "status")
    addAction(s, T("hw_core_admin_neuladen"), "core", "menu")
    s.gruppe = T("hw_core_g_server")
    list[#list + 1] = s

    local z = entry(T("hw_core_e_zeit"), "")
    z.text = T("hw_core_e_zeit_text")
    addAction(z, T("hw_core_admin_zeitraffer"), "core", "zeitraffer", { 1 })
    addAction(z, T("hw_core_admin_zeitraffer_stop"), "core", "zeitraffer", { 0 })
    z.gruppe = s.gruppe
    list[#list + 1] = z

    local intro = HW.settings.get("core", "introMonate") or 3
    local i = entry(T("hw_core_e_intro"), T("hw_core_admin_intro_stand", intro))
    i.text = T("hw_core_e_intro_text")
    addAction(i, T(intro > 0 and "hw_core_admin_intro_aus" or "hw_core_admin_intro_an"), "core", "wert", { "core", "introMonate", intro > 0 and 0 or 3 })
    i.gruppe = s.gruppe
    list[#list + 1] = i

    for _, id in ipairs(HW.moduleOrder) do
        local on = HW.settings.isModuleEnabled(id)
        local e = entry(T("hw_core_admin_modul", id), tostring(HW.moduleStatus[id]))
        e.text = T("hw_core_e_modul_text")
        local bausteine, texte = {}, {}
        for _, b in ipairs(HW.settings.bausteinOrder) do
            if HW.settings.bausteine[b] == id then
                local an = HW.settings.isOn(b)
                local stand = T(an and "hw_core_an" or "hw_core_aus")
                if an and HW.intro(b) then stand = stand .. " (" .. T("hw_core_einfuehrung_kurz") .. ")" end
                e.rows[#e.rows + 1] = { c1 = b, c2 = stand, c3 = "" }
                bausteine[#bausteine + 1] = b
                texte[#texte + 1] = b .. ": " .. stand
            end
        end
        addAction(e, T(on and "hw_core_e_modul_aus" or "hw_core_e_modul_an"), "core", "modul", { id, on and "aus" or "an" })
        if #bausteine > 0 then
            addAction(e, T("hw_core_e_baustein"), "core", "umschalten", {}, false,
                { { name = "wert", titel = "hw_core_e_baustein", werte = bausteine, texte = texte } })
        end
        addAction(e, T("hw_core_admin_selbsttest", id), "core", "test", { id, "selbst" })
        for _, fall in ipairs(HW.modules[id].tests or {}) do
            addAction(e, T("hw_core_admin_test", id, tostring(fall)), "core", "test", { id, fall })
        end
        e.gruppe = T("hw_core_g_module")
        list[#list + 1] = e
    end

    local a = entry(T("hw_core_admin_abbau_titel"), "")
    a.text = T("hw_core_e_abbau_text")
    addAction(a, T("hw_core_admin_abbau"), "core", "abbau", { "ja" }, true)
    a.gruppe = T("hw_core_admin_abbau_titel")
    list[#list + 1] = a
end

-- C: Eintraege eines Reiters
function U.entries(farmId, tab, isAdmin)
    local list = {}
    local data = U.get(farmId) or {}
    if tab == "admin" then
        adminEntries(list, isAdmin)
        return U.mitGruppen(list)
    end
    if tab == "uebersicht" then overviewEntries(list, data) end
    if tab == "jahr" then planEntries(list, farmId) end
    sectionEntries(list, data, tab, isAdmin)
    if #list == 0 then
        local e = entry(T(U.get(farmId) == nil and "hw_core_laedt" or "hw_core_leer"), "")
        list[1] = e
    end
    return U.mitGruppen(list)
end

-- Themen-Bloecke in der linken Liste: vor jedem neuen Thema steht eine Zwischenueberschrift (kopf = true).
-- Eine einzige Gruppe braucht keine Ueberschrift.
function U.mitGruppen(list)
    local gruppen, letzte = 0, nil
    for _, e in ipairs(list) do
        if e.gruppe ~= letzte then
            gruppen = gruppen + 1
            letzte = e.gruppe
        end
    end
    if gruppen <= 1 then return list end
    local out = {}
    letzte = nil
    for _, e in ipairs(list) do
        if e.gruppe ~= letzte and e.gruppe ~= nil then
            out[#out + 1] = { kopf = true, titel = tostring(e.gruppe), status = "", text = "", rows = {}, actions = {} }
        end
        letzte = e.gruppe
        out[#out + 1] = e
    end
    return out
end

-- Themen je Modul (linke Liste) und je Wahl der Planung
U.GRUPPE = { rl = "hw_core_g_richtlinien", pg = "hw_core_g_programme", amt = "hw_core_g_amt", bank = "hw_core_g_bank",
    btr = "hw_core_g_vertraege", probe = "hw_core_g_test" }
U.GRUPPE_PLAN = { btr = "hw_core_g_vertraege", amt = "hw_core_g_amt", bank = "hw_core_g_bank", pg = "hw_core_g_programme" }

-- ------------------------------------------------------------------ Darstellung des Detailfelds (rein, offline getestet)
-- Listenzeilen des Spiels sind einzeilig. Damit nichts mit "..." abgeschnitten wird (Lauf 0.3.91), bricht der Kern
-- lange Texte selbst in mehrere Zeilen um und setzt Zwischenueberschriften mit einer Leerzeile davor.
U.BREIT, U.SPALTE1, U.SPALTE2 = 112, 50, 40      -- Zeichen je Zeile: ganze Breite, erste und zweite Spalte

function U.wrap(text, n)
    local lines = {}
    for absatz in string.gmatch(tostring(text or "") .. "\n", "(.-)\n") do
        local line = ""
        for wort in string.gmatch(absatz, "%S+") do
            if line == "" then
                line = wort
            elseif #line + 1 + #wort <= n then
                line = line .. " " .. wort
            else
                lines[#lines + 1] = line
                line = wort
            end
        end
        lines[#lines + 1] = line
    end
    while #lines > 1 and lines[#lines] == "" do table.remove(lines) end
    return lines
end

-- Liefert die Anzeigezeilen eines Eintrags: { kind = "text"|"kopf"|"zeile"|"leer", c1, c2, c3 }
function U.displayRows(e)
    local out = {}
    local function leer() if #out > 0 and out[#out].kind ~= "leer" then out[#out + 1] = { kind = "leer", c1 = "", c2 = "", c3 = "" } end end
    if e.text ~= nil and e.text ~= "" then
        for _, line in ipairs(U.wrap(e.text, U.BREIT)) do out[#out + 1] = { kind = "text", c1 = line, c2 = "", c3 = "" } end
        leer()
    end
    for _, r in ipairs(e.rows or {}) do
        local c1, c2, c3 = tostring(r.c1 or ""), tostring(r.c2 or ""), tostring(r.c3 or "")
        if r.head then
            leer()
            out[#out + 1] = { kind = "kopf", c1 = c1, c2 = "", c3 = "" }
        elseif c2 == "" and c3 == "" then
            for _, line in ipairs(U.wrap(c1, U.BREIT)) do out[#out + 1] = { kind = "text", c1 = line, c2 = "", c3 = "" } end
        elseif c2 == "" and r.betrag then
            -- Text links, Betrag rechts: der Text darf fast die ganze Breite nutzen
            local lines = U.wrap(c1, U.BREIT - 20)
            for i, line in ipairs(lines) do out[#out + 1] = { kind = "betrag", c1 = line, c2 = "", c3 = i == 1 and c3 or "" } end
        elseif #c1 <= U.SPALTE1 and #c2 <= U.SPALTE2 then
            out[#out + 1] = { kind = "zeile", c1 = c1, c2 = c2, c3 = c3 }
        else
            -- zu lang fuer die Spalten: Bezeichnung als eigene Zeile, der lange Wert darunter ueber die ganze Breite
            local kopf = U.wrap(c1, U.BREIT - 20)
            for i, line in ipairs(kopf) do out[#out + 1] = { kind = "betrag", c1 = line, c2 = "", c3 = i == 1 and c3 or "" } end
            for _, line in ipairs(U.wrap(c2, U.BREIT - 6)) do out[#out + 1] = { kind = "text", c1 = "      " .. line, c2 = "", c3 = "" } end
        end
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

-- C: als Admin anmelden. Fragt das Passwort ab und schickt es an den Server; das Spiel setzt danach isMasterUser.
-- UNGETESTET im Spiel: Name des Ereignisses (GetAdminEvent) und die Schnittstelle des Eingabefensters sind aus Mods und
-- Vorgaengerversionen abgeleitet. Klappt es nicht, steht eine WARNUNG im Client-Log und der Spieler bekommt einen Hinweis.
function U.adminLogin()
    if g_currentMission ~= nil and g_currentMission.isMasterUser == true then
        InfoDialog.show(T("hw_core_admin_schon"))
        return true
    end
    local function senden(passwort)
        local ok, err = pcall(function()
            if type(GetAdminEvent) ~= "table" then error("GetAdminEvent gibt es nicht") end
            g_client:getServerConnection():sendEvent(GetAdminEvent.new(passwort))
        end)
        if not ok then
            HW.warnOnce("adminlogin", "Admin-Anmeldung nicht moeglich: " .. tostring(err))
            InfoDialog.show(T("hw_core_admin_fehler"))
            return
        end
        HW.log("core", "Admin-Anmeldung abgeschickt")
        InfoDialog.show(T("hw_core_admin_gesendet"))
    end
    local ok, err = pcall(function()
        TextInputDialog.show(function(_, text, bestaetigt)
            if bestaetigt and text ~= nil and text ~= "" then senden(text) end
        end, nil, "", T("hw_core_admin_pw_frage"), "", 64, T("hw_core_admin_pw_ok"))
    end)
    if not ok then
        HW.warnOnce("adminlogin2", "Eingabefenster fuer die Admin-Anmeldung nicht zu oeffnen: " .. tostring(err))
        InfoDialog.show(T("hw_core_admin_fehler"))
    end
    return true
end

-- C: Aktion eines Eintrags ausfuehren. args ersetzt die Argumente (nach einer Auswahl).
function U.runAction(a, args)
    if type(a) ~= "table" or type(a.action) ~= "table" then return false end
    if a.action.modul == "menu" and a.action.name == "admin_login" then return U.adminLogin() end
    return HW.net.sendAction(a.action.modul, a.action.name, args or a.action.args) ~= false
end
