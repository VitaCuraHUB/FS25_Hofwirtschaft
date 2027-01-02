-- Pruefer: Betraege stehen hinter der Zahl, keine Zeile mit "-" oder null Stunden.

reloadMod{ dedicated = true }
local JP = JStub.setup({ dedicated = false })
local C = JP.fenster

-- wie im Spiel: das vierte Argument stellt das Zeichen VOR die Zahl
g_i18n.formatMoney = function(_, v, _, _, davor)
    if davor == false then return string.format("%d \226\130\172", v) end
    return string.format("\226\130\172%d", v)
end
g_storeManager = g_storeManager or {}
local alt = g_storeManager.getItemByXMLFilename
g_storeManager.getItemByXMLFilename = function() return { imageFilename = "x.dds", specs = {} } end

local data = { reihe = { id = "scheune", kapitel = 1, zustand = "wahl", art = "geschenk", wer = "werkstatt", etappen = 5,
    anteil = 36000, raten = 5, kandidaten = { { name = "Anhaenger", datei = "a.xml", neu = 188000, alt = 84, std = 0 } } } }
local b = C.bild(data, { art = "wahl", slot = "reihe" }, { darf = true, konto = 0 })
T.eq(b.text.k1_1W1, "188000 \226\130\172", "Neupreis: Zeichen hinter der Zahl")
T.ok(string.find(b.text.fFuss, "36000 \226\130\172", 1, true) ~= nil, "Anteil: " .. b.text.fFuss)
for i = 1, 4 do
    local w = b.text["k1_1W" .. i]
    T.ok(w ~= "-" and w ~= "0", "kein Platzhalter in Zeile " .. i)
end
T.eq(b.text.k1_1W3, nil, "ohne Leistung und Stunden nur zwei Zeilen")
g_storeManager.getItemByXMLFilename = alt
