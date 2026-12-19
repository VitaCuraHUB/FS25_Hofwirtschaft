# Abgabe Modul 5 "Betrieb" (btr) - Zweig `modul/btr`

Stand 19.12.2026, gebaut gegen Vertrag v1 (Kern 0.1.0). **Im Spiel ist nichts davon getestet.**

## Was drin ist

| Baustein | Inhalt | Datei |
|---|---|---|
| V2 Helferlohn | Belastungen mit `MoneyType.AI` (wagePayment) werden x (Einstellung 2,0 x Preisniveau) gerechnet; einmal im Monat Nebenkosten 20 % als `wagePayment`; eine Lohn-Zeile in der Uebersicht; Hinweis ab 10.000 Euro im Monat; in der Einfuehrungsphase Normalpreis | `BtrLohn.lua`, `BtrGeld.lua` |
| V1 Versicherung | Pakete keine/basis/voll in der Jahresplanung (`btr_versicherung`), Schadenfreiheitsrabatt (8 % je Klasse, bis 5), HU-Rabatt 10 % (braucht Modul 1), Einstieg mitten im Jahr anteilig, Kuendigung zum Jahresende; Schadensereignisse Maschinenbruch (Schadenssprung 15-35 Punkte am eigenen Fahrzeug, Erstattung Reparatur minus Selbstbehalt, 2 Monate HU-frei), Hagel (150 Euro je bestellter ha, Deckel 15.000) und Tier (25 Euro je Tier, Deckel 8.000) NUR als Geldschaden; Diebstahl aus; Takt: hoechstens 1 Ereignis je 3 Monate, keines in der Einfuehrung und den ersten 6 Monaten, keines bei Mahnstufe >= 2 | `BtrVersicherung.lua`, `BtrCalc.lua` |
| V3 Feldpacht | FieldLeasing 1.0.0.1 gelesen (siehe unten); Ergaenzung: Pachtland zaehlt bei der Bank nicht als Sicherheit (`HW.collateral`, Server und Client), Pacht als Betriebsausgabe bei RedTape, Mindestlaufzeit mindestens 12 Monate | `BtrPacht.lua` |
| V4 Inflation | im Januar Preisniveau x (1 + 2 % +/- 0,5, Band 0-4 %) ueber `HW.setIndex`, Leitzins = BankCredits Basissatz (nur gelesen), Wirtschaftsnachricht je Hof; wirkt nur auf eigene Betraege, nie auf Verkaufspreise | `BtrInflation.lua` |
| V5 Stufe 1 | Skonto 3 % bei Jahresvorauszahlung von Versicherung und Pacht (Jahresplanung `btr_zahlweise`); Zahlungsziele/Factoring nur als Entwurf | `V5-SPAETER.md` |

Rechenlogik rein in `BtrCalc.lua`; Spielzugriff gebuendelt in `BtrGame.lua` (alles geschuetzt); Zustand, Speichern, Client-Zustand in `BtrZustand.lua`; Menue-Zeilen in `BtrMenu.lua`; Anmeldung in `HWBetrieb.lua`. Buchungen nur ueber `HW.money.book`.

### Was FieldLeasing (gelesen, `D:\AlexHub\archiv\FS25_FieldLeasing\1.0.0.1`) schon kann
Farmland im Kartenmenue pachten und kuendigen; monatliche Pacht = Kaufpreis x Faktor/100/12 (Einstellung `priceMultiplier`, **Vorgabe 1,0 % im Jahr**), gebucht mit eigener Statistik `statisticFieldLease`; Mindestlaufzeit (Vorgabe 12 Monate, einstellbar), nur im Kartenmenue erzwungen (nicht im Server-Event). Es kennt weder Sicherheiten noch Steuer noch Vorauszahlung. btr aendert keine Datei; die Laufzeit-Mindestdauer wird per `updateMinDuration` hoechstens angehoben.

## Offline getestet (`C:\GameServer\tools\venv-lua\Scripts\python.exe -I tests\run.py btr` -> 463 Pruefungen, alle gruen)

