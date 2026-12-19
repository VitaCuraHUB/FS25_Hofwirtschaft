# Testversion 0.2.91 – erwartete Logzeilen je Schritt (für die Hauptsitzung)

Gehört zu `TESTANLEITUNG-ALEX.md`. Server-Log nach `[Hofwirtschaft]` filtern. **Alles im Spiel ungetestet**; die
Zeilen stammen aus dem Offline-Lauf mit Attrappen. Jede Zeile `WARNUNG` ist ein Befund – bitte ganz melden.

## Einspielen (macht die Hauptsitzung mit Alex)

- Zip: `C:\AlexMods\FS25_Hofwirtschaft\dist\FS25_Hofwirtschaft.zip` (Version 0.2.91.0), Server **und** Client dieselbe Datei.
- Nur auf einer Spielstand-Kopie. `FS25_HWProbe` nicht mit ins Testpaket.
- **Leihliste** (nur Server): `C:\GameServer\hub\pakete\paket-6-leihliste.xml` unverändert kopieren nach
  `<Profilordner des Servers>\modSettings\FS25_Hofwirtschaft\leihliste.xml` (derselbe `modSettings`-Ordner, in dem
  `FS25_Auftragsketten\auftragsketten.xml` liegt; dort legt Hofwirtschaft beim ersten Start auch `hofwirtschaft.xml` an).
  Ohne die Datei ruhen P1/P2 und die Maschinen von P3, alles andere läuft.
- FieldLeasing und EconomyScale sind **nicht** in Paket 6: V3 (Pacht) und V4 (Inflation über EconomyScale) laufen dann
  ohne diese Mods im Rückfall. Aufnahme wäre eine Paketänderung (E-040, E-044).

## Start

| Zeile | Bedeutung |
|---|---|
| `[core] Schutzschicht aktiv: 5 Richtlinien-IDs, 64 Programm-IDs eingetragen (Server)` | IDs stehen in RedTapes Tabellen |
| `[rl] Richtlinie 1002/1003/1004/1006 registriert (Server)` | Modul 1 |
| `[pg] 15 Programme registriert (Server)` und `[pg] Gueltige Leihlisten-Eintraege je Programm: p1_schlepper=…` | Modul 2; mit Leihliste Zahlen > 0, sonst `[pg] Leihliste: keine Leihliste unter …` |
| `[core] Hofwirtschaft 0.2.91 geladen (Server), Module: 6, RedTape: an (1.0.3.0, …), BankCredit: an (1.1.0.1, …)` | Kern |
| `[core] MoneyType registriert: hwBankFestgeld / hwBankZinsertrag / hwBtrDamage / hwBtrPayout / hwProbeGutschrift id=…` | IDs auf Server und Client vergleichen (Client-Log) |
| `[core] Start abgeschlossen, Zustand: normal` | – |
| Client: `[core] Menueseite Hofwirtschaft eingehaengt` | Schritt 1; sonst `WARNUNG Menueseite nicht eingehaengt, Schritt '…'` |

## Je Schritt der Anleitung

| Schritt | Erwartet im Server-Log |
|---|---|
| 3 Status | `[core] Hofwirtschaft 0.2.91 (API 3) Zustand=normal …`, je Modul `Modul <id>: an [..]`, `Haken: …`, `Monatslauf: RT-Haken=true BC-Haken=true Laeufe=n` |
| 3 Selbsttests | `Selbsttest rl: ok`, `Selbsttest pg: ok …` (ohne Leihliste: „keine Leihliste - P1/P2 ruhen"), `Selbsttest amt: ok`, `Selbsttest bank: ok 4 Haken, 3 Statistiken, n Hoefe, Basiszins …`, `Selbsttest btr: ok`, `Selbsttest probe: ok alles da` |
| 4 Einführung aus | `[core] Einstellung core.introMonate = 0` |
| 5 G10 | `[bank] G10: vorher X, nach Abbuchung von X+500: … (Konto KANN negativ werden \| …), zurueckgebucht: X` – **das ist die Antwort auf G10** |
| 6 Monatswechsel | `Zeitraffer an (Tempo 6000, vorher …)`, dann je Hof genau einmal `[probe] onMonth N: Hof 1 gebucht -100 (Lauf k)` und `[probe] onBankMonth N: Hof 1 gebucht 40 (Lauf k)`, dann `Zeitraffer aus (Monatswechsel erreicht) …`. Von RedTape **keine** Zeile `Uncategorised tax line item statistic 'hw…'` |
| 8 Festgeld, Dispo | `[bank] Hof 1: Festgeld 1 angelegt (25000, 3 Monate, …)`, `[bank] Hof 1: Dispo-Antrag -> historie` |
| 9 Schaden | `hwTest btr schaden: …` (ohne Fahrzeug: „nichts passiert (kein Fahrzeug)") |
| 10 Kauf/Verkauf | `[probe] Kauf gemeldet: Hof 1, Preis …` und `[probe] Verkauf gemeldet: Hof 1, Erloes …` |
| 11 Neuverbinden | nach dem nächsten Monatswechsel wieder je Hof **eine** Zeile `onMonth`/`onBankMonth`, `Lauf k` lückenlos; im Spielstandordner liegt `hofwirtschaft.xml` |
| 12 Modul aus | `[btr] Modul aus: abgeschaltet`, `[core] Modul btr: aus: abgeschaltet`; nach dem Wiedereinschalten `Modul btr: an` |

Weitere Testzeilen in der Verwaltung (bei Bedarf): `Test rl: status` (schreibt die 14 Richtlinien-Zeilen ins Log),
`Test pg: liste | kultur | stunden`, `Test amt: zeilen`, `Test bank: status`, `Test btr: hagel | tier | lohn | januar | status`.

## Offene G0-Punkte, die dieser Lauf mit klärt

- **G10** (Schritt 5): Kann das Konto negativ werden?
- **ServerRules-Sperre**: einmal einen gesperrten Kauf versuchen – es darf keine Zeile „Kauf gemeldet" kommen.
- **Neuverbinden ohne Spielneustart** (Schritt 11).
- **Reihenfolge am Monatswechsel**: `onMonth` muss vor `onBankMonth` stehen.
