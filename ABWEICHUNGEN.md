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

## D. Nach dem G0-Lauf gebaut (Kern 0.1.90, Vertrag v2) und was noch fehlt

Gebaut (offline getestet, im Spiel ungetestet): `HWVehicles` (Kauf abgeschlossen, Verkauf, Leihfahrzeug-Schutz),
Menüseite mit Verwaltung statt Konsole, Zeitraffer, Abbau mit Sicherheitsnetz und `tools/pruef-abbau.ps1`,
Probe-Modul. Einzelheiten und Begründungen: `G0-ERGEBNIS.md`.

| Bauplan | Kern | Grund |
|---|---|---|
| 2.2 HWMenu: vier Reiter, Admin als Unterpunkt | fünf Reiter, der fünfte „Verwaltung" nur für Admins; eine Liste mit drei Spalten und Knopfleiste statt eigener Knöpfe je Zeile | kleinste Seite, die sich ohne Spieltest verantworten lässt; die Einhänge-Schritte sind die aus dem G0-Lauf |
| 2.2 HWConsole / 5 Zeitraffer: `hwMonat n` „treibt die Spielzeit" | Zeitraffer über das Spieltempo bis zum n-ten Monatswechsel, Sicherung nach 15 Minuten | keine Uhr stellen: alle Mods erleben echte Stunden- und Monatswechsel |
| 2.2 HWVehicles: `onSpawnedVehicle`-Hülle für alle Programme | nur für eigene Programme (IDs ab 1001) | RedTapes eigene Programme sollen sich nicht anders verhalten als ohne Hofwirtschaft |
| 7 Abbau: „der Client wird getrennt" | kein Zwangstrennen; die Antwort fordert zum Speichern und Neuverbinden auf | eine sichere Funktion zum Trennen ist ungeprüft |
| 7 Abbau: Kern setzt `OPEN_SCHEMES_PER_TIER` und Kulturförderung zurück | allgemein: alles, was über `HW.rt.override` geändert wurde, plus `DESIRED_POLICY_COUNT` | der Kern ändert selbst nur die Sollzahl; den Rest ändern Module über `override` |
| 4.2 `HW.API = 1` | `HW.API = 2` | Ergänzungen nach G0, siehe `MODULE-ANLEITUNG.md` Abschnitt 8 |
| Kern-Sitzung: „Probe-Modul" | `scripts/core/HWProbeModul.lua`, meldet sich nur in Testversionen (0.x.9y) an | in normalen Versionen bleiben 1099/1199 Platzhalter |

Noch nicht gebaut:

| Teil | wartet auf |
|---|---|
| Haken `RTGrantApplicationEvent.run` (geteilt, für A1) | `KERN-WUNSCH.md` von Modul 3 |
| Jahresplanung als eigene Januar-Seite mit Steuerprognose und Wirtschaftsnachricht | Module 3 und 5; bisher Zeilen im Reiter „Jahr" |
| Ampel „Kontostand reicht für 3 Monate", „Diesen Monat fällig / Nächste 3 Monate" getrennt | Modul 4 (B12); bisher eine Fälligkeitsliste in der Übersicht |
| `install.ps1` für Spieler, `tools/check-installer.ps1` für die Mod selbst | erstes echtes Release (AP30) |
| eigenes Icon | Platzhalter ist das Auftragsketten-Icon |

## E. Zusammenführen der Module (0.2.90, Vertrag v3)

