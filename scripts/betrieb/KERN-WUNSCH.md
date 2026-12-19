# Wuensche an den Kern - Modul 5 Betrieb (btr)

Stand 19.12.2026. Nichts davon ist selbst gebaut; btr arbeitet bis zur Antwort mit den genannten Rueckfaellen.

## 1. Kern-Test bricht, sobald ein Modul echte Menue-Abschnitte meldet (tests/core/test_08_netz.lua:158-162)

`tests/core/test_08_netz.lua` nimmt `m.sections[1]` als den Abschnitt des Probe-Moduls. Meldet ein echtes Modul
(btr tut es in `onRegister`, bank und andere werden es auch tun) selbst Abschnitte, steht dessen Abschnitt vorn und
drei Pruefungen schlagen fehl ("Menue-Zeile vom Server (Hof 2)", "Reiter", dann Abbruch der Datei).
Vorschlag: den Abschnitt ueber `key` suchen (`"probe:hw_core_titel"`) statt ueber den Index. Betrifft nur den Test.
**Folge fuer die Abgabe:** `tests\run.py` ohne Ordner zeigt auf dem Zweig `modul/btr` genau diese 3 Fehler in
`tests/core/test_08_netz.lua`; `tests\run.py btr` ist komplett gruen.

## 2. Dienst HW.tuev (Modul 1 <-> btr), Vertragsvorschlag

btr braucht von der HU (R6, Modul 1) zwei Dinge und liefert eines:

| Richtung | Aufruf | Bedeutung |
|---|---|---|
| btr -> rl | `HW.tuev.freistellen(farmId, uniqueId, bisMonat)` | nach regulierter Maschinenbruch-Auszahlung: Fahrzeug ist bis `bisMonat` (fortlaufender Monat) von der HU-Pflicht befreit |
| rl -> btr | `HW.tuev.bestanden(farmId)` -> boolean | Hof hat die letzte HU bestanden (10 % Praemienrabatt) |
| rl liest btr | `HWBtr.huFreiBis(farmId, uniqueId)` -> Monat oder nil | Rueckfall, falls rl lieber selbst abfragt statt `freistellen` zu empfangen |

btr ruft `HW.tuev.*` nur, wenn die Tabelle und die Funktion da sind (pcall), sonst gilt: kein HU-Rabatt, die
Freistellung wird nur in btrs eigenem Zustand gemerkt. Der Kern sollte `HW.tuev = {}` anlegen und die drei Zeilen
oben im Vertrag dokumentieren; Modul 1 fuellt die Funktionen. Bis dahin: **nicht verdrahtet, ungetestet gegen Modul 1.**

## 3. Dienst HW.dunning (Modul 4 -> btr)

`HW.dunning.level(farmId)` -> Mahnstufe 0..3. btr sperrt Schadensereignisse ab Stufe 2 (Bauplan V1). Fehlt der Dienst,
gilt Stufe 0. Gleiche Bitte wie bei 2: Kern legt die Tabelle an, Modul 4 fuellt sie.

## 4. Filter auf Belastungen (HW.money.onCharge), Ersatz fuer btrs eigenen Haken

btr haengt selbst einen Haken (`HW.hooks.wrap`, Besitzer "btr") an `g_currentMission:addMoney`, um
 * Helferlohn (MoneyType.AI, Statistik wagePayment) mit dem Lohnfaktor zu multiplizieren (V2),
 * die monatliche Pacht von FieldLeasing (statisticFieldLease) in einem vorausbezahlten Zeitraum zu erlassen (V5).
Das ist keine der "geteilten Stellen" aus MODULE-ANLEITUNG 2, aber ein zentraler Punkt, den spaeter auch andere
Module brauchen koennten. Wunsch: `HW.money.onCharge(statistik, fn(farmId, betrag) -> neuerBetrag)` (nur Server,
nicht fuer Buchungen von `HW.money.book`, Kette mit pcall). Dann entfaellt `scripts/betrieb/BtrGeld.lua`.
Bis dahin gilt: Ob der Helferlohn im Spiel ueber `addMoney` laeuft, ist **ungemessen** (Rueckfall: Haken auf
`AIJob.getPricePerMs`, siehe ABGABE-btr.md).

## 5. FieldLeasing in die Freigabeliste

`HW.settings.DEFAULT_RELEASED` kennt nur RedTape und BankCredit. btr fuehrt die getestete Version
`FS25_FieldLeasing 1.0.0.1` als eigene Konstante (`BtrGame.FL_TESTED`) und erkennt zusaetzlich jede Version, die in
der Einstellungsdatei unter `freigegeben` steht. Sauberer: `FS25_FieldLeasing = { "1.0.0.1" }` in `DEFAULT_RELEASED`.
FieldLeasing ist ausserdem **nicht** Teil von Paket 6 (E-040/E-044 beim Aufnehmen: Fahrzeug-Doppelte entfallen, Balance
unberuehrt, aber Paketaenderung = Testlauf).

## 6. Menue- und Meldungsformat (zur Kenntnis, Kern-Seite baut sie)

* Zeilen von btr: `{ textKey = "hw_btr_...", args = { <fertige Texte oder Zahlen> }, betrag = <Ganzzahl|nil>, ampel = "gruen"|"gelb"|"rot"|nil }`.
  Die Seite bildet `string.format(g_i18n:getText(textKey, modName), unpack(args))`. Geldbetraege in `args` sind
  schon als "12.340" formatiert, Prozentzahlen mit Komma.
* `HW.plan.register` bekommt von btr zusaetzlich die Felder `titel` (Textschluessel) und `optionTexte` (Option -> Textschluessel).
  Die Jahresplanungs-Seite sollte sie fuer die Anzeige nehmen.
* `HW.due`-Zeilen: `text` ist ein Textschluessel (`hw_btr_due_praemie`), `betrag` negativ = Ausgabe.
* "wichtig"-Einblendungen von btr: Schadensereignis (Maschine, Hagel, Tier) und die Januar-Wirtschaftsnachricht (V4).
  Letztere steht nicht in der Liste aus Bauplan 2.2 "Meldungen", verlangt aber die V4-Beschreibung ("Nachricht beim Client").
  Falls sie nicht rot erscheinen soll: Stufe zwischen "sammel" und "wichtig" noetig.

## 7. Reihenfolge der PERIOD_CHANGED-Abonnenten (G3, Client-Befund: nur Client gemessen)

Die Pacht-Vorauszahlung (V5) funktioniert in beiden Reihenfolgen von FieldLeasings `onPeriodChanged` und btrs
`onMonth` (offline getestet, beide Faelle), aber nur, wenn `HW.month()` in FieldLeasings Handler schon der NEUE Monat ist.
Auf dem Server ist die Reihenfolge nicht gemessen: bitte beim naechsten Probelauf `FieldLeasingManager.onPeriodChanged`
und `LoanService.collectAll` mitloggen.