* Alle Formeln: Lohn, Nebenkosten, Praemie (Paket, Rabatt, Preisniveau), Raten (Ganzzahl, Rest), anteilig, Skonto, Selbstbehalt, Takt-Regeln, Wuerfeln, Schadenssprung, Pacht-Erlass, Sicherheitsabzug, Inflationsrate (`test_01`).
* Helferlohn: Faktor, Einfuehrung, kein Doppel-Faktor auf eigene Buchungen, Nebenkosten, Hinweis, Einstellungen, V2 aus, Schutzschicht, Fehler im Haken (`test_02`).
* Versicherung: Einstieg, Wechsel/Kuendigung nur im Januar, Jahreszahlung mit/ohne Skonto, Maschinenbruch (Schaden, Erstattung, HU-frei, Steuer: Auszahlung steuerpflichtig / Praemie Ausgabe / zaehlt bei BankCredit nicht), Hagel und Tier nur Geld (Feld, Tiere, Fuhrpark unveraendert), Takt, Einfuehrung, Sperrfrist, Mahnstufe, HU-Dienst (auch kaputt), Preisniveau (`test_03`).
* Pacht: Sicherheiten Server = Client, Einfuehrung, fremde FieldLeasing-Version, Steuer ohne "Uncategorised", Mindestlaufzeit, Vorauszahlung in BEIDEN Reihenfolgen von FieldLeasing und Monatslauf, neuer Vertrag im bezahlten Jahr, Kuendigung, ohne FieldLeasing (`test_04`).
* Inflation: +2 % im Januar, nur einmal je Jahr, Nachricht je Hof, Leitzins, ohne Leitzins/BankCredit, Band 0-4, V4 aus, keine Eingriffe in Erntepreise (`test_05`).
* Speichern/Laden (auch kaputter Abschnitt), reconcile (drei Faelle), Client-Zustand, Menue-Zeilen, Faelligkeiten, Jahresbericht, alle `hwTest btr ...`-Faelle, alle Textschluessel und Platzhalterzahlen, Abbau (`test_06`).
* `tools\build.ps1 -NurPruefen -OhneTests` gruen (Version, IDs, ASCII, Texte de/en gleich, 60 Schluessel).
* **`tests\run.py` ohne Ordner: 3 Fehler in `tests/core/test_08_netz.lua`** - der Kern-Test nimmt den ersten Menue-Abschnitt als seinen eigenen (siehe KERN-WUNSCH.md 1). Mit `-OhneTests` baut der Build; mit Tests bricht er wegen dieses Kern-Tests.

## Im Spiel ungetestet (alles, was ein Lauf braucht)

1. Ob der Helferlohn wirklich ueber `g_currentMission:addMoney(..., MoneyType.AI, ...)` laeuft (Rueckfall: Haken auf `AIJob.getPricePerMs` und die Job-Unterklassen, mit Schutz gegen doppelten Faktor).
2. `HW.hooks.wrap` auf `g_currentMission.addMoney` als Instanz-Haken; Zusammenspiel mit RedTapes/BankCredits Haken auf `Farm.changeBalance` (liegen weiter unten in der Kette).
3. Wearable-Aufrufe: `getDamageAmount`, `setDamageAmount(wert, true)`, `getRepairPrice`, `getSellPrice`, `getFullName`, `uniqueId`; ob der Schaden an alle Clients kommt; Vorschau-Fahrzeuge (farm 0) fallen heraus (G0 Punkt 9).
4. Feld- und Tierzugriff (`g_fieldManager:getFields()`, `field.fieldState`, `placeable:getNumOfAnimals()`), also Hagel-/Tierflaeche und Hagelpraemie.
5. FieldLeasing: Zugriff auf `g_fieldLeasingManager` ueber die Mod-Umgebung, Eigentuemer des gepachteten Farmlands = Pachthof (BankCredit zaehlt es dann als Sicherheit, das ziehen wir ab), Reihenfolge der Monatsabonnenten (G3 auf dem Server), `updateMinDuration` und sein Event.
6. Statistik `statisticFieldLease` als eigene Kern-Art (Betriebsausgabe, Text "Pacht") ohne doppelten FinanceStats-Eintrag; MoneyType-IDs Server = Client fuer `hwBtrPayout`, `hwBtrDamage`.
7. Jahresplanung/Menue: die Seite gibt es noch nicht (Kern); Zeilen und Planeintraege sind nur im Datenweg getestet.
8. Alle Meldungen ("wichtig") als Einblendung; Anzeige der Sammelzeile.
9. Anbindung an Modul 1 (`HW.tuev`) und Modul 4 (`HW.dunning`): Dienste existieren noch nicht (KERN-WUNSCH 2, 3).

