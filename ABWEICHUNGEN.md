# Abweichungen vom Bauplan (Kern-Sitzung)

Bauplan: `C:\AlexGameserver\docs\HOFWIRTSCHAFT-BAUPLAN.md`, Fassung 2 vom 19.12.2026. Der Bauplan wird nicht
umgeschrieben; was der Kern anders oder zusätzlich macht, steht hier. Stand 19.12.2026, Kern 0.1.0.

## A. Entscheidungen von Alex nach dem Bauplan (gehen vor)

| Bauplan | Entscheidung vom 19.12.2026 |
|---|---|
| 3 Modul 4, B3/B7: „Das Minus auf dem Konto ist der Dispo", Rahmen = max(50.000, 10 % der Sicherheiten) | Kein automatischer Dispo. Geduldeter Überzug bis ca. 10.000 Euro zu 25 % Zins. Echter Dispo nur auf Antrag, nur bei regelmäßigen Umsätzen und positiver Entwicklung über mehrere Monate, kann abgelehnt werden, wächst nach Bewilligung mit dem Hof. Einzelheiten: `MODULE-ANLEITUNG.md` 7.1 |
| 3 Modul 4, B9: „eigene, sichtbare Regel", Pflichtanzeige „Was kann ich mir leisten?" | Prüfung nach Empfehlung, aber die genaue Regel wird dem Spieler nicht angezeigt. `MODULE-ANLEITUNG.md` 7.2 |
| 8.2 Verschleiß | nur Grundspiel plus eigener TÜV (R6) |
| 8.1 | neue Mod; öffentliches GitHub-Repo später erlaubt, jetzt nur lokal |
| 8 übrige | nach Empfehlung |

## B. Ergänzungen zum Vertrag v1 (Bauplan 4.2)

Nichts aus 4.2 fehlt oder heißt anders. Dazugekommen:

| Neu | Grund |
|---|---|
| `saveVersion` in `HW.registerModule` | `onLoad(xmlFile, key, version)` braucht eine Quelle für die Version des Abschnitts |
| `HW.include(id, datei)` | Module haben mehr als eine Datei, dürfen `modDesc.xml` aber nicht anfassen |
| `HW.setIndex(id, wert)` | 4.2 nennt nur `HW.index()` zum Lesen; V4 muss das Preisniveau setzen können |
| `HW.monthOfYear()`, `HW.yearOf()` | einheitliche Umrechnung des fortlaufenden Monats |
| `HW.codec.encode/decode` | gemeinsames Format für `encodeState`/`applyState` und Aktions-Argumente |
| `HW.settings.introEnd(baustein)` | Monat für die Einblendung „Ab Monat X gilt …" |
| `HW.money.registerKind(..., { leitplanke = "bussgeld" \| "praemie" })` | die Leitplanken aus 2.2 werden im Kern durchgesetzt statt in jedem Modul |
| `HW.money.total(farmId, jahr)` | zwei Summen „durch Hofwirtschaft" für S10 |
| `HW.plan.get/set`, `HW.menu.push/get`, `HW.vehicles.fireBought/fireSold` | Gegenstücke zu den Anmelde-Funktionen aus 4.2 |
| `opts` als fünfter Parameter von `HW.hooks.wrap` (`ensureTable`, `label`) | für die `evaluate`-Hülle; Module brauchen ihn nicht |
| viertes Ereignis `HWNoticeEvent` | Sammelzeile, wichtige Einblendung und Konsolen-Antwort brauchen einen Weg zum Client; 2.2 nennt nur drei Ereignisse |
| Kern-Zustände `core` und `menu` über `HWStateEvent` | Einstellungen/Betriebszustand bzw. Menü-Zeilen und Fälligkeiten |
| Modul-ID `probe`, IDs 1099 (Richtlinie) und 1199 (Programm) | Probe-Modul und Kern-Tests gegen den Vertrag (AP7) |

## C. Anders gelöst als im Bauplan beschrieben

