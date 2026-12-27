-- FS25_Hofwirtschaft - "Vor dem Schlafen noch offen" (Anzeige). Gehoert dem Kern. Nur Anzeige: keine Regel, kein Wert,
-- keine Strafe, nichts im Spielstand.
--
-- Schnittstelle zwischen den Mods (nur auf dem Spieler-PC, Texte in der Sprache des Spielers):
--   g_currentMission.hofOffen[id] = function(farmId) return { { text = "...", folge = "...", ort = "..." }, ... } end
-- Jede Mod laeuft ohne die anderen. Gezeigt wird nur, was in diesem Monat offen ist oder mit dem Monatswechsel verfaellt.
-- Zweite Schnittstelle gleicher Bauart fuer das, was man tun kann, was aber nicht verfaellt oder wehtut (nur auf der
-- Seite "Was steht an?", nie in der Rueckfrage beim Schlafen):
--   g_currentMission.hofTun[id] = function(farmId) return { { text = "...", stand = "...", ort = "..." }, ... } end
--
-- Eigene Zeilen: Lieferanten von HW.due tragen an einer Frist ohne Buchung das Feld
--   offen = { bis = <letzter Monat, in dem man noch handeln kann>, text = Zelle, folge = Zelle, ort = Textschluessel,
--             art = "zuschuss", betrag = n }   -- "zuschuss": nur die Zeile mit dem hoechsten Betrag
-- Der Server rechnet sie und schickt sie mit dem Zustand "hof" je Hof. UNGETESTET im Spiel.

HW.offen = { client = {}, timer = 0 }

local O = HW.offen
local unpack = unpack or table.unpack

O.TAKT_MS = 30000       -- so oft rechnet der Server nach (gesendet wird nur, was sich geaendert hat)
O.MAX_FENSTER = 5       -- Zeilen in der Rueckfrage beim Schlafen
O.MAX_SEITE = 6         -- Zeilen unter "Was steht an?"
O.MAX_TUN = 6           -- Zeilen unter "Ausserdem koennt ihr"

local function T(key, ...) return HW.menu.text(key, ...) end

-- ------------------------------------------------------------------ Server

