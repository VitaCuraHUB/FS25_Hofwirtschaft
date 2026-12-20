# Offene Entscheidungen für Alex (Hofwirtschaft)

Stand 20.12.2026, Testversion 0.3.94. Alles hier ist **schon nach Empfehlung gebaut**. Du musst nichts sofort
entscheiden – lies die Liste, wenn du getestet hast, und sag nur, was anders werden soll. Fast alles sind
Einstellungen (`hofwirtschaft.xml` auf dem Server) und ohne Umbau änderbar.

## Von dir schon entschieden (19.12.2026) und eingebaut

| Thema | Deine Entscheidung | Umsetzung |
|---|---|---|
| Abbau | Offene Steuer-Vorauszahlungen werden erstattet. | eingebaut |
| Schäden | Schadensereignisse treffen alle Höfe, auch ohne Versicherung. | wie gebaut |
| Bau-Zuschuss | Nachweise „mittel": 50 % Eigenanteil, 5 ha, keine offene Verwarnung oder Mahnung. | wie gebaut |
| Antragsgebühr | Verfällt bei Ablehnung. | wie gebaut |
| Aufstieg | Zügig: Stufe C in 1–2 Spieljahren. | Fruchtvielfalt und TÜV geben je 50 Punkte im Jahr; ob das reicht, zeigt der Test (siehe R-3) |
| Feldpacht | Vorerst ohne; FieldLeasing kommt nicht ins Paket. | Baustein V3 ist ausgeschaltet, nichts hängt davon ab |
| Steuerberater | Werte passen; er muss ausdrücklich bestellt werden. Idee: bessere Berater sparen mehr. | Ohne Bestellung gibt es keinen Berater. Zwei Stufen zum Bestellen: **Steuerberater** 2.500 €/Jahr für 5 % weniger Steuer, **Steuerkanzlei** 6.000 €/Jahr für 10 % (siehe A-2) |
| Verträge | Laufzeit immer ein Jahr, Kündigung nur zum Ende mit Frist, sonst Verlängerung; keine Erstattung. | Versicherung läuft ab Beginn zwölf Monate. Kündigung oder Wechsel muss spätestens einen Monat vor Ablauf in der Jahresplanung stehen, sonst ein weiteres Jahr. Zahlweise jährlich mit Skonto oder monatlich, je Vertragsjahr (siehe V-3) |
| Düngeobergrenze | „Düngegrenze weglassen". | Der Baustein R2 ist ausgeschaltet: Die Richtlinie wird nie gezogen, steht nicht in „Mein Hof" und erzeugt keine Meldung. Der Code bleibt; einschalten ginge über die Verwaltung. |

## Bank

