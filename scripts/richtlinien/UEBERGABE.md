# Modul 1 Richtlinien (rl) - Uebergabe

Stand 19.12.2026, Zweig `modul/rl`. **Im Spiel nichts getestet** - alles Folgende ist nur offline gegen Attrappen geprueft.

## Was da ist

| Teil | Datei | Inhalt |
|---|---|---|
| Rechnen (rein) | `RLRechnen.lua` | R2 Duenger, R3 Vielfalt, R4 Bedeckung, R6 HU, Urteil, Schonfrist, Bussgeld-Deckel, RT-Rechnungen |
| Tabelle R1 | `RLStatus.lua` | Katalog der 14 Richtlinien (10 RedTape + 4 eigene), `C.zeile/zeilen` |
| Texte | `RLTexte.lua` | Text-Listen -> Anzeigetext, `HW.rl.zeileText(zeile, monat)` |
| Messung | `RLDaten.lua` | liest Spiel und RedTape in eine schlichte Tabelle (nur Server) |
| Wirkung | `RLRichtlinien.lua` | eigene Richtlinien, Huellen um RedTapes Originale, Zustand, Speichern, Menue, Marken in RedTapes Liste |
| Einstieg | `HWRichtlinien.lua` | `HW.registerModule({ id = "rl", ... })` |
| Texte | `l10n/parts/rl_de.xml`, `rl_en.xml` | 115 Schluessel mit `hw_rl_` (de = en) |
| Tests | `tests/rl/` | 6 Dateien, ca. 430 Pruefungen |

## Werte (Startwerte, alles Einstellungen in `hofwirtschaft.xml`, Bausteine R1/R2/R3/R4/R6)

| Baustein | Wert |
|---|---|
| R1 | Achtung ab 80 %; Schonfrist 3 Monate (monatliche Richtlinien); bei halb-/jaehrlichen zaehlt die erste Pruefung nach dem Einstieg nur als Hinweis (je Richtlinie) |
| R2 | 1,5 Gaben x 160 l je ha Acker, 12-Monats-Fenster, Pruefung im Oktober (Fenster = die 12 abgeschlossenen Monate), +20 / -20 Punkte, Bussgeld **0** (Punkte-Richtlinie, siehe Annahmen) |
| R3 | ab 30 ha, 3 Arten, keine ueber 75 % der Ackerflaeche, Pruefung Juli, +30 / -30 Punkte, erstes Verstossjahr nur Punktabzug, ab dem zweiten 2.000 Euro |
| R4 | Vorwarnung September (und Erinnerung im November), Pruefung Dezember, hoechstens 40 % kahl, +20 / -20 Punkte, erstes Verstossjahr Verwarnung, ab dem zweiten 100 Euro je ha kahler Flaeche |
| R6 | eigene Fahrzeuge/Geraete ab 20.000 Neupreis, ab 50 % Schaden; Vorwarnung Januar, Verwarnung Februar, Bussgeld im Maerz (1 % vom Neupreis, 250 bis 2.500), Deckel 10.000 je Hof und Jahr; 2 Monate HU-frei nach Schadensereignis; bestanden: +20 Punkte |
| alle | Euro-Werte x `HW.index()`; einzelnes Bussgeld <= `core.bussgeldMax`; Jahresdeckel `core.bussgeldJahrMax` nur fuer die eigenen Bussgelder dieses Moduls |

## Offline getestet (Lua 5.1 mit lupa, Attrappen von RedTape)

- alle reinen Funktionen mit Grenzfaellen (80 %, genau 30 ha, 75 %, 50 % Schaden, Deckel, Preisniveau, Einfuehrungsphase, Schonfrist)
- Anmeldung der vier festen IDs, Platz fuer 14 aktive Richtlinien, Baustein aus/an (ID und Wahrscheinlichkeit)
- Tabelle R1: Status, Warum, Ausloeser, naechste Pruefung, Stand, Droht fuer alle 14 Zeilen; Reise durch den Codec; Client-Seite
- Einstieg Tiere/Mist/Acker: Einblendung mit Monat, Schonfrist (Original wird fuer den Hof nicht gerufen, Bericht ist eine Tabelle mit Hinweis), Bestandshof ohne Schonfrist, Wiedereinstieg, R1 aus
- R2, R3, R4, R6 ueber mehrere Monate und Jahre: Punkte, Verwarnung, Bussgeld, Deckel, Einfuehrung, Schonfrist, HU-frei, Preisniveau
- Speichern/Laden (alle Felder), Neustart im Pruefmonat (keine zweite Pruefung), reconcile (Waisen werden geloescht und geloggt), Fehler in Messung/Richtlinie (zweiter Hof wird geprueft, Original laeuft)
- Texte: jeder Schluessel im Code hat de und en, kein Schluessel ist ungenutzt
- Alle Tests (`tests\run.py`): Kern 574 + rl 434 gruen; `build.ps1 -NurPruefen` gruen

