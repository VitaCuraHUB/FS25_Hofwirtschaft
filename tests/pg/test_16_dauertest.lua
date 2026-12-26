-- Dauertest: 0,5 Stunden je Monat; laufende Tests bekommen den niedrigeren Wert; Anzeige in Minuten
reloadMod{ pg = true, afterCore = Stub.pgAfterCore }
Stub.start()
T.eq(PG.cfg("P2", "stundenJeMonat"), 0.5, "Vorgabe 30 Minuten")
local alt = { props = { stunden = "4", monate = "2" } }
T.eq(PG.p2Soll(alt, 2), 1, "laufender Test mit 4 Stunden: jetzt 1")
T.eq(PG.p2Soll({ props = { stunden = "0.5" } }, 2), 0.5, "gespeichert niedriger: bleibt")
T.ok(PG.p2Fertig(alt, 1, 2) and not PG.p2Fertig(alt, 0.9, 2), "Erfuellung nach dem niedrigeren Soll")
T.eq(HW.menu.cell(PG.dauerZelle(0.5)), "30 Minuten", "unter einer Stunde in Minuten")
T.eq(HW.menu.cell(PG.dauerZelle(1)), "1 Stunde", "eine Stunde")
T.eq(HW.menu.cell(PG.standZelle(0.2, 0.5)), "12 von 30 Minuten", "Stand in Minuten")
T.eq(HW.menu.cell(PG.standZelle(1.3, 4)), "1,3 von 4 Stunden", "Stand in Stunden")
