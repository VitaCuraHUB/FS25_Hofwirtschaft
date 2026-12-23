# Anleitung für Modul-Sitzungen (FS25_Hofwirtschaft)

Stand 1.0 (23.12.2026), Vertrag **v3** (`HW.API = 3`). Was seit v1 dazukam, steht in den Abschnitten 8 bis 11 –
nichts wurde entfernt oder umbenannt. Offline getestet; was einen Lauf im Spiel braucht, steht in
`ENTSCHEIDUNGEN-OFFEN.md`. Die Aufteilung in Modul-Zweige (Abschnitte 1 und 2) galt für den Aufbau.

Grundlage: `C:\AlexGameserver\docs\HOFWIRTSCHAFT-BAUPLAN.md` (Abschnitt 3 = dein Modul). Abweichungen des
Kerns vom Bauplan stehen in `ABWEICHUNGEN.md`. Alex' Entscheidungen nach dem Bauplan gehen vor (unten).

## 1. Dein Bereich

| Modul | Kürzel (`id`) | Ordner | Stub-Datei (fest in `modDesc.xml`) | Texte | Tests |
|---|---|---|---|---|---|
| 1 Richtlinien | `rl` | `scripts/richtlinien/` | `HWRichtlinien.lua` | `l10n/parts/rl_de.xml`, `rl_en.xml` | `tests/rl/` |
| 2 Programme | `pg` | `scripts/programme/` | `HWProgramme.lua` | `pg_*.xml` | `tests/pg/` |
| 3 Amt | `amt` | `scripts/amt/` | `HWAmt.lua` | `amt_*.xml` | `tests/amt/` |
| 4 Bank | `bank` | `scripts/bank/` | `HWBank.lua` | `bank_*.xml` | `tests/bank/` |
| 5 Betrieb | `btr` | `scripts/betrieb/` | `HWBetrieb.lua` | `btr_*.xml` | `tests/btr/` |

- Arbeite auf dem Zweig `modul/<kürzel>` und **nur** in deinen vier Orten (Skript-Ordner, zwei Textdateien,
  Test-Ordner). Zusammengeführt wird nur durch die Kern-Sitzung.
- Weitere Lua-Dateien lädst du aus deiner Stub-Datei nach: `HW.include("bank", "BankScore.lua")`
  → `scripts/bank/BankScore.lua`. Die Stub-Datei bleibt der einzige Eintrag in `modDesc.xml`.
- Wünsche an den Kern (neuer Dienst, neue ID, neuer Haken): `scripts/<ordner>/KERN-WUNSCH.md`. Nicht selbst bauen.

## 2. Verboten

- `modDesc.xml`, `scripts/core/`, `scripts/core/HWIds.lua`, `tools/`, `tests/core/`, `tests/ids-erwartet.txt`,
  `gui/` und fremde Modul-Ordner anfassen.
- Fremde Mod-Dateien verändern (E-032). RedTape und BankCredit werden nur zur Laufzeit umhüllt.
- Selbst `Utils.appendedFunction/overwrittenFunction` auf Spiel- oder Fremd-Klassen setzen. Immer
  `HW.hooks.wrap(...)` – Haken werden nie zurückgebaut, derselbe Besitzer ersetzt seinen Eintrag.
- An geteilte Stellen hängen. Die gehören dem Kern: `RTTaxSystem.categoriseLineItem`,
  `CreditService.getLiquidatedAssets` (→ `HW.collateral.addAdjuster`), Kauf/Verkauf (→ `HW.vehicles`),
  `RTPolicies[i].evaluate` (→ `HW.rt.wrapEvaluate`), die vier `periodChanged` von RedTape,
  `LoanService.collectAll`, `I18N.getText`, `BuyVehicleEvent.run`.
- Geld anders buchen als über `HW.money.book`. Kein `farm:changeBalance`, kein `addMoney` im Modul.
- Eigene IDs für Richtlinien/Programme erfinden. Nur IDs aus `HWIds` (`HWIds.get("RL_R2_DUENGEOBERGRENZE")`).
- Eigene Netzwerk-Events, eigene Spielstand-Dateien, eigene Einstellungsdateien, eigene Abos auf
  `PERIOD_CHANGED`.
- Nicht-ASCII-Zeichen in Lua (Umlaute nur in den Textdateien). Luau-Sonderformen (`continue`, `+=`,
  Typangaben) – die Offline-Tests laufen mit Lua 5.1, der Code muss in beiden gelten.
- Dem Client trauen: Hof und Admin-Recht kommen in `onAction` vom Kern (von der Verbindung geprüft).
- Server stoppen/starten, Welt wechseln, etwas installieren, etwas veröffentlichen, die Mod einspielen.

## 3. Der Vertrag in Kürze

