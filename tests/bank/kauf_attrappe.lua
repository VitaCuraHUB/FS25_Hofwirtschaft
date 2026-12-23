-- Helfer fuer die Tests von bank-vertrag: finanzierter Kauf ueber Weg B.
-- Fuehrt eine Aktion aus und loest nach "fz_antrag" den Kauf aus (Bank.kaufe aus stubs.lua); mit Stub.deliverFails
-- kommt der Kauf nicht zustande (voller Haendlerplatz).
function AktionMitKauf(farmId, name, args, conn)
    Bank.kaufBereit()
    local ok = HW.net.runAction("bank", name, args or {}, farmId, false, conn)
    if ok and name == "fz_antrag" then
        local p = HW.vehicles.vorschuss.liste[farmId]
        if p ~= nil and Stub.deliverFails then
            HW.vehicles.vorschussAbbrechen(p, "kein Platz")
            return false
        end
        local v = Bank.kaufe(farmId)
        if v ~= nil then
            local weg = v.delete
            function v:delete() self.deleted = true weg(self) end
        end
        local haendler = g_currentMission.vehicleSaleSystem
        if p ~= nil and p.saleId ~= nil and haendler ~= nil then      -- das Spiel nimmt das Gebrauchtangebot aus der Liste
            for i, a in ipairs(haendler.items) do
                if a.id == p.saleId then table.remove(haendler.items, i) break end
            end
        end
        if v ~= nil then
            v.propertyState = VehiclePropertyState.OWNED
            v.objectId = 500 + #g_currentMission.vehicleSystem.vehicles
        end
    end
    return ok
end
