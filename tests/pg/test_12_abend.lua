-- Kultur-Maschine sofort bei laufender Ernte, nie doppelt, kein Platz; Meldung nach der Anmeldung; 2,5 ha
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

-- Anmeldung mitten in der Ernte: sofort, genau einmal
neu(); bis(1); bis(8)
local sch = Stub.pgAnnehmen(angebot(), 1)
T.eq(#sch.vehicles, 2, "Ernte laeuft: Maschine steht sofort da")
T.ok(hat("hinweis:hw_pg_msg_kultur_maschine"), "mit Meldung")
stunde(); Stub.nextMonth()
T.eq(#sch.vehicles, 2, "nicht doppelt nach Stunde und Monatswechsel")
PG.s.run[sch.id] = nil; stunde()
T.eq(#sch.vehicles, 2, "auch ohne Merker nicht doppelt")

-- kein Platz: nichts verloren, naechster Monatswechsel
neu(); bis(1); bis(8)
Stub.pg.keinPlatz = true
sch = Stub.pgAnnehmen(angebot(), 1)
T.eq(#sch.vehicles, 0, "kein Platz: nichts gestellt"); T.ok(hat("hinweis:hw_pg_msg_kultur_kein_platz"), "mit Meldung")
Stub.pg.keinPlatz = nil
stunde()
T.eq(#sch.vehicles, 0, "im selben Monat kein neuer Versuch")
Stub.nextMonth()
T.eq(#sch.vehicles, 2, "beim Monatswechsel gestellt"); T.eq(#Stub.pgAktive(1), 1, "Programm laeuft")

-- Laden scheitert: kein Abbruch
neu(); bis(1); bis(8)
Stub.pg.spawnScheitert = true
sch = Stub.pgAnnehmen(angebot(), 1)
T.ok(not sch.failedToLoadVehicles, "Merker zurueckgesetzt")
sch.failedToLoadVehicles = true
sch:evaluate()
T.eq(#Stub.pgAktive(1), 1, "Programm bleibt")
Stub.pg.spawnScheitert = nil
Stub.nextMonth()
T.eq(#sch.vehicles, 2, "spaeter gestellt")

-- Altstand: angenommen, noch nicht gestellt, Ernte laeuft -> zur naechsten Stunde
neu(); bis(1)
sch = Stub.pgAnnehmen(angebot(), 1)
bis(6)
T.eq(#sch.vehicles, 0, "vor der Ernte nichts")
local monat = HW.monthOfYear
HW.monthOfYear = function(m) if m == nil then return 8 end return monat(m) end
HW.modules.pg.onHour({})
HW.monthOfYear = monat
T.eq(#sch.vehicles, 2, "zur naechsten Stunde nachgeholt")

-- Meldung nach der Anmeldung
neu(); bis(1)
local alt = "Holen Sie alle Fahrzeuge im Shop ab."
g_i18n.texts._global.rt_info_scheme_selected = alt
local function klick(offer, farmId)
    local ev = HW.access.env(HW.access.RT, "RTSchemeSelectedEvent")
    ev.new(offer, farmId or 1)
    InfoDialog.show(g_i18n:getText("rt_info_scheme_selected"))
    return Stub.info
end
g_currentMission.getFarmId = function() return 1 end
local offer = angebot()
local text = klick(offer)
T.ok(string.find(text, "im " .. PG.ernteName("WHEAT") .. " von selbst", 1, true) ~= nil, "spaeter: Monat genannt: " .. text)
T.ok(string.find(offer:getDescription(), "von selbst an den Shop", 1, true) ~= nil, "Seite zum Programm nennt wann und wo")
HW.plan.set(1, "p3_maschine", "ohne")
text = klick(offer)
T.ok(string.find(text, "mindestens 2,5 Hektar", 1, true) ~= nil, "ohne Maschine, 2,5 ha: " .. text)
bis(8)
text = klick(angebot())
T.ok(string.find(text, "sofort an den Shop", 1, true) ~= nil, "Ernte laeuft: " .. text)
local test = { schemeIndex = PG.byProg.p1_schlepper.id, props = { titel = "Trecker X" } }
T.eq(klick(test), "Ihr habt euch angemeldet. Trecker X steht am Shop.", "Leihmaschine")
for _, prog in ipairs({ "p4_bluehstreifen", "p9_tierwohl", "p11_diesel" }) do
    text = klick({ schemeIndex = PG.byProg[prog].id, props = {} })
    T.ok(string.find(text, "nichts abholen", 1, true) ~= nil, prog .. ": " .. text)
end
T.eq(klick({ schemeIndex = 5, props = {} }), alt, "RedTapes Programme: alte Meldung")
T.eq(klick(test, 2), alt, "fremder Hof: alte Meldung")
InfoDialog.show("Etwas anderes")
T.eq(Stub.info, "Etwas anderes", "andere Fenster bleiben")
local echt = PG.anmeldeText
PG.anmeldeText = function() error("kaputt") end
T.eq(klick(test), alt, "Haken wirft: alte Meldung, kein Absturz")
PG.anmeldeText = echt

-- 2,5 ha
T.eq(HW.settings.get("P3", "minHa"), 2.5, "Vorgabe 2,5")
T.eq(PGR.zahl(2.5), "2,5", "Komma"); T.eq(PGR.zahl(3), "3", "ganze Zahl")
local _, ok = PGR.p3Praemie(2.5, false, 1000, 2.5, 30, 60, 1)
T.ok(ok, "2,5 ha reichen")

-- alte Einstellungsdatei mit unveraenderter Vorgabe 3 bekommt 2,5
HW.settings.write()
local _, pfad = HW.settings.path()
local datei = VFS[pfad]
local gefunden = false
for key, v in pairs(datei) do
    local basis = string.match(key, "^(.*)#name$")
    if basis ~= nil and v == "minHa" and datei[basis .. "#baustein"] == "P3" then
        datei[basis .. "#wert"], datei[basis .. "#vorgabe"] = 3, 3
        gefunden = true
    end
end
T.ok(gefunden, "Eintrag in der Datei")
HW.settings.load()
T.eq(HW.settings.get("P3", "minHa"), 2.5, "neue Vorgabe gilt")
