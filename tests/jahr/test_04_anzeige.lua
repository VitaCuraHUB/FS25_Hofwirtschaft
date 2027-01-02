-- Anzeige: Karten uebersetzt ueber hofText, "Heute" am Spieler-PC, Monatssatz, Netz, beide Sprachen
reloadMod{ dedicated = true }
local JP = JStub.setup({ dedicated = false })
local J = JStub
local st = JP.hof(1)
local hofText = g_currentMission.hofText.hw
T.ok(hofText ~= nil, "hofText.hw gesetzt")
T.eq(hofText("hw_jp_ui_etappen", "5"), "Etappen: 5", "Platzhalter")
T.ok(string.find(hofText("hw_brett_s_trog", "0", "17.000"), "17.000", 1, true) ~= nil, "fertige Tausenderzahl bleibt stehen")
T.ok(string.find(hofText("hw_jp_ui_weiter_im", "15"), HW.monthName(HW.monthOfYear(15)), 1, true) ~= nil, "Monatsname")

-- jeden Kartentext so uebersetzen wie Auftragsketten
local function uebersetze(s)
    s = tostring(s)
    local first = string.sub(s, 1, 1)
    if first == "$" or first == "#" then return string.sub(s, 2) end
    if first == "~" then return string.sub(s, 2) end
    if first ~= "!" then return s end
    local key, values = nil, {}
    for part in string.gmatch(string.sub(s, 2), "[^|]+") do
        if key == nil then key = part else values[#values + 1] = uebersetze(part) end
    end
    return hofText(key, unpack(values))
end
local function lesbar(text, wo)
    local t = uebersetze(text)
    -- die Texte der Vorhaben, Wege und Personen kommen mit den Daten (Abschnitt 3), hier fehlen sie noch
    t = string.gsub(t, "Missing 'hw_jp_(%w+)[%w_]*' in l10n", function(w) if w ~= "ui" then return "(Daten)" end end)
    T.ok(not string.find(t, "hw_", 1, true) and not string.find(t, "%%s") and not string.find(t, "Missing", 1, true),
        wo .. ": unlesbar " .. t .. " (" .. tostring(text) .. ")")
end
local zustaende = {}
local function pruefeKarten(wo)
    local liste = JP.karten(1)
    local schluessel = {}
    for _, e in ipairs(liste) do
        T.ok(not schluessel[e.key], wo .. ": Schluessel eindeutig " .. e.key)
        schluessel[e.key] = true
        lesbar(e.title, wo)
        for _, l in ipairs(e.lines) do lesbar(l, wo) end
        for _, b in ipairs(e.buttons) do
            lesbar(b.text, wo)
            if b.confirm ~= nil then lesbar(b.confirm, wo) end
        end
    end
    zustaende[wo] = #liste
    return liste
end
local function heute(wo)
    local rows = JP.zeilen(1)
    T.ok(rows ~= nil, wo .. ": Daten da")
    local function pruef(t) lesbar(tostring(t or ""), wo) end
    for _, r in ipairs(rows) do
        T.ok(r.block == "lang" or r.block == "lohnt", wo .. ": Block " .. tostring(r.block))
        pruef(r.text); pruef(r.rechts)
        for _, b in ipairs(r.blatt or {}) do pruef(b[1]); pruef(b[2]) end
        for _, m in ipairs(r.mehr or {}) do pruef(m[2]); pruef(m[3]) end
    end
    return rows
end

T.eq(#pruefeKarten("angebot"), 2, "zwei Angebote")
local vorher = heute("angebot")
T.eq(#vorher, 1, "eine Karte: wer wartet")
T.eq(vorher[1].key, "hof:hwJahr:angebot", "Angebot oben")
J.knopf("angebot:scheune:1", "ja")
T.eq(#pruefeKarten("wahl"), 3, "zwei Maschinen und 'Doch nicht'")
J.knopf("wahl:reihe:1", "wahl")
local k = pruefeKarten("etappe")[1]
T.eq(k.leise, false, "offene Rechnung ist nicht leise")
local rows = heute("etappe")
T.eq(#rows, 1, "eine Karte je Vorhaben")
T.eq(rows[1].x, 10, "Ort")
T.eq(g_currentMission.hofMenu.heute.hwJahr, JP.heuteZeilen, "beim Wirt angemeldet")
local satz = g_currentMission.hofMenu.monat.hwJahr(1)
T.eq(#satz, 1, "ein Satz zum Monat")
J.knopf("etappe:reihe", "zahlen")
T.eq(pruefeKarten("etappe bezahlt")[1].leise, true, "danach leise")
J.liefereAlles(1); J.monat(1); J.knopf("etappe:reihe", "zahlen"); J.liefereAlles(1)
T.eq(st.reihe.zustand, "warten", "warten")
pruefeKarten("warten")
T.eq(#heute("warten"), 1, "eine Wartezeile")
J.monat(1)
J.knopf("etappe:reihe", "zahlen"); J.liefereAlles(1); J.monat(1)
pruefeKarten("uebergabe")
heute("uebergabe")
T.eq(#g_currentMission.hofMenu.monat.hwJahr(1), 1, "Abholsatz")
J.knopf("uebergabe:reihe", "abholen")
pruefeKarten("fertig")
rows = heute("fertig")
T.eq(rows[#rows].key, "hof:hwJahr:maschinen", "Unsere Maschinen")

-- Namen geben aus Heute (Texteingabe)
TextInputDialog = { show = function(cb) cb("Berta", true) end }
rows[#rows].aktion.run()
T.eq(st.fertig[1].taufe, "Berta", "Name ueber Heute")
TextInputDialog = nil

-- Netz: die Sicht kommt heil an
local text = JP.encode(1)
T.ok(text ~= nil, "Sicht")
T.ok(JP.apply(1, text), "angenommen")

-- anzahl: eine Zeile mit allem in "mehr"
st.angebot = { paar = { "lehrjahr:1" }, seit = HW.month() }
J.knopf("angebot:lehrjahr:1", "ja")
J.knopf("wahl:reihe:1", "wahl")
pruefeKarten("anzahl")
rows = heute("anzahl")
T.eq(#rows, 2, "eine Zeile je Vorhaben, dazu die Maschinen")
T.ok(#rows[1].blatt >= 5, "alle Taetigkeiten im Blatt")
T.eq(rows[1].folge, nil, "keine zweite Kurzfassung")
local von = false
for _, b in ipairs(rows[1].blatt) do von = von or (string.find(b[2], "0", 1, true) ~= nil and string.find(b[2], "2", 1, true) ~= nil) end
T.ok(von, "0 von 2")

-- J1 aus: nichts zu sehen
local an = HW.settings.isOn
HW.settings.isOn = function(b) if b == "J1" then return false end return an(b) end
T.eq(#JP.karten(1), 0, "keine Karten")
T.eq(#JP.zeilen(1), 0, "keine Zeilen")
HW.settings.isOn = an

