# V5 spaeter: Zahlungsziele und Factoring (nur Entwurf, nicht gebaut)

Stand 19.12.2026. Alex' Entscheidung (Bauplan 8.5): Stufe 1 = nur Skonto bei Jahresvorauszahlung (gebaut).
Dies hier ist nur der Ausblick, damit spaeter nicht neu recherchiert werden muss. **Nichts davon ist im Spiel
untersucht**; die Ansatzpunkte sind Annahmen.

## Zahlungsziel auf Ernteverkaeufe
* Idee: Ein Verkauf (Statistiken `harvestIncome`, `soldProducts`, `soldMilk` ...) wird nicht sofort voll gutgeschrieben.
  Ein Teil (Vorschlag 30 bis 50 %) kommt erst nach 1 bis 2 Monaten als Forderung aufs Konto. Wirkt auf Liquiditaet,
  nicht auf Preise (Balance E-044: Verkaufspreise bleiben unangetastet - kein Preisbonus fuers Warten).
* Technik: derselbe Filter wie in `BtrGeld.lua` (Einnahmen statt Ausgaben), Betrag teilen, Rest in eine Forderungsliste je Hof
  (Monat der Faelligkeit, Betrag), im Monatslauf gutschreiben. Brauchbar nur mit dem Kern-Dienst `HW.money.onCharge`
  (siehe KERN-WUNSCH.md 4), weil sonst jeder Verkauf ueber einen eigenen Haken laeuft.
* Steuer und Bank: Einnahme zaehlt bei RedTape und BankCredit erst bei Gutschrift (Zufluss). Jahreswechsel prueft, dass
  nichts doppelt oder gar nicht gezaehlt wird (Forderung im Dezember, Gutschrift im Januar).
* Spielbarkeit: nur freiwillig (Jahresplanung "Zahlungsziel ja/nein"), sichtbare Forderungsliste im Reiter "Bank",
  Hinweis "Offene Forderungen: X Euro, naechste Gutschrift im Monat Y".

## Factoring
* Idee: Eine Forderung vorzeitig "verkaufen": sofort Geld gegen eine Gebuehr (Vorschlag 3 bis 5 % plus Zins nach Restlaufzeit).
* Technik: Knopf je Forderung oder "alle verkaufen"; Gebuehr als eigene Statistik (Betriebsausgabe); Forderung verschwindet.
* Missbrauch: Verkauf zum Zahlungsziel plus Factoring ergibt nie mehr als der Normalverkauf (Gebuehr > 0), Obergrenze je Jahr.

## Offene Fragen an Alex
1. Soll das Zahlungsziel einen Preis-Vorteil bringen (Eingriff in Balance, E-044) oder nur Liquiditaet verschieben (Empfehlung)?
2. Gilt es fuer alle Verkaeufe oder nur fuer Ernte und Tiere (nicht fuer Maschinenverkauf)?
3. Soll ein Hof mit Mahnstufe >= 1 kein Factoring bekommen?