Vollständig und kommentiert: `scripts/core/HW.lua` (Kopf) und die Dienst-Dateien daneben. S = nur Server,
C = nur Client, SC = beide. Jeder Aufruf deines Moduls durch den Kern läuft in `pcall`.

```lua
HW.registerModule({
    id          = "bank",
    bausteine   = { "B1", "B3", "B4", "B6", "B7", "B9", "B12" },   -- je Baustein ein An/Aus-Schalter
    needs       = { redTape = false, bankCredit = true },           -- fehlt die Mod oder ist ihre Version
                                                                    -- nicht freigegeben, ruht das Modul
    saveVersion = 1,                                                -- Version deines Spielstand-Abschnitts
    settings    = { { "B3", "ueberzugMax", 10000, 0, 100000 } },    -- {baustein, name, vorgabe, min, max}
    onRegister  = function(ctx) end,        -- SC Phase 1: nur Klassen/Tabellen, IDs aus HWIds
    onBankReady = function(ctx) end,        -- SC Phase 2: nach BankCredit (MoneyTypes, TRACKED_STATS)
    onStart     = function(ctx) end,        -- SC Phase 3: Instanzen (HW.access.rt()/bc()), Menü
    onMonth     = function(ctx, monat) end, -- S  aus RedTapes Monatslauf (ohne RT: eigenes Abo des Kerns)
    onBankMonth = function(ctx, monat) end, -- S  nach BankCredits Rateneinzug
    onHour      = function(ctx) end,        -- S  optional
    onSave      = function(xmlFile, key) end,           -- S  schreibe unter key (z. B. "hofwirtschaft.bank")
    onLoad      = function(xmlFile, key, version) end,  -- S  inkl. Migration alter Versionen
    reconcile   = function(ctx) end,        -- S  PFLICHT: Waisen auflösen und loggen
    encodeState = function(farmId) return "" end,       -- S  farmId 0 = global
    applyState  = function(farmId, text) end,           -- C
    onAction    = function(farmId, name, args, isAdmin, connection) end,  -- S, Hof/Admin vom Kern geprüft; connection (ab 0.3.94) für HW.net.hasPermission
    onMinute    = function() end,           -- S  ab 0.3.94: einmal je Minute echter Zeit (nur kleine Nachzieh-Arbeiten)
    selfTest    = function(ctx) return true, "" end,
    teardown    = function(ctx) end,        -- S  hwAbbau: eigenen Zustand aus RT/BC entfernen
})
```

`ctx` = `{ modul, isServer, isClient, state, monat, phase }`; im Monatslauf zusätzlich `nachgeholt = true`
für ausgelassene Monate.

| Dienst | Kurz |
|---|---|
| `HW.state()` | `"normal"`, `"schutz"` (nur Schutzschicht, es wird nichts gebucht), `"abgebaut"` |
| `HW.settings.get(baustein, name)` / `HW.settings.isOn("B3")` | SC; der Client bekommt die Werte vom Server |
| `HW.intro("B3")` / `HW.settings.introEnd("B3")` | Einführungsphase: nur Hinweise, keine Strafen; Monat, ab dem es gilt |
| `HW.access.env("FS25_RedTape", "RTSchemes")` | Klasse/Tabelle einer Fremd-Mod, sonst `nil` – **immer auf nil prüfen** |
| `HW.access.rt()` / `HW.access.bc()` | Instanzen, erst ab Phase 3 |
| `HW.hooks.wrap(klasse, "methode", "<deine id>", function(orig, self, ...) end)` | nie rückgebaut, Fehler → Original läuft genau einmal |
| `HW.rt.registerPolicy(id, def)` / `registerScheme(id, def)` | in `onRegister`; Pflichtfelder siehe `HWGuard.lua` |
| `HW.rt.wrapEvaluate(policyIndex, "<id>", fn)` | Hülle um `evaluate`, liefert immer eine Tabelle |
| `HW.money.registerKind(art, def)` / `HW.money.book(farmId, betrag, art)` | einzige Buchungsstelle, S; liefert den wirklich gebuchten Betrag |
| `HW.collateral.addAdjuster("<id>", function(farmId, wert) return wert end)` | BC-Sicherheiten anpassen, SC |
| `HW.vehicles.onBought/onSold/checkLoanList` | Kauf abgeschlossen / Verkauf (nur Server), Leihlisten-Prüfung |
| `HW.index()` / `HW.month()` / `HW.monthOfYear()` / `HW.yearOf()` | Preisniveau; fortlaufender Monat wie RedTape; Kalendermonat; Jahr |
| `HW.net.setState("<id>", farmId)` / `HW.net.sendAction("<id>", name, args)` | Zustand zum Client; Aktion zum Server |
| `HW.due.add` | Fälligkeiten (B12) liefern |
| `HW.menu.registerSection("<id>", { reiter, titel, rows, actions })` / `HW.menu.push(farmId)` | Zeilen werden auf dem Server berechnet; Reiter `uebersicht`, `hof`, `bank`, `jahr`. Zellen- und Aktionsformat: Abschnitt 8 |
| `HW.rt.override("<id>", "RTSchemes", 5, "availabilityProbability", 0)` | einen RedTape-Wert ändern; der Kern stellt ihn beim Abbau wieder her |
| `HW.plan.register` / `HW.plan.get(farmId, key)` | Jahresplanung; ohne neue Wahl bleibt der Vorjahresstand |
| `HW.notify(farmId, "sammel" \| "wichtig", textKey, ...)` | „wichtig" nur für die Fälle aus Bauplan 2.2 „Meldungen" |
| `HW.codec.encode(tabelle)` / `decode(text)` | für `encodeState`/`applyState` und `args` |
| `HW.log("<id>", text)` | `[Hofwirtschaft][bank] ...` |

