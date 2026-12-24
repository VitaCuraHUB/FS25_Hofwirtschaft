-- FS25_Hofwirtschaft - gemeinsame Helfer der Fach-Module (btr, amt, rl, pg), geladen per HW.include("btr", ...).
-- Preisniveau und Einzahl/Mehrzahl an EINER Stelle. Nur ASCII.

-- krumme Betraege glatt machen: unter 1.000 auf 10, unter 10.000 auf 50, darueber auf 500
function HW.glatt(betrag)
    local v = math.abs(betrag or 0)
    local schritt = 500
    if v < 1000 then schritt = 10 elseif v < 10000 then schritt = 50 end
    local r = math.floor(v / schritt + 0.5) * schritt
    if (betrag or 0) < 0 then return -r end
    return r
end

-- fester Euro-Wert (Gebuehr, Grenze, Hoechstbetrag) mit Preisniveau. Rechnung UND Anzeige nehmen diese Funktion.
-- Ohne Teuerung (Niveau 1) bleibt der eingestellte Wert, wie er ist.
function HW.preis(betrag, index)
    if index == nil then index = HW.index() end
    if index == 1 then return math.floor((betrag or 0) + 0.5) end
    return HW.glatt((betrag or 0) * index)
end

-- Anzahl mit Wort als Zelle: n == 1 nimmt den Einzahl-Text, sonst den Mehrzahl-Text mit %s
function HW.anzahl(n, einKey, mehrKey)
    if tonumber(n) == 1 then return { key = einKey } end
    return { key = mehrKey, n }
end

-- dasselbe als fertiger Text (Berichte, die der Server baut)
function HW.anzahlText(n, einKey, mehrKey)
    local key = tonumber(n) == 1 and einKey or mehrKey
    local raw = key
    pcall(function() raw = HW.monthShift(g_i18n:getText(key, HW.modName)) end)
    local ok, text = pcall(string.format, raw, tostring(n))
    if ok then return text end
    return raw
end
