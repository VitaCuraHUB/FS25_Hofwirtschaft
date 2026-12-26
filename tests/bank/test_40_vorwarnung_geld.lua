-- Bank: Erinnerungen und Nachfrist nennen, was ein Verfehlen im Monat an Raten kostet - mit denselben Rechnungen
loadFileFn(MOD_ROOT .. "tests/bank/gruender_attrappe.lua")
local setup, meldung, brief, waehle, darl, vertrag = Gr.setup, Gr.meldung, Gr.brief, Gr.waehle, Gr.darl, Gr.vertrag
local maschine, monate = Gr.maschine, Gr.monate

-- Halbzeit (Stichtag nach 12): Betrag = Strafrate (10.000 in 4 Raten)
setup()
T.ok(waehle("klein"), "klein")
darl().et[1].nach = 12
monate(6)
local z = brief("hw_bank_gr_post_erinnerung_geld")
T.ok(z ~= nil and z[1] == 6 and z[3].geld == 2500, "Brief zur Halbzeit mit Monaten und Betrag")
T.eq(D.verfehltMonat(st, darl(), darl().et[1]), 2500, "dieselbe Rechnung")
T.ok(brief("hw_bank_gr_post_erinnerung") == nil, "nicht noch der alte Brief")

-- kurz vor dem Ende, spaeter genau so gebucht
setup()
T.ok(waehle("klein"), "klein")
monate(3)
z = brief("hw_bank_gr_post_drei_geld")
T.ok(z ~= nil and z[1] == 3 and z[2].geld == 2500, "drei Monate vorher mit Betrag")
monate(3)
T.eq(darl().et[1].s, "gescheitert", "nichts gekauft")
T.eq(vertrag(2).rate, 2500, "gebucht wie angekuendigt")

-- Nachfrist: Brief und Fenster mit Betrag
setup()
T.ok(waehle("klein"), "klein"); maschine(42000, "m1")
monate(6)
T.eq(darl().et[1].s, "nachfrist", "Nachfrist")
z = brief("hw_bank_gr_post_nachfrist_geld")
T.ok(z ~= nil and z[1] == 3 and z[2].geld == 2500, "Brief mit Monaten und Betrag")
local m = meldung("hw_bank_gr_nachfrist_geld")
T.ok(m ~= nil and m[1] == 3 and m[2].geld == 2500, "Fenster mit Monaten und Betrag")
local text = HW.net.formatNotice("hw_bank_gr_nachfrist_geld", m)
T.ok(string.find(text, "3 Monate", 1, true) ~= nil and string.find(text, "500", 1, true) ~= nil, "Text baut sich: " .. text)

-- Rueckzahlplan und Zusatzrate zaehlen mit, ohne Folgen mit Raten bleibt der alte Text
setup()
T.ok(waehle("klein"), "klein")
local d, e = darl(), darl().et[1]
d.beste = 180000
e.verfehlt = { { art = "strafe", betrag = 10000, raten = 4 }, { art = "rueckzahlplan", anteil = 25, monate = 6 },
    { art = "zusatzrate", prozent = 35, freibetrag = 5000, monate = 24 } }
local f = vertrag()
local plan = HWBankBonitaet.rate(math.floor(f.rest * 0.25 + 0.5), f.zins100 / 100, 6)
T.eq(D.verfehltMonat(st, d, e), math.floor((2500 + plan + 3500) / 100 + 0.5) * 100, "Summe der drei Raten")
e.verfehlt = { { art = "zins", plus = 2 } }
T.eq(D.verfehltMonat(st, d, e), 0, "keine Raten")
monate(3)
T.ok(brief("hw_bank_gr_post_drei") ~= nil and brief("hw_bank_gr_post_drei_geld") == nil, "dann ohne Betrag")
