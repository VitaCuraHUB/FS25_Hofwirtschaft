# Hofwirtschaft testen – Testversion 0.3.92

Zum direkten Einfügen in den Chat. Getestet wird auf der Kopie der Welt; für den Reiter „Verwaltung" musst du im Spiel als Admin angemeldet sein.

**Neu in dieser Version:** ein Fenster zum Finanzieren im Laden und ein Bestätigungsfenster, wenn du ein finanziertes Fahrzeug verkaufst.

1. Geh in den Laden und such dir ein Fahrzeug aus, das mehr kostet, als du auf dem Konto hast. Im Kauffenster gibt es neben „Kaufen" den Knopf **Finanzieren**. Drück ihn.
2. Es öffnet sich **ein Fenster**. Stell oben die Anzahlung und darunter die Laufzeit um. Achte darauf: Zins, Monatsrate und Gesamtzahlung müssen sich bei jeder Änderung sofort mit ändern.
3. Drück „Bei der Bank anfragen". Es kommt eine kurze Antwort: angenommen oder abgelehnt. Bei Zusage steht das Fahrzeug beim Händler, und vom Konto ist **nur die Anzahlung** abgegangen.
4. Öffne im Spielmenü **Hofwirtschaft → Bank und Verträge**. Dort steht das Fahrzeug als laufende Finanzierung mit Rate, Restlaufzeit und Restsumme.
5. Markier die Finanzierung und drück unten **Sondertilgung**, wähl einen Betrag. Danach: Restsumme kleiner, Rate gleich, Laufzeit kürzer.
6. Jetzt **verkauf das finanzierte Fahrzeug** – einmal über die Karte (Fahrzeug anklicken → Verkaufen) oder die Fahrzeugübersicht. Es muss **vor** dem Verkauf ein Fenster kommen: offene Finanzierung, Verkaufserlös, Differenz, dein Kontostand.
7. Drück im Fenster erst **Nein**: Es darf nichts passieren, das Fahrzeug ist noch da und nichts hängt.
8. Verkauf noch einmal und drück **Ja**: Das Fahrzeug ist weg, die Finanzierung ist aus der Liste verschwunden, und auf dem Konto fehlt genau die Differenz (oder du hast den Rest bekommen).
9. Finanzier ein zweites, teures Fahrzeug mit 0 % Anzahlung. Sorg dafür, dass du wenig Geld hast (zum Beispiel etwas anderes kaufen), und versuch es dann zu verkaufen. Das Fenster muss sagen, **wie viel dir fehlt**, und der Verkauf findet nicht statt.
10. Probier den Verkauf auch einmal direkt **im Laden** (Reiter Verkaufen), damit wir wissen, ob das Fenster auf allen Wegen kommt.
11. Hofwirtschaft → Verwaltung → Zeitraffer bis zum nächsten Monatswechsel. Danach muss bei der Finanzierung eine Rate weniger offen sein und das Konto um die Rate kleiner.
12. Spiel beenden und den Log-Einzeiler ausführen, den Inhalt in den Chat einfügen.

Wenn das Finanzierungsfenster nicht erscheint, sondern zwei einzelne Auswahllisten nacheinander kommen: bitte Bescheid sagen – das ist der Notbehelf, wenn das Fenster im Spiel nicht geladen werden kann.