## Im Spiel UNGETESTET (alles, was echtes Spiel/RedTape braucht)

1. Laden ueberhaupt (Luau), `HW.include`, Anmeldung und Eintrag in RedTapes Tabellen.
2. `RTPolicySystem:WarnAndFine`, `RTPolicyPointsEvent.new(farmId, punkte, name)`, `RTPolicyClearWarningsEvent.new(farmId, index)` (so gelesen aus RedTape 1.0.3.0).
3. Messung: `g_currentMission.husbandrySystem.placeables` + `getNumOfAnimals`, `g_farmlandManager.farmlands` + `field:getAreaHa`, `FSDensityMapUtil.getFruitTypeIndexAtWorldPos` (Frucht in Feldmitte), Fahrzeuge ueber `g_currentMission.vehicleSystem.vehicles` (Rueckfall `g_currentMission.vehicles`), `getDamageAmount`, `getPrice`, `uniqueId`, `propertyState == OWNED`, `getRepairPrice`.
4. Mineraldueng erkennen ueber den Fuelltyp-Namen (enthaelt `FERTILIZER`) und der Wert 160 l je Gabe (nicht geeicht).
5. Markierung in RedTapes Liste und Detailfeld: Haken an `RTActivePoliciesRenderer.populateCellForItemInSection` und `MenuRedTape.displaySelectedPolicy` (Klassen-Haken, Text mehrzeilig im Detailfeld - ob die Zeile hoch genug ist, ist offen).
6. Einblendungen (`HW.notify` "wichtig"), Faelligkeiten (B12), Menue-Seite (die baut der Kern).
7. Zeitverhalten: Einstiegs-Erkennung alle 3 Spielstunden, Zustand zum Client alle 6 Stunden und bei jeder Aenderung.

## Abnahmetest im Spiel (Reihenfolge)

Vorbereitung: Testkopie des Spielstands, Mod mit Kern + rl eingespielt (Hauptsitzung). **Einstellung `introMonate` auf 0**, sonst gibt es drei Monate nur Hinweise. `hwMonat` ist nicht umgesetzt: Monatswechsel per Spielzeit-Raffer. Die Konsole fehlt bei Alex (G11): Log lesen, `hwTest rl status` nur ueber einen Admin-Knopf des Kerns.

1. **Start (Server und Client):** Log `[Hofwirtschaft][rl] Richtlinie 1002/1003/1004/1006 registriert (Server)` bzw. `(Client)`; keine Zeile `Callback ... wirft`; Modulstatus `an`.
2. **RedTape-Menue, Richtlinien:** nach dem ersten Monatswechsel stehen bis zu 14 aktive Richtlinien in der Liste. Die vier eigenen haben deutsche Namen. Hinter dem Namen steht `[gilt fuer meinen Hof]`, `[nicht betroffen]` oder `[Achtung]` (bei Schonfrist `, Schonfrist`). Klick auf eine Richtlinie: unter der Beschreibung stehen Status, Warum, Ausloeser, Naechste Pruefung, Stand, Droht.
3. **Hof ohne Tiere:** Richtlinien 3-7 und 9 `nicht betroffen: keine Tiere auf dem Hof`, Ausloeser `Gilt, sobald du Tiere haeltst`. **Tier kaufen:** innerhalb von 3 Spielstunden Einblendung `Du haeltst jetzt Tiere: Die Richtlinien Nr. 3, 4, 5, 6, 7, 9 gelten ab <Monat> voll ...`; die Zeilen zeigen `Schonfrist bis <Monat>`.
4. **Schonfrist:** zwei Monatswechsel nach dem Tierkauf: in RedTapes Bericht der Richtlinien 3-7/9 steht `Schonfrist ... nur ein Hinweis`; nach dem dritten Monat laeuft RedTape normal (Zaehler, Verwarnung).
5. **Mist:** Mist auf den Hof (ohne Tiere): Richtlinie 8 `gilt`; ueber 80 % der erlaubten Menge `Achtung`; erste Pruefung im Mai/November nach dem Einstieg nur Hinweis.
6. **R2:** Acker mit Streuer duengen, in der Zeile `Stand` den Verbrauch ablesen. Daraus den Literwert eichen (`R2 literProGabe`). Ab 80 % `Achtung`; im Oktober (Monatswechsel nach Oktober) Punkte (+20 unter, -20 ueber der Grenze); Mist/Guelle/Kalk zaehlen nicht.
7. **R3:** Hof mit mindestens 30 ha und nur einer Frucht: im Juli Verwarnung und -30 Punkte, im Folgejahr Bussgeld 2.000. Mit drei Fruechten (keine ueber 75 %): +30.
8. **R4:** Felder mit Mais/Kartoffeln im September: Vorwarnung mit Feldnummern; im November Erinnerung; im Dezember Auswertung (Verwarnung/-20, im Folgejahr Bussgeld je ha). Mit Wintergetreide/Raps/Oelrettich/Gras: +20.
9. **R6:** eigene Maschine ueber 50 % Schaden: Januar Vorwarnung mit Namen; Februar Verwarnung; Maerz Bussgeld (1 %, 250-2.500, im Deckel); nach Reparatur vor dem Maerz entfaellt das Bussgeld. Leihmaschinen aus Programmen und Fahrzeuge unter 20.000 werden nicht beruecksichtigt. Alle bestanden: +20.
10. **Speichern/Laden/Neuverbinden:** Status, Schonfrist und Verstossjahre bleiben; nach Neuverbinden gleiche Zeilen.
11. **Baustein aus/an:** `hwSet R2 aus` (Knopf): Zeile `abgeschaltet`, keine Punkte; wieder an: gleiche ID 1002. Alle Richtlinien bleiben in RedTapes Liste.
12. **Zweiter Hof** im Mehrspielerbetrieb: bekommt eigene Zeilen und eigene Pruefung; ein Fehler bei Hof 1 stoppt Hof 2 nicht.

