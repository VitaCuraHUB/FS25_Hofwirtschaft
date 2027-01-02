-- Startziel verstaendlicher: Besitz-Ziele zeigen auch den heutigen Stand, das Einnahmenziel zeigt im Wertungsjahr nur
-- dessen Monate. "Heute" und die Seite rechnen gleich; gewertet wird wie bisher (D.kritStand).
loadFileFn(MOD_ROOT .. "tests/bank/gruender_attrappe.lua")

local function alle(key)
    local out = {}
    for _, z in ipairs(D.zeilen(1)) do
        local t = type(z.text) == "table" and z.text.key or z.text
        if t == key then out[#out + 1] = z end
    end
    return out
end
local function zeile(key) return alle(key)[1] end
local function wertZeile(name)
    local z = zeile("hw_bank_gr_k_" .. name)
    return z.w
end
local function geld(x) return type(x) == "table" and x.geld or x end

local function neu(nach, k)
    Gr.setup()
    T.ok(Gr.waehle("klein"), "Paket gewaehlt")
    local d = Gr.darl()
    d.et = { { id = "stichtag", nach = nach, s = "offen", k = k, geschafft = {}, verfehlt = {} } }
    d.frist = nach
    return d, d.et[1]
end

-- d.aktiv Monate: die ersten 12 je 10.000, danach je "fenster"
local function monate(d, aktiv, fenster)
    d.aktiv = aktiv
    local r = {}
    for i = math.max(1, aktiv - 11), aktiv do r[#r + 1] = i <= 12 and 10000 or fenster end
    d.q = { ernte = r }
end

-- ------------------------------------------------------------------ Einnahmen: vor dem Wertungsjahr wie bisher
local d, e = neu(24, { { id = "einnahmen", wert = 20000 } })
monate(d, 5, 0)
T.eq(zeile("hw_bank_gr_z_fensterstand"), nil, "Monat 6 von 24: noch nicht")
T.ok(zeile("hw_bank_gr_z_bisher") ~= nil, "bisher wie vorher")
T.ok(zeile("hw_bank_gr_z_tempo") ~= nil, "Tempo wie vorher")
T.eq(wertZeile("einnahmen")[3], "hw_bank_gr_w_spaeter", "zaehlt noch nicht")

-- genau am Anfang des Wertungsjahrs: noch nichts abgeschlossen
monate(d, 12, 0)
d.pm = { ernte = 700 }
local w = wertZeile("einnahmen")
T.eq(geld(w[1]), 0, "Monat 13: das Aufbaujahr zaehlt nicht mit"); T.eq(w[3], "hw_bank_gr_w_frueh", "noch frueh")
T.eq(zeile("hw_bank_gr_z_fensterstand").w[1], 1, "Monat 1 von 12")
T.eq(geld(zeile("hw_bank_gr_z_laufend").w), 700, "laufender Monat")
T.eq(zeile("hw_bank_gr_z_tempo"), nil, "keine Hochrechnung aus nichts")
T.eq(zeile("hw_bank_gr_z_bisher"), nil, "kein zweiter Stand")
T.eq(zeile("hw_bank_gr_z_heute"), nil, "kein widerspruechliches 'Waere heute Stichtag'")
T.ok(zeile("hw_bank_gr_z_fenster_jahr2") ~= nil, "der Satz zum Wertungsjahr bleibt")

monate(d, 14, 1000)
T.eq(wertZeile("einnahmen")[3], "hw_bank_gr_w_frueh", "zwei Monate: noch frueh"); T.eq(zeile("hw_bank_gr_z_tempo"), nil, "auch kein Tempo")

monate(d, 15, 1000)
d.pm = { ernte = 500, zukauf = 200 }
w = wertZeile("einnahmen")
T.eq(geld(w[1]), 3000, "nur die drei Monate des Wertungsjahrs"); T.eq(geld(w[2]), 20000, "Ziel"); T.eq(w[3], "hw_bank_gr_w_gefahr", "12.000 von 20.000")
T.eq(geld(zeile("hw_bank_gr_z_tempo").w[1]), 12000, "Tempo aus dem Wertungsjahr")
T.eq(zeile("hw_bank_gr_z_fensterstand").w[1], 4, "Monat 4 von 12")
T.eq(geld(zeile("hw_bank_gr_z_laufend").w), 300, "Zukauf abgezogen")
T.eq(D.kritStand(1, st, d, e, e.k[1]), 93000, "gewertet wird weiter wie bisher: die letzten 12 Monate")

-- Heute zeigt dieselben Zahlen und dasselbe Wort wie die Seite
local function heute()
    for _, r in ipairs(B.heuteZeilen(1)) do if r.key == "bank:startpaket" then return r end end
end
local h = heute()
T.eq(geld(h.zeilen[1][2][1]), 3000, "Heute: Stand"); T.eq(h.zeilen[1][2][3], "hw_bank_gr_w_gefahr", "Heute: Wort")
T.eq(h.text, "hw_bank_heute_sp_rueck", "Rueckstand")
Gr.sauber("Wertungsjahr")

-- Woerter an den Grenzen
T.eq(D.wortFenster(3, 5000, 20000), "hw_bank_gr_w_kurs", "genau auf Kurs")
T.eq(D.wortFenster(3, 4000, 20000), "hw_bank_gr_w_knapp", "80 Prozent")
T.eq(D.wortFenster(3, 3999, 20000), "hw_bank_gr_w_gefahr", "darunter")
T.eq(D.wortFenster(1, 20000, 20000), "hw_bank_gr_w_geschafft", "erreicht geht sofort")

monate(d, 23, 2000)
T.eq(geld(wertZeile("einnahmen")[1]), 22000, "elf Monate"); T.eq(zeile("hw_bank_gr_z_fensterstand").w[1], 12, "Monat 12 von 12")
T.eq(wertZeile("einnahmen")[3], "hw_bank_gr_w_geschafft", "geschafft")

-- nur eine Quelle, Reihen ohne Zukauf
T.eq(D.einnahmenLetzte({ q = { milch = { 5, 6, 7 }, ernte = { 100 }, zukauf = { 1 } } }, "milch", 2), 12, "Quelle, zwei Monate, minus Zukauf")
T.eq(D.einnahmenLetzte({ q = { milch = { 5 } } }, "milch", 0), 0, "null Monate")
T.eq(D.einnahmenLaufend({}, nil), 0, "nichts da")

-- Frist 36: erst ab dem dritten Jahr; Frist 12 und Nachfrist nie
d, e = neu(36, { { id = "einnahmen", wert = 20000 } })
monate(d, 23, 1000); T.eq(zeile("hw_bank_gr_z_fensterstand"), nil, "36: im zweiten Jahr noch nicht")
monate(d, 24, 1000); T.ok(zeile("hw_bank_gr_z_fensterstand") ~= nil, "36: ab dem dritten")
e.s, e.nachfrist, e.k[1].rest, e.q = "nachfrist", { monate = 3, ab = 80, faktor = 2 }, 5000, {}
T.eq(zeile("hw_bank_gr_z_fensterstand"), nil, "Nachfrist bleibt wie sie war"); T.eq(geld(zeile("hw_bank_gr_k_neu").w[2]), 5000, "Ziel der Nachfrist")
d, e = neu(12, { { id = "einnahmen", wert = 20000 } })
monate(d, 8, 0); T.eq(zeile("hw_bank_gr_z_fensterstand"), nil, "Frist 12: wie vorher"); T.ok(zeile("hw_bank_gr_z_heute") ~= nil, "mit 'heute Stichtag'")

-- ------------------------------------------------------------------ Besitz
d, e = neu(24, { { id = "maschinenNetto", wert = 50000 }, { id = "hektarEigen", wert = 4 } })
d.aktiv, d.m = 13, { maschinenNetto = { 0, 0, 0 }, hektarEigen = { 1, 1, 1 } }
Gr.maschine(60000, "m"); Gr.land(5)
T.eq(geld(wertZeile("maschinenNetto")[1]), 0, "oben der gewertete Stand")
local jetzt = alle("hw_bank_gr_z_jetzt")
T.eq(#jetzt, 2, "je Besitz-Ziel eine Zeile"); T.eq(geld(jetzt[1].w), 60000, "heute"); T.eq(jetzt[2].w, 5, "heute ha")
T.eq(#alle("hw_bank_gr_z_dreimonate"), 1, "der Satz genau einmal")
T.eq(zeile("hw_bank_gr_z_dreimonate").text[1], B.GRUENDER_REGELN.messMonate, "mit der Zahl aus den Regeln")
T.eq(zeile("hw_bank_gr_z_zujung"), nil, "nur bei Tieren")
Gr.sauber("Besitz")

d, e = neu(12, { { id = "einnahmen", wert = 20000 } })
T.eq(zeile("hw_bank_gr_z_jetzt"), nil, "Einnahmen sind kein Besitz"); T.eq(zeile("hw_bank_gr_z_dreimonate"), nil, "kein Satz")

-- Tiere: die noch zu jungen Schafe, Ziegen nie
d, e = neu(12, { { id = "tiere", wert = 30, tier = { "PIG", "SHEEP" }, alter = { SHEEP = 8 }, ohne = "GOAT" } })
g_currentMission.animalSystem.getSubTypeByIndex = function(_, i) return { name = i == 2 and "GOAT" or "SHEEP_BLACK" } end
local stall = Gr.stall(3, 40)
function stall:getClusters()
    return { { age = 12, numAnimals = 10, subTypeIndex = 1 }, { age = 3, numAnimals = 25, subTypeIndex = 1 },
        { age = 3, numAnimals = 5, subTypeIndex = 2 } }
end
T.eq(zeile("hw_bank_gr_z_jetzt").w, 10, "gezaehlt")
T.eq(zeile("hw_bank_gr_z_zujung").w, 25, "zu jung, ohne Ziegen")
Gr.sauber("Tiere")
T.eq(D.zuJung(1, { id = "tiere", tier = { "SHEEP" } }), 0, "alter Vertrag ohne Mindestalter: nie zu jung")
T.eq(D.zuJung(1, { id = "staelle", tier = { "SHEEP" }, alter = { SHEEP = 8 } }), 0, "nur beim Tierziel")
stall.getClusters = nil
T.eq(D.zuJung(1, e.k[1]), 0, "Alter nicht lesbar: keine Zeile")

-- neue Beschriftungen passen in die linke Spalte, beide Sprachen haben dieselben Platzhalter
local function lies(lang)
    local f = io.open(MOD_ROOT .. "l10n/parts/bank_" .. lang .. ".xml", "rb")
    local s = f:read("*a"); f:close()
    local t = {}
    for name, text in string.gmatch(s, '<text name="([^"]+)" text="([^"]*)"') do t[name] = text end
    return t
end
local de, en = lies("de"), lies("en")
local function platz(s) local o = {} for p in string.gmatch(s, "%%[sd]") do o[#o + 1] = p end return table.concat(o) end
for _, key in ipairs({ "z_jetzt", "z_zujung", "z_dreimonate", "z_fensterstand", "fenstermonat", "z_laufend" }) do
    local a, b = de["hw_bank_gr_" .. key], en["hw_bank_gr_" .. key]
    T.ok(a ~= nil and b ~= nil, "de und en: " .. key)
    T.eq(platz(a or ""), platz(b or ""), "Platzhalter: " .. key)
    if key ~= "z_dreimonate" and key ~= "fenstermonat" then T.ok(HW.menu.passt(a, "label"), "passt links: " .. tostring(a)) end
end