Wichtige Regeln dahinter:

- **Abschalten heißt Leerlauf, nicht Abmelden.** Registriere Richtlinien und Programme immer vollständig, auf
  Server und Client gleich. Der Kern setzt bei „aus" die Wahrscheinlichkeit auf 0 und ruft dein `evaluate`
  nicht. Prüfe in eigenen Haken selbst `HW.settings.isOn(...)` und `HW.intro(...)`.
- **Monatslauf:** Der Kern merkt je Modul den zuletzt verarbeiteten Monat (kein Doppel-Lauf, ausgelassene
  Monate werden einzeln nachgeholt, höchstens 12). Ein Fehler in `onMonth` gilt trotzdem als „verarbeitet".
- **Geld:** Beträge sind Ganzzahlen. Vorhandene Statistik (`{ stat = "vehicleRunningCost" }`): Steuer- und
  Bonitätswirkung geben RedTape und BankCredit vor. Eigene Statistik braucht `eigen = true`, `tax`
  (`"einnahme"`, `"ausgabe"`, `"neutral"`), `bonitaet`, `textKey`. Mit `leitplanke = "bussgeld"` bzw.
  `"praemie"` kürzt der Kern auf die Jahresdeckel (einzelnes Bußgeld 5.000; Bußgelder 25.000/Jahr; Prämien
  60.000/Jahr) – `book` liefert dann weniger oder 0. Alle Euro-Werte mit `HW.index()` multiplizieren.
  `registerKind` gehört in die Skript-Ladezeit (eigene Statistiken immer dort, auch bei abgeschaltetem Modul; sonst
  haben Server und Spieler-PC verschiedene Listen) oder `onRegister` (eigene Statistiken müssen vor Phase 2
  bekannt sein).
- **Client rechnet mit:** BankCredit rechnet Limit, Zins und Zusage auf dem Client. Alles, was diese Werte
  ändert, muss auf beiden Seiten gleich wirken – also Werte über `HW.settings.get` bzw. `encodeState` /
  `applyState` zum Client bringen und Haken mit `HW.hooks.wrap` auf beiden Seiten setzen.
- **Speichern:** Nur unter deinem `key`, mit den Spiel-Funktionen `setXMLInt/String/Bool/Float` und
  `getXML…`. Listen als `key .. string.format(".eintrag(%d)", i)`. Wirft dein `onLoad`, geht die ganze Mod
  in „nur Schutzschicht" und die Datei wird nicht überschrieben – also defensiv lesen.
- **reconcile:** RedTape, BankCredit und Hofwirtschaft speichern in drei Dateien. Nach einem Backup-Mischmasch
  musst du Waisen in beide Richtungen auflösen (Markierung ohne Kredit, Programm ohne Zustand, `uniqueId`
  ohne Fahrzeug) und jede Auflösung loggen.

## 4. Texte

- Schlüssel tragen dein Kürzel: `hw_rl_…`, `hw_pg_…`, `hw_amt_…`, `hw_bank_…`, `hw_btr_…`. `build.ps1`
  bricht ab bei falschem Kürzel, doppeltem Schlüssel oder wenn de und en nicht dieselben Schlüssel haben.
- Format wie `l10n/parts/core_de.xml`. `l10n/translation_*.xml` wird erzeugt und ist nicht im Git.
- Namen von Richtlinien/Programmen sind Textschlüssel (`name = "hw_rl_r2_name"`); der Kern löst sie in der
  eigenen Mod-Umgebung auf. Den Text der Finanzseite für eine eigene Statistik liefert dein `textKey`.
- Jede Strafe, Mahnung oder Ablehnung nennt die Lösung in Alltagssprache. Die meisten Mitspieler sind keine
  Technik-Leute.

