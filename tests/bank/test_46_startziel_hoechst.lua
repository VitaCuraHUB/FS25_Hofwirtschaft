-- Startziel-Anzeige ueber echte Monatswechsel: der Stand des Wertungsjahrs passt zu dem, was am Stichtag zaehlt; ist der
-- Stichtag vor der Hoechstdauer nicht mehr zu erreichen, zaehlen die letzten 12 gespielten Monate, und die Seite zeigt die.
loadFileFn(MOD_ROOT .. "tests/bank/gruender_attrappe.lua")

local function zeile(key)
    for _, z in ipairs(D.zeilen(1)) do
        local t = type(z.text) == "table" and z.text.key or z.text
        if t == key then return z end
    end
end

local function neu()
    Gr.setup()
    T.ok(Gr.waehle("klein"), "Paket gewaehlt")
    local d = Gr.darl()
    d.et = { { id = "stichtag", nach = 24, s = "offen", k = { { id = "einnahmen", wert = 20000 } }, geschafft = {}, verfehlt = {} } }
    d.frist = 24
    return d, d.et[1]
end

-- echter Ablauf
local d, e = neu()
Gr.monate(12, 5000)
Gr.monate(11, 1000)
local ist, _, _, n = D.anzeigeStand(1, st, d, e, e.k[1])
T.eq(n, 11, "elf Monate des Wertungsjahrs"); T.eq(ist, 11000, "Stand daraus")
Bank.einnahme(1, 1000)
T.eq(D.einnahmenLaufend(d, nil), 1000, "laufender Monat")
T.eq(ist + D.einnahmenLaufend(d, nil), 12000, "zusammen das, was gleich zaehlt")

-- Hof hat oft gefehlt: 12 gespielte Monate, aber nur noch 5 Monate bis zur Abrechnung nach Stand
d, e = neu()
Gr.monate(13, 3000)
d.start = HW.month() - (24 * B.GRUENDER_REGELN.hoechstFaktor - 5)
ist, _, _, n = D.anzeigeStand(1, st, d, e, e.k[1])
T.eq(n, nil, "kein Wertungsjahr mehr"); T.eq(ist, 36000, "die letzten 12 gespielten Monate, wie bei der Abrechnung")
T.eq(ist, D.kritStand(1, st, d, e, e.k[1]), "gleich dem gewerteten Stand")
T.eq(zeile("hw_bank_gr_z_fensterstand"), nil, "keine Zeile zum Wertungsjahr")
-- gerade noch erreichbar: 11 fehlende Monate, 11 Monate Zeit
d.start = HW.month() - (24 * B.GRUENDER_REGELN.hoechstFaktor - (24 - d.aktiv))
T.ok(zeile("hw_bank_gr_z_fensterstand") ~= nil, "Stichtag noch zu erreichen")
