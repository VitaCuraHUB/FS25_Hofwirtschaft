-- Jeder Kauf im Laden zaehlt genau einmal (Ballen, Duenger, Saatgut, Paletten), und die einmalige Korrektur
-- alter Staende, in denen Ballen doppelt standen.
loadFileFn(MOD_ROOT .. "tests/bank/gruender_attrappe.lua")
local setup, waehle, darl = Gr.setup, Gr.waehle, Gr.darl

local altName
local function fuellungen()
    g_fillTypeManager = g_fillTypeManager or {}
    altName = g_fillTypeManager.getFillTypeNameByIndex
    g_fillTypeManager.getFillTypeNameByIndex = function(_, i) return ({ "WHEAT", "FERTILIZER" })[i] or "UNKNOWN" end
end
local function palette(typ)
    return { typeName = "bigBag", spec_bigBag = {}, spec_fillUnit = { fillUnits = { { fillType = typ, fillLevel = 1000 } } } }
end
local ballenGeraet = { typeName = "multipleItemPurchase", spec_fillUnit = { fillUnits = { { fillType = 99, fillLevel = 0 } } } }

-- so wie im Spiel: erst die Buchung am Konto, dann die Meldung "Kauf abgeschlossen"
local function kauf(preis, statistik, liste, finanzart)
    Gr.buche(-preis, statistik)
    for _, fn in ipairs(HW.vehicles.zukauf) do fn(1, preis, liste, finanzart) end
end
local function stand()
    local m = HW.month()
    local b = A.von(1, st)
    return (darl().pm.zukauf or 0), (b.kosten[m] or 0), (b.ware[m] or 0)
end
local function pruefe(z, k, was)
    local z1, k1, w1 = stand()
    T.eq(z1 - z[1], k[1], was .. ": Startpaket")
    T.eq(k1 - z[2], k[2], was .. ": Bank Kosten")
    T.eq(w1 - z[3], k[3], was .. ": Bank Ware")
end
local function vor() return { stand() } end

setup()
fuellungen()
T.ok(waehle("mittel", "milch"), "Paket")
for _, e in ipairs(darl().et) do e.nach = 100 end
local v = vor(); kauf(1536, "purchaseBales", { ballenGeraet }, "PURCHASE_BALES")
pruefe(v, { 1536, 0, 1536 }, "Ballen")
v = vor(); kauf(1920, "purchaseFertilizer", { palette(2) }, "PURCHASE_FERTILIZER")
pruefe(v, { 0, 1920, 0 }, "Duenger")
v = vor(); kauf(950, "purchaseSeeds", { palette(2) }, "PURCHASE_SEEDS")
pruefe(v, { 0, 950, 0 }, "Saatgut")
v = vor(); kauf(280, "purchaseSaplings", { palette(2) }, "PURCHASE_SAPLINGS")
pruefe(v, { 0, 280, 0 }, "Setzlinge")
v = vor(); kauf(3000, "other", { palette(1), palette(1), palette(2) }, "OTHER")
pruefe(v, { 2000, 1000, 2000 }, "Palette OTHER")
v = vor(); kauf(900, "newVehiclesCost", { palette(1) }, nil)
pruefe(v, { 900, 0, 900 }, "Palette ohne Finanzart")
v = vor(); kauf(500, "newVehiclesCost", { palette(2) }, nil)
pruefe(v, { 0, 500, 0 }, "Betriebsmittel ohne Finanzart")

-- Insolvenzverfahren: jede Ausgabe genau einmal
darl().stand, darl().ins = "insolvent", { ein = 0, aus = 0 }
kauf(1536, "purchaseBales", { ballenGeraet }, "PURCHASE_BALES")
T.eq(darl().ins.aus, 1536, "Ballen im Verfahren einmal")
kauf(1920, "purchaseFertilizer", { palette(2) }, "PURCHASE_FERTILIZER")
T.eq(darl().ins.aus, 3456, "Duenger im Verfahren einmal")
kauf(100, "other", { palette(1) }, "OTHER")
T.eq(darl().ins.aus, 3556, "sonstige Palette im Verfahren einmal")
g_fillTypeManager.getFillTypeNameByIndex = altName

