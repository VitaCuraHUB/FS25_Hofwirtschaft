# Testversion 0.3.98 – erwartete Logzeilen je Schritt (für die Hauptsitzung)

Gehört zu `TESTANLEITUNG-ALEX.md`. Server-Log nach `[Hofwirtschaft]` filtern. **Alles im Spiel ungetestet**; die
Zeilen stammen aus dem Offline-Lauf mit Attrappen. Jede Zeile `WARNUNG` ist ein Befund – bitte ganz melden.

## Einspielen (macht die Hauptsitzung mit Alex)

- Zip: `C:\AlexMods\FS25_Hofwirtschaft\dist\FS25_Hofwirtschaft.zip` (Version 0.3.90.0), Server **und** Client dieselbe Datei.
- Nur auf einer Spielstand-Kopie. `FS25_HWProbe` nicht mit ins Testpaket.
- **Leihliste** (nur Server): `C:\GameServer\hub\pakete\paket-6-leihliste.xml` unverändert kopieren nach
  `<Profilordner des Servers>\modSettings\FS25_Hofwirtschaft\leihliste.xml` (derselbe `modSettings`-Ordner, in dem
  `FS25_Auftragsketten\auftragsketten.xml` liegt; dort legt Hofwirtschaft beim ersten Start auch `hofwirtschaft.xml` an).
  Ohne die Datei ruhen P1/P2 und die Maschinen von P3, alles andere läuft.
- FieldLeasing und EconomyScale sind **nicht** in Paket 6: V3 (Pacht) und V4 (Inflation über EconomyScale) laufen dann
  ohne diese Mods im Rückfall. Aufnahme wäre eine Paketänderung (E-040, E-044).

## Start

| Zeile | Bedeutung |
|---|---|
| `[core] Schutzschicht aktiv: 5 Richtlinien-IDs, 64 Programm-IDs eingetragen (Server)` | IDs stehen in RedTapes Tabellen |
| `[rl] Richtlinie 1002/1003/1004/1006 registriert (Server)` | Modul 1 |
| `[pg] 15 Programme registriert (Server)` und `[pg] Gueltige Leihlisten-Eintraege je Programm: p1_schlepper=…` | Modul 2; mit Leihliste Zahlen > 0, sonst `[pg] Leihliste: keine Leihliste unter …` |
| `[core] Hofwirtschaft 0.3.90 geladen (Server), Module: 6, RedTape: an (1.0.3.0, …), BankCredit: an (1.1.0.1, …)` | Kern |
| `[core] MoneyType registriert: hwBankFestgeld / hwBankZinsertrag / hwBtrDamage / hwBtrPayout / hwProbeGutschrift id=…` | IDs auf Server und Client vergleichen (Client-Log) |
| `[core] Start abgeschlossen, Zustand: normal` | – |
| Client: `[core] Menueseite Hofwirtschaft eingehaengt` | Schritt 1; sonst `WARNUNG Menueseite nicht eingehaengt, Schritt '…'` |

## Je Schritt der Anleitung

