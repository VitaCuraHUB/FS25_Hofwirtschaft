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

setup({ server = false, dedicated = false, extra = { tests = { "eins", "zwei" } } })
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
T.eq(rows[3].c1, "Hofmanagement", "Textschluessel-Zelle"); T.eq(rows[3].c2, "3", "Zahl"); T.eq(rows[3].c3, "ja", "Wahrheitswert")
T.eq(rows[4].c1, "Test bank: x", "Textschluessel mit Platzhaltern"); T.eq(rows[4].c2, "2.50", "Kommazahl"); T.eq(rows[4].c3, "frei", "freier Text")
T.eq(rows[5].action.name, "kuendigen", "Zeile mit eigener Aktion"); T.eq(rows[5].action.args[1], 3, "mit Argumenten"); T.ok(rows[5].action.confirm, "mit Rueckfrage")
T.eq(rows[6].c1, "> Bank und Verträge", "Abschnitts-Aktion als Zeile")
T.eq(#rows, 6, "Admin-Aktion ist fuer Nicht-Admins unsichtbar")
T.eq(#HW.menu.rows(1, "bank", true), 7, "Admin sieht die Admin-Aktion")
T.eq(HW.menu.rows(1, "hof", false)[1].c1, "Hier gibt es noch nichts.", "leerer Reiter")

-- Uebersicht: Faelligkeiten
local ov = HW.menu.rows(1, "uebersicht", false)
local due = find(ov, "September")
T.ok(due ~= nil and due.c2 == "Hofmanagement" and due.c3 == "-100 EUR", "Faelligkeit mit Monat, Text und Betrag")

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
T.ok(find(ad, "Hofwirtschaft 0.") ~= nil, "Antwort auf 'Status abrufen' steht in der Verwaltung")
T.ok(find(ad, "RedTape: an (1.0.3.0") ~= nil, "Status nennt die Fremd-Version")

-- Eintraege fuer Liste und Detailfeld (ab 0.3.90): je Abschnitt ein Eintrag, Aktionen als Knoepfe
local eb = HW.menu.entries(1, "bank", false)
T.eq(#eb, 1, "ein Abschnitt = ein Eintrag in der Liste")
T.eq(eb[1].titel, "Hofwirtschaft", "Titel des Eintrags"); T.eq(#eb[1].rows, 4, "seine Zeilen als Tabelle im Detailfeld")
T.eq(#eb[1].actions, 2, "Aktion der Zeile und Aktion des Abschnitts als Knoepfe (Admin-Aktion fehlt)")
T.eq(eb[1].actions[1].titel, "Vertrag 3", "Knopf der Zeile traegt ihren Text"); T.ok(eb[1].actions[1].action.confirm, "mit Rueckfrage")
T.eq(eb[1].actions[2].titel, "Bank und Verträge", "Knopf des Abschnitts ohne das Zeichen >")
T.eq(#HW.menu.entries(1, "bank", true)[1].actions, 3, "Admin sieht die Admin-Aktion")
T.eq(HW.menu.entries(1, "hof", false)[1].titel, "Hier gibt es noch nichts.", "leerer Reiter")
local eu = HW.menu.entries(1, "uebersicht", false)
T.eq(eu[1].titel, "Was steht an?", "Uebersicht: Faelligkeiten als Eintrag"); T.ok(eu[1].rows[1].head, "je Monat eine Zwischenueberschrift"); T.eq(eu[1].rows[2].c3, "-100 EUR", "mit Betrag")
T.eq(eu[2].titel, "Letzte Meldungen", "Uebersicht: Meldungen als Eintrag")
local ej = HW.menu.entries(1, "jahr", false)
T.eq(ej[1].titel, "Bank und Verträge", "Jahresplanung: je Wahl ein Eintrag"); T.eq(ej[1].status, "keine", "aktuelle Wahl als Stand")
T.eq(#ej[1].rows, 3, "alle Moeglichkeiten in der Tabelle"); T.eq(ej[1].rows[1].c2, "gewählt", "die geltende ist markiert")
T.eq(ej[1].actions[1].titel, "Auswahl ändern", "ein Knopf oeffnet die Auswahl (kein Durchklicken mehr)")
T.eq(HW.menu.choiceTexts(ej[1].actions[1].action.wahl[1])[2], "ja", "Auswahl zeigt die Texte der Moeglichkeiten")
local planArgs = HW.menu.choiceArgs(ej[1].actions[1].action, { 3 })
T.ok(planArgs.key == "paket" and planArgs.wert == "voll", "gewaehlte Moeglichkeit reist als key/wert")
local ea = HW.menu.entries(1, "admin", false)
T.eq(#ea, 1, "Nicht-Admin: ein Hinweis-Eintrag"); T.eq(ea[1].titel, "Nur für Admins", "mit Erklaerung statt leerer Seite")
ea = HW.menu.entries(1, "admin", true)
local function entryOf(list, text) for _, e in ipairs(list) do if string.find(e.titel, text, 1, true) then return e end end end
T.ok(entryOf(ea, "Status abrufen") ~= nil and entryOf(ea, "Zeitraffer") ~= nil and entryOf(ea, "Einführungsphase") ~= nil and entryOf(ea, "Abschalten") ~= nil, "Verwaltung: Status, Zeitraffer, Einfuehrung, Abbau")
local em = entryOf(ea, "Modul probe")
T.eq(em.status, "an", "Modul-Eintrag mit Stand"); T.eq(em.rows[1].c1, "K0", "Bausteine des Moduls in der Tabelle")
T.eq(em.actions[1].titel, "Modul abschalten", "Modul-Schalter als Knopf"); T.eq(em.actions[2].action.name, "umschalten", "Baustein per Auswahl umschalten")
T.ok(string.find(entryOf(ea, "Status abrufen").rows[1].c1, "Hofwirtschaft 0.", 1, true) ~= nil, "Antwort des Servers steht beim Status-Eintrag")

-- Seite einhaengen (Client): vor den Einstellungen, Reiterleiste, Kontostand, Liste und Detailfeld, Fussleiste
g_currentMission.isMasterUser = true
T.ok(HWMenuFrame.installed, "Seite beim Start eingehaengt")
local frame = g_inGameMenu.hwMenuFrame
local els = g_inGameMenu.pagingElement.elements
T.eq(els[#els], g_inGameMenu.pageSettings, "die Einstellungen bleiben der letzte Eintrag")
T.eq(els[#els - 1], frame, "die Hofwirtschaft steht direkt davor")
T.eq(g_inGameMenu.pagingElement.pages[#els - 1].element, frame, "auch in der Seitenliste")
T.eq(g_inGameMenu.pageFrames[#g_inGameMenu.pageFrames], g_inGameMenu.pageSettings, "und in der Reiterleiste des Spielmenues")
T.ok(g_inGameMenu.rebuilt, "Reiterleiste neu gebaut")
T.ok(frame.hwList.source == frame and frame.hwDetailList.source == frame, "beide Listen haengen an der Seite")
Stub.toServer = {}
frame:onFrameOpen()
T.eq(Stub.toServer[1].className, "HWActionEvent", "Oeffnen fordert frische Daten an")
T.eq(HW.menu.text("hw_core_tab_jahr"), "Hofmanagement", "Reiter 4 heisst Hofmanagement (Beschriftung steht im XML)")
T.eq(#frame.subCategoryPaging.texts, 5, "Umschalter mit Pfeilen kennt fuenf Reiter")
T.ok(frame.subCategoryTabs[1].getIsSelected() and not frame.subCategoryTabs[2].getIsSelected(), "der aktive Reiter ist markiert")
T.eq(frame.currentBalanceText.text, "100000 EUR", "Kontostand rechts oben"); T.eq(frame.currentBalanceText.profile, "money", "normaler Stand")
g_farmManager:getFarmById(1).money = -50
g_messageCenter:publish(MessageType.MONEY_CHANGED)
T.eq(frame.currentBalanceText.profile, "moneyNegative", "Minus wird rot gezeigt")
T.eq(frame:getNumberOfItemsInSection(frame.hwList), #HW.menu.entries(1, "uebersicht", true), "linke Liste = Eintraege des Reiters")
T.eq(frame.hwDetailTitle.text, "Was steht an?", "Detailfeld zeigt den ersten Eintrag")
local function cellFake() return { a = {}, getAttribute = function(self, n) self.a[n] = self.a[n] or { setText = function(c, t) c.text = t end }; return self.a[n] end } end
local cell = cellFake()
frame:populateCellForItemInSection(frame.hwList, 1, 2, cell)
T.eq(cell.a.title.text, "Letzte Meldungen", "Listenzeile: Titel")
cell = cellFake()
local bz = 0
for i, r in ipairs(frame.hwShown) do if r.kind == "betrag" and bz == 0 then bz = i end end
frame:populateCellForItemInSection(frame.hwDetailList, 1, bz, cell)
T.eq(cell.a.cell3.text, "-100 EUR", "Detail-Tabelle: Betrag in der dritten Spalte"); T.eq(cell.a.long.text, "Hofmanagement", "Text der Faelligkeit ueber die Breite"); T.eq(cell.a.cell1.text, "", "die Spalten bleiben dann leer")
cell = cellFake()
frame:populateCellForItemInSection(frame.hwDetailList, 1, bz - 1, cell)
T.ok(cell.a.head.text ~= "" and cell.a.wide.text == "", "davor die Zwischenueberschrift des Monats")
frame:onListSelectionChanged(frame.hwList, 1, 2)
T.eq(frame.hwDetailTitle.text, "Letzte Meldungen", "Auswahl links wechselt das Detailfeld")
T.eq(#frame:getMenuButtonInfo(), 1, "Eintrag ohne Aktion: nur 'Zurueck' in der Fussleiste")
-- Reiter per Klick und per Pfeil
frame:onClickTab3()
T.eq(frame.hwDetailTitle.text, "Hofwirtschaft", "Klick auf Reiter 3: Bank und Vertraege")
local knoepfe = frame:getMenuButtonInfo()
T.eq(#knoepfe, 4, "drei Aktionen = drei Knoepfe plus 'Zurueck'"); T.eq(knoepfe[2].text, "Vertrag 3", "Knopf traegt den Namen der Aktion")
Stub.toServer = {}
knoepfe[2].callback()
T.eq(#Stub.toServer, 0, "Aktion mit Rueckfrage: erst fragen")
T.ok(string.find(Stub.dialog.text, "Wirklich ausführen?", 1, true) ~= nil, "Rueckfrage mit Text")
Stub.dialog.cb(false); T.eq(#Stub.toServer, 0, "Nein: nichts gesendet")
Stub.dialog.cb(true)
T.eq(HW.codec.decode(Stub.toServer[1].event.argText)[1], 3, "Ja: Aktion geht mit ihren Argumenten zum Server")
frame.subCategoryPaging:setState(5, true)
T.eq(frame.hwDetailTitle.text, "Status abrufen", "Pfeil/Umschalter auf Reiter 5: Verwaltung")
-- mehr als drei Aktionen: zwei direkt, der Rest ueber 'Weitere Aktionen'
local _, modIdx = find((function() local l = {} for i, e in ipairs(frame.hwEntries) do l[i] = { c1 = e.titel } end return l end)(), "Modul probe")
frame:onListSelectionChanged(frame.hwList, 1, modIdx)
knoepfe = frame:getMenuButtonInfo()
T.eq(#knoepfe, 4, "viele Aktionen: zwei direkt und 'Weitere Aktionen'"); T.eq(knoepfe[4].text, "Weitere Aktionen", "dritter Knopf oeffnet die Liste")
OptionDialog = { show = function(cb, title, text, options) Stub.option = { cb = cb, text = text, options = options } end }
knoepfe[4].callback()
T.ok(#Stub.option.options >= 3, "Liste nennt alle Aktionen des Eintrags")
Stub.toServer = {}
Stub.option.cb(3)
T.eq(HW.codec.decode(Stub.toServer[1].event.argText)[2], "selbst", "gewaehlte Aktion (Selbsttest) geht zum Server")
frame:onFrameClose()
T.eq(HW.menu.onChanged, nil, "geschlossene Seite haengt nicht mehr an den Daten")
frame.currentBalanceText.profile = nil
g_messageCenter:publish(MessageType.MONEY_CHANGED)
T.eq(frame.currentBalanceText.profile, nil, "und nicht mehr am Kontostand")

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

-- Umbruch, Anzeigezeilen und Themen-Bloecke (0.3.93)
local w = HW.menu.wrap("eins zwei drei vier", 9)
T.eq(#w, 2, "Umbruch an der Wortgrenze"); T.eq(w[1], "eins zwei", "erste Zeile"); T.eq(w[2], "drei vier", "zweite Zeile")
T.eq(#HW.menu.wrap("a\nb", 50), 2, "Zeilenumbruch im Text bleibt"); T.eq(#HW.menu.wrap("", 50), 1, "leerer Text: eine leere Zeile")
T.eq(HW.menu.wrap("Donaudampfschifffahrt", 5)[1], "Donaudampfschifffahrt", "ein zu langes Wort bleibt ganz")
local lang = string.rep("wort ", 40)
local dr = HW.menu.displayRows({ text = lang, rows = {
    { head = true, c1 = "Kopf" }, { c1 = "kurz", c2 = "wert", c3 = "x" }, { c1 = "Text", c2 = "", c3 = "5 EUR", betrag = true },
    { c1 = "Bezeichnung", c2 = string.rep("lang ", 20), c3 = "" }, { c1 = lang, c2 = "", c3 = "" } } })
local kinds = {}
for i, r in ipairs(dr) do kinds[i] = r.kind end
local folge = table.concat(kinds, ",")
T.ok(string.find(folge, "^text,text,leer,kopf,zeile,betrag,betrag,text,text,text") ~= nil, "Anzeigezeilen: Fliesstext, Leerzeile, Kopf, Spalten, Betrag, lange Werte umbrochen: " .. folge)
for _, r in ipairs(dr) do T.ok(#r.c1 <= HW.menu.BREIT, "keine Zeile ist breiter als das Feld") end
T.eq(#HW.menu.displayRows({ text = "", rows = {} }), 0, "leerer Eintrag: keine Zeilen")
local g1 = HW.menu.mitGruppen({ { titel = "a", gruppe = "X" }, { titel = "b", gruppe = "X" } })
T.eq(#g1, 2, "ein Thema: keine Zwischenueberschrift")
local g2 = HW.menu.mitGruppen({ { titel = "a", gruppe = "X" }, { titel = "b", gruppe = "X" }, { titel = "c", gruppe = "Y" } })
T.eq(#g2, 5, "zwei Themen: je eine Zwischenueberschrift"); T.ok(g2[1].kopf and g2[1].titel == "X" and g2[4].kopf and g2[4].titel == "Y", "an der richtigen Stelle")
frame.hwEntries = g2
T.eq(frame:hwNextEntry(1), 2, "Auswahl ueberspringt die Zwischenueberschrift"); T.eq(frame:hwNextEntry(4), 5, "auch mitten in der Liste")
cell = cellFake()
frame:populateCellForItemInSection(frame.hwList, 1, 4, cell)
T.eq(cell.a.group.text, "Y", "Zwischenueberschrift in der linken Liste"); T.eq(cell.a.title.text, "", "ohne Titel-Zelle")
