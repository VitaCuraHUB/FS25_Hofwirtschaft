# G0-Ergebnis: Auswertung des Probe-Laufs

Lauf am 19.12.2026, 22:06–22:16, Probe-Welt (Kopie von Platz 9 auf Platz 10), Paket 6 + `FS25_HWProbe` 0.1.0.0,
Alex als einziger Client. Quellen: `C:\AlexMods\FS25_HWProbe\g0\server-log.txt` (125 Zeilen `[S-ded]`, von mir
gelesen) und `client-befund.md` (Zusammenfassung der Hauptsitzung aus 122 Client-Zeilen; die Client-Zeilen
selbst lagen mir nicht vor). Kein Lua-Fehler, nichts hing.

Die Probe hat nur mitgelesen. „Bestätigt" heißt hier: das Spiel verhält sich so. Die eigenen Haken der
Hofwirtschaft an denselben Stellen sind damit noch **nicht** im Spiel gelaufen – das ist Lauf T1.

## Je Frage: Befund, Entscheidung für den Kern, Folge für den Vertrag

| G | Server | Client | Entscheidung für den Kern | Folge für Module / Vertrag |
|---|---|---|---|---|
| 1 Zugriff | `FS25_RedTape` zur Skript-Ladezeit 0/20, ab `loadMap` 20/20; `FS25_BankCredit` immer 14/14 | gleich; kein Name liegt direkt global | **Positiv, kein Abbruch für Modul 1 und 2.** Zugriff über die Mod-Umgebung (`HW.access.env`). Der Rückfall „direkt global" bleibt im Code, greift aber nie. | RT-Klassen frühestens in `onRegister` (Phase 1) anfassen, nie zur Skript-Ladezeit. BC-Klassen sind immer da. |
| 2 Reihenfolge | `loadMap`: Hofwirtschaft-Platz 11, RedTape 16 von 20 → HW vor RT. In `loadMap`: `mission.RedTape`, `bankManager`, RT-MoneyTypes, `TRACKED_STATS` fehlen noch. In `loadMission00Finished` und `onStartMission` ist alles da. | gleich | Schutzschicht in `loadMap` steht, **bevor** RedTape in seinem `loadMap` den Spielstand liest. Phase 2 = `loadMission00Finished` passt. Die Rückfälle (vier Zeitpunkte, Phase 2 verschieben) bleiben für andere Pakete. | Phasen des Vertrags gelten wie beschrieben. Instanzen erst ab Phase 2 vorhanden, der Vertrag erlaubt sie ab Phase 3. |
| 3 Abonnenten | Reihenfolge = Reihenfolge des Abonnierens: Abo aus `loadMap` → RedTape (Policy, Scheme, Tax, Grant) → BankCredit (`IncomeTracker.onPeriodChanged`, `LoanService.collectAll`) → Abo aus `loadMission00Finished` | auf dem Client laufen weder RTs vier Systeme noch `collectAll`, nur `IncomeTracker.onPeriodChanged` | Monatslauf bleibt an `RTGrantSystem.periodChanged` und `LoanService.collectAll`. **`onMonth` läuft vor `onBankMonth`** (mit diesem Paket). | Darauf darf man sich in Paket 6 stützen; wer es braucht, prüft trotzdem `ctx.monat`. Auf Clients gibt es keinen Monatslauf – alles über State. |
| 4 MoneyType | `register` vergibt selbst fortlaufende IDs und zählt `LAST_ID` **nicht** hoch: RT 40–44 (zählt von Hand, `LAST_ID` 44), BC 45/46, späte Probe-Registrierung 47 | identisch: 45/46, Probe 47 | **`LAST_ID` nicht anfassen** (Schalter `BUMP_LAST_ID` entfernt). Eigene MoneyTypes in Phase 2, feste Reihenfolge (alphabetisch nach Statistik). | Nichts. Nebenbefund: BankCredit überschreibt das Feld `MoneyType.LOAN_INTEREST` des Spiels (vorher id 26, Statistik `loanInterest`) – MoneyTypes immer über die Statistik suchen (`HW.money.findType`), nie über Feldnamen. |
| 5 `changeBalance` | 46 Aufrufe | **0 Aufrufe**, auch bei Kauf, Verkauf, Monatswechsel | Buchen und Mitlesen nur auf dem Server. Haken an `Farm.changeBalance` setzt der Kern nur dort. | **Kein Modul darf erwarten, dass ein Client Buchungen sieht.** Kontostände, Summen, Fälligkeiten gehen per State zum Client. Betrifft vor allem Bank (Score, Überzug) und Amt. |
| 6 Version | `getModByName(name).version` liefert Text: RT 1.0.3.0, BC 1.1.0.1, SR 0.14.0.0 | gleich | Versionsprüfung wie gebaut. | Nichts. |
| 7 Menüseite | Dedi: kein Versuch | „Seite eingehängt ohne Fehler", Alex sieht den Reiter | **Eigene Menüseite** nach genau diesen Schritten (`HWMenuFrame.lua`). Der Rückfall „Taste plus Standarddialoge" entfällt. | Module liefern Zeilen und Aktionen über `HW.menu.registerSection`; keine eigenen GUI-Dateien. |
| 8 `table.clear(nil)` | **wirft** („table expected, got nil") | gleich | Hülle um `RTScheme.onSpawnedVehicle` legt `vehiclesToLoad` an – nur für eigene Programme (IDs ab 1001). | Modul 2: Der Fall „zweites Leihfahrzeug fehlt" ist damit im Kern abgefangen (offline getestet, im Spiel ungetestet). |
| 9 Kauf/Verkauf | Kauf: `BuyVehicleData.buy` → `BuyVehicleEvent.run` → `addVehicle` → Buchung → **`BuyVehicleData.onBought(data, fahrzeuge, 1, …)`**. Verkauf: Buchung `soldVehicles` → `SellVehicleEvent.run` → `removeVehicle` | `BuyVehicleData.buy/onBought` erzeugen dort keine Zeile. **Kauf ohne Geld: nur Dialog auf dem Client, kein `BuyVehicleEvent`.** Shop-Vorschau erzeugt Fahrzeuge mit Hof 0. | „Kauf abgeschlossen" = `BuyVehicleData.onBought` auf dem Server mit Ladezustand OK. „Verkauf" = `SellVehicleEvent.run`; Erlös = Buchungen `soldVehicles` während des Aufrufs. Hof 0 und Zuschauer-Hof werden nie gemeldet. | `HW.vehicles.onBought/onSold` feuern jetzt (nur Server). Nicht gemeldet: Leasing, Käufe über RedTape-Programme (die buchen direkt). `preis` = gezahlter Preis aus `data.price`. |
| 10 negatives Konto | kein Minus-Fall (Konto 126.948 → 91.690) | – | **Offen.** Nichts im Kern hängt daran. | Bank (Überzug nach Alex' Regel) bleibt bis zur Klärung Rechenlogik offline. |
| 11 Konsole | `g_addCheatCommands=false` | Konsole öffnet sich bei Alex **nicht** | **Alle Admin- und Testaktionen als Zeilen im Reiter „Verwaltung"** der Menüseite (nur für Admins sichtbar, der Server prüft das Recht an der Verbindung). Konsolenbefehle bleiben als Zweitweg angemeldet. | Module nennen ihre Testfälle in `tests = { "schaden", … }`; sie erscheinen automatisch als Zeile und kommen als `onAction(farmId, "test", { fall }, true)` an. |

## Nebenbefunde aus dem Server-Log

1. **Geschachtelte Buchungen beim Fahrzeugkauf.** Zu jeder Kaufbuchung (`newVehiclesCost`) laufen innerhalb
   desselben `Farm.changeBalance` weitere Buchungen mit Statistik `other`: 2,5 % des Kaufpreises und noch
   einmal 2,5 % davon (22.600 → 565 → 14,125; 42.500 → 1.062,50 → 26,56 → 0,66). Die Zeilen „Betrag NICHT
   voll gebucht" der Probe sind genau das und **kein** Hinweis auf eine Kürzung. Bei Verkauf, Wasser und
   Produktionskosten gibt es keine Zusatzbuchung. Welche Mod das bucht, ist offen (in ServerRules habe ich
   nichts gefunden; RedTape und BankCredit hängen an `changeBalance` nur zum Mitzählen). Folge: Der Hof zahlt
   beim Kauf rund 2,56 % mehr als den Shop-Preis; P8 und B9 rechnen mit `data.price`, also ohne diesen Aufschlag.
   **Frage an die Hauptsitzung: Welche Mod in Paket 6 erhebt 2,5 % auf Fahrzeugkäufe?**
2. **Kaufpreis ≠ Listenpreis.** Beim Variofex stand im Kauf `price=22600`, am Fahrzeug `price=32500`
   (Gebrauchtmarkt oder Preisregel). Für „20 % Zuschuss" zählt der gezahlte Preis.
3. **89 Abonnenten** auf `PERIOD_CHANGED`. Unkritisch, zeigt aber, wie viele Mods am Monatswechsel hängen.
4. **Zuschauer-Hof** hat hier die Nummer 14 (`farm14=0`). Der Kern filtert über `FarmManager.SPECTATOR_FARM_ID`
   (`HW.vehicles.isRealFarm`), nicht über eine feste Zahl.
5. Die Zeilen „Huelle schon vorhanden" in `loadMission00Finished` stammen von der Hülle aus `loadMap` derselben
   Sitzung. Ob Skripte beim **Neuverbinden ohne Spielneustart** neu geladen werden, hat der Lauf nicht gezeigt
   (Alex hat nicht neu verbunden). Bleibt für T1.

## Offen geblieben

| Punkt | Warum offen | Wer braucht es | Nächster Schritt |
|---|---|---|---|
| G10 negatives Konto (BC-Einzug, RT-Steuer, Shop) | kein Minus-Fall erzeugt | Modul 4 (geduldeter Überzug) | gezielter Lauf: Konto vor dem Monatswechsel unter die Kreditrate bringen; im September Steuer |
| Von ServerRules gesperrter Kauf | nicht ausprobiert | `HW.vehicles` (P8, B9) | in T1 einmal einen gesperrten Kauf versuchen; erwartet: keine Meldung „Kauf gemeldet" im Log |
| Neuverbinden ohne Spielneustart | nicht gemacht | Kern (Haken-Marke) | in T1: trennen, neu verbinden, Monatswechsel → jede Buchung genau einmal |
| 2,5 % Aufschlag beim Kauf | Quelle unbekannt | Hauptsitzung | Paket 6 durchsehen |
| Genaue Felder von `SellVehicleEvent` und `BuyVehicleData` (`vehicle`, `ownerFarmId`, `price`, `leaseVehicle`) | aus Log-Zeilen und Funktionslisten erschlossen, nicht aus dem Quelltext | `HW.vehicles` | T1: Kauf und Verkauf, im Log steht „Kauf gemeldet: Hof …, Preis …" |

## Was daraufhin im Kern gebaut wurde (Version 0.1.90, Vertrag v2)

- `HWVehicles.lua`: Andockstellen für Kauf und Verkauf, Schutz für Leihfahrzeuge.
- `HWMenu.lua` + `HWMenuFrame.lua` + `gui/`: Menüseite mit fünf Reitern, Aktionen als Zeilen, Verwaltung statt Konsole.
- `HWMonth.lua`: Zeitraffer bis zum n-ten Monatswechsel (statt Uhr stellen), mit Sicherung nach 15 Minuten.
- `HWGuard.lua` / `HWMain.lua`: Abbau mit Sicherheitsnetz (`purgeState`), fremde Werte mit Rückweg (`HW.rt.override`).
- `HWProbeModul.lua`: Probe-Modul gegen den Vertrag, nur in Testversionen aktiv.
- `tools/pruef-abbau.ps1`.
- `HWMoney.lua`: `BUMP_LAST_ID` entfernt.

Alles davon ist offline getestet (`tests/core/test_09` bis `test_11`) und **im Spiel ungetestet**.
