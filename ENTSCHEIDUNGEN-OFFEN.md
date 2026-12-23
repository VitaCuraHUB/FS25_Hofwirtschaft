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

## Im Spiel geprüft (23.12.2026, Version 1.0.0 und die letzten Stände davor)

Einzelspieler mit Bild und Dedicated Server ohne Spieler: Finanzierung neu und gebraucht mit Farbe und Kennzeichen,
Abbruch mitten im Kauf, Ablösen; Dispo bei Fahrzeug, Gebäude, Werkstatt und Einkaufsstation; Hofkredit mit
Sondertilgung; Mahnleiter bis Abholung und Versteigerung, auch mit angehängtem Gerät; Hagel; Leihmaschine annehmen,
kaufen, beenden mit und ohne Kaufrecht; Monats- und Jahreswechsel; Speichern, Neustart, Laden; frischer Spielstand
mit 13 Monaten; Menü und Finanzierungsfenster bei 1920x1080.

## Noch ungetestet

1. Zwei Spieler zugleich auf dem Server: Rollen, Anzeige beim Mitspieler, Meldungen nach dem Neuverbinden.
2. Sicherheiten aus eigenem Land und Gebäuden im echten Spielstand.
3. Handwerkzeug auf Dispo, Helferlohn bei leerem Konto.
4. Andere Auflösungen als 1920x1080, Bedienung mit Gamepad.
5. Andere Karten als Zielonka.
