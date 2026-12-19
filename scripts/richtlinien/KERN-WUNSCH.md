# Wuensche des Moduls Richtlinien (rl) an den Kern

Stand 19.12.2026. Nichts davon ist selbst gebaut; das Modul laeuft ohne diese Punkte, aber mit den genannten Einschraenkungen.

1. **Bussgeld-Buchhaltung ueber alle Module (Leitplanke 25.000 je Hof und Jahr).**
   RedTapes Bussgelder laufen ueber `RTPolicySystem:WarnAndFine` (Bauplan: "Strafen ueber WarnAndFine"), nicht ueber
   `HW.money.book`. Der Kern kennt sie deshalb nicht und kann den Jahresdeckel nicht durchsetzen. Das Modul fuehrt darum
   eine eigene Jahressumme (`RL.state.bussgeld`) und kuerzt gegen `core.bussgeldMax` (einzeln) und `core.bussgeldJahrMax`
   (nur die eigenen Bussgelder). Bussgelder anderer Module (amt, pg) zaehlen dort nicht mit.
   Wunsch: `HW.money.fineRest(farmId)` (Rest bis zum Jahresdeckel) und `HW.money.fineBooked(farmId, betrag)` (Betrag
   eintragen), die jedes Modul vor/nach einem WarnAndFine ruft. Dann loescht das Modul seine eigene Summe.

2. **HU-Dienst fuer Modul btr (V1).** Bauplan: Fahrzeug nach einem Schadensereignis ist 2 Monate HU-frei; bestandene HU gibt
   10 % Rabatt auf die Maschinenbruch-Praemie. Das Modul bietet dafuer (nur Server):
   `HW.rl.huFrei(farmId, uniqueId, monate)` und `HW.rl.huBestanden(farmId, uniqueId)` (HU in den letzten 12 Monaten bestanden).
   Wunsch: Der Kern legt fest, ob btr diese beiden Funktionen direkt ruft (dann steht es im Vertrag) oder ob es einen
   Kern-Dienst `HW.vehicles.huFrei` / `HW.vehicles.huBestanden` gibt, der an `HW.rl` weiterreicht.

3. **Kern-Tests beim Zusammenfuehren.** `tests/core/test_03` und `test_06` rechnen mit leeren Modulen (ID 1002 ist Platzhalter,
   `DESIRED_POLICY_COUNT` 2 bzw. 1). Damit alle Tests auf diesem Zweig gruen bleiben, laedt `HWRichtlinien.lua` das Modul
   nicht, wenn die Marke `HW_RL_TEST_LEER` gesetzt ist; `tests/rl/stubs.lua` setzt sie in jedem Test ohne `reloadMod{ rl = true }`.
   Beim Zusammenfuehren: entweder die Kern-Tests auf `skipModules = true` stellen oder die Erwartungen anpassen und die Marke
   samt Zeile in `HWRichtlinien.lua` entfernen (die Marke ist reine Test-Hilfe und im Spiel immer ungesetzt).

4. **Einfuehrungs-Einblendung "Ab Monat X gilt ...".** Das Modul zeigt die Einfuehrungsphase der eigenen Bausteine in
   der Tabelle R1 (Spalte Schonfrist/Hinweis) und im Bericht der Richtlinie, sendet aber keine eigene Einblendung dazu.
   Falls der Kern `hw_core_einfuehrung` zentral senden soll, braucht er dafuer keinen Zutun des Moduls.

5. **Menue-Seite "Mein Hof".** Das Modul liefert den Abschnitt `rl` (Reiter `hof`) mit 14 Zeilen. Jede Zeile ist eine Tabelle
   mit `nr, id, rt, name (Textschluessel), status ("aktiv"|"nicht"|"achtung"|"aus"), warum, ausloeser, stand` (Text-Listen
   `{ schluessel, arg1, ... }`), `naechste` (fortlaufender Monat, 0 = keine), `droht` (Euro), `drohtPunkte`, `schonBis`,
   `hinweis`. Zum Anzeigen: `HW.rl.zeileText(zeile, monat)` liefert die Texte `status, warum, ausloeser, naechste,
   stand, droht, schonfrist` (Client, in der Spielsprache). Die Seite selbst baut der Kern (G7).
   Dieselbe Tabelle fuer Programme ("fuer deinen Hof nicht relevant") ist Sache von Modul pg; es kann dasselbe Zeilenformat
   und `HW.rl.zeileText` nutzen.

6. **`hwTest rl status | zweige | fahrzeuge`** ist angemeldet (`onAction(farmId, "test", {fall}, true)`) und schreibt in das Log.
   Weil die Konsole auf Alex' Client fehlt (G11), waere ein Knopf "Richtlinien-Tabelle ins Log" auf der Menue-Seite hilfreich.