| Schritt | Erwartet im Server-Log |
|---|---|
| 3 Status | `[core] Hofwirtschaft 0.3.90 (API 3) Zustand=normal …`, je Modul `Modul <id>: an [..]`, `Haken: …`, `Monatslauf: RT-Haken=true BC-Haken=true Laeufe=n` |
| 3 Selbsttests | `Selbsttest rl: ok`, `Selbsttest pg: ok …` (ohne Leihliste: „keine Leihliste - P1/P2 ruhen"), `Selbsttest amt: ok`, `Selbsttest bank: ok 4 Haken, 3 Statistiken, n Hoefe, Basiszins …`, `Selbsttest btr: ok`, `Selbsttest probe: ok alles da` |
| 4 Einführung aus | `[core] Einstellung core.introMonate = 0` |
| 5 G10 | `[bank] G10: vorher X, nach Abbuchung von X+500: … (Konto KANN negativ werden \| …), zurueckgebucht: X` – **das ist die Antwort auf G10** |
| 6 Monatswechsel | `Zeitraffer an (Tempo 6000, vorher …)`, dann je Hof genau einmal `[probe] onMonth N: Hof 1 gebucht -100 (Lauf k)` und `[probe] onBankMonth N: Hof 1 gebucht 40 (Lauf k)`, dann `Zeitraffer aus (Monatswechsel erreicht) …`. Von RedTape **keine** Zeile `Uncategorised tax line item statistic 'hw…'` |
| 8 Festgeld, Dispo | `[bank] Hof 1: Festgeld 1 angelegt (25000, 3 Monate, …)`, `[bank] Hof 1: Dispo-Antrag -> historie` |
| 9 Schaden | `hwTest btr schaden: …` (ohne Fahrzeug: „nichts passiert (kein Fahrzeug)") |
| 10 Kauf/Verkauf | `[probe] Kauf gemeldet: Hof 1, Preis …` und `[probe] Verkauf gemeldet: Hof 1, Erloes …` |
| 11 Neuverbinden | nach dem nächsten Monatswechsel wieder je Hof **eine** Zeile `onMonth`/`onBankMonth`, `Lauf k` lückenlos; im Spielstandordner liegt `hofwirtschaft.xml` |
| 12 Modul aus | `[btr] Modul aus: abgeschaltet`, `[core] Modul btr: aus: abgeschaltet`; nach dem Wiedereinschalten `Modul btr: an` |

Weitere Testzeilen in der Verwaltung (bei Bedarf): `Test rl: status` (schreibt die 14 Richtlinien-Zeilen ins Log),
`Test pg: liste | kultur | stunden`, `Test amt: zeilen`, `Test bank: status`, `Test btr: hagel | tier | lohn | januar | status`.

## Offene G0-Punkte, die dieser Lauf mit klärt

- **G10** (Schritt 5): Kann das Konto negativ werden?
- **ServerRules-Sperre**: einmal einen gesperrten Kauf versuchen – es darf keine Zeile „Kauf gemeldet" kommen.
- **Neuverbinden ohne Spielneustart** (Schritt 11).
- **Reihenfolge am Monatswechsel**: `onMonth` muss vor `onBankMonth` stehen.

## Nachtrag 0.3.90 / 0.3.91 (neue Oberfläche, Fehler aus dem Lauf 0.2.92)

Die Schrittnummern oben gehören zur Anleitung 0.2.92. Für die Anleitung 0.3.90 gilt:

| Schritt | Erwartet |
|---|---|
| 1 | Client: `[core] Menueseite Hofwirtschaft eingehaengt (vor den Einstellungen)`; sonst `… (am Ende - Einstellungen nicht gefunden)` oder `WARNUNG Menueseite nicht eingehaengt, Schritt '…'`; `WARNUNG Reiterleiste der Menueseite: …` wäre ein Befund |
| 3/4 | Server: `[rl] Messung Acker Hof 1: Farmlands gesamt N, eigene 3, davon mit Feld n, Flaeche x ha (getAreaHa a, Feldwert b, RedTape c)`; nach „Test rl: messung" zusätzlich je eigenem Farmland `  Farmland 42: field=… getAreaHa=… areaHa=… fieldArea=…` – **das klärt Punkt 3c** |
| 4 | `Hofwirtschaft 0.3.94 (API 3) Zustand=normal …` |
| 5 | `Einstellung core.introMonate = 0`, `Zeitraffer an (Tempo 6000, vorher …)`, `Zeitraffer aus (Monatswechsel erreicht) …`; je Monat **nur noch für Hof 1** `[probe] onMonth N: Hof 1 gebucht -100 (Lauf k)` – eine Zeile für Hof 14 wäre ein Befund |
| 7 | `[bank] Hof 1: Festgeld n angelegt (…)` genau einmal je Bestätigung |
| 10 | Client: `[laden] Laden-Probe liest mit: ShopController(…) …`, beim Kaufversuch ohne Geld `[laden] InfoDialog: '…' Weg: …` und davor die `[laden] <Klasse>.<Funktion>(…) -> …`-Zeilen – **daraus ergibt sich die Stelle für die Fahrzeugfinanzierung** |
| 12 | Log-Einzeiler: `irm https://raw.githubusercontent.com/VitaCuraHUB/FS25_Hofwirtschaft/main/test-log.ps1 | iex` |
| 10 Finanzieren | Client: `[core] Knopf 'Finanzieren' im Kauffenster angelegt`; sonst `WARNUNG Kauffenster (ShopConfigScreen.setStoreItem) nicht gefunden …` oder `WARNUNG Kauffenster: Kaufen-Knopf nicht gefunden …`. Server bei Zusage: `[bank] Hof 1: Finanzierung n angenommen: <Name>, Preis P, Anzahlung A, Kredit K, M Monate, Zins Z, Rate R`; bei Ablehnung `[bank] Hof 1: Finanzierung abgelehnt (<Grund>)`; ohne Platz beim Händler `… liess sich nicht bereitstellen`; `WARNUNG Auslieferung nicht moeglich: …` wäre ein Befund |
| 10a | `[bank] Hof 1: Sondertilgung B auf Finanzierung n, Rest R`; abgelehnter Verkauf: `[core] Verkauf abgelehnt: Hof 1 (hw_bank_fin_verkauf_nein)`; erlaubter Verkauf: `[bank] Hof 1: finanziertes Fahrzeug verkauft (Finanzierung n): Erloes E, an die Bank R` |
| Monatswechsel mit Finanzierung | keine eigene Zeile, wenn die Rate gebucht wird; `[bank] Hof 1: Rate der Finanzierung n nicht abbuchbar (Konto …, faellig …)` und `Zahlungshistorie a -> b`, wenn nicht |

## Nachtrag 0.3.92 (Finanzierungsfenster, Bestätigung vor dem Verkauf) – Schritte der Anleitung 0.3.92

1. Knopf: Client `[core] Knopf 'Finanzieren' im Kauffenster angelegt`.
2. Fenster: keine Zeile, wenn es trägt. `WARNUNG Finanzierungsfenster nicht ladbar, Rueckfall auf Auswahllisten: …` oder `… nicht anzeigbar …` heißt: Notbehelf mit zwei Listen aktiv – bitte mir melden.
3. Server: `[bank] Hof 1: Finanzierung n angenommen: <Name>, Preis P, Anzahlung A, Kredit K, M Monate, Zins Z, Rate R` oder `… abgelehnt (<Grund>)`.
5. Server: `[bank] Hof 1: Sondertilgung B auf Finanzierung n, Rest R`.
6./7. Client: `[core] Verkauf abgebrochen (Bestaetigungsfenster)` nach „Nein". `WARNUNG Verkaufs-Bestaetigung: Connection.sendEvent nicht gefunden …` hieße: kein Fenster möglich, nur die Server-Prüfung greift.
8. Server: `[bank] Hof 1: finanziertes Fahrzeug verkauft (Finanzierung n): Erloes E, an die Bank R`.
9. Client: `[core] Verkauf angehalten: Geld reicht nicht fuer die Restsumme`. Kommt stattdessen auf dem **Server** `[core] Verkauf abgelehnt: Hof 1 (hw_bank_fin_verkauf_nein)`, hat das Fenster auf diesem Verkaufsweg nicht gegriffen – dann bitte den Weg notieren.
11. Monatswechsel: keine eigene Zeile bei gebuchter Rate; `Rate der Finanzierung n nicht abbuchbar …`, wenn das Konto nicht reicht.

## Nachtrag 0.3.93 (Menü-Umbau, Bank in Themen, Festgeld, Versicherungstext) – Schritte der Anleitung 0.3.93

Die Schritte 1 bis 6 sind reine Anzeige und schreiben keine eigenen Zeilen. Woran man den Stand erkennt:

- Laden des Clients: `Hofwirtschaft 0.3.93 geladen (Client), Module: 6, RedTape: geladen (1.0.3.0), Freigabe meldet der Server, BankCredit: geladen (…), Freigabe meldet der Server` – die Zeile „aus: Version nicht freigegeben" darf auf dem Client nicht mehr kommen.
- Keine Zeilen `[laden] …` mehr (die Laden-Probe ist entfernt).
- Keine `Warning (performance): Texture … raw format` mehr zum Menü-Symbol (`images/menuIcon.dds`, DXT5).
- Schritt 5 (Festgeld): Server `[bank] Hof 1: Festgeld …` wie bisher, jetzt mit dem gewählten Betrag.
- Schritte 7 bis 9: Zeilen wie im Nachtrag 0.3.92 (Schritte 1 bis 3 und 6 bis 8 dort).
- Monatswechsel: Server ohne `Warning: Uncategorised tax line item statistic 'bankLoanPrincipal'`.
- Einmal je Sitzung auf dem Client, sobald RedTapes Liste „Aktive Richtlinien" offen war: `[rl] Kennzeichen in RedTapes Liste: Hof 1, Richtlinie N, Daten da (n Zeilen), Zeile aktiv|nicht|achtung|fehlt`. „Daten fehlen" oder „Zeile fehlt" erklärt, warum die Zeichen (+)/(-)/(!) nicht zu sehen sind; fehlt die Zeile ganz, wird RedTapes Liste nicht über unseren Haken gezeichnet.

## Nachtrag 0.3.94 (Durchsicht der Finanzierung) – Schritte der Anleitung 0.3.94

3. Server: `[bank] Hof 1: Finanzierung abgelehnt (neuer Kunde: Anzahlung zu klein)`.
4. Server: `[bank] Hof 1: Finanzierung n angenommen: …` wie bisher.
5. Server: `[bank] Hof 1: Finanzierung abgelehnt (neuer Kunde: schon eine Finanzierung)`.
7./8. Keine Zeile. Ist der Knopf doch zu sehen und wird gedrückt, lehnt der Server ab: `[bank] Hof 1: Angebot weicht ab: gezeigt Preis … / Rate …, Server Preis … / Rate …`.
9./10. Client, bei JEDEM Verkauf eines Fahrzeugs: `[core] Verkauf abgefangen: Kennung <uid oder nil>, Objekt-Nr <n>, Faktor <1.00 oder 1.20>, Finanzierung gefunden|keine`. Das ist die Antwort auf die Frage, ob der Spieler-PC die Finanzierung findet: „Kennung nil" und trotzdem „gefunden" heißt, die Suche über die Objekt-Nummer trägt. „keine" bei einem finanzierten Fahrzeug heißt: kein Fenster – dann greift nur die Server-Prüfung. Nach „Nein": `[core] Verkauf abgebrochen (Bestaetigungsfenster)`. Nach „Ja" auf dem Server: `[bank] Hof 1: finanziertes Fahrzeug verkauft (Finanzierung n): Erloes E, an die Bank R` – E mit dem Erlös aus dem Fenster vergleichen (Faktor am Händler).
11. Client: `[core] Verkauf angehalten: Geld reicht nicht fuer die Restsumme`. Kommt stattdessen auf dem Server `[core] Verkauf abgelehnt: Hof 1 (hw_bank_fin_verkauf_nein)`, hat das Fenster nicht gegriffen; dann darf im Server-Log **keine** Zeile `Antwort auf abgelehnten Verkauf nicht sendbar` oder `keine Antwort an den Spieler-PC moeglich` stehen und im Client-Log kein Lesefehler.

Neue Warnzeilen, die es nicht geben sollte: `Hof-Recht BUY_VEHICLE ist im Spiel nicht abfragbar - nicht geprueft` (dann heißt das Recht im Spiel anders), `Hof-Recht …: Abfrage wirft`, `ServerRules ist geladen, aber die Kaufregeln sind nicht lesbar - Finanzierung wird abgelehnt`, `Finanzierungsfenster nicht ladbar/anzeigbar, Rueckfall auf Auswahllisten`, `Auslieferung ohne Rueckmeldung seit ueber 60 Sekunden`.
Monatswechsel mit offener Rate: `… nicht abbuchbar (Konto …, faellig …, offen in Folge n)`; bei drei in Folge `Kreditsperre (drei Raten der Finanzierung n in Folge offen)`.

## Nachtrag 0.3.95 (nach Alex' Test von 0.3.94) – Schritte der Anleitung 0.3.95

2. Server: `[bank] Hof 1: Finanzierung n angenommen: …`. Scheitert es wieder, steht jetzt der Grund da: `Finanzierung abgelehnt (Fahrzeug im Laden des Servers nicht gefunden: <Pfad>)` – den Pfad bitte melden – oder `Angebot weicht ab: gezeigt Preis … / Rate …, Server Preis … / Rate …`, davor ggf. `Ausstattung, die der Server an … nicht kennt, weggelassen: <Namen>`. (0.3.94 scheiterte hier mit „Fahrzeug oder Ausstattung unbekannt"; vermutete Ursache: Pfad eines Mod-Fahrzeugs oder eine Ausstattung, die der Server nicht kennt. Beides ist jetzt abgefangen, die Ursache selbst ist nicht belegt.)
3. Server: `[bank] Hof 1: Risiko zu hoch: ungedeckt bisher … + neu … > Rahmen …` und `Finanzierung abgelehnt (Gesamtrisiko)`. Die Zahlen nicht an Alex weitergeben.
5. Server: `[core] Gebrauchtfahrzeug ausgeliefert, Zustand gesetzt: Stunden true, Schaden true, Lack true, Alter true` – jedes `false` ist ein Befund (Funktion heißt im Spiel anders). Dann `[bank] … Gebrauchtangebot aus der Liste des Haendlers genommen: true` und `Finanzierung n angenommen: … (gebraucht), …`. Ablehnung `Gebrauchtangebot nicht (mehr) da` trotz sichtbarem Angebot = Befund (Angebot auf dem Server nicht wiedergefunden).
7./8. Client: `[core] Verkauf abgefangen: …`, `Verkauf abgebrochen (Bestaetigungsfenster)`, dann **`[core] Verkauf nicht ausgefuehrt: Absage an das Spiel angenommen, Meldung vom Spiel (mit unserem Text)`**. Steht dort `gescheitert` oder die WARNUNG `das Spiel nimmt die Absage nicht an (…)`, greift der Notbehelf (Warte-Fenster direkt schließen) – bitte den Text in der Klammer melden. `Meldung eigenes Fenster` heißt: Das Spiel hat selbst nichts gezeigt.
9. Server wie bisher: `finanziertes Fahrzeug verkauft (Finanzierung n): Erloes …, an die Bank …`.
11. Client: `[core] Verkauf angehalten: Geld reicht nicht fuer die Restsumme`, einen Frame später `Verkauf nicht ausgefuehrt: …`.

Neue Warnzeilen, die es nicht geben sollte: `Finanzierungsantrag wirft: …`, `Meldung nicht sendbar: …`, `Verkaufs-Bestaetigung: …`.

## Nachtrag 0.3.96 (nach Alex' Test von 0.3.95) – Schritte der Anleitung 0.3.96

2./3. Server: `[core] Gebrauchtfahrzeug ausgeliefert, Zustand gesetzt: Stunden …, Schaden …, Lack …, Alter …` (jedes `false` = Befund), `[bank] … Gebrauchtangebot aus der Liste des Haendlers genommen: true`, `Finanzierung n angenommen: … (gebraucht), …`. Die Zeile `WARNUNG Auslieferung nicht moeglich …` kommt jetzt JEDES Mal (nicht nur einmal je Sitzung). Mit dem Zusatz `(mit Uebergabe des Gebrauchtangebots an das Spiel)` ist sie nur ein Hinweis: Dann wurde danach ohne diese Uebergabe geladen. Ohne den Zusatz ist die Auslieferung gescheitert – bitte die ganze Zeile melden. Ablehnung `Betrag zu klein` bei Angeboten, deren Kredit unter 5.000 € liegt (`fzMin`), ist gewollt.
6. Client: `[core] Verkauf nicht ausgefuehrt: Absage an das Spiel angenommen, Meldung vom Spiel mit unserem Text (<Weg>)`. Der Weg sagt, wo der Tausch griff: `Hinweisfenster`, `Hinweisfenster der Oberflaeche` oder `Text <Schluessel>`. Steht dort `Meldung eigenes Fenster` und Alex sah trotzdem „keine Berechtigung", greift keiner der drei Wege – dann bitte melden, das Spiel zeigt die Meldung auf einem vierten Weg. Die Zeile kommt bis zu 1,5 Sekunden nach „Nein".

## Nachtrag 0.3.97 (Wünsche W1–W3 aus Alex' Test von 0.3.95) – Schritte der Anleitung 0.3.97

Schritte 1–7 wie Nachtrag 0.3.96.
8. Server: `[bank] Hof 1: Haushaltsrechnung: Raten bisher … + neu … > tragbar … (neuer Kunde)` und `Finanzierung abgelehnt (Haushalt)`. Steht dort `(Einnahmen bekannt)`, kennt die Bank inzwischen drei Monate Einnahmen und rechnet mit dem Anteil der Einnahmen. Die Zahlen nicht an Alex weitergeben.
10. Server je Monatswechsel: `Rate der Finanzierung n nicht abbuchbar (…, offen in Folge k)`; bei 3 `Kreditsperre (drei Raten …)`; bei 4 `Finanzierung n: 4 Raten in Folge offen - die Bank holt das Fahrzeug`, dann entweder `Fahrzeug gerade in Benutzung (<Grund>) - die Bank wartet` (jede Minute neuer Versuch, die Zeile kommt nur einmal) oder `Fahrzeug versteigert: Wert …, Erloes …, Restschuld … -> …`. Befunde: `Fahrzeug liess sich nicht entfernen` (WARNUNG), oder das Fahrzeug steht nach „versteigert" noch da. Wird ein besetztes Fahrzeug trotzdem geholt, heißt die Abfrage im Spiel anders als angenommen – bitte melden.

## Nachtrag 0.3.98 (nach Alex' erstem Test von 0.3.97)

2./8. Haushaltsrechnung: `Haushaltsrechnung: Raten bisher … + neu … > tragbar … (neuer Kunde: nur Finanzierungen)` – „Raten bisher" enthält dort nur noch die Fahrzeugfinanzierungen (0.3.97: 5204 = Hofkredit 4.944 + AVANT 260; jetzt 260). `(Einnahmen bekannt: Hofkredite und Finanzierungen)` heißt: Die Bank kennt drei Monate Einnahmen und rechnet alle Raten gegen den Anteil der Einnahmen.
9. Keine Logzeile. Steuerberater bestellt, aber noch nicht Januar: Im Eintrag „Amt: Steuerprognose" steht „Dein Steuerberater ist bestellt …" und darunter der Monatsgewinn oder „Noch keine Zahlen". Aktiv wird er im Januar: `[amt] Steuerberater Hof 1 fuer Jahr n beauftragt (…)`.

## Nachtrag 0.3.99 (neue Bonität, Stufe 1) – Schritte der Anleitung 0.3.99

Alle Zeilen stehen im **Server**-Log (`[bank]`). Sie enthalten Zahlen der Bank – nicht an Alex weitergeben.

- Beim ersten Start je Hof: `Hof n: Akte angelegt (Uebernahme): Kundenalter …, Gutschrift …, Eintraege …, alter Punktwert …`.
- 2./3./5./6./7. Je Antrag: `Hof 1: Antrag <Datei> [(gebraucht)]: Preis …, Verkaufswert … (… % vom Preis, Quelle Spiel|Annahme), … % Anzahlung, … Monate, Einstufung …, Auslastung … % bei Grenze … % -> zusage|gegen|nein [(kleines Geschaeft)] [(Kulanz)] [(Gegenangebot nicht genannt)] [Gründe]`.
  - **Messwert 1:** `Quelle Spiel` heißt, das Spiel hat den Verkaufswert genannt; `Quelle Annahme` heißt, die Rechnung des Spiels war nicht erreichbar (dann gilt 80 %). Bitte die Prozentzahl melden.
  - Erwartet auf Alex' Hof: Schritt 2 `-> gegen (kleines Geschaeft)`, Schritt 3 `-> zusage (kleines Geschaeft)`, Schritt 5 `-> nein [hof, einnahmen]`, Schritt 7 `-> nein [ausweg, hof]`.
- 3./6. Nach der Zusage: `Finanzierung n angenommen: …, Gebuehr …, abgeschlossen von '<Name>'` und **Messwert 2:** `Messwert: Verkaufswert des gelieferten Fahrzeugs laut Spiel … = … % vom Preis (vorher gerechnet: …)`. Steht bei `abgeschlossen von` nichts, nennt das Spiel den Namen nicht so, wie angenommen.
- Die Vorab-Auskunft des Fensters schreibt nichts ins Log. Bleibt das Fenster bei „Die Bank rechnet …" stehen: im Server-Log nach `Vorab-Auskunft wirft` suchen, im Client-Log nach `Antwort fz_auskunft wirft`.
- 11. Je Monatswechsel und Hof: `Hof n: Einstufung <Note> (Tendenz …), Punkte …, Kundenalter …[ (Monat ohne Spieler)], Serie …, Umsatz …[ (Einnahmen tragen den Sockel nicht)], Auslastung … %, Hofkredit-Spielraum frei|eng|zu`. `(Monat ohne Spieler)` darf nur bei Höfen stehen, von denen im ganzen Monat niemand verbunden war.
- Tierkäufe: keine Logzeile. Ob sie gezählt werden, zeigt sich erst, wenn ein Hof Tiere kauft und der Umsatz in der Monatszeile nicht um den Kaufpreis steigt.
- Schritte 9 und 10: wie Nachtrag 0.3.96 (Punkt 6) und 0.3.98 (Punkt 9).

## Nachtrag 0.4.90 und 0.4.91 (Bank-Umbau komplett) – Blöcke der Anleitung 0.4.91

Alle Zeilen im **Server**-Log (`[bank]`), sie enthalten Zahlen der Bank – nicht an Alex weitergeben. Die Zeilen aus dem Nachtrag 0.3.99 gelten weiter (Akte angelegt, Antrag, Messwerte, Einstufung je Monat).

- Testhilfen: jede Benutzung als `TEST: Hof n: …`.
- Block B (Gebraucht): `[core] Gebrauchtfahrzeug ausgeliefert (Zustand vom Spiel gesetzt|Zustand selbst gesetzt): Stunden x (Angebot y), Alter …, Schaden …, Lack …`. Erwartet: „vom Spiel gesetzt" und gleiche Werte links und in Klammern. Steht davor `WARNUNG Auslieferung nicht moeglich (mit Uebergabe …)`, hat das Spiel die Übergabe abgelehnt.
- Block C: `Rate der Finanzierung n geplatzt (Konto …, faellig …, Linie …): Rueckstand …`; `Mahnstufe a -> b (Rueckstand …, Konto … ueber der Linie)`; bei 4 `Kuendigung der Finanzierung n … die Bank holt das Fahrzeug`, `Eintrag in der Akte: Kuendigung`, `Fahrzeug versteigert: Wert …, Erloes …, Restschuld … -> …`, `Restschuld … als Plan mit Rate …`. Zurück: `kein Verzug mehr - Mahnstufe n -> 0` oder `Rueckstand ausgeglichen`. Ohne Spieler: `Verzug …, aber im Monat war niemand vom Hof online - Mahnstufe bleibt n`.
- Rückgabe: `Rueckgabe <Name>: Wert …, angerechnet …, Restschuld …, Ueberschuss …`. Bankgespräch: `Bankgespraech (pause|strecken) zur Finanzierung n: Rate …`.
- Festgeld: `Festgeld n (…) aufgeloest - die Bank greift darauf zu, bevor ein Rueckstand entsteht`.
- Block D: `Dispo-Antrag -> ok|historie|mahnung|umsatz|entwicklung (Einstufung …, Monate mit Einnahmen …, Umsatz …, davor …)`; `Dispo auf Wunsch des Hofs gekuendigt|halbiert`.
- Block E: `Jahresgespraech: Einstufung …, gefaellt …, stoert …`; mit Steuerberater `Abschluss vom Steuerberater (amt|kanzlei): Umsatz …, Gewinn …`.
- Kreditlinie: `Ziehen aus der Kreditlinie abgelehnt (Zahlungen offen)`.
- Prüfpunkte, die nur das Spiel klärt (bitte aus dem Log melden): Quelle des Verkaufswerts (`Spiel` oder `Annahme`) und Prozentzahl; `abgeschlossen von '<Name>'` gefüllt; „Monat ohne Spieler" nur bei wirklich leeren Höfen; ob das größere Finanzierungsfenster die Antwort ganz zeigt.

## Nachtrag 0.4.92

- Admin-Anmeldung (Client-Log): `Admin-Anmeldung abgeschickt`; bei Problemen `WARNUNG Admin-Anmeldung nicht moeglich: …` oder `Eingabefenster fuer die Admin-Anmeldung nicht zu oeffnen: …`.
- Server-Log je Brief: `Bankpost Hof 1: Brief hw_bank_post_zusage` usw. Fehlt die Zeile nach einer Zusage, wurde kein Brief geschrieben (Block B Schritt 4).
- Testhilfen: `TEST: Hof 1: …` je Druck (wie bisher), dazu das Fenster. Neu: `Jahresgespraech jetzt gefuehrt`.
- Darstellung: keine Logzeile. Bitte Bild der Einstufung und von Konto und Dispo schicken.

## Nachtrag 0.4.93

- Testhilfen schreiben weiter `TEST: Hof 1: …`; neu schreiben `einnahmen` und `alter` auch Briefe (`Bankpost Hof 1: Brief hw_bank_post_akte`), wenn sich die Akte ändert.
- Keine Zeile zur Admin-Anmeldung mehr (Knopf entfernt).
