-- "Vor dem Schlafen noch offen": Zuschuss-Frist und Auflage aus den Foerderprogrammen
reloadMod{ pg = true }
reloadMod{ pg = true, afterCore = Stub.pgAfterCore }
Stub.start()
HW.settings.setOn("P8", true)
local function kauf(uid, preis)
    local v = { uniqueId = uid, getFullName = function() return "Maschine " .. uid end, getOwnerFarmId = function() return 1 end }
    g_currentMission.vehicleSystem.vehicles[#g_currentMission.vehicleSystem.vehicles + 1] = v
    T.ok(PG.p8Gekauft(1, v, preis), "vorgemerkt " .. uid)
end
g_currentMission.vehicleSystem = g_currentMission.vehicleSystem or {}
g_currentMission.vehicleSystem.vehicles = g_currentMission.vehicleSystem.vehicles or {}
kauf("klein", 20000)
kauf("gross", 80000)
local function offen() return HW.offen.berechnen(1).rows end
T.eq(#offen(), 0, "die Frist laeuft noch laenger: nichts ueber spaetere Monate")
Stub.skipMonths(PG.cfg("P8", "antragMonate") - 1)
T.eq(#offen(), 1, "letzter Monat: eine Zeile")
T.eq(offen()[1].text[1], "Maschine gross", "die mit dem hoechsten Zuschuss")
T.eq(offen()[1].folge, "hw_pg_offen_zuschuss_folge", "Folge")
PG.hof(1).p8.jahr = HW.yearOf()
T.eq(#offen(), 0, "Zuschuss dieses Jahres verbraucht: nichts mehr offen")

local sch = { props = { monate = 2, titel = "Schlepper" } }
local soll = PG.cfg("P2", "stundenJeMonat") * 2
local alt = HW.intro
HW.intro = function() return false end
local o = PG.offenAuflage(sch, { art = "auflage" }, { stunden = soll - 1 }, HW.month() + 1)
T.ok(o ~= nil and o.bis == HW.month() and o.text.key == "hw_pg_offen_auflage", "Auflage offen")
T.eq(PG.offenAuflage(sch, { art = "auflage" }, { stunden = soll }, HW.month() + 1), nil, "erfuellt")
T.eq(PG.offenAuflage(sch, { art = "test" }, nil, HW.month() + 1), nil, "Test ohne Auflage: kein Abholtermin")
HW.intro = function() return true end
T.eq(PG.offenAuflage(sch, { art = "auflage" }, nil, HW.month() + 1), nil, "Einfuehrung: kostet nichts")
HW.intro = alt
