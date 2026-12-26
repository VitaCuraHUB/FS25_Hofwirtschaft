-- "Vor dem Schlafen noch offen": eigene Zeilen, Lieferanten anderer Mods, Rueckfrage beim Schlafen, Seite.
local P
local function haken()
    SleepManager = { calls = 0, requests = 0 }
    function SleepManager.showDialog(self, a) SleepManager.calls = SleepManager.calls + 1; SleepManager.arg = a end
    function SleepManager.onSleepRequest(self) SleepManager.requests = SleepManager.requests + 1 end
    return setmetatable({}, { __index = function(_, k) return SleepManager[k] end })
end
local manager
local function setup(o)
    o = o or {}
    o.afterCore = function() P = Stub.probeModule(); HW.registerModule(P) end
    manager = haken()
    o.beforeMod = nil
    reloadMod(o)
    Stub.start()
    Stub.dialog = nil
    Stub.shown = {}
    local env = g_currentMission.environment
    env.daysPerPeriod, env.currentDayInPeriod = 1, 1
end
local function schlafen(a) manager:showDialog(a) end
local function fristen(rows)
    HW.due.add("probe", function(farmId)
        if farmId ~= 1 then return {} end
        return rows()
    end)
end

-- ------------------------------------------------------------------ eigene Zeilen (Server / Host)
setup({ dedicated = false })
local jetzt = HW.month()
fristen(function() return {
    { monat = jetzt + 1, text = "hw_core_tab_hof", betrag = -100 },
    { monat = jetzt + 2, text = "hw_core_tab_hof", betrag = -999999 },
    { monat = jetzt, text = "x", betrag = 0, offen = { bis = jetzt, art = "zuschuss", betrag = 10, text = "klein", folge = "f", ort = "o" } },
    { monat = jetzt, text = "x", betrag = 0, offen = { bis = jetzt, art = "zuschuss", betrag = 30, text = "gross", folge = "f", ort = "o" } },
    { monat = jetzt, text = "x", betrag = 0, offen = { bis = jetzt, art = "zuschuss", betrag = 20, text = "mittel", folge = "f", ort = "o" } },
    { monat = jetzt, text = "x", betrag = 0, offen = { bis = jetzt, text = "bauen", folge = "verfaellt", ort = "hw_core_offen_ort_hof" } },
    { monat = jetzt + 1, text = "x", betrag = 0, offen = { bis = jetzt + 1, text = "spaeter", folge = "f", ort = "o" } },
    { monat = jetzt + 1, text = "nur eine Frist", betrag = 0 },
} end)
g_farmManager:getFarmById(1).money = 100000
local z = HW.offen.zeilen(1)
T.eq(#z, 2, "Zuschuss einmal, dazu die zweite Frist; nichts ueber spaetere Monate")
T.eq(z[1].text, "gross", "nur der hoechste Zuschuss")
T.eq(z[2].text, "bauen", "Frist dieses Monats"); T.eq(z[2].ort, "Hofwirtschaft, Mein Hof", "Ort uebersetzt")
g_farmManager:getFarmById(1).money = 40
z = HW.offen.zeilen(1)
T.eq(z[1].text, "Konto reicht nicht für die Abbuchungen (es fehlen 60 EUR)", "Konto zuerst, nur der naechste Wechsel")
T.eq(#HW.offen.zeilen(2), 0, "anderer Hof: nichts"); T.eq(#HW.offen.zeilen(0), 0, "kein Hof: nichts")
T.ok(g_currentMission.hofOffen.hofwirtschaft == HW.offen.zeilen, "Lieferant angemeldet")

-- ------------------------------------------------------------------ Lieferanten anderer Mods
g_currentMission.hofOffen.zweite = function(farmId) return { { text = "zwei", folge = "f2", ort = "o2" }, { folge = "ohne Text" }, 5 } end
g_currentMission.hofOffen.kaputt = function() error("kaputt") end
g_currentMission.hofOffen.aaa = function() return { { text = "eins" } } end
local alle = HW.offen.sammeln(1)
T.eq(#alle, 5, "eigene zuerst, ein Fehler stoert die anderen nicht")
T.eq(alle[4].text, "eins", "nach Name"); T.eq(alle[5].text, "zwei", "nach Name (2)"); T.eq(alle[4].folge, "", "fehlende Folge leer")
HW.offen.sammeln(1)
local _, n = string.gsub(modLog(), "Offen%-Liste von kaputt", "")
T.eq(n, 1, "Fehler nur einmal im Log")
T.eq(#HW.offen.sammeln(0), 0, "kein Hof")

-- ------------------------------------------------------------------ Seite "Was steht an?"
g_currentMission.hofOffen.viele = function() local t = {} for i = 1, 4 do t[i] = { text = "v" .. i, folge = "f", ort = "o" } end return t end
HW.menu.apply(1, HW.menu.encode(1))
local function stand()
    for _, e in ipairs(HW.menu.entries(1, "uebersicht", false)) do
        if e.titel == HW.menu.text("hw_core_e_stand") then return e end
    end
end
local r = stand().rows
T.ok(r[1].head and r[1].c1 == "Vor dem Schlafen erledigen", "Block ganz oben")
T.ok(r[2].c1 == alle[1].text and r[2].c2 == "sonst geht das Konto ins Minus" and r[2].c3 == "Hofwirtschaft, Übersicht", "Text, Folge, Ort")
T.eq(r[8].c1, "und 3 weitere", "hoechstens 6 Zeilen")
local minus = 0
for _, row in ipairs(r) do if string.find(row.c1, "im Minus", 1, true) then minus = minus + 1 end end
T.eq(minus, 0, "die alte Kontozeile steht nicht zusaetzlich da")

-- ------------------------------------------------------------------ Schlafen
schlafen("a")
T.eq(SleepManager.calls, 0, "erst die Rueckfrage")
T.ok(Stub.dialog ~= nil and string.find(Stub.dialog.text, "Trotzdem schlafen?", 1, true) ~= nil, "Frage")
T.ok(string.find(Stub.dialog.text, "und 6 weitere", 1, true) == nil and string.find(Stub.dialog.text, "und 4 weitere", 1, true) ~= nil, "5 Zeilen im Fenster")
Stub.dialog.cb(false)
Stub.update(16)
T.eq(SleepManager.calls, 0, "Nein: nichts")
Stub.dialog.cb(true)
T.eq(SleepManager.calls, 0, "Ja: erst im naechsten Frame")
Stub.update(16)
T.eq(SleepManager.calls, 1, "dann das Original"); T.eq(SleepManager.arg, "a", "mit seinen Angaben")

-- Mitspieler will schlafen: Ablauf unveraendert, nur eine Meldung
manager:onSleepRequest()
T.eq(SleepManager.requests, 1, "Original laeuft")
T.ok(#Stub.shown >= 1 and string.find(Stub.shown[#Stub.shown].text, "noch etwas offen", 1, true) ~= nil, "Meldung")

-- mehrere Tage je Monat: nur am letzten Tag
Stub.dialog = nil
g_currentMission.environment.daysPerPeriod = 3
g_currentMission.environment.currentDayInPeriod = 2
schlafen()
T.ok(SleepManager.calls == 2 and Stub.dialog == nil, "Monatsmitte: sofort schlafen")
g_currentMission.environment.currentDayInPeriod = 3
schlafen()
T.ok(SleepManager.calls == 2 and Stub.dialog ~= nil, "letzter Tag: Rueckfrage")

-- nach Mitternacht schlaeft man bis zum Morgen desselben Tages: keine Rueckfrage
local stunde = g_currentMission.environment.currentHour
Stub.dialog = nil
g_currentMission.environment.currentHour = 2
schlafen()
T.ok(SleepManager.calls == 3 and Stub.dialog == nil, "zwei Uhr nachts: sofort schlafen")
g_currentMission.environment.currentHour = 8
schlafen()
T.ok(SleepManager.calls == 3 and Stub.dialog ~= nil, "acht Uhr: Rueckfrage")
g_currentMission.environment.currentHour = stunde
SleepManager.calls = 2

-- Fehler: Schlafen geht trotzdem
local echt = YesNoDialog.show
YesNoDialog.show = function() error("Fenster kaputt") end
schlafen()
T.eq(SleepManager.calls, 3, "Fenster wirft: Original")
YesNoDialog.show = echt
local sammeln = HW.offen.sammeln
HW.offen.sammeln = function() error("Sammeln kaputt") end
schlafen()
T.eq(SleepManager.calls, 4, "Liste wirft: Original")
manager:onSleepRequest()
T.eq(SleepManager.requests, 2, "Anfrage laeuft trotz Fehler")
HW.offen.sammeln = sammeln
g_currentMission.environment = nil
schlafen()
T.eq(SleepManager.calls, 5, "ohne Kalender: Original")

-- nichts offen
setup({ dedicated = false })
HW.menu.apply(1, HW.menu.encode(1))
schlafen()
T.ok(SleepManager.calls == 1 and Stub.dialog == nil, "nichts offen: sofort schlafen")
T.eq(stand().rows[1].c1, "In diesem Monat ist nichts mehr offen.", "eine Zeile")

-- ------------------------------------------------------------------ Mitspieler: Stand vom Server
setup()
HW.net.ownFarmId = function() return 1 end
jetzt = HW.month()
fristen(function() return { { monat = jetzt, text = "x", betrag = 0, offen = { bis = jetzt, text = "bauen", folge = "f", ort = "o" } } } end)
local c = Stub.newConnection(1, false)
HW.offen.senden(1)
local paket = c.sent[#c.sent]
T.eq(paket.event.modulId, "hof", "kommt mit dem Zustand des Hofs")
HW.offen.senden(1)
T.eq(c.sent[#c.sent], paket, "unveraendert wird nichts gesendet")
T.ok(g_currentMission.hofOffen == nil, "Dedicated Server meldet nichts an")

setup({ server = false, dedicated = false })
HW.net.ownFarmId = function() return 1 end
T.ok(not HW.offen.bereit(1), "noch kein Stand")
T.eq(#HW.offen.zeilen(1), 0, "und keine Zeilen")
Stub.deliver(paket, Stub.serverConnection)
T.ok(HW.offen.bereit(1), "Stand da")
T.eq(HW.offen.zeilen(1)[1].text, "bauen", "Zeile vom Server")
Stub.skipMonths(1)
T.eq(#HW.offen.zeilen(1), 0, "Stand vom Vormonat gilt nicht")
SleepManager = nil

-- ------------------------------------------------------------------ Mein Hof: Foerderprogramme, Amt, dann Richtlinien
local rang = HW.menu.RANG
T.ok(rang.hw_core_g_programme < rang.hw_core_g_amt and rang.hw_core_g_amt < rang.hw_core_g_richtlinien, "Reihenfolge der Gruppen")
