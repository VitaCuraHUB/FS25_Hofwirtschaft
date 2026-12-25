-- Runde 2 (Menue): markierte Zeile (C1), Abstaende (C2), Uebersicht (C3), lange Beschriftungen (C4),
-- Zwischenueberschriften und Tabellen (C5-C8), graue Gruende (C9).
local P
local function start()
    reloadMod({ afterCore = function() P = Stub.probeModule(); HW.registerModule(P) end })
    Stub.start()
end
start()
local function kinds(rows) local t = {} for i, r in ipairs(rows) do t[i] = r.kind end return table.concat(t, ",") end

-- C2: Abstand zwischen Linie und Text, zwischen Text und Tabelle
T.eq(kinds(HW.menu.displayRows({ rows = { { c1 = "Kopf", head = true }, { c1 = "Ein Satz.", c2 = "", c3 = "" } } })),
    "kopf,luft,text", "Text unter der Ueberschrift mit Abstand")
T.eq(kinds(HW.menu.displayRows({ rows = { { c1 = "a", c2 = "1", c3 = "" }, { c1 = "Ein Satz.", c2 = "", c3 = "" },
    { c1 = "b", c2 = "2", c3 = "" } } })), "zeile,luft,text,luft,zeile", "Text zwischen Tabellenzeilen mit Abstand")

