# Hofwirtschaft testen – Anleitung für Alex (Testversion 0.2.92)

Du testest auf einer **Kopie** deiner Welt. Dort darf alles schiefgehen. Die Testversion bucht zur Kontrolle jeden
Monat 100 € ab und 40 € zu („Probe-Kosten", „Probe-Gutschrift") – das gehört nur zum Test.

Bedienung der neuen Seite: Im Spielmenü ganz rechts steht **Hofwirtschaft**. Unten gibt es drei Knöpfe:
**Nächster Reiter**, **Ausführen** (für die markierte Zeile, wenn sie mit „>" beginnt) und **Aktualisieren**.

| # | Was du tust | Worauf du achtest |
|---|---|---|
| 1 | Verbinden, Spielmenü öffnen, Seite **Hofwirtschaft** suchen. | Gibt es die Seite? Steht etwas in der Liste? |
| 2 | Mit **Nächster Reiter** einmal durch alle Reiter: Übersicht, Mein Hof, Bank und Verträge, Jahr, Verwaltung. | Sind es fünf Reiter? Kannst du die Zeilen lesen (nichts abgeschnitten, keine Zeile „Missing …")? |
| 3 | Reiter **Verwaltung**: Zeile „Status abrufen" markieren, **Ausführen**. Danach nacheinander die Zeilen „Selbsttest rl", „pg", „amt", „bank", „btr". | Unten erscheint „Antwort des Servers". Bei jedem Selbsttest steht „ok". |
| 4 | Verwaltung: „Einführungsphase abschalten (nur für Tests)" → Ausführen. | Die Zeile zeigt danach „0 Monate". |
| 5 | Verwaltung: „Test bank: g10" → Ausführen. | In der Antwort steht, ob das Konto ins Minus gehen **kann**. Dein Kontostand ist danach wie vorher. |
| 6 | Verwaltung: „Zeitraffer bis zum nächsten Monatswechsel" → Ausführen, Menü schließen, warten. | Die Zeit rast und wird am Monatswechsel von selbst wieder normal. Es kommt **eine** Zeile „Monatsabrechnung: …". |
| 7 | Reiter **Übersicht** und **Mein Hof** lesen. | Verstehst du, was fällig ist und welche Richtlinien für deinen Hof gelten? Stimmt es mit deinem Hof überein (Tiere, Äcker)? |
| 8 | Reiter **Bank und Verträge**: „Festgeld anlegen (Betrag und Laufzeit wählen)" → Ausführen, 25.000 € und 3 Monate wählen. Dann „Dispo beantragen". | Kommt eine Auswahl zum Anklicken? Steht das Festgeld danach in der Liste? Die Bank lehnt den Dispo ab (zu kurze Vorgeschichte) – ist der Text verständlich? |
| 9 | Reiter **Jahr**: Zeile „Versicherung" markieren → Ausführen (wechselt auf „Basis"). Zeitraffer bis zum Monatswechsel. Dann Verwaltung: „Test btr: schaden". | Unter **Bank und Verträge** steht der Vertrag mit Laufzeit und Kündigungstermin. Beim Test bekommt ein Fahrzeug einen Schaden, es kommt eine Meldung, und du bekommst Geld erstattet (minus Selbstbehalt). |
| 10 | Ein billiges Gerät im Laden kaufen und wieder verkaufen. Danach in **Mein Hof** nachsehen. | In der Übersicht zählt „Fahrzeuge: 1 gekauft, 1 verkauft". Je nach Preis steht der Kauf in „Mein Hof" unter den Programmen mit „Zuschuss beantragen". |
| 11 | Speichern. Zum Hauptmenü, **neu verbinden** (Spiel nicht beenden). Wieder Zeitraffer bis zum Monatswechsel. | Wieder genau **eine** Monatsabrechnung, keine doppelten Abbuchungen. Festgeld und Versicherung sind noch da. |
| 12 | Papierkram-Menü (RedTape) öffnen: Richtlinien und Programme ansehen. Zum Schluss Verwaltung: „Modul btr" → Ausführen (schaltet aus), noch ein Monatswechsel, wieder einschalten. | Stehen die neuen Richtlinien (z. B. „Mindest-Fruchtvielfalt") mit lesbarem Namen in der Liste? Ohne Modul btr kommt kein Helferlohn-Aufschlag. |

Wenn etwas komisch aussieht: Bildschirmfoto machen oder kurz aufschreiben, bei welchem Schritt. Fehler sind hier
erwünscht – dafür ist der Test da.