## Abnahmetest (im Spiel, auf der Kopie, Alex als verbundener Client, jeweils vorher Backup)

Vorbereitung: Paket 6 + FieldLeasing + Hofwirtschaft; `hwStatus` -> Baustein V1-V5 "ein"; Einfuehrung beenden (3 Monate verstreichen lassen oder in `hofwirtschaft.xml` `einfuehrung` zurueckdatieren) bzw. `hwSet` aus/an vermeiden, da es die Einfuehrung neu startet.

1. **Maschinenbruch (V1):** Jahresplanung `btr_versicherung` = basis, Monatswechsel abwarten. `hwTest btr schaden` -> Fahrzeug hat sichtbar mehr Schaden, Meldung mit Reparatur/Erstattung/Selbstbehalt, Finanzseite zeigt "Versicherungsleistung", RedTape-Steuerseite: Praemie als Ausgabe, Auszahlung als steuerpflichtige Einnahme; BankCredit-Einkommen unveraendert. `hwTest btr status` zeigt SF-Klasse; HU-Freistellung 2 Monate (Modul 1 noch nicht verdrahtet).
2. **Hagel/Tier (V1):** Paket voll. `hwTest btr hagel` und `hwTest btr tier` -> nur Geldbuchungen (Schaden, Auszahlung minus Selbstbehalt), Feldzustand, Tierzahl und Fuhrpark unveraendert (vorher/nachher ansehen).
3. **Helferlohn (V2):** `hwTest btr lohn 1000` -> Abbuchung = 1.000 x Faktor (Meldung nennt "erwartet"). Dann Helfer 10 Minuten arbeiten lassen; Abbuchung = Grundlohn x 2,0. Beides vergleichen, daraus `grundlohnStunde` eichen. Uebersicht: genau eine Lohn-Zeile. Monatswechsel: Nebenkosten 20 % als eigene Buchung.
4. **Pacht (V3):** ein Feld pachten (Kartenmenue): Kreditrahmen im Kreditassistenten VOR und NACH dem Pachten vergleichen (darf nicht steigen); RedTape-Steuerseite: Pacht unter Ausgaben, kein "Uncategorised" im Log; Kuendigen vor 12 Monaten geht nicht.
5. **Skonto (V5):** Jahresplanung `btr_zahlweise` = jaehrlich; im Januar: eine Buchung Versicherung (3 % unter Jahresbetrag) und eine Buchung Pacht fuer die Restmonate; danach 11 Monate lang KEINE monatliche Pacht und keine Versicherungsrate (Kontostand beobachten); ein neu gepachtetes Feld zahlt weiter monatlich.
6. **Januar-Wechsel (V4):** Monatswechsel Dezember -> Januar: Log "Januar: Inflation x %, Preisniveau a -> b", Einblendung mit Preisanstieg und Leitzins beim Client, `hwStatus` zeigt den neuen Index, Lohn/Praemie des Folgemonats entsprechend hoeher. Ernteerloese unveraendert.
7. Speichern, Spiel neu starten: Paket, Raten, SF-Klasse, Pachtfenster bleiben; `hwDump btr`.
8. Trennen und neu verbinden: jede Buchung genau einmal; Zeilen in der Uebersicht sofort richtig.

## Zahlen, die auf der Kopie geeicht werden muessen

Alle Startwerte stehen als Einstellungen in `HWBetrieb.lua` und sind unter `hofwirtschaft.xml` aenderbar.

