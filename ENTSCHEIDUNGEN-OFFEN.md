# Offene Entscheidungen und Prüfpunkte (Hofwirtschaft 1.0)

Stand 23.12.2026. Alles unten ist nach Empfehlung gebaut und läuft ohne deine Antwort. Zahlen der Bank stehen hier
absichtlich nicht (Regelwerk: `C:\AlexGameserver\docs\HOFWIRTSCHAFT-BONITAET-REGELWERK.md`).

## Entschieden und eingebaut

- Hofkredit direkt in unserer Bank; bewilligter Dispo gilt beim Einkaufen.
- Hagel und Sturm kommen vom Wetter im Spiel. Finanzierte Fahrzeuge in Wunschfarbe und mit Kennzeichen.
- Abwesende Höfe werden erst geschont, dann gemahnt. Als letzte Stufe verwertet die Bank auch nicht finanzierte
  Fahrzeuge, nie das letzte Zugfahrzeug (Schalter `B7 | verwertung`).
- Nur wichtige Meldungen: je Monat eine Sammelmeldung, Fenster nur für Antworten und die letzte Warnung.
- Läuft auf jeder Karte, mit frischem und altem Spielstand.

## Offene Fragen (Antwort nur, wenn es anders sein soll)

| Nr. | Frage | So ist es jetzt |
|---|---|---|
| O-1 | Bei der letzten Warnung: Dispo sofort weg oder mit einem Monat Frist? | sofort weg |
| O-2 | RedTapes Grasprämie ist je Hektar sehr hoch. Deckeln oder seltener anbieten? | unverändert; erst im Spiel nachmessen |
| O-3 | Eigenes Symbol der Mod in der Mod-Liste? | noch das der Auftragsketten |
| O-4 | Guthabenzins, Berater-Preise, Punkte für Stufe C: passen die Werte? | wie gebaut, alles in `hofwirtschaft.xml` änderbar |
| O-5 | Programme mit Maschine annehmen, kaufen, beenden: wer darf das? | nur mit dem Hofrecht „Fahrzeuge kaufen“ |
| O-6 | Dauertest vorzeitig beenden: kostet das etwas? | ja, Leihgebühr für die genutzten Monate; sofort zurück ohne Betriebsstunde ist frei |

## Bekannte Grenzen

- BankCredits eigene Seite verlangt bei Sondertilgung weiter ihre Gebühr; über unsere Seite ist sie kostenlos.
- Kein Dispo an der Einkaufsstation für Fahrzeuge; das Fenster „Kauf im Dispo" gibt es nur im Fahrzeug-Kauffenster.
- Land, Tiere und Landschaftsbau nie im Dispo.
- Bei Bündel-Käufen ist nur das erste Fahrzeug an die Finanzierung gebunden.
- RedTapes Bericht kann bei einer geschonten Richtlinie noch einen Betrag nennen, obwohl nur verwarnt wird.
- Der Grund einer Ablehnung steht in der Meldungsliste, nicht in RedTapes Ereignisprotokoll.
- Andere Versionen von RedTape oder BankCredit schalten die Teile ab, bis sie freigegeben sind (gewollt).

## Nur im Spiel prüfbar (ungetestet)

1. Finanzieren neu und gebraucht: Farbe und Kennzeichen kommen an, Konto sinkt nur um Anzahlung und Gebühr;
   Fenster ohne Kauf schließen, Gutschrift geht zurück.
2. Kauf im Dispo (Fahrzeug, Handwerkzeug, Gebäude, Werkstatt): Konto ehrlich im Minus.
3. Hofkredit beantragen und annehmen, Rate läuft über BankCredit, Sondertilgung ohne Gebühr.
4. Sicherheiten aus eigenem Land und Gebäuden werden gelesen (keine WARNUNG im Log).
5. Hagel und Sturm aus dem Spielwetter.
6. Neue Menüseite: Lesbarkeit, Rollen, Umbruch, graue Knöpfe, Gamepad.
7. Fenster nacheinander (nie zwei), Sammelmeldung am Monatswechsel.
8. Frischer Spielstand mit Startdarlehen: BankCredits Umgang mit Konto und Fenster beim Beitritt.
9. Leihmaschinen samt Vorsatz auf der Karte.
10. Nach Neuverbinden: keine Flut von Einblendungen, genau eine Monatsabrechnung.
11. RedTapes Knöpfe (Annehmen, Kaufen, Beenden) auf dem Server, mit und ohne Hofrecht.
12. Kann die Mod einmal nicht speichern, liegt danach trotzdem die alte `hofwirtschaft.xml` im Spielstand.

## Vor der Veröffentlichung von 1.0

- Version in `modDesc.xml` und `scripts\core\HW.lua` auf 1.0.0 setzen.
- `install-test.ps1` gilt nur für Testversionen. Für 1.0 braucht es den Weg in das Server-Paket
  (`C:\AlexGameserver\scripts\hub\eigene-mod-aufnehmen.ps1`, Archiv und Paket-Manifest).