| Bauplan | Umsetzung | Grund |
|---|---|---|
| 4.4 „je Modul einzeln nach main, danach Testlauf im Spiel mit nur diesem Modul" | alle fünf Module einzeln zusammengeführt, nach jedem alle Offline-Tests; **ein** gemeinsamer Spieltest mit Modul-Schaltern | Auftrag der Hauptsitzung; jedes Modul ist per Einstellung einzeln abschaltbar |
| 4.2 Querabhängigkeiten „nur über Kern-Dienste (`HW.report`/State)" | eigene Dienste `HW.facts`, `HW.dunning`, `HW.tuev`, gemeinsamer Bußgeld-Deckel, `HW.money.onCharge`, `HW.vehicles.buyLoan` | Kern-Wünsche aller fünf Module; State reist nur zum Client, nicht zwischen Modulen |
| 2.2 Meldungen: zwei Stufen | drei Stufen (`sammel` still, `hinweis` ruhig, `wichtig`) | Antworten und die Januar-Nachricht sollen nicht rot erscheinen |
| 3 Modul 4: „Was kann ich mir leisten?" / Zahleneingabe | Auswahl fester Werte über den Auswahldialog des Spiels | einfacher für Nicht-Techniker, Dialog ist auf diesem Server erprobt (ServerRules) |
| 3 Modul 1: Pluspunkte 20–50 | R3 und R6 auf 50 gesetzt | Empfehlung der Modul-Sitzung |
| 3 Modul 3 / 7 Abbau | `teardown` des Amts erstattet offene Vorauszahlungen | Entscheidung Alex 19.12.2026 |
| – | `tests/run.py` lädt je Testordner nur Kern + eigenes Modul | Module störten sich in den Tests gegenseitig (Buchungen, Menü-Abschnitte, Attrappen) |

Nicht erfüllte Kern-Wünsche: Knopf „Finanzieren" im Laden und Kaufen im Dispo-Rahmen (Bank), Grund einer Ablehnung in
RedTapes Ereignisprotokoll (Amt), zentrale Einblendung „Ab Monat X gilt …" (rl), Prüfung des ServerRules-Kaufverbots
beim Leihmaschinen-Kauf (pg). Alle stehen in `ENTSCHEIDUNGEN-OFFEN.md` oder in den `KERN-WUNSCH.md` der Module.

## F. Alex' Antworten vom 19.12.2026 (0.2.91)

| Bauplan | Umsetzung |
|---|---|
| 3 Modul 5, V1: Versicherung je Kalenderjahr, Einstieg anteilig | Vertrag läuft immer zwölf Monate ab Beginn (volle Jahresprämie), Kündigung oder Wechsel nur zum Laufzeitende mit Frist (`V1|kuendigungsfrist`, 1 Monat), sonst Verlängerung um ein Jahr; keine Erstattung |
| 3 Modul 5, V3 Feldpacht | Baustein V3 startet ausgeschaltet (`bausteineAus` in der Moduldefinition, neu im Kern); FieldLeasing kommt nicht ins Paket |
| 3 Modul 3, S9: zwei Stufen (ohne / mit) | drei Wahlmöglichkeiten: ohne, Steuerberater (2.500 €, 5 %), Steuerkanzlei (6.000 €, 10 %); Bestellung nur ausdrücklich |
| 3 Modul 1, R2 Düngeobergrenze | Alex: „Düngegrenze weglassen" – Baustein R2 startet ausgeschaltet (0.2.92); ID 1002 bleibt registriert mit Wahrscheinlichkeit 0, keine Zeile in „Mein Hof" |

## G. Neue Oberfläche und Fahrzeugfinanzierung (0.3.90 / 0.3.91, Vorgaben Alex 20.12.2026)