| # | Frage | So ist es gebaut (Empfehlung) |
|---|---|---|
| B-1 | Wann bewilligt die Bank einen Dispo? | Sie schaut 6 Monate zurück: in mindestens 4 davon kam Geld herein; der Hof steht heute nicht schlechter da als vor 6 Monaten (oder die Einnahmen sind gestiegen); keine offene Mahnung, keine Sperre, Zahlungshistorie mindestens 40 Punkte. |
| B-2 | Wie groß ist der Dispo und wie wächst er? | Durchschnittliche Monatseinnahmen × 1,5, mindestens 10.000, höchstens 250.000; jeden Monat neu berechnet; schrumpft höchstens um 10 % je Monat; wird bei Mahnstufe 3 entzogen. |
| B-3 | Was kostet der Dispo, was der geduldete Überzug? | Dispo: Bankzins + 5 Punkte (zurzeit 8,5 %). Geduldeter Überzug ohne Dispo: bis 10.000 € zu 25 % – deine Vorgabe. |
| B-4 | Sperrfrist nach einer Ablehnung | 3 Monate. |
| B-5 | Zeigt die Bank zu viel? | Die Dispo-Zeile nennt Rahmen und Zins, aber nicht, woraus sie berechnet werden. Bei einer Mahnung steht der Betrag, um den das Konto ausgeglichen werden muss. Die Regel der Haushaltsprüfung steht nirgends. |
| B-6 | Zahlungshistorie wirkt stufenlos auf den Kreditrahmen | Abweichung vom Plan (dort: drei Klassen). Grund: Sonst sieht man nach einem sauber getilgten 50.000-€-Kredit keine Wirkung. Der Zins bleibt in Klassen. |
| B-7 | Haushaltsprüfung rechnet mit dem Stand des letzten Monatswechsels | Nur so rechnen Server und Spieler-PC dasselbe. Ein Hof ohne jede Einnahme bisher wird nur an seinen Sicherheiten gemessen. |
| B-8 | Fahrzeugfinanzierung: Zinsformel | Zins = Bankzins + 2 Punkte; je 10 % Anzahlung 0,5 Punkte weniger (höchstens 1,5); je Jahr Laufzeit über zwei Jahre 0,25 Punkte mehr; gute Zahlungshistorie bis 1 Punkt weniger, schwache 1 Punkt mehr. Anzahlung 0/10/20/30/50 %, Laufzeit 12 bis 84 Monate. Alles einstellbar. |
| B-8a | Nach einer Sondertilgung | Die Rate bleibt gleich, die Laufzeit wird kürzer (so steht es auch im Menü). |
| B-8b | Rate nicht abbuchbar | Wenn das Konto die Rate nicht deckt, wird sie nicht gebucht: Der Zins schlägt auf die Restsumme auf, die Zahlungshistorie verliert 10 Punkte, es kommt eine Meldung. Keine Zwangsversteigerung. Eine sauber beendete Finanzierung gibt 5 Punkte. |
| B-8c | Verkauf eines finanzierten Fahrzeugs | Vor dem Verkauf kommt ein Fenster mit offener Finanzierung, Erlös, Differenz und Kontostand. Ja = Verkauf und Ablösung, Nein = nichts passiert. Reicht das Geld nicht, sagt das Fenster, wie viel fehlt, und es wird nicht verkauft. Der Server prüft danach noch einmal selbst. |
| B-8d | Ausstattung und Kennzeichen beim finanzierten Kauf | Die Bank lässt das Fahrzeug selbst beim Händler bereitstellen. Die gewählte Ausstattung wird übernommen, soweit das Kauffenster sie hergibt; ein Wunschkennzeichen nicht. Gebrauchtmarkt-Angebote und Leasing lassen sich nicht finanzieren. |
| B-8e | ServerRules-Kaufsperre | Ein finanzierter Kauf läuft nicht durch die Kaufsperre von ServerRules (Rollen). Soll das gelten, muss ServerRules eine Abfrage dafür anbieten. |
| B-8f | Abbau der Mod | Offene Finanzierungen werden beim Abbau mit ihrer Restsumme abgebucht (das Konto kann dabei ins Minus gehen). |
| B-9 | Guthabenzins ohne Obergrenze | Bei 1 Mio. € Guthaben sind es rund 830 € im Monat. Deckel einbauen? |
| B-10 | Mahngebühren zählen in den Bußgeld-Jahresdeckel (25.000 €) | Ein Topf für alle Strafen der Hofwirtschaft. |
| B-11 | Im Dispo-Rahmen einkaufen | Nicht möglich: Der Laden prüft das Guthaben selbst. Der Dispo hilft nur gegen Zinsen und Mahnung. |

## Richtlinien

| # | Frage | So ist es gebaut |
|---|---|---|
| R-2 | Winterbedeckung (R4): Höhe des Bußgelds | 100 € je Hektar kahler Fläche, ab dem zweiten Verstoßjahr. |
| R-3 | Reichen die Pluspunkte für „Stufe C in 1–2 Jahren"? | R3 50, R4 20, R6 50 im Jahr – zusammen höchstens 120 (die Düngeobergrenze ist weggefallen). Stufe C beginnt laut Modul-Sitzung bei 300 Punkten; dazu kommen RedTapes eigene Punkte. Rechnerisch knapp: Nach dem Test entscheiden, ob die Werte höher müssen (einstellbar bis 100 je Richtlinie). |
| R-4 | TÜV-Monat (R6) | Februar, Vorwarnung im Januar. |
| R-5 | Fruchtvielfalt (R3) zählt die letzten 12 Monate | Nicht „ab Januar". |
| R-6 | Schonfrist beim Einstieg | Je Richtlinie eigener Hinweis. Wer länger als 6 Monate keine Tiere/Äcker hatte, bekommt beim Wiedereinstieg eine neue Schonfrist; kürzer nicht (sonst hilft Verkaufen und Zurückkaufen). |

## Programme

