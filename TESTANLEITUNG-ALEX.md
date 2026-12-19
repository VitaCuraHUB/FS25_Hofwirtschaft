# Hofwirtschaft testen – Anleitung für Alex (Testversion 0.3.91)

Du testest wieder auf der **Kopie** deiner Welt. Neu ist vor allem die Seite: oben Reiter mit Pfeilen, rechts oben dein
Kontostand, links eine Liste, rechts die Einzelheiten zum markierten Eintrag. Was du mit dem Eintrag tun kannst,
steht als Knopf unten in der Fußleiste (bei vielen Möglichkeiten: „Weitere Aktionen").

Wichtig für den Reiter **Verwaltung**: Du musst im Spiel als **Admin angemeldet** sein, sonst steht dort nur ein Hinweis.

| # | Was du tust | Worauf du achtest |
|---|---|---|
| 1 | Verbinden, Spielmenü öffnen. | Steht **Hofwirtschaft** jetzt **vor** den Einstellungen (die Einstellungen ganz am Ende)? |
| 2 | Seite öffnen, oben die fünf Reiter anklicken, auch einmal mit den Pfeilen wechseln. | Sieht es aus wie bei Papierkram: Reiterleiste, Kontostand rechts oben, Liste links, Einzelheiten rechts? Ist etwas abgeschnitten oder überlappt? |
| 3 | Reiter **Mein Hof**: ein paar Richtlinien links anklicken. | Stehen die Namen richtig da (kein „Missing …")? Steht bei deinem Hof jetzt, dass du Äcker hast? |
| 4 | Reiter **Verwaltung** → Eintrag „Status abrufen" → Knopf unten. Danach Eintrag „Modul rl" → „Weitere Aktionen" → „Test rl: messung". | Rechts erscheinen Zeilen vom Server. (Der Messung-Test schreibt nur ins Server-Log.) |
| 5 | Verwaltung → „Einführungsphase" → Knopf „abschalten". Dann „Zeitraffer" → Knopf „bis zum nächsten Monatswechsel", Menü schließen, warten. | Die Zeit rast und wird von selbst wieder normal. Es kommt **eine** Zeile „Monatsabrechnung". |
| 6 | Reiter **Übersicht**: „Was steht an?" und „Letzte Meldungen" ansehen. | Stehen bei den Kreditraten richtige Zahlen (kein „%s")? |
| 7 | Reiter **Bank und Verträge** → „Konto, Dispo und Festgeld" → „Weitere Aktionen" → Festgeld anlegen. | Es kommt erst eine Rückfrage, dann die Auswahl, danach eine kurze Meldung der Bank. Das Festgeld steht **einmal** in der Liste. |
| 8 | Reiter **Jahr** → „Versicherung" → Knopf „Auswahl ändern" → „Basis". | Die Wahl steht sofort rechts als „gewählt". |
| 9 | Papierkram öffnen → Förderprogramme. | Stehen dort unsere Programme (z. B. Maschinentest) mit Beschreibung und **Bild der Maschine**? In der Richtlinienliste steht vor jedem Namen ein kurzes Zeichen: (+) gilt, (-) nicht betroffen, (!) Achtung. |
| 10 | Im Laden ein Fahrzeug aussuchen, das **mehr kostet, als du auf dem Konto hast**. Im Kauffenster gibt es neben „Kaufen" den neuen Knopf **Finanzieren**: Anzahlung wählen, Laufzeit wählen (jede Zeile zeigt Zins, Rate und Gesamtzahlung), bestätigen. | Gibt es den Knopf? Kommt die Antwort der Bank? Bei Zusage: Steht das Fahrzeug beim Händler, und ist vom Konto **nur die Anzahlung** abgegangen? Unter **Bank und Verträge** steht es als laufende Finanzierung mit Rate, Restlaufzeit und Restsumme. |
| 10a | Bei der Finanzierung unten „Sondertilgung" probieren, dann das finanzierte Fahrzeug im Laden verkaufen wollen. | Nach der Sondertilgung: gleiche Rate, kürzere Laufzeit. Beim Verkauf: Reichen Erlös und Konto nicht für die Restsumme, lehnt die Bank ab und sagt, wie viel fehlt. Hängt das Verkaufsfenster danach? |
| 11 | Speichern. Zum Hauptmenü, **neu verbinden** (Spiel nicht beenden). Verwaltung → Zeitraffer bis zum Monatswechsel. | Wieder genau **eine** Monatsabrechnung, nichts doppelt. |
| 12 | Spiel beenden. In PowerShell den Log-Einzeiler ausführen (bekommst du von mir) und den Inhalt in den Chat einfügen. | – |

Wenn etwas komisch aussieht: Bildschirmfoto. Fehler sind hier erwünscht.
