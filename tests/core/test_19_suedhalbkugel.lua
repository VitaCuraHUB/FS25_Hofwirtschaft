-- Karten der Suedhalbkugel: das Spiel nennt die Monate um ein halbes Jahr versetzt. Menue und Texte muessen dieselben Namen nennen.
reloadMod{ alle = true }
Stub.start()

local NAMEN = { "Januar", "Februar", "März", "April", "Mai", "Juni", "Juli", "August", "September", "Oktober", "November", "Dezember" }
local orig = g_i18n.getText
g_i18n.getText = function(self, key, ...)
    local m = string.match(tostring(key), "^ui_month(%d+)$")
    if m ~= nil then return NAMEN[tonumber(m)] end
    return orig(self, key, ...)
end
local versatz = 0
g_i18n.formatPeriod = function(_, periode) return NAMEN[((periode + 2 - 1 + versatz) % 12) + 1] end

local satz = "Anträge im Februar bis März und August bis September; im Mai steht Mais, Januarloch bleibt."
T.eq(HW.monthName(3), "März", "Nordhalbkugel: Name wie bisher")
T.eq(HW.monthShift(satz), satz, "Nordhalbkugel: Text bleibt")

versatz = 6
T.eq(HW.monthName(3), "September", "Suedhalbkugel: erster Fruehlingsmonat heisst September")
T.eq(HW.monthShift(satz), "Anträge im August bis September und Februar bis März; im November steht Mais, Januarloch bleibt.",
    "Suedhalbkugel: feste Monatsnamen wandern, Mais und zusammengesetzte Woerter nicht")
T.eq(HW.rl.monatsName(9), "März", "Richtlinien nennen den Monat wie das Spiel")
T.ok(string.find(HW.menu.monthText(2 * 12 + 4), "Oktober", 1, true) ~= nil, "Menue: April-Stelle heisst im Spiel Oktober")
T.eq(HW.menu.text("hw_amt_monat_9"), "März", "fester Monatstext wandert mit")

-- ein Spiel, dessen formatPeriod keine Monatsnamen liefert, aendert nichts
g_i18n.formatPeriod = function() return "Frühling" end
T.eq(HW.monthName(3), "März", "keine Monatsnamen: wie bisher")
T.eq(HW.monthShift(satz), satz, "keine Monatsnamen: Text bleibt")
g_i18n.getText = orig
g_i18n.formatPeriod = nil