| # | Frage | So ist es gebaut |
|---|---|---|
| P-1 | Tierwohl-Prämie (P9) | 6 € je Tier und Monat ohne Mangel, höchstens 6.000 € im Jahr. |
| P-2 | Gebühr beim Test mit Auflage (P2) | Höchstens 5.000 € **insgesamt**, nicht je Monat. |
| P-3 | Kultur des Jahres mit Leihmaschine (P3) | „Mit oder ohne Maschine" wählst du in der Jahresplanung; das Programm selbst nimmst du einmal in der Papierkram-Liste an. |
| P-4 | Tierwohl und Agrardiesel (P9, P11) | Einmal annehmen, danach laufen sie jedes Jahr von selbst. |
| P-5 | Kauf einer Leihmaschine bei ServerRules-Kaufverbot | Das Verbot wird dabei nicht geprüft (Schnittstelle unbekannt). Bitte sagen, ob das stört. |

## Amt

| # | Frage | So ist es gebaut |
|---|---|---|
| A-2 | Preise der zwei Berater-Stufen | Steuerberater 2.500 €/Jahr für 5 %; Steuerkanzlei 6.000 €/Jahr für 10 %. Die Kanzlei lohnt sich damit erst ab rund 70.000 € Jahressteuer. Die Werte der Kanzlei sind mein Vorschlag – passt das Verhältnis? Weitere Stufen sind ohne Umbau möglich. |
| A-4 | Steuer in der Fälligkeitsliste | Steht einmal, schon nach Abzug der Vorauszahlungen. |

## Betrieb

| # | Frage | So ist es gebaut |
|---|---|---|
| V-2 | Januar-Wirtschaftsnachricht | Kommt als ruhige Einblendung, nicht rot. |
| V-3 | Kündigungsfrist der Versicherung | 1 Monat vor Ablauf (einstellbar 0 bis 6). Wer zu spät kündigt, bekommt eine Meldung und ist ein weiteres Jahr gebunden. Beim Einstieg zahlst du immer die volle Jahresprämie, auch mitten im Kalenderjahr. |
| V-4 | Inflation ohne EconomyScale | EconomyScale ist nicht in Paket 6. Die Inflation läuft dann nur über den eigenen Jahresfaktor der Hofwirtschaft (eigene Beträge wachsen mit, die Preise im Spiel nicht). Aufnehmen hieße: Paketänderung mit Prüfung. |

## Fahrzeugfinanzierung nach der Durchsicht (0.3.94) – gebaut nach Empfehlung, Zahlen sind Vorschläge

| # | Frage | So ist es gebaut |
|---|---|---|
| F-1 | Höchstbetrag je Finanzierung | 1.000.000 € Kredit je Fahrzeug (Einstellung `fzMax`). Teurere Fahrzeuge brauchen mehr Anzahlung. |
| F-2 | Höchstsumme aller Finanzierungen eines Hofs | 2.500.000 € Restschuld (`fzSummeMax`, 0 = keine Grenze), höchstens 8 Finanzierungen. |
| F-3 | Neuer Hof oder Einführungsphase | Solange die Bank weniger als 3 Monate Einnahmen kennt (oder die Einführungsphase läuft): mindestens 30 % Anzahlung (`fzNeuAnzahlung`). Die Regel „nur eine Finanzierung auf einmal" gibt es seit 0.3.95 nicht mehr (ersetzt durch F-11). |
| F-4 | Nicht bezahlte Raten | Jede offene Rate kostet Punkte in der Zahlungshistorie. Zwei in Folge: Mahnung und keine neue Finanzierung. Drei in Folge: Kreditsperre, bis wieder eine Rate bezahlt ist. Das Fahrzeug wird **nicht** eingezogen – soll die Bank es nach z. B. sechs offenen Raten zurückholen dürfen? |
| F-5 | Bonus fürs Abbezahlen | Wie beim Hofkredit: erst ab 6 gezahlten Raten, +5 Punkte ab 25.000 €, +10 ab 100.000 €. Sofort ablösen bringt keine Punkte mehr (sonst ließe sich Bonität kaufen). |
| F-6 | Wer darf finanzieren und tilgen | Finanzieren nur mit dem Hof-Recht „Fahrzeuge kaufen", Sondertilgung und Ablösen nur mit „Geld überweisen" – wie beim normalen Kauf. Die Kaufsperren der Serverregeln gelten auch fürs Finanzieren. |
| F-7 | Farbe und Kennzeichen | Ein finanziertes Fahrzeug kommt in Standardfarbe und ohne eigenes Kennzeichen; beides lässt sich danach in der Werkstatt ändern (steht im Fenster). Die Ausstattung (Motor, Reifen …) kommt mit. Mitliefern von Farbe und Kennzeichen ist möglich, aber ohne Spieltest zu riskant – später, wenn gewünscht. |
| F-8 | Finanziertes Fahrzeug als Sicherheit | Die Restschuld wird bei den Sicherheiten für Hofkredite abgezogen: Ein mit 0 % finanzierter Drescher bringt keinen zusätzlichen Hofkredit mehr. |
| F-9 | Abbau der Hofwirtschaft mit laufenden Finanzierungen | Unverändert: Alle Restsummen werden abgebucht, auch wenn das Konto dadurch tief ins Minus geht. Alternative: nur bis Kontostand 0 abbuchen und den Rest erlassen. Bitte entscheiden. |
| F-10 | Bündel-Käufe | Bei einem Kauf mit mehreren Fahrzeugen ist nur das erste an die Finanzierung gebunden; die übrigen ließen sich frei verkaufen. Noch nicht geändert (kleiner Befund). |

