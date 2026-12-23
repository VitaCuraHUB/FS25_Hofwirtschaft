-- Runde 2: A9 (HU-Termin wie auf der Seite), B1 (Einzahl/Mehrzahl), B4 (Geld als Betrag)
reloadMod{ rl = true }
Stub.start()
T.eq(HW.menu.cell(HW.anzahl(1, "hw_rl_n_maschine_1", "hw_rl_n_maschinen")), "1 Maschine", "Einzahl")
T.eq(HW.rl.text({ "hw_rl_n_r6_bussgeld", HW.anzahl(1, "hw_rl_n_maschine_1", "hw_rl_n_maschinen"), { geld = 500 } }),
    "Bußgeld Hauptuntersuchung: 1 Maschine, zusammen 500 EUR", "Zellen auch in Richtlinien-Texten")
T.ok(string.find(HW.rl.drohtText({ droht = 250 }), "250 EUR", 1, true) ~= nil, "Droht als Geldbetrag")
T.ok(string.find(HW.rl.text({ "hw_rl_a_maschinen", { geld = 20000 } }), "20000 EUR", 1, true) ~= nil, "Neupreis als Geldbetrag")

-- A9: im Pruefmonat ist der naechste Termin in 12 Monaten, nicht beim naechsten Monatswechsel
local messung = HW.rl.daten.messung
HW.rl.daten.messung = function() return { ackerHa = 0, fahrzeuge = { { uid = "a", preis = 100000, schaden = 0 } }, tiere = 0, felder = {}, monat = HW.month() } end
local gilt = HW.rl.calc.zweigGilt
HW.rl.calc.zweigGilt = function() return true end
local monat = HW.month
for _, fall in ipairs({ { 14, 26 }, { 13, 14 } }) do       -- 14 = Februar (Pruefmonat), 13 = Januar
    HW.month = function() return fall[1] end
    local termin
    for _, r in ipairs(HW.due.collect(1)) do if r.text == HW.rl.t("hw_rl_due_r6") then termin = r.monat end end
    T.eq(termin, fall[2], "HU-Termin in Monat " .. fall[1])
end
HW.month, HW.rl.daten.messung, HW.rl.calc.zweigGilt = monat, messung, gilt

-- HU: ausserhalb der Pruefzeit steht da, was droht, ohne dass die Seite warnt
do
    local C = HW.rl.calc
    local p = { schadenProzent = 50, minPreis = 20000, pruefmonat = 2, bussgeldProzent = 1, bussgeldMin = 250, bussgeldMax = 2500 }
    local m = { fahrzeuge = { { uid = "a", preis = 100000, schaden = 0.9 }, { uid = "b", preis = 100000, schaden = 0 } }, monat = 18 }
    local def
    for _, d in ipairs(HW.rl.katalog) do if d.art == "r6" then def = d end end
    T.ok(def ~= nil, "HU-Definition gefunden")
    local z = C.zeile(def, m, { R6 = p }, {})
    T.ok(z.droht > 0, "Juni: es droht ein Bussgeld (" .. tostring(z.droht) .. ")"); T.eq(z.status, "aktiv", "Juni: keine Warnung")
    m.monat = 14
    z = C.zeile(def, m, { R6 = p }, {})
    T.ok(z.droht > 0, "Februar: es droht ein Bussgeld"); T.eq(z.status, "achtung", "Februar: Warnung")
end