| Zahl | Startwert | Wie eichen |
|---|---|---|
| `grundlohnStunde` (V2, nur Anzeige "Stunden") | 1.500 Euro | Helfer 10 Minuten laufen lassen, Abbuchung mal 6 durch Faktor 2 |
| `lohnFaktor` / `lohnNeben` | 2,0 / 20 % | gegen die Jahressumme Helferlohn eines typischen Hofs; HW-Fixkosten-Ziel 2-4 % des Umsatzes |
| `maschPromille` (10), `minBasis` (600) | 1,0 % vom Zeitwert, mind. 600/Jahr | erwarteter Jahresschaden = Ereignisse x Maschinen-Anteil x mittlere Reparatur(Schadenssprung) messen; Praemie soll etwa 1,4 x erwarteter Jahresschaden sein (Bauplan) |
| `schadenMinPct`/`MaxPct` (15/35) und `getRepairPrice`-Kurve | - | Reparaturkosten je Schadenspunkt messen (Bauplan: "ungeprueft") |
| `ereignisChance` (20 %), Takt 3, Sperre 6 | - | Zahl der Ereignisse in 14 Monaten T3 |
| `selbstbehaltBasis/Voll` (1.000/500), `hagelJeHa` (150) + Deckel 15.000, `tierJeTier` (25) + Deckel 8.000 | - | gegen Jahresumsatz und Fixkosten-Ziel |
| `praemieHagelHa` (15), `praemieTier` (5) | - | so, dass Voll bei Erwartungswert etwa 1,4 x kostet |
| `sfProKlasse` (8 %), `sfMax` (5), `huRabatt` (10 %) | - | Spielgefuehl; HU erst mit Modul 1 |
| FieldLeasing `priceMultiplier` | Vorgabe 1,0 % im Jahr | **zu billig**: auf 3-4 % einstellen (Pacht ist sonst kaum spuerbar) |
| `inflationProzent` (2), Schwankung 0,5, Max 4 | - | nach 14 Monaten T3 gegen Fixkosten-Ziel; Leitzins (BC 1,25-5,75 %) bleibt BankCredits eigener Zufall |
| `skontoProzent` | 3 % | Spielgefuehl |

## Annahmen ueber RedTape / BankCredit / FieldLeasing

* RedTape ordnet unbekannte Statistiken als "Uncategorised" ein (TaxSystem.lua `categoriseLineItem`): deshalb Kern-Art `eigen` fuer `hwBtrPayout`, `hwBtrDamage`, `statisticFieldLease`.
* RedTape fasst Zeilen je Monat und Statistik zusammen; Pacht-Vorauszahlung erscheint deshalb als Jahresposten im Januar.
* BankCredit zaehlt Farmland des Hofs mit `farmland.price x CreditService.LIQUIDITY.farmland` (CreditService.lua Z. 59-105); FieldLeasing setzt den Pachthof als Eigentuemer (`setLandOwnership`).
* BankCredit-Leitzins: `g_currentMission.bankManager.rateModel:getRate()` (Main.lua, InterestRateModel.lua).
* FieldLeasing bucht die Pacht in `FieldLeasingManager:onPeriodChanged` (eigenes PERIOD_CHANGED-Abo) ueber `g_currentMission:addMoney` mit `MoneyType.FIELD_LEASE`; `FieldLeaseAgreement.price` ist der Kaufpreis des Farmlands, nicht die Monatspacht.

## Fragen an Alex (alles mit Empfehlung gebaut, bitte entscheiden)

1. Sollen Schadensereignisse (Maschinenbruch/Hagel/Tier) auch Hoefe OHNE Versicherung treffen? Gebaut: ja (`ereignisOhne = 1`), sonst waere die Versicherung sinnlos; Meldung nennt dann den Weg ("im Januar Paket waehlen"). Auf 0 stellen schont Hoefe ohne Paket.
2. Die Januar-Wirtschaftsnachricht (V4) kommt als "wichtig"-Einblendung (rot), obwohl Bauplan 2.2 diese Stufe nur fuer Schaden/Mahnung/Bussgeld/Frist/Einstieg vorsieht. Gewuenscht so, oder in die Sammelzeile?
3. Wer mitten im Jahr kuendigt, bekommt nichts zurueck (Versicherung wie Pacht-Vorauszahlung); bei der Pacht ist der Vorteil das Skonto, das Risiko die Vorauszahlung. Gewuenscht so?
4. Tipp zum Paket: FieldLeasing ist nicht in Paket 6; Aufnahme loest E-040/E-044 aus.