## Nach Alex' Test von 0.3.94 (gebaut in 0.3.95) – Zahlen von der Kern-Sitzung festgelegt

**Alex will diese Zahlen nicht vorher kennen (er will sie im Spiel herausfinden) – bitte nicht in den Chat an ihn.**

| # | Frage | So ist es gebaut |
|---|---|---|
| F-11 | Gesamtrisiko statt „nur eine Finanzierung" | Die Bank rechnet je finanziertem Fahrzeug: Restsumme minus Verwertungswert. Verwertungswert = 60 % des Kaufpreises (`fzSicherheit`), je Monat Alter 1 % weniger (`fzSicherheitMonat`), nie unter die Hälfte davon; ist das Fahrzeug nicht mehr da, 0. Die Summe des Ungedeckten (laufende plus neue) darf den Rahmen nicht übersteigen: 20.000 € Grundbetrag (`fzRisikoBasis`, wächst mit dem Preisindex) plus 4 durchschnittliche Monatseinnahmen (`fzRisikoMonate`, erst wenn die Bank 3 Monate Einnahmen kennt), mal Bonität (Punktestand / 50, begrenzt auf 0,5 bis 1,5; nur wenn B6 wirkt). Alex' Beispiel: Trecker 173.000 € mit 30 % → ungedeckt 17.300 €; Gerät 20.000 € mit 30 % → +2.000 € → geht; Trecker 50.000 € mit 30 % → +5.000 € → abgelehnt. Mit 50 % Anzahlung ist ein Fahrzeug voll gedeckt und geht immer durch diese Prüfung. Folge: Ein neuer Hof bekommt mit 30 % Anzahlung als ERSTE Finanzierung höchstens rund 200.000 € Kaufpreis. Die Grenze verschiebt sich mit jeder gezahlten Rate (nach etwa zwei Monaten ginge auch der 50.000-€-Trecker). |
| F-12 | Gebrauchtangebote finanzieren | Knopf „Finanzieren" auch im Kauffenster eines Gebrauchtangebots. Zins: 1 Punkt mehr als neu (`fzGebrauchtAufschlag`). Preis, Ausstattung und Zustand nimmt der Server aus seinem eigenen Angebot (auch aus den zusätzlichen Angeboten von ServerRules); weicht der gezeigte Preis ab oder ist das Angebot weg, lehnt er ab. Das Fahrzeug wird wie ein finanziertes Neufahrzeug bereitgestellt und bekommt danach Betriebsstunden, Alter, Schaden und Lack des Angebots; das Angebot wird aus der Liste genommen. In der Werkstatt (Umbau) bleibt der Knopf weg. |
| F-13 | Antworten der Bank | Zusage und Ablehnung eines Antrags kommen als Fenster mit OK und nur bei dem Spieler, der gefragt hat (vorher: Einblendung oben rechts für den ganzen Hof). Die anderen im Hof sehen die neue Finanzierung im Menü. Alle übrigen Meldungen (Raten, Mahnung, Verkauf) bleiben Einblendungen. |
| F-14 | Ausstattung, die der Server nicht kennt | Wird beim Finanzieren weggelassen statt den Antrag abzulehnen. Kostet sie Geld, weicht der Preis des Servers vom gezeigten ab und der Antrag wird mit „Preis oder Ausstattung haben sich geändert" abgelehnt. |

