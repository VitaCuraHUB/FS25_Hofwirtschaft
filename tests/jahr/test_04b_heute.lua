-- "Heute": je Zustand hoechstens neun ruhige Zeilen, nichts doppelt, Saetze als linksbuendige Textzeilen.
reloadMod{ dedicated = true }
local JP = JStub.setup({ dedicated = false })
local echte = JP.daten
g_i18n.formatNumber = function(_, n) return (string.gsub(string.format("%.0f", n), "(%d)(%d%d%d)$", "%1.%2")) end
JP.karteStimmt = function() return true end
local data
JP.daten = function() return data end

local function weg(seite, kid, n, ok)
    local teile = {}
    for i = 1, n do teile[i] = { key = "hw_brett_s_faellen", i - 1, 5600 * i } end
    return { seite = seite, kid = kid, ok = ok == true, teile = teile, zahlen = { { 0, 6 } }, x = 10, z = 20 }
end

local function pruefe(wo)
    local out = JP.heuteZeilen(1)
    local gefunden
    for _, r in ipairs(out) do
        if r.key == "hof:hwJahr:reihe" or r.key == "hof:hwJahr:angebot" then gefunden = r end
    end
    T.ok(gefunden ~= nil, wo .. ": Zeile da")
    local r = gefunden
    local zeilen = #r.blatt + #(r.mehr or {})
    T.ok(zeilen <= JP.BLATT_MAX and zeilen > 0, wo .. ": hoechstens neun Zeilen, sind " .. zeilen)
    T.eq(r.folge, nil, wo .. ": keine zweite Kurzfassung (Jetzt)")
    for _, p in ipairs(r.blatt) do T.ok(p[1] ~= nil and p[1] ~= "", wo .. ": im Blatt nur Zeilen mit Beschriftung") end
    local gesehen = {}
    local function einmal(t)
        T.ok(not gesehen[t], wo .. ": doppelt: " .. t)
        gesehen[t] = true
    end
    for _, p in ipairs(r.blatt) do einmal(tostring(p[1]) .. "|" .. tostring(p[2])) end
    for _, m in ipairs(r.mehr or {}) do
        T.ok(m[1] == "text" or m[1] == "row", wo .. ": Zeilenart " .. tostring(m[1]))
        if m[1] == "row" then einmal(tostring(m[2]) .. "|" .. tostring(m[3])) end
    end
    return r, zeilen
end

data = { monat = HW.month(), fertig = {}, angebot = {
    { id = "scheune", kapitel = 1, wer = "werkstatt", schwer = "feld", werText = "hw_jp_wer_werkstatt" },
    { id = "herdbuch", kapitel = 1, wer = "zuchtwartin", schwer = "tiere", werText = "hw_jp_wer_zuchtwartin" } } }
local r = pruefe("angebot")
T.eq(r.mehr[1][1], "text", "angebot: der Satz steht links")

local function slot(s)
    s.id, s.kapitel, s.slot, s.wer, s.schwer = s.id or "scheune", s.kapitel or 1, "reihe", "werkstatt", "feld"
    s.werText, s.etappen = "hw_jp_wer_werkstatt", s.etappen or 5
    data = { monat = HW.month(), fertig = {}, reihe = s }
end
slot{ zustand = "wahl" }
pruefe("wahl")
slot{ zustand = "warten", etappe = 2, weiterAb = HW.month() + 1 }
pruefe("warten")
slot{ zustand = "uebergabe", etappe = 5 }
pruefe("uebergabe")

-- der volle Fall: beide Seiten mit drei Zielen, Suche, Rechnung, Frist, Rest
for n = 1, 4 do
    slot{ zustand = "etappe", etappe = 1, bisMonat = HW.month() + 2, betrag = 36000, regel = "eine", rest = true,
        gem = { art = "suche", orte = { "museum", "bahnhof" } }, wege = { weg("feld", "JF_holzofen", n), weg("tiere", "JT_sitz", n) } }
    local z = pruefe("etappe mit " .. n .. " Zielen")
    slot{ zustand = "etappe", etappe = 1, betrag = 36000, wege = { weg("feld", "JF_holzofen", n), weg("tiere", "JT_sitz", 1) } }
    z = pruefe("etappe schlicht " .. n)
    T.eq(z.blatt[1][1], HW.menu.text("hw_jp_ui_l_etappe"), "Etappe zuerst")
end
-- der gewoehnliche Fall: je Ziel eine Zeile, Zahlen mit Tausenderzeichen
slot{ zustand = "etappe", etappe = 1, betrag = 36000, wege = { weg("feld", "JF_holzofen", 2), weg("tiere", "JT_sitz", 1) } }
local z = pruefe("gewoehnlich")
local texte, art = {}, {}
for _, m in ipairs(z.mehr) do
    if m[1] == "text" then texte[#texte + 1] = m[2] end
    art[#art + 1] = m[1] == "row" and m[2] or "-"
end
T.eq(texte[1], HW.menu.text("hw_jp_scheune1_e1_s"), "der Satz zur Etappe, links")
T.eq(#texte, 4, "Satz und drei Ziele, je eines eine Zeile")
T.eq(art[#art], HW.menu.text("hw_jk_wo"), "zum Schluss: wo")
T.ok(string.find(texte[3], "11.200", 1, true) ~= nil or string.find(texte[3], "11,200", 1, true) ~= nil, "Tausender: " .. texte[3])

-- Lehrjahr: viele Wege
local viele = {}
for i = 1, 12 do viele[i] = weg(i % 2 == 0 and "feld" or "tiere", "JF_holzofen", 1) end
slot{ zustand = "etappe", etappe = 1, regel = "anzahl", ok = 1, soll = 3, betrag = 5000, wege = viele }
local l = JP.heuteZeilen(1)[1]
T.ok(#l.blatt + #(l.mehr or {}) <= JP.BLATT_MAX, "Lehrjahr: gedeckelt")

-- jedes Vorhaben und jede Etappe mit den echten Texten
