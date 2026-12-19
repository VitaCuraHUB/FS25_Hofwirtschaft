-- FS25_Hofwirtschaft - Laden-Probe (nur Testversionen, nur Client). Gehoert dem Kern.
-- Zweck: Alex will, dass ein finanziertes Fahrzeug NICHT ueber das Hofkonto laeuft (die Bank bezahlt den Haendler).
-- Dafuer muss die Stelle bekannt sein, an der der Laden auf dem Spieler-PC "nicht genug Geld" entscheidet
-- (G0 Punkt 9: der Kauf ohne Geld erreicht den Server gar nicht). Diese Probe liest nur mit:
--   * jede Funktion mit "buy", "bought", "money" oder "afford" im Namen an den Laden-Klassen: Aufruf, Argumente, Ergebnis
--   * jeder Hinweis-Dialog (InfoDialog.show) mit seinem Text und dem Aufrufweg
-- Sie veraendert nichts (Original zuerst, Ergebnis unveraendert) und meldet sich nur in Testversionen 0.x.9y an.
-- Zeilen im Client-Log: "[Hofwirtschaft][laden] ...". Hoechstens 60 Zeilen je Sitzung.

HWShopProbe = { count = 0, MAX = 60, installed = false }

local P = HWShopProbe
local CLASSES = { "ShopController", "ShopConfigScreen", "ShopMenu", "ShopItemsFrame", "BuyVehicleData", "BuyVehicleEvent", "InGameMenuShopFrame" }
local WORDS = { "buy", "bought", "money", "afford", "price" }

local function say(text)
    if P.count >= P.MAX then return end
    P.count = P.count + 1
    HW.log("laden", text)
end

local function short(v)
    local t = type(v)
    if t == "table" then
        local s = "tbl"
        pcall(function()
            if v.xmlFilename ~= nil then s = "item:" .. tostring(v.xmlFilename) end
            if v.storeItem ~= nil and v.storeItem.xmlFilename ~= nil then s = "data:" .. tostring(v.storeItem.xmlFilename) end
            if v.price ~= nil then s = s .. ",price=" .. tostring(v.price) end
            if v.ownerFarmId ~= nil then s = s .. ",farm=" .. tostring(v.ownerFarmId) end
        end)
        return s
    end
    if t == "function" then return "fn" end
    return tostring(v)
end

local function list(args, from, n)
    local parts = {}
    for i = from, math.min(n, from + 5) do parts[#parts + 1] = short(args[i]) end
    return table.concat(parts, "; ")
end

local function wrap(cls, clsName, name)
    local orig = cls[name]
    if rawget(cls, "__hwShopProbe_" .. name) then return end
    rawset(cls, "__hwShopProbe_" .. name, true)
    cls[name] = function(...)
        local res = { n = select("#", ...) }
        local args = { ... }
        local function pack(...) return { n = select("#", ...), ... } end
        local out = pack(orig(...))      -- Anzahl merken: auch nil-Ergebnisse gehen unveraendert zurueck
        pcall(function()
            say(string.format("%s.%s(%s) -> %s", clsName, name, list(args, 1, res.n), list(out, 1, out.n)))
        end)
        local unpackFn = unpack or table.unpack
        return unpackFn(out, 1, out.n)
    end
end

-- Phase 3, nur Client, nur Testversion
function P.install()
    if P.installed or g_dedicatedServer ~= nil or not HW.isTestVersion() then return false end
    P.installed = true
    pcall(function()
        local found = {}
        for _, clsName in ipairs(CLASSES) do
            local cls = nil
            pcall(function() cls = _G[clsName] end)
            if type(cls) == "table" then
                local names = {}
                for key, v in pairs(cls) do
                    if type(key) == "string" and type(v) == "function" then
                        local low = string.lower(key)
                        for _, w in ipairs(WORDS) do
                            if string.find(low, w, 1, true) then
                                names[#names + 1] = key
                                break
                            end
                        end
                    end
                end
                table.sort(names)
                for _, name in ipairs(names) do
                    -- keine Funktionen, die viele Male je Sekunde laufen koennten
                    if not string.find(string.lower(name), "update", 1, true) and not string.find(string.lower(name), "draw", 1, true) then
                        wrap(cls, clsName, name)
                    end
                end
                found[#found + 1] = clsName .. "(" .. table.concat(names, ",") .. ")"
            end
        end
        HW.log("laden", "Laden-Probe liest mit: " .. table.concat(found, " "))
        if type(InfoDialog) == "table" and type(InfoDialog.show) == "function" and not rawget(InfoDialog, "__hwShopProbe_show") then
            rawset(InfoDialog, "__hwShopProbe_show", true)
            local orig = InfoDialog.show
            InfoDialog.show = function(text, ...)
                pcall(function()
                    local weg = ""
                    if debug ~= nil and debug.traceback ~= nil then
                        weg = string.gsub(string.sub(tostring(debug.traceback()), 1, 700), "[\r\n]+", " <- ")
                    end
                    say("InfoDialog: '" .. tostring(text) .. "' Weg: " .. weg)
                end)
                return orig(text, ...)
            end
        end
    end)
    return true
end
