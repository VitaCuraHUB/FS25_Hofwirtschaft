-- FS25_Hofwirtschaft - Fahrzeug-Dienst (Bauplan 2.2, AP6). Gehoert dem Kern.
-- GERUEST: Die Anmeldung der Zuhoerer und die Leihlisten-Pruefung stehen. Die Andockstelle fuer
-- "Kauf abgeschlossen" und "Verkauf" ist G0-ABHAENGIG (Punkt 9) und fehlt noch: HW.vehicles.fireBought /
-- fireSold werden erst nach dem G0-Lauf an die richtige Spiel-Funktion gehaengt.
-- Module haengen sich NICHT selbst an BuyVehicleEvent.run.

HW.vehicles = { bought = {}, sold = {}, hooked = false }

local V = HW.vehicles

-- S: fn(farmId, vehicle, preis)
function V.onBought(fn)
    if type(fn) ~= "function" then return false end
    V.bought[#V.bought + 1] = fn
    return true
end

-- S: fn(farmId, vehicle, erloes)
function V.onSold(fn)
    if type(fn) ~= "function" then return false end
    V.sold[#V.sold + 1] = fn
    return true
end

local function fire(list, what, farmId, vehicle, betrag)
    if not HW.isServer() or HW.state() ~= "normal" then return 0 end
    local n = 0
    for i, fn in ipairs(list) do
        local ok, err = pcall(fn, farmId, vehicle, betrag)
        if ok then
            n = n + 1
        else
            HW.warnOnce("veh:" .. what .. ":" .. i, "Zuhoerer fuer " .. what .. " wirft: " .. tostring(err))
        end
    end
    return n
end

-- vom Kern-Haken gerufen, sobald die Andockstelle feststeht (G0 Punkt 9)
function V.fireBought(farmId, vehicle, preis) return fire(V.bought, "Kauf", farmId, vehicle, preis) end
function V.fireSold(farmId, vehicle, erloes) return fire(V.sold, "Verkauf", farmId, vehicle, erloes) end

-- S, vor der Annahme eines Leihprogramms: alle Pfade muessen im Shop bekannt sein.
-- Liefert ok, fehlendeListe. UNGETESTET im Spiel (Pfadbildung fuer Mod-Fahrzeuge).
function V.checkLoanList(pfade)
    local fehlend = {}
    if type(pfade) ~= "table" or #pfade == 0 then return false, fehlend end
    for _, pfad in ipairs(pfade) do
        local item = nil
        pcall(function() item = g_storeManager:getItemByXMLFilename(pfad) end)
        if item == nil then fehlend[#fehlend + 1] = pfad end
    end
    return #fehlend == 0, fehlend
end

-- Platz fuer den Haken nach G0 (Punkt 9). Bis dahin: nichts tun, einmal melden.
function V.install()
    if V.hooked then return true end
    if not V.noted then
        V.noted = true
        HW.log("core", "Hinweis: HW.vehicles hat noch keine Andockstelle fuer Kauf/Verkauf (G0 Punkt 9) - onBought/onSold feuern noch nicht")
    end
    return false
end
