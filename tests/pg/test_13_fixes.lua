-- Zuschuss-Frist als Termin, Flaeche der Kultur, Rueckfrage vor dem Kauf, gescheiterte Lieferung
-- Diese Datei prueft die ALTEN Konditionen: sie gelten weiter fuer alle Zusagen ohne Regel-Marke.
local neuLaden = reloadMod
local function reloadMod(o) o.alteRegeln = true return neuLaden(o) end
local P3 = 1160
local SHOP = { "mods/FS25_testmod/vehicles/a/klein.xml", "mods/FS25_testmod/vehicles/a/kcut.xml" }
local notices
local function neu()
    reloadMod{ pg = true, afterCore = Stub.pgAfterCore }
    Stub.pg.keinPlatz, Stub.pg.spawnScheitert = nil, nil
    Stub.pgListe({ { id = "D2", kategorie = "drescher", stufen = "DCBA", datei = "vehicles/a/klein.xml", mod = "FS25_testmod", marke = "NH",
        name = "Clayson", preis = 30000, selbstfahrer = true,
        partner = { { mod = "FS25_testmod", datei = "vehicles/a/kcut.xml", name = "Klein-Schneidwerk", preis = 10000, fuer = "getreide" } } } })
    Stub.pgShop(SHOP)
    Stub.pgFruechte({ "WHEAT", "BARLEY" })
    Stub.start()
    PG.rnd = function(n) return 1 end
    notices = {}
    local orig = HW.notify
    HW.notify = function(farmId, stufe, key, ...) notices[#notices + 1] = stufe .. ":" .. key; return orig(farmId, stufe, key, ...) end
end
local function bis(monat) local n = 0; repeat Stub.nextMonth(); n = n + 1 until HW.monthOfYear() == monat or n > 24 end
local function hat(s) return string.find(table.concat(notices, ",") .. ",", s .. ",", 1, true) ~= nil end
local function stunde() HW.modules.pg.onHour({}) end
local function angebot()
    PG.s.p3.cur, PG.s.p3.jahr, PG.s.p3.gemeldet = "WHEAT", HW.yearOf(), HW.yearOf()
    HW.plan.set(1, "p3_maschine", "mit")
    return Stub.pgAngebot(P3, 3)
end


local function zahl(key)
    local n = 0
    for _, x in ipairs(notices) do if x == "hinweis:" .. key then n = n + 1 end end
    return n
end
local function zeile(rows, key)
    for _, r in ipairs(rows) do
        if r[1] == key then return r end
    end
    return nil
end

-- Zuschuss: Termin statt Restmonate, im letzten Monat klar gesagt
neu(); bis(8)
g_currentMission.vehicleSystem.vehicles = {}
local auto = { uniqueId = "zz", configFileName = "a.xml", ownerFarmId = 1, getFullName = function() return "Lizard" end,
    getOwnerFarmId = function() return 1 end }
table.insert(g_currentMission.vehicleSystem.vehicles, auto)
HW.vehicles.fireBought(1, auto, 100000)
local function info() for _, r in ipairs(PG.menueZuschuss(1)) do if r.aktion ~= nil then return r[3] end end end
T.eq(info().key, "hw_pg_menu_p8_antrag_info", "Kaufmonat: mit Termin")
T.eq(info()[2].monat, HW.month() + 2, "Ende des uebernaechsten Monats")
T.ok(string.find(HW.menu.cell(info()), "Antrag bis Ende 10", 1, true) ~= nil, HW.menu.cell(info()))
Stub.nextMonth(); Stub.nextMonth()
T.eq(info().key, "hw_pg_menu_p8_antrag_letzter", "letzter Monat")
T.ok(string.find(HW.menu.cell(info()), "nur noch diesen Monat", 1, true) ~= nil, HW.menu.cell(info()))
T.ok(string.find(HW.menu.cell(info()), "0 Monate", 1, true) == nil, "nie 0 Monate")

-- Flaeche der Kultur: wie die Dezember-Pruefung
neu(); bis(1); bis(8)
local start = HW.month()
Stub.pgFlaechen(1, { { ha = 1, history = { [start - 1] = { name = "WHEAT" } } },
    { ha = 4, history = { [start - 8] = { name = "WHEAT" } } } })          -- voriges Jahr: zaehlt nicht
T.eq(PG.kulturFlaeche(1, "WHEAT"), 1, "nur die Monate dieses Jahres")
local offer = angebot()
local r = zeile(PG.menueKultur(1), "hw_pg_menu_kultur_flaeche")
T.ok(r ~= nil and r.farbe == "warnung", "Menue: Flaeche mit Warnung")
T.ok(string.find(HW.menu.cell(r[2]), "1,0 von 2,5 ha", 1, true) ~= nil, HW.menu.cell(r[2]))
local args
local orig = HW.notify
HW.notify = function(farmId, stufe, key, ...) if key == "hw_pg_msg_kultur_flaeche" then args = { ... } end return orig(farmId, stufe, key, ...) end
local sch = Stub.pgAnnehmen(offer, 1)
T.eq(args[2], "2,5", "noetig"); T.eq(args[3], "1,0", "hat")

-- Rueckfrage vor dem Kauf (Server)
local kultur = FS25_RedTape.RTSchemes[P3]
local t = kultur.action.description(kultur, sch)
T.ok(string.find(t, "Wartet bis Dezember", 1, true) ~= nil and string.find(t, "geschenkt", 1, true) ~= nil, "vor Dezember: " .. t)
-- Spieler-PC: nur der mitgeschickte Zustand
local server = HW.isServer
HW.isServer = function() return false end
PG.client = { [1] = { masch = 0 } }
t = kultur.action.description(kultur, sch)
T.ok(string.find(t, "noch nicht geliefert", 1, true) == nil and string.find(t, "Wartet bis Dezember", 1, true) ~= nil,
    "Spieler-PC behauptet nicht, es werde nichts gebucht (sein Stand kann alt sein): " .. t)
PG.client = { [1] = { masch = 1, erf = 0 } }
t = kultur.action.description(kultur, sch)
T.ok(string.find(t, "nicht erfüllt", 1, true) ~= nil, "verfehlt: " .. t)
PG.client = nil
t = kultur.action.description(kultur, sch)
T.ok(string.find(t, "Wartet bis Dezember", 1, true) ~= nil, "Zustand unbekannt: Warnung: " .. t)
HW.isServer = server
local zustand = HW.codec.decode(HW.modules.pg.encodeState(1))
T.eq(zustand.masch, 1, "Zustand: Maschine ist da"); T.eq(zustand.erf, nil, "noch nicht gezaehlt")

-- Laden scheitert erst spaeter: Meldung wie bei vollem Shop, im November hoechstens ein Versuch am Tag
neu(); bis(1); bis(8)
sch = Stub.pgAnnehmen(angebot(), 1)
for _, v in ipairs(sch.vehicles) do v:delete() end
sch.vehicles, sch.failedToLoadVehicles = {}, true
Stub.pg.spawnScheitert = true
stunde()
T.eq(zahl("hw_pg_msg_kultur_kein_platz"), 1, "nicht geliefert gemeldet")
stunde()
T.eq(zahl("hw_pg_msg_kultur_kein_platz"), 1, "nur einmal")
bis(11)
local versuche, gemeldet = 0, zahl("hw_pg_msg_kultur_kein_platz")
local spawn = FS25_RedTape.RTScheme.spawnVehicles
sch.spawnVehicles = function(self) versuche = versuche + 1; return spawn(self) end
stunde(); stunde(); stunde()
T.eq(versuche, 0, "November: am selben Tag kein zweiter Versuch")
T.eq(zahl("hw_pg_msg_kultur_kein_platz"), gemeldet, "nicht jede Stunde neu gemeldet")
g_currentMission.environment.currentMonotonicDay = (PG.spieltag() or 0) + 100
stunde(); stunde()
T.eq(versuche, 1, "am naechsten Tag genau ein Versuch")