| F-15 | Wer auf einem Hof finanzieren darf (Frage von Alex, 20.12.2026 – nur festgehalten, nichts gebaut) | Heute: jeder Mitspieler des Hofs mit dem Hof-Recht „Fahrzeuge kaufen"; Sondertilgung und Ablösen mit „Geld überweisen"; kein Admin nötig. Für die große Welt zu entscheiden: so lassen, ein eigenes Recht/Rang in der Hofverwaltung, oder nur der Hofmanager. |
| F-16 | Kleinster Kredit | Unter 5.000 € Kreditbetrag (`fzMin`) finanziert die Bank nicht – das trifft günstige Gebrauchtangebote (z. B. 8.000 € mit 50 % Anzahlung). Text: „Der Betrag ist der Bank zu klein". Grenze senken? |

| F-17 | Haushaltsrechnung (Wunsch Alex, 0.3.97) – **Zahlen nicht an Alex** | Zusätzlich zum Gesamtrisiko (F-11): Alle Monatsraten des Hofs (Hofkredite, laufende Finanzierungen, die neue) dürfen nicht höher sein als das, was der Hof trägt. Kennt die Bank die Einnahmen (3 Monate Historie, Einführung vorbei): 40 % der durchschnittlichen Monatseinnahmen (`quote`, wie bisher). Sonst – neuer Hof oder Einführungsphase, dort sagte die Rechnung bisher immer Ja – ein fester Betrag von 3.500 € Monatsrate, **seit 0.3.98 nur für die Fahrzeugfinanzierungen zusammen** (in 0.3.97 zählte die Rate des Hofkredits mit und sperrte auf Alex' Hof alles) (`fzRatenNeu`, wächst mit dem Preisindex, 0 = keine Grenze). Eigene Ablehnungstexte, je nachdem, ob eine längere Laufzeit helfen würde. Folge: Der Valtra von heute Mittag (Rate 2.803 €) plus AVANT (260 €) passen noch; viel mehr nicht, bis die Bank Einnahmen sieht. Sobald die Bank die Einnahmen kennt, zählt der Hofkredit wieder mit (40 % der Einnahmen für alle Raten) – das kann auf einem Hof mit großem Startdarlehen und kleinen Einnahmen wieder alles sperren; der Text nennt dann Hofkredit und Finanzierungen als Grund. **Vorschlag, nicht gebaut:** Die Bank könnte die Einnahmen eines bestehenden Hofs von Anfang an kennen (BankCredit führt eine Durchschnittseinnahme); nicht gebaut, weil unklar ist, was BankCredits Zahl genau misst – erst im Spiel ansehen. |
| F-18 | Zwangsversteigerung (Vorgabe Alex, 0.3.97) | Zählt je Finanzierung die Raten, die in Folge nicht abgebucht werden konnten: 2 = Mahnung (kündigt alles Weitere an), 3 = Kreditsperre und „Letzte Warnung" als Fenster, 4 = die Bank holt das Fahrzeug (`fzPfandRaten`, 0 = nie). Versteigerung zum halben Verkaufswert (`fzPfandVerlust` 50 %); der Erlös mindert die Restschuld und geht nicht aufs Konto. Bleibt Schuld übrig, läuft sie mit derselben Rate weiter (ohne Fahrzeug, zählt voll als ungedeckt); deckt der Erlös alles, wird der Überschuss ausgezahlt. Dazu 20 Punkte Abzug in der Zahlungshistorie (`fzScorePfand`). Wird vor dem vierten Monatswechsel eine Rate bezahlt, ist die Gefahr vorbei. Sonderfälle: Fahrzeug besetzt, vom Helfer gefahren, angehängt oder mit angehängtem Gerät → die Bank wartet, sagt es dem Hof einmal und versucht es jede Minute wieder (zahlt der Hof inzwischen, bleibt das Fahrzeug). Ladung geht mit dem Fahrzeug verloren (steht in der letzten Warnung). Fahrzeug nicht mehr vorhanden → kein Erlös, Schuld bleibt. Jeder Hof für sich. Offen für Alex: weitere Folgen (er wollte noch überlegen); ob die Ladung vorher ausgezahlt werden soll; ob der Hof das Fahrzeug bei der Versteigerung zurückkaufen darf. |
| F-19 | Gewinn-Prognose des Steuerberaters (Idee Alex, 0.3.97) | Gebaut, weil es sauber passt: Im Abschnitt „Steuerprognose" (nur mit Steuerberater) stehen zusätzlich der durchschnittliche Monatsgewinn des letzten Jahres und des laufenden Jahres, gerechnet aus denselben Zahlen wie der Jahresabschluss (Gewinn nach Steuern geteilt durch die Monate mit Zahlen), dazu ein Richtwert-Satz ohne Zahl der Bank. Keine eigene Rechnung der Bank dahinter – die Bank prüft weiter nach Einnahmen (F-17), nicht nach Gewinn. |

Nicht behoben, weil ohne Spiel nicht zu klären (stehen als Prüfpunkte in der Testanleitung und in TEST-LOGZEILEN.md):
ob ein Verkaufsmenü nach „Nein" in unserem Fenster hängen bleibt (0.3.94: ja, es hing; 0.3.95 schickt dem Spiel die Absage, die sonst der Server schickt – der Spielcode dazu ist nicht einsehbar, deshalb weiter ungetestet); wie die Hof-Rechte im Spiel genau heißen (die Mod
schreibt eine Warnzeile, wenn sie das Recht nicht findet, und blockiert dann nicht); Bedienung des
Finanzierungsfensters mit Gamepad.

