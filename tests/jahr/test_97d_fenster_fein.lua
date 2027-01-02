-- Fenster: Blaettern am Rand, zweites Geraet beim Gespann, Anleitung in den Karten, Texte passen (deutsch, englisch).
reloadMod{ dedicated = true }
local JP = JStub.setup({ dedicated = false })
local C, U = JP.fenster, HW.menu

g_storeManager = g_storeManager or {}
local alt = g_storeManager.getItemByXMLFilename
g_storeManager.getItemByXMLFilename = function(_, d) return { imageFilename = "bild_" .. d .. ".dds", specs = {} } end
local env, ui = { darf = true, konto = 1e6 }, { art = "wahl", slot = "reihe" }
local function wahl(seite, seiten, datei2)
    return { reihe = { id = "scheune", kapitel = 1, zustand = "wahl", art = "geschenk", wer = "werkstatt", etappen = 5,
        anteil = 36000, raten = 5, slot = "reihe", marten = { "schlepper", "saat" }, mart = "schlepper", mseite = seite,
        mseiten = seiten, kandidaten = { { name = "A", datei = "a.xml", datei2 = datei2, neu = 1, seite = "feld" } } } }
end
local b = C.bild(wahl(1, 3), ui, env)
T.ok(b.an.wWeiterKnopf and not b.an.wZurueckKnopf and b.text.wZurueckAus ~= nil, "erste Seite: Vorige grau")
T.eq(b.text.wSeite, HW.menu.text("hw_jf_seite", "1", "3"), "Seitenzahl dazwischen")
b = C.bild(wahl(2, 3), ui, env)
T.ok(b.an.wWeiterKnopf and b.an.wZurueckKnopf and not b.an.wZurueckAus and not b.an.wWeiterAus, "Mitte: beide")
b = C.bild(wahl(3, 3), ui, env)
T.ok(b.an.wZurueckKnopf and not b.an.wWeiterKnopf and b.text.wWeiterAus ~= nil, "letzte Seite: Naechste grau")
b = C.bild(wahl(1, 1), ui, env)
T.ok(not b.an.wZurueckFlaeche and not b.an.wWeiterFlaeche and not b.an.wSeite, "eine Seite: nichts")
T.ok(not b.an.k1_1Zwei and not b.an.k1_1Bild2, "einzelne Maschine: kein kleines Bild")
b = C.bild(wahl(1, 1, "g.xml"), ui, env)
T.ok(b.an.k1_1Zwei and b.an.k1_1Bild2, "Gespann: kleines Bild")
T.eq(b.bild.k1_1Bild2, "bild_g.xml.dds", "das zweite Geraet")

-- am Rand schickt ein Druck nichts
local gesendet = {}
local send = HW.net.sendAction
HW.net.sendAction = function(_, name, args) gesendet[#gesendet + 1] = args[4] end
local daten = JP.daten
for _, fall in ipairs({ { 1, -1 }, { 3, 1 } }) do
    JP.daten = function() return wahl(fall[1], 3) end
    C.ui = { art = "wahl", slot = "reihe" }
    C.blaettern(fall[2])
end
T.eq(#gesendet, 0, "kein Umlauf mehr")
JP.daten = function() return wahl(2, 3) end
C.ui = { art = "wahl", slot = "reihe" }
C.blaettern(1)
C.ui = { art = "wahl", slot = "reihe" }
C.blaettern(-1)
T.eq(table.concat(gesendet, ","), "3,1", "vor und zurueck")
C.ui, JP.daten, HW.net.sendAction = nil, daten, send

-- Anleitung in den Karten
local s = { reihe = { id = "scheune", kapitel = 1, zustand = "etappe", etappe = 1, etappen = 5, wer = "werkstatt", slot = "reihe",
    wege = { { seite = "feld", kid = "JF_holzofen", ok = false, teile = { "a" } }, { seite = "tiere", kid = "JT_sitz", ok = true, teile = {} } } } }
b = C.bild(s, { art = "stand", slot = "reihe" }, env)
T.eq(b.text.t1Anleitung, HW.menu.text("hw_jp_z_JF_holzofen_s"), "was zu tun ist")
T.eq(b.text.t2Anleitung, nil, "fertig: ohne Anleitung")
g_storeManager.getItemByXMLFilename = alt

-- ------------------------------------------------------------------ Texte passen in die Felder
local function texte(lang)
    local out = {}
    for _, teil in ipairs({ "jahr", "jahr2", "jahrfenster", "jahrkarte", "jahrtat", "jahrui" }) do
        local f = assert(io.open(MOD_ROOT .. "l10n/parts/" .. teil .. "_" .. lang .. ".xml", "rb"))
        for k, v in string.gmatch(f:read("*a"), '<text name="([%w_]+)" text="([^"]*)"') do out[k] = v end
        f:close()
    end
    return out
end
U.BREITE.fAnleitung, U.BREITE.fChip, U.BREITE.fKnopf = { 400, 17 }, { 120, 17, true }, { 160, 18, true }
for _, lang in ipairs({ "de", "en" }) do
    local t, n = texte(lang), 0
    for k, v in pairs(t) do
        if string.match(k, "^hw_jp_z_[%w_]+_s$") then
            n = n + 1
            T.ok(#U.umbruch(v, "fAnleitung") <= 3, lang .. ": Anleitung in drei Zeilen " .. k)
        end
    end
    T.ok(n > 50, lang .. ": Anleitungen gefunden " .. n)
    for _, art in ipairs({ "schlepper", "boden", "saat", "ernte", "gruenland", "transport", "hof", "forst", "gespann" }) do
        local v = t["hw_jf_m_" .. art]
        T.ok(v ~= nil and U.passt(v, "fChip"), lang .. ": Filter in einer Zeile " .. tostring(v))
    end
    for _, k in ipairs({ "hw_jf_zurueck", "hw_jf_andere", "hw_jf_zu" }) do
        T.ok(U.passt(t[k], "fKnopf"), lang .. ": Knopf " .. t[k])
    end
end
U.BREITE.fAnleitung, U.BREITE.fChip, U.BREITE.fKnopf = nil, nil, nil

-- Gespann: jede Maschine in ihrer Zeile, lange Marken ohne "Trucks"/"Trailer"
do
    local C = HW.jahr.fenster
    T.eq(C.namenZeilen({ name = "Mercedes-Benz Trucks MB-trac 441 + KRONE Trailer Profi Liner", datei2 = "b.xml" }),
        "Mercedes-Benz MB-trac 441\n+ KRONE Profi Liner", "zwei Zeilen")
    T.eq(C.namenZeilen({ name = "John Deere 7810" }), "John Deere 7810", "einzeln bleibt")
    T.eq(C.namenZeilen({ name = "A + B" }), "A + B", "nur ein Bild: keine zwei Zeilen")
end
