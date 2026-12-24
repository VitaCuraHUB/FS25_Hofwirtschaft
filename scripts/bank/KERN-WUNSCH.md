# Wünsche des Bank-Moduls an den Kern

Stand 19.12.2026, Zweig `modul/bank`, gegen Vertrag v1 (Kern 0.1.0). Nichts davon hat das Modul selbst gebaut.

## 1. Kern-Tests laufen nicht mehr grün, sobald ein echtes Modul geladen ist (blockiert „alle Tests grün")

`tests/run.py bank` ist grün (7 Dateien). `tests/run.py` ohne Ordner zeigt Fehler in drei **Kern**-Tests, sobald
`HWBank.lua` gefüllt ist – nicht wegen eines Fehlers, sondern weil die Tests ein leeres Modul voraussetzen:

| Kern-Test | Annahme | was das Bank-Modul tut |
|---|---|---|
| `test_04_monat.lua` (Summe, Posten, Kontostand) | am Monatswechsel bucht nur das Probe-Modul | bucht Guthabenzins (B4) |
| `test_05_geld.lua` (Einnahmen durch Hofwirtschaft) | Jahressumme enthält nur Probe-Buchungen | Guthabenzins zählt in `HW.money.total` mit |
| `test_08_netz.lua` (Zahl der Ereignisse, `_ok`, `m.sections[1]`) | es gibt nur die Zustände `core` und `probe` und nur den Menü-Abschnitt des Probe-Moduls | sendet Zustand `bank` je Hof, schiebt das Menü, meldet zwei Abschnitte an |

Wunsch: Kern-Tests mit `skipModules = true` laufen lassen (die Option gibt es in `tests/run.py` schon) oder robust
gegen fremde Zustände und Abschnitte machen. Gegenprobe der Bank-Sitzung: Mit erzwungenem `skipModules` für
`tests/core` sind alle Kern-Tests grün, auch mit `tests/bank/stubs.lua` (die Datei wird für alle Tests geladen).

## 2. Menü (AP5)

- **Aktionen mit Eingabe.** `fahrzeugkredit` braucht `{ betrag, jahre }`, `festgeld_neu` braucht
  `{ betrag, laufzeit }`. Ohne Eingabefeld sind nur die Knöpfe `festgeld_3/_6/_12` (legen je 25.000 an) und
  `dispo_antrag` bedienbar; der Fahrzeugkredit bleibt bis dahin ohne Bedienweg.
- **Zeilenformat** des Bank-Moduls: `{ text = "hw_bank_…", a, b, c, stil }`. `text` ist ein Textschlüssel mit
  `%s` für `a`, `b`, `c`. Platzhalter als **Zahl** = Geldbetrag in ganzen Euro (Client formatiert), als **Text**
  = wird eingesetzt; beginnt er mit `hw_`, ist er selbst ein Textschlüssel. `stil` = `ok` / `warn` / `rot`.
- **Antwort der Bank.** Jede Aktion legt einen Textschlüssel in den Zustand (Zeile `hw_bank_row_antwort`). Schön
  wäre eine neutrale Sofort-Meldung an den Auslöser (Stufe z. B. `antwort`, nicht rot) – `wichtig` ist dafür zu
  laut und laut Bauplan nur für Mahnung, Frist usw. gedacht.