| Bauplan | Umsetzung |
|---|---|
| 2.2 HWMenu: eine Seite mit Reitern | Aufbau wie RedTapes Seite: Reiterleiste mit Pfeilen, Kontostand, Liste links, Detailfeld rechts, Aktionen in der Fußleiste; steht vor den Einstellungen. Module liefern weiter nur Zeilen und Aktionen. |
| 3 Modul 4, B9: Fahrzeugkredit = BankCredit-Kredit mit Markierung, Auszahlung aufs Konto | Eigene Finanzierung der Hofwirtschaft (`scripts/bank/BankFinanz.lua`): Knopf „Finanzieren" im Kauffenster, die Bank bezahlt den Händler (vom Konto nur Anzahlung und Raten), Zins aus Anzahlung, Laufzeit und Zahlungshistorie, Sondertilgung, Ablösen, Verkauf nur mit Deckung der Restsumme. Der frühere Weg ist aus dem Menü genommen, sein Code liegt noch in `BankAktionen.lua`. |
| 2.2 HWVehicles | neue Kern-Dienste `HW.vehicles.priceOf`, `deliver` (Bereitstellen am Händler wie RedTapes Leihfahrzeuge), `setSellCheck`, `identify`, `find`; `HW.shop.setProvider` für den Knopf im Kauffenster |
| – | `HWShopProbe.lua` (Mitlesen im Laden, nur Log) gab es in 0.3.91/0.3.92; seit 0.3.93 entfernt |
| – (0.3.92) | Finanzieren als ein Fenster (`gui/HWFinanzDialog.xml`) mit Auswahlfeldern für Anzahlung und Laufzeit; die zwei Auswahllisten bleiben nur als Rückfall, wenn das Fenster nicht lädt (WARNUNG im Client-Log). Bestätigungsfenster vor dem Verkauf eines finanzierten Fahrzeugs über eine Hülle am Senden des Verkaufsereignisses (`HW.vehicles.setSellConfirm`). |
| – (0.3.93) | Menüseite: Themen-Blöcke in der linken Liste (`gruppe`), Umbruch langer Texte im Kern (`HW.menu.wrap`, `displayRows`), Reiter „Jahr" heißt „Hofmanagement", eigenes Menü-Symbol `images/menuIcon.dds`; Planungs-Einträge dürfen eine `beschreibung` tragen (Text oder Funktion) |
| – (0.3.93) | Bank-Reiter in fünf Abschnitte geteilt (Konto und Dispo, Zahlungshistorie, Festgeld, Hofkredite, Fahrzeugfinanzierungen); Festgeld nur noch über „Betrag und Laufzeit wählen" |
| – (0.3.93) | Steuer-Haken bei RedTape: BankCredits Statistik `bankLoanPrincipal` (Tilgung) wird ohne Warnzeile übergangen; gerechnet hat RedTape damit auch vorher nichts |
| – (0.3.94) | Durchsicht der Finanzierung (dist/durchsicht-finanzierung.md): `onAction` bekommt als fünften Wert die Verbindung; neue Kern-Dienste `HW.net.hasPermission`, `HW.vehicles.rulesAllow` (liest ServerRules nur), `sellMultiplier`, `sellEstimate`, `objectId`, `configOk`, strenge Preisberechnung `priceOf(xml, cfg, true)`; Modul-Callback `onMinute` (Server, einmal je Minute); der Kodierer verwirft nicht endliche Zahlen |
| – (0.3.94) | Bank: Obergrenzen je Finanzierung und in Summe, Regeln für neue Kunden und die Einführungsphase (Mindestanzahlung, eine Finanzierung), Folgen offener Raten (Mahnung, Kreditsperre), Bonus fürs Abbezahlen wie beim Hofkredit gestaffelt; die Restschuld finanzierter Fahrzeuge zählt nicht als Sicherheit für Hofkredite |
| – (0.3.95) | Nach Alex' Test von 0.3.94: Abbruch eines angehaltenen Verkaufs schickt dem Spiel auf dem Spieler-PC die Absage (`HW.vehicles.sellAbort`), damit sein Warte-Fenster schließt; neue Meldungsstufe `fenster` und `HW.notifyTo(connection, …)` (Antwort nur an den Anfrager, als Fenster mit OK); `HW.vehicles.netFilename`/`resolveItem` (Mod-Pfade zwischen Spieler-PC und Server), `findSale`/`removeSale`, `deliver(…, angebot)` für Gebrauchtangebote; Bank: Gesamtrisiko statt Stückzahl, Zinsaufschlag für Gebrauchte; Menü-Symbol als Umrisszeichnung mit Verkleinerungsstufen |
| – (0.3.96) | Nach Alex' Test von 0.3.95: Auslieferung lädt nur noch Ausstattung der Form Name → Zahl (`HW.vehicles.saleConfig`; `boughtConfigurations` eines Gebrauchtangebots ließ das Spiel abstürzen), zweiter Versuch ohne `setSaleItem`; die Absage nach „Nein" hält den Text-Tausch 1,5 s offen (`V.ABSAGE_MS`), damit nur ein Fenster mit unserem Text kommt; Menü-Symbol 512 Punkte, Farbton und Strichstärke an den anderen Symbolen gemessen |
| – (0.3.97) | Bank: Haushaltsrechnung gilt auch für neue Höfe und in der Einführungsphase (fester Betrag statt „immer Ja"); Zwangsversteigerung nach vier offenen Raten in Folge (`BankFinanz.pfaenden`, wartet über `onMinute`, bis das Fahrzeug frei ist); neue Kern-Dienste `HW.vehicles.inUse`, `HW.vehicles.remove`; Amt: Steuerprognose zeigt zusätzlich den durchschnittlichen Monatsgewinn |

## H. Fassung 1.0 (23.12.2026) – geht den Abschnitten A bis G vor

| Früher / Bauplan | 1.0 |
|---|---|
| Hofkredit auf BankCredits Seite | Antrag, Sondertilgung (kostenlos) und Ablösung in unserer Bank, gleiche Prüfung wie bei Fahrzeugen; BankCredits eigener Antrag ist gesperrt |
| Dispo hilft nur gegen Zinsen (B-11) | bewilligter Dispo ist beim Einkaufen nutzbar (nicht für Land, Tiere, Landschaftsbau, Überweisungen, Tilgungen) |
| Finanziertes Fahrzeug wird bereitgestellt, Standardfarbe (F-7) | die Bank schreibt den Kreditbetrag gut, das Spiel kauft selbst: Wunschfarbe, Kennzeichen, eigene Meldung |
| Hagel und Sturm gewürfelt | an die Unwetter im Spiel gekoppelt; ohne Unwetter auf der Karte keine Prämie dafür |
| Verwertung nur finanzierter Fahrzeuge | letzte Stufe bei monatelangem Kontoverzug: auch andere Fahrzeuge, nie das letzte Zugfahrzeug (Schalter `B7 | verwertung`, an) |
| Abbau nimmt alle Restsummen, auch ins Minus (F-9) | nur soweit das Konto reicht, der Rest wird erlassen |
| feste Leihliste `leihliste.xml` | Leihmaschinen entstehen aus dem Händlerbestand; die Datei wird nicht mehr gelesen |
| viele Einblendungen | je Monatswechsel eine Sammelmeldung je Hof; Fenster nur für Antworten und die letzte Warnung |
| Testhilfen und Probe-Modul immer vorhanden | nur in Testversionen (0.x.9y) |

## I. 1.2.0: Die Bank sieht, wie ihr wirtschaftet (Kern)

- **Gewinnquote:** Ohne Jahresabschluss rechnet die Bank mit höchstens 50 % Überschuss vom Umsatz; sind die laufenden
  Kosten von mindestens sechs Monaten bekannt, mit dem, was davon wirklich übrig bleibt (nie unter 25 %). Mit
  Steuerberater oder Kanzlei (Jahresabschluss) kann die Quote darüber hinaus bis **70 %** steigen.
- **Stufen brauchen Umsatz** (Preisniveau, Jahresumsatz): solide 48.000, gut 84.000, ausgezeichnet 400.000 (Auftrag:
  180.000 als Startwert - damit war ein wachsender Hof schon in Monat 27 „ausgezeichnet").
- **Ertragskraft:** 3,5 Punkte je Verdoppelung des Überschusses, höchstens 8 (Auftrag: 2,5 und 6 - damit stand ein
  Hof mit 30.000 bis 40.000 im Monat ohne Kredit nur knapp an der Schwelle zu „gut"). Der Abzug für schwache
  Ertragskraft setzt nicht schlagartig ein, sondern wächst über das zweite Jahr hinein.
- **Lohn als Fahrzeug:** Das Auftragsbuch meldet den Geldwert über `HWBank.sachEinnahme` (ohne Buchung).

## J. 1.2.0: Nachbesserung Strafen und Schulden

- **Ganz oder gar nicht** gilt nur noch bis zur letzten Warnung. Ab der Kündigung (Stufe 4) nimmt die Bank nach den laufenden
  Raten auch **Teilbeträge**: Festgeld wird aufgelöst, und was bis zur Linie da ist, geht auf den Rückstand. Die Pfändung
  desselben Monats rechnet das an.
- Im Verzug und im Insolvenzverfahren gibt es kein neues Festgeld, fälliges wird nicht verlängert (gebundenes bleibt).
- Das Insolvenzverfahren verwertet auch das Festgeld; beim Löschen eines Hofs wird es gegen die Schuld gerechnet.
- Ein gewähltes Startpaket wird nie durch eine Altschuld ersetzt (dann Ratenplan); mit harter Altschuld ist keins wählbar.
- **Offen (bewusst):** Eine Altschuld ruht, solange die Person keinen neuen Hof mitgründet - auch auf einem fremden Hof.
