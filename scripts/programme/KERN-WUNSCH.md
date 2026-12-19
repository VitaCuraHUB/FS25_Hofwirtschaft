# Wünsche des Moduls 2 (Programme, `pg`) an den Kern

Stand 19.12.2026, gebaut gegen Kern 0.1.90 (Vertrag v2). Nichts davon ist im Spiel getestet.

## 1. PFLICHT: `HW.vehicles.buyLoan(scheme, preis)` – Kauf einer Leihmaschine

Ohne diesen Dienst lässt sich keine Leihmaschine kaufen (P1, P2, P3 – der Kauf ist die Pointe aller drei).
Das Modul ruft ihn nur auf dem Server und nur mit dem **vom Server berechneten** Preis (Client-Preise werden nie benutzt).
Fehlt die Funktion, lehnt das Modul den Kauf sauber ab („Kauf zur Zeit nicht möglich"), es wird nichts gebucht,
und loggt einmal `HW.vehicles.buyLoan fehlt im Kern`.

```lua
-- S. scheme = RedTapes aktives Programm (RTScheme) mit scheme.vehicles (Leihfahrzeuge) und scheme.farmId.
-- Liefert true  - oder false, grund   mit grund = "geld" | "sperre" | "keine_fahrzeuge" | "fehler"
function HW.vehicles.buyLoan(scheme, preis)
```

Erwartetes Verhalten (so ist es in `tests/pg/stubs.lua` als `HW.vehicles.buyLoan` nachgebaut):

1. Prüft: Hof hat mindestens `preis` Euro (sonst `false, "geld"`), `scheme.vehicles` nicht leer, kein ServerRules-Kaufverbot
   (sonst `false, "sperre"`). Bei einem Fehler wird **nichts** gebucht und nichts geändert.
2. Bucht `preis` als Fahrzeugkauf (Statistik `newVehiclesCost`, wie ein normaler Shop-Kauf; 0 Euro = Geschenk, dann keine Buchung).
3. Setzt jedes Fahrzeug auf `VehiclePropertyState.OWNED` und `setOwnerFarmId(scheme.farmId)`,
   hebt die RedTape-Ausnahme auf (`RedTape.setADSExcluded(vehicle, false)`).
4. **`scheme.vehicles = {}` und `scheme.spawnedVehicles = false`**, damit RedTapes `endScheme` die gekauften Fahrzeuge nicht löscht.
5. Beendet das Programm **nicht** – das macht das Modul danach mit `RTSchemeEndedEvent` (so bleibt die Reihenfolge in einer Hand).
6. Feuert `HW.vehicles.fireBought` **nicht** (Programm-Käufe geben keinen P8-Zuschuss; das Modul schützt sich zusätzlich selbst).

Der Preis kann bei mehreren Fahrzeugen (Drescher + Schneidwerk) auf alle verteilt werden – das Modul rechnet auf den Gesamtpreis.

## 2. Gebraucht, schon vorhanden (danke): was das Modul vom Kern nutzt

`HW.vehicles.checkLoanList` (vor jeder Annahme), `HW.vehicles.onBought/onSold` (P8), `onSpawnedVehicle`-Hülle für IDs ab 1001,
`HW.rt.override` (RedTapes eigene Kulturförderung `RTSchemes[5].availabilityProbability = 0`), `HW.money.book` mit den Arten
`pg_praemie` (Statistik `schemePayout`, Leitplanke „praemie"), `pg_rueckzahlung` (`schemePayout`, negativ), `pg_gebuehr`
(`vehicleRunningCost`), `HW.due`, `HW.report`, `HW.plan`, `tests = {…}`, `HW.menu`-Zeilen mit Aktion.

## 3. Wünsche, nichts Dringendes

| Wunsch | Warum |
|---|---|
| `HW.notify`-Argumente, die mit `hw_` oder `fillType_` beginnen, beim Client übersetzen; Geldbeträge als `{ geld = n }` | Meldungen wie „Kultur des Jahres: Weizen" und „Prämie 6.000 €" kommen heute als fertiger Text in der Sprache des **Servers**. Die Menüzellen sind bereits sprachneutral (Vertrag v2). |
| `HW.menu.collect`: Abschnitte ohne Zeilen und ohne Aktionen nicht ausliefern | Das Modul meldet seinen Abschnitt „Programme" deshalb erst an, wenn es etwas zu zeigen gibt (`PG.menueAnmelden`). `tests/core/test_08_netz.lua:161` (`m.sections[1]`) und `test_10_menue.lua:53` („leerer Reiter") würden sonst von einem leeren Abschnitt gebrochen. |
| Einspielverfahren: `leihliste.xml` mit nach `…\modSettings\FS25_Hofwirtschaft\` kopieren | Das Modul liest die Leihliste dort (nur Server). Erzeugt wird sie mit `scripts\hub\leihliste.ps1` (Hauptrepo, neue Datei, nicht committet). Ohne die Datei ruhen P1/P2 (und die Maschinen von P3), alles andere läuft. |

## 4. Hinweise für die Integration

* Mit dem Zweig `modul/pg` laufen **alle** Tests grün (1429 Prüfungen, `tests\run.py` ohne Ordner), `build.ps1 -NurPruefen` ebenfalls.
  Die Kern-Tests `test_08_netz.lua:161` und `test_10_menue.lua:53` bleiben nur grün, weil der Menü-Abschnitt „Programme" erst bei
  Bedarf angemeldet wird (siehe Wunsch oben). Sobald mehrere Module Abschnitte anmelden, brechen diese beiden Tests von selbst –
  dann bitte auf Schlüssel statt `sections[1]` bzw. „Reiter ohne Zeilen" umstellen.
* Belegt von Modul 2 sind die IDs 1101–1108, 1140–1142, 1160, 1161, 1171, 1172 (15 RedTape-Programme; P8 hat keinen RedTape-Eintrag).
  Frei und vom Kern als Platzhalter geführt: 1109–1139, 1143–1159, 1162–1170.
* `tests/pg/stubs.lua` erweitert die RedTape-Attrappe **nur**, wenn ein Test `reloadMod{ pg = true, … }` ruft. Kern-Tests bleiben unberührt.
* Einstellungen (alle in `hofwirtschaft.xml` unter den Bausteinen P1, P2, P3, P4, P8, P9, P11): Tabelle `PG.EINSTELLUNGEN` in `PGProgramme.lua`.
