-- Menue: Zeilen je Reiter, Zellen, Aktionen statt Konsole, Seite einhaengen, Zeitraffer
local P
local function setup(o)
    o = o or {}
    o.afterCore = function() P = Stub.probeModule(o.extra); HW.registerModule(P) end
    reloadMod(o)
    Stub.start()
end
local function find(rows, text)
    for i, r in ipairs(rows) do if string.find(r.c1, text, 1, true) then return r, i end end
end

-- Server berechnet, Client zeigt
setup()
HW.menu.registerSection("probe", { reiter = "bank", titel = "hw_core_titel",
    rows = function(farmId) return {
        { "Kredit", { geld = 5000 * farmId }, { monat = 27 } },
        { "hw_core_tab_jahr", 3, true },
        { { key = "hw_core_admin_test", "bank", "x" }, 2.5, "frei" },
        { "Vertrag 3", "", "", aktion = "kuendigen", args = { 3 }, confirm = true },
    } end,
    actions = { { name = "antrag", titel = "hw_core_tab_bank" }, { name = "sperren", titel = "hw_core_tab_admin", admin = true } } })
HW.due.add("probe", function(farmId) return { { monat = 9, text = "hw_core_tab_jahr", betrag = -100 } } end)
HW.plan.register("probe", { key = "paket", titel = "hw_core_tab_bank", optionen = { "keine", "basis", "voll" }, optionTexte = { basis = "hw_core_ja" } })
local c1 = Stub.newConnection(1, false)
HW.net.runAction("core", "menu", {}, 1, false, c1)
local packets = {}
for _, p in ipairs(c1.sent) do if p.className == "HWStateEvent" and p.event.modulId == "menu" then packets[#packets + 1] = p end end
T.eq(#packets, 1, "Aktion menu (ohne Admin-Recht) liefert die Menue-Daten des eigenen Hofs")
HW.net.runAction("core", "status", {}, 1, true, c1)
local status = {}
for _, p in ipairs(c1.sent) do if p.className == "HWNoticeEvent" then status[#status + 1] = p end end
WIRE = { menu = packets[1], status = status }

setup({ server = false, dedicated = false })
HW.plan.register("probe", { key = "paket", titel = "hw_core_tab_bank", optionen = { "keine", "basis", "voll" }, optionTexte = { basis = "hw_core_ja" } })
T.eq(HW.menu.rows(1, "bank", false)[1].c1, "Daten werden vom Server geholt …", "ohne Daten: Hinweis")
local changes = 0
HW.menu.onChanged = function() changes = changes + 1 end
Stub.deliver(WIRE.menu, Stub.serverConnection)
T.eq(changes, 1, "neue Daten melden sich bei der offenen Seite")
local rows = HW.menu.rows(1, "bank", false)
T.eq(rows[1].c1, "Hofwirtschaft", "Abschnittstitel uebersetzt"); T.ok(rows[1].head, "als Kopfzeile")
T.eq(rows[2].c2, "5000 EUR", "Geld-Zelle in der Waehrung des Clients")
T.eq(rows[2].c3, "Maerz, Jahr 3", "Monats-Zelle: fortlaufender Monat 27 als Monatsname mit Jahr")
T.eq(HW.menu.monthText(14), "2, Jahr 2", "fehlt der Monatsname im Spiel, steht die Zahl da")
T.eq(rows[3].c1, "Jahr", "Textschluessel-Zelle"); T.eq(rows[3].c2, "3", "Zahl"); T.eq(rows[3].c3, "ja", "Wahrheitswert")
T.eq(rows[4].c1, "Test bank: x", "Textschluessel mit Platzhaltern"); T.eq(rows[4].c2, "2.50", "Kommazahl"); T.eq(rows[4].c3, "frei", "freier Text")
T.eq(rows[5].action.name, "kuendigen", "Zeile mit eigener Aktion"); T.eq(rows[5].action.args[1], 3, "mit Argumenten"); T.ok(rows[5].action.confirm, "mit Rueckfrage")
T.eq(rows[6].c1, "> Bank und Verträge", "Abschnitts-Aktion als Zeile")
T.eq(#rows, 6, "Admin-Aktion ist fuer Nicht-Admins unsichtbar")
T.eq(#HW.menu.rows(1, "bank", true), 7, "Admin sieht die Admin-Aktion")
T.eq(HW.menu.rows(1, "hof", false)[1].c1, "Hier gibt es noch nichts.", "leerer Reiter")

-- Uebersicht: Faelligkeiten
local ov = HW.menu.rows(1, "uebersicht", false)
local due = find(ov, "September")
T.ok(due ~= nil and due.c2 == "Jahr" and due.c3 == "-100 EUR", "Faelligkeit mit Monat, Text und Betrag")

-- Jahr: Jahresplanung wechselt per "Ausfuehren" zur naechsten Wahl
local jr = HW.menu.rows(1, "jahr", false)
local plan = find(jr, "Bank und Verträge")
T.eq(plan.c2, "keine", "aktuelle Wahl"); T.eq(plan.c3, "> ja", "naechste Wahl mit Text")
Stub.toServer = {}
T.ok(HW.menu.run(plan), "Zeile ausfuehren")
T.eq(Stub.toServer[1].className, "HWActionEvent", "geht als Aktion zum Server")
T.eq(HW.codec.decode(Stub.toServer[1].event.argText)[2], "basis", "mit der naechsten Wahl")
T.ok(not HW.menu.run(rows[2]), "Zeile ohne Aktion tut nichts")

-- Verwaltung: nur Admin; jede Konsolen-Aktion gibt es als Zeile
T.eq(#HW.menu.rows(1, "admin", false), 0, "Nicht-Admin: Verwaltung leer")
T.eq(table.concat(HW.menu.tabs(false), ","), "uebersicht,hof,bank,jahr", "Nicht-Admin: vier Reiter")
T.eq(#HW.menu.tabs(true), 5, "Admin: fuenf Reiter")
for _, p in ipairs(WIRE.status) do Stub.deliver(p, Stub.serverConnection) end
local ad = HW.menu.rows(1, "admin", true)
for _, name in ipairs({ "Status abrufen", "Zeitraffer bis zum", "Zeitraffer stoppen", "Selbsttest probe", "Abbau:" }) do
    T.ok(find(ad, name) ~= nil, "Verwaltung hat die Zeile: " .. name)
end
local k0 = find(ad, "K0 (probe)")
T.eq(k0.c2, "an (Einführung: nur Hinweise)", "Baustein mit Stand"); T.eq(k0.action.args[2], "aus", "Ausfuehren schaltet um")
T.ok(find(ad, "Abbau:").action.confirm, "Abbau nur mit Rueckfrage")
T.ok(find(ad, "Hofwirtschaft 0.1.") ~= nil, "Antwort auf 'Status abrufen' steht in der Verwaltung")
T.ok(find(ad, "RedTape: an (1.0.3.0") ~= nil, "Status nennt die Fremd-Version")

-- Seite einhaengen (Client), Knopfleiste, Rueckfrage
g_currentMission.isMasterUser = true
T.ok(HWMenuFrame.installed, "Seite beim Start eingehaengt")
local frame = g_inGameMenu.hwMenuFrame
T.ok(frame ~= nil and g_inGameMenu.pages[1] == frame and g_inGameMenu.rebuilt, "Seite registriert, Reiterleiste neu gebaut")
T.eq(frame.hwList.source, frame, "Liste haengt an der Seite")
Stub.toServer = {}
frame:onFrameOpen()
T.eq(Stub.toServer[1].className, "HWActionEvent", "Oeffnen fordert frische Daten an")
T.eq(frame.hwTabText.text, "Übersicht  (1/5)", "Reiter-Titel")
T.eq(frame:getNumberOfItemsInSection(), #HW.menu.rows(1, "uebersicht", true), "Liste hat die Zeilen des Reiters")
local cell = { a = {}, getAttribute = function(self, n) self.a[n] = self.a[n] or { setText = function(c, t) c.text = t end }; return self.a[n] end }
frame:populateCellForItemInSection(nil, 1, 1, cell)
T.eq(cell.a.cell1.text, "Aktueller Monat", "Zelle wird gefuellt")
for _ = 1, 4 do frame:hwNextTab() end
T.eq(frame.hwTabText.text, "Verwaltung (nur Admin)  (5/5)", "fuenfter Reiter fuer Admins")
local _, idx = find(frame.hwRows, "Abbau:")
frame:onListSelectionChanged(nil, 1, idx)
T.eq(frame.hwBtnRun.disabled, false, "Ausfuehren ist bei einer Aktionszeile aktiv")
Stub.toServer = {}
frame:hwRun()
T.eq(#Stub.toServer, 0, "Abbau: erst die Rueckfrage, nichts gesendet")
T.ok(string.find(Stub.dialog.text, "Wirklich ausführen?", 1, true) ~= nil, "Rueckfrage mit Text")
Stub.dialog.cb(false)
T.eq(#Stub.toServer, 0, "Nein: nichts gesendet")
Stub.dialog.cb(true)
T.eq(HW.codec.decode(Stub.toServer[1].event.argText)[1], "ja", "Ja: Abbau geht mit Bestaetigung zum Server")
frame:onListSelectionChanged(nil, 1, 1)
T.eq(frame.hwBtnRun.disabled, true, "Ausfuehren ist bei einer Kopfzeile aus")
frame:hwNextTab()
T.eq(frame.hwTabText.text, "Übersicht  (1/5)", "nach dem letzten Reiter wieder der erste")
frame:onFrameClose()
T.eq(HW.menu.onChanged, nil, "geschlossene Seite haengt nicht mehr an den Daten")

-- Dedicated Server: keine Seite
setup()
T.ok(not HWMenuFrame.installed, "Dedicated Server: keine Menueseite")

-- Einhaengen scheitert: Spiel laeuft weiter, Schritt steht im Log
reloadMod{ server = false, dedicated = false }
g_gui.loadGui = function() error("XML kaputt") end
local okI = pcall(Stub.start)
T.ok(okI, "kaputte Seite stoert den Start nicht")
T.ok(T.logHas("Menueseite nicht eingehaengt, Schritt 'loadGui'"), "gescheiterter Schritt im Log")

-- Zeitraffer: Tempo hoch bis zum n-ten Monatswechsel, dann altes Tempo; nur Admin
setup()
local admin = Stub.newConnection(1, true)
local function lastReply() return HW.codec.decode(admin.sent[#admin.sent].event.argText)[1] end
HW.net.runAction("core", "zeitraffer", { 2 }, 1, false, admin)
T.eq(g_currentMission.missionInfo.timeScale, 5, "ohne Admin-Recht kein Zeitraffer")
HW.net.runAction("core", "zeitraffer", { 2 }, 1, true, admin)
T.eq(g_currentMission.missionInfo.timeScale, 6000, "Zeitraffer an")
Stub.nextMonth()
T.eq(g_currentMission.missionInfo.timeScale, 6000, "nach dem ersten Monatswechsel laeuft er weiter")
Stub.nextMonth()
T.eq(g_currentMission.missionInfo.timeScale, 5, "nach dem zweiten Monatswechsel gilt wieder das alte Tempo")
T.eq(T.count(P.calls, "onMonth:4") + T.count(P.calls, "onMonth:5"), 2, "die Monate liefen ganz normal durch")
HW.net.runAction("core", "monat", { 1 }, 1, true, admin)
HW.net.runAction("core", "zeitraffer", { 0 }, 1, true, admin)
T.eq(g_currentMission.missionInfo.timeScale, 5, "von Hand gestoppt")
T.eq(lastReply(), "Zeitraffer beendet (von Hand).", "Antwort")
HW.net.runAction("core", "zeitraffer", { 0 }, 1, true, admin)
T.eq(lastReply(), "Es laeuft kein Zeitraffer.", "Stoppen ohne Zeitraffer")
HW.net.runAction("core", "zeitraffer", { 1 }, 1, true, admin)
Stub.update(15 * 60 * 1000 + 1)
T.eq(g_currentMission.missionInfo.timeScale, 5, "Sicherung: nach 15 Minuten echter Zeit zurueck")
Stub.noTimeScale = true
HW.net.runAction("core", "zeitraffer", { 1 }, 1, true, admin)
T.ok(string.find(lastReply(), "Zeitraffer nicht moeglich", 1, true) ~= nil, "fehlt die Spiel-Funktion: Meldung statt Fehler")
T.eq(HW.monthRun.ff, nil, "kein haengender Zeitraffer")