## Vorschlag (nicht gebaut): Versicherung an echtes Wetter koppeln

Auf dem Server sind Wetterschäden an (`disasterDestructionState = ENABLED`, im Spielstand steht ein Twister-Ereignis).
Heute würfelt die Hofwirtschaft Hagel- und Tierschäden selbst. Möglich wäre, den Hagelschaden an ein echtes
Wetterereignis des Spiels zu hängen: Zieht ein Hagel oder Twister über die Karte, entsteht der Schaden bei den Höfen
mit bestellter Fläche, und die Versicherung zahlt wie bisher. Vorteil: Der Schaden ist sichtbar und nachvollziehbar.
Offen und vorher zu prüfen: wie oft solche Ereignisse auf unserer Karte vorkommen (sonst lohnt die Versicherung nie
oder immer), ob das Spiel dabei schon selbst Ernte zerstört (dann nicht doppelt bestrafen) und ob der Server das
Ereignis zuverlässig meldet. Empfehlung: erst einen Spielmonat lang nur mitzählen (Logzeile je Ereignis), dann
entscheiden. Der Würfel bleibt bis dahin.

## Bedienung

| # | Frage | So ist es gebaut |
|---|---|---|
| U-1 | Zahlen eingeben | Statt Tippen eine Auswahl fester Werte (z. B. 25.000 / 50.000 / 100.000 €). Einfacher, aber nicht jeder Betrag möglich. |
| U-2 | Menüseite | Eine Liste mit drei Spalten und drei Knöpfen unten. Bewusst schlicht; schöner geht nach dem ersten Test. |
| U-3 | Verwaltung statt Konsole | Die Konsole geht auf deinem PC nicht auf. Alle Admin- und Testaktionen stehen im fünften Reiter. |
| U-4 | Icon | Die Menüseite hat seit 0.3.93 ein eigenes Symbol (Haus mit Münze). Das Symbol der Mod in der Mod-Liste ist noch das alte. |
| U-5 | Hofkredite | Hofkredite nimmst du weiter auf BankCredits eigener Seite auf; die Hofwirtschaft zeigt nur die Summe. Eine eigene Liste je Kredit bei uns wäre möglich, ist aber doppelt. |

## Zahlen, die erst der Test auf der Kopie zeigt (bitte beim Spielen im Kopf behalten)

Belastungsgrenze beim Fahrzeugkredit · Dispo-Faktor · Überzugszins 25 %, Mahngebühr 250 €, Verzugszins 12 % ·
Guthabenzins und Festgeld-Boni · Punkte und Schwellen der Zahlungshistorie · Helferlohn-Faktor 2,0 ·
Versicherungsprämien · RedTapes Grasprämie (rund 12.000 € je ha – nachmessen).

## Neue Bonität (ab 0.3.99) – Regelwerk außerhalb dieses Repos

