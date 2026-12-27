-- 1.7.0: Anbieter "hw" der Liste "Heute", Post aller Mods, Uebersicht nur ohne Wirt, Schlaf-Rueckfrage
local P
local function setup()
    g_currentMission.hofMenu, g_currentMission.hofPost = nil, nil
    reloadMod{ dedicated = false, afterCore = function() P = Stub.probeModule(); HW.registerModule(P) end }
    Stub.start()
    Stub.shown = {}
    HW.net.notices = {}
end
local function wirt() g_currentMission.hofMenu.wirt = 1 end
local function zeile(rows, key) for _, r in ipairs(rows or {}) do if r.key == key then return r end end end
local function hatTab(name)
    for _, t in ipairs(HW.menu.tabs(false, 1)) do if t == name then return true end end
    return false
end

-- ------------------------------------------------------------------ Anmeldung
setup()
local m = g_currentMission.hofMenu
T.ok(type(m.heute.hw) == "function", "Anbieter hw angemeldet")
T.ok(type(m.ziel.hwBank) == "function" and type(m.ziel.hwFoerderung) == "function", "Spruenge angemeldet")
T.ok(type(g_currentMission.hofPost) == "function", "Post fuer andere Mods")

-- ------------------------------------------------------------------ Muss-Zeilen und Konto
HW.due.add("probe", function(farmId)
    if farmId ~= 1 then return {} end
    return { { art = "frist", bis = HW.month(), monat = HW.month(), betrag = 0, offen = true, text = "Frist X", folge = "sonst weg" },
        { art = "raten", monat = HW.month() + 1, betrag = -50000000, text = "Rate" } }
end)
local rows = m.heute.hw(1)
T.ok(rows ~= nil, "Stand da")
local konto = zeile(rows, "hof:hw:konto")
T.ok(konto ~= nil and konto.block == "muss", "Konto reicht nicht: Muss sein")
T.eq(konto.ziel, "hwBank", "Sprung zu Geld")
local seen = {}
for _, r in ipairs(rows) do
    T.ok(not seen[r.key], "Schluessel eindeutig: " .. r.key); seen[r.key] = true
    T.ok(type(r.text) == "string" and r.text ~= "", "uebersetzter Text")
end

-- ------------------------------------------------------------------ Uebersicht nur ohne Wirt
T.ok(hatTab("uebersicht"), "ohne Wirt: Uebersicht bleibt")
wirt()
T.ok(not hatTab("uebersicht"), "mit Wirt: keine Uebersicht")
local bank = HW.menu.entries(1, "bank", false)
local titel = {}
for _, e in ipairs(bank) do titel[#titel + 1] = tostring(e.titel) end
titel = table.concat(titel, "|")
T.ok(string.find(titel, "Nächste Abbuchungen", 1, true) and string.find(titel, "Konto", 1, true),
    "Konto und Buchungen im Reiter Geld: " .. titel)

-- ------------------------------------------------------------------ Post
setup(); wirt()
m = g_currentMission.hofMenu
T.ok(g_currentMission.hofPost(1, { text = "Die Bahn ist da", art = "info", ort = "Hof, Heute" }), "fertiger Satz")
T.eq(#Stub.shown, 0, "info: nichts am Bildschirm")
g_currentMission.hofPost(1, { text = "Konto leer", art = "achtung" })
T.eq(#Stub.shown, 1, "achtung: oben am Bildschirm")
T.ok(not g_currentMission.hofPost(1, { art = "info" }), "ohne Text nichts")
local post = zeile(m.heute.hw(1), "hof:hw:post")
T.ok(post ~= nil and post.block == "lang" and post.post == true, "Post-Zeile")
T.eq(post.neu, 2, "zwei neue")
T.eq(post.blatt[1][2], "Konto leer", "Neueste zuerst")
T.eq(post.aktion ~= nil, true, "Knopf Alles gelesen")

-- mit Wirt steht die Post nur in der Liste "Heute", nicht noch einmal im Reiter Geld
local gelesen = nil
for _, e in ipairs(HW.menu.entries(1, "geld", false)) do
    if e.liesGelesen then gelesen = e end
end
T.ok(gelesen == nil, "keine zweite Post im Reiter Geld")
m.ziel.hwPostGelesen()
T.eq(zeile(m.heute.hw(1), "hof:hw:post").neu, 0, "Wirt kann gelesen melden")

-- hoechstens 60, gelesene gehen zuerst
setup()
for i = 1, 30 do g_currentMission.hofPost(1, { text = "alt " .. i, art = "info" }) end
HW.noticesGelesen(1)
for i = 1, 45 do g_currentMission.hofPost(1, { text = "neu " .. i, art = "info" }) end
local n = HW.notices(1)
T.eq(#n, 60, "60 je Hof")
local ungelesen = 0
for _, x in ipairs(n) do if not x.gelesen then ungelesen = ungelesen + 1 end end
T.eq(ungelesen, 45, "keine ungelesene verworfen")

-- ------------------------------------------------------------------ Einteilung 2.6
setup()
HW.notify(1, "hinweis", "hw_bank_msg_neues")
T.eq(#Stub.shown, 1, "ohne Wirt wie bisher am Bildschirm")
setup(); wirt()
HW.notify(1, "hinweis", "hw_bank_msg_neues")
T.eq(#Stub.shown, 0, "mit Wirt: info nur in die Post")
T.eq(HW.heute.art("hw_bank_msg_neues"), "info", "Info")
T.eq(HW.heute.art("hw_bank_gr_nachfrist"), "achtung", "Achtung")
T.eq(HW.heute.art("hw_pg_msg_recht"), "quittung", "Quittung")

-- ------------------------------------------------------------------ Schlaf-Rueckfrage nimmt "Muss sein" aller
setup(); wirt()
m = g_currentMission.hofMenu
m.heute.sr = function() return { { key = "s", block = "muss", text = "Melden beim Hof", rechts = "heute" },
    { key = "t", block = "lohnt", text = "Lohnt sich nur" } } end
m.heute.ak = function() error("kaputt") end
local texte = {}
for _, r in ipairs(HW.heute.muss(1)) do texte[#texte + 1] = r.text end
texte = table.concat(texte, "|")
T.ok(string.find(texte, "Melden beim Hof", 1, true), "Muss anderer Anbieter: " .. texte)
T.ok(not string.find(texte, "Lohnt sich nur", 1, true), "nichts anderes")
g_currentMission.hofMenu, g_currentMission.hofPost = nil, nil

-- eigene Zeilen eines Anbieters stehen anstelle von "Was"
setup()
HW.heute.add("probeZeilen", function() return { { block = "lang", key = "probe:zeilen", text = "hw_core_heute_post", folge = "hw_core_heute_gelesen",
    zeilen = { { "hw_core_heute_bis", { key = "hw_core_heute_noch_monate", 3 } } }, ort = "hw_core_heute_ort_bank" } } end)
local pz = zeile(g_currentMission.hofMenu.heute.hw(1), "hof:hw:probe:zeilen")
T.ok(pz ~= nil and pz.blatt[1][1] == HW.menu.text("hw_core_heute_bis") and pz.blatt[1][2] == HW.menu.text("hw_core_heute_noch_monate", 3), "eigene Zeile zuerst")
T.eq(pz.blatt[2][2], HW.menu.text("hw_core_heute_gelesen"), "dann die Folge")
T.eq(#pz.blatt, 3, "und wo")