## Annahmen ueber RedTape (1.0.3.0)

- `evaluate(policyInfo, policy, farmId, tier)` laeuft nur auf dem Server, nach `InfoGatherer:periodChanged` (frischer `fruitHistory`-Stand) und vor `resetMonthlyData` (Monatszaehler gueltig).
- `sprayHistory[Monat][Fuelltyp]` ist Liter, Monat wie `getCumulativeMonth`, 24 Monate Verlauf, **nicht je Feld**: Auftragsarbeit auf fremden Feldern ist nicht herauszurechnen. Darum startet R2 als Punkte-Richtlinie (Bussgeld 0).
- `fruitHistory` hat je Feld und Monat nur die Frucht in der Feldmitte; kurze Zwischenfruechte koennen fehlen.
- `farmData.biAnnualCutTrees/PlantedTrees` (Wald), `currentManureLevel`, `produceHistory` (Mist) und die `monthly...`-Zaehler stehen wie in `FarmGatherer.lua` (lesend).
- RedTapes Bussgelder (`WarnAndFine` mit `skipWarning`) werden von RedTape selbst gebucht; Leitplanken dazu siehe `KERN-WUNSCH.md` Punkt 1.

## Abweichungen vom Bauplan (zur Entscheidung durch Alex)

- **R3 "x von 3 ab Jahresbeginn":** das Modul zaehlt die letzten 12 Monate (wie die Regel selbst), nicht ab Januar.
- **R4 Bussgeld:** der Bauplan nennt keinen Betrag; Vorschlag 100 Euro je ha kahler Flaeche ab dem zweiten Verstossjahr. Vorwarnung im September ist als "wichtige" Einblendung gesendet (Bauplan nennt sie, 2.2 listet sie nicht); die Erinnerung im November faellt unter "Frist laeuft in 1 Monat ab".
- **R6 Pruefmonat Februar** (Vorwarnung Januar, passt zur Jahresplanung im Januar). Frei einstellbar.
- **Schonfrist-Hinweis je Richtlinie**, nicht je Betriebszweig (sonst verbraucht die erste Richtlinie den Hinweis der anderen).
- **Pause im Zweig:** nach mehr als 6 Monaten ohne Tiere/Acker/... gibt es bei Wiedereinstieg eine neue Schonfrist; kuerzer nicht (sonst Verkaufen und Zurueckkaufen als Umgehung).
- **Pluspunkte:** R2 20, R3 30, R4 20, R6 20 (Bauplan: 20 bis 50). Wie RedTape sie dem Hof anrechnet, ist offen; Ziel "Hof ohne Tiere erreicht in 1-2 Jahren Stufe C" ist nur grob gerechnet: R2+R3+R4+R6 geben hoechstens 90 Punkte im Jahr, Stufe C beginnt bei 300 (**ungeprueft, eher zu wenig** - bitte mit RedTapes eigenen Punkten zusammen bewerten).

## Offene Fragen an Alex

1. R2 ohne Bussgeld starten (Punkte-Richtlinie) oder gleich mit Bussgeld ab dem zweiten Jahr?
2. R4: 100 Euro je ha kahler Flaeche ok, oder lieber ein fester Betrag?
3. Pluspunkte: reichen 20 bis 30 je Richtlinie, damit ein Hof ohne Tiere Stufe C erreicht? (rechnerisch eher nicht; Vorschlag 50 fuer R3 und R6)
