# Wünsche des Moduls Amt an den Kern (Stand 19.12.2026, Vertrag v2)

Nichts davon ist im Modul selbst gebaut. Reihenfolge nach Wichtigkeit.

## 1. Zwei Kern-Tests brechen, sobald ein Modul Menü-Abschnitte anmeldet (dringend, betrifft alle Module)

`tests/core/test_08_netz.lua` (Menü-Teil, ab Zeile 149) und `tests/core/test_10_menue.lua` (Zeilen 14 und 35) gehen davon
aus, dass außer dem Probe-Abschnitt nichts im Menü steht (`m.sections[1]`, „leerer Reiter" `hof`). Mit meinem Zweig sind
das die einzigen vier roten Prüfungen von 1071 (alle anderen Kern- und Amt-Tests grün).

Die Änderung ist je Setup eine Zeile: `setup()` → `setup({ skipModules = true })` (test_08 Zeile 149, test_10 Zeile 14) und
`setup({ server = false, dedicated = false })` → `… skipModules = true }` (test_10 Zeile 35). Geprüft an einer Kopie:
**1071 ok, 0 Fehler, `build.ps1 -NurPruefen` grün.** Ich darf `tests/core` nicht anfassen; bitte beim ersten Zusammenführen
eines Moduls mit Menü-Abschnitten ändern. Bis dahin ist `build.ps1` auf meinem Zweig rot (es startet zuerst alle Tests).

## 2. `HW.notify(…, "sammel", …)` zeigt nichts an

`HW.notices.sammel` wird in `HWMoney.flushSammel` ohne Anzeige geleert; die Sammelzeile nennt nur Summe und Posten. Das Amt
nutzt „sammel" für: Zusage mit Gültigkeit, gebuchte Vorauszahlung („3 von 4"), Verrechnung/Erstattung im September,
Berater-Honorar, Einführungshinweise, „Fenster ist offen" in der Einführung. Der Spieler sieht davon im Moment nur die Summe
in der Sammelzeile. Alles Wichtige steht zusätzlich in den Menü-Zeilen (Reiter Mein Hof, Reiter Jahr) und in den
Fälligkeiten. Wunsch: Übersicht zeigt die Sammel-Texte des letzten Monatswechsels (oder die Sammelzeile zählt sie auf).

## 3. Meldungsargumente werden nicht übersetzt

`HW.net.receiveNotice` formatiert mit `string.format(raw, args)`. Das Amt muss Monatsnamen („Februar") deshalb in der Sprache
des **Servers** mitschicken. Wunsch: Argumente, die mit `hw_` beginnen, beim Client übersetzen (oder die Zellen aus dem Menü
`{ monat = 27 }` / `{ key = … }` auch in Meldungen erlauben). Gleiches Muster wie im Menü, dort funktioniert es.
Wichtig auch: verschachtelte Zellen im Menü übersetzen nur **Tabellen** (`{ key = "hw_x" }`), nicht nackte Schlüssel-Strings
als Argument (`HWMenu.U.cell`, Zeile 138-139). Das Amt schickt deshalb `{ key = "hw_amt_monat_3" }`; die Anleitung Abschnitt 8
sagt das nicht.

## 4. Kleiner Fakten-Dienst zwischen Modulen: `HW.facts`

A3 verlangt als Nachweis „keine Mahnstufe" (Bauplan 4.2: „A3-Nachweis ← Bank-State"). Dafür gibt es keinen Kern-Dienst.
Vorschlag: `HW.facts.register("bank", "mahnstufe", function(farmId) return 0 end)` (S) und `HW.facts.get("mahnstufe", farmId)`.
Das Amt ruft `HW.facts.get("mahnstufe", farmId)` schon jetzt, in `pcall` und nur, wenn es `HW.facts` gibt; ohne Dienst gilt
Mahnstufe 0 (der Nachweis prüft dann nur RedTape-Verwarnungen). Das Bank-Modul müsste die Stufe nur auf dem Server liefern.
Wichtig: Der Nachweis darf **keine** Zahl der Haushaltsprüfung (B9, Anleitung 7.2) verraten; „Mahnstufe 1..3" ist keine solche.

## 5. `RTGrantApplicationEvent.run` – selbst gehakt

ABWEICHUNGEN D nennt den Haken als „geteilt, fehlt, Modul 3 meldet den Bedarf". Außer dem Amt braucht ihn niemand. Das Amt
hakt ihn deshalb selbst mit `HW.hooks.wrap(…, "run", "amt", …)` (nur Server; über die Haken-Verwaltung, Besitzer „amt").
Falls der Kern ihn lieber besitzt: `scripts/amt/AmtGrants.lua`, Funktion `G.hookApplication`, ist die einzige Stelle.
Ebenfalls vom Amt gehakt (nicht auf der „geteilt"-Liste der Anleitung): `RTGrantSystem.canFarmApplyForGrant` (S und C),
`RTGrantSystem.processGrantApplications` (S), `RTTaxSystem.generateTaxStatement` (S und C), `RTTaxSystem.processTaxStatements` (S).
Bitte bei einem späteren Fremd-Update dieser vier Stellen mitprüfen (Versionsliste in der Einstellungsdatei).

## 6. Fälligkeiten (B12): Konvention des Amts

`HW.due` liefert `{ monat = fortlaufender Monat, text = "hw_amt_…" | { key = …, arg }, betrag = Zahl }`, **Abflüsse negativ**,
Erstattungen positiv; `betrag = 0` bei reinen Fristen (Zusage verfällt, Nachfrist). Das Bank-Modul sollte gleich liefern.
Die Übersicht des Kerns zeigt `U.cell(d.text)` und `{ geld = d.betrag }` – das passt.

## 7. RedTapes Ereignisprotokoll nennt keinen Grund (nur zur Kenntnis)

Bei Ablehnung und Verfall setzt das Amt RedTapes Status auf „abgelehnt" (`RTGrantStatusUpdateEvent`). RedTape schreibt dann
selbst „Zuschuss abgelehnt" ohne Grund ins Protokoll; der Grund kommt nur als HW-Einblendung („wichtig") und im Log.
Ein Protokolleintrag mit Grund bräuchte `RTEventLog:addEvent` auf allen Clients – dafür wäre ein Kern-Dienst nötig
(`HW.rt.logEvent(farmId, typ, textKey, …)`). Nicht dringend.

## 8. Abbau: Vorauszahlungen (Frage an Alex, kein Kern-Wunsch)

Das Amt trägt nichts in RedTapes Zustand ein (keine IDs, keine Programme). Beim Abbau (`hwAbbau`) bleiben die Vorauszahlungen
des laufenden Steuerjahres im Spielstand von `hofwirtschaft.xml` und werden nicht erstattet; ohne HW kürzt niemand mehr den
Septemberbescheid. Wer vor dem Abbau schon vorausgezahlt hat, zahlt dann doppelt. Vorschlag: `teardown` des Amts erstattet
die offenen Vorauszahlungen über `HW.money.book` – braucht Alex' Okay (Geld bewegen beim Abbau).