Das Bank-Regelwerk ist neu gefasst: `C:\AlexGameserver\docs\HOFWIRTSCHAFT-BONITAET-REGELWERK.md` (Zahlen, nicht für Alex) und `HOFWIRTSCHAFT-BONITAET.md` (für Alex, ohne Zahlen). Alex' Entscheidungen vom 20.12.2026 stehen dort in Abschnitt 22. Die Punkte F-11 bis F-18 oben (Gesamtrisiko, Haushaltsrechnung, neuer Kunde, Summen- und Stückgrenze, Punktwert) sind damit überholt; die Einstellungen dazu (`fzRisiko…`, `fzSicherheit…`, `fzRatenNeu`, `fzNeuAnzahlung`, `fzMinScore`, `fzAnzahlMax`, `fzSummeMax`, `quote`, `minMonate`, B6 `gut` bis `tilgMinRaten`) haben keine Wirkung mehr und werden mit der letzten Stufe entfernt.

Gebaut in 0.3.99 (Stufe 1): Rechenkern, neue Prüfung im Antrag, Vorab-Auskunft im Fenster, Einstufung und Akte, Hofkredit nach Auslastung, Zahlen der Bank nur auf dem Server (Einstellungen `B6 | bon_…`).

Offen für Alex:

- **F-20 Verwertung bei Kontoverzug** (Stufe 2): Soll die Bank bei monatelang weit überzogenem Konto auch nicht finanzierte Fahrzeuge holen? Frage mit Empfehlung steht am Ende der Alex-Datei. Ohne Okay baue ich Stufe 2 ohne diesen Teil.