-- ------------------------------------------------------------------ Korrektur alter Staende
local function alterStand(o)
    setup()
    T.ok(waehle("mittel", "milch"), "Paket")
    for _, e in ipairs(darl().et) do e.nach = 100 end
    Gr.monate(o.monate or 1, 0)
    local m = HW.month()
    local d, b = darl(), A.von(1, st)
    d.q.zukauf[#d.q.zukauf] = o.zukauf
    b.ware[m - 1], b.kosten[m - 1] = o.ware or 3456, o.kosten or 10058
    d.beste = 1000
    d.q.ernte[#d.q.ernte] = 9000
    d.q.auftraege[#d.q.auftraege] = 54000
    f1.stats = { finances = { purchaseBales = 0 }, financesHistory = { { purchaseBales = -(o.ballen or 3456) } } }
    st.zukaufRein = false
    return d, b, m
end

local d, b, m = alterStand({ zukauf = 6912 })
D.zukaufReparatur(1, st)
T.eq(d.q.zukauf[#d.q.zukauf], 3456, "Startpaket: Ballen nur noch einmal")
T.eq(b.kosten[m - 1], 10058 - 3456, "Bank: Ballen nicht mehr in den Kosten")
T.eq(b.ware[m - 1], 3456, "Bank: Ware bleibt")
T.eq(d.beste, 9000 + 54000 - 3456, "bestes Jahr nachgezogen")
D.zukaufReparatur(1, st)
T.eq(d.q.zukauf[#d.q.zukauf], 3456, "nie zweimal")
T.eq(b.kosten[m - 1], 10058 - 3456, "nie zweimal (Bank)")
st.zukaufRein = false           -- Merker verloren: dazwischen hat eine aeltere Fassung gespeichert
D.zukaufReparatur(1, st)
T.eq(d.q.zukauf[#d.q.zukauf], 3456, "auch ohne Merker nicht zweimal")
T.eq(b.kosten[m - 1], 10058 - 3456, "auch ohne Merker nicht zweimal (Bank)")
Stub.save(); setup({ keepFiles = true, welt = "alt" })
T.ok(st.zukaufRein, "Merker wird gespeichert")
T.eq(st.gruend.d.q.zukauf[#st.gruend.d.q.zukauf], 3456, "Wert gespeichert")

d, b, m = alterStand({ zukauf = 3456, ware = 3456, kosten = 100 })
D.zukaufReparatur(1, st)
T.eq(d.q.zukauf[#d.q.zukauf], 3456, "nur einfach gezaehlt: nichts abziehen")
T.eq(b.kosten[m - 1], 100, "zu wenig Kosten: nichts abziehen")

d, b, m = alterStand({ zukauf = 6912 })
D.monat(1, st, m, false)
d.aktiv = d.aktiv - 1          -- ein Monat ohne Spieler: die Reihen lassen sich nicht mehr zuordnen
D.zukaufReparatur(1, st)
T.eq(d.q.zukauf[#d.q.zukauf], 6912, "nicht zuzuordnen: Startpaket bleibt")

setup()
st.zukaufRein = false
f1.stats = nil
D.zukaufReparatur(1, st)
T.ok(string.find(modLog(), "Ballen-Korrektur nicht moeglich", 1, true) ~= nil, "ohne Finanzuebersicht: nur melden")
T.ok(B.neuerHof().zukaufRein, "neue Hoefe brauchen keine Korrektur")

-- der laufende Monat (noch nicht abgeschlossen)
setup()
T.ok(waehle("mittel", "milch"), "Paket")
darl().pm.zukauf = 6912
A.von(1, st).ware[HW.month()], A.von(1, st).kosten[HW.month()] = 3456, 3456
f1.stats = { finances = { purchaseBales = -3456 }, financesHistory = {} }
st.zukaufRein = false
D.zukaufReparatur(1, st)
T.eq(darl().pm.zukauf, 3456, "laufender Monat berichtigt")
T.eq(A.von(1, st).kosten[HW.month()], 0, "Kosten berichtigt")