-- S: { monat, ab, zu, rows = { { text, folge, ort } } } - ab/zu = Buchungen beim naechsten Monatswechsel
function O.berechnen(farmId)
    local jetzt = HW.month()
    local data = { monat = jetzt, ab = 0, zu = 0, rows = {} }
    local beste = nil
    for _, d in ipairs(HW.due.collect(farmId)) do
        local b = d.betrag or 0
        if (d.monat or jetzt + 1) <= jetzt + 1 then
            if b < 0 then data.ab = data.ab - b else data.zu = data.zu + b end
        end
        local o = d.offen
        if type(o) == "table" and o.text ~= nil and (o.bis or jetzt) <= jetzt then
            local zeile = { text = o.text, folge = o.folge, ort = o.ort }
            if o.art == "zuschuss" then
                if beste == nil then
                    data.rows[#data.rows + 1] = zeile
                    beste = { pos = #data.rows, betrag = o.betrag or 0 }
                elseif (o.betrag or 0) > beste.betrag then
                    data.rows[beste.pos], beste.betrag = zeile, o.betrag
                end
            else
                data.rows[#data.rows + 1] = zeile
            end
        end
    end
    return data
end

-- S: fuer den Zustand "hof". Ein Fehler hier darf Planung und Meldungen nicht mitreissen.
function O.stand(farmId)
    local ok, data = pcall(O.berechnen, farmId)
    if ok then return data end
    HW.warnOnce("offen:stand", "Offen-Liste: " .. tostring(data))
    return nil
end

-- S: Stand eines Hofs senden, falls er sich geaendert hat
function O.senden(farmId)
    if HW.net == nil or not HW.isServer() or HW.state() ~= "normal" then return false end
    if not HW.vehicles.isRealFarm(farmId) then return false end
    local ok, res = pcall(HW.net.setState, "hof", farmId)
    if not ok then HW.warnOnce("offen:senden", "Offen-Liste: " .. tostring(res)) end
    return ok and res
end

-- S: beim naechsten Frame neu rechnen (Beitritt, Aktion, Monatswechsel)
function O.bald()
    O.timer = O.TAKT_MS
end

-- S: je Frame
function O.update(dt)
    if not HW.isServer() then return end
    O.timer = O.timer + (tonumber(dt) or 0)
    local monat = HW.month()
    if O.timer < O.TAKT_MS and monat == O.monat then return end
    O.timer, O.monat = 0, monat
    for _, farmId in ipairs(HW.net.connectedFarms()) do O.senden(farmId) end
end

-- ------------------------------------------------------------------ Spieler-PC: eigene Zeilen

local function konto(farmId)
    local money = nil
    pcall(function() money = g_farmManager:getFarmById(farmId).money end)
    return money
end

-- liegt ein Stand dieses Monats vor? (vorher wird nicht behauptet, es sei nichts offen)
function O.bereit(farmId)
    if HW.state() ~= "normal" or not HW.vehicles.isRealFarm(farmId) then return false end
    if HW.isServer() then return true end
    local data = O.client[farmId]
    return data ~= nil and data.monat == HW.month()
end

-- Lieferant der Hofwirtschaft
function O.zeilen(farmId)
    local out = {}
    if HW.state() ~= "normal" or not HW.vehicles.isRealFarm(farmId) then return out end
    local data
    if HW.isServer() then data = O.berechnen(farmId) else data = O.client[farmId] end
    if data == nil or data.monat ~= HW.month() then return out end
    local money = konto(farmId)
    if money ~= nil then
        local fehlt = (data.ab or 0) - (data.zu or 0) - money
        if fehlt > 0 and (data.ab or 0) > 0 then
            out[#out + 1] = { text = T("hw_core_offen_konto", HW.menu.geld(fehlt)), folge = T("hw_core_offen_konto_folge"),
                ort = T("hw_core_offen_ort_uebersicht"), konto = true }
        end
    end
    for _, r in ipairs(data.rows or {}) do
        out[#out + 1] = { text = HW.menu.cell(r.text), folge = HW.menu.cell(r.folge), ort = HW.menu.cell(r.ort) }
    end
    return out
end

-- ------------------------------------------------------------------ Spieler-PC: alle Lieferanten

-- die Zeilen aller Mods: erst die eigenen, dann die anderen nach Name. Ein Fehler trifft nur seinen Lieferanten.
local function einsammeln(liste, farmId, zeile, name)
    local out = {}
    if type(liste) ~= "table" or farmId == nil or farmId == 0 then return out end
    local ids = {}
    for id in pairs(liste) do
        if id ~= "hofwirtschaft" then ids[#ids + 1] = tostring(id) end
    end
    table.sort(ids)
    if liste.hofwirtschaft ~= nil then table.insert(ids, 1, "hofwirtschaft") end
    for _, id in ipairs(ids) do
        local ok, rows = pcall(function()
            local list = {}
            for _, r in ipairs(liste[id](farmId) or {}) do
                if type(r) == "table" and r.text ~= nil and tostring(r.text) ~= "" then list[#list + 1] = zeile(r) end
            end
            return list
        end)
        if ok then
            for _, r in ipairs(rows) do out[#out + 1] = r end
        else
            HW.warnOnce(name .. ":" .. id, name .. "-Liste von " .. id .. " wirft: " .. tostring(rows))
        end
    end
    return out
end

function O.sammeln(farmId)
    return einsammeln(g_currentMission ~= nil and g_currentMission.hofOffen or nil, farmId, function(r)
        return { text = tostring(r.text), folge = tostring(r.folge or ""), ort = tostring(r.ort or ""), konto = r.konto == true }
    end, "Offen")
end

-- was man ausserdem tun kann (hofTun), in der Reihenfolge der Lieferanten
function O.sammelnTun(farmId)
    return einsammeln(g_currentMission ~= nil and g_currentMission.hofTun or nil, farmId, function(r)
        return { text = tostring(r.text), stand = tostring(r.stand or ""), ort = tostring(r.ort or "") }
    end, "Tun")
end

-- liefert ueberhaupt eine Mod solche Zeilen?
function O.hatTun()
    local liste = g_currentMission ~= nil and g_currentMission.hofTun or nil
    return type(liste) == "table" and next(liste) ~= nil
end

-- ------------------------------------------------------------------ Schlafen

-- fuehrt das Schlafen in einen neuen Monat? (letzter Tag des Monats). Nach Mitternacht bis zur ueblichen Weckzeit bleibt
-- es derselbe Tag.
O.WECKZEIT = 8
function O.neuerMonat()
    local env = g_currentMission.environment
    if (tonumber(env.currentHour) or 24) < O.WECKZEIT then return false end
    local tage = math.max(1, tonumber(env.daysPerPeriod) or 1)
    return (tonumber(env.currentDayInPeriod) or tage) >= tage
end

-- mit Wirt: genau der Block "Muss sein" aller Anbieter; ohne Wirt wie bisher
local function offenBeimSchlafen()
    if not O.neuerMonat() then return nil end
    local list
    if HW.heute.wirt() then list = HW.heute.muss(HW.net.ownFarmId()) else list = O.sammeln(HW.net.ownFarmId()) end
    if #list == 0 then return nil end
    return list
end

function O.fensterText(list)
    local zeilen = {}
    for i = 1, math.min(#list, O.MAX_FENSTER) do
        local r = list[i]
        zeilen[#zeilen + 1] = "- " .. r.text .. (r.folge ~= "" and (": " .. r.folge) or "")
    end
    if #list > O.MAX_FENSTER then zeilen[#zeilen + 1] = T("hw_core_offen_mehr", #list - O.MAX_FENSTER) end
    return table.concat(zeilen, "\n") .. "\n\n" .. T("hw_core_offen_frage")
end

-- erst im naechsten Frame: ein Fenster, das aus dem Rueckruf eines anderen geoeffnet wird, geht sonst wieder zu
local function spaeter(fn)
    local V = HW.vehicles
    if V ~= nil and type(V.later) == "table" then V.later[#V.later + 1] = fn else fn() end
end

-- Haken an SleepManager.showDialog. Bei jedem Fehler laeuft das Original: Schlafen wird nie blockiert.
function O.showDialog(orig, manager, ...)
    local args = { n = select("#", ...), ... }
    local ok, text = pcall(function()
        local list = offenBeimSchlafen()
        return list ~= nil and O.fensterText(list) or nil
    end)
    if not ok then HW.warnOnce("offen:schlafen", "Rueckfrage beim Schlafen: " .. tostring(text)) end
    if ok and text ~= nil then
        local shown, err = pcall(YesNoDialog.show, function(yes)
            if yes then
                spaeter(function() orig(manager, unpack(args, 1, args.n)) end)
            end
        end, nil, text, T("hw_core_offen_titel"))
        if shown then return end
        HW.warnOnce("offen:fenster", "Rueckfrage beim Schlafen: " .. tostring(err))
    end
    return orig(manager, ...)
end

-- ein Mitspieler will schlafen: am Ablauf aendert sich nichts, nur eine Meldung am eigenen PC
function O.onSleepRequest(orig, manager, ...)
    local result = orig(manager, ...)
    pcall(function()
        local list = offenBeimSchlafen()
        if list ~= nil then
            local key = HW.heute.wirt() and "hw_core_offen_meldung_wirt" or "hw_core_offen_meldung"
            g_currentMission:addIngameNotification(FSBaseMission.INGAME_NOTIFICATION_INFO, T(key, #list))
        end
    end)
    return result
end

-- C: Lieferant anmelden und Haken setzen (nie auf dem Dedicated Server)
function O.install()
    if g_dedicatedServer ~= nil or g_currentMission == nil then return false end
    g_currentMission.hofOffen = g_currentMission.hofOffen or {}
    g_currentMission.hofOffen.hofwirtschaft = O.zeilen
    if type(SleepManager) ~= "table" then
        HW.log("core", "Schlaf-Rueckfrage nicht moeglich: SleepManager fehlt")
        return false
    end
    HW.hooks.wrap(SleepManager, "showDialog", "core", O.showDialog, { label = "SleepManager.showDialog" })
    HW.hooks.wrap(SleepManager, "onSleepRequest", "core", O.onSleepRequest, { label = "SleepManager.onSleepRequest" })
    return true
end
