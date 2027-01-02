# FS25_Hofwirtschaft

Wirtschaftspaket für Landwirtschafts-Simulator 25 (ab 1.26) auf Basis der Mods FS25_RedTape („Papierkram") und
FS25_BankCredit. Einzelspieler, Mehrspieler und Dedicated Server. Offline, im Spiel (Einzelspieler mit
Bild) und auf dem Dedicated Server getestet; noch nicht mit zwei Spielern zugleich. Offenes steht in
`ENTSCHEIDUNGEN-OFFEN.md`.

## Was drin ist

- **Bank:** Fahrzeuge finanzieren (auch gebraucht, mit Wunschfarbe und Kennzeichen), Hofdarlehen, Dispo beim
  Einkaufen, Festgeld, Einstufung, Mahnungen mit Schonung abwesender Höfe und Verwertung als letzter Stufe.
- **Startpakete:** Ein neu gegründeter Hof kann in den ersten 3 gespielten Monaten ein Paket wählen oder
  „Normal starten“ (nur Hofleiter, Reiter „Bank und Verträge“). Details unter „Neu in 1.1.0“.
- **Amt:** Bau-Zuschüsse mit Aussicht (Antragswesen und Gebäude-Zuschüsse stammen aus FS25_RedTape von Ozz,
  die Mod bleibt unverändert), Steuer-Vorauszahlungen, Steuerberater.
- **Richtlinien und Programme:** Fruchtvielfalt, Winterbedeckung, Hauptuntersuchung; Förderprogramme und
  Leihmaschinen aus dem Händlerbestand.
- **Betrieb:** Helferlöhne, Versicherung gegen Schäden und echte Unwetter, Pacht, Preisniveau.
- **Menü:** eine Seite „Büro" im Spielmenü. Wenige Meldungen: je Monat eine Sammelmeldung, Fenster nur
  für Antworten auf eigene Anfragen und die letzte Warnung der Bank.

## Neu in 1.13.0: Vorhaben zum Aussuchen und Anpacken

Braucht FS25_Auftragsketten 0.19.0.

- **Auswahl:** Je Art (Schlepper, Saat, Ernte, Futter, Transport, Lader, Forst, Gespann) stehen drei Maschinen zur Wahl,
  dazu die Größen Klein, Mittel und Groß. Größer heißt mehr Anteil und mehr Arbeit je Etappe.
- **Gespann:** zwei Maschinen, dafür beide kleiner. Zusammen sind sie etwa 30 % weniger wert als eine einzelne.
- **Abwechslung:** Eine Geschichte kommt erst wieder, wenn die anderen dran waren.
- **So geht's:** Jede Aufgabe sagt Schritt für Schritt, was zu tun ist, mit Menüweg und Preis.
- **Rückmeldung:** Nach jedem Schritt steht da, wie viel noch fehlt. An der Abladestelle sagt das Spiel, warum etwas
  nicht angenommen wird (kein Stamm, zu leicht, zu weit weg).
- **Abladen:** anhalten und sitzen bleiben, Stämme und Ballen auch festgezurrt. Gelöst wird nur, was abgegeben wird.
- **Karte:** Abladestelle mit Bild der Person, Zeichen am Boden, „Auf Karte zeigen“.
- Bäume, die ihr für eine Aufgabe fällt, zählen beim Amt nicht als gefällt.
- Die Aufgabe „Zaun nachziehen“ gibt es nicht mehr; laufende gelten als erledigt.

Neu im Spiel geprüft: Auswahl, Stand und Anleitung, Bäume fällen, Stamm abgeben, Tanken, Reparieren, Lackieren, Pflanzen
und Futter zählen, Karte und Meldungen. Weiter offen: zwei Spieler gleichzeitig und die englische Oberfläche.

## Neu in 1.12.0: Die Leute von nebenan

Braucht FS25_Auftragsketten 0.18.0 (mit 0.15.0 läuft der Rest der Mod, die Vorhaben werden aber nicht angeboten).

**Was man tut.** In einem Vorhaben erarbeitet sich der Hof über mehrere Etappen eine große Maschine. Dahinter
stehen Menschen aus dem Dorf: hinfahren, reden, entscheiden. Wenn euer Hof so weit ist, meldet sich jemand.

**Wohin.** Henning steht im Werkstatthof hinter der Wagnerei, Dr. Sommer am Viehhandel. Vor der Person **R**
drücken („Mit Henning reden“). Im Gespräch sucht ihr die Maschine aus (Fenster mit Bildern), nehmt an, bezahlt
die Rechnungen und holt am Ende ab. Die Maschine steht dann beim Fahrzeughändler. Diese Plätze gibt es auf der
US-Karte des Grundspiels; auf anderen Karten geht alles über die Menüs.

**Menüwege.**
- **Hof > Heute** (mit FS25_ServerRules): wer wartet, was fehlt, mit „Auf der Karte zeigen“.
- **Auftragsbuch > Angebote > Besonderes**: annehmen, bezahlen, ansehen.

**Regeln.**
- Eine Etappe besteht aus einer Rechnung, einem Teil für das Feld und einem Teil für die Tiere.
- Rechnung bezahlt und beide Teile fertig: Es geht am nächsten Monatswechsel weiter. Manche Etappen brauchen
  länger oder warten auf ihre Jahreszeit.
- Rechnung bezahlt und nur ein Teil fertig: **„Mach du den Rest“**. Das dauert einen Monat länger.
- Eine laufende Etappe verfällt nicht. Auch das erste Angebot eines Hofs bleibt liegen, und was ihr davon nicht
  nehmt, kommt später wieder. Spätere Angebote warten drei Monate.
- Einige Vorhaben haben eigene Regeln (zum Beispiel richtet sich eines nach den Jahreszeiten); sie stehen dabei.
- „Vorhaben beenden“ gibt die Hälfte des bezahlten Teilegelds zurück.

**Kosten.** Bei einer erarbeiteten Maschine zahlt ihr einen eigenen Anteil (20 %, bei sehr großen Höfen in
späteren Jahren 25 %) in Raten, eine Rechnung je Etappe. Zwei Jahre lang bringt ein Weiterverkauf höchstens das,
was ihr bezahlt habt: kein Gewinn.

**Mehrspieler.** Das Vorhaben gehört dem Hof, alle sehen denselben Stand. Annehmen, Maschine wählen, bezahlen,
„Mach du den Rest“ und Abholen darf, wer das Geldrecht des Hofs hat.

Dazu gibt es ein paar Dinge, die ihr selbst herausfindet.

**Außerdem:** Eine vorzeitig abbezahlte Finanzierung zählt bei der Bank wie eine durchgelaufene (ab drei
gezahlten Raten).

**Stand der Prüfung.** Im Spiel gesehen: Personen, Gespräche, Auswahl und Stand der Vorhaben, Übergabe, die
Menüstellen; auf dem Dedicated Server ohne Mitspieler Annehmen, Bezahlen, Monatswechsel, Speichern und Neustart.
Noch nicht getestet: zwei Spieler gleichzeitig, „Mach du den Rest“, die englische Oberfläche und kleine Bildschirme
(1280 x 720).

## Office page, more village notes, village project (1.9.0)

- The menu page is now called **Office** and has the tabs Money, Start package, Funding, Authority, Year and,
  for admins, Administration. The separate Funding page is gone; its cards are a tab of the Office page.
  If the cards cannot be built, the old separate page stays.
- Yearly choices sit next to the entry they belong to.
- With a ServerRules version that collects them, the bookings of the new month are part of its single message.
- Village board: many more notes for field, animals and forest, matched to the season and to what the farm has.
  Field work counts on your own land only, and filler notes no longer repeat all the time.
- Village project: finished notes help to build a site on the map, for all farms together (maps with that building
  site).
- Not tested in the game.

## Village board and clear rules (1.8.0)

- Village board: small optional tasks from the village. Nobody has to take one; missing one costs nothing.
- Only what you do after accepting counts. Own produce only. The thank-you is paid at the next month change.
- Counts on its own, independent of FS25_RedTape, and can be switched off in the administration.
- With ServerRules the notes are on the "Today" page, the goals of the month run out while the board runs, and the
  month change is told in one ServerRules message. With Contract Chains the neighbours of the map sign the notes.
- Rules of the office: six clear groups, a warning before the first fine, mail and field history. Prices and
  strictness are unchanged.
- Not tested in the game.

## Fixes (1.7.1)

- With the "Today" page the join sentence that pointed to the hidden Overview tab is no longer listed.
- Outside normal operation Hofwirtschaft takes no mail, so other mods show their messages themselves.
- "Where" in the Today list now names the real tabs "Farm management" and "Start package".
- Known difference to the plan: at the month change there are still two messages, the Hofwirtschaft bookings and the
  ServerRules month message.
- Not tested in the game.

## Today list and mail (1.7.0)

Needs the "Today" page of ServerRules. Without it the mod behaves as before (Overview tab, sleep question).

- Hofwirtschaft delivers its lines to "Today": must do (account too low, rules due this month, loan machine being
  collected, application deadlines, starter package behind), worth doing (running support with progress) and long
  term (starter package, bank goal, yearly choices in January). The Overview tab is hidden; charges and the money
  situation are on "Bank and contracts".
- Mail: one saved list per farm (60 entries, read ones are dropped first). Other mods can post to it. On screen only
  warnings and answers to your own actions appear.
- A new support task with a loan machine exists only if the premium is at least 1,500 €; below that the same machine
  is a free test. Running and already offered tasks are unchanged.
- The crop of the year is greyed out without "Accept" if the farm has too little land.
- Not tested in the game.

## Funding page (1.6.0)

A new page in the in-game menu, **Funding**, brings all support into one place.

- Three tabs: **Offers**, **Running** and **Grants**.
- One column of large cards with a picture, a coloured stripe and word, the sender, a title and four lines:
  what you get, what you do, until when, and what happens at the end. Tasks show a progress bar.
- Offers you cannot take are greyed out and say why.
- The buttons at the bottom belong to the selected card and always ask before they act. Mouse, keyboard and
  controller work as on the Hofwirtschaft page.
- "My farm" only keeps a short pointer to the new page.
- Red Tape's own subpages for schemes and grants are hidden because the new page shows the same things. The
  setting `rtSeitenAus` (0 = show them again) switches this off. Red Tape itself is not changed, and if the page
  cannot be installed the subpages stay visible.

The page has not been tested inside the game yet.

## My farm: rules and tax

- Rules are shown in six groups (barn, slurry and manure, crop rotation, soil in winter, machine inspection, forest):
  what is required, how you stand, when the next check is and what is at risk.
- Nothing got easier. Checks, deadlines and fines are the same. The only change: before the first fine of a Red Tape
  rule there is always one warning.
- Warnings, fines and payments appear in the post. The fields show the last harvests.
- Red Tape's own menu page is hidden. A switch in the administration tab brings it back.

These changes have not been tested inside the game yet.

## Neu in 1.5.4

- **Mehrere Leihgeräte gleichzeitig:** Bei den Förderprogrammen könnt ihr bis zu drei verschiedene Geräte zugleich testen, zum Beispiel Schlepper und Sämaschine. Bisher ging nur eines.
- **Absage vor der Anmeldung:** Geht ein Gerätetest gerade nicht, sagt ein Fenster sofort warum und was hilft. Vorher hieß es „steht am Shop“, und das Programm blieb unter „Aktiv“ stehen.
- **Lieferung:** Ist am Shop kein Platz oder lässt sich die Maschine nicht laden, kommt die Meldung sofort statt erst zum Monatswechsel.

## Neu in 1.5.3

- **Fehler beim Beitritt behoben:** Nach dem Laden stand man in der Karte und kam nicht mehr heraus (seit 1.5.2).

## Neu in 1.5.2

- **Nur noch eine Bank-Seite:** Die Menüseite von FS25_BankCredit ist ausgeblendet, solange die Hofwirtschaft die Hofdarlehen macht.
  Sie zeigte einen Kreditrahmen, der hier nicht gilt. Alles Nötige steht unter Büro, „Geld“.

## Neu in 1.5.1

- **Geschenkte Maschinen** aus dem Auftragsbuch (FS25_Auftragsketten 0.13.0) zählen beim Startpaket nicht als eigene
  Anschaffung. Sonst unverändert.

## Neu in 1.5.0

- **Eine Liste für alles:** „Was steht an?“ zeigt oben, was diesen Monat noch verfällt, darunter Monatsziele, Feldarbeit und Ställe (mit FS25_ServerRules) und dann die Abbuchungen. Zwei Knöpfe öffnen direkt das Auftragsbuch und „Unser Hof“.
- **Zuschuss im Baumenü:** Die Rückfrage nennt eure Aussicht für dieses Gebäude. Auf der Seite steht, ab welcher Bausumme es Zuschüsse gibt, wo man sie beantragt und ob gerade schon ein Antrag läuft.
- **Auf ruhigeres Tempo abgestimmt:** Wartezeiten bei der Bank, die Antragsfrist für den Maschinen-Zuschuss und die Auflage beim Dauertest passen jetzt zu etwa zwei Spielmonaten je Abend. Beträge und Strenge sind gleich geblieben, laufende Verträge auch.
- **Förderprogramme** zeigen vor der Anmeldung, ob sie zu eurem Hof passen und woran es sonst fehlt.
- **Klarere Texte** an den Stellen, an denen Testpersonen ohne Vorwissen hängen blieben. Beim Startpaket steht in den ersten drei Monaten „noch früh“ statt einer Hochrechnung.
- **Jahresabschluss:** „Schulden bei der Bank“ zählt jetzt auch Hofdarlehen, Startpaket-Darlehen und finanzierte Maschinen.

## Neu in 1.4.0

- **Bau-Zuschuss mit Aussicht:** Die Seite zeigt, wie gut die Chancen für Ställe, Silos und Hallen, Fabriken und andere Gebäude stehen. Es zählt, ob der Bau zum Betrieb passt (Tiere, eigene Felder, eigene Fabriken), wie lange der Hof dabei ist, wie viel eigenes Geld da ist und was die Bank von ihm hält. Pflicht sind nur noch keine offene Verwarnung oder Mahnung und ein Viertel eigenes Geld. Sagt das Amt nein, nennt es die Gründe und was hilft.
- **Förderhöhe:** 25 bis 45 % der Bausumme. Anträge, die schon laufen, werden nie schlechter behandelt als vorher.
- **Maschinen-Zuschuss:** 15 bis 25 %, mehr bei Maschinen, die zum Betrieb passen. Schon vorgemerkte Käufe behalten 20 %.
- **Bank:** Höher stuft sie nur ein, wenn in den letzten gespielten Monaten Geld aus dem Betrieb kam. Winter und Monate ohne euch zählen nie dagegen, heruntergestuft wird dadurch niemand.
- **Erinnerungen** nennen den Eurobetrag, um den es geht.

## Neu in 1.3.2

- **Vor dem Schlafen:** Steht in diesem Monat noch etwas offen, fragt das Spiel vor dem Schlafen nach und nennt es. Dieselbe Liste steht oben in „Was steht an?“, auch mit den Fristen aus Auftragsketten und den Ställen aus ServerRules, wenn diese Mods dabei sind.
- **Gekaufte Ballen, Dünger und Saatgut zählen genau einmal.** Bisher zog das Startpaket Ballen doppelt ab, und die Bank zählte solche Käufe doppelt als Kosten. Laufende Spielstände werden einmal berichtigt.
- **Startpaket-Seite:** Da steht, welches Geld zählt und welche Monate zählen. Eine Hochrechnung gibt es erst nach drei Monaten.
- **Maschinen-Zuschuss:** Die Frist steht als Monat da, im letzten Monat „nur noch diesen Monat“.
- **Kultur des Jahres:** Man sieht, wie viel eigene Fläche nötig ist und wie viel der Hof hat. Vor dem Kauf der Leihmaschine steht klar da, welcher Preis jetzt gilt.
- **Mein Hof:** Programme und Zuschüsse stehen oben, die Richtlinien darunter. Hinweise nennen Themen statt Nummern.
- **Halbzeit-Belohnung:** Das versprochene zweite Gerät wird nicht mehr abgelehnt, wenn die kleinen Geschäfte des Jahres schon verbraucht sind.

## Neu in 1.3.1

- **Kultur des Jahres:** Wer mitten in der Erntezeit mit Leihmaschine mitmacht, bekommt die Maschine sofort und nicht erst am nächsten Monatswechsel. Ist am Shop kein Platz, sagt die Meldung das. Auf der Seite steht, wann die Maschine kommt.
- **Förderprogramme:** Nach der Anmeldung steht da, wie es bei diesem Programm weitergeht. Bisher kam immer „Holen Sie alle Fahrzeuge im Shop ab“, auch ohne Fahrzeug.
- **Kultur des Jahres schon ab 2,5 ha** (bisher 3 ha).
- **Leihmaschine nie bekommen?** Dann gibt es im Dezember die volle Prämie.
- **Startpaket:** Bei Tierzielen steht dabei, welche Tiere ab welchem Alter zählen.

## Neu in 1.3.0

- **Startpaket im eigenen Reiter:** da, solange ihr wählen könnt oder ein Paket läuft. Links geordnet in „Ohne Versprechen“, „Mit Versprechen“ und „Nachlesen“, rechts klar getrennt: was ihr schaffen müsst, was ihr euch aussucht, was es kostet.
- **Bank und Verträge aufgeräumt:** Konto, Geld leihen, Sparen und Ziele, Versicherung und Verträge.
- **Startpakete strenger und im Verhältnis:** Klein, Mittel und Groß verlangen jeweils deutlich mehr als die Größe davor. Schon unterschriebene Verträge behalten ihre Werte. Die Strafen sind unverändert.
- **Fortschritt sehen:** Die Einstufungsseite zeigt, was bis zur nächsten Stufe fehlt. Die Wunschmaschine kennt fünf Schritte von „am Anfang“ bis „jetzt machbar“.
- **Halbzeit auf Kurs:** Wer im Startpaket zur Halbzeit auf Kurs ist, darf einmal ein zweites kleines Gerät auf Raten kaufen.
- **Jahresziel mit der Bank:** ab Einstufung „gut“, freiwillig, drei zur Wahl. Geschafft: ein Jahr lang etwas weniger Zins. Nicht geschafft: nichts passiert.
- **Versicherung:** Die Preise stehen jetzt auch bei einem ganz neuen Hof da.

## Neu in 1.2.1

- **Startpaket-Seite nur noch halb so lang:** Oben steht, dass es freiwillig ist. Je Größe stehen dort nur Versprechen, Kosten, Belohnung und Strafe. Regeln und Einzelheiten stehen einmal unter „Das Kleingedruckte“.
- Nach einer eigenen Finanzierung kommt kein Brief mehr, dass die Bank „nur noch bis …“ mitgeht.
- Mahnung und Kündigung erscheinen auch als eigene Meldung und gehen nicht mehr in der Monatsmeldung unter.
- Ein Jahr mit Mahnung nennt die Bank nicht mehr „ein gutes Jahr“.
- **Gleichbleibend gut heißt gleichbleibend eingestuft:** Ohne benennbaren schwachen Punkt stuft die Bank niemanden mehr zurück. Bisher konnte ein Hof mit einer Ernte im Jahr eine Stufe verlieren, obwohl er so viel einnahm wie im Vorjahr.
- **Schlupfloch zu:** Solange das Hofdarlehen nicht verbaut ist, geht kein Geld an andere Höfe.
- Klarere Gründe in den Briefen, und der Hinweis zum Steuerberater sagt, wo man ihn bestellt.

## Neu in 1.2.0

Die Bank sieht jetzt, wie ihr wirtschaftet.

- **Einstufung folgt dem Betrieb:** Es zählen Einnahmen (Aufträge, Ernte, Tiere, Produkte), laufende Kosten, Kontoführung und pünktliche Raten. Läuft es schlechter, kommt erst ein Brief mit Grund und Gegenmittel. Bleibt es so, geht die Einstufung langsam runter, langsamer als sie hochgeht.
- **Status erarbeiten:** Am Anfang gibt es ein kleines Gerät auf Raten. Das nächste erst, wenn das erste bezahlt ist oder der Hof mehr einnimmt. Wie viel insgesamt auf Raten geht, hängt am Jahresumsatz und an der Einstufung.
- **Ihr seht, wie weit die Bank mitgeht** („zurzeit bis etwa …“) und was euch weiterbringt. Wird es mehr, schreibt sie euch.
- **Neu: die Wunschmaschine.** Im Kauffenster vormerken. Die Bank sagt, wie weit ihr weg seid, und meldet sich, sobald es geht.
- **Hofdarlehen streng:** immer nur eines, ein Fünftel eigenes Geld, in sechs Monaten in Gebäude oder Land verbauen, sonst holt die Bank den Rest zurück. Nach einem Jahr könnt ihr aufstocken. Gebäude und Land gibt es weder auf Raten noch auf Dispo.
- **Startpaket** blockiert nicht mehr jahrelang jede andere Finanzierung.
- **Strafen gerechter:** Wer ein paar Abende nicht da ist, verliert nicht ohne Warnung Maschinen. Ein gekündigter Dispo wird ein Ratenplan. Dafür sind Schlupflöcher zu: Geld an den anderen Hof schieben, Festgeld verstecken, Konto knapp im Minus halten.
- **Zu zweit:** Alle auf dem Hof sehen neue Verträge mit Namen. Wer später kommt, erfährt, was es Neues von der Bank gibt.
- **Aufträge zählen sichtbar:** in der Akte und im Jahresgespräch, auch wenn der Lohn eine Maschine war.

## Neu in 1.1.2

- Neue Höfe bekommen Maschinen auf Raten bis 52.000 € (20 % Anzahlung, zwölf Monate nur Zinsen), wie es „Normal starten“ verspricht.
- Vor Finanzierung und Hofdarlehen steht, dass es danach kein Startpaket mehr gibt. Die Bank erinnert beim Gründen und jeden Monat an die offene Wahl.
- Startpaket: Selbst gekaufte Maschinen zählen dauerhaft mit mindestens 85 % vom Kaufpreis. Bisher konnte ein erreichtes Maschinenziel nur durch das Altern der Maschinen wieder verfehlt werden.
- Startpaket erst in der Nachfrist geschafft: keine Strafe, aber auch kein Schuldenerlass. Der Vertrag sagt das jetzt deutlich.
- Im Laden gekaufte Paletten und BigBags werden beim Startpaket jetzt wirklich von den Einnahmen abgezogen und gelten nicht mehr als Fahrzeugkauf.
- Startpaket „Müllerin“: Gemüse aus Gewächshäusern zählt nicht als Fabrikware.

## Neu in 1.1.1

- Auf der Seite der Startpakete fehlten die Überschriften („Klein: +150.000 €, 12 Monate“), die wählbaren Versprechen und die Restlaufzeit.
- Die Rückfrage vor dem Unterschreiben fragt nur noch einmal und nennt keine abgelehnte Mutkarte mehr.

## Neu in 1.1.0

Alle Zahlen sind vorläufig. Im Spiel ungetestet, geprüft ist nur offline.

- **Startpakete:** erst „Wer bist du“ (Jungbauer, Lohnunternehmer, Milchbäuerin, Müllerin, Viehhalter,
  Molkerei-Vertrag), dann „Wie groß“ (Klein, Mittel; Groß kommt später), dann die Versprechen. Alles Geld kommt
  sofort. Knapp verfehlt: 6 Monate Nachfrist, fehlendes Geld doppelt verdienen. Verfehlt: Strafe in Raten, Zins
  höher, bei Mittel zusätzlich der ganze Kredit in 18 Monaten zurück und eine Zusatzrate von 35 %.
- **Mutkarte (freiwillig):** ein Zusatzversprechen mit Schuldenerlass als Lohn und kleiner Strafe, ohne Einfluss
  auf den Hauptvertrag. Drei Karten brauchen FS25_Auftragsketten.
- **Insolvenz:** Zahlt man nicht, holt die Bank erst Maschinen, dann Land. Ist nichts mehr zu holen, wird alles außer
  dem Hofplatz verwertet (auch Tiere, Gebäude, Silo-Inhalt), Neuanfang mit 25.000. 36 aktive Monate lang geht je
  12 Monate alles über 96.000 an die Bank. Die Schuld bleibt beim Spieler, auch wenn der Hof gelöscht wird.
- Die Zahlen stehen nur in `scripts/bank/BankPakete.lua`, erzeugt aus `tools/pakete.json` mit
  `python tools/pakete.py <neue pakete.json>`.

## Neu in 1.0.2

- Mehrere Spieler: Drücken zwei gleichzeitig, wird nur einmal gebucht. Der zweite bekommt eine Antwort.
- Ein gelöschter Hof hinterlässt keine Buchungen mehr für einen neuen Hof mit derselben Nummer.
- Bedienung ohne Maus: Das Finanzierungsfenster hat sofort den Fokus, von der Liste kommt man zu den Reitern.
- Kultur des Jahres nimmt Saat- und Erntezeiten der Karte. Monatsnamen passen auch auf Karten der Südhalbkugel.
- Kürzere Fenstertitel, lange Fahrzeugnamen und hohe Beträge passen in jedes Fenster.

## Neu in 1.0.1

- Keine Raten mehr für BigBags, Paletten, Ballen und IBC.
- Finanzieren zeigt, was jetzt vom Konto geht, samt Liefergebühr (FS25_storeDeliveries); die Bank prüft das mit.
- Bank: Fehler bei Festgeld, Dispo, letzter Rate, Verzugszins und Rückfragen behoben; Knöpfe und Meldungen sagen
  deutlicher, was passiert.
- Programme: Nimmt die Bank ein bezuschusstes Fahrzeug, geht der Zuschuss anteilig zurück; keine Gebühr für fehlende
  Leihmaschinen; kein doppeltes Programm derselben Gruppe.
- Robuster bei Ladefehlern und fehlerhaften Netzpaketen.

## Voraussetzungen

| Mod | Freigegebene Version |
|---|---|
| FS25_RedTape | 1.0.3.0 |
| FS25_BankCredit | 1.1.0.1 |
| FS25_FieldLeasing (nur für die Feldpacht, standardmäßig aus) | 1.0.0.1 |

Fehlt eine Mod oder ist ihre Version nicht freigegeben, ruhen die Teile, die sie brauchen; das Menü nennt den
Grund. Freigaben, Module und Bausteine stehen in `modSettings\FS25_Hofwirtschaft\hofwirtschaft.xml` auf dem Server;
Module und Bausteine lassen sich auch im Reiter „Verwaltung" schalten (nur Admins). Server und alle Spieler brauchen
Soll das Dorfbrett auslaufen, schaltet man dort nur die neuen Zettel ab: angenommene laufen dann zu Ende.
dieselbe Datei der Mod. Spielstände ab 0.4.93 werden ohne Verlust übernommen. Kann die Mod einmal nicht speichern,
bleibt der zuletzt gute Stand im Spielstand.

Vor dem Entfernen der Mod: Reiter „Verwaltung" → „Mod abschalten", speichern, dann `tools\pruef-abbau.ps1` auf den
Spielstandordner.

## Einspielen auf dem Spieler-PC

Spiel vorher beenden, dann in PowerShell:

```powershell
irm https://raw.githubusercontent.com/VitaCuraHUB/FS25_Hofwirtschaft/main/install.ps1 | iex
```

Wieder entfernen:

```powershell
irm https://raw.githubusercontent.com/VitaCuraHUB/FS25_Hofwirtschaft/main/uninstall.ps1 | iex
```

## Bauen und Testen

Bauen (Prüfungen, Offline-Tests, Zip nach `dist\`):

```powershell
powershell -ExecutionPolicy Bypass -File tools\build.ps1
```

Nur prüfen, ohne Zip: zusätzlich `-NurPruefen`. Nur die Offline-Tests (Lua 5.1 über lupa, Umgebung
`C:\GameServer\tools\venv-lua`), auf Wunsch je Ordner (`core`, `bank`, `amt`, `btr`, `rl`, `pg`, `brett`):

```powershell
C:\GameServer\tools\venv-lua\Scripts\python.exe -I tests\run.py
```

`tests\core\test_20_gesamt.lua` spielt 24 Monate mit zwei Höfen und vier Spielern durch,
`tests\core\test_21_altstand.lua` lädt Spielstände aus 0.4.93 (`tests\daten`).

## Versionen

`0.x.9y` sind Testversionen (mit Testhilfen und Probe-Modul), alle anderen Nummern normale Versionen. Die Nummer
steht in `modDesc.xml` und als `HW.VERSION` in `scripts\core\HW.lua`; `build.ps1` bricht ab, wenn beide nicht
zusammenpassen.

Letzte Testversion (0.4.93, passt nicht zu einem Server mit 1.0) auf einer Kopie der Welt einspielen und wieder entfernen (PowerShell):

```powershell
irm https://raw.githubusercontent.com/VitaCuraHUB/FS25_Hofwirtschaft/main/install-test.ps1 | iex
```

```powershell
irm https://raw.githubusercontent.com/VitaCuraHUB/FS25_Hofwirtschaft/main/uninstall-test.ps1 | iex
```

Log-Zeilen der Hofwirtschaft vom Spieler-PC in die Zwischenablage legen (nichts wird hochgeladen):

```powershell
irm https://raw.githubusercontent.com/VitaCuraHUB/FS25_Hofwirtschaft/main/test-log.ps1 | iex
```

## Weiteres

- Vertrag zwischen Kern und Modulen: `scripts/core/HW.lua` und `MODULE-ANLEITUNG.md`
- Abweichungen vom Bauplan (`C:\AlexGameserver\docs\HOFWIRTSCHAFT-BAUPLAN.md`): `ABWEICHUNGEN.md`
