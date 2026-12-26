-- Bank: Startpakete, Anzeige (BankPaketAnzeige.lua): Angebot in Zeilen, die vier Woerter, Hochrechnung,
-- Insolvenzstand. Testdaten aus gruender_attrappe.lua.
loadFileFn(MOD_ROOT .. "tests/bank/gruender_attrappe.lua")
local setup, waehle, darl, maschine, monate, buche, sauber = Gr.setup, Gr.waehle, Gr.darl, Gr.maschine, Gr.monate, Gr.buche, Gr.sauber

local function zeile(key)
    for _, z in ipairs(D.zeilen(1)) do
        local t = type(z.text) == "table" and z.text.key or z.text
        if t == key then return z end
    end
    return nil
end
-- alle Textschluessel, die irgendwo im Abschnitt stecken
local function schluessel(x, out)
    if type(x) == "string" then out[x] = true
    elseif type(x) == "table" then for _, v in pairs(x) do schluessel(v, out) end end
    return out
end

-- ------------------------------------------------------------------ die Woerter
local e = { nach = 12 }
local m = { id = "maschinenNetto" }
T.eq(D.wort({ aktiv = 6 }, e, m, 100, 100), "hw_bank_gr_w_geschafft", "erreicht")
T.eq(D.wort({ aktiv = 6 }, e, m, 50, 100), "hw_bank_gr_w_kurs", "Haelfte nach halber Zeit")
T.eq(D.wort({ aktiv = 6 }, e, m, 40, 100), "hw_bank_gr_w_knapp", "knapp")
T.eq(D.wort({ aktiv = 6 }, e, m, 39, 100), "hw_bank_gr_w_gefahr", "in Gefahr")
local u = { id = "einnahmen" }
T.eq(D.wort({ aktiv = 3 }, e, u, 25, 100), "hw_bank_gr_w_kurs", "Einnahmen hochgerechnet")
T.eq(D.wort({ aktiv = 3 }, e, u, 20, 100), "hw_bank_gr_w_knapp", "80 Prozent")
T.eq(D.wort({ aktiv = 3 }, e, u, 10, 100), "hw_bank_gr_w_gefahr", "zu wenig")
-- auf der Seite: im Aufbaujahr zaehlen die Einnahmen am Stichtag noch nicht
local e2 = { id = "stichtag", s = "offen", nach = 24 }
T.eq(D.wortSeite({ aktiv = 1 }, e2, u, 60, 100), "hw_bank_gr_w_spaeter", "Monat 1 von 24")
T.eq(D.wortSeite({ aktiv = 12 }, e2, u, 60, 100), "hw_bank_gr_w_spaeter", "Monat 12 von 24")
T.eq(D.wortSeite({ aktiv = 13 }, e2, u, 60, 100), D.wort({ aktiv = 13 }, e2, u, 60, 100), "ab Monat 13 wie immer")
T.eq(D.wortSeite({ aktiv = 3 }, e2, m, 5, 100), D.wort({ aktiv = 3 }, e2, m, 5, 100), "andere Ziele ab drei Monaten wie immer")
T.eq(D.wortSeite({ aktiv = 3 }, { id = "stichtag", s = "offen", nach = 12 }, u, 25, 100), "hw_bank_gr_w_kurs", "Paket mit 12 Monaten wie immer")

-- ------------------------------------------------------------------ Angebot: alle Teile des Vertrags
setup()
local da = schluessel(D.zeilen(1), {})
for _, art in ipairs({ "frage", "du_hast", "jahr2", "z_gerechnet", "gerechnet", "ruhig", "normal", "standard", "kopf_klein", "kopf_mittel", "kopf_gross",
    "z_pflicht", "z_waehlbar", "erlass", "z_sonst", "ausstieg", "z_pruefung", "kopf_regeln", "rt_pfand", "rt_insolvenz",
    "rt_besitz", "kopf_mut", "mut_bonus", "mut_strafe", "vertrag" }) do
    T.ok(da["hw_bank_gr_" .. art], "Angebot: " .. art)
end
sauber("Angebot")

-- ------------------------------------------------------------------ Fortschritt
setup()
T.ok(waehle("klein"), "klein")
maschine(20000, "m")
T.ok(zeile("hw_bank_gr_z_noch") ~= nil, "Restzeit"); T.eq(zeile("hw_bank_gr_z_heute"), nil, "vor der Halbzeit nicht")
monate(3)
T.ok(zeile("hw_bank_gr_z_heute") ~= nil, "ab der Halbzeit"); T.eq(zeile("hw_bank_gr_z_heute").w, "hw_bank_gr_w_nicht", "noch nicht")
T.ok(zeile("hw_bank_gr_z_sonst") ~= nil, "Strafe und Geschenk stehen da"); T.ok(zeile("hw_bank_gr_z_geschafft") ~= nil, "Geschenk")
maschine(40000, "m2"); monate(1)
T.ok(zeile("hw_bank_gr_k_maschinenNetto") ~= nil, "Kriterium")
sauber("Fortschritt")
setup()
T.ok(waehle("mittel", "acker"), "mittel")
monate(2, 1000)
T.ok(zeile("hw_bank_gr_z_bisher") ~= nil, "bisher x in n Monaten")
T.eq(zeile("hw_bank_gr_z_tempo"), nil, "nach 2 Monaten noch keine Hochrechnung")
monate(1, 1000)
T.ok(zeile("hw_bank_gr_z_tempo") ~= nil, "Hochrechnung ab 3 Monaten")
-- welche Monate zaehlen: aus den Daten
local u = { id = "einnahmen", wert = 100 }
T.eq(D.fensterZeile(u, 12), nil, "Stichtag nach 12: alles zaehlt")
T.eq(D.fensterZeile({ id = "tiere" }, 24), nil, "nur beim Einnahmenziel")
T.eq(D.fensterZeile(u, 24).text, "hw_bank_gr_z_fenster_jahr2", "Stichtag nach 24")
T.ok(string.find(HW.menu.cell(D.fensterZeile(u, 36).text), "25 bis 36", 1, true) ~= nil, "sonst die Monate")
T.ok(string.find(HW.menu.cell(D.fensterZeile(u, 24).text), "euer zweites Jahr", 1, true) ~= nil, "Text")
T.ok(string.find(HW.menu.cell("hw_bank_gr_zaehlt_vieh"), "Sammelgegenst", 1, true) ~= nil, "was nicht zaehlt")
sauber("Einnahmen")

-- ------------------------------------------------------------------ Insolvenz
darl().stand, darl().ins = "insolvent", { schuld = 9000, bezahlt = 1000, monate = 6, ein = 0 }
local z = zeile("hw_bank_gr_z_insolvenz")
T.ok(z ~= nil and z.text[1] == 30, "Restlaufzeit"); T.eq(zeile("hw_bank_gr_z_gezahlt").w[1].geld, 1000, "gezahlt")
T.ok(zeile("hw_bank_gr_z_pfaendung") ~= nil, "Freibetrag und Anteil"); sauber("Insolvenz")
darl().stand = "befreit"
T.ok(zeile("hw_bank_gr_ende_befreit") ~= nil, "schuldenfrei")
