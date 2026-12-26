-- Bank: eine geschenkte Maschine (Fund aus dem Auftragsbuch) zaehlt nicht fuer das Startpaket, sonst aendert sich nichts.
loadFileFn(MOD_ROOT .. "tests/bank/gruender_attrappe.lua")
local setup, waehle, darl, maschine = Gr.setup, Gr.waehle, Gr.darl, Gr.maschine

local function wert() return (D.messen(1, st, darl() or { q = {} }, { id = "maschinenNetto" }, 1, false)) end

setup()
VehiclePropertyState = VehiclePropertyState or { OWNED = 1 }
T.ok(waehle("klein"), "klein")
maschine(30000, "eigen")
maschine(80000, "geschenkt")
T.eq(wert(), 110000, "ohne Merker zaehlt alles")
T.ok(B.geschenk(1, "geschenkt"), "Merker gesetzt")
T.eq(wert(), 30000, "Geschenk zaehlt nicht")
local _, abzug = D.maschinen(1, st)
T.eq(abzug, 0, "kein Abzug")
st.fz = { { id = 1, uid = "geschenkt", rest = 50000 } }
T.eq(wert(), 30000, "auch eine Restschuld darauf aendert nichts")
st.fz = {}

-- fremder Hof, unbekannter Hof, ohne Kennung: nichts passiert
T.eq(B.geschenk(1, nil), false, "ohne Kennung")
T.eq(B.geschenk(99, "eigen"), false, "unbekannter Hof")
T.eq(wert(), 30000, "unveraendert")

-- ein Hof ohne Startpaket-Zeit (alter Stand) braucht den Merker nicht
local gruend = st.gruend
st.gruend = nil
T.eq(B.geschenk(1, "eigen"), false, "ohne Gruenderzeit")
st.gruend = gruend

-- keine Geldbuchung, keine Meldung an die Bank
local vorher = g_farmManager:getFarmById(1).money
B.geschenk(1, "eigen2")
T.eq(g_farmManager:getFarmById(1).money, vorher, "kein Geld")

-- Speichern und Laden
Stub.save(); setup({ keepFiles = true, welt = "alt" })
maschine(30000, "eigen")
maschine(80000, "geschenkt")
T.eq(st.gruend.geschenk.geschenkt, true, "Merker gespeichert")
T.eq(wert(), 30000, "nach dem Laden gleich")
