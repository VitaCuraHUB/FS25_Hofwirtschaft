-- Startpaket: bei Tierzielen steht, was zaehlt (Alter aus den Daten, Ziegen nicht) und ab welchem Preis ein Stall zaehlt
reloadMod{}
local D = HWBank.darlehen
local n = 0
for _, def in ipairs(HWBank.PAKETE) do
    for _, k in ipairs(def.liste or {}) do
        local z = D.zaehlRegel(k)
        if k.id == "tiere" or k.id == "staelle" then
            n = n + 1
            T.ok(z ~= nil, "Regel fuer " .. D.kritName(k))
            local label, wert = HW.menu.cell(z.text), HW.menu.cell(z.w)
            T.ok(HW.menu.passt(label, "label"), "Beschriftung passt: " .. label)
            T.ok(#HW.menu.umbruch(wert, "wert") <= 2, "Wert hoechstens zwei Zeilen: " .. wert)
        else
            T.eq(z, nil, "keine Regel bei " .. k.id)
        end
    end
end
T.ok(n > 0, "Tierziele vorhanden")
local function wert(k) return HW.menu.cell(D.zaehlRegel(k).w) end
T.eq(wert({ id = "tiere", tier = { "PIG", "SHEEP" }, alter = { PIG = 6, SHEEP = 8 }, ohne = "GOAT" }),
    "Schweine ab 6, Schafe ab 8 Monaten; Ziegen nicht")
T.eq(wert({ id = "tiere", tier = { "COW" }, alter = { COW = 18 }, ohne = "GOAT" }), "Kühe ab 18 Monaten")
T.eq(HW.menu.cell({ key = "hw_bank_gr_s_tiere_PIG_SHEEP", 220 }), "220 Schweine und Schafe zusammen")
local zeilen = HW.menu.displayRows({ rows = { { c1 = "Gezählt werden", c2 = "Schweine ab 6, Schafe ab 8 Monaten; Ziegen nicht", c3 = "" } } })
T.ok(#zeilen >= 1, "Anzeigezeilen")
