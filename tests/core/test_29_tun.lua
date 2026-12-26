-- "Was steht an?": Abschnitt "Ausserdem koennt ihr" (hofTun), Knoepfe zu den anderen Seiten; Schlafliste unveraendert.
local function setup()
    SleepManager = { calls = 0 }
    function SleepManager.showDialog() SleepManager.calls = SleepManager.calls + 1 end
    function SleepManager.onSleepRequest() end
    reloadMod({ dedicated = false })
    Stub.start()
    Stub.dialog = nil
    local env = g_currentMission.environment
    env.daysPerPeriod, env.currentDayInPeriod = 1, 1
    HW.menu.apply(1, HW.menu.encode(1))
end
local function stand()
    for _, e in ipairs(HW.menu.entries(1, "uebersicht", false)) do
        if e.titel == HW.menu.text("hw_core_e_stand") then return e end
    end
end
local function zeile(rows, text)
    for i, r in ipairs(rows) do if r.c1 == text then return i end end
end

-- ohne ServerRules: wie bisher
setup()
local e = stand()
T.eq(e.rows[1].c1, "In diesem Monat ist nichts mehr offen.", "ohne ServerRules: eine Zeile")
T.eq(zeile(e.rows, "Außerdem könnt ihr"), nil, "kein zweiter Abschnitt")
T.ok(string.find(e.text, HW.menu.text("hw_core_e_stand_text"), 1, true) ~= nil, "alter Einleitungstext")
T.eq(#e.actions, 0, "ohne andere Seiten keine Knoepfe")

-- sieben Punkte: sechs Zeilen und der Verweis
setup()
g_currentMission.hofTun = { serverRules = function(farmId)
    local t = {}
    for i = 1, 7 do t[i] = { text = "t" .. i, stand = "s" .. i, ort = "Unser Hof, Zu tun" } end
    return t
end }
g_currentMission.hofOffen.zweite = function() return { { text = "frist", folge = "f", ort = "o" } } end
e = stand()
T.eq(e.rows[1].c1, "Vor dem Schlafen erledigen", "Fristen zuerst")
local kopf = zeile(e.rows, "Außerdem könnt ihr")
T.eq(kopf, 3, "danach der neue Abschnitt")
T.ok(e.rows[kopf].head and e.rows[kopf + 1].c1 == "t1" and e.rows[kopf + 1].c2 == "s1" and e.rows[kopf + 1].c3 == "Unser Hof, Zu tun", "Text, Stand, Ort")
T.eq(e.rows[kopf + 6].c1, "t6", "sechs Zeilen")
T.eq(e.rows[kopf + 7].c1, "und 1 weitere: Unser Hof, Zu tun", "gekuerzt")
T.eq(zeile(e.rows, "t7"), nil, "die siebte fehlt")
local nach = e.rows[kopf + 8]
T.ok(nach ~= nil and (nach.head or nach.c1 == HW.menu.text("hw_core_nichts_faellig")), "darunter die Buchungen")
T.ok(string.find(e.text, "Oben steht, was diesen Monat noch verfällt", 1, true) ~= nil, "neuer Einleitungstext")

-- Schlafliste unveraendert
T.eq(#HW.offen.sammeln(1), 1, "nur die Frist")
SleepManager.showDialog()
T.ok(Stub.dialog ~= nil and string.find(Stub.dialog.text, "frist", 1, true) ~= nil and string.find(Stub.dialog.text, "t1", 1, true) == nil, "Fenster ohne hofTun")
g_currentMission.hofOffen.zweite = nil
Stub.dialog, SleepManager.calls = nil, 0
SleepManager.showDialog()
T.ok(SleepManager.calls == 1 and Stub.dialog == nil, "nur hofTun: keine Rueckfrage")

-- nichts Dringendes, aber etwas zu tun
e = stand()
T.eq(e.rows[1].c1, "In diesem Monat ist nichts mehr offen.", "freundlicher Satz")
T.eq(e.rows[2].c1, "Außerdem könnt ihr", "dann der Abschnitt")

-- Fehler in einer Schnittstelle leeren die Seite nie
setup()
g_currentMission.hofTun = { kaputt = function() error("kaputt") end, leer = function() return nil end,
    gut = function() return { { text = "gut" }, { stand = "ohne Text" }, 5 } end }
e = stand()
T.ok(zeile(e.rows, "gut") ~= nil and #HW.offen.sammelnTun(1) == 1, "die anderen bleiben")
T.ok(T.logHas("Tun-Liste von kaputt"), "im Log")
g_currentMission.hofTun = { kaputt = function() error("kaputt") end }
e = stand()
T.ok(e ~= nil and #e.rows > 0 and zeile(e.rows, "Außerdem könnt ihr") == nil, "Seite steht, kein leerer Abschnitt")

-- Knoepfe: nur fuer vorhandene Seiten, oeffnen sie, nichts geht an den Server
setup()
local gezeigt = {}
g_inGameMenu = { akbBookFrame = { n = "buch" }, srBoardFrame = { n = "hof" } }
function g_inGameMenu:goToPage(p) gezeigt[#gezeigt + 1] = p.n end
local gesendet = #Stub.toServer
e = stand()
T.ok(#e.actions == 2 and e.actions[1].titel == "Auftragsbuch öffnen" and e.actions[2].titel == "Unser Hof öffnen", "zwei Knoepfe")
e.actions[1].lokal(); e.actions[2].lokal()
T.ok(gezeigt[1] == "buch" and gezeigt[2] == "hof" and #Stub.toServer == gesendet, "Seiten geoeffnet, nichts gesendet")
g_inGameMenu.goToPage = function() error("Menue kaputt") end
T.ok(pcall(e.actions[1].lokal), "Fehler beim Oeffnen bleibt folgenlos")
g_inGameMenu.akbBookFrame = nil
e = stand()
T.ok(#e.actions == 1 and e.actions[1].titel == "Unser Hof öffnen", "nur die vorhandene Seite")
g_inGameMenu = nil
SleepManager = nil