| Bauplan | Kern | Grund |
|---|---|---|
| 2.2 HWHooks: Einmal-Marke `Farm.__hwWrapped` | Marke `__hwHooks` an der Zielklasse mit der ganzen Kette; derselbe Besitzer ersetzt seinen Eintrag | gleiche Wirkung, deckt beliebig viele Besitzer und Methoden ab |
| 2.2 HWHooks: „ruft bei eigenem Fehler das Original" | zusätzlich: Wirft das Original selbst, geht dessen Fehler unverändert weiter und wird nicht dem Haken angelastet | sonst würde HW Fehler von RT/BC verschlucken oder falsch melden |
| 2.2 HWAccess: Phase 2 „nach BC" | liegt BankCredit in `loadMission00Finished` noch nicht vor, wandert Phase 2 vor RedTapes `onStartMission` | Reihenfolge ist G0-abhängig (Punkt 2), beide Fälle vorbereitet |
| 2.2 HWGuard: Schutzschicht in `loadMap` | Versuch zu vier Zeitpunkten: Skript-Ladezeit, `loadMap`, Phase 2, vor `onStartMission` | G0 Punkt 2; nötig, falls RedTape vor Hofwirtschaft lädt und in seinem `loadMap` schon den Spielstand liest |
| 2.2 HWGuard | `RTPolicySystem.DESIRED_POLICY_COUNT` wird um die Zahl der aktiven HW-Richtlinien erhöht | RedTape hält genau 10 Richtlinien aktiv und hat genau 10 eigene; ohne Erhöhung würde keine HW-Richtlinie je gezogen. Der Bauplan nennt den Wert nur beim Abbau (7). Ungetestet |
| 2.2 HWGuard: Text-Hüllen für fünf Funktionen | sechs (zusätzlich `RTScheme.getDescription`) | gleicher ungeschützter Tabellenzugriff |
| 2.2 HWMoney: I18N-Hülle für `finance_<stat>` | Hülle löst zusätzlich alle `hw_…`-Schlüssel ohne Mod-Umgebung auf | RedTape ruft `g_i18n:getText(name)` ohne Mod-Umgebung; so sind Namen eigener Richtlinien/Programme überall lesbar |
| 2.2 HWMonth: Fehler im Modul | der Monat gilt trotzdem als verarbeitet | lieber eine ausgefallene als eine doppelte Buchung |
| 2.2 HWSettings: Fremd-Version nicht freigegeben | wird eine Version während der Sitzung freigegeben, heißt das Modul „aus: Neustart nötig" | `onRegister` lief nicht; ein halbes Nachholen mitten im Spiel wäre riskanter |
| 2.2 HWNet: „Nachfrage alle 10 s bis zur gleichen Revision" | der Server bestätigt gleichen Stand ausdrücklich (`_ok`), dann hört der Client auf; bei Hofwechsel fragt er neu | sonst dauerhafter Leerlauf-Verkehr |
| 2.2 HWConsole: `hwAbbau` | braucht die Bestätigung `hwAbbau ja` | Schutz vor versehentlichem Abbau |
| 2.2 HWConsole: `hwTest <fall>` | `hwTest <modul> <fall>` | der Kern muss wissen, welches Modul den Fall kennt |
| 2.1 Ordner | je Modul genau eine Stub-Datei in `modDesc.xml` (`HWRichtlinien.lua`, `HWProgramme.lua`, `HWAmt.lua`, `HWBank.lua`, `HWBetrieb.lua`), weitere per `HW.include` | Dateinamen der Module stehen vorab nicht fest |
| 4.2 `HW.settings.isOn("B3")` – Kommentar „false auch in Einführungsphase? nein" | so umgesetzt: `isOn` = Schalter, `HW.intro` getrennt | – |

## D. Noch nicht gebaut (trotz Nennung in 2.2 / 4.2)

| Teil | Stand | wartet auf |
|---|---|---|
| `HWVehicles`: Andockstelle Kauf/Verkauf, `onSpawnedVehicle`-Hülle, Leihfahrzeug-`selected` | Gerüst: Anmeldung und `checkLoanList` da, es feuert nichts | G0 Punkte 8, 9 (AP6) |
| `HWMenu`: Seite, vier Reiter, Jahresplanung, Admin-Knöpfe | Gerüst: Anmeldung und Datenweg Server → Client da, keine Seite, kein `gui/` | G0 Punkt 7 (AP5) |
| `HWConsole`: `hwMonat` | meldet „nicht umgesetzt" | Zeitraffer-Funktion des Spiels ungeprüft |
| Abbau: Client trennen, RT-Werte `OPEN_SCHEMES_PER_TIER`/Kulturförderung, `tools/pruef-abbau.ps1` | Rahmen da (`teardown` je Modul, `DESIRED_POLICY_COUNT` zurück, Zustand „abgebaut" gespeichert) | AP8 |
| Haken `RTGrantApplicationEvent.run` (geteilt, für A1) | fehlt | Modul 3 meldet den Bedarf per `KERN-WUNSCH.md` |
| Probe-Modul in der Mod selbst (AP7) | nur als Test-Attrappe `Stub.probeModule()` | AP5 |
| `tools/check-installer.ps1`, `install.ps1`, README für Spieler | fehlen | kein Release, kein GitHub-Repo in diesem Auftrag (AP30) |
| Einblendung „Hofwirtschaft läuft nur mit Schutzschicht" im Menü | Zustand reist zum Client, Anzeige fehlt | AP5 |
