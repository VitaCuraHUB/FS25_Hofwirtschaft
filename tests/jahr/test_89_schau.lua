-- JPSchau: die ausgesuchte Maschine steht bei der Person. Laden, Stufen, Austragen, Abbauen (Spielteile nachgestellt).
reloadMod{}
local JP, C = HW.jahr, HW.jahr.schau
T.ok(C ~= nil and C.abgleich ~= nil, "JPSchau geladen")

local geladen, geloescht, aus, sicht = {}, 0, 0, {}
local alt = { store = g_storeManager, vld = VehicleLoadingData, st = VehicleLoadingState, pr = VehiclePropertyState, sv = setVisibility, sp = g_localPlayer, vs = g_currentMission.vehicleSystem }
g_storeManager = { getItemByXMLFilename = function(_, f) return f ~= "fehlt.xml" and { xmlFilename = f } or nil end }
VehicleLoadingState, VehiclePropertyState = { OK = 1 }, { SHOP_CONFIG = 3 }
setVisibility = function(n, an) sicht[n] = an end
g_currentMission.vehicleSystem = { removeVehicle = function() aus = aus + 1 end, removeEnterableVehicle = function() aus = aus + 1 end, removeInteractiveVehicle = function() aus = aus + 1 end }
local function fahrzeug()
    local v = { schmutz = 0, lack = 0, licht = 0, spec_wheels = { wheels = { { driveNode = 1 }, { driveNode = 2 }, { driveNode = 3 }, { driveNode = 4 } } } }
    function v:getDirtAmount() return self.schmutz end
    function v:addDirtAmount(n) self.schmutz = self.schmutz + n end
    function v:getWearTotalAmount() return self.lack end
    function v:addWearAmount(n) self.lack = self.lack + n end
    function v:setLightsTypesMask(n) self.licht = n end
    function v:startMotor() self.motor = true end
    function v:stopMotor() self.motor = false end
    function v:delete() geloescht = geloescht + 1 end
    return v
end
local warten = {}
VehicleLoadingData = { new = function()
    local d = {}
    return setmetatable(d, { __index = function(_, k)
        if k == "load" then return function(_, fn) warten[#warten + 1] = fn end end
        return function(_, ...) d["_" .. k] = { ... } end
    end })
end }
local ort = { 0, 0, 0 }
g_localPlayer = { getPosition = function() return ort[1], ort[2], ort[3] end }

local function soll(n, datei) return { a = { key = "a", datei = datei or "t7.xml", x = 10, z = 0, ry = 90, stufe = n } } end
C.abgleich(soll(0))
T.ok(#warten == 1 and C.da.a.zustand == "laedt", "laedt")
C.abgleich(soll(0))
T.ok(#warten == 1, "nicht doppelt")
local v = fahrzeug()
warten[1](nil, { v }, 1)
T.ok(C.da.a.zustand == "da" and aus == 3, "da und sofort ausgetragen")
T.ok(v.schmutz == 1 and v.lack == 1 and sicht[1] == false and sicht[2] == false and sicht[3] == true, "Stufe 0: verschlammt, vorn ohne Raeder")
C.abgleich(soll(4))
T.ok(math.abs(v.schmutz - 0.2) < 1e-6 and sicht[1] == true and v.licht == 1, "Stufe 4: Raeder dran, Licht")
C.abgleich(soll(5))
T.ok(math.abs(v.schmutz) < 1e-6 and math.abs(v.lack) < 1e-6, "Stufe 5: wie neu")
T.ok(C.anlasser("a", false) == true and v.motor == true, "Anlasser orgelt")
T.ok(C.anlasser("b", true) == false, "ohne Maschine kein Anlasser")
local altListe, altAnzeige = C.sollListe, { g_client, g_dedicatedServer }
C.sollListe = function() return soll(5) end
g_client, g_dedicatedServer = g_client or {}, nil
C.update(C.START_MS + 10)
T.ok(v.motor == false, "erster Versuch: geht wieder aus")
C.anlasser("a", true)
v.setMotorState = function(s) s.motor = true end
C.update(C.START_MS + 10)
T.ok(v.motor == true, "zweiter Versuch: laeuft")
C.update(C.LAUF_MS - 2500)
T.ok(v.motor == true, "laeuft eine Weile")
C.update(2600)
T.ok(v.motor == false, "dann macht Henning ihn aus")
C.sollListe, g_client, g_dedicatedServer = altListe, altAnzeige[1], altAnzeige[2]

-- weg gehen baut ab, zurueck laedt neu; spaetes Fertigwerden wird geloescht
ort[1] = 1000
C.abgleich(soll(5))
T.ok(geloescht == 1 and C.da.a == nil, "weit weg: abgebaut")
ort[1] = 0
C.abgleich(soll(5))
C.abgleich({})
warten[2](nil, { fahrzeug() }, 1)
T.ok(geloescht == 2 and C.da.a == nil, "zu spaet fertig: gleich wieder weg")
-- andere Maschine ausgesucht
C.abgleich(soll(1)) warten[3](nil, { fahrzeug() }, 1)
C.abgleich(soll(1, "fh16.xml"))
T.ok(geloescht == 3 and #warten == 4, "andere Maschine: getauscht")
warten[4](nil, {}, 2)
T.ok(C.da.a.zustand == "fehlt", "Laden misslungen: bleibt leer, kein Dauerversuch")
C.abgleich(soll(1, "fh16.xml"))
T.ok(#warten == 4, "kein Dauerversuch")
C.abgleich(soll(1, "fehlt.xml"))
T.ok(C.da.a.zustand == "fehlt", "unbekannter Artikel")
C.abbau()
T.ok(next(C.da) == nil, "abgebaut")
g_storeManager, VehicleLoadingData, VehicleLoadingState, VehiclePropertyState = alt.store, alt.vld, alt.st, alt.pr
setVisibility, g_localPlayer, g_currentMission.vehicleSystem = alt.sv, alt.sp, alt.vs