## 5. Tests

```powershell
C:\GameServer\tools\venv-lua\Scripts\python.exe -I tests\run.py bank
```

```powershell
powershell -ExecutionPolicy Bypass -File tools\build.ps1 -NurPruefen
```

- Testdateien heißen `tests/<kürzel>/test_*.lua` und beginnen mit `reloadMod{ ... }` (frisches Spiel,
  frische Mod; Optionen im Kopf von `tests/core/stubs.lua`). Danach `Stub.start()`, `Stub.nextMonth(n)`,
  `Stub.save()`, `Stub.newConnection(farmId, istAdmin)`, `Stub.join(conn)`, `Stub.update(ms)`.
- Prüfen mit `T.eq(ist, soll, text)`, `T.ok(bedingung, text)`, `T.logHas(text)`.
- Attrappen für RedTape und BankCredit liegen in `tests/core/stubs.lua` (`Stub.RT.<Name>`, `Stub.BC.<Name>`).
  Sie bilden nur nach, was der Kern berührt. Was dein Modul zusätzlich braucht (z. B. `fruitHistory`,
  `repository:getByFarm`, `evaluateLoan`), ergänzt du in `tests/<kürzel>/stubs.lua` – diese Datei wird nach
  den Kern-Attrappen geladen und darf `Stub.RT`/`Stub.BC` erweitern. Baue die Attrappe nach dem echten Code
  (zum Lesen entpacken aus `D:\AlexHub\archiv\FS25_RedTape\1.0.3.0\` bzw. `FS25_BankCredit\1.1.0.1\` in einen
  Temp-Ordner) und nenne im Kommentar Datei und Zeile.
- Im Spiel später: `hwTest <modul> selbst` ruft dein `selfTest`, `hwTest <modul> <fall>` kommt als
  `onAction(farmId, "test", { fall }, true)` bei dir an (nur Admin).
- Rechenlogik zuerst als reine Funktionen (ohne Spielzugriff), dann die Anbindung. Ein Beispiel für ein
  ganzes Modul gegen den Vertrag ist `Stub.probeModule()` in `tests/core/stubs.lua`.
- Abgabe heißt: deine Tests grün, **alle** Tests grün (`tests\run.py` ohne Ordner), `build.ps1` grün, dazu
  eine Liste „offline getestet / im Spiel ungetestet" und eine Liste deiner Annahmen über RT/BC.

## 6. Ergebnis des G0-Laufs (19.12.2026) – was jetzt gilt

Vollständig: `G0-ERGEBNIS.md`. Kurz, für Module:

| Befund | Folge für dich |
|---|---|
| G1 positiv: `FS25_RedTape.<Name>` ab `loadMap`, `FS25_BankCredit.<Name>` immer erreichbar | **Kein Abbruch für Modul 1 und 2.** RT-Klassen frühestens in `onRegister` anfassen, nie zur Skript-Ladezeit. |
| G3: RedTape läuft im Monatswechsel vor BankCredit | `onMonth` kommt vor `onBankMonth` (Paket 6). |
| G3/G5: Auf Clients läuft **kein** Monatslauf und **kein** `Farm.changeBalance` | Alles, was der Spieler sehen soll, per `encodeState`/`applyState` oder Menü-Zeilen schicken. Nichts auf dem Client aus Buchungen ableiten. |
| G4: `MoneyType.register` vergibt selbst IDs | MoneyTypes nie über feste IDs oder Feldnamen suchen (`MoneyType.LOAN_INTEREST` wird von BC überschrieben), nur über die Statistik – der Kern macht das für dich. |
| G7: Menüseite funktioniert | Zeilen und Aktionen über `HW.menu.registerSection`, keine eigenen GUI-Dateien, keine Dialoge aus dem Modul. |
| G9: Kauf/Verkauf | `HW.vehicles.onBought/onSold` **feuern jetzt** (nur Server). Nicht gemeldet: Leasing, Käufe über RedTape-Programme, Hof 0. `preis` ist der gezahlte Preis, nicht der Listenpreis. Beim Kauf bucht eine noch unbekannte Mod rund 2,5 % zusätzlich (`other`). |
| G11: Konsole geht bei Alex nicht auf | Testfälle in `tests = { … }` anmelden; sie stehen dann im Reiter „Verwaltung". |
| G10 offen: Kann das Konto negativ werden? | Bank: Überzug bleibt bis zur Klärung Rechenlogik offline. |
| Offen: von ServerRules gesperrter Kauf | Erwartet wird „keine Meldung"; erst T1 zeigt es. |

## 7. Vorgaben von Alex für das Bank-Modul (gehen vor Bauplan Abschnitt 3, Modul 4)

> Stand des Aufbaus (19.12.2026). Gültig ist heute allein das Regelwerk `C:\AlexGameserver\docs\HOFWIRTSCHAFT-BONITAET-REGELWERK.md`.

Entschieden am 19.12.2026, nach dem Bauplan. Der Bauplan-Text zu „B3 + B7 als eine Leiter" und zur „sichtbaren
Regel" bei B9 ist damit an diesen Stellen überholt.

### 7.1 Dispo (B3/B7)

- **Kein automatischer Dispo.** Der Bauplan-Rahmen „der größere Wert aus 50.000 und 10 % der Sicherheiten"
  gilt **nicht** von selbst.
- **Geduldeter Überzug:** Gerät das Konto ins Minus, wird das bis höchstens ca. **10.000 Euro** geduldet,
  zu **25 % Zins** (p. a., monatlich auf den negativen Stand gebucht). Beides als Einstellung anmelden
  (Vorschlag: `{"B3", "ueberzugMax", 10000, 0, 100000}`, `{"B3", "ueberzugZins", 25, 0, 60}`), Betrag über
  `HW.index()`.
- **Echter Dispo nur auf Antrag** bei der Bank (Aktion im Menü → `onAction`). Bewilligt wird nur bei
  **regelmäßigen Umsätzen und positiver Entwicklung über mehrere Monate**; der Antrag **kann abgelehnt
  werden**. Nach der Bewilligung **wächst der Rahmen automatisch mit der Wirtschaft des Hofs** (monatlich
  in `onBankMonth` neu bemessen).
- Die Mahnleiter aus dem Bauplan (Erinnerung → Mahngebühr → Kreditsperre, Rückstufung bei Konto ≥ 0,
  Lösungstext in jeder Stufe, keine Zwangsversteigerung) bleibt und setzt **oberhalb** der jeweils geltenden
  Grenze an (geduldeter Überzug bzw. bewilligter Dispo).
- Offen und vor dem Bau als Vorschlag an die Hauptsitzung zu geben (Alex entscheidet): Zahl der Monate und
  Kennzahl für „regelmäßig" und „positive Entwicklung", Startgröße und Wachstumsformel des Rahmens, Zins des
  bewilligten Dispos, Sperrfrist nach einer Ablehnung, ob ein bewilligter Dispo wieder schrumpfen oder
  entzogen werden kann.
- Technisch offen: G10 (ob BankCredits Einzug, RedTapes Steuer und der Shop das Konto überhaupt ins Minus
  buchen). Fällt G10 negativ aus, braucht der Überzug einen anderen Weg – dann zuerst `KERN-WUNSCH.md`.

### 7.2 Haushaltsprüfung beim Fahrzeugkredit (B9): Regel NICHT anzeigen

**Ab 0.3.99 gilt das neue Bank-Regelwerk** (`C:\AlexGameserver\docs\HOFWIRTSCHAFT-BONITAET-REGELWERK.md`, Rechenkern `scripts/bank/BankBonitaet.lua`, Zustand `scripts/bank/BankAkte.lua`). Der Grundsatz dieses Abschnitts bleibt: Kein Text und keine Zeile nennt eine Zahl der Bank; der Spieler sieht Einstufung in Worten, Akte, Gegenangebot und Gründe. Die Zahlen sind Einstellungen `B6 | bon_…` und bleiben auf dem Server.

- Die Prüfung selbst nach Empfehlung des Bauplans (Belastungsgrenze: Summe aller Monatsraten gegen die
  durchschnittlichen Monatseinnahmen, Start 40 %, einstellbar 30–60 %; ohne Historie nur die
  Sicherheiten-Grenze).
- **Die genaue Regel wird dem Spieler nicht gezeigt** – Alex will sie selbst herausfinden. Das heißt:
  - keine Prozentzahl, keine Formel, kein „Einnahmen laut Bank", keine „freie Rate" in Menü, Meldung,
    Ablehnungstext, Hilfetext oder l10n;
  - die im Bauplan vorgesehene Pflichtanzeige „Was kann ich mir leisten?" mit Einnahmen, laufenden Raten
    und Höchstkredit **entfällt in dieser Form**;
  - eine Ablehnung sagt in Alltagssprache nur, **dass** die Bank ablehnt und was man tun kann (z. B. „kleinerer
    Betrag", „längere Laufzeit", „später noch einmal") – ohne Zahl, aus der sich die Grenze ablesen lässt;
  - der Schwellenwert reist nicht als lesbarer Text im Menü-Zustand; `hwStatus`/`hwDump` dürfen ihn zeigen
    (nur Admin), Einstellungsdatei ebenso (liegt nur auf dem Server);
  - auch der bewilligte/abgelehnte Dispo aus 7.1 nennt seine Kriterien nicht in Zahlen.
- Im Zweifel, ob eine Anzeige zu viel verrät: weglassen und in der Abgabe als Frage an Alex melden.

### 7.3 Übrige Punkte

- Verschleiß: zum Start nur Grundspiel plus eigener TÜV (R6); keine Zusatz-Mod.
- Alle anderen offenen Punkte aus Bauplan Abschnitt 8 gelten nach der dortigen Empfehlung.

## 8. Vertrag v2 – was seit v1 dazukam (19.12.2026)

Nichts aus v1 wurde entfernt oder umbenannt. Wer gegen v1 gebaut hat, muss nichts ändern.

| Neu | Wozu |
|---|---|
| `tests = { "schaden", "hagel" }` in `HW.registerModule` | Je Testfall eine Zeile im Reiter „Verwaltung" (nur Admin). Kommt als `onAction(farmId, "test", { fall }, true)` an. „Selbsttest" ruft `selfTest(ctx)`. |
| Menü-Zellen | Eine Zeile aus `rows` ist eine Liste von bis zu drei Zellen: Text, Textschlüssel (`"hw_bank_x"`, wird beim Client übersetzt), Zahl, Wahrheitswert, `{ geld = 1234 }`, `{ monat = 27 }` (fortlaufender Monat als „März, Jahr 3"), `{ key = "hw_bank_x", 3, "abc" }` (Text mit Platzhaltern). **Schick Schlüssel und Zahlen, keine fertigen Sätze** – der Server kennt die Sprache des Clients nicht. |
| Zeile mit eigener Aktion | `{ "Vertrag 3", { geld = 500 }, "", aktion = "kuendigen", args = { 3 }, confirm = true }` → der Spieler markiert die Zeile und drückt „Ausführen"; bei dir kommt `onAction(farmId, "kuendigen", { 3 }, isAdmin)` an. |
| `actions = { { name, titel, admin = false, confirm = false } }` | Aktion ohne Zeilenbezug (z. B. „Dispo beantragen"); `admin = true` zeigt sie nur Admins, `confirm = true` fragt vorher nach. |
| `HW.plan.register(id, { key, titel = "hw_btr_plan_versicherung", optionen = {…}, optionTexte = { basis = "hw_btr_basis" }, start = "keine" })` | Die Jahresplanung steht im Reiter „Jahr"; „Ausführen" wechselt zur nächsten Wahl. Lesen mit `HW.plan.get(farmId, key)` (S und C). |
| `HW.rt.override(id, tabelle, eintrag, feld, wert)` | fremden RedTape-Wert ändern, mit Rückweg beim Abbau (z. B. RedTapes eigene Kulturförderung stilllegen). Nicht direkt in RT-Tabellen schreiben. |
| `HW.vehicles.isRealFarm(farmId)` | echter Hof (nicht 0, nicht Zuschauer) – für Schleifen über Höfe |
| `HW.net.connectedFarms()` | S: Höfe mit verbundenem Spieler |
| `HW.isTestVersion()` | true in Testversionen 0.x.9y |
| Abbau | Nach deinem `teardown` nimmt der Kern selbst alle Einträge mit HW-IDs aus RedTapes Zustand und gibt Leihfahrzeuge über RedTapes `removeVehicles` zurück. `teardown` bleibt Pflicht für alles, was nur du kennst (Festgeld auszahlen, Markierungen verwerfen, Sollzins abrechnen). |
| Zeitraffer | Verwaltung → „Zeitraffer bis zum nächsten Monatswechsel": Die Zeit läuft nur schneller, nichts wird übersprungen – dein `onHour`/`onMonth` läuft ganz normal. |

Vorlage für ein ganzes Modul gegen den Vertrag: `scripts/core/HWProbeModul.lua` (Richtlinie, Programm, Buchungen,
Speichern, State, Menü, Kauf/Verkauf, Tests, Abbau) mit `tests/core/test_11_abbau_probemodul.lua`.

## 9. Vertrag v3 – Dienste zwischen Modulen und Menü-Ergänzungen (19.12.2026, nach dem Zusammenführen)

Module rufen sich nie direkt (`HW.rl.…`, `HWBtr.…` aus einem anderen Modul ist verboten). Dafür gibt es:

| Dienst | Wozu |
|---|---|
| `HW.facts.register("<id>", "mahnstufe", function(farmId) return 0 end)` / `HW.facts.get(name, farmId, vorgabe)` | Tatsachen zwischen Modulen (S). Vorhanden: `mahnstufe`, `kreditsperre` (Bank). Fehlt oder ruht der Lieferant, gilt die Vorgabe. |
| `HW.dunning.level(farmId)` | Mahnstufe 0..3 (Amt: A3-Nachweis; Betrieb: V1-Takt) |
| `HW.tuev.freistellen(farmId, uniqueId, bisMonat)`, `HW.tuev.bestanden(farmId)`, `HW.tuev.freiBis(farmId, uniqueId)` | HU zwischen Richtlinien (R6) und Betrieb (V1) |
| `HW.money.fineRest(farmId)` / `HW.money.fineBooked(farmId, betrag)` | gemeinsamer Bußgeld-Jahresdeckel für Strafen, die nicht über `HW.money.book` laufen (RedTapes `WarnAndFine`) |
| `HW.money.onCharge("<id>", "wagePayment", function(farmId, betrag, moneyType) return neuerBetrag end)` | fremde Belastungen einer Statistik anpassen (S); kein eigener Haken auf `addMoney` |
| `HW.vehicles.buyLoan(scheme, preis)` | Leihmaschine eines Programms kaufen (S); liefert `true` oder `false, "geld" \| "keine_fahrzeuge" \| "fehler"` |
| `HW.notify(farmId, stufe, key, …)` mit Stufen `sammel` (stille Zeile unter „Letzte Meldungen"), `hinweis` (ruhige Einblendung), `wichtig`, `fenster` (Fenster mit OK; für Antworten auf eine Anfrage über `HW.notifyTo(connection, farmId, "fenster", key, …)` nur an den Anfrager) | Argumente werden beim Client übersetzt: `"hw_…"`, `"fillType_…"`, `{ geld = n }`, `{ monat = n }`, `{ key = … }`. **Keine fertig formatierten Beträge oder Monatsnamen mehr schicken.** |
| `HW.due`: `monat` = Monat, an dessen Wechsel gebucht wird; `betrag` negativ = Abfluss; `ersetzt = "<textschlüssel>"` | eine genauere Zeile ersetzt eine andere (Steuer: Amt statt Bank) |
| Menü-Zeilen: vier Formen (`HWMenu.lua`, `U.rowTexts`) | Zellenliste (v2), `{ text, a, b, c, stil }` (Bank), `{ textKey, args, betrag, ampel }` (Betrieb), Richtlinien-Zeile (rl). Für Neues bitte die Zellenliste. |
| Auswahl statt Zahleneingabe: `wahl = { { name = "betrag", titel = "hw_…", werte = { … }, geld = true }, { name = "jahre", werte = { 3, 5, 8 }, einheit = "hw_…" } }` an einer Aktion oder Zeile | Die Seite fragt der Reihe nach und schickt `args = { betrag = …, jahre = … }`. |
| Abschnitte ohne Zeilen und ohne Aktionen | liefert der Kern nicht mehr aus – einfach immer anmelden |
| Modul-Schalter | Verwaltung → „Modul <id>" bzw. `<module>` in `hofwirtschaft.xml`. Ruht ein Modul, gilt jeder Monat als erledigt (kein Nachbuchen beim Einschalten). |

Tests: `tests\run.py` lädt je Testordner nur den Kern und das eigene Modul samt eigener Attrappen. Mehr mit
`reloadMod{ mit = "rl,bank" }`, alles mit `reloadMod{ alle = true, rl = true, pg = true }` (Beispiel:
`tests/core/test_12_alle_module.lua`).

Nachtrag 0.2.91: `bausteineAus = { "V3" }` in `HW.registerModule` – diese Bausteine starten ausgeschaltet. In Tests
einschalten mit `reloadMod{ bausteineAn = "V3" }`.

## 10. Nachtrag 0.3.94: Rechte, Serverregeln, Zahlen vom Spieler-PC

- **Hof-Recht prüfen:** `HW.net.hasPermission(connection, farmId, "BUY_VEHICLE" | "SELL_VEHICLE" | "TRANSFER_MONEY")`. Jede Aktion, die Geld des Hofs bewegt oder etwas kauft, prüft das passende Recht. Ohne Verbindung (Server, Test) gilt ja.
- **Serverregeln:** Wer etwas für einen Hof kauft oder bereitstellt, fragt vorher `HW.vehicles.rulesAllow(farmId, storeItem)`. ServerRules wird dabei nur gelesen.
- **Zahlen vom Spieler-PC:** Der Kodierer verwirft `nan` und `inf` (die ganze Nachricht kommt dann als leere Argumente an). Trotzdem jede Zahl mit `tonumber` holen und den Bereich prüfen.
- **Buchen:** `HW.money.book` liefert 0, wenn nichts gebucht wurde. Einen Zustand (Restschuld, Guthaben) erst ändern, wenn die Buchung geklappt hat.
- **Fahrzeug auf dem Spieler-PC finden:** über `HW.vehicles.objectId(vehicle)`, nicht über die `uniqueId` (die gibt es dort meist nicht). Die Objekt-Nummer ändert sich nach einem Umbau in der Werkstatt – in `onMinute` nachziehen.
- **Verkaufserlös:** `HW.vehicles.sellEstimate(vehicle, event)` rechnet den Faktor des Verkaufswegs ein (am Händler rund 1,2).

## 11. Nachtrag 1.0

**Meldungen** (Regel: nur Wichtiges; je Monatswechsel EINE Sammelmeldung je Hof; Fenster nur für Antworten auf eine
Anfrage und die letzte Warnung der Bank)

- `HW.sammel(farmId, key, …)`: Zeile für die Sammelmeldung des Monats. Buchungen über `HW.money.book` landen dort
  von selbst.
- `HW.wichtig(farmId, key, …)`: merken und in der Sammelmeldung bzw. beim nächsten Verbinden zeigen.

**Menü**

- Abschnitt (`HW.menu.registerSection`): zusätzlich `beschreibung` (Text oder Funktion), `bild`, `gruppe`,
  `reihenfolge`, `nurAdmin`.
- Aktion: `{ name, titel, admin, confirm, wahl, folge, aus, recht, args }`. `folge` = ein Satz, was beim Drücken
  passiert (steht in der Rückfrage); `aus` = Textschlüssel, warum der Knopf gerade nicht geht; `recht` =
  `"TRANSFER_MONEY"` usw.; `args` = Werte, die mitgeschickt werden (z. B. der Stand, den der Spieler gesehen hat).
  `folge`, `aus` und `args` dürfen Funktionen `function(farmId)` sein.
- Zeile: `farbe = "gut" | "warnung" | "schlecht" | "grau"`.
- **Zwischenüberschrift:** Zeile mit `kopf = true`, z. B. `{ "hw_x_kopf", kopf = true }` oder
  `{ textKey = "hw_x_kopf", args = {…}, kopf = true }`.
- **Tabelle mit Betrag rechts:** `{ "hw_x_beschriftung", { geld = n } }`; der Wert darf auch Text, Zahl oder
  `{ monat = n }` sein. Eine Zeile mit nur einer Zelle ist Fließtext. Ist der Wert kurz, bekommt eine lange
  Beschriftung von selbst mehr Platz.
- **Seitentitel je Hof:** `titel = function(farmId) return "hw_x" end` (Server; dann ist `key` Pflicht).
- **Wahlseiten** (`HW.plan.register`): `optionWert = function(farmId, option) return { geld = n } end` setzt je
  Möglichkeit rechts einen Wert, `wertTitel = "hw_x"` ist der Spaltenkopf (z. B. „im Jahr"),
  `zeilen = function(farmId) return { … } end` hängt eine Tabelle unter die Wahl. Alle drei laufen auf dem
  **Spieler-PC** wie `beschreibung` und `folge`: Werte vom Server müssen im Modul-Zustand liegen.
- Gründe an grauen Knöpfen (`aus`) stehen grau und je Grund einmal unter der Tabelle.
- `HW.plan.register`: zusätzlich `folge`.

**Dienste**

| Dienst | Wozu |
|---|---|
| `HW.dispo.setProvider("bank", function(farmId) return euro end)` | so viel darf ein Hof beim Einkaufen ins Minus; `HW.dispo.pruefe(farmId, preis)` und `HW.dispo.mit(farmId, fn, …)` für eigene Käufe |
| `HW.vehicles.vorschussOeffnen(def)` | finanzierter Kauf: Gutschrift, danach der normale Kauf des Spiels (Farbe, Kennzeichen) |
| `HW.vehicles.isRealFarm(farmId)` | echte Höfe mit Mitgliedern; alle Schleifen über Höfe nutzen sie |
| `HW.vehicles.istZugfahrzeug(v)`, `HW.vehicles.verwertbar(v)` | Verwertung: was die Bank holen darf |
| `HW.net.isFarmManager(connection, farmId)`, `HW.net.userOf(connection)` | Hofleiter prüfen, Name für Briefe |
| `onFarmDeleted(ctx, farmId)` in `HW.registerModule` | Daten eines gelöschten Hofs verwerfen |

**Regeln**

- Aktionen mit Geld oder Verträgen prüfen Hof und Recht selbst (`HW.net.hasPermission`); schickt der Spieler den
  Stand mit, den er gesehen hat, wird bei Abweichung abgelehnt.
- Testhilfen, Selbsttests und Zeitraffer nur, wenn `HW.isTestVersion()`.
- Jeder Schlüssel in einer Tabelle nur einmal (in Lua gewinnt stillschweigend der letzte).
- Keine Zahlen der Bank-Regeln in Texten, Menü, Client-Zustand oder Meldungen.
- Euro-Werte mit Preisniveau immer über `HW.preis(betrag)` (glatt gerundet), in Rechnung und Anzeige.
