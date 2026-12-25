-- Menue: Daten, Eintraege, Anzeigezeilen, Seite im Spielmenue, Zeitraffer.
local P
local function ladeTexte()
    -- die neuen Texte liegen bis zum Einbau in dist/final (kern-netz uebernimmt sie nach l10n/parts)
    local f = io.open(MOD_ROOT .. "dist/final/texte-kern-menue.xml", "r")
    if f == nil then return end
    local s = f:read("*a"); f:close()
    local de = string.match(s, '<texts lang="de">(.-)</texts>') or ""
    for name, text in string.gmatch(de, '<text name="([^"]+)" text="([^"]*)"') do
        g_i18n.texts["FS25_Hofwirtschaft"][name] = (text:gsub("&quot;", '"'):gsub("&#10;", "\n"):gsub("&lt;", "<"):gsub("&gt;", ">"):gsub("&amp;", "&"))
    end
end
local function setup(o)
    o = o or {}
    o.afterCore = function() P = Stub.probeModule(o.extra); HW.registerModule(P) end
    reloadMod(o)
    ladeTexte()
    Stub.start()
end
local function find(rows, text)
    for i, r in ipairs(rows) do if string.find(r.c1, text, 1, true) then return r, i end end
end
local function entryOf(list, titel) for i, e in ipairs(list) do if not e.kopf and e.titel == titel then return e, i end end end
local function titel(list) local t = {} for i, e in ipairs(list) do t[i] = (e.kopf and "#" or "") .. e.titel end return table.concat(t, "|") end
local function zellen(list, k) local t = {} for _, r in ipairs(list) do if r.kind == k then t[#t + 1] = r end end return t end

-- ------------------------------------------------------------------ Server berechnet, Client zeigt
setup()
local function abschnitte()
    HW.menu.registerSection("probe", { reiter = "bank", titel = "hw_core_titel",
        rows = function(farmId) return {
            { "Kredit", { geld = 5000 * farmId }, { monat = 27 } },
            { "hw_core_tab_jahr", 3, true },
            { { key = "hw_core_admin_test", "bank", "x" }, 2.5, "frei" },
            { "Vertrag 3", "", "", aktion = "kuendigen", args = { 3 }, confirm = true, folge = "hw_core_folge_abbau" },
        } end,
        actions = { { name = "antrag", titel = "hw_core_tab_bank" }, { name = "sperren", titel = "hw_core_tab_admin", admin = true } } })
end
abschnitte()
HW.due.add("probe", function(farmId) local n = HW.month() + 1
    return { { monat = n, text = "hw_core_tab_jahr", betrag = -100 }, { monat = n, text = "hw_core_tab_bank", betrag = -50 },
        { monat = n + 1, text = "hw_core_tab_hof", betrag = 0 }, { monat = n + 2, text = "hw_core_titel", betrag = 70 } } end)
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
local leer = HW.menu.entries(1, "bank", false)
T.eq(leer[#leer].titel, "Daten werden vom Server geholt …", "ohne Daten: Hinweis")
local changes = 0
HW.menu.onChanged = function() changes = changes + 1 end
Stub.deliver(WIRE.menu, Stub.serverConnection)
T.eq(changes, 1, "neue Daten melden sich bei der offenen Seite")

-- Eintraege: je Abschnitt ein Eintrag, Aktionen als Knoepfe, Gruppen als Zwischenueberschrift
local eb = HW.menu.entries(1, "bank", false)
T.eq(titel(eb), "#Test|Hofwirtschaft", "Gruppe einmal, darunter der Abschnitt")
local e = eb[2]
T.eq(e.rows[1].c2, "5000 EUR", "Geld-Zelle in der Waehrung des Clients")
T.eq(e.rows[1].c3, "Maerz, Jahr 3", "Monats-Zelle: fortlaufender Monat 27 als Monatsname mit Jahr")
T.eq(HW.menu.monthText(14), "2, Jahr 2", "fehlt der Monatsname im Spiel, steht die Zahl da")
T.eq(e.rows[2].c1, "Hofmanagement", "Textschluessel-Zelle"); T.eq(e.rows[2].c2, "3", "Zahl"); T.eq(e.rows[2].c3, "ja", "Wahrheitswert")
T.eq(e.rows[3].c1, "Test bank: x", "Textschluessel mit Platzhaltern"); T.eq(e.rows[3].c2, "2,50", "Kommazahl mit Dezimalkomma")
T.eq(HW.menu.text("hw_core_admin_test", 1.5, 2), "Test 1,50: 2", "auch in Textplatzhaltern mit Komma")
T.eq(HW.menu.cell(3), "3", "ganze Zahl ohne Nachkommastellen")
T.eq(#e.actions, 2, "Aktion der Zeile und Aktion des Abschnitts als Knoepfe (Admin-Aktion fehlt)")
T.eq(e.actions[1].titel, "Vertrag 3", "Knopf der Zeile traegt ihren Text"); T.ok(e.actions[1].action.confirm, "mit Rueckfrage")
T.eq(e.actions[1].action.args[1], 3, "mit Argumenten")
T.eq(e.actions[2].titel, "Bank und Verträge", "Knopf des Abschnitts")
T.ok(not e.actions[2].action.confirm, "ohne Folge keine Rueckfrage")
local frage = HW.menu.confirmText(e.actions[1])
T.ok(string.find(frage, "Vertrag 3", 1, true) and string.find(frage, "nicht rückgängig", 1, true) and string.find(frage, "Wirklich ausführen?", 1, true),
    "Rueckfrage nennt Knopf, Folge und fragt: " .. frage)
T.eq(#HW.menu.entries(1, "bank", true)[2].actions, 3, "Admin sieht die Admin-Aktion")
local eh = HW.menu.entries(1, "hof", false)
T.eq(eh[1].titel, "Hier gibt es noch nichts.", "leerer Reiter"); T.ok(eh[1].text ~= "", "mit einem erklaerenden Satz")
T.eq(HW.menu.rows(1, "bank", false)[1].c1, "Hofwirtschaft", "flache Zeilenliste fuer andere Tests")

-- ohne Hof (Zuschauer): fester Satz statt Zahlen von irgendwem (pk-16)
local e0 = HW.menu.entries(0, "uebersicht", false)
T.eq(#e0, 1, "Hof 0: genau ein Eintrag"); T.eq(e0[1].titel, "Kein Hof", "Hof 0: Klartext"); T.eq(#e0[1].actions, 0, "keine Knoepfe")

-- ------------------------------------------------------------------ Uebersicht: Was steht an, Geldlage, Hinweise
local eu = HW.menu.entries(1, "uebersicht", false)
T.eq(titel(eu), "#Überblick|Was steht an?|Geldlage|Hinweise", "Uebersicht in fester Reihenfolge, Gruppe einmal")
local stand = eu[2]
T.ok(string.find(stand.text, "Einführungsphase bis", 1, true) ~= nil, "Einfuehrungsphase als ein Satz: " .. stand.text)
local r = stand.rows
T.ok(r[1].head and string.find(r[1].c1, "Beim nächsten Monatswechsel (Anfang ", 1, true), "Block des naechsten Wechsels: " .. r[1].c1)
local daten = HW.menu.get(1)
T.ok(string.find(r[1].c1, HW.menu.monthText(daten.monat + 1), 1, true) ~= nil, "mit dem Monat, in dem gebucht wird")
T.eq(r[2].c3, "- 100 EUR", "Abbuchung mit Vorzeichen"); T.eq(r[3].c3, "- 50 EUR", "zweite Abbuchung")
T.eq(r[4].c1, "Summe", "Summe bei mehreren Posten"); T.eq(r[4].c3, "- 150 EUR", "Summe")
T.ok(r[5].head and string.find(r[5].c1, "Anfang ", 1, true) == 1, "naechster Monat als eigene Ueberschrift: " .. r[5].c1)
T.eq(r[6].c3, "Termin", "Frist ohne Betrag zeigt keine 0"); T.eq(r[6].farbe, "grau", "Frist zurueckhaltend")
T.eq(r[8].c3, "+ 70 EUR", "Gutschrift mit Plus"); T.eq(r[8].farbe, "gut", "Gutschrift gruen")
T.eq(stand.status, "- 150 EUR", "links steht, was beim naechsten Wechsel abgeht")
local geld = eu[3]
T.eq(geld.status, "100000 EUR", "Kontostand als Stand"); T.eq(geld.rows[1].c1, "Kontostand", "Zeile Kontostand")
T.eq(geld.rows[2].c2, "150 EUR", "was beim Wechsel abgeht")
T.eq(HW.menu.entries(1, "uebersicht", false)[1].kopf, true, "Ueberschrift oben")
g_farmManager:getFarmById(1).money = 40
stand = entryOf(HW.menu.entries(1, "uebersicht", false), "Was steht an?")
T.eq(stand.statusFarbe, "schlecht", "reicht das Geld nicht, ist der Stand rot")
T.ok(stand.rows[1].farbe == "schlecht" and string.find(stand.rows[1].c1, "110 EUR im Minus", 1, true), "ganz oben: wie weit ins Minus: " .. stand.rows[1].c1)
g_farmManager:getFarmById(1).money = 100000
for _, b in ipairs({ "bank", "hof", "jahr" }) do
    for _, x in ipairs(HW.menu.entries(1, b, false)) do
        T.ok(not string.find(x.text, "Einführungsphase", 1, true), "Einfuehrungshinweis nur auf der Uebersicht, nicht in " .. b)
    end
end

-- Hinweise: eigener Hof, keine Konsolenzeilen, keine Meldungen fremder Hoefe (pk-07)
HW.net.notices = { { farmId = 2, stufe = "hinweis", text = "Fremder Hof" }, { farmId = 1, stufe = "hinweis", text = "Eigener Hof" },
    { farmId = 0, stufe = "hinweis", text = "Fuer alle" }, { farmId = 1, stufe = "konsole", text = "Konsole" } }
local hin = entryOf(HW.menu.entries(1, "uebersicht", false), "Hinweise")
local alle = {}
for _, z in ipairs(hin.rows) do alle[#alle + 1] = z.c1 end
alle = table.concat(alle, "|")
T.ok(string.find(alle, "Eigener Hof", 1, true) and string.find(alle, "Fuer alle", 1, true), "eigene Meldungen stehen da: " .. alle)
T.ok(not string.find(alle, "Fremder Hof", 1, true) and not string.find(alle, "Konsole", 1, true), "keine fremden und keine Konsolenzeilen")
-- bleibende Meldungen des Hofs mit "neu"
HW.noteStore.client[1] = { { monat = 8, key = "hw_core_admin_test", args = { "bank", "x" }, gelesen = false } }
hin = entryOf(HW.menu.entries(1, "uebersicht", false), "Hinweise")
T.eq(hin.status, "1 neu", "ungelesene Meldung"); T.ok(hin.liesGelesen, "Seite meldet 'gelesen', wenn der Eintrag gezeigt wird")
T.eq(hin.rows[2].c1, "Test bank: x", "bleibende Meldung mit Argumenten uebersetzt")
HW.noteStore.client[1][1].gelesen = true
hin = entryOf(HW.menu.entries(1, "uebersicht", false), "Hinweise")
T.eq(hin.status, "", "gelesen: kein Zaehler mehr"); T.ok(not hin.liesGelesen, "nichts mehr zu melden")
HW.noteStore.client[1] = nil
HW.net.notices = {}
hin = entryOf(HW.menu.entries(1, "uebersicht", false), "Hinweise")
T.eq(hin.text, "Noch keine Meldungen.", "leerer Zustand in einem Satz"); T.eq(#hin.rows, 0, "ohne Zeilen")

-- ------------------------------------------------------------------ Gruppen: jede genau einmal, feste Reihenfolge (B-AUFBAU)
HW.menu.client[2] = { sections = {
    { key = "a", modul = "btr", reiter = "bank", titel = "Vertrag A", rows = { { "x", "y" } } },
    { key = "b", modul = "bank", reiter = "bank", titel = "Konto", rows = { { "x", "y" } } },
    { key = "c", modul = "btr", reiter = "bank", titel = "Vertrag C", rows = { { "x", "y" } }, reihenfolge = 1 },
    { key = "d", modul = "bank", reiter = "bank", titel = "Festgeld", rows = { { "x", "y" } } },
    { key = "e", modul = "bank", reiter = "bank", titel = "Geheim", rows = { { "x", "y" } }, nurAdmin = true },
    { key = "f", modul = "bank", reiter = "bank", titel = "Zuerst", rows = { { "x", "y" } }, reihenfolge = 1 },
}, due = {}, monat = 8 }
T.eq(titel(HW.menu.entries(2, "bank", false)), "#Konto|Zuerst|Konto|Festgeld|#Versicherung und Verträge|Vertrag C|Vertrag A",
    "Gruppen einmal, Bank vor Vertraegen, reihenfolge, nurAdmin verborgen")
T.ok(entryOf(HW.menu.entries(2, "bank", true), "Geheim") ~= nil, "Admin sieht den Admin-Abschnitt")
local g1 = HW.menu.mitGruppen({ { titel = "a", gruppe = "X" }, { titel = "b", gruppe = "X" } })
T.eq(titel(g1), "#X|a|b", "auch eine einzige Gruppe traegt ihre Ueberschrift")

-- Farben, graue Knoepfe und Rechte
HW.menu.client[2] = { sections = { { key = "a", modul = "bank", reiter = "bank", titel = "Konto",
    rows = { { "Saldo", "-5", farbe = "schlecht" }, { "Hinweis", "x", stil = "warn" }, { "Alles gut", "y", ampel = "gruen" },
        { "Kauf", "", "", aktion = "kauf", aus = "hw_core_aus_recht", aktionTitel = "hw_core_tab_bank" } },
    actions = { { name = "weg", titel = "hw_core_tab_hof", folge = { key = "hw_core_admin_test", "a", "b" } } } } }, due = {}, monat = 8 }
e = entryOf(HW.menu.entries(2, "bank", false), "Konto")
T.eq(e.rows[1].farbe, "schlecht", "farbe"); T.eq(e.rows[2].farbe, "warnung", "stil warn = warnung"); T.eq(e.rows[3].farbe, "gut", "ampel gruen = gut")
T.ok(e.actions[1].aus ~= nil and string.find(e.actions[1].aus, "Geld überweisen", 1, true), "grauer Knopf nennt den Grund")
Stub.toServer = {}
T.ok(not HW.menu.runAction(e.actions[1]), "grauer Knopf sendet nichts"); T.eq(#Stub.toServer, 0, "nichts gesendet")
T.ok(e.actions[2].action.confirm, "Folge erzwingt die Rueckfrage")
T.ok(string.find(HW.menu.confirmText(e.actions[2]), "Test a: b", 1, true), "Folge mit Platzhaltern")
local zeilen = HW.menu.displayRows(e)
local warn = nil
for _, z in ipairs(zeilen) do if z.kind == "text" and string.find(z.c1, "Gerade nicht möglich", 1, true) then warn = z end end
T.ok(warn ~= nil and warn.farbe == "grau", "die Seite sagt ruhig, warum der Knopf grau ist")

-- ohne das Hof-Recht "Geld ueberweisen" ist die Jahresplanung grau (MP-03, Darstellung)
g_currentMission.getHasPlayerPermission = function() return false end
e = entryOf(HW.menu.entries(1, "jahr", false), "Bank und Verträge")
T.ok(e.actions[1].aus ~= nil, "Auswahl aendern ohne Recht grau")
g_currentMission.getHasPlayerPermission = function() return true end
local ej = HW.menu.entries(1, "jahr", false)
T.eq(ej[1].titel, "Planung", "Jahresplanung steht in ihrer Gruppe")
e = entryOf(ej, "Bank und Verträge")
T.eq(e.status, "keine", "aktuelle Wahl als Stand")
T.eq(#e.rows, 4, "Ueberschrift und alle Moeglichkeiten"); T.eq(e.rows[2].c2, "gewählt", "die geltende ist markiert")
T.eq(e.actions[1].titel, "Auswahl ändern", "ein Knopf oeffnet die Auswahl")
T.ok(e.actions[1].aus == nil and e.actions[1].action.confirm and e.actions[1].action.folge ~= nil, "mit Folge in der Rueckfrage")
T.eq(HW.menu.choiceTexts(e.actions[1].action.wahl[1])[2], "ja", "Auswahl zeigt die Texte der Moeglichkeiten")
local planArgs = HW.menu.choiceArgs(e.actions[1].action, { 3 })
T.ok(planArgs.key == "paket" and planArgs.wert == "voll", "gewaehlte Moeglichkeit reist als key/wert")
T.ok(string.find(HW.menu.confirmText(e.actions[1], { 2 }), "Auswahl ändern: ja", 1, true), "Rueckfrage nennt die Wahl")

-- ------------------------------------------------------------------ Verwaltung (nur Admin)
T.eq(table.concat(HW.menu.tabs(false), ","), "uebersicht,hof,bank,jahr", "Nicht-Admin: vier Reiter")
T.eq(#HW.menu.tabs(true), 5, "Admin: fuenf Reiter")
T.eq(#HW.menu.rows(1, "admin", false), 0, "Nicht-Admin: Verwaltung leer")
local ea = HW.menu.entries(1, "admin", false)
T.eq(#ea, 1, "Nicht-Admin: ein Hinweis-Eintrag"); T.eq(ea[1].titel, "Nur für Admins", "mit Erklaerung statt leerer Seite")
for _, p in ipairs(WIRE.status) do Stub.deliver(p, Stub.serverConnection) end
ea = HW.menu.entries(1, "admin", true)
T.ok(entryOf(ea, "Zustand") and entryOf(ea, "Zeitraffer") and entryOf(ea, "Einführungsphase") and entryOf(ea, "Mod abschalten")
    and entryOf(ea, "Selbsttest Test-Modul"), "Testversion: Zustand, Zeitraffer, Einfuehrung, Tests, Abschalten: " .. titel(ea))
local zu = entryOf(ea, "Zustand")
T.ok(find(zu.rows, "Hofwirtschaft ") ~= nil, "Testversion: Antwort des Servers beim Zustand")
T.eq(find(zu.rows, "Mod RedTape").c2, "vorhanden", "Fremd-Mod in Worten")
local em = entryOf(ea, "Test-Modul")
T.eq(em.status, "an", "Modul-Eintrag mit Stand"); T.eq(em.rows[2].c1, "Test-Baustein", "Bausteine mit Klartextnamen, keine Kuerzel")
T.eq(em.actions[1].titel, "Modul abschalten", "Modul-Schalter als Knopf"); T.eq(em.actions[2].action.name, "umschalten", "Baustein per Auswahl umschalten")
T.ok(em.actions[1].action.confirm and em.actions[2].action.confirm, "beide mit Folge-Satz")
local ab = entryOf(ea, "Mod abschalten")
T.ok(ab.actions[1].action.confirm and ab.actions[1].action.folge ~= nil, "Abschalten nur mit Rueckfrage und Folge")

-- ------------------------------------------------------------------ fertige Version: keine Testhilfen (pk-04, B-ADMIN)
setup({ testVersion = false })
T.ok(not HW.isTestVersion(), "fertige Version")
abschnitte()
HW.menu.client[1] = HW.codec.decode(HW.menu.encode(1))
ea = HW.menu.entries(1, "admin", true)
T.ok(entryOf(ea, "Zeitraffer") == nil and entryOf(ea, "Einführungsphase") == nil and entryOf(ea, "Selbsttest Test-Modul") == nil,
    "fertig: kein Zeitraffer, keine Einfuehrung, keine Selbsttests: " .. titel(ea))
T.ok(entryOf(ea, "Test-Modul") == nil, "fertig: kein Test-Modul")
for _, x in ipairs(ea) do
    for _, a in ipairs(x.actions) do
        T.ok(a.action.name ~= "test" and a.action.name ~= "zeitraffer" and a.action.name ~= "wert", "fertig: kein Testknopf in " .. x.titel)
    end
end
T.ok(entryOf(ea, "Zustand") ~= nil and entryOf(ea, "Mod abschalten") ~= nil, "Zustand und Abschalten bleiben")
T.eq(#entryOf(ea, "Zustand").actions, 0, "kein technischer Status-Knopf")
local tempo = g_currentMission.missionInfo.timeScale
for _, name in ipairs({ "zeitraffer", "monat", "test" }) do
    local out = HW.console.run(name, { "probe", "selbst" }, 1, true, nil)
    T.eq(out[1], "Diese Funktion gibt es nur in Testversionen.", "Konsole fertig: " .. name .. " gesperrt")
end
T.eq(HW.console.run("wert", { "core", "introMonate", 0 }, 1, true, nil)[1], "Diese Funktion gibt es nur in Testversionen.", "Einfuehrung nicht abschaltbar")
T.eq(g_currentMission.missionInfo.timeScale, tempo, "kein Zeitraffer")
local befehle = {}
local alt = addConsoleCommand
addConsoleCommand = function(n) befehle[n] = true end
HW.console.registered = false
HW.console.register()
T.ok(befehle.hwStatus and befehle.hwAbbau and not befehle.hwTest and not befehle.hwMonat, "fertig: hwTest und hwMonat gar nicht angemeldet")
addConsoleCommand = alt

-- ------------------------------------------------------------------ ohne RedTape: klarer Satz (vs-15)
setup({ rt = false })
HW.menu.client[1] = HW.codec.decode(HW.menu.encode(1))
HW.moduleStatus.probe = "aus: RedTape fehlt"
HW.moduleReason.probe = { key = "hw_core_grund_fehlt", "RedTape" }
T.eq(HW.menu.grund("probe"), "Dafür fehlt die Mod RedTape auf dem Server.", "Grund im Klartext")
ea = HW.menu.entries(1, "uebersicht", false)
T.ok(string.find(ea[2].text, "Nicht aktiv: Test-Modul. Dafür fehlt die Mod RedTape", 1, true), "Uebersicht nennt, was ruht: " .. ea[2].text)

-- ------------------------------------------------------------------ Umbruch, Anzeigezeilen, Zellenarten
local lang = string.rep("Bezeichnung ", 30)
local dr = HW.menu.displayRows({ text = string.rep("Erklaerung ", 30), rows = {
    { head = true, c1 = "Kopf" }, { c1 = "kurz", c2 = "wert", c3 = "" }, { c1 = "a", c2 = "b", c3 = "c" },
    { c1 = "Text", c2 = "", c3 = "5 EUR", betrag = true }, { c1 = "Bezeichnung", c2 = string.rep("lang ", 40), c3 = "" },
    { c1 = lang, c2 = "", c3 = "" }, { c1 = "Kurzer Satz.", c2 = "", c3 = "" }, { c1 = string.rep("X", 200), c2 = "ein Wert, der nicht kurz ist", c3 = "" } } })
local kinds = {}
for i, z in ipairs(dr) do kinds[i] = z.kind end
local folge = table.concat(kinds, ",")
T.ok(string.find(folge, "^text,text,.*leer,kopf,zeile,drei,betrag,zeile") ~= nil, "Fliesstext, Abstand, Kopf, Spalten, Betrag: " .. folge)
T.ok(dr[1].kind == "text" and not dr[1].linie and not dr[2].linie, "Fliesstext ohne Linien")
for _, z in ipairs(dr) do
    local art = { text = { { z.c1, "text" } }, kopf = { { z.c1, "kopf" } }, zeile = { { z.c1, "label" }, { z.c2, "wert" } },
        drei = { { z.c1, "d1" }, { z.c2, "d2" }, { z.c3, "d3" } }, betrag = { { z.c1, "blabel" }, { z.c3, "bwert" } }, leer = {}, luft = {} }
    for _, p in ipairs(art[z.kind]) do
        T.ok(HW.menu.passt(p[1], p[2]) or #p[1] < 2, "Text passt in seine Spalte (" .. p[2] .. "): " .. p[1])
    end
end
local mehr = zellen(dr, "zeile")
local linien = 0
for _, z in ipairs(mehr) do if z.linie then linien = linien + 1 end end
T.ok(#mehr > 3 and linien == 3, "umbrochener Wert: nur EINE Linie je Wertezeile (" .. linien .. " von " .. #mehr .. ")")
local x = 0
for _, z in ipairs(mehr) do x = x + select(2, z.c1:gsub("X", "")) end
T.eq(x, 200, "ein zu langes Wort wird geteilt, nicht abgeschnitten")
T.eq(#HW.menu.umbruch("a\nb", "text"), 2, "Zeilenumbruch im Text bleibt"); T.eq(#HW.menu.umbruch("", "text"), 1, "leerer Text: eine leere Zeile")
T.eq(#HW.menu.displayRows({ text = "", rows = {} }), 0, "leerer Eintrag: keine Zeilen")

T.eq(HWMenuFrame.listenTyp(nil), "eintrag", "Index ausserhalb: gueltige Zellenart"); T.eq(HWMenuFrame.detailTyp(nil), "absatz", "Detail ebenso")
T.eq(HWMenuFrame.listenTyp({ kopf = true, titel = "Bank" }), "gruppe", "Gruppenueberschrift")
T.eq(HWMenuFrame.listenTyp({ titel = "Konto", status = "gut" }), "eintrag", "Titel und Stand in einer Zeile")
T.eq(HWMenuFrame.listenTyp({ titel = "Konto", status = "" }), "breit", "ohne Stand: Titel ueber die Breite")
T.eq(HWMenuFrame.listenTyp({ titel = "Maschinenversicherung", status = "automatisch verlängern ja" }), "hoch", "langer Stand: zwei Zeilen statt '...'")

-- ------------------------------------------------------------------ Seite einhaengen (Client)
setup({ server = false, dedicated = false, extra = { tests = { "eins", "zwei" } } })
HW.plan.register("probe", { key = "paket", titel = "hw_core_tab_bank", optionen = { "keine", "basis", "voll" }, optionTexte = { basis = "hw_core_ja" } })
g_currentMission.isMasterUser = true
g_currentMission.ownFarmId = 1
Stub.deliver(WIRE.menu, Stub.serverConnection)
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
T.eq(Stub.toServer[1].event.name, "menu", "Oeffnen fordert frische Daten an")
T.eq(#frame.subCategoryPaging.texts, 5, "Admin: fuenf Reiter im Umschalter")
T.ok(frame.subCategoryTabs[6].visible, "Verwaltung sichtbar"); T.ok(not frame.subCategoryTabs[2].visible, "ohne Startpaket kein Reiter dafuer")
T.ok(frame.subCategoryTabs[1].getIsSelected() and not frame.subCategoryTabs[2].getIsSelected(), "der aktive Reiter ist markiert")
T.eq(frame.currentBalanceText.text, "100000 EUR", "Kontostand rechts oben"); T.eq(frame.currentBalanceText.profile, "money", "normaler Stand")
g_farmManager:getFarmById(1).money = -50
g_messageCenter:publish(MessageType.MONEY_CHANGED)
T.eq(frame.currentBalanceText.profile, "moneyNegative", "Minus wird rot gezeigt")
T.eq(frame:getNumberOfItemsInSection(frame.hwList), #HW.menu.entries(1, "uebersicht", true), "linke Liste = Eintraege des Reiters")
T.eq(frame.hwDetailTitle.text, "Was steht an?", "Detailfeld zeigt den ersten Eintrag")
T.eq(frame.hwList.selected, 2, "Auswahl ueberspringt die Gruppenueberschrift")
local function cellFake()
    return { a = {}, getAttribute = function(self, n)
        self.a[n] = self.a[n] or { setText = function(c, t) c.text = t end, setTextColor = function(c, r, g, b) c.color = { r, g, b } end,
            setVisible = function(c, v) c.visible = v end }
        return self.a[n]
    end }
end
T.eq(frame:getCellTypeForItemInSection(frame.hwList, 1, 1), "gruppe", "Gruppenzelle")
T.eq(frame:getCellTypeForItemInSection(frame.hwList, 1, 0), "eintrag", "Index 0: gueltige Zellenart")
T.eq(frame:getCellTypeForItemInSection(frame.hwDetailList, 1, 0), "absatz", "Index 0 im Detail ebenso")
local cell = cellFake()
frame:populateCellForItemInSection(frame.hwList, 1, 1, cell)
T.eq(cell.a.group.text, "Überblick", "Gruppenueberschrift in der linken Liste")
cell = cellFake()
frame:populateCellForItemInSection(frame.hwList, 1, 3, cell)
T.eq(cell.a.title.text, "Geldlage", "Listenzeile: Titel")
local bz, kz = 0, 0
for i, z in ipairs(frame.hwShown) do
    if z.kind == "betrag" and bz == 0 then bz = i end
    if z.kind == "kopf" and kz == 0 then kz = i end
end
T.eq(frame:getCellTypeForItemInSection(frame.hwDetailList, 1, bz), "betrag", "Zellenart folgt der Zeile")
cell = cellFake()
frame:populateCellForItemInSection(frame.hwDetailList, 1, bz, cell)
T.eq(cell.a.c3.text, "- 100 EUR", "Betrag rechts"); T.eq(cell.a.c1.text, "Hofmanagement", "Text der Faelligkeit links")
T.ok(cell.a.line.visible, "feine Linie je Wertezeile")
cell = cellFake()
frame:populateCellForItemInSection(frame.hwDetailList, 1, kz, cell)
T.eq(cell.a.c1.color[1], HWMenuFrame.FARBEN.gut[1], "Zwischenueberschrift in der Farbe des Spiels")
-- Auswahl wechseln: Detailfeld folgt, die Richtung bleibt beim Ueberspringen erhalten
frame.hwDetailList.viewOffset = 0.4
frame:onListSelectionChanged(frame.hwList, 1, 3)
T.eq(frame.hwDetailTitle.text, "Geldlage", "Auswahl links wechselt das Detailfeld")
T.eq(frame.hwDetailList.viewOffset, 0, "ein anderer Eintrag beginnt oben")
frame.hwDetailList.viewOffset = 0.2
HW.menu.changed()
T.eq(frame.hwDetailList.viewOffset, 0.2, "neue Daten beim selben Eintrag lassen den Rollstand")
T.eq(#frame:getMenuButtonInfo(), 1, "Eintrag ohne Aktion: nur 'Zurueck' in der Fussleiste")
-- neue Daten: beim selben Eintrag bleiben
HW.menu.changed()
T.eq(frame.hwDetailTitle.text, "Geldlage", "nach neuen Daten beim selben Eintrag")
-- bleibende Meldung: beim Anschauen der Hinweise einmal 'gelesen'
HW.noteStore.client[1] = { { monat = 8, key = "hw_core_tab_hof", args = {}, gelesen = false } }
HW.menu.changed()
Stub.toServer = {}
local _, hi = entryOf(frame.hwEntries, "Hinweise")
frame:onListSelectionChanged(frame.hwList, 1, hi)
T.eq(#Stub.toServer, 1, "'gelesen' gemeldet"); T.eq(Stub.toServer[1].event.name, "gelesen", "als Kern-Aktion")
HW.menu.changed()
T.eq(#Stub.toServer, 1, "nur einmal je Oeffnen")
HW.noteStore.client[1] = nil
-- Reiter per Klick und per Pfeil
frame:onClickTab4()
T.eq(frame.hwDetailTitle.text, "Hofwirtschaft", "Klick auf Reiter 3: Bank und Vertraege")
local knoepfe = frame:getMenuButtonInfo()
T.eq(#knoepfe, 4, "Admin: drei Aktionen = drei Knoepfe plus 'Zurueck'")
frame:onClickTab6()
T.eq(frame.hwDetailTitle.text, "Zustand", "Verwaltung beginnt mit dem Zustand")
frame:onClickTab4()
knoepfe = frame:getMenuButtonInfo()
T.eq(knoepfe[2].text, "Vertrag 3", "Knopf traegt den Namen der Aktion")
Stub.toServer, Stub.dialog = {}, nil
knoepfe[2].callback()
T.eq(#Stub.toServer, 0, "Aktion mit Rueckfrage: erst fragen")
T.ok(string.find(Stub.dialog.text, "Wirklich ausführen?", 1, true) ~= nil and string.find(Stub.dialog.text, "nicht rückgängig", 1, true) ~= nil,
    "Rueckfrage mit Folge")
Stub.dialog.cb(false); T.eq(#Stub.toServer, 0, "Nein: nichts gesendet")
Stub.dialog.cb(true)
T.eq(HW.codec.decode(Stub.toServer[1].event.argText)[1], 3, "Ja: Aktion geht mit ihren Argumenten zum Server")
-- erst waehlen, dann bestaetigen
frame:onClickTab5()
T.eq(frame.hwDetailTitle.text, "Bank und Verträge", "Hofmanagement: Wahl")
OptionDialog = { show = function(cb, title, text, options) Stub.option = { cb = cb, text = text, options = options } end }
Stub.toServer, Stub.dialog = {}, nil
frame:getMenuButtonInfo()[2].callback()
T.eq(#Stub.option.options, 3, "Auswahl zuerst"); T.eq(Stub.dialog, nil, "noch keine Rueckfrage")
Stub.option.cb(2)
T.ok(Stub.dialog ~= nil and string.find(Stub.dialog.text, "ja", 1, true), "danach die Rueckfrage mit der Wahl")
Stub.dialog.cb(true)
T.eq(HW.codec.decode(Stub.toServer[1].event.argText).wert, "basis", "gesendet")
-- Hofwechsel waehrend des Dialogs: nichts senden (MP-13)
Stub.toServer = {}
frame:getMenuButtonInfo()[2].callback()
Stub.option.cb(3)
g_currentMission.ownFarmId = 2
Stub.dialog.cb(true)
T.eq(#Stub.toServer, 0, "Bestaetigung nach Hofwechsel wird verworfen")
g_currentMission.ownFarmId = 1
-- graue Knoepfe: in der Fussleiste ausgegraut, Druecken erklaert statt zu senden
g_currentMission.getHasPlayerPermission = function() return false end
HW.menu.changed()
local grau = frame:getMenuButtonInfo()[2]
T.ok(grau.disabled, "Knopf ausgegraut")
Stub.toServer, Stub.info = {}, nil
grau.callback()
T.eq(#Stub.toServer, 0, "nichts gesendet"); T.ok(Stub.info ~= nil and string.find(Stub.info, "Geld überweisen", 1, true), "Grund gezeigt")
g_currentMission.getHasPlayerPermission = function() return true end
-- mehr als drei Aktionen: zwei direkt, der Rest ueber 'Weitere Aktionen'
frame.subCategoryPaging:setState(5, true)
T.eq(frame.hwDetailTitle.text, "Zustand", "Pfeil/Umschalter auf Reiter 5: Verwaltung")
local _, modIdx = entryOf(frame.hwEntries, "Selbsttest Test-Modul")
frame:onListSelectionChanged(frame.hwList, 1, modIdx)
knoepfe = frame:getMenuButtonInfo()
T.eq(#knoepfe, 4, "drei Aktionen: alle direkt")
local e4 = entryOf(frame.hwEntries, "Selbsttest Test-Modul")
e4.actions[4] = { titel = "Vierte", action = { modul = "core", name = "status", args = {} } }
frame:hwUpdateButtons()
knoepfe = frame:getMenuButtonInfo()
T.eq(#knoepfe, 4, "vier Aktionen: zwei direkt und 'Weitere Aktionen'"); T.eq(knoepfe[4].text, "Weitere Aktionen", "dritter Knopf oeffnet die Liste")
knoepfe[4].callback()
T.eq(#Stub.option.options, 2, "Liste nennt nur die uebrigen Aktionen")
Stub.toServer = {}
Stub.option.cb(2)
T.eq(Stub.toServer[1].event.name, "status", "gewaehlte Aktion geht zum Server")
frame:onFrameClose()
T.eq(HW.menu.onChanged, nil, "geschlossene Seite haengt nicht mehr an den Daten")
frame.currentBalanceText.profile = nil
g_messageCenter:publish(MessageType.MONEY_CHANGED)
T.eq(frame.currentBalanceText.profile, nil, "und nicht mehr am Kontostand")

-- Nicht-Admin: Verwaltung weder als Reiter noch per Pfeil
g_currentMission.isMasterUser = false
frame:onFrameOpen()
T.eq(#frame.subCategoryPaging.texts, 4, "Nicht-Admin: vier Reiter"); T.ok(not frame.subCategoryTabs[6].visible, "Verwaltung unsichtbar")
frame:updateSubCategoryPages(5)
T.ok(frame.hwTab ~= 5, "Reiter 5 nicht erreichbar")
-- Reiter "Startpaket": erscheint und verschwindet mit seinem Inhalt, der offene Reiter bleibt derselbe
frame:onClickTab4()
T.eq(frame:hwTabKey(), "bank", "Bank offen")
local daten = HW.menu.client[1]
local ohne = daten.sections
daten.sections = {}
for i, s in ipairs(ohne) do daten.sections[i] = s end
table.insert(daten.sections, { key = "bank:gruender", modul = "bank", reiter = "start", titel = "Worum", rows = { { "x", "", "" } }, actions = {} })
HW.menu.changed()
T.ok(frame.subCategoryTabs[2].visible, "Startpaket sichtbar"); T.eq(#frame.subCategoryPaging.texts, 5, "ein Reiter mehr")
T.eq(frame:hwTabKey(), "bank", "Bank bleibt offen"); T.ok(frame.subCategoryTabs[4].getIsSelected() and not frame.subCategoryTabs[3].getIsSelected(), "und markiert")
frame:onClickTab2()
T.eq(frame:hwTabKey(), "start", "Klick oeffnet das Startpaket")
daten.sections = ohne
HW.menu.changed()
T.ok(not frame.subCategoryTabs[2].visible, "abgerechnet: Reiter weg"); T.eq(frame:hwTabKey(), "uebersicht", "zurueck zur Uebersicht")
frame:onFrameClose()

-- Dedicated Server: keine Seite
setup()
T.ok(not HWMenuFrame.installed, "Dedicated Server: keine Menueseite")

-- Einhaengen scheitert: Spiel laeuft weiter, Schritt steht im Log
reloadMod{ server = false, dedicated = false }
g_gui.loadGui = function() error("XML kaputt") end
local okI = pcall(Stub.start)
T.ok(okI, "kaputte Seite stoert den Start nicht")
T.ok(T.logHas("Menueseite nicht eingehaengt, Schritt 'loadGui'"), "gescheiterter Schritt im Log")

-- Zeitraffer (Testversion): Tempo hoch bis zum n-ten Monatswechsel, dann altes Tempo; nur Admin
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