Bewusst noch nicht umgestellt (kommt mit Stufe 2 und 3): die zwei alten Mahnleitern samt Raten-Einzug nur bei Deckung, der Dispo-Antrag (nur die Einstufung „solide" ist schon Voraussetzung), der alte Punktwert läuft unsichtbar mit. Der alte Fahrzeugkredit über BankCredit (ohne Knopf seit 0.3.91) ist noch im Code und wird mit der letzten Stufe entfernt.

## 0.4.91 – Bank-Umbau komplett; offen nach der Durchsicht (dist/durchsicht-0.4.90.md)

Behoben in 0.4.91: S1 (Abholung trotz Zahlung), S2 (Rückstand über der Restsumme), S3 (Sondertilgung ließ den Rückstand stehen), M1, M2, M3, M4, M6, M7, M8, K2, K3, K5 und aus der Gegenprüfung des Rechenkerns (dist/durchsicht-bonitaet.md) S1 bis S3, M1 bis M8, K2, K4, K5.

Offen für Alex:

- **F-20 Verwertung bei Kontoverzug:** gebaut, Schalter `B7 | verwertung`, Standard aus.
- **F-21 Schonung abwesender Höfe:** Schalter `B7 | schonungRaten` (Standard 3: ab drei Raten Rückstand läuft die Mahnleiter auch ohne Anwesenheit; 0 = nie). Weicht von Alex' Entscheidung 4 ab.

Offen im Code (bewusst nicht in dieser Runde):

- Durchsicht M5: Die Einstellungsdatei des Servers hält alte Vorgaben fest (B3 `dispoAufschlag`, `dispoUmsatzMonate` aus 0.3.98; künftig auch alle `bon_`-Werte). Vor dem Test die zwei Zeilen aus `modSettings\FS25_Hofwirtschaft\hofwirtschaft.xml` nehmen (Schritt am Server). Im Code später: Werte, die der Vorgabe gleichen, nicht festschreiben.
- Durchsicht K1 (stumme Knöpfe, Rückfragen ohne Folgen), K4 (OK bei gelber oder roter Antwort), K6 (Testhilfen nur am Admin-Recht), K7 (Pause bei sehr kleiner Restsumme), K8 (Zins auf den Rückstand doppelt – Regelfrage), K9 (unlesbare Akte wird wie ein alter Stand übernommen), K10 bis K14.
- Gegenprüfung Rechenkern K1, K3, K6, K7, K9; Festgeld-Reihe bei neu gegründeten Höfen.
- Aus der Technik-Recherche: Hülle um `ShopController.sellVehicle` statt Text-Tausch, eigene Einnahmen-Zählung, Raten-Summe von BankCredit, Dialog-Warteschlange, „ungelesen" je Spieler, alter Fahrzeugkredit und tote Einstellungen, Steuer-Schieflage beim finanzierten Kaufpreis.

### Nachtrag 0.4.91 (zweite Runde nach Alex' „bitte die offenen Punkte beheben")

Zusätzlich behoben: M5 (eine geänderte Vorgabe gilt, wenn der Wert in der Einstellungsdatei nie verändert wurde; kein Handgriff am Server nötig – offline nicht eigens getestet), K1, K4, K6, K7, K9, K10, K12, K13, K14.

Bewusst nicht angefasst:

- **K8 (Regelfrage):** Der Rückstand kostet Vertragszins plus Aufschlag und steckt zugleich in der Restsumme, auf die der Vertragszins läuft. Das Regelwerk nennt nur das Erste. Entscheidung offen, vorher mit der Bank-Sitzung abstimmen.
- **K11:** Meldungen des alten Hofs nach einem Hofwechsel und die Jahresplanung aller Höfe bei jedem Spieler – Umbau im Kern, nach dem Test.
- K4 nur teilweise: Ohne Antwort der Vorab-Auskunft wird weiter gesendet (sonst wäre Finanzieren eine Sackgasse, falls der Antwortweg im Spiel nicht funktioniert).

### Nachtrag 0.4.92 (nach Alex' Test von 0.4.91, dist/feedback-0.4.91-alex.md)

Gebaut: Darstellung der Bank-Seiten (Überschriften, Bezeichnung links und Wert rechts, kein Streifenmuster und keine grüne Auswahlzeile im Detailfeld, keine Spalte „Achtung"), Testhilfen als eigener Bereich „Testhilfen Bank" in Alltagssprache mit Fenster nach jedem Druck, Admin-Anmeldung im Reiter Verwaltung (ungetestet: Ereignis GetAdminEvent und Eingabefenster sind abgeleitet), Bankpost mit Zusage- und Dispo-Briefen, Testanleitung neu.

Offen für Alex (Regelfrage, bewusst nicht geändert):

- **F-22 Gebrauchte mit sehr niedrigem Verkaufswert (LEMKEN Juwel 6: Preis 8.100, Verkaufswert laut Spiel 465):** Die Bank rechnet ihre Sicherheit aus dem echten Verkaufswert (Quelle Spiel). Das kleine Geschäft (50 % Anzahlung, Kredit bis 20.000) gilt aber unabhängig von der Sicherheit; hier sind rund 4.000 so gut wie ungedeckt, und bei einem Verkauf muss der Hof den Rest aus der eigenen Kasse zahlen (Verkauf nur mit Ablösung). Vorschlag: Das kleine Geschäft nur, wenn der Verkaufswert mindestens ein Viertel des Kredits deckt; sonst Gegenangebot mit höherer Anzahlung oder Ablehnung mit „Das Gerät ist zu wenig wert". Entscheidung bei Alex.
- **Bankpost war leer (Alex' Lauf):** Ursache nicht gefunden – der Monatsbrief entsteht nur bei eingezogenen Raten, und für Zusage und Dispo-Antwort gab es bis 0.4.91 keine Briefe. Beides steht jetzt in der Post; jeder Brief schreibt außerdem `Bankpost Hof n: Brief …` ins Server-Log.

### Nachtrag 0.4.93 (nach Alex' Test von 0.4.92)

- Admin-Anmeldung im Reiter Verwaltung entfernt (nicht belegbar, kein Eintrag im Server-Log); der Reiter nennt jetzt den Weg über die Hofverwaltung des Spiels.
- Testhilfen: vier Einträge mit je zwei Knöpfen; das Fenster nach „Einstufung neu rechnen“ sagt, warum sich nichts bewegt (Alex hatte nur Einnahmen eingetragen, aber nicht „Ein Jahr länger Kunde sein“: die Bank kannte den Hof erst 3 Monate und setzt bis 6 Monate „vorsichtig“ als Obergrenze).
- Briefe auch bei Testhilfen, wenn sich die Akte ändert. Steuerberater „bestellt“ steht jetzt in der Einstufung.
- Ablehnung „kleines Geschäft zu teuer“ ist ein eigener Grund (Alex' REX 4 GT, 42.500 €: 50 % Anzahlung = 21.250 > Deckel 20.000). „Alles zurücksetzen“ leert den Zähler für das kleine Geschäft schon seit 0.4.91 (die Akte wird neu angelegt).