-- C4: kurzer Wert, lange Beschriftung: mehr Platz; umbrochene Zeilen enger
local lang = "Noch zu zahlen nach Vorauszahlungen (Abbuchung im September)"
local dr = HW.menu.displayRows({ rows = { { c1 = lang, c2 = "9.504", c3 = "" } } })
T.eq(kinds(dr), "betrag", "kurzer Wert: breite Beschriftung, kein Umbruch")
T.eq(dr[1].c3, "9.504", "Wert steht rechts")
dr = HW.menu.displayRows({ rows = { { c1 = string.rep("Bezeichnung ", 12), c2 = "1", c3 = "" } } })
T.ok(#dr == 2 and dr[1].eng == true and not dr[2].eng, "erste Teilzeile enger, letzte normal mit Linie")
T.eq(HWMenuFrame.detailTyp(dr[1]), "betragEng", "eigene Zellenart"); T.eq(HWMenuFrame.detailTyp(dr[2]), "betrag", "letzte wie gewohnt")

-- C5/C6: Zwischenueberschrift in allen Zeilenformen
for name, r in pairs({ liste = { "hw_core_tab_jahr", kopf = true }, text = { text = "hw_core_tab_jahr", kopf = true },
    betrieb = { textKey = "hw_core_tab_jahr", args = {}, kopf = true } }) do
    T.ok(HW.menu.rowTexts(r)[1].head == true, "Ueberschrift: " .. name)
end

-- C7: Titel je Hof
T.ok(HW.menu.registerSection("probe", { key = "p:titel", reiter = "bank", titel = function(f) return f == 1 and "Versicherung" or "Beides" end,
    rows = function() return { { "Beitrag", { geld = 5 } } } end }), "titel darf eine Funktion sein")
local gefunden
for _, s in ipairs(HW.menu.collect(1)) do if s.key == "p:titel" then gefunden = s.titel end end
T.eq(gefunden, "Versicherung", "Titel vom Server je Hof")

-- C8: Wahlseite mit Preis je Moeglichkeit
HW.plan.register("probe", { key = "preise", titel = "hw_core_tab_bank", optionen = { "keine", "voll" }, start = "keine",
    wertTitel = "hw_core_tab_jahr", optionWert = function(f, o) return { geld = o == "voll" and 900 or 0 } end,
    zeilen = function() return { { "Selbstbehalt", { geld = 500 } } } end })
HW.menu.client[1] = HW.codec.decode(HW.menu.encode(1))
local e
for _, x in ipairs(HW.menu.entries(1, "jahr", false)) do if x.titel == HW.menu.text("hw_core_tab_bank") then e = x end end
T.eq(e.rows[1].c3, HW.menu.text("hw_core_tab_jahr"), "Spaltenkopf")
T.eq(e.rows[3].c3, HW.menu.geld(900), "Preis rechts"); T.eq(e.rows[2].c2, "gewählt", "Marke bleibt")
T.eq(e.rows[4].c1, "Selbstbehalt", "Tabelle unter der Wahl")
dr = HW.menu.displayRows(e)
local wahl, kopf = 0, nil
for _, z in ipairs(dr) do
    if z.kind == "wahl" then wahl = wahl + 1 end
    if z.kind == "kopf" and z.c3 ~= "" then kopf = z end
end
T.eq(wahl, 2, "je Moeglichkeit eine Tabellenzeile"); T.ok(kopf ~= nil, "Spaltenkopf rechts in der Ueberschrift")

-- C3: Uebersicht hat nur die drei Eintraege, die Abschnitte stehen in der Geldlage
HW.menu.registerSection("probe", { key = "p:ue", reiter = "uebersicht", titel = "hw_core_tab_hof",
    rows = function() return { { "Helferlohn", "x" } } end })
HW.menu.client[1] = HW.codec.decode(HW.menu.encode(1))
local n, geld = 0, false
for _, x in ipairs(HW.menu.entries(1, "uebersicht", false)) do
    if not x.kopf then
        n = n + 1
        for _, r in ipairs(x.rows) do if r.c1 == "Helferlohn" then geld = true end end
    end
end
T.eq(n, 3, "Was steht an, Geldlage, Hinweise"); T.ok(geld, "Abschnitt steht in der Geldlage")

-- C9: grau, jeder Grund einmal, Selbstverstaendliches gar nicht
local function a(titel, aus) return { titel = titel, aus = aus and HW.menu.text(aus) or nil, ausKey = aus, action = {} } end
dr = HW.menu.displayRows({ rows = {}, actions = { a("Eins", "hw_core_aus_recht"), a("Zwei", "hw_core_aus_recht"),
    a("Drei", "hw_bank_aus_kein_dispo") } })
local text = {}
for _, z in ipairs(dr) do if z.kind == "text" then T.eq(z.farbe, "grau", "grau, nicht orange"); text[#text + 1] = z.c1 end end
text = table.concat(text, " ")
T.ok(string.find(text, "Eins, Zwei", 1, true), "ein Grund fuer beide Knoepfe: " .. text)
T.ok(not string.find(text, "Drei", 1, true), "trivialer Grund weggelassen")
-- der Grund-Schluessel reist mit
HW.menu.client[1] = { sections = { { key = "k", modul = "bank", reiter = "bank", titel = "Konto", rows = {},
    actions = { { name = "x", titel = "hw_core_tab_hof", aus = "hw_bank_aus_kein_dispo" } } } }, due = {}, monat = 3 }
for _, x in ipairs(HW.menu.entries(1, "bank", false)) do
    if not x.kopf and x.titel == "Konto" then T.eq(x.actions[1].ausKey, "hw_bank_aus_kein_dispo", "Schluessel gemerkt") end
end

-- C1: Stand der markierten Zeile schwarz und fett
local f = io.open(MOD_ROOT .. "gui/guiProfiles.xml", "r"); local prof = f:read("*a"); f:close()
local block = string.match(prof, '<Profile name="hwListStatus".-</Profile>')
T.ok(string.find(block, 'textSelectedBold value="true"', 1, true) ~= nil, "Stand beim Markieren fett")
-- jede Zellenart, die die Seite verlangt, steht in der XML
f = io.open(MOD_ROOT .. "gui/HWMenuFrame.xml", "r"); local xml = f:read("*a"); f:close()
for _, name in ipairs({ "absatz", "kopf", "zeile", "drei", "betrag", "wahl", "leer", "luft", "zeileEng", "dreiEng", "betragEng", "wahlEng" }) do
    T.ok(string.find(xml, 'name="' .. name .. '"', 1, true) ~= nil, "Zellenart in der XML: " .. name)
end

-- "Was steht an?": erst die Buchungen mit Summe, darunter die reinen Termine
start()
HW.due.add("probe", function() local n = HW.month() + 1
    return { { monat = n, text = "hw_core_tab_hof", betrag = 0 }, { monat = n, text = "hw_core_tab_jahr", betrag = -100 },
        { monat = n, text = "hw_core_tab_bank", betrag = -50 } } end)
HW.menu.client[1] = HW.codec.decode(HW.menu.encode(1))
local folge = {}
for _, x in ipairs(HW.menu.entries(1, "uebersicht", false)) do
    if x.titel == HW.menu.text("hw_core_e_stand") then
        for _, r in ipairs(x.rows) do if r.betrag then folge[#folge + 1] = r.c1 end end
    end
end
T.eq(table.concat(folge, "|"), table.concat({ HW.menu.text("hw_core_tab_jahr"), HW.menu.text("hw_core_tab_bank"),
    HW.menu.text("hw_core_due_summe"), HW.menu.text("hw_core_tab_hof") }, "|"), "Buchungen, Summe, Termine")
