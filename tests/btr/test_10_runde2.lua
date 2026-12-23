-- Runde 2: A7 glatte Betraege, A8 Erneuerung bei Monatszahlung, C7 Tabelle, C8 Preise je Wahl, A4 wichtig
local function neu()
    reloadMod{}
    Stub.start()
    Stub.einfuehrungAus()
    HW.settings.setOn("V4", false)
    HW.settings.set("V1", "ereignisChance", 0)
    Stub.fuhrpark()
end
local function zeile(rows, key)
    for _, r in ipairs(rows) do if r[1] == key or r.textKey == key then return r end end
end

neu()
T.eq(HW.glatt(1229), 1250, "A7 auf 50"); T.eq(HW.glatt(3072), 3050, "A7 auf 50 ab")
T.eq(HW.glatt(10240), 10000, "A7 auf 500"); T.eq(HW.glatt(40960), 41000, "A7 auf 500 auf"); T.eq(HW.glatt(512), 510, "A7 auf 10")
T.eq(HW.preis(40000, 1.024), 41000, "Preisniveau glatt"); T.eq(HW.preis(333, 1), 333, "ohne Teuerung unveraendert")
T.eq(BtrCalc.selbstbehalt("basis", { selbstbehaltBasis = 500 }, 1.024), 510, "Selbstbehalt glatt")
HW.setIndex("btr", 1.024)
T.ok(string.find(HW.menu.cell(HWBtr.versicherungText()), "510 EUR", 1, true) ~= nil, "Anzeige nimmt denselben Betrag")

-- A8: monatlich zeigt "Was steht an?" nur die Rate
neu()
HW.plan.set(1, "btr_versicherung", "basis"); Stub.nextMonth(1)
local function erneuerung()
    for _, r in ipairs(HWBtr.Vers.faellig(1)) do
        if string.sub(r.text, 1, 22) == "hw_btr_due_erneuerung" or string.sub(r.text, 1, 21) == "hw_btr_due_erneuerung" then return r end
    end
end
local jahr = HWBtr.Vers.praemie(1, "basis", 1)
local r = erneuerung()
T.eq(r.text, "hw_btr_due_erneuerung_monatlich", "Text nennt die Monatsrate")
T.eq(r.betrag, -BtrCalc.rund(jahr / 12), "nur der Monatsbetrag")
-- was wirklich gebucht wird: genau dieser Betrag im Erneuerungsmonat
local farm = g_farmManager:getFarmById(1)
while HW.month() < r.monat - 1 do Stub.nextMonth(1) end
local vorher = farm.money
Stub.nextMonth(1)
T.eq(vorher - farm.money, -r.betrag, "gebucht wie angekuendigt")
-- jaehrlich: ganzer Beitrag mit Nachlass
neu()
HW.plan.set(1, "btr_zahlweise", "jaehrlich"); HW.plan.set(1, "btr_versicherung", "basis"); Stub.nextMonth(1)
r = erneuerung()
T.eq(r.betrag, -BtrCalc.skonto(HWBtr.Vers.praemie(1, "basis", 1), 3), "jaehrlich: Beitrag nach Skonto")

-- C7: Versicherung als Tabelle, Titel ohne Pacht
neu()
HW.plan.set(1, "btr_versicherung", "basis"); Stub.nextMonth(1)
local rows = HWBtr.Menu.bankRows(1)
for _, key in ipairs({ "hw_btr_l_beitrag", "hw_btr_l_zahlweise", "hw_btr_l_bis", "hw_btr_l_sf", "hw_btr_l_unwetter" }) do
    local z = zeile(rows, key)
    T.ok(z ~= nil and z[2] ~= nil and z[2] ~= "", "Tabellenzeile " .. key)
end
local function titel()
    for _, s in ipairs(HW.menu.collect(1)) do if s.key == "btr:vertraege" then return s.titel end end
end
HW.settings.setOn("V3", false)
T.eq(titel(), "hw_btr_titel_versicherung", "ohne Pacht heisst die Seite Versicherung")

-- C8: Jahrespreis je Moeglichkeit
local def = HW.plan.entries.btr_versicherung
T.eq(def.optionWert(1, "basis").geld, HWBtr.Vers.praemie(1, "basis"), "Preis Basis")
T.eq(def.optionWert(1, "keine").geld, 0, "Preis keine")

-- A4: Unwetter sofort als wichtige Meldung
neu()
local gesendet = {}
local notifyTo = HW.notifyTo
HW.notifyTo = function(c, f, stufe, key) gesendet[#gesendet + 1] = stufe .. ":" .. key return true end
HWBtr.Vers.rng = function() return 0 end
HWBtr.Vers.ausfuehren(1, "maschine", HW.month(), {})
T.eq(gesendet[1], "wichtig:hw_btr_schaden_masch_ohne", "Maschinenschaden sofort wichtig (ausserhalb des Monatslaufs)")
HW.notifyTo = notifyTo

-- Beschriftungen der Tabelle haben keinen offenen Platzhalter
for name, text in pairs(g_i18n.texts["FS25_Hofwirtschaft"]) do
    if string.sub(name, 1, 9) == "hw_btr_l_" then T.ok(string.find(text, "%s", 1, true) == nil, "Beschriftung " .. name) end
end
for _, r in ipairs(HWBtr.Menu.bankRows(1)) do
    if r[1] ~= nil then T.ok(string.sub(r[1], 1, 10) ~= "hw_btr_row", "Tabellenzeile mit Beschriftung: " .. r[1]) end
end
