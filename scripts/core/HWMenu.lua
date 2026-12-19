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
                actions[i] = { name = a.name, titel = a.titel, admin = a.admin == true, confirm = a.confirm == true }
            end
            result[#result + 1] = { key = key, modul = def.modul, reiter = def.reiter, titel = def.titel,
                rows = type(rows) == "table" and rows or {}, actions = actions }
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
            for i, a in ipairs(v) do args[i] = type(a) == "table" and U.cell(a) or a end
            return T(v.key, unpackFn(args))
        end
    end
    return tostring(v)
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

local function sectionRows(rows, data, tab, isAdmin)
    for _, sec in ipairs(data.sections or {}) do
        if sec.reiter == tab then
            rows[#rows + 1] = { c1 = T(sec.titel), c2 = "", c3 = "", head = true }
            for _, r in ipairs(sec.rows or {}) do
                local row = { c1 = U.cell(r[1]), c2 = U.cell(r[2]), c3 = U.cell(r[3]) }
                if type(r.aktion) == "string" then
                    row.action = { modul = sec.modul, name = r.aktion, args = r.args or {}, confirm = r.confirm == true }
                end
                rows[#rows + 1] = row
            end
            for _, a in ipairs(sec.actions or {}) do
                if isAdmin or not a.admin then
                    rows[#rows + 1] = { c1 = "> " .. T(a.titel), c2 = "", c3 = "",
                        action = { modul = sec.modul, name = a.name, args = {}, confirm = a.confirm } }
                end
            end
        end
    end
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
        rows[#rows + 1] = { c1 = U.monthText(d.monat or 0), c2 = U.cell(d.text), c3 = U.cell({ geld = d.betrag or 0 }) }
    end
    local shown = 0
    for i = #HW.net.notices, 1, -1 do
        local n = HW.net.notices[i]
        if n.stufe ~= "konsole" then
            if shown == 0 then rows[#rows + 1] = { c1 = T("hw_core_meldungen"), c2 = "", c3 = "", head = true } end
            rows[#rows + 1] = { c1 = n.text, c2 = "", c3 = "" }
            shown = shown + 1
            if shown >= 5 then break end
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

-- C: Aktion einer Zeile ausfuehren (nach einer etwaigen Rueckfrage). Liefert true, wenn etwas gesendet wurde.
function U.run(row)
    if type(row) ~= "table" or type(row.action) ~= "table" then return false end
    local a = row.action
    return HW.net.sendAction(a.modul, a.name, a.args) ~= false
end