- **Beträge in Meldungen.** `HW.notify(…, "wichtig", key, …)` formatiert keine Zahlen; das Modul schickt Beträge
  deshalb als fertigen Text mit Tausenderpunkten („12.340") und der Text ergänzt „€". Besser: Geld-Platzhalter
  auf dem Client mit `g_i18n:formatMoney`.
- **Jahresplanung.** Eintrag `bank_festgeld` mit `verlaengern` / `auslaufen` ist angemeldet; Texte
  `hw_bank_plan_festgeld`, `hw_bank_plan_verlaengern`, `hw_bank_plan_auslaufen` liegen bereit.
- **Admin-Knöpfe.** Die Konsole ist auf Alex' Client aus (G11). Für die Abnahme braucht es zwei Knöpfe:
  `test` mit `{ "g10" }` und `test` mit `{ "status" }` (nur Admin), dazu `hwTest bank selbst`.

## 3. Kauf und Verkauf (AP6)

- B9 hängt an `HW.vehicles.onBought(farmId, vehicle, preis)` und `onSold(farmId, vehicle, erloes)`. Solange die
  nicht feuern, bleibt jede Finanzierungszusage ungebunden und wird nach einem Monat ein normaler Hofkredit.
- Erwartet: `vehicle.uniqueId` oder `vehicle:getUniqueId()`, Name über `getFullName()`; `preis`/`erloes` in Euro;
  Vorschau-Fahrzeuge (Hof 0, G0 Punkt 9) kommen gar nicht erst an (das Modul filtert Hof 0 zusätzlich).
  `onSold` nach der Gutschrift des Erlöses.
- **Finanzieren im Laden.** Der Kauf ohne Geld scheitert schon im Client-Dialog (G0 Punkt 9). Deshalb zahlt die
  Zusage sofort aus und der Spieler kauft danach. Ein Knopf „Finanzieren" im Laden, der
  `HW.net.sendAction("bank", "fahrzeugkredit", { betrag = <Preis>, jahre = … })` schickt, wäre der bequemere Weg.

## 4. Negatives Konto (G10 offen)

- Das Modul geht davon aus, dass BankCredits Einzug, RedTapes Steuer und laufende Kosten das Konto ins Minus
  buchen können; dann greifen Überzug, Sollzins und Mahnleiter. Kann das Konto **nicht** negativ werden, bleiben
  B3 und B7 einfach ohne Wirkung (nichts bricht), und der Überzug braucht den Rückfall aus Bauplan Abschnitt 9
  (BankCredit-Linie) – der ist nicht gebaut.
- Messen: Aktion `test` `{ "g10" }` (Admin, **nur auf der Kopie** – die Probebuchung landet in den Jahressummen)
  bucht den Kontostand plus 500 ab, liest den Stand, bucht zurück und schreibt das Ergebnis ins Log. Zusätzlich
  loggt der Monatslauf einmal `G10: Hof … hat am Monatswechsel einen negativen Kontostand`.
- **Kaufen im Dispo.** Ein bewilligter Dispo hilft nur gegen Zinsen und Mahnung; der Laden lässt Käufe ohne
  Guthaben vermutlich nicht zu (Client-Prüfung). Soll man im Dispo-Rahmen kaufen können, braucht es einen
  Kern-Haken an der Kauf-Prüfung des Ladens.

## 5. Fälligkeiten (`HW.due`)

- Konvention, mit der B12 und die Ampel rechnen: `monat` = Monat, **an dessen Monatswechsel** gebucht wird
  („diesen Monat fällig" = `HW.month() + 1`), `betrag` negativ = Abfluss, `text` = Textschlüssel. Bitte für alle
  Module festschreiben.
- **Steuerzeile.** Das Bank-Modul liefert RedTapes offenen Bescheid selbst als Fälligkeit
  (`hw_bank_due_steuer`, nur lesend aus `rt.TaxSystem.taxStatements`) und warnt einen Monat vorher. Liefert das
  Amt-Modul dieselbe Zeile, bitte eine der beiden streichen.

## 6. Kleinigkeiten

- BankCredits Assistent zeigt bei Ablehnung durch Kreditsperre oder Haushaltsprüfung nur seinen allgemeinen
  Text „abgelehnt" (`bank_wizard_warn_refused`). Das passt zu „Regel nicht anzeigen"; eine Zeile „Warum?" bräuchte
  einen Kern-Haken an `I18N.getText` oder am Assistenten.
- Mit Zinsvorteil aus der Zahlungshistorie zeigt der Assistent den Risikoaufschlag als „+-0.50%" (fester
  Formatstring in `TakeLoanWizard.lua`). Nur Kosmetik.
- Alle Einstellungen reisen im Zustand `core` zum Client, also auch `B9|quote`. Das ist nötig (der Client rechnet
  die Zusage mit), sie steht aber in keiner Zeile, keinem Text und nicht im Menü-Zustand.

## Nach 1.0.0: zwei Huellen um das Menue (zum Zusammenfuehren)

Die Bank huellt `HW.menu.entries` (Hofkredit-Knoepfe grau fuer Nicht-Hofleiter) und `HW.menu.confirmText`
(Zinsertrag in der Festgeld-Rueckfrage). Sauberer waere im Kern: je Aktion ein Recht "Hofleiter" mit eigenem Grund und
eine `folge`, die die getroffene Wahl bekommt. Ebenso `HW.vehicles.vorschussBetrag(farmId)` statt `vorschussExport`.
